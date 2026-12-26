-- Something is being pulled out of somebody who is awake (sh_pullout.lua): what their body
-- does. Both hands go to it and hold on, the back arches and the head goes back with every
-- pull, in between they curl up round it, the legs dig in and push. When it is out they lie
-- there and hold the hole.

local M = hg and hg.Motor
if not M or not M.Programs then return end
hg.Pullout = hg.Pullout or {}
local PO = hg.Pullout
local T = M.Tools
local PROG, PRIO, INIT = M.Programs, M.Prio, M.Init
local clamp, rand, sin, exp, min, max = math.Clamp, math.Rand, math.sin, math.exp, math.min, math.max

local B = "ValveBiped.Bip01_"
local LEG = { Thigh = true, Calf = true, Foot = true, Toe0 = true }
local ARM = { UpperArm = true, Forearm = true, Hand = true, Clavicle = false }

local function Org(rag)
	local p = rag.ply
	return rag.organism or IsValid(p) and p.organism or nil
end

PRIO.pulled = 5
INIT.pulled = function(m)
	m.first = math.random(2) == 1 and "R" or "L" -- the hand that is there first
	m.ph, m.cry = rand(0, 6), CurTime() + rand(0.2, 0.7)
end

-- a hand (and the forearm behind it) to a place, by force: it has weight and can be late
local function Pull(m, side, to, k, carry)
	local ha, fo = m.parts["ha" .. side], m.parts["fo" .. side]
	if not ha then return end
	local v = (to - ha.phys:GetPos()) * 11
	if v:LengthSqr() > 190 * 190 then v = v:GetNormalized() * 190 end
	v = v + carry
	ha.phys:ApplyForceCenter((v - ha.phys:GetVelocity()) * ha.phys:GetMass() * 0.5 * k)
	if fo then fo.phys:ApplyForceCenter((v * 0.6 - fo.phys:GetVelocity() * 0.6) * fo.phys:GetMass() * 0.22 * k) end
end

