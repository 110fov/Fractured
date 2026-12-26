-- ============================================================================
-- Glass shards stuck in the body (server).
--
-- A downed (faked) body that crashes through a window gets cut where it met the
-- glass, and pieces stay in. They are ordinary lodged entities, so they are
-- drawn like arrows, follow the body into death and are cleared with the
-- organism. They hurt until somebody pulls them out: quickly (tears the wound
-- open) or carefully (hold still for a moment, bleeds far less).
--
-- Everything here goes through the organism's own wounds. org.bleed is only a
-- readout that sv_blood.lua works out again every tick, so it is never touched.
-- ============================================================================
if not SERVER then return end

hg = hg or {}
util.AddNetworkString("hg_glass_shards_stuck")

local cvEnable = ConVarExists("hg_window_shards") and GetConVar("hg_window_shards")
	or CreateConVar("hg_window_shards", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED},
		"Falling into glass while faked can stick glass shards in you", 0, 1)

local SHARD_MODEL   = "models/z_city/wep_glass_shard.mdl"
local SHARD_SCALE   = 0.5
local SHARD_WEAPON  = "weapon_hg_glassshard"
local SHARD_WEAPON2 = "weapon_hg_glassshard_taped"

local MAX_SHARDS     = 15    -- in one crash (the net message carries 4 bits)
local MAX_IN_BODY    = 24    -- altogether
local MIN_SPEED      = 130   -- speed into the glass needed for shards to stay in
local FULL_SPEED     = 600   -- speed that gives the worst of it
local CHECK_INTERVAL = 0.1
local EVENT_COOLDOWN = 2.5
local CONTACT_REACH  = 32    -- how close the hips must get to the pane
local CONTACT_HEIGHT = 16    -- sliding along the floor under a window is safe
local REMEMBER_TIME  = 4     -- how long a shattered window still cuts
local PAIN_TICK      = 3.5
local TAKE_RANGE     = 100
local TAKE_COOLDOWN  = 0.75
local CAREFUL_TIME   = 2.5   -- seconds for a careful removal
local CAREFUL_MOVE   = 20    -- moving further than this spoils it
local PAIN_CAP       = 60    -- painadd one crash may give (the scale ends at 150)
local MAX_MARKS      = 6     -- cut marks drawn on the skin per crash

-- how likely each part is to catch glass, the limb it goes with, and which
-- armour slot covers it
local BONES = {
	{ "Head1",      0.6, slot = "head", group = HITGROUP_HEAD },
	{ "Neck1",      0.25, group = HITGROUP_HEAD },
	{ "Spine2",     1.0, slot = "torso", group = HITGROUP_CHEST },
	{ "Spine1",     0.9, slot = "torso", group = HITGROUP_STOMACH },
	{ "Pelvis",     0.7, group = HITGROUP_STOMACH },
	{ "R_UpperArm", 1.0, group = HITGROUP_RIGHTARM },
	{ "L_UpperArm", 1.0, group = HITGROUP_LEFTARM },
	{ "R_Forearm",  1.3, limb = "rarm", group = HITGROUP_RIGHTARM, wrist = "R" },
	{ "L_Forearm",  1.3, limb = "larm", group = HITGROUP_LEFTARM, wrist = "L" },
	{ "R_Hand",     1.0, limb = "rarm", group = HITGROUP_RIGHTARM, wrist = "R" },
	{ "L_Hand",     1.0, limb = "larm", group = HITGROUP_LEFTARM, wrist = "L" },
	{ "R_Thigh",    1.0, group = HITGROUP_RIGHTLEG, leg = true },
	{ "L_Thigh",    1.0, group = HITGROUP_LEFTLEG, leg = true },
	{ "R_Calf",     0.9, limb = "rleg", group = HITGROUP_RIGHTLEG, leg = true },
	{ "L_Calf",     0.9, limb = "lleg", group = HITGROUP_LEFTLEG, leg = true },
	{ "R_Foot",     0.4, limb = "rleg", group = HITGROUP_RIGHTLEG, leg = true },
	{ "L_Foot",     0.4, limb = "lleg", group = HITGROUP_LEFTLEG, leg = true },
}
local BONE_INFO = {}
for _, info in ipairs(BONES) do
	info.name = "ValveBiped.Bip01_" .. info[1]
	BONE_INFO[info.name] = info
