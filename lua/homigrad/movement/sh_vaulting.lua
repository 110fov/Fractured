--[[ Z-City vaulting (rewritten from scratch)
	Uses the VManip vaulting animations (addons/vaulting, copied to models/zcity_vault + sound/zcity_vault):
	  body: posed in movement/cl_vault_pose.lua, five ways picked by height and speed (PickStyle)
	  arms: c_vmanipvault "vault"  (through Z-City's ZManip, only with hg_vault_pose 0)
	  legs: c_vmaniplegs  "test"   (on a vault over, like the vaulting addon)
	        your first person -> legs drawn in front of the camera (VManip's VMLegs)
	        everyone else / third person -> the anim is put on the body's legs

	Controls:
	  run at a waist-high object + SPACE -> vault over it
	  walk/run at a chest-high ledge + SPACE -> climb up onto it
	  jumping into a ledge while holding W also grabs it

	How it's wired (so it can't silently fail again):
	  * movement: predicted SetupMove/Move like the original addon
	  * animations: the SERVER tells every client (you included) to play them when a vault starts
	    (net "zc_vault_play"), nothing depends on your client predicting the vault
	  * every animation step is wrapped, errors and each vault are written to garrysmod/data/zc_vault_log.txt
	  * movement/sh_vaulting_check.lua logs whether this file loaded at all

	Console: hg_vault 0/1, hg_vault_stamina <n>, hg_vault_log 0/1
]]

hg = hg or {}
hg.Vault = hg.Vault or {}
local Vault = hg.Vault
Vault.Loaded = false

--\\ logging
local hg_vault_log = ConVarExists("hg_vault_log") and GetConVar("hg_vault_log") or CreateConVar("hg_vault_log", "1", {FCVAR_ARCHIVE}, "Write vault diagnostics to data/zc_vault_log.txt", 0, 1)
local logCount = 0

local function Log(msg)
	if not hg_vault_log:GetBool() or logCount > 300 then return end
	logCount = logCount + 1
	file.Append("zc_vault_log.txt", os.date("%H:%M:%S") .. " [" .. (SERVER and "server" or "client") .. "] " .. tostring(msg) .. "\n")
end
Vault.Log = Log

local errorsLogged = {}
local function Safe(tag, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not errorsLogged[tag] then
		errorsLogged[tag] = true
		Log("ERROR in " .. tag .. ": " .. tostring(err))
		ErrorNoHalt("[zc vault] " .. tag .. ": " .. tostring(err) .. "\n")
	end
	return ok
end

Log("sh_vaulting.lua loading")

--\\ settings
local hg_vault = ConVarExists("hg_vault") and GetConVar("hg_vault") or CreateConVar("hg_vault", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Enable vaulting / mantling", 0, 1)
local hg_vault_stamina = ConVarExists("hg_vault_stamina") and GetConVar("hg_vault_stamina") or CreateConVar("hg_vault_stamina", "12", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "Stamina cost of a vault", 0, 100)

local VAULT_NONE, VAULT_MANTLE, VAULT_OVER = 0, 1, 2
Vault.NONE, Vault.MANTLE, Vault.OVER = VAULT_NONE, VAULT_MANTLE, VAULT_OVER

local OVER_MIN, OVER_MAX = 16, 58  -- obstacle height you can vault over
local MANTLE_MAX = 82              -- highest ledge you can climb
local REACH = 46                   -- how far ahead we look
local RELEASE_AT = 0.7             -- vault over: hand movement back (in the air) at this point
local LEG_MIN_TIME = 0.6           -- legs anim always gets at least this long

local ARMS_MODEL = "models/zcity_vault/c_vmanipvault.mdl"
local LEGS_MODEL = "models/zcity_vault/c_vmaniplegs.mdl"

--\\ networked vault state (DT slots high up so nothing else uses them)
local PLY = FindMetaTable("Player")
function PLY:ZCVaultState() return self:GetDTInt(29) end
function PLY:ZCSetVaultState(v) self:SetDTInt(29, v) end
function PLY:ZCVaultType() return self:GetDTInt(28) end
function PLY:ZCSetVaultType(v) self:SetDTInt(28, v) end
function PLY:ZCVaultStart() return self:GetDTFloat(29) end
function PLY:ZCSetVaultStart(v) self:SetDTFloat(29, v) end
function PLY:ZCVaultDuration() return self:GetDTFloat(30) end
function PLY:ZCSetVaultDuration(v) self:SetDTFloat(30, v) end
function PLY:ZCVaultArc() return self:GetDTFloat(31) end
function PLY:ZCSetVaultArc(v) self:SetDTFloat(31, v) end
function PLY:ZCVaultSpeed() return self:GetDTFloat(28) end
function PLY:ZCSetVaultSpeed(v) self:SetDTFloat(28, v) end
function PLY:ZCVaultReleased() return self:GetDTBool(29) end
function PLY:ZCSetVaultReleased(v) self:SetDTBool(29, v) end
function PLY:ZCVaultFrom() return self:GetDTVector(29) end
function PLY:ZCSetVaultFrom(v) self:SetDTVector(29, v) end
function PLY:ZCVaultTo() return self:GetDTVector(30) end
function PLY:ZCSetVaultTo(v) self:SetDTVector(30, v) end
function PLY:IsVaulting() return self:ZCVaultState() ~= VAULT_NONE end

function Vault.Progress(ply)
	return math.Clamp((CurTime() - ply:ZCVaultStart()) / math.max(ply:ZCVaultDuration(), 0.05), 0, 1)
end

-- the vaulting addon would run its own SetupMove at the same time
local function RemoveOldVaulting()
	hook.Remove("SetupMove", "vmanip_vault")
end
RemoveOldVaulting()
hook.Add("InitPostEntity", "zc_vault_removeold", RemoveOldVaulting)

--\\ who can vault
local function LegPenalty(org)
	if not org then return 1 end
	local mul = 1
	if (org.lleg or 0) >= 1 or (org.rleg or 0) >= 1 then mul = mul * 1.7 end
	if org.llegdislocation or org.rlegdislocation then mul = mul * 1.25 end
	if org.pelvis == 1 then mul = mul * 1.5 end
	return mul
end

-- The way over goes through what is in it, and the physics body of a player is stopped by that:
-- the game then puts them back in front of it while the animation carries on. So it takes no
-- part while they are taken over.
local function Ghost(ply, on)
	if CLIENT or (ply.zcVaultGhost or false) == on then return end
	ply.zcVaultGhost = on
	local phys = ply:GetPhysicsObject()
	if IsValid(phys) then phys:EnableCollisions(not on) end
end

function Vault.CanVault(ply)
	if not hg_vault:GetBool() then return false end
	if not ply:Alive() or ply:InVehicle() then return false end
	if ply:GetMoveType() ~= MOVETYPE_WALK then return false end
	if ply:WaterLevel() >= 2 then return false end
	if hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) ~= ply then return false end
	if ply.GetNetVar and ply:GetNetVar("handcuffed", false) then return false end
	if ply.GetNetVar and (ply:GetNetVar("carrymass", 0) or 0) + (ply:GetNetVar("carrymass2", 0) or 0) > 15 then return false end

	local org = ply.organism
	if org then
		if org.otrub then return false end
		if org.llegamputated or org.rlegamputated then return false end
		if (org.lleg or 0) >= 1 and (org.rleg or 0) >= 1 then return false end
		if (org.larm or 0) >= 1 and (org.rarm or 0) >= 1 then return false end
		if org.larmamputated and org.rarmamputated then return false end
		if org.stamina and org.stamina[1] and org.stamina[1] < 35 then return false end
	end

	return hook.Run("ZC_CanVault", ply) ~= false
end

--\\ obstacle detection
local function IsBlockingEnt(ent)
	if not IsValid(ent) then return false end
	if ent:IsPlayer() or ent:IsNPC() or ent:IsRagdoll() then return true end
	local phys = ent:GetPhysicsObject()
	if IsValid(phys) and phys:IsMoveable() and phys:GetMass() < 60 then return true end
	return false
end

local up = Vector(0, 0, 1)
local probeMins, probeMaxs = Vector(-6, -6, 0), Vector(6, 6, 6)
local topMins, topMaxs = Vector(-4, -4, 0), Vector(4, 4, 2)
local PROBES = { 10, 20, 34, 48 }  -- heights it is felt for in front
local DEEPER = { 18, 27, 36 }      -- how far in the top is looked for
local BEHIND = { 30, 46, 62 }      -- where the floor behind it is looked for

-- returns vault type, where we end up, how high the obstacle is, its top, how far away its front is
function Vault.Find(ply, origin, fwd, onground)
	local mins, maxs = ply:GetHull()
	local dmins, dmaxs = ply:GetHullDuck()

	-- 1. something in front at shin / knee / waist / chest height
	local hit
	for _, h in ipairs(PROBES) do
		local tr = util.TraceHull({
			start = origin + up * h,
			endpos = origin + up * h + fwd * REACH,
			mins = probeMins, maxs = probeMaxs,
			filter = ply, mask = MASK_PLAYERSOLID,
		})
		if tr.Hit and not tr.StartSolid and tr.HitNormal.z < 0.6 then
			hit = tr
			break
		end
	end
	if not hit or IsBlockingEnt(hit.Entity) then return end

	local dist = hit.Fraction * REACH

	-- 2. its top, just past the front face. Felt for with a small box in a few places: the
	-- middle of an open crate is its floor, and the seat of a bench is not the top of it
	local function Top(at)
		local p = origin + fwd * (dist + at)
		local tr = util.TraceHull({
			start = p + up * (MANTLE_MAX + 12),
			endpos = p + up * 4,
			mins = topMins, maxs = topMaxs,
			filter = ply, mask = MASK_PLAYERSOLID,
		})
		if tr.StartSolid then return nil, true end
		if tr.Hit and tr.HitNormal.z >= 0.7 and not IsBlockingEnt(tr.Entity) then return tr end
	end
	local down = Top(10)
	local edge = Top(5)
	if edge and (not down or edge.HitPos.z > down.HitPos.z) then down = edge end
	if not down then return end

	local height = down.HitPos.z - origin.z
	if height > MANTLE_MAX then return end

	-- 3. thin enough to go over? the floor drops again behind it
	local crest = down.HitPos.z
	for _, at in ipairs(DEEPER) do
		local tr, wall = Top(at)
		if wall then crest = math.huge break end
		if tr then crest = math.max(crest, tr.HitPos.z) end
	end
	local peak = crest - origin.z
	if peak >= OVER_MIN and peak <= OVER_MAX then
		for _, extra in ipairs(BEHIND) do
			if extra > 46 and peak > 42 then break end
			local far = origin + fwd * (dist + 10 + extra)
			local land = util.TraceLine({
				start = far + up * (peak + 8),
				endpos = far - up * 72,
				filter = ply, mask = MASK_PLAYERSOLID,
			})
			if land.Hit and not land.StartSolid and land.HitPos.z < crest - 12 and land.HitNormal.z > 0.7 then
				local landpos = land.HitPos + up * 1
				local clear = util.TraceHull({start = landpos, endpos = landpos, mins = mins, maxs = maxs, filter = ply, mask = MASK_PLAYERSOLID})
				local over = util.TraceHull({
					start = origin + up * (peak + 2) + fwd * 4,
					endpos = landpos + up * (peak + 2 - (landpos.z - origin.z)),
					mins = dmins, maxs = dmaxs, filter = ply, mask = MASK_PLAYERSOLID,
				})
				if not clear.Hit and not over.Hit then
					return VAULT_OVER, landpos, peak + 4, crest, dist + 6
				end
			end
		end
	end

	-- (what a step takes in its stride is no climb)
	if height < math.max(OVER_MIN, ply:GetStepSize() + 1) then return end

	local headroom = util.TraceHull({
		start = down.HitPos + up * 2, endpos = down.HitPos + up * 2,
		mins = dmins, maxs = dmaxs, filter = ply, mask = MASK_PLAYERSOLID,
	})
	if headroom.Hit then return end

	-- 4. otherwise climb up onto it
	local stand = down.HitPos + up * 1 + fwd * 6
	local room = util.TraceHull({start = stand, endpos = stand, mins = mins, maxs = maxs, filter = ply, mask = MASK_PLAYERSOLID})
	if room.Hit then return end

	return VAULT_MANTLE, stand, height, down.HitPos.z, dist + 6
end

--\\ starting a vault
if SERVER then
	util.AddNetworkString("zc_vault_play")
end

-- how it looks (cl_vault_pose.lua): 1 one hand and the legs to the side, 2 both hands and the
-- knees through, 3 dived over, 4 a step up, 5 a climb
local function PickStyle(ply, vaulttype, height, speed)
	if vaulttype == VAULT_MANTLE then return height < 38 and 4 or 5 end
	-- at a run it is dived over, but not the same way every time
	if speed > 230 and height > 24 and ply.zcLastVaultStyle ~= 3 then return 3 end
	if height < 36 then return 1 end
	return ply.zcLastVaultStyle == 2 and height < 44 and 1 or 2
end

local function StartVault(ply, mv, vaulttype, from, to, arc, top, dist)
	local speed = mv:GetVelocity():Length2D()
	local far = Vector(from.x, from.y, 0):Distance(Vector(to.x, to.y, 0))
	local dur

	if vaulttype == VAULT_OVER then
		-- cross at the speed we came in with
		dur = math.Clamp(far / math.max(speed, 160), 0.28, 0.5)
	else
		dur = 0.55 * math.Clamp(arc / 50, 0.8, 1.4)
	end
	dur = dur * LegPenalty(ply.organism)

	ply:ZCSetVaultSpeed(speed)
	ply:ZCSetVaultType(vaulttype)
	ply:ZCSetVaultReleased(false)
	ply:ZCSetVaultFrom(from)
	ply:ZCSetVaultTo(to)
	-- (climbing up: how far it is to the wall)
	ply:ZCSetVaultArc(vaulttype == VAULT_MANTLE and dist - 17 or arc)
	ply:ZCSetVaultStart(CurTime())
	ply:ZCSetVaultDuration(dur)
	ply:ZCSetVaultState(vaulttype)

	-- eat the jump so we don't hop as well
	mv:SetButtons(bit.band(mv:GetButtons(), bit.bnot(IN_JUMP)))
	mv:SetOldButtons(bit.bor(mv:GetOldButtons(), IN_JUMP))

	if not SERVER then return end
	Ghost(ply, true)

	-- stamina, pain, sounds
	local org = ply.organism
	if org then
		if org.stamina then
			-- A vault should cost a short burst, not most of the bar.
			-- Cap the archived convar so old configs with 12 no longer
			-- drain stamina that fast.
			local cost = math.min(hg_vault_stamina:GetFloat(), 4)
			org.stamina.subadd = (org.stamina.subadd or 0) + cost
		end
		local legbad = ((org.lleg or 0) >= 1 and 1 or 0) + ((org.rleg or 0) >= 1 and 1 or 0)
		if legbad > 0 or org.llegdislocation or org.rlegdislocation then
			org.painadd = (org.painadd or 0) + 12 + legbad * 10
			ply:EmitSound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", 55, math.random(110, 125), 0.5)
		end
	end

	if vaulttype == VAULT_OVER then
		ply:EmitSound("zcity_vault/goprone_0" .. math.random(1, 3) .. ".wav", 60, math.random(95, 105))
	else
		ply:EmitSound("zcity_vault/unprone.wav", 55, math.random(95, 110), 0.8)
	end
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55)

	-- tell everyone who can see it (you included) to play the animations
	local style = PickStyle(ply, vaulttype, top - from.z, speed)
	ply.zcLastVaultStyle = style
	local rf = RecipientFilter()
	rf:AddPVS(ply:GetPos())
	rf:AddPlayer(ply)
	net.Start("zc_vault_play")
		net.WritePlayer(ply)
		net.WriteUInt(vaulttype, 2)
		net.WriteFloat(dur)
		net.WriteUInt(style, 3)
		net.WriteVector(from)
		net.WriteVector(to)
		net.WriteFloat(top)
		net.WriteFloat(dist)
	net.Send(rf)

	Log(("%s vault started: type %d, style %d, height %.0f, dur %.2f"):format(ply:Nick(), vaulttype, style, arc, dur))
end

--\\ movement
hook.Add("SetupMove", "zc_vault", function(ply, mv, cmd)
	if ply:ZCVaultState() ~= VAULT_NONE then
		if not ply:Alive() or (hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) ~= ply) then
			ply:ZCSetVaultState(VAULT_NONE)
			Ghost(ply, false)
		end
		return
	end

	if not mv:KeyDown(IN_FORWARD) or mv:KeyDown(IN_DUCK) or ply:Crouching() then return end

	local onground = ply:OnGround()
	local trigger
	if onground then
		trigger = mv:KeyPressed(IN_JUMP)             -- run at it + space
	else
		-- jumped into a ledge (not still coming down from the last one)
		trigger = mv:GetVelocity().z > -600 and CurTime() - ply:ZCVaultStart() - ply:ZCVaultDuration() > 0.35
	end
	if not trigger or not Vault.CanVault(ply) then return end

	local origin = mv:GetOrigin()
	local ang = mv:GetAngles()
	ang.p, ang.r = 0, 0

	local vaulttype, to, arc, top, dist = Vault.Find(ply, origin, ang:Forward(), onground)
	if not vaulttype then return end
	if onground and vaulttype == VAULT_OVER and mv:GetVelocity():Length2D() < 60 then return end

	StartVault(ply, mv, vaulttype, origin, to, arc, top, dist)
end)

