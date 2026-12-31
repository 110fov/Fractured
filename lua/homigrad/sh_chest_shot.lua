-- Shot through a lung: a step or two back with the blow, a hand goes to the chest and stays there
-- for a while, bent over it, short of breath. (The wound itself: organism/tier_1/modules_input/sv_organs.lua)
--   hg_chest_shot [L|R] [player]   (admins) to look at it
hg = hg or {}
local LEN, LENWEP = 6, 3.6

if SERVER then
	local THROUGH = {
		"A bullet just ripped through my chest...", "My chest..", "It went right through my chest...",
		"I can't... my chest...", "Something tore through my chest..",
	}
	local OTHER = { "My chest..", "It's in my chest...", "Something went deep into my chest..." }

	function hg.ChestShot(ply, side, from, bullet)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		local org, now = ply.organism, CurTime()
		if not org or org.otrub or now < (ply.hgChestNext or 0) then return end
		ply.hgChestNext = now + 7
		local list = bullet and THROUGH or OTHER
		if ply.Notify then ply:Notify(list[math.random(#list)], 5, "hg_chest_shot", 0.15, nil, Color(255, 120, 110)) end
		if IsValid(ply.FakeRagdoll) or ply:InVehicle() then return end
		local MC = hg.MeleeCombat
		if MC and MC.StumbleBack then MC.StumbleBack(ply, from, 0.95) end
		local wep = ply:GetActiveWeapon()
		local bare = not IsValid(wep) or wep:GetClass() == "weapon_hands_sh"
		ply:SetNWInt("hgChestSide", side == "L" and 1 or 2)
		ply:SetNWFloat("hgChest", now + (bare and LEN or LENWEP))
	end

	local function Over(ply) if ply:GetNWFloat("hgChest", 0) > CurTime() then ply:SetNWFloat("hgChest", 0) end end
	hook.Add("PlayerSpawn", "hg_chest_shot", Over)
	hook.Add("PlayerDeath", "hg_chest_shot", Over)

	concommand.Add("hg_chest_shot", function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local target = IsValid(ply) and ply or player.GetAll()[1]
		if args[2] then for _, p in player.Iterator() do if string.find(string.lower(p:Nick()), string.lower(args[2]), 1, true) then target = p break end end end
		if not IsValid(target) then return end
		target.hgChestNext = 0
		hg.ChestShot(target, args[1] == "R" and "R" or "L", target:GetPos() + target:GetForward() * 60, true)
	end)
	return
end

local B, UP = "ValveBiped.Bip01_", Vector(0, 0, 1)
local function Ease(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- how much of it there is (0..1), how long since it hit, which lung
local function State(ply)
	local ends = ply:GetNWFloat("hgChest", 0)
	local st = ply.hgChestSt
	local now = CurTime()
	if ends <= now and not st then return end
	if not st or st.ends ~= ends and ends > now then
		st = { ends = ends, at = now, k = st and st.k or 0, last = now }
		ply.hgChestSt = st
		-- (thrown back: cl_item_hands.lua)
		ply.fracStumble = { at = now, side = ply:GetNWInt("hgChestSide", 1) == 1 and 1 or -1 }
	end
	local dt = math.Clamp(now - st.last, 0, 0.1)
	st.last = now
	local on = ends > now and ply:Alive() and not IsValid(ply:GetNWEntity("FakeRagdoll"))
	st.k = math.Approach(st.k, on and 1 or 0, dt * (on and 5.5 or 1.7))
	if not on and st.k <= 0 then ply.hgChestSt = nil return end
	return Ease(st.k), now - st.at, ply:GetNWInt("hgChestSide", 1) == 1 and "L" or "R"
end

-- bent over the hand, the breath comes short (called by sh_mood_show.lua)
function hg.ChestBody(ent, ply)
	if ent ~= ply then return end
	local k, t, side = State(ply)
	local T = hg.PoseTools
	if not k or not T then return end
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local s = side == "R" and 1 or -1
	local now = CurTime()
	local fold = Ease((t - 0.3) / 0.7) * k
	local gasp = math.max(math.sin(now * 5.2), -0.35) * k
	local function Turn(name, pitch, yaw, roll)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yaw, vector_origin, false, f, roll or 0) end
	end
	-- (the shoulder of that side comes down and in over it)
	Turn("Spine", -10 * fold, s * 2 * fold, s * 3 * fold)
	Turn("Spine1", -13 * fold + 0.8 * gasp, s * 3 * fold, s * 4 * fold)
	Turn("Spine2", -13 * fold + 1.8 * gasp, s * 5 * fold, s * 5 * fold)
	Turn("Neck1", -2 * fold + 2 * gasp, 0, s * 3 * fold)
	Turn("Head1", -2 * fold + 4 * gasp, -s * 6 * fold, s * 5 * fold)
end

-- the hand on the hole: the left one as long as the right one holds something, else the other side's
function hg.ChestHands(ply, ent, wpn)
	local k, t, wound = State(ply)
	local T, H = hg.PoseTools, hg.FracHands
	if not k or not T or not H or not hg.LimpKit then return end
	local bare = not IsValid(wpn) or H.EMPTY[wpn:GetClass()]
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local chest = T.PosOf(ent, B .. "Spine4") or T.PosOf(ent, B .. "Spine2")
	if not chest then return end
	-- (the way the chest looks, bent over or not)
	local up = (T.PosOf(ent, B .. "Neck1") or chest + UP) - (T.PosOf(ent, B .. "Spine1") or chest - UP)
	up:Normalize()
	f = up:Cross(r)
	if f:Dot(yaw:Forward()) < 0 then f = -f end
	f:Normalize()
	local hole = chest + f * 5.9 + r * (wound == "R" and 3.4 or -3.4) - UP * 1.2
	local press = 0.35 * math.sin(CurTime() * 5.2)
	local function Put(side, at, much)
		local s = side == "R" and 1 or -1
		if much <= 0.01 or side == "R" and not hg.CanUseRightHand(ply) or side == "L" and not hg.CanUseLeftHand(ply) then return end
		local fingers = (r * -s + UP * 0.45 + f * 0.15):GetNormalized()
		hg.LimpKit.PutArm(ent, side, at - fingers * 3.2 + f * (0.9 + press), H.PalmAngle(fingers, -f), r * (s * 0.7) - UP - f * 0.1, much)
	end
	local first = bare and (wound == "R" and "L" or "R") or "L"
	Put(first, hole, k)
	-- the second hand comes a little later, over the first
	if bare then Put(first == "R" and "L" or "R", hole - UP * 2.6 + f * 0.9, Ease((t - 0.45) / 0.4) * k) end
end