end

-- ----------------------------------------------------------------------------
-- Lodged entries
-- ----------------------------------------------------------------------------
local function IsShard(entry)
	if not istable(entry) then return false end
	if entry.GlassShard then return true end
	if entry.takeent == SHARD_WEAPON or entry.takeent == SHARD_WEAPON2 then return true end
	return isstring(entry.model) and string.find(entry.model, "glass", 1, true) ~= nil
end

local function CountShards(org)
	local lodged = org and org.LodgedEntities
	if not lodged then return 0 end
	local count = 0
	for i = 1, #lodged do
		if IsShard(lodged[i]) then count = count + 1 end
	end
	return count
end

-- the client merges this into the organism it already has (cl_statistics.lua)
local function SendLodged(org)
	if not IsValid(org.owner) then return end
	net.Start("organism_send")
		net.WriteTable({ LodgedEntities = org.LodgedEntities or {}, owner = org.owner })
		net.WriteBool(true)
		net.WriteBool(false)
		net.WriteBool(false)
		net.WriteBool(true)
	net.Broadcast()
end

local function ShardBone(body, entry)
	if entry.LodgedBone and body:LookupBone(entry.LodgedBone) then return entry.LodgedBone end
	local bone = body:TranslatePhysBoneToBone(entry.PhysBoneID or 0)
	local name = bone and bone >= 0 and body:GetBoneName(bone)
	if not name or name == "" or name == "__INVALIDBONE__" then return "ValveBiped.Bip01_Spine2" end
	return name
end

local function AddWound(org, severity, lPos, lAng, boneName)
	local owner = org.owner
	if not IsValid(owner) or not owner.organism or not owner.organism.wounds then return end
	hg.organism.AddWoundManual(owner, severity, lPos, lAng, boneName, CurTime())
end

local function AddPain(org, amount)
	if org.painadd and not org.superfighter then org.painadd = math.min(org.painadd + amount, 150) end
end

local function TellVictim(org, mode, count)
	local ply = org.owner
	if not (IsValid(ply) and ply:IsPlayer() and ply:Alive()) or org.otrub then return end
	net.Start("hg_glass_shards_stuck")
		net.WriteUInt(mode, 2)
		net.WriteUInt(math.Clamp(count, 1, MAX_SHARDS), 4)
	net.Send(ply)
end

local function Glass(ent, vol)
	ent:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", vol or 70, math.random(95, 110))
end

-- ----------------------------------------------------------------------------
-- Glass that broke
-- ----------------------------------------------------------------------------
-- broken bottles and shards on the floor must not cut bodies sliding past
local function IsPane(mins, maxs)
	local d = { maxs.x - mins.x, maxs.y - mins.y, maxs.z - mins.z }
	table.sort(d)
	return d[3] >= 32 and d[2] >= 8
end

local function IsWindow(ent)
	local class = ent:GetClass()
	if class == "func_breakable_surf" then return true end
	local model = ent:GetModel()
	local glassModel = isstring(model) and string.find(string.lower(model), "glass", 1, true) ~= nil
	if class == "func_breakable" then
		return (ent.GetMaterialType and ent:GetMaterialType() == MAT_GLASS) or glassModel
	end
	return glassModel and class ~= "prop_ragdoll" and not ent:IsWeapon() and not ent:IsPlayer()
end

local function IsBroken(ent)
	if not IsValid(ent) then return true end
	if ent:GetClass() == "func_breakable_surf" and ent:GetInternalVariable("m_bIsBroken") == true then return true end
	return ent:Health() <= 0 and ent:GetMaxHealth() > 0