PROG.pulled = function(m, t, now, dt, w, add)
	local st, rag = m.data.st, m.rag
	local entry, over = st.entry, st.over
	local org = Org(rag)
	-- out cold: everything goes slack
	if org and org.otrub and not m.out then m.out = true m.ends = min(m.ends, now + 0.35) end
	local weak = 1 - clamp((4200 - (org and org.blood or 5000)) / 2200, 0, 0.6)
	local since = st.tugs > 0 and not over and now - st.last or 99
	if st.pulledAt then since = now - st.pulledAt end
	if st.tugs ~= m.tugs then m.tugs = st.tugs if st.tugs > 0 then st.pulledAt = now since = 0 end end
	local jerk = (st.power or 0) * (since < 0.1 and since / 0.1 or exp(-(since - 0.1) * 2.4))
	local strain = over and 0 or st.strain or 0
	local gone = over and now - over or 0
	-- it is out: they hold on to where it was, and the fight goes out of them
	if over and not m.tail then m.tail = true m.ends = now + (st.clear and 4 or 1.1) end
	local calm = over and T.Smooth(gone / 1.6) or 0

	local wound, wang, out, bone = PO.Wound(rag, entry)
	local name = bone and string.gsub(rag:GetBoneName(bone) or "", B, "") or ""
	local hurtSide, part = string.match(name, "^([LR])_(%a+)")
	local leg, arm = LEG[part or ""], ARM[part or ""]
	local chest = m.parts.spine.phys
	-- (from behind the arms do not get to it: they push off the floor instead)
	local front = -chest:GetAngles():Right()
	local behind = out and not arm and not leg and out:Dot(front) < -0.35
	local held = not entry.Two and not leg and not over -- (kept on their knees: HoldUp)
	local fight = (0.5 + 0.5 * strain + jerk) * weak * (1 - 0.65 * calm)

	-- the trunk: round it, thrown open by every pull, never still
	local curl = behind and -6 or leg and 48 or 22 -- (a leg: they sit up after it)
	w.sf = Lerp(min(jerk, 1), curl + 14 * calm, -20) + 5 * T.Drift(m, now, 2.1, 5) * fight
	w.sl = 15 * T.Drift(m, now, 1.9, 1) * fight
	w.st = 22 * T.Drift(m, now, 1.5, 2) * fight
	w.hf = Lerp(min(jerk, 1), 15 + 12 * calm, -42)
	w.ht = 34 * T.Drift(m, now, 2.6, 3) * fight
	w.hl = 14 * T.Drift(m, now, 2.1, 4) * fight
	add.ht = (13 * strain + 8 * jerk) * sin(now * 11.5)
	local shake = 1.2 + 2.2 * strain + 2.6 * jerk
	add.sf, add.eR, add.eL = shake * 0.5 * sin(now * 33), shake * sin(now * 37), shake * sin(now * 35 + 1)

	-- the legs: one heel after the other digs in and pushes away from it
	m.ph = m.ph + dt * (2.4 + 3.6 * strain + 4.5 * jerk) * weak * (1 - 0.75 * calm)
	for i = 1, 2 do
		local s = i == 1 and "R" or "L"
		local a = m.ph + (i - 1) * math.pi + 0.5 * T.Drift(m, now, 0.7, 6 + i)
		local size = (leg and hurtSide == s) and 0.3 or 1
		local push = min(jerk, 1) * size
		w["h" .. s] = Lerp(push, 40 + 26 * sin(a) * size + 24 * calm, 10)
		w["b" .. s] = Lerp(push, 62 + 40 * sin(a + 1.1) * size + 26 * calm, 14)
		w["q" .. s] = 8 + 9 * T.Drift(m, now, 1.1, 8 + i)
		w["t" .. s] = 8 + 26 * push
		if leg and hurtSide ~= s then w["h" .. s] = w["h" .. s] + 22 end
		-- held up on their knees: the legs must not push them up off them
		if held then
			w["h" .. s] = 48 + 15 * sin(a) * size - 26 * push
			w["b" .. s] = 136 + 12 * sin(a + 1.1) * size - 20 * push
			w["t" .. s] = 30
		end
	end
	local kl = (held and 0.2 or 0.44) * weak * (1 - 0.35 * calm)
	w.kLR, w.kLL = kl, kl
	w.kT, w.kH = (held and 0.4 or 0.52) * weak, 0.55 * weak

	-- the arms: the force below takes the hands there, the muscles only keep the elbows right
	if behind then
		T.Both(w, { a = 58, o = 36, r = 4, e = 84 - 40 * min(jerk, 1), p = 80, w = -30 })
		w.kAR, w.kAL = 0.5 * weak, 0.5 * weak
	else
		T.Both(w, { a = 44, o = 12, r = 36, e = 92, p = 25, w = 18 })
		w.kAR, w.kAL = 0.16, 0.16
		local grip = T.Smooth(t / 0.4) * (0.55 + 0.45 * weak)
		if wound then
			local axis = entry.Chop and PO.Hang(wang, out) or out
			local base = wound + axis * (over and 1.5 or (st.deep or 4) * min(st.out, 1))
			local carry = chest:GetVelocity()
			local across = chest:GetAngles():Up()
			for i = 1, 2 do
				local s = i == 1 and "R" or "L"
				local k = grip
				if arm and hurtSide == s then k = 0 end
				if m.parts["fo" .. s] and m.parts["fo" .. s].limp then k = 0 end
				if k > 0 then
					local lead = s == m.first
					local to = base + (over and across * (s == "R" and -1.4 or 1.4) or axis * (entry.Two and (lead and 3.5 or 11) or (lead and 2 or 5.5)))
					local sh = m.parts["up" .. s]
					local far = sh and sh.phys:GetPos():Distance(to) or 0
					if far > 30 then k = k * 0.45 end
					Pull(m, s, to, k * T.Smooth((t - (lead and 0 or 0.22)) / 0.35), carry)
				end
			end
		end
	end
	T.Fist(m, behind and jerk > 0.3)
	m.rate, m.gain = 6.5 + 8 * jerk + 2 * strain, 11
	if entry.Two and jerk < 0.2 then T.Settle(m, dt, 1.6) end

	-- moaning through it
	if now > m.cry and not over then
		m.cry = now + rand(1.5, 2.8) / (1 + 0.5 * strain)
		local ply = rag.ply
		if IsValid(ply) and (ply.hgPullCry or 0) < now then
			ply.hgPullCry = now + 0.9
			rag:EmitSound("zcitysnd/" .. (ThatPlyIsFemale(ply) and "female" or "male") .. "/pain_" .. math.random(8) .. ".mp3", 66, (hg.VoicePitch and hg.VoicePitch(ply) or 100) + math.random(-3, 3), 0.28 + 0.3 * strain, CHAN_VOICE)
		end
	end
end

-- (sh_pullout.lua, a few times a second while it is held and they are awake)
function PO.Fight(body, st)
	if not body:IsRagdoll() then return end
	local m = M.Get(body)
	if m and m.name == "pulled" and m.data.st == st then
		m.ends = max(m.ends, CurTime() + 1)
		return
	end
	M.Start(body, "pulled", { st = st, time = 5, ease = 0.3, prio = 5 })
end