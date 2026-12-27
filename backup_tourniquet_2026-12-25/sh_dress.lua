-- Bandaging, done with the hands.
--
-- One press bandages the worst wound there is, on the part of the body it is on; the next
-- press does the next one. The end of the bandage is pulled out with the teeth and the roll
-- goes round the limb, once for every turn of cloth that ends up on it: an arm is held out
-- and wound with the other hand, everything else is wound with both, from hand to hand.
-- A leg can only be reached crouched or on the floor.
--
-- With hg_bandage_minigame 1 (their own setting, off by default) they turn the roll
-- themselves (cl_dress_game.lua) and the hands follow; otherwise the hands do it alone.
--
-- hg.Dress.Begin(wep, ply, target)  server: start, or stop if one is going on
-- hg.Dress.Stop(ply)                server
-- hg.Dress.ZoneOf(wound), ZoneOfBone(bone), Names[zone]
-- The cloth on the body: cl_bandage_wraps.lua.

hg = hg or {}
hg.Dress = hg.Dress or {}
local D = hg.Dress

local IsValid, CurTime = IsValid, CurTime
local sin, cos, clamp, pi, max, min, abs = math.sin, math.cos, math.Clamp, math.pi, math.max, math.min, math.abs
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function K(t, a, b) return E((t - a) / (b - a)) end

---------------------------------------------------------------------------
-- the parts of a body
---------------------------------------------------------------------------
D.List = { "head", "neck", "chest", "belly", "lupper", "lfore", "lwrist", "lhand", "rupper", "rfore", "rwrist", "rhand", "lthigh", "lcalf", "lankle", "rthigh", "rcalf", "rankle" }
D.Names = { head = "head", neck = "neck", chest = "chest", belly = "stomach",
	lupper = "left upper arm", lfore = "left forearm", lwrist = "left wrist", lhand = "left hand",
	rupper = "right upper arm", rfore = "right forearm", rwrist = "right wrist", rhand = "right hand",
	lthigh = "left thigh", lcalf = "left shin", lankle = "left ankle",
	rthigh = "right thigh", rcalf = "right shin", rankle = "right ankle" }
D.Id = {}
for i, z in ipairs(D.List) do D.Id[z] = i end

-- arm: whose arm it is, leg: needs reaching down, limb: the bone that can be broken there
local INFO = {}
for _, z in ipairs(D.List) do
	local side = z ~= "head" and z:sub(1, 1)
	local rest = z:sub(2)
	local arm = (rest == "upper" or rest == "fore" or rest == "wrist" or rest == "hand") and side
	local leg = (rest == "thigh" or rest == "calf" or rest == "ankle") and side
	INFO[z] = { arm = arm and arm:upper() or nil, leg = leg and leg:upper() or nil, open = arm and rest ~= "upper" or false,
		broken = z == "head" and "skull" or z == "chest" and "chest" or arm and arm .. "arm" or leg and leg .. "leg" or nil }
end
D.Info = INFO

local BONES = { Head1 = "head", Neck1 = "neck", Spine4 = "chest", Spine2 = "chest", L_Clavicle = "chest", R_Clavicle = "chest", Spine1 = "belly", Spine = "belly", Pelvis = "belly" }
for _, s in ipairs({ "L", "R" }) do
	local k = s:lower()
	BONES[s .. "_UpperArm"], BONES[s .. "_Bicep"], BONES[s .. "_Shoulder"] = k .. "upper", k .. "upper", k .. "upper"
	BONES[s .. "_Forearm"], BONES[s .. "_Elbow"], BONES[s .. "_Ulna"] = k .. "fore", k .. "fore", k .. "fore"
	BONES[s .. "_Wrist"], BONES[s .. "_Hand"] = k .. "wrist", k .. "hand"
	BONES[s .. "_Thigh"], BONES[s .. "_Calf"], BONES[s .. "_Foot"], BONES[s .. "_Toe0"] = k .. "thigh", k .. "calf", k .. "ankle", k .. "ankle"
end

function D.ZoneOfBone(name)
	if not isstring(name) then return end
	name = name:gsub("^ValveBiped%.Bip01_", "")
	return BONES[name] or name:find("^L_Finger") and "lhand" or name:find("^R_Finger") and "rhand" or nil
end

-- { how bad, where on the bone, angle, bone, when }
function D.ZoneOf(wound, ent)
	local bone = wound[4]
	if isnumber(bone) and IsValid(ent) then bone = ent:GetBoneName(bone) end
	local zone = D.ZoneOfBone(bone)
	if not zone then return "belly" end
	local x = isvector(wound[2]) and wound[2].x or 0
	if x > 7.4 and (zone == "lfore" or zone == "rfore") then return zone:sub(1, 1) .. "wrist" end
	if x > 11 and (zone == "lcalf" or zone == "rcalf") then return zone:sub(1, 1) .. "ankle" end
	return zone
end

local BROKEN = 11 -- a broken bone counts as a wound of this size

local function IsBroken(org, what)
	if not what then return false end
	if what == "skull" then return (org.skull or 0) >= 0.6 end
	if what ~= "chest" and org[what .. "amputated"] then return false end
	return org[what] == 1
end

-- what there is to do: zone -> how much
function D.Load(org, ent, wounds)
	local list = {}
	for _, w in ipairs(wounds or org.wounds or {}) do
		local n = tonumber(w[1]) or 0
		if n > 0.05 then
			local z = D.ZoneOf(w, ent)
			list[z] = (list[z] or 0) + n
		end
	end
	for _, z in ipairs({ "head", "chest", "lfore", "rfore", "lthigh", "rthigh" }) do
		local limb = INFO[z].broken
		if IsBroken(org, limb) then
			-- on the part of it that is already hurt, if there is one
			local at
			for zone in pairs(list) do if INFO[zone].broken == limb then at = zone break end end
			list[at or z] = (list[at or z] or 0) + BROKEN
		end
	end
	return list