end

local breaks = {}

local function Remember(ent)
	local mins, maxs = ent:WorldSpaceAABB()
	if not isvector(mins) or not isvector(maxs) or not IsPane(mins, maxs) then return end

	local now = CurTime()
	for i = #breaks, 1, -1 do
		local b = breaks[i]
		if now - b.time > REMEMBER_TIME then
			table.remove(breaks, i)
		elseif b.mins:DistToSqr(mins) < 1 and b.maxs:DistToSqr(maxs) < 1 then
			return -- the same window, reported by another hook
		end
	end

	breaks[#breaks + 1] = { mins = mins, maxs = maxs, time = now }
	if #breaks > 32 then table.remove(breaks, 1) end
end

-- Only brushes count when they vanish: a glass prop also disappears through
-- cleanups. Real prop breaks come through PropBreak.
hook.Add("EntityRemoved", "HG_WindowGlassShards_RememberBreak", function(ent, fullUpdate)
	if fullUpdate or not IsValid(ent) then return end
	local class = ent:GetClass()
	if class ~= "func_breakable_surf" and class ~= "func_breakable" then return end
	if IsWindow(ent) then Remember(ent) end
end)

hook.Add("PropBreak", "HG_WindowGlassShards", function(_, ent)
	if IsValid(ent) and IsWindow(ent) then Remember(ent) end
end)

-- func_breakable_surf stays in the world after shattering
hook.Add("PostEntityTakeDamage", "HG_WindowGlassShards_Break", function(ent, _, took)
	if not took or not IsValid(ent) then return end
	local class = ent:GetClass()
	if class ~= "func_breakable_surf" and class ~= "func_breakable" then return end
	if IsWindow(ent) and IsBroken(ent) then Remember(ent) end
end)

hook.Add("PostCleanupMap", "HG_WindowGlassShards", function() breaks = {} end)

-- ----------------------------------------------------------------------------
-- Did the body go through it
-- ----------------------------------------------------------------------------
local function HitsBox(p, mins, maxs)
	local dx = math.max(mins.x - p.x, 0, p.x - maxs.x)
	local dy = math.max(mins.y - p.y, 0, p.y - maxs.y)
	local dz = math.max(mins.z - p.z, 0, p.z - maxs.z)
	return dx * dx + dy * dy <= CONTACT_REACH * CONTACT_REACH and dz <= CONTACT_HEIGHT
end

-- swept, so a fast body cannot jump over a thin pane between two checks
local function Crosses(from, to, mins, maxs)
	local steps = math.Clamp(math.ceil(from:Distance(to) / (CONTACT_REACH * 0.5)), 1, 12)
	for i = 0, steps do
		if HitsBox(LerpVector(i / steps, from, to), mins, maxs) then return true end
	end
	return false
end

-- Speed INTO the pane. Falling past a window, or sliding along it, is not going
-- through it; dropping through a skylight is. A pane standing at an angle has a
-- thick box, there the whole speed counts.
local function SpeedInto(vel, mins, maxs)
	local size = maxs - mins
	local thin = math.min(size.x, size.y, size.z)
	if thin > 12 then return size.z == thin and vel:Length() or vel:Length2D() end
	if thin == size.x then return math.abs(vel.x) end
	if thin == size.y then return math.abs(vel.y) end
	return math.abs(vel.z)
end

local function Pelvis(rag)
	local bone = rag:LookupBone("ValveBiped.Bip01_Pelvis")
	local index = bone and rag:TranslateBoneToPhysBone(bone)
	local phys = rag:GetPhysicsObjectNum(index and index >= 0 and index or 0)
	return IsValid(phys) and phys or nil
end

-- ----------------------------------------------------------------------------
-- Sticking shards in
-- ----------------------------------------------------------------------------
local function Exempt(org)
	return org.godmode or org.superfighter or org.alive == false
end

-- parts near the glass catch most of it; armour and missing limbs catch none
local function PickBone(body, org, from, only)
	if istable(only) then only = only.bone end
	local owner = org.owner
	local armors = IsValid(owner) and owner.armors or body.armors or {}
	local pool, total = {}, 0

	for _, info in ipairs(BONES) do
		local bone = body:LookupBone(info.name)
		local gone = info.limb and org[info.limb .. "amputated"] and (not org[info.limb .. "cut"] or hg.BoneLost(org, info.name))
			or (info.group == HITGROUP_HEAD and (org.headamputated or body.headexploded or body.noHead))
		local matrix = bone and not gone and body:GetBoneMatrix(bone)
		if only and info.name ~= only then matrix = nil end
		if matrix then
			local weight = info[2]
			local worn = info.slot and armors[info.slot]
			if worn and worn ~= "" then weight = weight * 0.15 end
			if from then weight = weight / (1 + matrix:GetTranslation():DistToSqr(from) / 500) end
			total = total + weight
			pool[#pool + 1] = { bone, info, weight, matrix }
		end
	end
	if total <= 0 then return end

	local roll = math.Rand(0, total)
	for i = 1, #pool do
		roll = roll - pool[i][3]
		if roll <= 0 or i == #pool then return pool[i][1], pool[i][2], pool[i][4] end
	end
end

-- a point on the skin of that part, on the side the glass was
local function SkinPoint(body, bone, matrix, from)
	local out = VectorRand()
	if from then
		local toward = from - matrix:GetTranslation()
		if toward:LengthSqr() > 1 then out = toward:GetNormalized() + out:GetNormalized() * 0.7 end
	end
	if out:LengthSqr() < 0.01 then out = Vector(0, 0, 1) end
	out:Normalize()

	local lDir = WorldToLocal(matrix:GetTranslation() + out, angle_zero, matrix:GetTranslation(), matrix:GetAngles())
	lDir:Normalize()

	local set = body:GetHitboxSet() or 0
	for i = 0, (body:GetHitBoxCount(set) or 0) - 1 do
		if body:GetHitBoxBone(i, set) == bone then
			local mins, maxs = body:GetHitBoxBounds(i, set)
			if mins and maxs then
				local half, t = (maxs - mins) * 0.5, math.huge
				for axis = 1, 3 do
					local d = math.abs(lDir[axis])
					if d > 0.001 then t = math.min(t, half[axis] / d) end
				end
				-- slightly inside the box: boxes are a little fatter than the body
				if t < 64 then return (mins + maxs) * 0.5 + lDir * (t * 0.85), lDir, out end
			end
		end
	end
	return lDir * 3, lDir, out
end

local function RollCount(org, speed)
	-- the first always lands, then one more for as long as the roll succeeds.
	-- Faster crashes give better odds; low karma gets all 15 about 1 time in 10.
	local owner = org.owner
	local lowKarma = IsValid(owner) and owner:IsPlayer() and (tonumber(owner.Karma) or 100) < 40
	local decay = lowKarma and 0.85 or Lerp(math.Clamp((speed - MIN_SPEED) / (FULL_SPEED - MIN_SPEED), 0, 1), 0.45, 0.65)

	local count = 1
	while count < MAX_SHARDS and math.random() < decay do count = count + 1 end
	return count
end

-- body: the entity with the bones; org: its organism; speed: how fast it hit;
-- from: a point on the glass (optional); count: fixed number; only: this bone and no other
-- (a bottle in the face, homigrad/sh_bottle_break.lua), or { bone =, pos =, ang =, scale = }: just there
function hg.CutGlassShards(body, org, speed, from, count, only)
	if not IsValid(body) or not org or not (hg.organism and hg.organism.AddWoundManual) then return 0 end
	if Exempt(org) then return 0 end

	speed = tonumber(speed) or 300
	local hard = math.Clamp((speed - MIN_SPEED) / (FULL_SPEED - MIN_SPEED), 0, 1)
	count = math.Clamp(count or RollCount(org, speed), 1, MAX_SHARDS)
	count = math.min(count, MAX_IN_BODY - CountShards(org))

	body.hgShardCooldownEnd = CurTime() + EVENT_COOLDOWN
	if count <= 0 then return 0 end

	org.LodgedEntities = org.LodgedEntities or {}

	local done, pain, wrist = 0, 0, nil
	for _ = 1, count do
		local bone, info, matrix = PickBone(body, org, from, only)
		if not bone then break end
		local lPos, lDir, out = SkinPoint(body, bone, matrix, from)

		-- pointing into the body, turned at random round its own length
		local _, lAng = WorldToLocal(vector_origin, (-out):Angle(), vector_origin, matrix:GetAngles())
		lAng:RotateAroundAxis(lAng:Forward(), math.Rand(-180, 180))
		local place = istable(only) and only or nil
		if place then lPos, lAng = place.pos + VectorRand() * (done > 0 and 1.2 or 0), done > 0 and place.ang + AngleRand() * 0.12 or place.ang end

		local severity = math.Rand(2, 5) + 5 * hard * math.random()
		AddWound(org, severity, lPos, lDir:Angle(), info.name)
		pain = pain + math.Rand(3, 6) + 4 * hard

		org.LodgedEntities[#org.LodgedEntities + 1] = {
			PhysBoneID = body:TranslateBoneToPhysBone(bone),
			LodgedBone = info.name,
			OffsetPos = lPos,
			OffsetAng = lAng,
			model = SHARD_MODEL,
			scale = place and place.scale * math.Rand(0.8, 1.15) or SHARD_SCALE,
			takeent = SHARD_WEAPON,
			GlassShard = true,
			Bottle = place and true or nil,
			OutDir = place and place.out or nil,
		}
		done = done + 1

		if done <= MAX_MARKS and ABL and ABL.AddCut then
			ABL.AddCut(body, bone, lPos, -out, 6 + severity * 2, severity, info.group)
		end
		if info.wrist then wrist = info.wrist end
	end
	if done <= 0 then return 0 end

	AddPain(org, math.min(pain, PAIN_CAP))
	if org.fearadd then org.fearadd = org.fearadd + 0.3 end

	-- a piece in the forearm or hand can open the wrist (sh_arm_artery.lua)
	local owner = org.owner
	if wrist and hg.SeverWristArtery and IsValid(owner) and owner:IsPlayer() and owner:Alive()
		and math.random() < 0.08 + 0.12 * hard then
		local hand = body:LookupBone("ValveBiped.Bip01_" .. wrist .. "_Hand")
		local pos = hand and body:GetBonePosition(hand)
		if pos then hg.SeverWristArtery(owner, wrist, { pos = pos }) end
	end

	SendLodged(org)
	Glass(body)
	TellVictim(org, 0, done)

	return done
end

-- ----------------------------------------------------------------------------
-- Going through windows
-- ----------------------------------------------------------------------------
local function NearestOnBox(p, mins, maxs)
	return Vector(math.Clamp(p.x, mins.x, maxs.x), math.Clamp(p.y, mins.y, maxs.y), math.Clamp(p.z, mins.z, maxs.z))
end

-- Called by the damage code when a body damages a glass brush by hitting it
-- (tier_1/sv_input.lua). True: handled here, instead of the plain deep wound.
function hg.GlassBodyImpact(body, glass)
	if not cvEnable:GetBool() or not IsValid(body) or not body:IsRagdoll() then return false end
	local org = body.organism
	local owner = org and org.owner
	if not (IsValid(owner) and owner:IsPlayer() and owner:Alive() and owner.FakeRagdoll == body) then return false end
	if Exempt(org) or (body.hgShardCooldownEnd or 0) > CurTime() then return true end

	local phys = Pelvis(body)
	if not phys then return false end
	local mins, maxs = glass:WorldSpaceAABB()
	local speed = math.max(SpeedInto(phys:GetVelocity(), mins, maxs), SpeedInto(body.hgShardLastVel or vector_origin, mins, maxs))
	local from = NearestOnBox(phys:GetPos(), mins, maxs)

	-- the glass only breaks after this call
	timer.Simple(0, function()
		if not IsValid(body) or not IsValid(owner) or not owner:Alive() then return end
		if (body.hgShardCooldownEnd or 0) > CurTime() then return end
		if speed >= MIN_SPEED and IsBroken(glass) then
			hg.CutGlassShards(body, org, speed, from)
		elseif IsBroken(glass) or speed >= MIN_SPEED then
			-- cracked it, or fell through slowly: a shallow cut, nothing stays in
			local bone, info, matrix = PickBone(body, org, from)
			if not bone then return end
			body.hgShardCooldownEnd = CurTime() + 1
			local lPos, lDir, out = SkinPoint(body, bone, matrix, from)
			AddWound(org, math.Rand(3, 7), lPos, lDir:Angle(), info.name)
			AddPain(org, math.Rand(3, 7))
			if ABL and ABL.AddCut then ABL.AddCut(body, bone, lPos, -out, 10, 4, info.group) end
		end
	end)

	return true
end

local function CheckBody(ply, rag, now)
	local phys = Pelvis(rag)
	if not phys then return end

	local pos, vel = phys:GetPos(), phys:GetVelocity()
	local lastPos, lastVel = rag.hgShardLastPos, rag.hgShardLastVel
	rag.hgShardLastPos, rag.hgShardLastVel = pos, vel

	if #breaks == 0 or not ply:Alive() or (rag.hgShardCooldownEnd or 0) > now then return end
	local org = ply.organism
	if not org or Exempt(org) then return end

	-- a teleport is not a flight through everything in between
	if not lastPos or lastPos:DistToSqr(pos) > 256 * 256 then lastPos = pos end

	for i = #breaks, 1, -1 do
		local b = breaks[i]
		if now - b.time > REMEMBER_TIME then
			table.remove(breaks, i)
		else
			-- the glass takes speed away, so the check before counts as well
			local speed = math.max(SpeedInto(vel, b.mins, b.maxs), SpeedInto(lastVel or vel, b.mins, b.maxs))
			if speed >= MIN_SPEED and Crosses(lastPos, pos, b.mins, b.maxs) then
				hg.CutGlassShards(rag, org, speed, NearestOnBox(pos, b.mins, b.maxs))
				return
			end
		end
	end
end

timer.Create("HG_WindowGlassShards", CHECK_INTERVAL, 0, function()
	if not cvEnable:GetBool() then return end
	local now = CurTime()
	for ply, rag in pairs(hg.ragdollFake or {}) do
		if IsValid(ply) and IsValid(rag) then CheckBody(ply, rag, now) end
	end
end)

-- ----------------------------------------------------------------------------
-- Pulling them out
-- ----------------------------------------------------------------------------
local function LastShard(org)
	local lodged = org and org.LodgedEntities
	if not lodged then return end
	for i = #lodged, 1, -1 do
		if IsShard(lodged[i]) then return i end
	end
end

local function GiveShard(ply, class)
	class = class or SHARD_WEAPON
	if not ply:HasWeapon(class) then ply:Give(class) return end
	local shard = ents.Create(class)
	if not IsValid(shard) then return end
	shard:SetPos(ply:EyePos() + ply:GetAimVector() * 8)
	shard:SetAngles(AngleRand(-180, 180))
	shard.IsSpawned = true
	shard:Spawn()
end

-- fixer: whoever pulls (gets the shard); body: what it is pulled out of
function hg.RemoveGlassShard(fixer, body, careful)
	if not IsValid(body) then return false end
	local org = body.organism
	local index = LastShard(org)
	if not index then return false end

	local entry = table.remove(org.LodgedEntities, index)
	local lPos = isvector(entry.OffsetPos) and entry.OffsetPos or vector_origin
	local lDir = lPos:LengthSqr() > 0.01 and lPos:GetNormalized() or Vector(0, 0, 1)

	-- the wound opens where the shard was, not somewhere else on the bone
	AddWound(org, careful and math.Rand(2, 5) or math.Rand(10, 18), lPos, lDir:Angle(), ShardBone(body, entry))
	AddPain(org, careful and math.Rand(2, 5) or math.Rand(8, 16))

	if IsValid(fixer) and fixer:IsPlayer() and fixer:Alive() then
		GiveShard(fixer, entry.takeent)
		fixer:EmitSound("snd_jack_hmcd_knifehit.wav", 55, math.random(90, 110))
	end

	SendLodged(org)
	TellVictim(org, 1, 1)
	return true
end

local function CanUseHands(ply)
	local org = ply.organism
	if not ply:Alive() or not org or org.otrub or not org.canmove then return false end
	if ply:GetNetVar("handcuffed", false) then return false end
	return not (org.larmamputated and org.rarmamputated)
end

local function InReach(ply, body)
	return body == ply or body == ply.FakeRagdoll
		or body:WorldSpaceCenter():DistToSqr(ply:EyePos()) <= TAKE_RANGE * TAKE_RANGE
end

-- your own shards sit on the same organism whether you stand or lie down
local function OwnBody(ply)
	return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
end

local function LookedAtBody(ply)
	local tr = hg.eyeTrace(ply, TAKE_RANGE)
	local ent = tr and tr.Entity
	if not IsValid(ent) or not ent.organism or ent == ply or ent == ply.FakeRagdoll then return end
	return ent
end

local function StopCareful(ply, msg)
	ply.hgShardCareful = nil
	if msg then ply:Notify(msg, 1, "glass_careful") end
end

concommand.Add("hg_removeglassshard", function(ply, _, args)
	if not IsValid(ply) or not CanUseHands(ply) then return end
	if (ply.hgShardTakeTime or 0) > CurTime() or ply.hgShardCareful then return end

	local body = tonumber(args[2]) == 1 and LookedAtBody(ply) or nil
	if tonumber(args[2]) ~= 1 then body = OwnBody(ply) end
	if not IsValid(body) or not InReach(ply, body) or not LastShard(body.organism) then return end

	ply.hgShardTakeTime = CurTime() + TAKE_COOLDOWN
	if tonumber(args[3]) ~= 1 then
		hg.RemoveGlassShard(ply, body, false)
		return
	end

	ply.hgShardCareful = {
		body = body, org = body.organism, done = CurTime() + CAREFUL_TIME,
		pos = ply:GetPos(), bodyPos = body:GetPos(), hit = body.organism.lasthit,
	}
	ply:Notify("Slowly.. hold still..", 1, "glass_careful")
end)

local function CarefulTick(ply, now)
	local job = ply.hgShardCareful
	local body = job.body
	if not CanUseHands(ply) then StopCareful(ply) return end
	if not IsValid(body) or body.organism ~= job.org or not InReach(ply, body) then StopCareful(ply) return end

	local limit = CAREFUL_MOVE * CAREFUL_MOVE
	if ply:GetPos():DistToSqr(job.pos) > limit or body:GetPos():DistToSqr(job.bodyPos) > limit
		or job.org.lasthit ~= job.hit then
		StopCareful(ply, "It slipped.. I have to hold still.")
		return
	end

	if now < job.done then return end
	StopCareful(ply)
	hg.RemoveGlassShard(ply, body, true)
	ply.hgShardTakeTime = now + TAKE_COOLDOWN
end

-- ----------------------------------------------------------------------------
-- Every player: finishing a careful pull, E on a downed body, pain
-- ----------------------------------------------------------------------------
local function LegShard(org)
	for _, entry in ipairs(org.LodgedEntities) do
		if IsShard(entry) then
			local info = entry.LodgedBone and BONE_INFO[entry.LodgedBone]
			if info and info.leg then return entry end
		end
	end
end

local function PainTick(ply, org)
	local count = CountShards(org)
	if count <= 0 or org.otrub then return end

	-- fifteen pieces do not hurt fifteen times as much as one
	AddPain(org, math.Rand(0.6, 1.6) * count ^ 0.6)

	-- walking on a leg with glass in it works the piece around in the wound
	if IsValid(ply.FakeRagdoll) or not ply:OnGround() or ply:GetVelocity():Length2D() < 90 then return end
	local entry = LegShard(org)
	if not entry then return end
	AddPain(org, math.Rand(2, 4))
	AddWound(org, math.Rand(1, 2.5), entry.OffsetPos, entry.OffsetPos:Angle(), entry.LodgedBone)
	ply:Notify("The glass is cutting deeper every step..", 40, "glass_leg")
end

hook.Add("Player Think", "HG_GlassShards", function(ply, now)
	if not IsValid(ply) or not ply:Alive() then return end
	now = now or CurTime()

	if ply.hgShardCareful then CarefulTick(ply, now) end

	if (ply.hgShardPainTime or 0) <= now then
		ply.hgShardPainTime = now + PAIN_TICK
		local org = ply.organism
		if org and org.LodgedEntities and org.LodgedEntities[1] then PainTick(ply, org) end
	end

	-- E on somebody lying down. Knives and arrows come first, they have their own
	-- handling on the same key.
	if not ply:KeyPressed(IN_USE) or (ply.hgShardTakeTime or 0) > now or ply.hgShardCareful then return end
	if IsValid(ply.FakeRagdoll) or not CanUseHands(ply) then return end
	local body = LookedAtBody(ply)
	if not body or not InReach(ply, body) or not LastShard(body.organism) then return end
	if body:IsPlayer() or hg.Pullout and hg.Pullout.pulls[ply] then return end
	if hg.BestArrowToTake and hg.BestArrowToTake(body) then return end

	ply.hgShardTakeTime = now + TAKE_COOLDOWN
	hg.RemoveGlassShard(ply, body, false)
end)

-- a severed limb takes its glass with it
hook.Add("OnAmputateLimb", "HG_GlassShards", function(org, _, limb)
	local lodged = org and org.LodgedEntities
	if not lodged then return end
	local changed = false
	for i = #lodged, 1, -1 do
		local info = IsShard(lodged[i]) and lodged[i].LodgedBone and BONE_INFO[lodged[i].LodgedBone]
		if info and info.limb == limb then
			table.remove(lodged, i)
			changed = true
		end
	end
	if changed then SendLodged(org) end
end)

hook.Add("PlayerDeath", "HG_GlassShards", function(ply) ply.hgShardCareful = nil end)

-- ----------------------------------------------------------------------------
-- Admin tests
-- ----------------------------------------------------------------------------
local function MayTest(ply)
	return IsValid(ply) and (game.SinglePlayer() or ply:IsAdmin()) and ply:Alive() and ply.organism ~= nil
end

-- glassshards_test [count] [speed]
concommand.Add("glassshards_test", function(ply, _, args)
	if not MayTest(ply) then return end
	local body = OwnBody(ply)
	local from = body:WorldSpaceCenter() + ply:GetForward() * 30
	local count = tonumber(args[1])
	local n = hg.CutGlassShards(body, ply.organism, tonumber(args[2]) or 350, from, count and math.floor(count) or nil)
	ply:ChatPrint("glassshards_test: " .. n .. " stuck, " .. CountShards(ply.organism) .. " in the body")
end)

concommand.Add("glassshards_clear", function(ply)
	if not MayTest(ply) then return end
	local org = ply.organism
	for i = #(org.LodgedEntities or {}), 1, -1 do
		if IsShard(org.LodgedEntities[i]) then table.remove(org.LodgedEntities, i) end
	end
	SendLodged(org)
	ply:ChatPrint("glassshards_clear: done")
end)