-- low arc over the obstacle at constant speed
local function OverPos(ply, from, to, frac)
	local pos = LerpVector(frac, from, to)
	local lift = math.Clamp(ply:ZCVaultArc() * 0.5 - (pos.z - from.z), 0, 26)
	pos.z = pos.z + math.sin(frac * math.pi) * lift
	return pos
end

hook.Add("Move", "zc_vault", function(ply, mv)
	local state = ply:ZCVaultState()
	if state == VAULT_NONE then return end

	local from, to = ply:ZCVaultFrom(), ply:ZCVaultTo()
	local frac = Vault.Progress(ply)

	-- vault over: let go in the air past the obstacle so we keep our speed and land like after a jump
	-- (not before we are really past it)
	local free = ply:ZCVaultReleased()
	if state == VAULT_OVER and frac >= RELEASE_AT and not free then
		local at = OverPos(ply, from, to, math.min(frac, 1))
		local mins, maxs = ply:GetHull()
		free = frac >= 1 or not util.TraceHull({start = at, endpos = at, filter = ply, mask = MASK_PLAYERSOLID, mins = mins, maxs = maxs}).Hit
		if free then mv:SetOrigin(frac >= 1 and to or at) end
	end
	if free then
		Ghost(ply, false)
		if frac >= 1 and ply:ZCVaultReleased() then
			ply:ZCSetVaultState(VAULT_NONE)
			ply:ZCSetVaultReleased(false)
			return
		end
		if ply:ZCVaultReleased() then return end
		ply:ZCSetVaultReleased(true)

		local flat = Vector(to.x - from.x, to.y - from.y, 0)
		if flat:LengthSqr() < 1 then
			flat = Angle(0, mv:GetAngles().y, 0):Forward()
		else
			flat:Normalize()
		end

		local speed = math.max(ply:ZCVaultSpeed(), 150) * 1.05
		local outvel = flat * speed + Vector(0, 0, 25)

		mv:SetVelocity(outvel)
		ply:SetGroundEntity(NULL)
		ply.MovementInertia = Vector(outvel.x, outvel.y, 0)
		ply.LastVelocity = Vector(outvel.x, outvel.y, 0)
		ply.LastVelocityLen = speed
		return true
	end

	local pos
	if state == VAULT_MANTLE then
		-- pull up first, then roll forward onto the ledge
		local kz = math.ease.OutCubic(math.min(frac * 1.5, 1))
		-- up to the wall first, then over the edge
		local near = math.Clamp(ply:ZCVaultArc() / math.max(math.Distance(from.x, from.y, to.x, to.y), 1), 0, 0.8)
		local kxy = near * math.ease.InOutSine(math.min(frac / 0.4, 1)) + (1 - near) * math.ease.InOutSine(math.Clamp((frac - 0.4) / 0.6, 0, 1))
		pos = LerpVector(kxy, from, to)
		pos.z = Lerp(kz, from.z, to.z)
	else
		pos = OverPos(ply, from, to, frac)
	end

	mv:SetOrigin(pos)
	mv:SetVelocity(vector_origin)

	if frac >= 1 then
		ply:ZCSetVaultState(VAULT_NONE)
		Ghost(ply, false)

		local fwd = Angle(0, mv:GetAngles().y, 0):Forward()
		local outvel = fwd * ply:ZCVaultSpeed() * 0.7
		mv:SetVelocity(outvel)
		ply.MovementInertia = Vector(outvel.x, outvel.y, 0)
		ply.LastVelocity = Vector(outvel.x, outvel.y, 0)
		ply.LastVelocityLen = ply.LastVelocity:Length()

		local mins, maxs = ply:GetHull()
		local hull = util.TraceHull({start = mv:GetOrigin(), endpos = mv:GetOrigin(), filter = ply, mask = MASK_PLAYERSOLID, mins = mins, maxs = maxs})
		if hull.Hit then mv:SetOrigin(to) end
	end

	return true
end)