end

function D.Turns(load) return clamp(math.ceil(load / 7) + 1, 2, 7) end

-- the moments of it: the end is pulled out, the turns, the end is torn off
D.PULL, D.FIN = 1.25, 0.9
local PULL, FIN = D.PULL, D.FIN

local TEXT = "weapons/nmrih/items/bandage/"
local SND = {
	take = { "weapons/eft/bandage/item_bandage_01_open.wav" },
	unroll = { TEXT .. "bandage_unravel_01.wav", TEXT .. "bandage_unravel_02.wav" },
	round = { "weapons/nmrih/items/clothes_generic_foley_01.wav", "weapons/nmrih/items/clothes_generic_foley_02.wav", "weapons/nmrih/items/clothes_generic_foley_03.wav",
		"weapons/nmrih/items/clothes_generic_foley_04.wav", "weapons/nmrih/items/clothes_generic_foley_05.wav" },
	pull = { "ground_control/player/bandage1.mp3", "ground_control/player/bandage2.mp3", "ground_control/player/bandage3.mp3" },
	rip = { TEXT .. "bandage_unravel_02.wav" },
	pat = { "weapons/zmirli/shared/cloth_soft1.wav", "weapons/zmirli/shared/cloth_soft2.wav", "weapons/zmirli/shared/cloth_soft3.wav" },
}
D.Sounds = SND
for _, list in pairs(SND) do for _, s in ipairs(list) do util.PrecacheSound(s) end end

