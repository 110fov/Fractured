-- Something sticks in you: moving about with it hurts, and you can get it out yourself (Q menu).
--
-- Getting it out: a hand closes on it, the other one presses beside the wound. Hold the left mouse
-- button to pull. Too little and it does not move, too much and it tears: how much is right wanders
-- with the pain and the trembling. Walking or the right mouse button lets go of it.
--   hg_pullself [glass]     what the Q menu runs
--   hg_pullself_test        (admin) a knife into your belly
hg = hg or {}
hg.PullSelf = hg.PullSelf or {}
local S = hg.PullSelf
local clamp, rand, random = math.Clamp, math.Rand, math.random
local B = "ValveBiped.Bip01_"

local function Glass(e)
	return e.GlassShard or e.takeent == "weapon_hg_glassshard" or e.takeent == "weapon_hg_glassshard_taped" or isstring(e.model) and string.find(e.model, "glass", 1, true) ~= nil
end
S.Glass = Glass
-- how wide the good part is, either side of the middle
S.WIDE = 0.13

function S.On(ply) return ply:GetNWInt("hg_self_id", 0) ~= 0 end
function S.Entry(ply)
	local id = ply:GetNWInt("hg_self_id", 0)
	if id == 0 then return end
	for _, e in ipairs(ply.organism and ply.organism.LodgedEntities or {}) do if e.PullId == id then return e end end
end

hook.Add("StartCommand", "hg_pull_self", function(ply, cmd)
	if not S.On(ply) then return end
	-- (what is not to swing at anything still has to reach the server)
	if CLIENT then
		if cmd:KeyDown(IN_ATTACK) then cmd:AddKey(IN_BULLRUSH) end
		if cmd:KeyDown(IN_ATTACK2) or cmd:KeyDown(IN_JUMP) then cmd:AddKey(IN_GRENADE1) end
	end
	local st = SERVER and S.on[ply]
	if st then
		st.hold = cmd:KeyDown(IN_ATTACK) or cmd:KeyDown(IN_BULLRUSH)
		if cmd:KeyDown(IN_ATTACK2) or cmd:KeyDown(IN_JUMP) or cmd:KeyDown(IN_GRENADE1) then st.stop = true end
		local moves = cmd:KeyDown(IN_FORWARD) or cmd:KeyDown(IN_BACK) or cmd:KeyDown(IN_MOVELEFT) or cmd:KeyDown(IN_MOVERIGHT)
		st.walk = moves and (st.walk or CurTime()) or nil
	end
	cmd:ClearMovement()
	cmd:RemoveKey(IN_ATTACK) cmd:RemoveKey(IN_ATTACK2) cmd:RemoveKey(IN_JUMP) cmd:RemoveKey(IN_RELOAD)
end)