-- no shooting / swinging mid vault
hook.Add("StartCommand", "zc_vault", function(ply, cmd)
	if ply:ZCVaultState() == VAULT_NONE then return end
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:RemoveKey(IN_RELOAD)
	cmd:RemoveKey(IN_DUCK)
end)

hook.Add("PlayerSpawn", "zc_vault_reset", function(ply)
	ply:ZCSetVaultState(VAULT_NONE)
	ply:ZCSetVaultReleased(false)
	if SERVER then ply.zcVaultGhost = nil end
end)

if SERVER then
	Vault.Loaded = true
	Log("sh_vaulting.lua loaded")
	return
end

--=========================================================================================
--\\ CLIENT: animations
--=========================================================================================

local hg_thirdperson = ConVarExists("hg_thirdperson") and GetConVar("hg_thirdperson")

local function LocalFirstPerson(ply)
	-- Z-City always "draws the local player" for its first person body, so ShouldDrawLocalPlayer can't be used
	return ply == LocalPlayer() and GetViewEntity() == ply and not (hg_thirdperson and hg_thirdperson:GetBool())
end

local function Slerp(a, b, t)
	if t >= 0.999 then return b end
	if not Quaternion then return LerpAngle(t, a, b) end
	local m1, m2 = Matrix(), Matrix()
	m1:SetAngles(a)
	m2:SetAngles(b)
	local q1, q2 = Quaternion(), Quaternion()
	q1:SetMatrix(m1)
	q2:SetMatrix(m2)
	return q1:SLerp(q2, t):Angle()
