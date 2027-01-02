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
-- A tourniquet is the same thing with a rubber band: round the limb above the wound, pulled
-- tight, and then the rest of it is snipped off with a pair of shears (with the minigame on:
-- cl_tourniquet_game.lua).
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

-- where a tourniquet can go
for _, z in ipairs({ "neck", "lupper", "lfore", "rupper", "rfore", "lthigh", "lcalf", "rthigh", "rcalf", "lwrist", "rwrist", "lankle", "rankle" }) do
	local id = "tq_" .. z
	D.List[#D.List + 1] = id
	D.Id[id] = #D.List
	local side = z ~= "neck" and z:sub(1, 1) or nil
	local arm = side and (z:sub(2) == "upper" or z:sub(2) == "fore" or z:sub(2) == "wrist")
	D.Names[id] = side and (side == "l" and "left " or "right ") .. (arm and "arm" or "leg") or "neck"
	INFO[id] = { arm = arm and side:upper() or nil, leg = side and not arm and side:upper() or nil, open = false, tq = true, base = z }
end

-- the place for it: above what bleeds. name: of the artery
function D.TqZone(bone, name)
	bone, name = isstring(bone) and bone or "", isstring(name) and name or ""
	-- only the hand or the foot is hurt or gone: right above it, not on the other half of the limb
	local end_ = bone:find("_Hand", 1, true) or bone:find("Finger", 1, true) or bone:find("Forearm", 1, true) and (name:find("_Hand", 1, true) or name:find("wristartery", 1, true))
	local foot = bone:find("_Foot", 1, true) or bone:find("_Toe", 1, true) or bone:find("Calf", 1, true) and name:find("_Foot", 1, true)
	if end_ or foot then
		local side = bone:find("_L_", 1, true) and "l" or bone:find("_R_", 1, true) and "r"
		if side then return "tq_" .. side .. (foot and "ankle" or "wrist") end
	end
	if name:find("amputated", 1, true) then name = "" end
	if bone:find("Neck", 1, true) then return "tq_neck" end
	local side = bone:find("_L_", 1, true) and "l" or bone:find("_R_", 1, true) and "r"
	if not side then return end
	if bone:find("UpperArm", 1, true) or bone:find("Clavicle", 1, true) then return "tq_" .. side .. (name:find("Forearm", 1, true) and "fore" or "upper") end
	if bone:find("Forearm", 1, true) or bone:find("Hand", 1, true) or bone:find("Finger", 1, true) then return "tq_" .. side .. "fore" end
	if bone:find("Thigh", 1, true) then return "tq_" .. side .. (name:find("Calf", 1, true) and "calf" or "thigh") end
	if bone:find("Calf", 1, true) or bone:find("Foot", 1, true) or bone:find("Toe", 1, true) then return "tq_" .. side .. "calf" end
end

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

-- Exactly where on that part: every part has a few spots, and there are four ways to wind the cloth.
-- A place is "zone@" and one number: spot * 4 + way. cl_bandage_wraps.lua makes the cloth for it.
-- from / to: the first and the last spot along the bone, as a part of its length. near: dressings
-- this many spots apart are one and the same
D.WAYS = 4
local SPOTS = { head = { n = 5 }, neck = { n = 1 }, chest = { n = 4 }, belly = { n = 4 } }
for _, s in ipairs({ "L", "R" }) do
	local k = s:lower()
	SPOTS[k .. "upper"] = { n = 5, from = 0.26, to = 0.82, near = 1, child = s .. "_Forearm", len = 11.7 }
	SPOTS[k .. "fore"] = { n = 4, from = 0.18, to = 0.62, near = 1, child = s .. "_Hand", len = 11.5 }
	SPOTS[k .. "wrist"], SPOTS[k .. "hand"] = { n = 1 }, { n = 1 }
	SPOTS[k .. "thigh"] = { n = 6, from = 0.2, to = 0.86, near = 1, child = s .. "_Calf", len = 17.8 }
	SPOTS[k .. "calf"] = { n = 5, from = 0.14, to = 0.7, near = 1, child = s .. "_Foot", len = 16.5 }
	SPOTS[k .. "ankle"] = { n = 2 }
end
D.Spots = SPOTS
-- the middle of the parts that do not lie round their bone, across it, measured on the models
-- (the head: y to the back, z to the right. the spine: y to the front, z to the left)
local MIDDLE = { head = { -1.3, 0 }, chest = { 1.7, 0 }, belly = { 1.6, 0 } }

-- "lfore@6" -> "lfore", spot 1, way 2
function D.Split(place)
	local at = string.find(place, "@", 1, true)
	if not at then return place end
	local n = tonumber(string.sub(place, at + 1)) or 0
	return string.sub(place, 1, at - 1), math.floor(n / D.WAYS), n % D.WAYS
end
function D.Place(zone, spot, way) return zone .. "@" .. (spot * D.WAYS + way) end

-- the spot a wound is on, and which side of the limb (1 to 8, 0: not known)
function D.SpotOf(wound, ent, zone)
	local S = SPOTS[zone]
	local bone = wound and wound[4]
	if isnumber(bone) and IsValid(ent) then bone = ent:GetBoneName(bone) end
	bone = isstring(bone) and bone:gsub("^ValveBiped%.Bip01_", "") or ""
	local p = wound and isvector(wound[2]) and wound[2] or vector_origin
	local spot, mid = 0, nil
	if zone == "head" then
		-- (x: up, y: to the back, z: to the right)
		spot = p.x < 1.4 and 3 or p.x > 5.6 and 4 or p.y < -1.5 and p.x < 4.4 and (p.z > 0.4 and 1 or p.z < -0.4 and 2) or 0
	elseif zone == "chest" then
		-- (2: over the right shoulder, 3: over the left one)
		if bone == "L_Clavicle" then spot = 3 elseif bone == "R_Clavicle" then spot = 2
		elseif bone == "Spine4" or p.x > 5.4 then spot = p.z > 3.5 and 3 or p.z < -3.5 and 2 or 1
		else spot = p.x < 2.6 and 0 or 1 end
	elseif zone == "belly" then
		spot = bone == "Pelvis" and 0 or bone == "Spine" and (p.x < 1.3 and 1 or 2) or p.x < -2.8 and 1 or p.x < 0.3 and 2 or 3
	elseif zone:find("ankle", 1, true) then spot = (bone:find("Foot", 1, true) or bone:find("Toe", 1, true)) and 1 or 0
	elseif S.from then
		local id = IsValid(ent) and ent:LookupBone("ValveBiped.Bip01_" .. S.child)
		local len = id and ent:BoneLength(id) or 0
		if len < 4 then len = S.len end
		spot = clamp(math.Round((p.x / len - S.from) / (S.to - S.from) * (S.n - 1)), 0, S.n - 1)
		mid = p.y * p.y + p.z * p.z > 0.2
	end
	local M = MIDDLE[zone]
	local y, z = p.y - (M and M[1] or 0), p.z - (M and M[2] or 0)
	-- these lie another way round: turned into front and left like the spine
	if bone == "Pelvis" then y, z = p.z, p.x
	elseif bone == "L_Clavicle" then y, z = p.z, 0
	elseif bone == "R_Clavicle" then y, z = -p.z, 0 end
	if M then mid = y * y + z * z > 1 end
	return spot, mid and math.floor((math.atan2(z, y) / (2 * pi) % 1) * 8 + 0.5) % 8 + 1 or 0
end

-- where the cloth for this wound goes: next to nothing away from an old one it goes on that
function D.PlaceFor(target, wound, ent, zone)
	zone = zone or D.ZoneOf(wound, ent)
	local S = SPOTS[zone]
	if not S then return zone, 0 end
	local spot, side = D.SpotOf(wound, ent, zone)
	if not wound then spot = S.from and math.floor(S.n / 2) or 0 end
	local best, off
	for key in pairs(target.bandaged_limbs or {}) do
		local z, at = D.Split(tostring(key))
		if z == zone and at and abs(at - spot) <= (S.near or 0) and (not off or abs(at - spot) < off) then best, off = key, abs(at - spot) end
	end
	return best or D.Place(zone, spot, math.random(0, D.WAYS - 1)), side
end

-- how many turns are there, and the side that bleeds in one number
function D.Pack(turns, side) return turns + (side or 0) / 16 end
function D.TurnsOf(much) return isnumber(much) and math.floor(much) or nil end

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
D.PULL, D.FIN = 1.25, 1.5
-- nobody winds like a clock: quick round the back, slow where it is pulled snug and changes hands
function D.Pace(x, turns, tq) return x < turns and x - (tq and 0.05 or 0.1) * sin(x * 2 * pi) or turns end
local PULL, FIN = D.PULL, D.FIN
-- a tourniquet: the shears come out and find the band, and what happens after the snip
-- (without scissors it has to be torn off, which takes a little longer)
D.SNIP, D.TEAR, D.TQFIN, D.TQTURNS = 2.15, 2.6, 1.2, 4
local SNIP, TEAR, TQFIN = D.SNIP, D.TEAR, D.TQFIN
D.SCISSORS = "weapon_hg_scissors"

local TEXT = "weapons/nmrih/items/bandage/"
local SND = {
	take = { "weapons/eft/bandage/item_bandage_01_open.wav" },
	unroll = { TEXT .. "bandage_unravel_01.wav", TEXT .. "bandage_unravel_02.wav" },
	round = { "weapons/nmrih/items/clothes_generic_foley_01.wav", "weapons/nmrih/items/clothes_generic_foley_02.wav", "weapons/nmrih/items/clothes_generic_foley_03.wav",
		"weapons/nmrih/items/clothes_generic_foley_04.wav", "weapons/nmrih/items/clothes_generic_foley_05.wav" },
	pull = { "ground_control/player/bandage1.mp3", "ground_control/player/bandage2.mp3", "ground_control/player/bandage3.mp3" },
	rip = { TEXT .. "bandage_unravel_02.wav" },
	stretch = { "ground_control/player/bandage1.mp3", "ground_control/player/bandage2.mp3", "ground_control/player/bandage3.mp3" },
	snip = { "fractured/med/snip.wav" },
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
			net.WriteBool(s.sc or false)
			local _, spot, way = D.Split(s.place)
			net.WriteUInt((spot or 0) * D.WAYS + (way or 0), 5)
			net.WriteUInt(s.side or 0, 4)
		end
		if only then net.Send(only) else net.SendPVS(Body(ply):GetPos()) end
	end

	-- the cloth stays on the body, whoever it is lying on at the moment
	local function Show(target, zone, turns, side)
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
			local lie = D.TurnsOf(was)
			e.bandaged_limbs[zone] = D.Pack(clamp(max(lie and lie + 1 or 0, turns), 2, 7), side)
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
			-- one that is somewhere else on that part gets a few turns of its own
			if w[1] <= 0.05 then
				local place, side = D.PlaceFor(s.target, w, Body(s.target), s.zone)
				local _, a = D.Split(place)
				local _, b = D.Split(s.place)
				if a and b and abs(a - b) > (SPOTS[s.zone].near or 0) and not s.others[a] and table.Count(s.others) < 3 then s.others[a] = { place, side } end
			end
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
		local used
		if s.tq and IsValid(s.target) and s.target.organism then
			s.hurt[1] = s.was -- (it held back the blood a little already)
			if how == "done" and IsValid(s.wep) and table.HasValue(s.target.organism.arterialwounds or {}, s.hurt) then
				used = s.wep:Tourniquet(s.target, s.bone, s.hurt) ~= false
			end
		end
		if IsValid(ply) then
			ply.hgDress = nil
			ply.hgDressNext = CurTime() + 0.45
			Tell(ply)
		end
		if not IsValid(s.target) or not s.target.organism then return end
		local wep = s.wep
		if s.tq then
			if not used or not IsValid(wep) then return end
			if wep.poisoned2 then s.target.organism.poison4 = CurTime() end
			wep.modeValues[s.kit or 1] = 0
			if XP and XP.Helped then XP.Helped(ply, s.target, true) end
			if s.kit then hg.MedKit.Used(wep, ply) return end
			if IsValid(ply) and ply:GetActiveWeapon() == wep then ply:SelectWeapon("weapon_hands_sh") end
			wep:Remove()
			return
		end
		if how ~= "done" then
			-- what is on stays on
			if s.p >= 0.9 then Show(s.target, s.place, math.floor(s.p + 0.1) + 1, s.side) end
			return
		end
		Show(s.target, s.place, s.turns, s.side)
		local lie = {}
		for spot, o in pairs(s.others) do
			local apart = true
			for _, other in ipairs(lie) do if abs(other - spot) <= (SPOTS[s.zone].near or 0) then apart = false end end
			if apart then
				lie[#lie + 1] = spot
				Show(s.target, o[1], 2, o[2])
			end
		end
		if not IsValid(wep) or not IsValid(ply) then return end
		if XP and XP.Helped then XP.Helped(ply, s.target, true) end
		Splint(s, ply)
		if wep.poisoned2 then
			s.target.organism.poison4 = CurTime()
			wep.poisoned2 = nil
		end
		if wep.PostHeal then wep:PostHeal(Body(s.target), wep.mode) end
		if wep.modeValues[1] < 0.5 then
			wep.modeValues[1] = 0
			if s.kit then hg.MedKit.Used(wep, ply)
			elseif wep.ShouldDeleteOnFullUse then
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

	-- the artery that spurts the most, or the one they look at on somebody else
	local function PickArtery(target, aimed)
		local body = Body(target)
		local best, much, zone, name, any
		for _, w in pairs(target.organism.arterialwounds or {}) do
			any = true
			local bone = isnumber(w[4]) and body:GetBoneName(w[4]) or w[4]
			local z = D.TqZone(bone, w[7])
			if not z then continue end
			local score = (tonumber(w[1]) or 0) + (w[7] == "arteria" and 100 or 0)
			if aimed then
				local id = bone and body:LookupBone(bone)
				local pos = id and body:GetBonePosition(id)
				if pos then score = -pos:DistToSqr(aimed) end
			end
			if not much or score > much then best, much, zone, name = w, score, z, bone end
		end
		return zone, best, name, any
	end

	-- kit: which supply of a first aid kit it comes out of (sh_medscenes.lua)
	function D.Begin(wep, ply, target, kit)
		if going[ply] then
			if CurTime() - going[ply].at > 0.5 then D.Stop(ply) end
			return
		end
		if (ply.hgDressNext or 0) > CurTime() or ply.hgCraft or not Fit(ply, wep, target) then return end
		local own = Body(target) == Body(ply)
		local org = target.organism
		local tq, hurt, bone, any = wep.IsTourniquet or kit == 4, nil, nil, nil
		local load = not tq and D.Load(org, Body(target))
		local aimed
		if not own then
			local tr = hg.eyeTrace(ply)
			aimed = tr and tr.HitPos
		end
		local zone
		if tq then
			zone, hurt, bone, any = PickArtery(target, aimed)
			if not zone then
				if (ply.hgDressTold or 0) < CurTime() then
					ply.hgDressTold = CurTime() + 1.6
					ply:Notify(any and "A tourniquet won't help there." or own and "I'm not bleeding badly enough for a tourniquet." or "They don't need a tourniquet.", 3)
				end
				return
			end
			load = { [zone] = hurt[1] }
		else zone = Pick(ply, target, load, aimed) end
		if not zone then
			if not own and (ply.hgDressTold or 0) < CurTime() then
				ply.hgDressTold = CurTime() + 1.6
				ply:Notify("They don't need a bandage.", 2)
			end
			return
		end
		local info = INFO[zone]
		if own and info.leg and not LowEnough(ply) then TooFar(ply, zone) return end
		local left = wep.modeValues and wep.modeValues[kit or 1] or 0
		if left <= 0 then return end
		local need = 0
		for _, w in ipairs(not tq and org.wounds or {}) do if D.ZoneOf(w, Body(target)) == zone then need = need + (tonumber(w[1]) or 0) end end
		-- pain and a missing hand make it slow, a doctor knows how
		local me = ply.organism
		local one = me.larmamputated or me.rarmamputated
		local per = 1.12 * (1 + 0.45 * clamp((me.pain or 0) / 100, 0, 1)) * (one and 1.5 or 1) * (hg.occs and hg.occs.Active(ply, "doctor") and 0.78 or 1)
		local use = min(need, left)
		-- (on the worst wound there)
		local place, side, worst = zone, 0, nil
		if not tq then
			for _, w in ipairs(org.wounds or {}) do
				if (not worst or w[1] > worst[1]) and D.ZoneOf(w, Body(target)) == zone then worst = w end
			end
			place, side = D.PlaceFor(target, worst, Body(target), zone)
		end
		local under = target.bandaged_limbs and target.bandaged_limbs[place]
		local s = { wep = wep, target = target, own = own, zone = zone, load = load[zone], use = use, given = 0, p = 0, at = CurTime(), per = per, beat = 0,
			turns = D.Turns(min(load[zone], left + 5)), under = clamp(D.TurnsOf(under) or 0, 0, 7), place = place, side = side, others = {}, mini = ply:GetInfoNum("hg_bandage_minigame", 0) > 0 }
		s.kit = kit
		s.sc = tq and ply:HasWeapon(D.SCISSORS)
		if tq then s.tq, s.hurt, s.was, s.bone, s.turns, s.per, s.under = true, hurt, hurt[1], bone, D.TQTURNS, per * 0.82, 0 end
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
			if s.tq then
				Sound(ply, "stretch", 58, 92 + 5 * b, b % 2 == 0 and 0.55 or 0.3)
				-- every turn holds back some of it
				s.hurt[1] = s.was * (1 - 0.75 * clamp(s.p / s.turns, 0, 1))
			elseif b % 2 == 0 and s.p < s.turns then Sound(ply, "pull", 56, 100, 0.42) else Sound(ply, "round", 54, 108, 0.5) end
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
				if not s.tq and not s.tore and f > 0.3 then s.tore = true Sound(ply, "rip", 58, 128, 0.5) end
				if not s.pat and f > 0.72 then s.pat = true Sound(ply, "pat", 56, 100, 0.7) end
				if f > (s.tq and TQFIN or FIN) then D.Stop(ply, "done") end
			else
				if not s.out and t > 0.45 then s.out = true Sound(ply, "unroll", 60, 104, 0.75) end
				if not s.mini then s.p = D.Pace(clamp((t - PULL) / s.per, 0, s.turns), s.turns, s.tq) end
				if s.p > 0 then Round(ply, s, now) end
				if s.tq and s.p >= s.turns then
					if not s.full then
						s.full = now
						Sound(ply, "stretch", 62, 84, 0.7)
					elseif s.snipped or not s.mini and now - s.full > (s.sc and SNIP or TEAR) then
						s.over = now
						if s.sc then Sound(ply, "snip", 62, 100, 0.8) else
							Sound(ply, "rip", 62, 92, 0.8)
							Sound(ply, "stretch", 60, 132, 0.7)
						end
					elseif now - s.full > 60 then D.Stop(ply) end
				elseif s.p >= s.turns then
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
		if s.tq and s.full and p > s.turns + 0.5 then
			if s.snipped or CurTime() - s.full < 0.35 then return end
			s.snipped = true
			net.Start("hg_dress_p")
			net.WriteEntity(ply)
			net.WriteFloat(s.turns + 1)
			net.SendPVS(Body(ply):GetPos())
			return
		end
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
	s.sc = net.ReadBool()
	local where = net.ReadUInt(5)
	s.bleeds = net.ReadUInt(4)
	if not IsValid(ply) or not s.zone then return end
	s.ply, s.info = ply, INFO[s.zone]
	s.tq = s.info.tq
	s.place = s.tq and s.zone or s.zone .. "@" .. where
	s.fin = s.tq and TQFIN or FIN
	if ply.hgDress then SafeRemoveEntity(ply.hgDress.roll) end
	ply.hgDress, going[ply] = s, s
	if s.mini and ply == LocalPlayer() and D.OpenGame then D.OpenGame(s) end
	-- (the body is measured while the end of it is still being pulled out)
	local body = BodyOf(target)
	if body and hg.Wraps and hg.Wraps.Rings then hg.Wraps.Rings(body, s.place) end
end)

net.Receive("hg_dress_p", function()
	local ply, p = net.ReadEntity(), net.ReadFloat()
	local s = IsValid(ply) and ply.hgDress
	if s and s.tq and p > s.turns + 0.5 then s.snipped, s.want = true, s.turns
	elseif s and ply ~= LocalPlayer() then s.want = max(s.want, p) end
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
				s.p = D.Pace(clamp((t - PULL) / s.per, 0, s.turns), s.turns, s.tq)
			elseif ply ~= LocalPlayer() then
				s.p = Lerp(1 - math.exp(-FrameTime() * 9), s.p, s.want)
				if s.turns - s.p < 0.02 then s.p = s.turns end
			end
			if s.tq then
				if s.p >= s.turns and not s.full then s.full = CurTime() end
				if s.full and not s.over and (s.snipped or not s.mini and CurTime() - s.full > (s.sc and SNIP or TEAR)) then s.over = CurTime() end
			elseif s.p >= s.turns and not s.over then s.over = CurTime() end
			s.f = s.over and CurTime() - s.over or 0
			s.g = s.full and CurTime() - s.full or 0 -- (since it is all wound on)
			-- it comes up, and goes away
			s.w = K(t, 0, 0.3) * (1 - K(s.f, s.fin - 0.3, s.fin - 0.02))
		end
	end
end)

---------------------------------------------------------------------------
-- the hands
---------------------------------------------------------------------------
local H
local ROLL = "models/fractured/bandage.mdl"
local BIG = "models/fractured/bandage_big.mdl"
local BAND = "models/fractured/tourniquet_roll.mdl"
local function RollOf(wpn, s)
	if wpn.IsTourniquet or s and s.tq then
		local k = 1.1 * (1 - 0.32 * clamp((s and s.p or 0) / D.TQTURNS, 0, 1))
		return BAND, 1.35 * k, k
	end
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
local function Put(c, side, palm, f, n, curl, w, reach, sink, thumb)
	c.palms = c.palms or {}
	c.palms[side] = palm
	local ang = H.PalmAngle(f, n)
	local pos = H.Reach(c.fr, side, H.WristFor(palm, ang), reach or 22)
	local pole = H.ElbowFor(c.fr, side, pos, ang)
	-- (the elbow of the hand that winds hangs: up in the air it would be in front of the eyes)
	if sink then pole = pole - c.fr.up * sink + c.fr.right * ((side == "R" and 1 or -1) * sink * 0.35) end
	if c.ent == c.ply then
		local elbow = H.Elbow(c.ply, c.fr[side], pole, pos)
		ang = H.Bend((pos - elbow):GetNormalized(), ang, 58, 38)
		c.ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		H.Pole(c.ply, side, pole, w)
		H.Place(c.ply, c.wpn, side, pos, ang, w)
		H.Fingers(c.ply, side, { -6 - 36 * curl, -9 - 46 * curl, -5 - 32 * curl, w = w, thumb = Angle(0, -12 * (1 - curl) - 20 * (thumb or 0), 0) })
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
	-- (to be cut free it is brought further across, to where it can be seen)
	local show = c.s.tq and K(c.s.g, 0, 0.36) * (1 - K(c.s.f, 0.5, 0.95)) or 0
	local tug = sin(c.s.p * 2 * pi) * 0.35 * (c.s.p > 0 and 1 or 0) - 0.4 * (c.s.nip or 0)
	local breath = 0.2 * sin(CurTime() * 1.6)
	if info.open then
		-- across the front, the inside of it turned up a little
		local hand = zone:sub(2) == "hand"
		local palm = fr.mid + fr.fwd * (15.5 + tug - 1.8 * show) - fr.right * (s * ((hand and 0.4 or 2.6) + 4.2 * show)) + fr.up * (-6.2 + breath - 1.4 * show)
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

-- what the shears do: two snips in the air to try them, under the band, and through it in three
-- bites (moments since the last turn, and how far they are open / how deep they are in)
local OPEN = { { 0.72, 3 }, { 0.84, 27 }, { 0.92, 2 }, { 1.01, 27 }, { 1.09, 2 }, { 1.24, 30 }, { 1.42, 28 }, { 1.55, 10 }, { 1.68, 25 }, { 1.8, 9 }, { 1.94, 24 }, { 2.15, 23 } }
local DEEP = { { 1.43, 0 }, { 1.55, 0.34 }, { 1.69, 0.34 }, { 1.8, 0.68 } }
local AFTER = { { 0, 23 }, { 0.055, 1 }, { 0.24, 3 }, { 0.32, 24 }, { 0.39, 1 } }
local CLICK = { 0.9, 1.07, 1.53, 1.78 }
local function Along(list, t)
	local a = list[1]
	if t <= a[1] then return a[2] end
	for i = 2, #list do
		local b = list[i]
		if t < b[1] then return Lerp(E((t - a[1]) / (b[1] - a[1])), a[2], b[2]) end
		a = b
	end
	return a[2]
end

-- all wound on: one hand (or the teeth) keeps the band pulled, the other comes with the shears
function D.SnipHands(c, free, at, axis, r, rr, dir, roll)
	local s, fr = c.s, c.fr
	local g, f = s.g, s.f
	local two = #free > 1
	local cutter, holder = free[1], free[2]
	local sgn0 = cutter == "R" and 1 or -1
	local edge = s.edge or at + dir * r
	local open, deep = Along(OPEN, g), Along(DEEP, g)
	if s.mini then open, deep = s.gameOpen or max(open, 20 * K(g, 1.2, 1.4)), s.gameDeep or 0 end
	if f > 0 then open, deep = Along(AFTER, f), 1 end
	-- every bite tugs at the band, and at whoever wears it
	s.nip = clamp((deep - (s.deepWas or 0)) * 9, 0, 1) * (f > 0 and 0 or 1)
	s.tug = Lerp(1 - math.exp(-FrameTime() * 16), s.tug or 0, s.nip)
	s.deepWas = Lerp(1 - math.exp(-FrameTime() * 9), s.deepWas or 0, deep)
	if not s.mini or c.ply ~= LocalPlayer() then
		local n = s.clicks or 0
		if f <= 0 and CLICK[n + 1] and g > CLICK[n + 1] then
			s.clicks = n + 1
			c.ply:EmitSound("weapons/zmirli/shared/cloth_soft" .. (n % 3 + 1) .. ".wav", 54, 104 - n * 2, n < 2 and 0.4 or 0.7)
		elseif f > 0.36 and not s.flick then
			s.flick = true
			c.ply:EmitSound("weapons/nmrih/items/clothes_generic_foley_02.wav", 50, 100, 0.35)
		end
	end
	-- where the end is held
	local hold
	if two then hold = at + dir * (r + 7.2) + fr.fwd * 0.6
	else
		hold = Mouth(c)
		-- (through your own eyes: under them, or all you would see of it is its edge)
		if c.ply == LocalPlayer() and EyePos():DistToSqr(hold) < 12 * 12 then hold = hold - fr.up * 3.6 + fr.right * (sgn0 * 3.4) + fr.fwd * 1.6 end
	end
	local band = hold - edge
	local len = band:Length()
	if len < 0.5 then band, len = dir, 1 else band = band / len end
	-- (the less of it holds, the more it gives)
	hold = edge + band * (min(len, 13) + 0.7 * deep * (f > 0 and 0 or 1) - 0.35 * s.tug)
	local shiver = sin(CurTime() * 23) * (0.05 + 0.08 * deep) + sin(CurTime() * 1.7) * 0.12
	local cut = edge + band * min(two and 2.6 or 3.2, len * 0.42) + axis * shiver * 0.35

	local out = K(f, 0.44, 0.88) -- put away
	local function Rest(side)
		local sgn = side == "R" and 1 or -1
		return fr.mid + fr.fwd * 7 + fr.right * (sgn * 8.5) - fr.up * 15
	end

	-- the shears: across the band, from the side that hand comes from
	local sgn = cutter == "R" and 1 or -1
	local bl = axis - band * axis:Dot(band)
	if bl:LengthSqr() < 0.05 then bl = fr.right * -sgn end
	bl:Normalize()
	-- (a right hand points to the left, unless the band lies the other way)
	local side = bl:Dot(fr.right) * sgn
	if abs(side) > 0.25 and side > 0 or abs(side) <= 0.25 and bl:Dot(cut - fr[cutter]) < 0 then bl = -bl end
	if not two then
		-- on the own upper arm there is only one way in: from below, out of the middle, at a slant
		local a = (cut - (fr.mid + fr.fwd * 11 + fr.right * (sgn * 4) - fr.up * 7)):GetNormalized()
		bl = (a - band * (a:Dot(band) * 0.6)):GetNormalized()
	end
	local across = axis - band * axis:Dot(band)
	if across:LengthSqr() < 0.0001 then across = bl end
	across:Normalize()
	if across:Dot(bl) < 0 then across = -across end
	local first = two and 0 or K(g, 0, 0.28) * (1 - K(g, 0.28, 0.46)) -- (one hand: the end goes between the teeth first)
	local show = K(g, 0.46, 0.76)
	local come = K(g, 1.09, 1.38)
	-- the screw: short of the band, a little further on with every bite. It jumps back when it is through
	local pop = K(f, 0.0, 0.06) * (1 - K(f, 0.08, 0.4))
	local pivot = cut - bl * (2.05 - 0.75 * deep + 0.16 * (open / 27) + 1.1 * K(f, 0.05, 0.3)) + band * (0.7 * pop) + bl * 0.5 * pop
	local grip = pivot - bl * 2.9
	local ready = fr.mid + fr.fwd * 13 + fr.right * (sgn * 5.4) + fr.up * (-3.2 + 0.25 * sin(g * 9))
	-- (up out of the pocket in a bow, not in a line)
	local palm = LerpVector(show, Rest(cutter), ready) + fr.right * (sgn * 2.6 * sin(show * pi)) + fr.fwd * (1.5 * sin(show * pi))
	palm = LerpVector(come, palm, grip) + band * (1.5 * sin(come * pi))
	palm = LerpVector(out, palm, Rest(cutter)) + fr.right * (sgn * 2.2 * sin(out * pi))
	local aim = (fr.fwd * 0.8 - fr.right * (sgn * 0.42) + fr.up * 0.42):GetNormalized()
	local fingers = LerpVector(show, fr.fwd * 0.6 - fr.up * 0.8, aim)
	fingers = LerpVector(come, fingers, bl * 0.9 + band * 0.08)
	fingers = LerpVector(out, fingers, -fr.up * 0.9 + fr.fwd * 0.3):GetNormalized()
	local normal = (-fr.right * sgn * 0.9 - fr.up * (0.35 + 0.25 * s.tug)):GetNormalized()
	normal = (normal - fingers * normal:Dot(fingers)):GetNormalized()
	local wide = clamp(open / 27, 0, 1)
	local curl = 0.68 - 0.3 * wide * max(show, come)
	if first > 0 then
		palm = LerpVector(first, palm, Mouth(c) + fr.fwd * (rr + 0.7) + fr.right * (sgn * 0.8))
		normal = LerpVector(first, normal, (-fr.fwd * 0.55 - fr.right * (sgn * 0.8)):GetNormalized()):GetNormalized()
		fingers = LerpVector(first, fingers, (fr.up * 0.75 - fr.right * (sgn * 0.45) + fr.fwd * 0.2):GetNormalized()):GetNormalized()
	elseif not two and g < 0.28 then
		palm = LerpVector(K(g, 0, 0.28), roll + dir * rr * 0.85, palm)
	end
	Put(c, cutter, palm, fingers, normal, curl, s.w, nil, nil, wide)
	if g > 0.44 and f < 0.84 then
		-- they are spun round the thumb on the way up, and once more when it is done
		local spin = 360 * (1 - K(g, 0.46, 0.8)) + 360 * K(f, 0.4, 0.74)
		s.shears = { side = cutter, at = pivot, bl = bl, band = band, open = open, k = come * (1 - out), spin = spin, aim = aim }
	end

	s.holder, s.palm = nil, nil
	if two then
		local hs = holder == "R" and 1 or -1
		-- it lets go with a jerk when the band is through, looks at whether it holds, and goes down
		local h = LerpVector(K(g, 0, 0.3), roll, hold)
		h = LerpVector(out, h + band * (4.2 * pop) + fr.fwd * (0.8 * pop), Rest(holder))
		local nn = (-band * 0.25 - fr.right * hs * 0.8):GetNormalized()
		local hf = (band * 0.7 + fr.fwd * 0.4):GetNormalized()
		local p = h - nn * (rr * 0.85)
		Put(c, holder, p, hf, nn, 0.7, s.w)
		s.holder, s.palm, s.side, s.grip = holder, p, holder, h
	else
		s.grip = hold + band * rr
	end
	s.tail = { edge = edge, hold = two and s.grip or hold, cut = cut, band = band, bl = across, deep = deep }
end

-- no scissors: the same, but it is torn off. The end between the teeth (or in the other hand), a
-- turn of it round the fist, and three pulls, each of them further than the last
local STRAIN = { { 0.62, 0 }, { 0.98, 1 }, { 1.08, 1 }, { 1.22, 0.2 }, { 1.32, 0.2 }, { 1.62, 1 }, { 1.72, 1 }, { 1.86, 0.25 }, { 1.98, 0.25 }, { 2.3, 1 }, { 2.6, 1.2 } }
local TEARS = { { 0.9, 0 }, { 1.05, 0.26 }, { 1.52, 0.26 }, { 1.7, 0.56 }, { 2.2, 0.56 }, { 2.6, 0.84 } }
local CREAK = { 0.74, 1.4, 2.06 }
function D.TearHands(c, free, at, axis, r, rr, dir, roll)
	local s, fr = c.s, c.fr
	local g, f = s.g, s.f
	local two = #free > 1
	local puller, holder = free[1], free[2]
	local sgn = puller == "R" and 1 or -1
	local edge = s.edge or at + dir * r
	local pull, deep = Along(STRAIN, g), Along(TEARS, g)
	if s.mini then pull, deep = s.gamePull or 0.3 * K(g, 0.5, 0.9), s.gameDeep or 0 end
	local gone = f > 0 and 1 - K(f, 0, 0.16) or 1
	s.tug = f > 0 and 0 or pull
	if not s.mini or c.ply ~= LocalPlayer() then
		local n = s.clicks or 0
		if f <= 0 and CREAK[n + 1] and g > CREAK[n + 1] then
			s.clicks = n + 1
			c.ply:EmitSound("ground_control/player/bandage" .. (n % 3 + 1) .. ".mp3", 56, 100 - n * 2, 0.5)
		end
	end
	local hold
	if two then hold = at + dir * (r + 7.2) + fr.fwd * 0.6
	else
		hold = Mouth(c)
		if c.ply == LocalPlayer() and EyePos():DistToSqr(hold) < 12 * 12 then hold = hold - fr.up * 3.6 + fr.right * (sgn * 3.4) + fr.fwd * 1.6 end
	end
	local band = hold - edge
	local len = band:Length()
	if len < 0.5 then band, len = dir, 1 else band = band / len end
	len = min(len, 13)
	local shake = (sin(CurTime() * 43) * 0.16 + sin(CurTime() * 29) * 0.1) * (f > 0 and 0 or pull)
	-- the fist takes it near the limb and goes away from the teeth: down, and out to the front
	local away = (fr.fwd * 0.75 - fr.up * 0.55 + fr.right * (sgn * 0.35) - band * 0.35):GetNormalized()
	local take, wound = K(g, 0.3, 0.52), K(g, 0.46, 0.68)
	local round = wound * 2 * pi
	local grip = edge + band * min(3.4, len * 0.45)
	local fist = grip + away * ((3.1 * pull + 0.5) * gone * wound + 5.5 * K(f, 0, 0.07) * (1 - K(f, 0.1, 0.38))) + axis * shake
	hold = edge + band * len + (two and band * (2.2 * pull * gone) or vector_origin)
	local tear = LerpVector(0.4, fist, hold) - away * (0.3 * pull)

	local out = K(f, 0.62, 0.98)
	local function Rest(side)
		local sg = side == "R" and 1 or -1
		return fr.mid + fr.fwd * 7 + fr.right * (sg * 8.5) - fr.up * 15
	end
	-- (once round the fist)
	local side = axis - band * axis:Dot(band)
	if side:LengthSqr() < 0.01 then side = fr.right end
	side:Normalize()
	local turn = side:Cross(band)
	local loop = (side * (cos(round) - 1) + turn * sin(round)) * (1.7 * sin(wound * pi))
	local from = two and Rest(puller) or roll + dir * rr * 0.85
	local first = two and 0 or K(g, 0, 0.2) * (1 - K(g, 0.22, 0.42))
	local palm = LerpVector(take, from, fist + loop)
	-- (the hand goes on where the forearm points: thumb up to take it, turned over to pull)
	local arm = (palm - (fr[puller] + fr.fwd * 5 + fr.right * (sgn * 4) - fr.up * 10)):GetNormalized()
	local fingers = LerpVector(take, fr.fwd, arm):GetNormalized()
	local flat = fr.up:Cross(fingers) * sgn
	flat:Normalize()
	local normal = (flat * (1 - 0.65 * wound) - fr.up * wound + fr.fwd * (0.35 * sin(round))):GetNormalized()
	-- what is left on the limb is pressed flat and tucked under
	local tuck = K(f, 0.3, 0.44) * (1 - out)
	if tuck > 0 then
		local pat = sin(clamp((f - 0.42) / 0.2, 0, 1) * pi)
		palm = LerpVector(tuck, palm, edge + dir * (1.5 - 0.7 * pat) + axis * (0.9 * sin(f * 21)))
		fingers = LerpVector(tuck, fingers, (palm - (fr[puller] + fr.fwd * 7 + fr.right * (sgn * 2) - fr.up * 9)):GetNormalized()):GetNormalized()
		normal = LerpVector(tuck, normal, (flat - dir * 0.5 - fr.up * 0.3):GetNormalized()):GetNormalized()
	end
	palm = LerpVector(out, palm, Rest(puller))
	fingers = LerpVector(out, fingers, fr.fwd * 0.4 - fr.up * 0.8):GetNormalized()
	if first > 0 then
		palm = LerpVector(first, palm, Mouth(c) + fr.fwd * (rr + 0.7) + fr.right * (sgn * 0.8))
		normal = LerpVector(first, normal, (-fr.fwd * 0.55 - fr.right * (sgn * 0.8)):GetNormalized()):GetNormalized()
		fingers = LerpVector(first, fingers, (fr.up * 0.75 - fr.right * (sgn * 0.45) + fr.fwd * 0.2):GetNormalized()):GetNormalized()
	end
	normal = (normal - fingers * normal:Dot(fingers)):GetNormalized()
	Put(c, puller, palm, fingers, normal, Lerp(tuck, 0.55 + 0.45 * wound * (1 - out), 0.2), s.w)

	s.holder, s.palm = nil, nil
	if two then
		local hs = holder == "R" and 1 or -1
		local pop = K(f, 0, 0.07) * (1 - K(f, 0.1, 0.42))
		local h = LerpVector(K(g, 0, 0.3), roll, hold)
		h = LerpVector(K(f, 0.44, 0.88), h + band * (4.6 * pop) + axis * shake, Rest(holder))
		local nn = (-band * 0.25 - fr.right * hs * 0.8):GetNormalized()
		local hf = (band * 0.7 + fr.fwd * 0.4):GetNormalized()
		local p = h - nn * (rr * 0.85)
		Put(c, holder, p, hf, nn, 0.9, s.w)
		s.holder, s.palm, s.side, s.grip = holder, p, holder, h
	else
		s.grip = hold + band * rr
	end
	s.tail = { edge = edge, hold = two and s.grip or hold, cut = tear, band = band, bl = side, deep = deep, fist = wound > 0.05 and LerpVector(wound, grip, fist) or nil, tear = true, pull = pull }
end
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
	if own and info.arm and Can(ply, info.arm) then
		local wrist, elbow = Offer(c, info.arm, info, s.zone, t, w)
		local z = W.Zones[s.place]
		local rings = W.Rings(ent, s.place)
		r = rings and rings[1].r or z.r
		if info.open then
			axis = (wrist - elbow):GetNormalized()
			at = s.zone:sub(2) == "hand" and wrist + axis * 2.4 or LerpVector((z.from + z.to) / 2, elbow, wrist)
		else
			axis = (elbow - fr[info.arm]):GetNormalized()
			at = LerpVector((z.from + z.to) / 2, fr[info.arm], elbow)
		end
	else
		at, axis, r = W.Where(IsValid(body) and body or ent, s.place)
		if not at then return end
	end

	-- 2. the roll goes round it
	local _, rr, scale = RollOf(wpn, s)
	local u = fr.fwd - axis * fr.fwd:Dot(axis)
	if u:LengthSqr() < 0.12 then u = fr.up - axis * fr.up:Dot(axis) end
	u:Normalize()
	local v = axis:Cross(u)
	local th = -0.9 + s.p * 2 * pi
	local tight = sin(clamp((s.tq and s.g or s.f) / 0.3, 0, 1) * pi)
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
	s.shears = nil
	if s.tq and s.g > 0 then
		local free = {}
		for _, side in ipairs({ "R", "L" }) do
			if Can(ply, side) and not (own and info.arm == side) then free[#free + 1] = side end
		end
		if #free == 0 then return end
		D[s.sc and "SnipHands" or "TearHands"](c, free, at, axis, r, rr, Dir(th), roll)
		s.free, s.mouth, s.drawn, s.ent = roll, Mouth(c), FrameNumber(), ent
		return
	end

	-- 3. whose turn it is
	local hands = {}
	for _, side in ipairs({ "R", "L" }) do
		if Can(ply, side) and not (own and info.arm == side) then hands[#hands + 1] = side end
	end
	if #hands == 0 then return end
	local one = #hands == 1
	local started = K(t, PULL - 0.35, PULL)
	s.strip = nil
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
				-- (through your own eyes it would fill the whole view up there)
				if ply == LocalPlayer() and EyePos():DistToSqr(mouth) < 12 * 12 then bite = bite + fr.fwd * 4 - fr.up * 4.5 + fr.right * (sgn * 1.5) end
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
			-- the free hand brings a strip of tape, presses it on and strokes it flat
			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.66) * (1 - K(s.f, 1.16, FIN))
			local rest = fr.mid + fr.fwd * 10 + fr.right * (sgn * 8.5) - fr.up * 12
			if one then rip, pat = K(s.f, 0.2, 0.36), K(s.f, 0.44, 0.68) * (1 - K(s.f, 1.16, FIN)) end
			if holds and not (one and s.f > 0.42) then
				grip = LerpVector(rip, grip, rest)
				palm = grip + dir * (rr * 0.85) * (1 - rip) + fr.right * (sgn * rr * 0.85 * rip)
				n = LerpVector(rip, n, -fr.right * sgn):GetNormalized()
				f = LerpVector(rip, f, fr.fwd):GetNormalized()
			else
				if one then
					-- (the roll is put away first, the same hand comes back with the tape)
					palm, n, f, holder = rest + fr.right * (sgn * rr * 0.85), -fr.right * sgn, fr.fwd, nil
					s.put = true
				end
				local tap = 1.6 * (1 - K(s.f, 0.62, 0.72)) + 0.5 * sin(clamp((s.f - 0.94) / 0.14, 0, 1) * pi)
				local rub = K(s.f, 0.74, 0.92) - K(s.f, 0.96, 1.12)
				local near = at + from * (r + 0.8 + tap) + axis:Cross(from) * (1.5 * rub - 0.5) + axis * (0.4 * rub)
				if pat > 0.05 then s.strip = { side = side, k = pat, down = K(s.f, 0.66, 0.74) } end
				palm = LerpVector(pat, palm, near)
				n = LerpVector(pat, n, -from):GetNormalized()
				f = LerpVector(pat, f, (at - fr[side]):GetNormalized()):GetNormalized()
				curl = Lerp(pat, curl, 0.26 - 0.12 * K(s.f, 0.7, 0.8))
			end
		end

		if holder == side then
			s.palm, s.side, s.grip = palm, side, grip
		end
		Put(c, side, palm, f, n, curl, w, nil, own and info.arm and 7 or 2.5)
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
	local mdl, rr, scale = RollOf(wpn, s)
	local m = RollModel(s, mdl)
	if s.shears then D.DrawShears(s) end
	if not m or s.put then return true end
	local pos = s.free
	if s.tq and s.g > 0 and not s.holder then
		-- between the teeth, and dropped when it is cut
		pos = LerpVector(K(s.g, 0, 0.3), s.free, s.grip or s.free)
		if s.f > 0.1 then pos = pos - Vector(0, 0, 200 * (s.f - 0.1) ^ 2) end
	elseif s.holder and s.palm then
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
	-- (what is between your own teeth is not in front of your eyes)
	if not gone and s.tq and not s.holder and ply == LocalPlayer() and EyePos():DistToSqr(s.pos) < 40 * 40 then gone = true end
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

-- the shears, in the hand that is really there, open as far as the hand is (cl_shears.lua)
function D.DrawShears(s)
	local sh = s.shears
	local hm = H.BoneMat(s.ent, "ValveBiped.Bip01_" .. sh.side .. "_Hand")
	if not hm or not hg.Shears then return end
	local ha = hm:GetAngles()
	local palm = hm:GetTranslation() + ha:Forward() * 3.3 + ha:Right() * 0.7
	local d = (ha:Forward() * 0.92 + ha:Right() * 0.12):GetNormalized()
	local up = LerpVector(sh.k, ha:Up(), sh.band):GetNormalized()
	d = LerpVector(sh.k, d, sh.bl):GetNormalized()
	up = (up - d * up:Dot(d)):GetNormalized()
	local pos = palm + d * 2.9
	if abs(sh.spin) > 0.5 and abs(sh.spin) < 359.5 then
		-- (round the finger that is through the ring)
		local a = d:AngleEx(up)
		a:RotateAroundAxis(up, sh.spin)
		d = a:Forward()
		pos = palm + d * 2.9
	end
	hg.Shears.Draw(LerpVector(0.55 * sh.k, pos, sh.at), d, up, sh.open, 0.94)
end
-- a band that is being wound on (cl_bandage_wraps.lua draws the finished ones)
function D.DrawBand(ent)
	local W = hg.Wraps
	for ply, s in pairs(going) do
		if s.tq and IsValid(s.target) and BodyOf(s.target) == ent and (s.w or 0) > 0 then
			local at, axis, r, m, rings = W.Where(ent, s.zone)
			if m then
				if not s.phase and s.p > 0 and s.pos then
					s.phase = math.floor(((W.PhaseOf(m, rings, s.pos) - s.p) % 1) * 8) / 8
					local who = ent:IsRagdoll() and IsValid(ent:GetNWEntity("ply")) and ent:GetNWEntity("ply") or ent
					who.hgTqPhase = who.hgTqPhase or {}
					who.hgTqPhase[s.zone] = s.phase * 8
				end
				if s.phase then
					W.Part(ent, s.zone, s.p, s.phase, 0, 0)
					s.edge = W.EndAt(m, rings, max(s.p, 0.02), s.phase)
					s.start = W.EndAt(m, rings, 0.001, s.phase)
					if s.f > 0.12 then W.Knot(m, rings, s.turns, s.phase) end
					if s.g > 0 then W.Ahead(ent, s.zone, W.TqTurns, s.phase) end
				else
					s.edge, s.start = nil, nil
				end
				s.edgeN = FrameNumber()
			end
		end
	end
end

-- the cloth on a body that is being bandaged (cl_bandage_wraps.lua draws the finished ones)
function D.DrawOn(ent)
	local W = hg.Wraps
	for ply, s in pairs(going) do
		if not s.tq and IsValid(s.target) and BodyOf(s.target) == ent and (s.w or 0) > 0 then
			local at, axis, r, m, rings = W.Where(ent, s.place)
			if m then
				if not s.phase and s.p > 0 and s.pos then
					-- (in eighths, so that the finished one ends where this one did)
					s.phase = math.floor(((W.PhaseOf(m, rings, s.pos) - s.p) % 1) * 8 + 0.5) % 8 / 8
					local who = ent:IsRagdoll() and IsValid(ent:GetNWEntity("ply")) and ent:GetNWEntity("ply") or ent
					who.hgWrapPhase = who.hgWrapPhase or {}
					who.hgWrapPhase[s.place] = s.phase * 8
					-- where it bleeds: on the side that faces him, and whoever stands before him
					local at = s.c.at
					local out = (s.target == ply and Mouth(s.c) - at or s.c.fr.mid - at):GetNormalized() * 8
					if s.target == ply then out = out + s.c.fr.fwd * (s.info.arm and 2 or 9) else out = out + s.c.fr.up * 5 end
					s.spot = s.bleeds > 0 and W.SideOf(rings, s.bleeds) / 8 or math.floor(W.PhaseOf(m, rings, at + out) * 8 + 0.5) % 8 / 8
					who.hgWrapSpot = who.hgWrapSpot or {}
					who.hgWrapSpot[s.place] = s.spot * 8
				end
				if s.phase then
					W.Part(ent, s.place, s.p, s.phase, clamp((s.turns - 1) / 5, 0.2, 1), s.under, s.f > 0.68 and (s.f > 0.96 and 1 or 0.5) or 0, s.spot)
					s.edge = W.EndAt(m, rings, max(s.p, 0.02), s.phase)
					s.start = W.EndAt(m, rings, 0.001, s.phase)
					-- (the finished one is made in pieces while the tape goes on)
					if s.f > 0 then W.Ahead(ent, s.place, max(s.under > 0 and s.under + 1 or 0, s.turns), s.phase, s.spot) end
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
			local mat
			if s.tq then mat, wide = W.Rubber, 1.2 end
			local teeth = s.info.arm and s.ent == BodyOf(s.target)
			local skirt = s.c.rr * 0.8
			-- in the teeth it is gathered; what hangs from your own is right under your eyes, and only
			-- its far part is seen
			local mine = teeth and ply == LocalPlayer() and EyePos():DistToSqr(s.mouth or s.pos) < 30 * 30
			local function Bite(to) return mine and LerpVector(0.4, s.mouth, to) or s.mouth, wide * (mine and 0.62 or 0.42) end
			if s.strip and s.f > 0.42 and s.strip.down < 1 then
				-- the tape on its way
				local hm = H.BoneMat(s.ent, "ValveBiped.Bip01_" .. s.strip.side .. "_Hand")
				if hm then
					local ha = hm:GetAngles()
					local tip = hm:GetTranslation() + ha:Forward() * 6.6 + ha:Right() * 1.3
					local go = axis:Cross(tip - s.c.at):GetNormalized()
					W.Strip(tip - go * 1.05, tip + go * 1.05, axis, 0.6, 0, nil, W.Tape)
				end
			end
			if t < PULL + 0.02 and s.p <= 0 then
				local from, thin = s.pinch, wide * 0.7
				if teeth and t > 0.44 then from, thin = Bite(s.pos) end
				if from and (teeth or t > 0.3) then W.Strip(from, s.pos - (s.pos - from):GetNormalized() * skirt * 0.4, axis, wide, 0.9 * (1 - K(t, 0.55, 0.8)), nil, mat, thin) end
			elseif s.tq and s.g > 0 and s.tail then
				local tail, up = s.tail, Vector(0, 0, 1)
				if s.f <= 0 and tail.tear and tail.fist then
					-- over the fist, and thinner and thinner between it and what holds the other end
					local thin = wide * (1 - 0.22 * tail.pull) * (1 - 0.72 * tail.deep)
					W.Strip(tail.edge, tail.fist, axis, wide, 0.05, nil, mat)
					W.Strip(tail.cut, tail.fist, axis, wide * (1 - 0.15 * tail.pull), 0, nil, mat, thin)
					W.Strip(tail.cut, tail.hold, axis, wide * (1 - 0.15 * tail.pull), 0, nil, mat, thin)
				elseif s.f <= 0 and (tail.deep or 0) < 0.02 then
					W.Strip(tail.edge, tail.hold, axis, wide, 0.04, nil, mat)
				elseif s.f <= 0 then
					-- cut into: it gapes at the side the blades came from, and only the rest of it holds
					local d = tail.deep
					local at = tail.cut + tail.bl * (wide / 2 * d)
					local thin, on = wide * (1 - d), tail.cut + tail.band * 1.5
					W.Strip(at, tail.edge, axis, wide, 0, nil, mat, thin)
					W.Strip(at, on, axis, wide, 0, nil, mat, thin)
					W.Strip(on, tail.hold, axis, wide, 0.02, nil, mat)
				else
					-- cut: what is left on the limb falls against it, the rest snaps back to the hand
					local k = K(s.f, 0, 0.16)
					if s.f < 0.14 then W.Strip(tail.edge, LerpVector(k, tail.cut, tail.edge), axis, wide, 0, nil, mat) end
					if s.pos and s.f < s.fin - 0.25 and (s.holder or not mine) then
						local long = 4.6 * (1 - 0.45 * k)
						local d = LerpVector(k, -tail.band, -up + tail.band * 0.15):GetNormalized()
						W.Strip(s.pos, s.pos + d * long, axis, wide, 0, nil, mat)
					end
				end
			elseif s.edge and s.edgeN == n and s.f < 0.32 then
				-- (it goes slack behind the limb and is pulled tight at the end of every turn)
				W.Strip(s.edge, s.pos + (s.edge - s.pos):GetNormalized() * skirt, axis, wide, s.tq and 0.03 or 0.1 + 0.5 * sin((s.p % 1) * pi) ^ 2, nil, mat)
				-- the end stays in the teeth until the first turn holds it
				if teeth and s.p < 0.7 and s.start then
					local at, thin = Bite(s.start)
					local let = K(s.p, 0.5, 0.7)
					W.Strip(LerpVector(let, at, s.start - s.c.fr.up * 3 + s.c.fr.fwd), s.start, axis, wide * 0.95, 0.3 + 0.8 * let * (1 - let), nil, mat, Lerp(let, thin, wide * 0.8))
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
local function By(list, zone)
	zone = INFO[zone].base or zone
	return list[zone] or list[zone:sub(2)] or 0
end

-- the whole of him works at it: the shoulders go round with the roll, the back pulls when it is
-- pulled tight, the head follows the hands (and the teeth let go of the end with a jerk)
function D.Body(ply)
	local s = ply.hgDress
	if not s or not s.w then return end
	local w, c = s.w, s.c
	local t = CurTime() - s.at
	local C = hg.Craft
	local turn, on = s.p * 2 * pi, s.p > 0 and s.f <= 0 and 1 or 0
	-- (the tail comes off the roll, and the last pull)
	local rip = sin(clamp((t - 0.45) / 0.3, 0, 1) * pi)
	local tight = sin(clamp((s.tq and s.g or s.f) / 0.34, 0, 1) * pi)
	-- (with the shears he bends over it, goes along with every bite, and jerks back when it gives)
	local snip = s.tq and K(s.g, s.sc and 0.9 or 0.5, s.sc and 1.35 or 0.75) * (1 - K(s.f, 0.02, 0.35)) or 0
	local bite, give = (s.tug or 0) * snip, s.tq and s.f > 0 and sin(clamp(s.f / 0.32, 0, 1) * pi) or 0
	local pat = s.f > 0.5 and sin(clamp((s.f - 0.5) / 0.3, 0, 1) * pi) or 0
	local lean, drop, tw, ro, sh, nod, look = 0, 0, 0, 0, 0, 0, 0
	if c and c.palms and C and C.Watch then
		C.Watch(c, c.fr, c.palms.R or c.palms.L, c.palms.L or c.palms.R)
		c.w = w
		lean, drop, tw, ro, sh, nod, look = C.Follow(c, 0, 0)
	end
	local swing = sin(turn) * on
	local round = cos(turn) * on
	if BodyOf(s.target) ~= BodyOf(ply) then
		-- down to whoever lies there
		local low = c and c.at and clamp((ply:GetPos().z + 44 - c.at.z) / 26, 0, 1) or 0
		return (6 + 27 * low + 1.6 * swing - 5 * tight + 2 * pat + (s.sc and 4 or 2) * snip + (s.sc and 2.5 or -5) * bite - 6 * give) * w + 0.4 * lean, (9 * low + 0.5 * tight) * w + 0.4 * (drop or 0), (tw or 0) + (3.5 * round - 4 * tight) * w, (ro or 0) + 2 * swing * w, sh or 0, (nod or 0) * 0.7 + 3 * low * w, look or 0, 4 * low * w, 0
	end
	local arm = s.info and s.info.arm
	local side = arm == "R" and -1 or arm == "L" and 1 or 0
	return (By(LEAN, s.zone) + 1.5 * swing - 4 * rip - 5 * tight + 2 * pat + (s.sc and 5 or 3) * snip + (s.sc and 3 or -4) * bite - 7 * give) * w + 0.35 * lean, (0.3 + 0.7 * tight + 0.3 * rip + 0.25 * abs(swing)) * w + 0.35 * (drop or 0),
		(tw or 0) * 0.7 + (3 * round + side * (4 + 5 * tight)) * w, (ro or 0) + (1.6 * swing - 2 * side * tight) * w, (sh or 0) + 0.35 * swing * w,
		(nod or 0) * 0.8 + (6 * rip - 9 * tight + 3 * pat + (s.sc and 8 or 5) * snip + (s.sc and 4 or -13) * bite - 12 * give) * w, (look or 0) * 0.8 + (side * 8 + 5 * rip * (side == 0 and 1 or side)) * w, 0, 0
end

-- the face: minding it, teeth on the end of the bandage, and it hurts when it is pulled tight
local mien = {}
function D.Face(ply)
	local s = ply.hgDress
	if not s or not s.w then return end
	local w, t = s.w, CurTime() - s.at
	local own = BodyOf(s.target) == BodyOf(ply)
	local bite = own and s.info and s.info.arm and s.p < 0.7 and clamp((t - 0.2) / 0.15, 0, 1) or 0
	local tight = sin(clamp((s.tq and s.g or s.f) / 0.4, 0, 1) * pi)
	local snip = s.tq and K(s.g, 0.9, 1.3) * (1 - K(s.f, 0, 0.3)) or 0
	tight = max(tight, (s.sc and 0.75 or 1) * (s.tug or 0) * snip, s.tq and s.f > 0 and 0.8 * sin(clamp(s.f / 0.5, 0, 1) * pi) or 0)
	mien.probe = max(0.5, 0.95 * snip) * w * (1 - tight)
	mien.grimace = max(0.75 * bite, (own and 0.9 or 0.45) * tight) * w
	mien.pain = (own and (s.tq and 0.8 or 0.55) or 0) * tight * w
	mien.squint = max((own and 0.7 or 0.2) * tight, 0.4 * snip) * w
	return mien, 0.08 * bite * w, (own and 0.6 or 0) * tight * w
end

local function LookAtIt(ply, view)
	local s = ply.hgDress
	if not s or not s.w or not view.angles or BodyOf(s.target) ~= ply or s.mini then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local p, y = view.angles.p * 0.3 + By(LOOK, s.zone), 0
	-- to where the hands are, a little above the middle of it
	local at = s.c and s.c.at
	if at and view.origin and s.info.arm then
		local to = (at - view.origin):Angle()
		p = clamp(math.NormalizeAngle(to.p) - 9, 12, 52)
		y = clamp(math.NormalizeAngle(to.y - view.angles.y), -32, 32) * 0.7
	end
	-- the shears: right at the band they go through
	local cut = s.tail and s.tail.cut
	if s.tq and s.g > 0 and cut and view.origin then
		local to, k = (cut - view.origin):Angle(), K(s.g, 0.1, 0.6) * (1 - K(s.f, 0.5, 1))
		p = Lerp(k, p, clamp(math.NormalizeAngle(to.p) + 2, -10, 68))
		y = Lerp(k, y, clamp(math.NormalizeAngle(to.y - view.angles.y), -55, 55))
	end
	s.lookP = Lerp(1 - math.exp(-FrameTime() * 7), s.lookP or view.angles.p, p)
	s.lookY = Lerp(1 - math.exp(-FrameTime() * 7), s.lookY or 0, y)
	view.angles.p = clamp(Lerp(s.w, view.angles.p, s.lookP), -89, 89)
	view.angles.y = view.angles.y + s.lookY * s.w
end
hook.Add("PostHGCalcView", "hg_dress", LookAtIt)
hook.Add("PostPostHGCalcView", "hg_dress", LookAtIt) -- (bandages have no camera of their own: cl_camera.lua)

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