if SERVER then
	S.on = S.on or {}

	local function Tell(org)
		net.Start("organism_send")
			net.WriteTable({ LodgedEntities = org.LodgedEntities or {}, owner = org.owner })
			net.WriteBool(true) net.WriteBool(false) net.WriteBool(false) net.WriteBool(true)
		net.Broadcast()
	end
	local function Say(ply, text, key, wait) if ply.Notify then ply:Notify(text, wait or 4, "selfpull_" .. key, 0) end end
	local function Body(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply end
	local function Able(ply)
		local org = ply.organism
		return ply:Alive() and org and not org.otrub and org.canmove and not ply:GetNetVar("handcuffed", false) and not (org.larmamputated and org.rarmamputated) and not ply:InVehicle()
	end
	local function Cry(ply, vol)
		if (ply.hgPullCry or 0) > CurTime() or ply.organism.otrub then return end
		ply.hgPullCry = CurTime() + rand(1, 1.8)
		Body(ply):EmitSound("zcitysnd/" .. (ThatPlyIsFemale(ply) and "female" or "male") .. "/pain_" .. random(8) .. ".mp3", 70, hg.VoicePitch and hg.VoicePitch(ply) or 100, vol, CHAN_VOICE)
	end
	local function BoneName(body, e) return e.LodgedBone or body:GetBoneName(body:TranslatePhysBoneToBone(e.PhysBoneID or 0)) or B .. "Spine1" end
	local function Wound(ply, e, much)
		if hg.organism and hg.organism.AddWoundManual then
			hg.organism.AddWoundManual(ply, much, isvector(e.OffsetPos) and e.OffsetPos * 1 or vector_origin, AngleRand(-180, 180), BoneName(Body(ply), e), CurTime() + rand(0, 1))
		end
	end

	function S.Stop(ply)
		local st = S.on[ply]
		if not st then return end
		S.on[ply] = nil
		ply:SetNWInt("hg_self_id", 0)
		local body = Body(ply)
		if body:GetNWInt("hg_pull_id", 0) == st.entry.PullId then body:SetNWInt("hg_pull_id", 0) end
		if not st.free then
			st.entry.Out = st.out
			if ply.organism then Tell(ply.organism) end
		end
	end

	function S.Start(ply, glass)
		if S.on[ply] or not Able(ply) or hg.Pullout and hg.Pullout.On(ply) or (ply.hgSelfNext or 0) > CurTime() then return false end
		local org = ply.organism
		local entry
		for i = #(org.LodgedEntities or {}), 1, -1 do
			local e = org.LodgedEntities[i]
			if istable(e) and not e.CrossbowBolt and (Glass(e) and true or false) == (glass and true or false) then entry = e break end
		end
		if not entry then return false end
		if not entry.PullId then
			local PO = hg.Pullout
			PO.count = (PO.count or 0) + 1
			-- (its own numbers, or the other ones would run into them)
			entry.PullId = 100000 + PO.count
		end
		if ply:GetActiveWeapon() ~= NULL and ply:GetActiveWeapon():GetClass() ~= "weapon_hands_sh" and ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
		Tell(org)
		local light = hg.Pullout and hg.Pullout.Thrown and hg.Pullout.Thrown(entry)
		S.on[ply] = { entry = entry, at = CurTime(), out = entry.Out or 0, t = 0, c = 0.5, seed = rand(0, 90), glass = glass, long = glass and 2.6 or light and light.long or 4.4, tornAt = 0 }
		ply:SetNWFloat("hg_self_out", entry.Out or 0)
		ply:SetNWFloat("hg_self_t", 0)
		ply:SetNWFloat("hg_self_c", 0.5)
		ply:SetNWFloat("hg_self_torn", 0)
		ply:SetNWFloat("hg_self_at", CurTime())
		ply:SetNWInt("hg_self_id", entry.PullId)
		local body = Body(ply)
		body:SetNWBool("hg_pull_awake", false)
		body:SetNWFloat("hg_pull_out", entry.Out or 0)
		body:SetNWInt("hg_pull_id", entry.PullId)
		return true
	end

	local function Finish(ply, st)
		local e, org, body = st.entry, ply.organism, Body(ply)
		st.free = true
		table.RemoveByValue(org.LodgedEntities or {}, e)
		Tell(org)
		S.Stop(ply)
		ply.hgSelfNext = CurTime() + 0.6
		-- (what tore on the way is open now as well)
		Wound(ply, e, st.glass and 4 + 5 * (st.torn or 0) or 26 + 14 * (st.torn or 0))
		org.painadd = (org.painadd or 0) + (st.glass and 5 or 18)
		body:EmitSound("fractured/stab/out" .. random(4) .. ".wav", 66, random(92, 104), 0.9)
		Cry(ply, 0.7)
		local class = e.takeent
		if not class then
			ply:GiveAmmo(1, "Arrow", true)
		elseif ply:HasWeapon(class) then
			local w = ents.Create(class)
			if IsValid(w) then
				w:SetPos(ply:EyePos() + ply:GetAimVector() * 10)
				w.IsSpawned = true
				w:Spawn()
				if hg.WeaponBlood then hg.WeaponBlood(w, 0.45) end
			end
		else
			local w = ply:Give(class)
			if IsValid(w) and hg.WeaponBlood then hg.WeaponBlood(w, 0.45) end
		end
		Say(ply, "It's out.. now the blood.", "out", 3)
	end

	hook.Add("Think", "hg_pull_self", function()
		local now, dt = CurTime(), FrameTime()
		for ply, st in pairs(S.on) do
			if not IsValid(ply) then S.on[ply] = nil continue end
			local org = ply.organism
			if not Able(ply) or st.stop or st.walk and now - st.walk > 0.2 and now - st.at > 0.4 or not table.HasValue(org.LodgedEntities or {}, st.entry) then S.Stop(ply) continue end
			if now - st.at < 0.5 then continue end
			local pain = clamp((org.pain or 0) / 60, 0, 1)
			local arms = 1 - 0.35 * clamp(math.max(org.larm or 0, org.rarm or 0), 0, 1)
			-- where the right strength is: it wanders, more with pain
			st.c = 0.52 + (0.2 + 0.07 * pain) * math.sin(now * (0.8 + 0.5 * pain) + st.seed) * math.sin(now * 0.37 + st.seed * 2)
			local want = st.hold and 1 or 0
			st.t = clamp(st.t + (want == 1 and 0.95 * arms or -1.15) * dt + rand(-1, 1) * 0.35 * pain * dt, 0, 1)
			local off = st.t - st.c
			local wide = S.WIDE
			if math.abs(off) <= wide then
				st.out = st.out + dt / st.long
				org.painadd = (org.painadd or 0) + (st.glass and 1.2 or 3.2) * dt
				if (st.wet or 0) < now then
					st.wet = now + rand(0.7, 1.2)
					Body(ply):EmitSound("fractured/stab/skin" .. random(6) .. ".wav", 56, random(70, 84), 0.35)
				end
			elseif off > wide then
				-- it tears
				st.over = (st.over or 0) + dt
				if st.over > 0.16 and now - st.tornAt > 0.9 then
					st.tornAt = now
					st.torn = (st.torn or 0) + 1
					st.out = math.min(st.out + 0.09, 0.98)
					st.t = math.max(st.t - 0.25, 0)
					ply:SetNWFloat("hg_self_torn", now)
					Wound(ply, st.entry, st.glass and 5 or 13)
					org.painadd = (org.painadd or 0) + (st.glass and 5 or 13)
					org.shock = (org.shock or 0) + 2
					Body(ply):EmitSound("fractured/stab/cut" .. random(4) .. ".wav", 62, random(84, 96), 0.7)
					Cry(ply, 0.85)
					ply:ViewPunch(Angle(rand(-3, -1), rand(-3, 3), rand(-3, 3)))
				end
			else
				-- let go of it slides back a hair
				if st.t < 0.05 then st.out = math.max(st.out - dt * 0.02, 0) end
			end
			if math.abs(off) <= wide then st.over = 0 end
			if (st.told or 0) < now then
				st.told = now + 0.05
				ply:SetNWFloat("hg_self_t", math.Round(st.t, 3))
				ply:SetNWFloat("hg_self_c", math.Round(st.c, 3))
				ply:SetNWFloat("hg_self_out", math.Round(math.min(st.out, 1), 3))
				local body = Body(ply)
				if body:GetNWInt("hg_pull_id", 0) ~= st.entry.PullId then body:SetNWInt("hg_pull_id", st.entry.PullId) body:SetNWBool("hg_pull_awake", false) end
				body:SetNWFloat("hg_pull_out", math.Round(math.min(st.out, 1), 2))
			end
			if st.out >= 1 then Finish(ply, st) end
		end
	end)

	concommand.Add("hg_pullself", function(ply, _, args)
		if not IsValid(ply) then return end
		if S.on[ply] then S.Stop(ply) return end
		S.Start(ply, args[1] == "glass")
	end)
	hook.Add("PlayerDeath", "hg_pull_self", function(ply) S.Stop(ply) end)
	hook.Add("PlayerDisconnected", "hg_pull_self", function(ply) S.Stop(ply) end)

	concommand.Add("hg_pullself_test", function(ply, _, args)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) or not ply.organism then return end
		local org = ply.organism
		local bone = B .. (args[1] or "Spine1")
		org.LodgedEntities = org.LodgedEntities or {}
		local id = ply:LookupBone(bone)
		if not id then return end
		local m = ply:GetBoneMatrix(id)
		local f = Angle(0, ply:EyeAngles().y, 0)
		local thick = string.find(bone, "Spine", 1, true) and 6 or 3
		local at = m:GetTranslation() + f:Forward() * thick
		local lpos, lang = WorldToLocal(at, (-f:Forward() + f:Up() * -0.1):Angle(), m:GetTranslation(), m:GetAngles())
		org.LodgedEntities[#org.LodgedEntities + 1] = { PhysBoneID = math.max(ply:TranslateBoneToPhysBone(id), 0), LodgedBone = bone, OffsetPos = lpos, OffsetAng = lang, model = weapons.Get("weapon_sogknife").WorldModel, takeent = "weapon_sogknife", StuckMelee = true, Into = true, Out = 0, Need = 4, scale = 1 }
		Tell(org)
	end)

	---------------------------------------------------------------------------
	-- it stays in: every step moves it
	---------------------------------------------------------------------------
	local HURT = {
		"It moves inside me with every step..", "I have to get this out of me..", "Every step.. it cuts deeper..",
	}
	local HELP = {
		"I need somebody to pull this out.. or do it myself.", "It has to come out. Somebody.. or my own hands.",
	}
	timer.Create("hg_lodged_pain", 0.5, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local org = ply:Alive() and ply.organism
			local list = org and org.LodgedEntities
			if not list or not list[1] or org.otrub or S.on[ply] then continue end
			local n, worst = 0
			for _, e in ipairs(list) do if istable(e) and not Glass(e) then n = n + 1 worst = worst or e end end
			if n == 0 then continue end
			local body = Body(ply)
			local speed = body == ply and (ply:OnGround() and ply:GetVelocity():Length2D() or 60) or body:GetVelocity():Length() * 0.6
			local leg = string.find(BoneName(body, worst), "Thigh", 1, true) or string.find(BoneName(body, worst), "Calf", 1, true)
			local k = clamp((speed - 40) / 200, 0, 1.4) * (leg and 1.5 or 1)
			org.painadd = (org.painadd or 0) + (0.25 + 4.5 * k) * n ^ 0.6
			if k <= 0.15 then continue end
			ply.hgLodgedWalk = (ply.hgLodgedWalk or 0) + 0.5 * k
			if ply.hgLodgedWalk > 2.5 then
				ply.hgLodgedWalk = 0
				Wound(ply, worst, rand(2, 5))
				Cry(ply, 0.4)
				-- (hurt first, then what to do about it)
				ply.hgLodgedSaid = (ply.hgLodgedSaid or 0) + 1
				local t = ply.hgLodgedSaid % 2 == 1 and HURT or HELP
				Say(ply, t[random(#t)], "walk" .. ply.hgLodgedSaid % 2, 9)
			end
		end
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
hook.Add("radialOptions", "hg_pull_self", function()
	local ply = LocalPlayer()
	local org = IsValid(ply) and ply:Alive() and ply.organism
	if not org or org.otrub or org.canmove == false or not istable(org.LodgedEntities) or ply:GetNetVar("handcuffed", false) then return end
	local what, glass
	for _, e in ipairs(org.LodgedEntities) do
		if istable(e) and not e.CrossbowBolt then
			if Glass(e) then glass = true else what = e end
		end
	end
	if S.On(ply) then
		hg.radialOptions[#hg.radialOptions + 1] = { function() RunConsoleCommand("hg_pullself") end, "Let go of it" }
		return
	end
	if what then
		local w = what.takeent and weapons.GetStored(what.takeent)
		local name = w and w.PrintName or "arrow"
		hg.radialOptions[#hg.radialOptions + 1] = { function() RunConsoleCommand("hg_pullself") end, "Pull the " .. string.lower(language.GetPhrase(name)) .. " out of yourself" }
	end
	if glass then hg.radialOptions[#hg.radialOptions + 1] = { function() RunConsoleCommand("hg_pullself", "glass") end, "Pull a glass shard out of yourself" } end
end)

local H
-- which hand: the other one than the arm it sits in
local function Side(ply, entry)
	local bone = entry.LodgedBone or ""
	local org = ply.organism or {}
	local s = string.find(bone, "_R_", 1, true) and (string.find(bone, "Arm", 1, true) or string.find(bone, "arm", 1, true) or string.find(bone, "Hand", 1, true)) and "L" or "R"
	if s == "R" and org.rarmamputated then s = "L" elseif s == "L" and org.larmamputated then s = "R" end
	return s, string.find(bone, "Arm", 1, true) or string.find(bone, "arm", 1, true) or string.find(bone, "Hand", 1, true)
end

-- cl_tpik.lua, after the hands of the one who pulls something out of somebody else
function S.Hands(ply, ent, wpn)
	local st = ply.hgPullSelf
	if not S.On(ply) and not st then return end
	H = H or hg.FracHands
	if ent ~= ply or not H or not IsValid(wpn) or not ply:Alive() then ply.hgPullSelf = nil return end
	local now = CurTime()
	if not st then st = { w = 0, at = now, t = 0 } ply.hgPullSelf = st end
	local dt = clamp(now - st.at, 0, 0.1)
	st.at = now
	local entry = S.Entry(ply)
	st.w = math.Approach(st.w, entry and 1 or 0, dt / (entry and 0.42 or 0.3))
	if st.w <= 0 then if not entry then ply.hgPullSelf = nil end return end
	local fr = H.Frame(ply)
	if not fr then return end
	st.t = Lerp(1 - math.exp(-dt * 14), st.t, entry and ply:GetNWFloat("hg_self_t", 0) or 0)
	st.torn = math.exp(-math.max(now - ply:GetNWFloat("hg_self_torn", 0), 0) * 6)
	local w = H.Ease(st.w)
	if entry then
		local PO = hg.Pullout
		local id = entry.LodgedBone and ply:LookupBone(entry.LodgedBone) or ply:TranslatePhysBoneToBone(entry.PhysBoneID or 0)
		local m = id and ply:GetBoneMatrix(id)
		if not m then return end
		local pos, ang = LocalToWorld(entry.OffsetPos, entry.OffsetAng, m:GetTranslation(), m:GetAngles())
		local out = pos - m:GetTranslation()
		if entry.Into then out = -ang:Forward() elseif entry.OutDir then out = LocalToWorld(entry.OutDir, angle_zero, vector_origin, m:GetAngles()) end
		out:Normalize()
		local seat = not Glass(entry) and PO and PO.Seat and PO.Seat(ply, entry, pos, ang)
		local axis = seat and seat.axis or out
		local at = seat and seat.butt - axis * math.min(seat.butt:Distance(seat.neck) * 0.5, 2.2) or pos + out * 1.1
		local side, inArm = Side(ply, entry)
		st.side, st.arm = side, inArm
		-- the pull itself: a little further out the harder it is pulled, and it trembles
		at = at + axis * (0.5 * st.t + 1.4 * st.torn) + Vector(math.sin(now * 37), math.cos(now * 31), math.sin(now * 43)) * (0.1 * st.t)
		local ha, hp = (PO and PO.Fist or H.PalmAngle)(fr, side, at, axis, st, Glass(entry) and 0.7 or nil)
		if not hp then return end
		local o = side == "R" and "L" or "R"
		-- the other one flat beside the wound, pressing against it
		local beside = out:Cross(vector_up)
		if beside:LengthSqr() < 0.05 then beside = fr.right * 1 end
		beside:Normalize()
		local sgn = o == "R" and 1 or -1
		if beside:Dot(fr.right) * sgn < 0 then beside = -beside end
		local fingers = (-beside * 0.75 + fr.up * -0.35 + out:Cross(beside) * 0.1):GetNormalized()
		st[side] = { hp, ha, 1 }
		st[o] = { pos + beside * 3.4 + out * 0.9, H.PalmAngle(fingers, -out), 0.25 }
	end
	local close = H.Ease((st.w - 0.55) / 0.45)
	for _, side in ipairs({ "R", "L" }) do
		local h = st[side]
		-- (an arm that has it in itself does not reach for anything)
		if h and not (st.arm and side ~= st.side) and (side == "R" and hg.CanUseRightHand(ply) or side == "L" and hg.CanUseLeftHand(ply)) then
			ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
			H.ElbowOut(ply, fr, side, 12, 8, 1)
			H.Place(ply, wpn, side, H.Reach(fr, side, H.WristFor(h[1], h[2]), 23), h[2], w)
			local c = close * h[3]
			H.Fingers(ply, side, { -58 * c, -70 * c, -44 * c, w = w, tuck = h[3] == 1 and 0.8 or nil })
		end
	end
end

-- for hg.BodyDip (cl_item_hands.lua), in the order of hg.Pullout.Body: bent over it, knees giving
function S.Body(ply)
	local st = ply.hgPullSelf
	H = H or hg.FracHands
	if not st or not H then return end
	local w, now = H.Ease(st.w or 0), CurTime()
	local entry = S.Entry(ply)
	local bone = entry and entry.LodgedBone or st.bone or ""
	st.bone = bone
	local leg = string.find(bone, "Thigh", 1, true) and 1 or string.find(bone, "Calf", 1, true) and 1.7 or string.find(bone, "Foot", 1, true) and 2 or 0
	local t, torn = st.t or 0, st.torn or 0
	local shake = t * math.sin(now * 33)
	local turn = st.side == "L" and 1 or -1
	local lean = 13 + 17 * leg + 7 * t - 15 * torn
	return lean * w, (3.5 + 5 * leg + 2 * t + 2.5 * torn) * w, (turn * (5 * t + 9 * torn) + shake * 0.8) * w, (turn * 3 * t + shake * 0.4) * w, 0,
		(17 - 7 * t - 24 * torn + shake) * w, (turn * -3 * t) * w, 3 * w, 0, 0
end

local K = hg.Kit
if K and K.Fonts then
	K.Fonts("pullself", function(mk)
		mk("FracSelf", 32, 500, K.HEAD)
		mk("FracSelfS", 15, 500)
	end)
end
local shown, tNow, cNow, outNow, col = 0, 0, 0.5, 0, Color(255, 255, 255)
hook.Add("HUDPaint", "hg_pull_self", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local on = ply:Alive() and S.On(ply)
	shown = math.Approach(shown, on and 1 or 0, RealFrameTime() * 5)
	if shown <= 0 then return end
	K = K or hg.Kit
	if not K then return end
	local U, a = K.U, shown
	local e = 1 - math.exp(-RealFrameTime() * 18)
	if on then
		tNow = Lerp(e, tNow, ply:GetNWFloat("hg_self_t", 0))
		cNow = Lerp(e, cNow, ply:GetNWFloat("hg_self_c", 0.5))
		outNow = Lerp(e, outNow, ply:GetNWFloat("hg_self_out", 0))
	end
	local torn = math.exp(-math.max(CurTime() - ply:GetNWFloat("hg_self_torn", 0), 0) * 5)
	local x, y = ScrW() / 2 + math.sin(CurTime() * 61) * U(5) * torn, ScrH() * 0.74 + math.cos(CurTime() * 53) * U(4) * torn
	local w = U(300)
	local good = math.abs(tNow - cNow) <= S.WIDE
	-- the part of the line where it comes, and where the hand is on it
	surface.SetDrawColor(210, 206, 196, 90 * a)
	surface.DrawRect(x - w / 2, y, w, U(2))
	K.Stroke(x - w / 2 + (cNow - S.WIDE) * w, y - U(9), S.WIDE * 2 * w, U(20), 1, good and 176 or 118, good and 150 or 112, good and 84 or 100, 215 * a)
	local tx = x - w / 2 + tNow * w
	surface.SetDrawColor(tNow > cNow + S.WIDE and 214 or 240, tNow > cNow + S.WIDE and 40 or 236, tNow > cNow + S.WIDE and 30 or 226, 255 * a)
	surface.DrawRect(tx - U(1.5), y - U(15), U(3), U(32))
	-- how much of it is still in there
	local by = y + U(34)
	K.Stroke(x - w / 2, by - U(6), w * (1 - outNow * 0.96), U(14), 1, 126, 20, 16, 235 * a)
	K.Painted(torn > 0.3 and "TOO HARD" or "PULL", "FracSelf", x, y - U(48), 1, clamp(tNow * 1.6, 0.25, 1), a)
	col.a = 130 * a
	if hg.Tip("struggle") then draw.SimpleText("hold left mouse, keep it in the bright part. right mouse lets go", "FracSelfS", x, by + U(24), col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
end)