end

--\\ arms: VManip "vault" through Z-City's ZManip
-- cl_zmanip.lua rebuilds hg.ZManipAnims when it loads (after this file), so register right before use
local function RegisterArmsAnim()
	if not hg.ZManipAnims then return false end
	if not hg.ZManipAnims["zc_vault"] then
		hg.ZManipAnims["zc_vault"] = {
			mdl = ARMS_MODEL,
			seq = "vault",
			playTime = 0.7,
			timeAdjust = 1,
			otherData = {posAdjust = Vector(2, 0, -1), angClamps = {{-60}, {40}}},
		}
	end
	return true
end

local function PlayArms(ply)
	if not hg.RunZManipAnim or not RegisterArmsAnim() then return "zmanip missing" end
	-- ZManip only creates its model the first time it draws, make sure it's there
	if not IsValid(ply.zmodel) then
		ply.zmodel = ClientsideModel(ARMS_MODEL)
		if IsValid(ply.zmodel) then ply.zmodel:SetNoDraw(true) end
	end
	if not IsValid(ply.zmodel) then return "arms model failed" end
	hg.RunZManipAnim(ply, "zc_vault")
	return ply.zmanipanim == "zc_vault" and "ok" or "zmanip refused"
end

--\\ first person legs: VManip's VMLegs (legs model in front of the camera, your model bonemerged on it)
local VMLEGS_SPEED, VMLEGS_FBOOST, VMLEGS_UBOOST = 1.5, 4, 0
local upperBones = {
	"ValveBiped.Bip01_L_Forearm", "ValveBiped.Bip01_L_UpperArm", "ValveBiped.Bip01_L_Clavicle", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_R_Clavicle", "ValveBiped.Bip01_R_Hand",
}
local zeroScale = Vector(0, 0, 0)
local vml = {cycle = 1}

