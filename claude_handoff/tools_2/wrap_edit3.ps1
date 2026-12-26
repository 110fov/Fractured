Go 'lua\homigrad\sh_dress.lua' {
Sub-F 'D.PULL, D.FIN = 1.25, 0.9' 'D.PULL, D.FIN = 1.25, 1.5
-- nobody winds like a clock: quick round the back, slow where it is pulled snug and changes hands
function D.Pace(x, turns, tq) return x < turns and x - (tq and 0.05 or 0.1) * sin(x * 2 * pi) or turns end'
Sub-F 'if not s.pat and f > 0.55 then s.pat = true' 'if not s.pat and f > 0.72 then s.pat = true'
Sub-F 'if not s.mini then s.p = clamp((t - PULL) / s.per, 0, s.turns) end' 'if not s.mini then s.p = D.Pace(clamp((t - PULL) / s.per, 0, s.turns), s.turns, s.tq) end'
Sub-F '				local x = clamp((t - PULL) / s.per, 0, s.turns)
				-- a little slower where it changes hands
				s.p = min(x - 0.035 * sin(x * 2 * pi) * (x < s.turns and 1 or 0), s.turns)' '				s.p = D.Pace(clamp((t - PULL) / s.per, 0, s.turns), s.turns, s.tq)'
Sub-F 'local function Put(c, side, palm, f, n, curl, w, reach)' 'local function Put(c, side, palm, f, n, curl, w, reach, sink)'
Sub-F '	local pole = H.ElbowFor(c.fr, side, pos, ang)
	if c.ent == c.ply then' '	local pole = H.ElbowFor(c.fr, side, pos, ang)
	-- (the elbow of the hand that winds hangs: up in the air it would be in front of the eyes)
	if sink then pole = pole - c.fr.up * sink + c.fr.right * ((side == "R" and 1 or -1) * sink * 0.35) end
	if c.ent == c.ply then'
Sub-F '			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.55) * (1 - K(s.f, 0.72, FIN))' '			-- the free hand brings a strip of tape, presses it on and strokes it flat
			local rip, pat = K(s.f, 0.26, 0.42), K(s.f, 0.4, 0.66) * (1 - K(s.f, 1.16, FIN))'
Sub-F '				local tap = 1.1 * abs(cos(clamp((s.f - 0.5) / 0.28, 0, 1) * pi))
				local near = at + from * (r + 0.9 + tap)' '				local tap = 1.6 * (1 - K(s.f, 0.62, 0.72)) + 0.5 * sin(clamp((s.f - 0.94) / 0.14, 0, 1) * pi)
				local rub = K(s.f, 0.74, 0.92) - K(s.f, 0.96, 1.12)
				local near = at + from * (r + 0.8 + tap) + axis:Cross(from) * (1.5 * rub - 0.5) + axis * (0.4 * rub)
				if pat > 0.05 then s.strip = { side = side, k = pat, down = K(s.f, 0.66, 0.74) } end'
Sub-F '				curl = Lerp(pat, curl, 0.2)' '				curl = Lerp(pat, curl, 0.26 - 0.12 * K(s.f, 0.7, 0.8))'
Sub-F '		Put(c, side, palm, f, n, curl, w)
	end
	s.holder = holder' '		Put(c, side, palm, f, n, curl, w, nil, own and info.arm and 7 or 2.5)
	end
	s.holder = holder'
Sub-F '	local started = K(t, PULL - 0.35, PULL)' '	local started = K(t, PULL - 0.35, PULL)
	s.strip = nil'
Sub-F '				if not s.phase and s.p > 0 and s.pos then s.phase = (W.PhaseOf(m, rings, s.pos) - s.p) % 1 end
				if s.phase then
					W.Part(ent, s.zone, s.p, s.phase, clamp(s.load / 34, 0, 0.9) * (1 - 0.4 * clamp(s.p / s.turns, 0, 1)), s.under)' '				if not s.phase and s.p > 0 and s.pos then
					-- (in eighths, so that the finished one ends where this one did)
					s.phase = math.floor(((W.PhaseOf(m, rings, s.pos) - s.p) % 1) * 8 + 0.5) % 8 / 8
					local who = ent:IsRagdoll() and IsValid(ent:GetNWEntity("ply")) and ent:GetNWEntity("ply") or ent
					who.hgWrapPhase = who.hgWrapPhase or {}
					who.hgWrapPhase[s.zone] = s.phase * 8
				end
				if s.phase then
					W.Part(ent, s.zone, s.p, s.phase, clamp((s.turns - 1) / 5, 0.2, 1), s.under, s.f > 0.68 and (s.f > 0.96 and 1 or 0.5) or 0)'
Sub-F '			if t < PULL + 0.02 and s.p <= 0 then
				local from = teeth and t > 0.44 and s.mouth or s.pinch
				if from and (teeth or t > 0.3) then W.Strip(from, s.pos - (s.pos - from):GetNormalized() * skirt * 0.4, axis, wide, 0.5 * (1 - K(t, 0.55, 0.8)), nil, mat) end' '			-- in the teeth it is gathered; what hangs from your own is right under your eyes, and only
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
				if from and (teeth or t > 0.3) then W.Strip(from, s.pos - (s.pos - from):GetNormalized() * skirt * 0.4, axis, wide, 0.9 * (1 - K(t, 0.55, 0.8)), nil, mat, thin) end'
Sub-F '				W.Strip(s.edge, s.pos + (s.edge - s.pos):GetNormalized() * skirt, axis, wide, s.tq and 0.03 or 0.15, nil, mat)' '				-- (it goes slack behind the limb and is pulled tight at the end of every turn)
				W.Strip(s.edge, s.pos + (s.edge - s.pos):GetNormalized() * skirt, axis, wide, s.tq and 0.03 or 0.1 + 0.5 * sin((s.p % 1) * pi) ^ 2, nil, mat)'
Sub-F '					W.Strip(s.start, LerpVector(K(s.p, 0.5, 0.7), s.mouth, s.start - s.c.fr.up * 3 + s.c.fr.fwd), axis, wide * 0.9, 0.3, nil, mat)' '					local at, thin = Bite(s.start)
					local let = K(s.p, 0.5, 0.7)
					W.Strip(LerpVector(let, at, s.start - s.c.fr.up * 3 + s.c.fr.fwd), s.start, axis, wide * 0.95, 0.3 + 0.8 * let * (1 - let), nil, mat, Lerp(let, thin, wide * 0.8))'
}