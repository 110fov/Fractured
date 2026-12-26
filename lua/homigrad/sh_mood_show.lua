-- What you can see of how somebody feels: in the face, in the shoulders, in what the hands do.
-- The meters are elsewhere (organism/tier_1/modules/sv_emotion.lua in the homicide modes,
-- sv_mood.lua everywhere); here the strongest of them is told to everybody and shown.
--
--   sad       hangs its head, the arms are heavy, a long sigh now and then. Crying shakes the
--             shoulders and one hand goes over the eyes
--   angry     chin down, shoulders up, fists, breathes hard
--   happy     stands open, sways a little, smiles
--   scared    pulled in, both hands at the chest, looks everywhere, shakes
--   paranoid  hands half up, keeps looking over one shoulder
--   brave     stands tall and still
--   lonely    holds itself, rubs its arm
-- and on top of it adrenaline: it shakes, breathes fast, the eyes are wide open.
--
-- hg_mood_show <mood|adrenaline|off> [0-1] [player]   (admins) to look at one
-- (a traitor's urge to kill, and how good it felt, are not shown: it would give them away)

hg = hg or {}
hg.MoodShow = hg.MoodShow or {}
local S = hg.MoodShow
S.Names = { "sad", "angry", "happy", "scared", "paranoid", "brave", "lonely" }
local SAD, ANGRY, HAPPY, SCARED, PARANOID, BRAVE, LONELY = 1, 2, 3, 4, 5, 6, 7
local clamp, max, min, sin, cos, abs, exp, floor = math.Clamp, math.max, math.min, math.sin, math.cos, math.abs, math.exp, math.floor

if SERVER then
	local function Part(v, from, to) return clamp(((tonumber(v) or 0) - from) / (to - from), 0, 1) end
	local WINS = { 1, 1.1, 0.75, 1.2, 1.05, 0.9, 0.95 }
	local k = {}
	local function Judge(ply, org)
		for i = 1, 7 do k[i] = 0 end
		local m = ply.hgEmo and ply.hgEmo.m
		if m then
			k[SAD] = Part(m.sadness, 32, 80)
			k[ANGRY] = Part(m.anger, 42, 90)
			local high = ply.isTraitor and ply.hgEmo.killHigh and CurTime() < ply.hgEmo.killHigh
			k[HAPPY] = high and 0 or max(Part(m.happiness, 58, 100), Part(m.joy, 35, 80))
			k[SCARED] = Part(m.scared, 32, 80)
			k[PARANOID] = Part(m.paranoia, 42, 90)
			k[BRAVE] = Part(m.bravery, 30, 75)
			k[LONELY] = Part(m.isolation, 42, 90)
		end
		local fear = tonumber(org.fear) or 0
		k[ANGRY] = max(k[ANGRY], Part(max(org.anger or 0, org.rage or 0), 0.45, 1.1))
		k[SCARED] = max(k[SCARED], Part(max(fear, 0) + (org.anxiety or 0) * 0.35, 0.45, 1.3))
		k[HAPPY] = max(k[HAPPY], Part(max(org.happiness or 0, org.relief or 0), 0.6, 1.8))
		local best, bestV = 0, 0.08
		for i = 1, 7 do
			-- (whoever is in the middle of one stays in it a little longer)
			local v = k[i] * WINS[i] * (ply.hgMoodIs == i and 1.25 or 1)
			if k[i] > 0.05 and v > bestV then best, bestV = i, v end
		end
		return best, best > 0 and k[best] or 0
	end

	local function Tell(ply, mood, v)
		ply.hgMoodIs = mood
		local n = mood > 0 and mood * 16 + clamp(math.Round(v * 15), 1, 15) or 0
		local was = ply:GetNWInt("hgMood", 0)
		-- (a step up or down is not worth a message)
		if n ~= was and (floor(n / 16) ~= floor(was / 16) or abs(n - was) >= 2) then ply:SetNWInt("hgMood", n) end
	end

	timer.Create("hg_mood_show", 0.5, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local org = ply:Alive() and ply.organism
			local test = ply.hgMoodTest
			if not org or org.otrub then
				if ply:GetNWInt("hgMood", 0) ~= 0 then Tell(ply, 0, 0) end
				if ply:GetNWInt("hgAdren", 0) ~= 0 then ply:SetNWInt("hgAdren", 0) end
				ply.hgAdPeak, ply.hgAdWas = 0, 0
			else
				if test then Tell(ply, test[1], test[2]) else Tell(ply, Judge(ply, org)) end
				local ad = tonumber(org.adrenaline) or 0
				local step = clamp(floor(ad * 4 + 0.3), 0, 12)
				if step ~= ply:GetNWInt("hgAdren", 0) then ply:SetNWInt("hgAdren", step) end
				-- it comes in with a jolt, and with the jolt a second wind
				local was = ply.hgAdWas or 0
				if ad - was > 0.12 and ad > 0.8 and now > (ply.hgAdWind or 0) then
					ply.hgAdWind = now + 40
					if istable(org.stamina) then org.stamina[1] = min((org.stamina[1] or 0) + 45, org.stamina.max or org.stamina.range or 180) end
				end
				ply.hgAdWas = ad
				ply.hgAdPeak = max((ply.hgAdPeak or 0) - 0.004, ad)
				if ply.hgAdPeak > 1.7 and ad < 0.45 then
					ply.hgAdPeak = 0
					if ply.Notify then ply:Notify(table.Random({ "It's over. Now my hands start shaking.", "I'm so tired all of a sudden.", "My legs feel like they belong to somebody else.", "Breathe. Just breathe." }), 0, "hg_adren_down", 0) end
				end
			end
		end
	end)

	-- it goes from one to the other: a scared face scares, somebody calm beside you helps
	local THOUGHTS = {
		scared = { "They look terrified. Should I be?", "Something is wrong. I can see it on them.", "They are shaking. That is not helping." },
		sad = { "Somebody here is crying.", "I should say something to them.", "I hate seeing them like that." },
		happy = { "At least somebody can still smile.", "That smile helps." },
		brave = { "They are not afraid. Then neither am I.", "Stay close to them." },
		angry = { "They are about to snap.", "Better not say anything to them now." },
	}
	timer.Create("hg_mood_spread", 2, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local m = ply:Alive() and ply.hgEmo and ply.hgEmo.m
			if m and not (ply.organism and ply.organism.otrub) then
				local eye = ply:EyePos()
				for _, other in player.Iterator() do
					local mood, v = other.hgMoodIs or 0, (other:GetNWInt("hgMood", 0) % 16) / 15
					if other ~= ply and mood > 0 and v > 0.35 and other:Alive() and other:EyePos():DistToSqr(eye) < 340 * 340 and ply:Visible(other) then
						local function Move(key, by, to) if m[key] then m[key] = by > 0 and max(min(m[key] + by * v, to), m[key]) or min(max(m[key] + by * v, to), m[key]) end end
						local name
						if mood == SCARED then Move("scared", 1.6, 55) name = "scared"
						elseif mood == SAD then Move("sadness", 1, 45) Move("joy", -1.5, 10) name = "sad"
						elseif mood == HAPPY then Move("sadness", -1.6, 15) Move("happiness", 1.2, 65) name = "happy"
						elseif mood == BRAVE then Move("scared", -2.4, 10) Move("bravery", 0.8, 40) name = "brave"
						elseif mood == ANGRY then Move("anger", 0.8, 45) Move("scared", 0.6, 40) name = "angry" end
						-- being with somebody at all
						Move("isolation", -1.2, 10)
						if name and v > 0.6 and now > (ply.hgMoodThink or 0) and ply.Notify and ply:GetAimVector():Dot((other:EyePos() - eye):GetNormalized()) > 0.8 then
							ply.hgMoodThink = now + math.Rand(70, 130)
							ply:Notify(table.Random(THOUGHTS[name]), 0, "hg_mood_thought", 0)
						end
					end
				end
			end
		end
	end)

	concommand.Add("hg_mood_show", function(ply, _, args)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local target = IsValid(ply) and ply or player.GetAll()[1]
		if args[3] then
			for _, p in player.Iterator() do if string.find(string.lower(p:Nick()), string.lower(args[3]), 1, true) then target = p break end end
		end
		if not IsValid(target) then return end
		local v = clamp(tonumber(args[2]) or 1, 0, 1)
		if args[1] == "adrenaline" and target.organism then target.organism.adrenaline = 3 * v return end
		target.hgMoodTest = nil
		for i, name in ipairs(S.Names) do if name == args[1] then target.hgMoodTest = { i, v } end end
	end)
	return
end

---------------------------------------------------------------------------
-- how much of each somebody shows, eased
---------------------------------------------------------------------------
local B = "ValveBiped.Bip01_"
local UP = Vector(0, 0, 1)
local FAR = 1600 * 1600
local function Ease(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Rnd(a, b) local v = sin(a * 127.1 + b * 311.7) * 43758.5453 return v - floor(v) end

function S.Of(ply)
	local st = ply.hgMoodSt
	local n, ad = ply:GetNWInt("hgMood", 0), ply:GetNWInt("hgAdren", 0)
	if not st then
		if n == 0 and ad == 0 then return end
		st = { w = { 0, 0, 0, 0, 0, 0, 0 }, ad = 0, cry = 0, at = CurTime(), seed = ply:EntIndex() * 2.37, free = 1 }
		ply.hgMoodSt = st
	end
	if st.frame == FrameNumber() then return st end
	st.frame = FrameNumber()
	local now = CurTime()
	local dt = clamp(now - st.at, 0, 0.1)
	st.at, st.dt = now, dt
	local which, v = floor(n / 16), (n % 16) / 15
	local all = 0
	for i = 1, 7 do
		local want = i == which and v or 0
		st.w[i] = math.Approach(st.w[i], want, dt * (want > st.w[i] and 0.75 or 0.55))
		all = all + st.w[i]
	end
	st.ad = math.Approach(st.ad, clamp(ad / 8, 0, 1.2), dt * (ad / 8 > st.ad and 2.5 or 0.25))
	st.cry = math.Approach(st.cry, ply:GetNWFloat("hgEmoCry", 0) > now and 1 or 0, dt * 1.6)
	local moving = ply:GetVelocity():Length2D()
	local free = not ply:InVehicle() and ply:IsOnGround() and not ply.hgVaultPose and 1 - 0.75 * clamp((moving - 60) / 120, 0, 1) or 0
	st.free = st.free + (free - st.free) * (1 - exp(-dt * 5))
	st.all = all
	if all <= 0 and st.ad <= 0 and st.cry <= 0 and n == 0 and ad == 0 then ply.hgMoodSt = nil return end

	-- where the eyes go: quick glances when scared, a long look over the shoulder when paranoid
	local s, p = st.w[SCARED], st.w[PARANOID]
	if s + p > 0.02 then
		if now >= (st.lookNext or 0) then
			local c = floor(now * 10)
			if p > s then
				-- there, hold it, and back again
				st.lookAway = not st.lookAway
				st.look = st.lookAway and (Rnd(c, st.seed) > 0.5 and 1 or -1) * (48 + 26 * Rnd(c, 3)) or (Rnd(c, 5) - 0.5) * 20
				st.lookNext = now + (st.lookAway and 0.7 + 1.2 * Rnd(c, 7) or 1.4 + 3 * Rnd(c, 9))
			else
				st.look = (Rnd(c, st.seed) - 0.5) * 74
				st.lookNext = now + 0.35 + 1.3 * Rnd(c, 7) ^ 2
			end
		end
	else
		st.look, st.lookAway = 0, false
	end
	st.yaw = (st.yaw or 0) + ((st.look or 0) - (st.yaw or 0)) * (1 - exp(-dt * 9))
	st.body = (st.body or 0) + ((st.look or 0) - (st.body or 0)) * (1 - exp(-dt * 3.5))
	return st, now
end

local function Shake(now, s) return sin(now * 41 + s) * 0.6 + sin(now * 57 + s * 1.7) * 0.4 end
-- a sigh: slowly in, held, all of it out again
local function Sigh(now, seed)
	local t = (now + seed * 3) % 8.6
	return Ease(t / 1.5) * (1 - Ease((t - 1.75) / 1.1)), Ease((t - 1.9) / 0.9) * (1 - Ease((t - 3.1) / 2.6))
end
-- sobs come in rows of three or four
local function Sob(now, seed)
	local row = Ease(sin(now * 1.35 + seed) * 2 + 0.7)
	return row * max(sin(now * 11 + seed), 0) ^ 0.7
end

local function Bare(wep)
	if not IsValid(wep) then return true end
	return hg.FracHands and hg.FracHands.EMPTY[wep:GetClass()] and not (wep.GetFists and wep:GetFists()) or false
end
local function Busy(ply)
	return ply.hgDress or ply.hgCraft or ply.hgPull or ply.hgGesture or ply.hgPuke or ply.fracItem or ply.hgTooth or ply.fracLootSt or ply.hgGive
		or ply.hgShiver or ply.hgODPose or ply:GetNetVar("handcuffed", false) or IsValid(ply:GetNetVar("carryent"))
end

---------------------------------------------------------------------------
-- the body (hg.MoveBody)
---------------------------------------------------------------------------
function hg.MoodBody(ent, ply, wep)
	if ent ~= ply or EyePos():DistToSqr(ply:GetPos()) > FAR then return end
	local st = S.Of(ply)
	local T = hg.PoseTools
	if not st or not T then return end
	-- your camera sits on this body
	if ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes() then return end
	local now, w, seed = CurTime(), st.w, st.seed
	local g = st.free * (Bare(wep) and 1 or 0.55)
	local sad, angry, happy, scared, para, brave, lone = w[1] * g, w[2] * g, w[3] * g, w[4] * g, w[5] * g, w[6] * g, w[7] * g
	local ad, cry = st.ad * (0.4 + 0.6 * st.free), st.cry * g
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()

	local inn, out = Sigh(now, seed)
	local heavy = max(sad, lone * 0.7)
	local sob = Sob(now, seed) * cry
	-- breathing: angry is slow and deep, fear and adrenaline are quick
	local pant = 1.8 * angry * sin(now * 3.3 + seed) + 1.1 * scared * sin(now * 6.4 + seed) + 1.5 * ad * sin(now * 5.6 + seed * 2)
	local tr = (0.5 * scared + 0.45 * ad) * Shake(now, seed)

	local hunch = -(6.5 * sad + 9 * scared + 5 * para + 6 * lone + 4 * angry + 7 * cry) + 6 * brave + 5.5 * happy + 5 * heavy * inn - 4 * heavy * out - 5 * sob
	local head = -(13 * sad + 9 * lone + 6 * angry + 12 * cry) + 4 * brave + 3.5 * happy + 5 * scared + 4 * heavy * inn - 5 * heavy * out - 3 * sob
	-- weight from one leg to the other
	local sway = (1.6 * happy * sin(now * 1.5 + seed) + 1.1 * angry * sin(now * 1.05 + seed) + 0.8 * scared * sin(now * 2.6 + seed) + 0.7 * ad * sin(now * 3.4 + seed))
	local twist = 0.16 * st.body * max(scared, para) * 1.6

	local pelvis = T.PosOf(ent, B .. "Pelvis")
	local function Turn(name, pitch, yw, rl)
		local at = T.PosOf(ent, B .. name)
		if at then T.TurnBone(ent, B .. name, at, r, pitch, yw, vector_origin, false, f, rl or 0) end
	end
	if pelvis and abs(sway) > 0.01 then T.TurnBone(ent, B .. "Spine", T.PosOf(ent, B .. "Spine") or pelvis, r, hunch * 0.22, twist * 0.5, r * (sway * 0.25), false, f, sway * 0.8)
	else Turn("Spine", hunch * 0.22, twist * 0.5) end
	Turn("Spine1", hunch * 0.36 + pant * 0.4, twist * 0.7, -sway * 0.5)
	Turn("Spine2", hunch * 0.42 + pant * 0.6 + tr, twist * 0.8, -sway * 0.3)
	-- the head finds its own way: it does not go down with the back when it wants to look at something
	local look = st.yaw * max(scared * 0.75, para) - twist
	Turn("Neck1", head * 0.4 - 6 * scared, look * 0.4)
	Turn("Head1", head * 0.6 - hunch * 0.35 * (scared + para + angry) + tr * 1.4, look * 0.6, 3 * lone * sin(now * 0.5 + seed) + 4 * sad * sin(now * 0.37 + seed))
	-- shoulders
	local up = 9 * scared + 6.5 * angry + 4 * para + 3 * ad + 6 * heavy * inn + 7 * sob - 5 * sad - 5 * heavy * out + pant * 0.8 - 2.5 * brave
	for _, side in ipairs({ "R", "L" }) do
		local at = T.PosOf(ent, B .. side .. "_Clavicle")
		if at then T.TurnBone(ent, B .. side .. "_Clavicle", at, r, 0, (side == "R" and 1 or -1) * (3 * scared + 2 * sad - 3 * brave), vector_origin, false, f, (side == "R" and -1 or 1) * up) end
	end
end

---------------------------------------------------------------------------
-- the arms (hg.MoveArms)
---------------------------------------------------------------------------
local FIST = { -68, -82, -58, w = 1 }
local HOLD = { -44, -62, -44, w = 1 }
local SOFT = { -14, -24, -16, w = 1 }
local mixed = {}
local function BoneAng(ent, name)
	local b = ent:LookupBone(B .. name)
	local m = b and ent:GetBoneMatrix(b)
	return m and m:GetAngles() or Angle()
end
local function Curl(ent, side, c, w)
	for i = 1, 3 do mixed[i] = c[i] * w end
	mixed.w = w
	hg.FracHands.Curl(ent, side, mixed)
end

function hg.MoodArms(ent, ply, wep)
	if ent ~= ply or EyePos():DistToSqr(ply:GetPos()) > FAR then return end
	local st = ply.hgMoodSt
	local T, H = hg.PoseTools, hg.FracHands
	if not st or not T or not H or not hg.ReachLimb then return end
	local own = ply == LocalPlayer() and hg.ThroughOwnEyes and hg.ThroughOwnEyes()
	local now, w, seed = CurTime(), st.w, st.seed
	local yaw = Angle(0, ply:EyeAngles().y, 0)
	local f, r = yaw:Forward(), yaw:Right()
	local bare = Bare(wep) and not Busy(ply)
	st.bare = (st.bare or 0) + ((bare and 1 or 0) - (st.bare or 0)) * (1 - exp(-(st.dt or 0) * 5))
	local g = st.bare * st.free * st.free
	local sad, scared, para, lone, angry, cry = w[SAD] * g, w[SCARED] * g, w[PARANOID] * g, w[LONELY] * g, w[ANGRY] * g, st.cry * g
	local head = T.PosOf(ent, B .. "Head1")
	for _, side in ipairs({ "R", "L" }) do
		local s = side == "R" and 1 or -1
		local can = side == "R" and hg.CanUseRightHand(ply) or side == "L" and hg.CanUseLeftHand(ply)
		local shoulder, hand = T.PosOf(ent, B .. side .. "_UpperArm"), T.PosOf(ent, B .. side .. "_Hand")
		if can and shoulder and hand then
			local full = 0
			-- the hand there, its fingers that way, the palm that way
			local function To(to, k, pl, fingers, palm)
				k = Ease(k * 1.35)
				if k <= 0.005 then return end
				if fingers then
					hg.LimpKit.PutArm(ent, side, to, H.PalmAngle(fingers, palm), pl, k)
				else
					hg.ReachLimb(ent, B .. side .. "_UpperArm", B .. side .. "_Forearm", B .. side .. "_Hand", LerpVector(k, T.PosOf(ent, B .. side .. "_Hand") or hand, to), pl, 0.985)
				end
				full = max(full, k)
			end
			-- heavy arms hang straight down, whatever the back does
			if sad > 0.01 then To(shoulder + f * (2.6 + 0.5 * sin(now * 0.9 + seed + s)) + r * (s * 0.6) - UP * 23, sad * (1 - (s > 0 and cry or 0)), f * -0.8 + r * (s * 0.4), -UP + f * 0.22, r * -s - f * 0.25) end
			-- (what you see of your own hands stays low)
			local low = own and 1.5 or 0
			if angry > 0.01 then To(shoulder + r * (s * 2.6) + f * (3.4 + 0.5 * sin(now * 3.3 + seed)) - UP * (21.2 + 0.4 * sin(now * 3.3 + seed)), angry, r * (s * 0.35) - f, -UP + f * 0.35, r * -s - f * 0.2) end
			if lone > 0.01 then
				-- each hand on the other arm, one of them rubbing it
				local rub = s > 0 and 2.2 * sin(now * 2.7 + seed) * Ease(sin(now * 0.45 + seed) * 2) or 0
				To(shoulder + f * (8.4 + (s > 0 and 1.7 or 0) + (own and 4 or 0)) - r * (s * 6.8) - UP * (8.6 + (s > 0 and 0 or 2.2) + rub + low * 0.6), lone, r * (s * 0.5) - UP - f * 0.1, r * -s + UP * 0.45 - f * 0.35, -f - r * (s * 0.35))
			end
			if para > 0.01 then To(shoulder + f * (12 + 1.2 * sin(now * 1.3 + seed + s)) - r * (s * 2) - UP * (9.5 - s + low * 0.5), para * 0.9, r * (s * 0.6) - UP, f * 0.55 + UP * 0.7 - r * (s * 0.3), f * 0.65 - UP * 0.55 - r * (s * 0.35)) end
			if scared > 0.01 then To(shoulder + f * (8.5 + (own and 5 or 0)) - r * (s * 5.2) - UP * (6.2 - 1.1 * s + low), scared, r * (s * 0.35) - UP - f * 0.3, UP * 0.85 - r * (s * 0.55) + f * 0.15, -f * 0.55 - r * (s * 0.75)) end
			if cry > 0.01 and s > 0 and head and not own then
				-- (over the eyes, wherever the head hangs)
				local ha = BoneAng(ent, "Head1")
				local face, top = ha:Right(), ha:Forward()
				To(head + face * (5.6 - 0.4 * Sob(now, seed)) + top * 0.4 + r * 3.9, cry, r * 0.75 - UP, r * -0.75 + top * 0.65 - face * 0.12, -face - r * 0.25)
			end
			if full > 0.005 then
				if angry > max(scared, para, lone) then Curl(ent, side, FIST, Ease(angry * 1.6))
				else Curl(ent, side, (scared > 0.3 or lone > 0.3 or cry > 0.3 and s > 0) and HOLD or SOFT, full) end
			end
			-- it shakes, whatever it holds
			local amp = (1.3 * w[SCARED] + 1.25 * st.ad) * (own and 0.7 or 1) * (bare and 1 or 0.6)
			if amp > 0.02 then
				local q = seed + (s > 0 and 11 or 17)
				for i, name in ipairs({ "_Forearm", "_Hand" }) do
					local p = T.PosOf(ent, B .. side .. name)
					if p and (i == 1 or bare) then T.TurnBone(ent, B .. side .. name, p, r, amp * i * 0.8 * Shake(now, q + i), amp * Shake(now, q + 3 + i), vector_origin, false, f, 0) end
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- the face (autorun/client/hg_pain_face_cl.lua)
---------------------------------------------------------------------------
local list = {}
function hg.MoodFace(ply)
	local st = S.Of(ply)
	if not st then return end
	local now, w = CurTime(), st.w
	table.Empty(list)
	local open, shut = 0, 0
	local function Add(name, k) if k > 0.02 then list[name] = max(list[name] or 0, min(k, 1)) end end
	Add("sad", max(w[SAD], w[LONELY] * 0.6, st.cry))
	Add("furious", w[ANGRY])
	Add("glad", w[HAPPY])
	Add("fear", w[SCARED])
	Add("wary", w[PARANOID])
	Add("resolve", w[BRAVE] * 0.9)
	Add("wired", st.ad * 0.85)
	if w[SCARED] > 0.05 then open = max(open, w[SCARED] * (0.1 + 0.07 * sin(now * 6.4 + st.seed))) end
	if st.ad > 0.05 then open = max(open, st.ad * (0.09 + 0.07 * sin(now * 5.6 + st.seed * 2))) end
	if st.cry > 0.02 then
		local sob = Sob(now, st.seed)
		Add("moan", st.cry)
		open = max(open, st.cry * (0.08 + 0.2 * sob))
		shut = max(shut, st.cry * (0.45 + 0.35 * sob))
	end
	shut = max(shut, 0.22 * w[SAD], 0.12 * w[LONELY])
	return list, open, shut
end

---------------------------------------------------------------------------
-- what it does to your own eyes
---------------------------------------------------------------------------
local cm = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0, ["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
hook.Add("RenderScreenspaceEffects", "hg_mood_show", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then return end
	local st = S.Of(ply)
	if not st or st.all < 0.02 or ply.organism and ply.organism.otrub then return end
	local now, w = CurTime(), st.w
	local angry, happy, scared, para, brave = w[ANGRY], w[HAPPY], w[SCARED], w[PARANOID], w[BRAVE]
	local org = ply.organism
	local beat = org and org.lastpulse and exp(-max(now - org.lastpulse, 0) * 6) or 0
	cm["$pp_colour_addr"] = 0.022 * angry * (0.6 + 0.6 * beat) + 0.012 * happy
	cm["$pp_colour_addg"] = 0.007 * happy
	cm["$pp_colour_addb"] = 0.012 * scared + 0.006 * para
	cm["$pp_colour_brightness"] = -0.02 * scared - 0.018 * para - 0.012 * angry
	cm["$pp_colour_contrast"] = 1 + 0.09 * angry + 0.07 * brave + 0.03 * happy + 0.05 * scared * beat
	cm["$pp_colour_colour"] = max(1 + 0.12 * angry + 0.2 * happy + 0.08 * brave - 0.34 * scared - 0.28 * para, 0.2)
	DrawColorModify(cm)
	if hg.PainVignette and (angry > 0.03 or scared > 0.03 or para > 0.03) then
		cam.Start2D()
		if scared > 0.03 then hg.PainVignette((135 + 80 * beat) * scared, 0, 0, 6, 0.32 + 0.07 * beat) end
		-- (it creeps in from the sides and is gone when you look)
		if para > 0.03 then hg.PainVignette((130 + 80 * sin(now * 0.9) * sin(now * 0.37 + 1)) * para, 0, 0, 0, 0.36) end
		if angry > 0.03 then hg.PainVignette((60 + 95 * beat) * angry, 110, 4, 0, 0.25 + 0.06 * beat) end
		cam.End2D()
	end
end)
hook.Add("PostHGCalcView", "hg_mood_show", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles then return end
	local st = ply.hgMoodSt
	if not st or st.all < 0.02 or hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local now, w = CurTime(), st.w
	local sob = Sob(now, st.seed) * st.cry
	local inn, out = Sigh(now, st.seed)
	view.angles.p = clamp(view.angles.p + 0.07 * w[SCARED] * Shake(now, 3) + 1.1 * sob + max(w[SAD], w[LONELY] * 0.7) * (0.9 * out - 0.6 * inn), -89, 89)
	view.angles.r = view.angles.r + 0.12 * w[SCARED] * Shake(now, 9) + 0.35 * w[HAPPY] * sin(now * 1.5)
	if view.fov then view.fov = view.fov * (1 - 0.045 * w[SCARED] * (1 + 0.3 * sin(now * 2.1)) - 0.035 * w[ANGRY] - 0.02 * w[PARANOID] + 0.015 * w[HAPPY]) end
end)