local function RemoveViewLegs()
	if IsValid(vml.parent) then vml.parent:Remove() end
	if IsValid(vml.legs) then vml.legs:Remove() end
	vml.parent, vml.legs, vml.model = nil, nil, nil
end

local function StartViewLegs(ply)
	local mdl = ply:GetModel()

	if not (IsValid(vml.parent) and IsValid(vml.legs) and vml.model == mdl) then
		RemoveViewLegs()

		vml.parent = ClientsideModel(LEGS_MODEL, RENDERGROUP_OPAQUE)
		if not IsValid(vml.parent) then return "legs model failed" end
		vml.parent:SetNoDraw(true)

		vml.legs = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
		if not IsValid(vml.legs) then RemoveViewLegs() return "player model copy failed" end
		vml.legs:SetNoDraw(true)
		vml.legs:SetPos(vml.parent:GetPos())
		vml.legs:SetParent(vml.parent)
		vml.legs:AddEffects(EF_BONEMERGE)
		vml.model = mdl

		for _, name in ipairs(upperBones) do
			local b = vml.legs:LookupBone(name)
			if b then vml.legs:ManipulateBoneScale(b, zeroScale) end
		end
	end

	-- look like you (Z-City clothes are submaterials)
	local legs = vml.legs
	legs:SetSkin(ply:GetSkin())
	for i = 0, ply:GetNumBodyGroups() - 1 do legs:SetBodygroup(i, ply:GetBodygroup(i)) end
	legs:SetSubMaterial()
	for i = 0, #(ply:GetMaterials() or {}) - 1 do
		local sub = ply:GetSubMaterial(i)
		if sub and sub ~= "" then legs:SetSubMaterial(i, sub) end
	end
	legs.GetPlayerColor = function() return IsValid(ply) and ply:GetPlayerColor() or Vector(1, 1, 1) end

	local seq = vml.parent:LookupSequence("test")
	if not seq or seq < 0 then return "no 'test' sequence in legs model" end
	vml.parent:ResetSequence(seq)
	vml.parent:SetCycle(0)
	vml.cycle = 0
	vml.drawn = false
	return "ok"