function D.Is(ply) return ply.hgDress ~= nil end

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	util.AddNetworkString("hg_dress")
	util.AddNetworkString("hg_dress_p")
	local going = {}

	local function Sound(ply, kind, lvl, pitch, vol)
		local list = SND[kind]
		local at = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		at:EmitSound(list[math.random(#list)], lvl or 58, (pitch or 100) + math.random(-5, 5), vol or 0.7)
	end

	local function Body(ent)
		if ent:IsPlayer() then return IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent end
		return ent
	end

	local function Near(ply, body)
		local own = Body(ply)
		return body == own or body:WorldSpaceCenter():DistToSqr(own:WorldSpaceCenter()) < 95 * 95
	end

	local function Fit(ply, wep, target)
		if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.organism.otrub then return false end
		if ply:GetNetVar("handcuffed", false) or ply.organism.larmamputated and ply.organism.rarmamputated then return false end
		if not IsValid(wep) or wep:GetOwner() ~= ply or ply:GetActiveWeapon() ~= wep or IsValid(wep:GetNWEntity("fakeGun")) then return false end
		return IsValid(target) and target.organism ~= nil and Near(ply, Body(target))
	end

	-- can they get down to a leg?
	local function LowEnough(ply) return ply:Crouching() or IsValid(ply.FakeRagdoll) or ply:InVehicle() end
	local function TooFar(ply, zone)
		if (ply.hgDressTold or 0) > CurTime() then return end
		ply.hgDressTold = CurTime() + 1.6
		ply:Notify("I can't reach my " .. D.Names[zone] .. " like this. I have to crouch or get down.", 3)
	end

	local function Tell(ply, s, only)
		net.Start("hg_dress")
		net.WriteEntity(ply)
		net.WriteUInt(s and D.Id[s.zone] or 0, 5)
		if s then
			net.WriteEntity(s.target)
			net.WriteUInt(s.turns, 3)
			net.WriteBool(s.mini)
			net.WriteFloat(s.per)
			net.WriteFloat(CurTime() - s.at)
			net.WriteUInt(s.under, 3)
			net.WriteUInt(clamp(math.Round(s.load), 0, 255), 8)
		end
		if only then net.Send(only) else net.SendPVS(Body(ply):GetPos()) end
	end

	-- the cloth stays on the body, whoever it is lying on at the moment
	local function Show(target, zone, turns)
		local org = target.organism
		local all = { target }
		local owner = org and org.owner
		if IsValid(owner) and owner ~= target and (not owner:IsPlayer() or owner.organism == org) then all[#all + 1] = owner end
		for _, e in ipairs({ target, owner }) do
			if IsValid(e) and e:IsPlayer() and IsValid(e.FakeRagdoll) and not table.HasValue(all, e.FakeRagdoll) then all[#all + 1] = e.FakeRagdoll end
		end
		for _, e in ipairs(all) do
			e.bandaged_limbs = e.bandaged_limbs or {}
			local was = e.bandaged_limbs[zone]
			e.bandaged_limbs[zone] = clamp(max(isnumber(was) and was + 1 or 0, turns), 2, 7)
			e:SetNetVar("bandaged_limbs", table.Copy(e.bandaged_limbs))
		end
	end

	-- so much of the bandage goes on the wounds there, the worst one first
	local function Dose(s, much)
		local org = s.target.organism
		if not org or much <= 0 then return end
		local left = much
		local list = {}
		for _, w in ipairs(org.wounds or {}) do if D.ZoneOf(w, Body(s.target)) == s.zone then list[#list + 1] = w end end
		table.sort(list, function(a, b) return a[1] > b[1] end)
		for _, w in ipairs(list) do
			local n = min(w[1], left)
			w[1] = w[1] - n
			left = left - n
			org.bleed = max((org.bleed or 0) - n, 0)
			org.avgpain = max((org.avgpain or 0) - n / 4, 0)
			if left <= 0.001 then break end
		end
		for i = #(org.wounds or {}), 1, -1 do if org.wounds[i][1] <= 0.05 then table.remove(org.wounds, i) end end
		if IsValid(org.owner) then org.owner:SetNetVar("wounds", org.wounds) end
		s.wep.modeValues[1] = max(s.wep.modeValues[1] - (much - left), 0)
		s.wep:SetNetVar("modeValues", s.wep.modeValues)
	end

	-- a splint of sorts: takes a good piece of the roll
	local function Splint(s, ply)
		local org, wep = s.target.organism, s.wep
		local what = INFO[s.zone].broken
		if not IsBroken(org, what) then return end
		local cost = 25 * (hg.occs and hg.occs.DoctorMedCost(ply) or 1)
		if wep.modeValues[1] < cost then
			ply:Notify("Not enough bandage left to keep the bone in place.", 3)
			return
		end
		if what == "skull" then org.skull, org.bandagedskull = 0.59, true else org[what] = org[what] - 0.05 end
		org.avgpain = max((org.avgpain or 0) - 7, 0)
		wep.modeValues[1] = wep.modeValues[1] - cost
		wep:SetNetVar("modeValues", wep.modeValues)
	end

	function D.Stop(ply, how)
		local s = going[ply]
		if not s then return end
		going[ply] = nil
		if IsValid(ply) then
			ply.hgDress = nil
			ply.hgDressNext = CurTime() + 0.45
			Tell(ply)
		end
		if not IsValid(s.target) or not s.target.organism then return end
		local wep = s.wep
		if how ~= "done" then
			-- what is on stays on
			if s.p >= 0.9 then Show(s.target, s.zone, math.floor(s.p + 0.1) + 1) end
			return
		end
		Show(s.target, s.zone, s.turns)
		if not IsValid(wep) or not IsValid(ply) then return end
		Splint(s, ply)
		if wep.poisoned2 then
			s.target.organism.poison4 = CurTime()
			wep.poisoned2 = nil
		end
		if wep.PostHeal then wep:PostHeal(Body(s.target), wep.mode) end
		if wep.modeValues[1] < 0.5 then
			wep.modeValues[1] = 0
			if wep.ShouldDeleteOnFullUse then
				ply:SelectWeapon("weapon_hands_sh")
				wep:Remove()
			end
		end
	end

	-- the wound they look at on somebody else, else the worst one
	local function Pick(ply, target, load, aimed)
		local best, much
		for z, n in pairs(load) do if not much or n > much then best, much = z, n end end
		if not aimed or not best then return best end
		local body = Body(target)
		local near
		for _, w in ipairs(target.organism.wounds or {}) do
			local id = isnumber(w[4]) and w[4] or w[4] and body:LookupBone(w[4])
			local pos = id and body:GetBonePosition(id)
			if pos and isvector(w[2]) then
				local d = pos:DistToSqr(aimed)
				if d < 8 * 8 and (not near or d < near) then near, best = d, D.ZoneOf(w, body) end
			end
		end
		return best
	end

	function D.Begin(wep, ply, target)
		if going[ply] then
			if CurTime() - going[ply].at > 0.5 then D.Stop(ply) end
			return
		end
		if (ply.hgDressNext or 0) > CurTime() or ply.hgCraft or not Fit(ply, wep, target) then return end
		local own = Body(target) == Body(ply)
		local org = target.organism
		local load = D.Load(org, Body(target))
		local aimed
		if not own then
			local tr = hg.eyeTrace(ply)
			aimed = tr and tr.HitPos
		end
		local zone = Pick(ply, target, load, aimed)
		if not zone then
			if not own and (ply.hgDressTold or 0) < CurTime() then
				ply.hgDressTold = CurTime() + 1.6
				ply:Notify("They don't need a bandage.", 2)
			end
			return
		end
		local info = INFO[zone]
		if own and info.leg and not LowEnough(ply) then TooFar(ply, zone) return end
		local left = wep.modeValues and wep.modeValues[1] or 0
		if left <= 0 then return end
		local need = 0
		for _, w in ipairs(org.wounds or {}) do if D.ZoneOf(w, Body(target)) == zone then need = need + (tonumber(w[1]) or 0) end end
		-- pain and a missing hand make it slow, a doctor knows how
		local me = ply.organism
		local one = me.larmamputated or me.rarmamputated
		local per = 1.12 * (1 + 0.45 * clamp((me.pain or 0) / 100, 0, 1)) * (one and 1.5 or 1) * (hg.occs and hg.occs.Active(ply, "doctor") and 0.78 or 1)
		local use = min(need, left)
		local under = target.bandaged_limbs and target.bandaged_limbs[zone]
		local s = { wep = wep, target = target, own = own, zone = zone, load = load[zone], use = use, given = 0, p = 0, at = CurTime(), per = per, beat = 0,
			turns = D.Turns(min(load[zone], left + 5)), under = clamp(isnumber(under) and under or 0, 0, 7), mini = ply:GetInfoNum("hg_bandage_minigame", 0) > 0 }
		going[ply], ply.hgDress = s, s
		ply.hgDressTurns = 0
		Tell(ply, s)
		Sound(ply, "take", 56, 100, 0.55)
	end

	local function Round(ply, s, now)
		-- a rustle twice a turn, a pull when one is full
		local b = math.floor(s.p * 2)
		if b > s.beat then
			s.beat = b
			if b % 2 == 0 and s.p < s.turns then Sound(ply, "pull", 56, 100, 0.42) else Sound(ply, "round", 54, 108, 0.5) end
		end
		local want = s.use * clamp(s.p / s.turns, 0, 1)
		if want - s.given > 0.6 or s.p >= s.turns then
			Dose(s, want - s.given)
			s.given = want
		end
	end

	hook.Add("Think", "hg_dress", function()
		if next(going) == nil then return end
		local now = CurTime()
		for ply, s in pairs(going) do
			local t = now - s.at
			if not Fit(ply, s.wep, s.target) then D.Stop(ply)
			elseif s.own and INFO[s.zone].leg and not LowEnough(ply) then TooFar(ply, s.zone) D.Stop(ply)
			elseif s.over then
				local f = now - s.over
				if not s.tore and f > 0.3 then s.tore = true Sound(ply, "rip", 58, 128, 0.5) end
				if not s.pat and f > 0.55 then s.pat = true Sound(ply, "pat", 56, 100, 0.7) end
				if f > FIN then D.Stop(ply, "done") end
			else
				if not s.out and t > 0.45 then s.out = true Sound(ply, "unroll", 60, 104, 0.75) end
				if not s.mini then s.p = clamp((t - PULL) / s.per, 0, s.turns) end
				if s.p > 0 then Round(ply, s, now) end
				if s.p >= s.turns then
					s.over = now
					Sound(ply, "pull", 60, 92, 0.6)
				elseif s.mini and t > 120 then D.Stop(ply) end
			end
			-- on the floor the knee comes up to the chest
			local rag = ply.FakeRagdoll
			if s.own and INFO[s.zone].leg and IsValid(rag) and hg.ShadowControl then D.PullLeg(ply, rag, INFO[s.zone].leg) end
		end
	end)

	local LEGS = { L = { "L_Thigh", "L_Calf", "L_Foot" }, R = { "R_Thigh", "R_Calf", "R_Foot" } }
	local function Phys(rag, name)
		local b = rag:LookupBone("ValveBiped.Bip01_" .. name)
		local n = b and rag:TranslateBoneToPhysBone(b)
		return n and n >= 0 and rag:GetPhysicsObjectNum(n) or nil
	end
	local params = { secondstoarrive = 0.12, maxangular = 0, maxangulardamp = 0, maxspeed = 260, maxspeeddamp = 120, dampfactor = 0.85, teleportdistance = 0 }
	function D.PullLeg(ply, rag, side)
		local hip, chest = Phys(rag, "Pelvis"), Phys(rag, "Spine2")
		local foot = Phys(rag, LEGS[side][3]) or Phys(rag, LEGS[side][2])
		if not IsValid(hip) or not IsValid(chest) or not IsValid(foot) or not ply.organism.canmove then return end
		local up = (chest:GetPos() - hip:GetPos()):GetNormalized()
		-- the front of the body: from the hips' own matrix is unreliable between models, the feet tell
		local fwd = foot:GetPos() - hip:GetPos()
		fwd = fwd - up * fwd:Dot(up)
		if fwd:LengthSqr() < 25 then fwd = Vector(0, 0, 1) end
		fwd:Normalize()
		if fwd.z < 0.2 then fwd = (fwd + Vector(0, 0, 0.8)):GetNormalized() end
		params.deltatime = FrameTime()
		params.pos = hip:GetPos() + fwd * 17 + up * 3
		params.angle = foot:GetAngles()
		foot:Wake()
		foot:ComputeShadowControl(params)
	end

	-- their own hand on the roll. Never faster than a hand can be
	net.Receive("hg_dress_p", function(_, ply)
		local p = net.ReadFloat()
		local s = going[ply]
		if not s or not s.mini or s.over then return end
		if p < 0 then D.Stop(ply) return end
		local most = max(CurTime() - s.at - 0.5, 0) * 1.35
		p = clamp(p, 0, min(most, s.turns))
		if p <= s.p then return end
		s.p = p
		if (s.sent or 0) < CurTime() then
			s.sent = CurTime() + 0.1
			net.Start("hg_dress_p", true)
			net.WriteEntity(ply)
			net.WriteFloat(p)
			net.SendPVS(Body(ply):GetPos())
		end
	end)

	hook.Add("StartCommand", "hg_dress", function(ply, cmd)
		local s = going[ply]
		if not s then return end
		-- running off calls it off
		if cmd:KeyDown(IN_SPEED) then
			if s.walked and cmd:GetForwardMove() ~= 0 then D.Stop(ply) return end
			cmd:RemoveKey(IN_SPEED)
		else s.walked = true end
	end)
	hook.Add("PlayerDisconnected", "hg_dress", function(ply) going[ply] = nil end)
	hook.Add("PlayerDeath", "hg_dress", function(ply) D.Stop(ply) end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
D.Going = D.Going or {}
local going = D.Going
CreateClientConVar("hg_bandage_minigame", "0", true, true, "Turn the bandage yourself instead of watching it done", 0, 1)

local function BodyOf(ent)
	if not IsValid(ent) then return end
	return hg.GetCurrentCharacter(ent) or ent
end
D.BodyOf = BodyOf

net.Receive("hg_dress", function()
	local ply, id = net.ReadEntity(), net.ReadUInt(5)
	if id == 0 then
		if not IsValid(ply) then return end
		local s = ply.hgDress
		ply.hgDress, going[ply] = nil, nil
		if s then ply.hgDressLast = { s = s, at = CurTime() } SafeRemoveEntity(s.roll) end
		if ply == LocalPlayer() and D.CloseGame then D.CloseGame() end
		return
	end
	local target = net.ReadEntity()
	local s = { zone = D.List[id], target = target, turns = net.ReadUInt(3), mini = net.ReadBool(), per = net.ReadFloat() }
	s.at = CurTime() - net.ReadFloat()
	s.under, s.load, s.p, s.want, s.phase = net.ReadUInt(3), net.ReadUInt(8), 0, 0, nil
	if not IsValid(ply) or not s.zone then return end
	s.ply, s.info = ply, INFO[s.zone]
	if ply.hgDress then SafeRemoveEntity(ply.hgDress.roll) end
	ply.hgDress, going[ply] = s, s
	if s.mini and ply == LocalPlayer() and D.OpenGame then D.OpenGame(s) end
end)

net.Receive("hg_dress_p", function()
	local ply, p = net.ReadEntity(), net.ReadFloat()
	local s = IsValid(ply) and ply.hgDress
	if s and ply ~= LocalPlayer() then s.want = max(s.want, p) end
end)

hook.Add("Think", "hg_dress", function()
	for ply, s in pairs(going) do
		if not IsValid(ply) or ply.hgDress ~= s or not IsValid(s.target) then
			SafeRemoveEntity(s.roll)
			going[ply] = nil
			if IsValid(ply) and ply.hgDress == s then ply.hgDress = nil end
		elseif s.n ~= FrameNumber() then
			s.n = FrameNumber()
			local t = CurTime() - s.at
			if not s.mini then
				local x = clamp((t - PULL) / s.per, 0, s.turns)
				-- a little slower where it changes hands
				s.p = min(x - 0.035 * sin(x * 2 * pi) * (x < s.turns and 1 or 0), s.turns)
			elseif ply ~= LocalPlayer() then
				s.p = Lerp(1 - math.exp(-FrameTime() * 9), s.p, s.want)
				if s.turns - s.p < 0.02 then s.p = s.turns end
			end
			if s.p >= s.turns and not s.over then s.over = CurTime() end
			s.f = s.over and CurTime() - s.over or 0
			-- it comes up, and goes away
			s.w = K(t, 0, 0.3) * (1 - K(s.f, FIN - 0.3, FIN - 0.02))
		end
	end
end)

---------------------------------------------------------------------------
-- the hands
---------------------------------------------------------------------------
local H
local ROLL = "models/fractured/bandage.mdl"
local BIG = "models/fractured/bandage_big.mdl"
local function RollOf(wpn)
	local big = wpn:GetClass() == "weapon_bigbandage_sh"
	local v = wpn.modeValues and tonumber(wpn.modeValues[1]) or 40
	local full = wpn.modeValuesdef and wpn.modeValuesdef[1] and wpn.modeValuesdef[1][1] or 40
	local k = 0.55 + 0.45 * clamp(v / full, 0, 1) ^ 0.5
	return big and BIG or ROLL, (big and 2.05 or 1.45) * k, k
end

-- the chest of somebody lying on the floor
local function Frame(ply, ent)
	if ent == ply then return H.Frame(ply) end
	local ml, mr = H.BoneMat(ent, "ValveBiped.Bip01_L_UpperArm"), H.BoneMat(ent, "ValveBiped.Bip01_R_UpperArm")
	local low = H.BoneMat(ent, "ValveBiped.Bip01_Spine")
	if not ml or not mr or not low then return end
	local fr = { L = ml:GetTranslation(), R = mr:GetTranslation() }
	fr.mid = (fr.L + fr.R) / 2
	fr.right = (fr.R - fr.L):GetNormalized()
	fr.up = fr.mid - low:GetTranslation()
	fr.up = (fr.up - fr.right * fr.up:Dot(fr.right)):GetNormalized()
	fr.fwd = fr.up:Cross(fr.right)
	return fr
end

local function Can(ply, side)
	if side == "R" then return hg.CanUseRightHand(ply) end
	return hg.CanUseLeftHand(ply)
end

-- palm: where the middle of the palm is, f: the fingers, n: where the palm looks
local function Put(c, side, palm, f, n, curl, w, reach)
	local ang = H.PalmAngle(f, n)
	local pos = H.Reach(c.fr, side, H.WristFor(palm, ang), reach or 22)
	local pole = H.ElbowFor(c.fr, side, pos, ang)
	if c.ent == c.ply then
		local elbow = H.Elbow(c.ply, c.fr[side], pole, pos)
		ang = H.Bend((pos - elbow):GetNormalized(), ang, 58, 38)
		c.ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		H.Pole(c.ply, side, pole, w)
		H.Place(c.ply, c.wpn, side, pos, ang, w)
		H.Fingers(c.ply, side, { -6 - 36 * curl, -9 - 46 * curl, -5 - 32 * curl, w = w, thumb = Angle(0, -12 * (1 - curl), 0) })
		return pos, elbow
	end
	-- a body made of bones that fall: bent where it is drawn
	local pre = "ValveBiped.Bip01_" .. side
	local hm, hid = H.BoneMat(c.ent, pre .. "_Hand")
	if not hm then return pos, pole end
	if w < 1 then pos, ang = LerpVector(w, hm:GetTranslation(), pos), LerpAngle(w, hm:GetAngles(), ang) end
	hg.ReachLimb(c.ent, pre .. "_UpperArm", pre .. "_Forearm", pre .. "_Hand", pos, pole - c.fr[side], 0.97)
	local fm = H.BoneMat(c.ent, pre .. "_Forearm")
	hm = c.ent:GetBoneMatrix(hid)
	local elbow = fm and fm:GetTranslation() or pole
	ang = H.Bend((hm:GetTranslation() - elbow):GetNormalized(), ang, 58, 38)
	hm:SetAngles(ang)
	hg.bone_apply_matrix(c.ent, hid, hm)
	H.Curl(c.ent, side, { -6 - 36 * curl, -9 - 46 * curl, -5 - 32 * curl, w = w })
	return hm:GetTranslation(), elbow
end

local function Mouth(c)
	local m = H.BoneMat(c.ent, "ValveBiped.Bip01_Head1")
	if not m then return c.fr.mid + c.fr.fwd * 5.6 + c.fr.up * 5 end
	return m:GetTranslation() + c.fr.fwd * 5.2 - c.fr.up * 0.6
end

-- the hurt arm, held out for the other one
local function Offer(c, side, info, zone, t, w)
	local fr = c.fr
	local s = side == "R" and 1 or -1
	local tug = sin(c.s.p * 2 * pi) * 0.35 * (c.s.p > 0 and 1 or 0)
	local breath = 0.2 * sin(CurTime() * 1.6)
	if info.open then
		-- across the front, the inside of it turned up a little
		local hand = zone:sub(2) == "hand"
		local palm = fr.mid + fr.fwd * (15.5 + tug) - fr.right * (s * (hand and 0.4 or 2.6)) + fr.up * (-6.2 + breath)
		local curl = zone:sub(2) == "hand" and 0.12 or 0.62 + 0.25 * K(c.s.f, 0.35, 0.5) * (1 - K(c.s.f, 0.5, 0.7))
		return Put(c, side, palm, fr.fwd * 0.22 - fr.right * s + fr.up * 0.12, -fr.fwd * 0.75 + fr.up * 0.45, curl, w, 21)
	end
	-- the upper arm: the elbow out and forward, the fist by the chin
	local palm = fr.mid + fr.fwd * (11 + tug) + fr.right * (s * 3.6) + fr.up * (-1.2 + breath)
	local ang = H.PalmAngle(-fr.right * s * 0.7 + fr.up * 0.7, -fr.fwd)
	local pos = H.Reach(fr, side, H.WristFor(palm, ang), 20)
	local pole = fr[side] + fr.fwd * 9 + fr.right * (s * 9) - fr.up * 6
	if c.ent ~= c.ply then return Put(c, side, palm, -fr.right * s * 0.7 + fr.up * 0.7, -fr.fwd, 0.8, w, 20) end
	local elbow = H.Elbow(c.ply, fr[side], pole, pos)
	ang = H.Bend((pos - elbow):GetNormalized(), ang)
	c.ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
	H.Pole(c.ply, side, pole, w)
	H.Place(c.ply, c.wpn, side, pos, ang, w)
	H.Fingers(c.ply, side, { -38, -50, -32, w = w })
	return pos, elbow
end

local function Wrap(a) return (a + pi) % (2 * pi) - pi end

function D.Hands(ply, wpn, ent)
	local s = ply.hgDress
	if not s or not s.w or s.w <= 0 or ply:InVehicle() and ent ~= ply then return end
	H = H or hg.FracHands
	local W = hg.Wraps
	if not H or not W or not W.Where then return end
	local fr = Frame(ply, ent)
	if not fr then return end
	local c = s.c or {}
	s.c = c
	c.s, c.ply, c.ent, c.wpn, c.fr = s, ply, ent, wpn, fr
	local t, info, w = CurTime() - s.at, s.info, s.w
	local body = BodyOf(s.target)
	local own = body == ent or s.target == ply

	-- 1. the limb: middle, the way it goes, how thick
	local at, axis, r
	if own and info.arm then
		if not Can(ply, info.arm) then return end
		local wrist, elbow = Offer(c, info.arm, info, s.zone, t, w)
		local z = W.Zones[s.zone]
		local rings = W.Rings(ent, s.zone)
		r = rings and rings[1].r or z.r
		if info.open then
			axis = (wrist - elbow):GetNormalized()
			at = s.zone:sub(2) == "hand" and wrist + axis * 2.4 or LerpVector((z.from + z.to) / 2, elbow, wrist)
		else
			axis = (elbow - fr[info.arm]):GetNormalized()
			at = LerpVector((z.from + z.to) / 2, fr[info.arm], elbow)
		end
	else
		at, axis, r = W.Where(IsValid(body) and body or ent, s.zone)
		if not at then return end
	end

	-- 2. the roll goes round it
	local _, rr, scale = RollOf(wpn)
	local u = fr.fwd - axis * fr.fwd:Dot(axis)
	if u:LengthSqr() < 0.12 then u = fr.up - axis * fr.up:Dot(axis) end
	u:Normalize()
	local v = axis:Cross(u)
	local th = -0.9 + s.p * 2 * pi
	local tight = sin(clamp(s.f / 0.3, 0, 1) * pi)
	local out = r + rr + 1.0 + 0.5 * sin(s.p * 4 * pi) * 0.4 + 2.6 * tight
	local function Dir(a) return u * cos(a) + v * sin(a) end
	local along = axis * (sin(s.p * 1.9) * 0.55)
	local roll = at + along + Dir(th) * out
	-- (not into the floor, for a foot)
	if info.leg then
		local floor = (ent == ply and ply:GetPos().z or at.z - 6) + rr + 0.6
		if roll.z < floor then roll.z = floor end
	end
	c.axis, c.at, c.r, c.rr, c.scale = axis, at, r, rr, scale

	-- 3. whose turn it is
	local hands = {}
	for _, side in ipairs({ "R", "L" }) do
		if Can(ply, side) and not (own and info.arm == side) then hands[#hands + 1] = side end
	end
	if #hands == 0 then return end
	local one = #hands == 1
	local started = K(t, PULL - 0.35, PULL)
	local mouth = Mouth(c)
	local holder
	s.palm = nil

	for _, side in ipairs(hands) do
		local sgn = side == "R" and 1 or -1
		-- where this hand comes from
		local from = own and not info.arm and fr.right * sgn or fr[side] - at
		if not own then from = (fr[side] - at):GetNormalized() * 0.7 + fr.right * (sgn * 0.6) end
		from = from - axis * from:Dot(axis)
		if from:LengthSqr() < 0.01 then from = u end
		from:Normalize()
		local mid = math.atan2(from:Dot(v), from:Dot(u))
		local lim = one and (info.open and own and 10 or 2.25) or 1.68
		local rel = Wrap(th - mid)
		local a, lift, holds = rel, 0, abs(rel) <= lim
		if not holds then
			-- it let go on the far side and comes back round on its own to take it again
			local gone = (rel > 0 and rel - lim or rel + 2 * pi - lim) / (2 * pi - 2 * lim)
			a = lim - 2 * lim * E(gone)
			lift = 2.8 * sin(gone * pi)
		end
		local dir = Dir(mid + a)
		local grip = holds and roll or at + along * 0 + dir * (out + lift)
		if holds and not holder then holder = side end
		local n = -dir
		local tangent = axis:Cross(dir)
		local f
		if own and info.open and info.arm then f = -axis * 0.7 + tangent * 0.7
		else f = (grip - fr[side]):GetNormalized() * 0.75 + tangent * 0.45 end
		local palm = grip + dir * (rr * 0.85)
		local curl = holds and 0.66 or 0.34

		-- before: the end is pulled out
		if t < PULL then
			local k1, k2 = K(t, 0.08, 0.42), K(t, 0.52, 0.86)
			if one or own and info.arm then
				-- to the teeth, and away from them
				local bite = mouth + fr.fwd * (rr + 0.7) + fr.right * (sgn * 0.8)
				local far = mouth + fr.fwd * 8.5 + fr.right * (sgn * 7.5) - fr.up * 7
				local p = LerpVector(k2, bite, far)
				local rest = fr.mid + fr.fwd * 11 + fr.right * (sgn * 6) - fr.up * 10
				p = LerpVector(k1, rest, p)
				grip = LerpVector(started, p, grip)
				n = LerpVector(started, (-fr.fwd * 0.55 - fr.right * (sgn * 0.8)), n):GetNormalized()
				f = LerpVector(started, (fr.up * 0.75 - fr.right * (sgn * 0.45) + fr.fwd * 0.2), f):GetNormalized()
				palm = grip - n * (rr * 0.85)
				curl = 0.66
				holder = side
			else
				-- the other hand takes the end and draws it out
				local mine = side == "R"
				local spread = 1.4 + 5.2 * k2
				local p = fr.mid + fr.fwd * 14 + fr.right * (sgn * spread) - fr.up * (7.5 - 1.5 * k2)
				grip = LerpVector(started, p, mine and roll or grip)
				n = LerpVector(started, -fr.right * sgn + fr.fwd * 0.1, n):GetNormalized()
				f = LerpVector(started, fr.fwd * 0.8 + fr.up * 0.35 - fr.right * (sgn * 0.3), f):GetNormalized()
				palm = grip - n * (mine and rr * 0.85 or 0.4)
				curl = mine and 0.66 or 0.8
				if mine then holder = "R" else s.pinch = grip end
			end
		end

		-- after: pulled tight, torn off, pressed down
		if s.f > 0 then
			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.55) * (1 - K(s.f, 0.72, FIN))
			if holds then
				local rest = fr.mid + fr.fwd * 10 + fr.right * (sgn * 8.5) - fr.up * 12
				grip = LerpVector(rip, grip, rest)
				palm = grip + dir * (rr * 0.85) * (1 - rip) + fr.right * (sgn * rr * 0.85 * rip)
				n = LerpVector(rip, n, -fr.right * sgn):GetNormalized()
				f = LerpVector(rip, f, fr.fwd):GetNormalized()
			else
				local tap = 1.1 * abs(cos(clamp((s.f - 0.5) / 0.28, 0, 1) * pi))
				local near = at + from * (r + 0.9 + tap)
				palm = LerpVector(pat, palm, near)
				n = LerpVector(pat, n, -from):GetNormalized()
				f = LerpVector(pat, f, (at - fr[side]):GetNormalized()):GetNormalized()
				curl = Lerp(pat, curl, 0.2)
			end
		end

		if holder == side then
			s.palm, s.side, s.grip = palm, side, grip
		end
		Put(c, side, palm, f, n, curl, w)
	end
	s.holder = holder
	s.free = roll
	s.mouth = mouth
	s.drawn = FrameNumber()
	s.ent = ent
end

---------------------------------------------------------------------------
-- the roll and the strip
---------------------------------------------------------------------------
local function RollModel(s, mdl)
	if not IsValid(s.roll) then
		s.roll = ClientsideModel(mdl, RENDERGROUP_OPAQUE)
		if not IsValid(s.roll) then return end
		s.roll:SetNoDraw(true)
	end
	if s.roll:GetModel() ~= mdl then s.roll:SetModel(mdl) end
	return s.roll
end

-- instead of the item in the hand (weapon_bandage_sh.lua: DrawWorldModel2). true: drawn
function D.DrawRoll(ply, wpn)
	local s = ply.hgDress
	if not s or not s.c or s.drawn ~= FrameNumber() or not s.c.axis then return s ~= nil and (s.w or 0) > 0.5 end
	local mdl, rr, scale = RollOf(wpn)
	local m = RollModel(s, mdl)
	if not m then return true end
	local pos = s.free
	if s.holder and s.palm then
		-- in the hand that is really there
		local hm = H.BoneMat(s.ent, "ValveBiped.Bip01_" .. s.holder .. "_Hand")
		if hm then
			local ang = hm:GetAngles()
			pos = hm:GetTranslation() + ang:Forward() * 3.5 + ang:Right() * 0.9 + (s.grip - s.palm)
		end
	end
	s.pos = s.pos and s.holder == s.was and pos or s.pos and LerpVector(1 - math.exp(-FrameTime() * 26), s.pos, pos) or pos
	if s.pos:DistToSqr(pos) < 0.05 then s.was = s.holder end
	-- it unrolls as it goes
	local flat = (pos - s.c.at)
	flat = flat - s.c.axis * flat:Dot(s.c.axis)
	if flat:LengthSqr() < 0.01 then flat = s.c.fr.fwd end
	local ang = flat:GetNormalized():AngleEx(s.c.axis)
	ang:RotateAroundAxis(s.c.axis, -s.p * 360 * clamp(s.c.r / rr, 1, 4))
	local gone = s.f > 0.42 and wpn.modeValues and (tonumber(wpn.modeValues[1]) or 1) < 0.5
	if not gone then
		m:SetModelScale(scale)
		m:SetPos(s.pos)
		m:SetAngles(ang)
		m:SetRenderOrigin(s.pos)
		m:SetRenderAngles(ang)
		m:SetupBones()
		m:DrawModel()
	end
	return true
end

-- the cloth on a body that is being bandaged (cl_bandage_wraps.lua draws the finished ones)
function D.DrawOn(ent)
	local W = hg.Wraps
	for ply, s in pairs(going) do
		if IsValid(s.target) and BodyOf(s.target) == ent and (s.w or 0) > 0 then
			local at, axis, r, m, rings = W.Where(ent, s.zone)
			if m then
				if not s.phase and s.p > 0 and s.pos then s.phase = (W.PhaseOf(m, rings, s.pos) - s.p) % 1 end
				if s.phase then
					W.Part(ent, s.zone, s.p, s.phase, clamp(s.load / 34, 0, 0.9) * (1 - 0.4 * clamp(s.p / s.turns, 0, 1)), s.under)
					s.edge = W.EndAt(m, rings, max(s.p, 0.02), s.phase)
					s.start = W.EndAt(m, rings, 0.001, s.phase)
				else
					s.edge, s.start = nil, nil
				end
				s.edgeN = FrameNumber()
			end
		end
	end
end

hook.Add("PostDrawOpaqueRenderables", "hg_dress", function(depth, sky)
	if depth or sky or next(going) == nil then return end
	local W = hg.Wraps
	local n = FrameNumber()
	for ply, s in pairs(going) do
		if IsValid(ply) and s.drawn == n and s.pos and s.c.axis and s.w > 0.4 then
			local t = CurTime() - s.at
			local wide = (s.c.wpn and IsValid(s.c.wpn) and s.c.wpn:GetClass() == "weapon_bigbandage_sh" and 2.4 or 1.8) * s.c.scale
			local axis = s.c.axis
			local teeth = s.info.arm and s.ent == BodyOf(s.target)
			local skirt = s.c.rr * 0.8
			if t < PULL + 0.02 and s.p <= 0 then
				local from = teeth and t > 0.44 and s.mouth or s.pinch
				if from and (teeth or t > 0.3) then W.Strip(from, s.pos - (s.pos - from):GetNormalized() * skirt * 0.4, axis, wide, 0.5 * (1 - K(t, 0.55, 0.8))) end
			elseif s.edge and s.edgeN == n and s.f < 0.32 then
				W.Strip(s.edge, s.pos + (s.edge - s.pos):GetNormalized() * skirt, axis, wide, 0.15)
				-- the end stays in the teeth until the first turn holds it
				if teeth and s.p < 0.7 and s.start then
					W.Strip(s.start, LerpVector(K(s.p, 0.5, 0.7), s.mouth, s.start - s.c.fr.up * 3 + s.c.fr.fwd), axis, wide * 0.9, 0.3)
				end
			end
		end
	end
end)

---------------------------------------------------------------------------
-- the body leans to it, the eyes go to it
---------------------------------------------------------------------------
local LEAN = { head = 0, neck = 0, chest = 7, belly = 10, thigh = 14, calf = 24, ankle = 30, upper = 3, fore = 5, wrist = 5, hand = 5 }
local LOOK = { head = 4, neck = 6, chest = 38, belly = 48, thigh = 48, calf = 56, ankle = 60, upper = 16, fore = 25, wrist = 25, hand = 25 }
local function By(list, zone) return list[zone] or list[zone:sub(2)] or 0 end

function D.Body(ply)
	local s = ply.hgDress
	if not s or not s.w then return end
	if BodyOf(s.target) ~= BodyOf(ply) then
		-- down to whoever lies there
		local low = s.c and s.c.at and clamp((ply:GetPos().z + 44 - s.c.at.z) / 26, 0, 1) or 0
		return (6 + 32 * low) * s.w, 9 * low * s.w
	end
	return By(LEAN, s.zone) * s.w + 0.8 * sin(s.p * 2 * pi) * s.w, 0
end

hook.Add("PostHGCalcView", "hg_dress", function(ply, view)
	local s = ply.hgDress
	if not s or not s.w or not view.angles or BodyOf(s.target) ~= ply or s.mini then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	view.angles.p = clamp(view.angles.p * (1 - 0.7 * s.w) + By(LOOK, s.zone) * s.w, -89, 89)
end)

---------------------------------------------------------------------------
-- which limb it is, and how far along (nothing else: the hands show the rest)
---------------------------------------------------------------------------
function D.DrawHUD(ply)
	local s = ply.hgDress
	if not s or s.mini or not s.w or s.w <= 0.02 then return end
	local K2 = hg.Kit
	local w, h = ScrW(), ScrH()
	local y = h * 0.8
	local a = 255 * s.w
	local name = string.upper((BodyOf(s.target) == BodyOf(ply) and "my " or "their ") .. D.Names[s.zone])
	if K2 and K2.Say then name = K2.Say("dress" .. s.at, name) or name end
	draw.SimpleText(name, "FracMed_Label", w / 2 + 1, y + 1, Color(0, 0, 0, a * 0.8), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	draw.SimpleText(name, "FracMed_Label", w / 2, y, Color(236, 236, 236, a), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
	-- one short line for every turn
	local n, len, gap = s.turns, math.floor(w * 0.016), math.floor(w * 0.004)
	local x = w / 2 - (n * (len + gap) - gap) / 2
	for i = 1, n do
		local k = clamp(s.p - i + 1, 0, 1)
		surface.SetDrawColor(0, 0, 0, a * 0.5) surface.DrawRect(x, y + 7, len, 2)
		surface.SetDrawColor(255, 255, 255, a * 0.2) surface.DrawRect(x, y + 6, len, 2)
		surface.SetDrawColor(240, 236, 226, a) surface.DrawRect(x, y + 6, len * k, 2)
		x = x + len + gap
	end
end