end

local function DrawViewLegs()
	if vml.cycle >= 1 then return end
	if not IsValid(vml.parent) or not IsValid(vml.legs) then vml.cycle = 1 return end

	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() or not LocalFirstPerson(ply) then vml.cycle = 1 return end

	vml.cycle = vml.cycle + FrameTime() * VMLEGS_SPEED
	if vml.cycle >= 1 then return end
	vml.parent:SetCycle(vml.cycle)

	local yaw = Angle(0, EyeAngles().y, 0)
	vml.parent:SetPos(EyePos() + yaw:Forward() * VMLEGS_FBOOST + Vector(0, 0, VMLEGS_UBOOST))
	vml.parent:SetAngles(yaw)
	vml.parent:SetupBones()

	render.DepthRange(0, 0.1)
	vml.legs:SetupBones()
	vml.legs:DrawModel()
	render.DepthRange(0, 1)

	if not vml.drawn then
		vml.drawn = true
		Log("first person legs drawn")
	end
end

hook.Add("PostDrawTranslucentRenderables", "zc_vault_viewlegs", function(depth, sky)
	if depth or sky or vml.cycle >= 1 then return end
	Safe("first person legs", DrawViewLegs)
end)

--\\ body legs (other players, third person): the same "test" anim put on the body's legs
local legChains = {
	{"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_R_Toe0"},
	{"ValveBiped.Bip01_L_Thigh", "ValveBiped.Bip01_L_Calf", "ValveBiped.Bip01_L_Foot", "ValveBiped.Bip01_L_Toe0"},
}

local bodyLegsModel
local function GetBodyLegsModel()
	if IsValid(bodyLegsModel) then return bodyLegsModel end
	bodyLegsModel = ClientsideModel(LEGS_MODEL, RENDERGROUP_OPAQUE)
	if IsValid(bodyLegsModel) then bodyLegsModel:SetNoDraw(true) end
	return bodyLegsModel
end

local function ApplyBodyLegs(ent, ply)
	local v = ply.zc_vanim
	if not v or v.type ~= VAULT_OVER then return end

	local t = CurTime() - v.start
	if t < 0 or t >= v.length then return end
	local frac = t / v.length

	local w = frac < 0.15 and frac / 0.15 or (frac > 0.8 and (1 - frac) / 0.2 or 1)
	w = math.ease.InOutSine(math.Clamp(w, 0, 1))
	if w <= 0.01 then return end

	local mdl = GetBodyLegsModel()
	if not IsValid(mdl) then return end
	local seq = mdl:LookupSequence("test")
	if not seq or seq < 0 then return end
	if mdl:GetSequence() ~= seq then mdl:SetSequence(seq) end
	mdl:SetCycle(frac)

	local yaw = Angle(0, v.yaw or ply:EyeAngles().y, 0)
	mdl:SetPos(ent:GetPos())
	mdl:SetAngles(yaw)
	mdl:SetupBones()

	for _, chain in ipairs(legChains) do
		local pNewPos, pNewAng, pOldPos, pOldAng
		for i, name in ipairs(chain) do
			local ab, pb = mdl:LookupBone(name), ent:LookupBone(name)
			if not ab or not pb then break end
			local am, pm = mdl:GetBoneMatrix(ab), ent:GetBoneMatrix(pb)
			if not am or not pm then break end

			local oldPos, oldAng = pm:GetTranslation(), pm:GetAngles()
			local newPos = oldPos
			if i > 1 then
				local offset = WorldToLocal(oldPos, angle_zero, pOldPos, pOldAng)
				newPos = LocalToWorld(offset, angle_zero, pNewPos, pNewAng)
			end
			local newAng = Slerp(oldAng, am:GetAngles(), w)

			pm:SetTranslation(newPos)
			pm:SetAngles(newAng)
			ent:SetBoneMatrix(pb, pm)

			pNewPos, pNewAng, pOldPos, pOldAng = newPos, newAng, oldPos, oldAng
		end
	end

	if not v.bodyLogged and ply == LocalPlayer() then
		v.bodyLogged = true
		Log("body legs applied")
	end
end

-- hook in right after Z-City's own arm IK pass (shared wrapper, fake/cl_fakefists.lua uses it too)
if not hg.ZC_WrapTPIK then
	function hg.ZC_WrapTPIK()
		if not hg.MainTPIKFunction or hg.MainTPIKFunction == hg.ZC_TPIKDispatch then return end
		local orig = hg.MainTPIKFunction
		hg.ZC_TPIKDispatch = function(ent, ply, wpn)
			orig(ent, ply, wpn)
			hook.Run("ZC_PostTPIK", ent, ply, wpn)
		end
		hg.MainTPIKFunction = hg.ZC_TPIKDispatch
	end
end
hg.ZC_WrapTPIK()
timer.Simple(0, function() if hg.ZC_WrapTPIK then hg.ZC_WrapTPIK() end end)
hook.Add("InitPostEntity", "zc_vault_wraptpik", function() if hg.ZC_WrapTPIK then hg.ZC_WrapTPIK() end end)

hook.Add("ZC_PostTPIK", "zc_vault_legs", function(ent, ply)
	if not IsValid(ply) or not ply:IsPlayer() or ent ~= ply or not ply.zc_vanim or ply.hgVaultPose then return end
	if LocalFirstPerson(ply) then return end -- first person uses the camera legs
	Safe("body legs", ApplyBodyLegs, ent, ply)
end)

--\\ the server says: play it
-- pose: style, from, to, top, dist (cl_vault_pose.lua)
function Vault.Play(ply, vaulttype, dur, pose)
	if not IsValid(ply) then return end

	local from, to = ply:ZCVaultFrom(), ply:ZCVaultTo()
	local dir = Vector(to.x - from.x, to.y - from.y, 0)

	ply.zc_vanim = {
		start = CurTime(),
		type = vaulttype,
		length = math.max(dur or 0, LEG_MIN_TIME),
		yaw = dir:LengthSqr() > 1 and dir:Angle().y or ply:EyeAngles().y,
	}

	local posed = false
	if pose and hg.StartVaultPose then
		pose.dur = math.max(dur or 0, 0.1)
		pose.height = pose.top - pose.from.z
		Safe("pose", function() posed = hg.StartVaultPose(ply, pose) end)
	end
	local arms = posed and "posed" or "?"
	if not posed then Safe("arms", function() arms = PlayArms(ply) end) end

	if ply ~= LocalPlayer() then return end

	local legs = "not a vault over"
	if vaulttype == VAULT_OVER then
		if posed and pose.style == 3 then
			legs = "behind you" -- diving over it
		elseif LocalFirstPerson(ply) then
			Safe("start first person legs", function() legs = StartViewLegs(ply) end)
			if posed then pose.viewlegs = legs == "ok" end
		else
			legs = "third person, body legs"
		end
	end

	if ViewPunch then
		ViewPunch(vaulttype == VAULT_OVER and Angle(-4, 0, 3) or Angle(3, 0, -2))
	end

	Log(("my vault: type %d  style=%s  arms=%s  legs=%s  firstperson=%s"):format(vaulttype, tostring(pose and pose.style), tostring(arms), tostring(legs), tostring(LocalFirstPerson(ply))))
end

net.Receive("zc_vault_play", function()
	local ply = net.ReadPlayer()
	local vaulttype = net.ReadUInt(2)
	local dur = net.ReadFloat()
	local pose = { style = net.ReadUInt(3), from = net.ReadVector(), to = net.ReadVector(), top = net.ReadFloat(), dist = net.ReadFloat() }
	Safe("play", Vault.Play, ply, vaulttype, dur, pose)
end)

hook.Add("ShutDown", "zc_vault_cleanup", RemoveViewLegs)

-- test without a wall: zc_vault_test (plays the arms + legs on yourself)
concommand.Add("zc_vault_test", function(ply)
	Safe("test", Vault.Play, ply, VAULT_OVER, 0.6)
end)

Vault.Loaded = true
Log("sh_vaulting.lua loaded")

-- manual test: zc_vault_test (plays the arms + legs on yourself)
