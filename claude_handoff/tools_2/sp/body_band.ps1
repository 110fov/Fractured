$me='body'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\body_tools.ps1"
$f="lua\weapons\weapon_bandage_sh.lua"
$t=[IO.File]::ReadAllText("$g\$f").Replace("`r`n","`n")
function Cut-Text($a,$b){ $i=$t.IndexOf($a); $j=$t.IndexOf($b,$i); if($i -lt 0 -or $j -lt 0){ throw "no $a" }; $t.Substring($i,$j-$i) }

# how many turns (shared)
$head='if CLIENT then
	local matCircleInner = Material("vgui/bandagecircleinner.png")'
$shared=@'
-- How much there is to dress on that part of the body, and how many times the
-- bandage has to go round for it. The client draws from this, the server times it.
local WRAP_SPEED = 170 -- degrees a second, the most the hands manage
local function WrapLoad(org, bone)
	local on, all = 0, 0
	for _, w in ipairs(org.wounds or {}) do
		local n = math.max(tonumber(w[1]) or 0, 0)
		all = all + n
		if w[4] == bone then on = on + n end
	end
	for _, w in ipairs(org.arterialwounds or {}) do
		local n = math.max(tonumber(w[1]) or 0, 0) * 0.7
		all = all + n
		if w[4] == bone then on = on + n end
	end
	return bone and on or all
end
local function WrapTurns(load) return math.Clamp(math.ceil(load / 6), 1, 7) end

if CLIENT then
	local matCircleInner = Material("vgui/bandagecircleinner.png")
'@

$loadOld=Cut-Text "		local woundLoad = 0`n		if org then" "		self.MinigameTotalBandage = totalBandage"
$loadNew=@'
		local woundLoad = WrapLoad(org, self.MinigameBone)
		local turns = WrapTurns(woundLoad)
		local totalBandage = self.modeValues and self.modeValues[1] or 40
		self.MinigameTarget = target
		-- every turn is one layer of dressing; bigger wounds need more of them
		self.MinigameRequired = 360 * turns
		self.MinigameDrain = math.Clamp(woundLoad * 0.9, math.min(3, totalBandage), totalBandage)
		self.MinigameWound = math.Clamp(woundLoad / 40, 0, 1) ^ 0.7 -- 0 a scratch, 1 massive
		self.MinigameSeed = math.random(1, 900)
		self.MinigamePulseAt, self.MinigamePulseNext, self.MinigameStrain = nil, nil, 0
		net.Start("BandageMinigameStart")
			net.WriteEntity(self)
			net.WriteEntity(target)
			net.WriteUInt(turns, 3)
			net.WriteString(self.MinigameBone or "")
		net.SendToServer()

'@
$slipOld=Cut-Text "		if self.MinigameDragging and painK > 0.25 and math.random()" "		if self.MinigameRegrabAt and RealTime() < self.MinigameRegrabAt then"
$slipNew=@'
		-- Pain comes in waves. A heartbeat announces one, then for half a second the
		-- hands cramp: whoever keeps pulling through it loses the roll, whoever holds
		-- still for a moment keeps it.
		local now, dt = RealTime(), FrameTime()
		self.MinigameTremor = Lerp(1 - math.exp(-dt * 7), self.MinigameTremor or 0, painK)
		if painK > 0.15 and self.MinigameProgress > 20 then
			self.MinigamePulseNext = self.MinigamePulseNext or now + math.Rand(1, 2)
			if now >= self.MinigamePulseNext then
				self.MinigamePulseAt = now
				self.MinigamePulseNext = now + math.Rand(2, 3.4) * (1.35 - 0.6 * painK)
				BandSound("player/heartbeat1.wav", 0.35 + 0.4 * painK, math.random(96, 104))
			end
		end
		local wave = self.MinigamePulseAt and now - self.MinigamePulseAt or 9
		local cramp = wave > 0.42 and wave < 0.92
		if cramp and self.MinigameDragging then
			local hard = math.Clamp(((self.MinigameSpeed or 0) - 45) / 90, 0, 1)
			self.MinigameStrain = math.min((self.MinigameStrain or 0) + dt * hard * (2 + 2.4 * painK), 1)
		else
			self.MinigameStrain = math.max((self.MinigameStrain or 0) - dt * 2.5, 0)
		end
		if self.MinigameDragging and self.MinigameStrain >= 1 then
			self.MinigameStrain = 0
			self.MinigameDragging = false
			self.MinigameLastMouseAngle = nil
			self.MinigameSlipAt = now
			self.MinigamePending = 0
			self.MinigameRegrabAt = now + 0.35 + 0.4 * painK
			-- the last bit of the turn unravels
			local lapFloor = math.floor(self.MinigameProgress / 360) * 360
			local back = math.min(25 + 45 * painK, self.MinigameProgress - lapFloor)
			self.MinigameProgress = self.MinigameProgress - back
			self.MinigameAngle = self.MinigameAngle - back
			BandSound(SND_FUMBLE[math.random(#SND_FUMBLE)], 0.5, math.random(90, 105))
			if (self.MinigameNextBreath or 0) < now then
				self.MinigameNextBreath = now + 2.5
				timer.Simple(0.12, PainBreath)
			end
		end
		self.MinigameSpeed = (self.MinigameSpeed or 0) * math.exp(-dt * 9) -- it is raised again below while turning

'@
$capOld=Cut-Text "					self.MinigamePending = math.min((self.MinigamePending or 0) + delta, 70)" "				delta = math.min(self.MinigamePending or 0, cap)"
$capNew=@'
					self.MinigamePending = math.min((self.MinigamePending or 0) + delta, 30)
				end
				local tremor = self.MinigameTremor or 0
				local drag = 1 - tremor * (0.38 + 0.17 * math.sin(now * 6.3) + 0.1 * math.sin(now * 15.1))
				local cap = WRAP_SPEED * FrameTime() * math.Clamp(drag, 0.3, 1)

'@
$drawOld=Cut-Text "		-- the dressing: every lap is another layer" "		-- the strip pulled from the roll to the limb"
$drawNew=@'
		-- the cloth going across it, lap after lap, and the wound underneath
		self:DrawDressing(cx, cy, size, progress, laps, intro)
		self:DrawWoundMark(cx, cy, size, frac, intro)
		-- the same cloth round the limb
		self:DrawRoundLayers(cx, cy, size, progress, LayerRadius(1), layerStep, bandHalf)

'@
$art=@'
	---------------------------------------------------------------------------
	-- the dressing, built up as it is wrapped
	---------------------------------------------------------------------------
	local function Noise(a, b)
		local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
		return v - math.floor(v)
	end
	-- smooth noise round a circle, 0..1
	local function Wave(seed, deg, waves)
		local r = math.rad(deg)
		return 0.5 + 0.25 * math.sin(r * waves + seed * 1.7) + 0.25 * math.sin(r * (waves + 2) + seed * 2.9)
	end

	local quad = { {}, {}, {}, {} }
	local function Quad(x1, y1, x2, y2, x3, y3, x4, y4)
		quad[1].x, quad[1].y, quad[2].x, quad[2].y = x1, y1, x2, y2
		quad[3].x, quad[3].y, quad[4].x, quad[4].y = x3, y3, x4, y4
		surface.DrawPoly(quad)
	end
	local tri = { {}, {}, {} }
	-- a blot: uneven outline, always the same one for the same seed
	local function Blot(cx, cy, r, seed, rough)
		local px, py
		for i = 0, 30 do
			local deg = i * 12
			local rr = r * (1 - rough + rough * 2 * Wave(seed, deg, 3) + rough * 0.5 * (Noise(seed, i % 30) - 0.5))
			local a = math.rad(deg)
			local x, y = cx + math.cos(a) * rr, cy + math.sin(a) * rr
			if px then
				tri[1].x, tri[1].y, tri[2].x, tri[2].y, tri[3].x, tri[3].y = cx, cy, px, py, x, y
				surface.DrawPoly(tri)
			end
			px, py = x, y
		end
	end

	-- The wound: a scratch is a small pale mark, a bad one a large red blot that beats
	-- with the pulse. What is covered no longer shows, the rest soaks through.
	function SWEP:DrawWoundMark(cx, cy, size, frac, intro)
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		self.MinigameCover = Lerp(1 - math.exp(-FrameTime() * 5), self.MinigameCover or 0, frac)
		local cover = self.MinigameCover
		local now = RealTime()
		local beat = math.max(math.sin(now * (4.5 + 3 * sev)), 0) ^ 6 * 0.06 * sev * (1 - cover)
		local r = size * (0.09 + 0.4 * sev) * (1 - 0.8 * cover) * (0.4 + 0.6 * intro) * (1 + beat)
		local red = math.Clamp(sev * 2.4, 0, 1)
		-- under the cloth it goes brown and faint
		local cr = Lerp(red, 238, Lerp(cover, 172, 124))
		local cg = Lerp(red, 226, Lerp(cover, 14, 30))
		local cb = Lerp(red, 220, Lerp(cover, 14, 22))
		local a = 255 * intro * (1 - 0.45 * cover)
		draw.NoTexture()
		surface.SetDrawColor(cr * 0.55, cg * 0.5, cb * 0.5, a * 0.55)
		Blot(cx, cy, r * 1.16, seed, 0.2)
		surface.SetDrawColor(cr, cg, cb, a)
		Blot(cx, cy, r, seed + 3, 0.18)
		-- spatter and drops: more of it, the worse it is
		for i = 1, math.floor(1 + sev * 11) do
			local ang = Noise(seed, i) * math.pi * 2
			local d = r * (1.15 + 0.6 * Noise(seed + 5, i))
			Blot(cx + math.cos(ang) * d, cy + math.sin(ang) * d, r * (0.04 + 0.1 * Noise(seed + 9, i)), seed + i, 0.12)
		end
		if sev > 0.35 then
			-- the wet middle
			surface.SetDrawColor(cr * 0.6, 4, 6, a * 0.7 * (1 - cover))
			Blot(cx + r * 0.05, cy + r * 0.06, r * 0.55, seed + 11, 0.22)
			surface.SetDrawColor(255, 200, 190, 40 * (1 - cover) * intro)
			Blot(cx - r * 0.28, cy - r * 0.32, r * 0.12, seed + 14, 0.2)
		end
	end

	-- strips across the limb: each lap lays one, a little askew over the last. The
	-- blood comes through the first ones and less and less through the rest.
	function SWEP:DrawDressing(cx, cy, size, progress, laps, intro)
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		local disc = size * 0.8
		draw.NoTexture()
		for l = 1, laps do
			local k = math.Clamp((progress - (l - 1) * 360) / 300, 0, 1)
			if k <= 0 then break end
			k = k * k * (3 - 2 * k)
			local ang = math.rad((l % 2 == 0 and -1 or 1) * (8 + 13 * Noise(seed, l)) + (l % 3 - 1) * 24)
			local ux, uy = math.cos(ang), math.sin(ang)
			local vx, vy = -uy, ux
			local off = size * 0.17 * (Noise(seed + 2, l) - 0.5) + size * 0.1 * ((l % 3) - 1)
			local half = size * (0.21 + 0.04 * Noise(seed + 4, l))
			local reach = math.sqrt(math.max(disc * disc - off * off, 0))
			local x0, x1 = -reach, -reach + 2 * reach * k
			local shade = 206 + l * 5 + 8 * Noise(seed + 6, l)
			local n = math.max(math.ceil((x1 - x0) / (size * 0.09)), 1)
			for i = 0, n - 1 do
				local a, b = Lerp(i / n, x0, x1), Lerp((i + 1) / n, x0, x1)
				-- uneven edges, narrower where it goes round the limb
				local function edge(x, s)
					local round = math.sqrt(math.max(1 - (x / disc) ^ 2, 0.05))
					return off + s * half * (0.62 + 0.38 * round) * (0.95 + 0.1 * Wave(seed + l * 3 + s, x / size * 160, 2))
				end
				local ta, tb, ba, bb = edge(a, -1), edge(b, -1), edge(a, 1), edge(b, 1)
				local mid = 1 - math.min(math.abs((a + b) * 0.5) / disc, 1) ^ 2 * 0.35 -- darker towards the sides
				local soak = sev * math.exp(-(((a + b) * 0.5) / (size * (0.12 + 0.3 * sev))) ^ 2) * 0.75 ^ (l - 1) * 0.55
				local r, gr, bl = shade * mid, (shade - 6) * mid, (shade - 20) * mid
				surface.SetDrawColor(0, 0, 0, 60 * intro)
				Quad(cx + ux * a + vx * (ba - 1), cy + uy * a + vy * (ba - 1), cx + ux * b + vx * (bb - 1), cy + uy * b + vy * (bb - 1),
					cx + ux * b + vx * (bb + 3), cy + uy * b + vy * (bb + 3), cx + ux * a + vx * (ba + 3), cy + uy * a + vy * (ba + 3))
				-- three bands over the width, so the stain has a middle
				for q = 0, 2 do
					local s = soak * (q == 1 and 1 or 0.45)
					surface.SetDrawColor(Lerp(s, r, 142), Lerp(s, gr, 26), Lerp(s, bl, 22), 247 * intro)
					local a1, a2 = Lerp(q / 3, ta, ba), Lerp((q + 1) / 3, ta, ba)
					local b1, b2 = Lerp(q / 3, tb, bb), Lerp((q + 1) / 3, tb, bb)
					Quad(cx + ux * a + vx * a1, cy + uy * a + vy * a1, cx + ux * b + vx * b1, cy + uy * b + vy * b1,
						cx + ux * b + vx * b2, cy + uy * b + vy * b2, cx + ux * a + vx * a2, cy + uy * a + vy * a2)
				end
				-- weave
				surface.SetDrawColor(118, 106, 90, 46 * intro)
				surface.DrawLine(cx + ux * a + vx * ta, cy + uy * a + vy * ta, cx + ux * a + vx * ba, cy + uy * a + vy * ba)
				if i % 2 == 0 then
					local m1, m2 = Lerp(0.3, ta, ba), Lerp(0.3, tb, bb)
					surface.DrawLine(cx + ux * a + vx * m1, cy + uy * a + vy * m1, cx + ux * b + vx * m2, cy + uy * b + vy * m2)
				end
				surface.SetDrawColor(112, 98, 82, 150 * intro)
				surface.DrawLine(cx + ux * a + vx * ta, cy + uy * a + vy * ta, cx + ux * b + vx * tb, cy + uy * b + vy * tb)
				-- a loose thread here and there
				if Noise(seed + l, i) > 0.86 then
					local fx, fy = cx + ux * a + vx * ba, cy + uy * a + vy * ba
					surface.DrawLine(fx, fy, fx + vx * size * 0.03 + ux * size * 0.02, fy + vy * size * 0.03 + uy * size * 0.02)
				end
			end
		end
	end

	-- round the limb: one long spiral, every turn overlapping the one before
	function SWEP:DrawRoundLayers(cx, cy, size, progress, r0, step, half)
		if progress <= 0 then return end
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		local n = math.ceil(progress / 6)
		draw.NoTexture()
		local px1, py1, px2, py2
		for i = 0, n do
			local at = math.min(i * 6, progress)
			local l = at / 360
			local a = math.rad(at - 90)
			local wob = (Wave(seed + math.floor(l), at, 3) - 0.5) * step * 0.7
			local mid = r0 + math.min(l, 6) * step + wob
			local wide = half * (1.02 + 0.3 * (Wave(seed + 20 + math.floor(l), at, 5) - 0.5))
			local c, s = math.cos(a), math.sin(a)
			local x1, y1, x2, y2 = cx + c * (mid - wide), cy + s * (mid - wide), cx + c * (mid + wide), cy + s * (mid + wide)
			if px1 then
				local shade = 198 + math.min(l, 6) * 7 + 9 * (Noise(seed, i) - 0.5)
				local soak = sev * 0.6 * 0.62 ^ math.floor(l) * math.max(Wave(seed + 40, at, 2) - 0.45, 0) * 2
				surface.SetDrawColor(Lerp(soak, shade, 146), Lerp(soak, shade - 6, 30), Lerp(soak, shade - 19, 26), 248)
				Quad(px2, py2, x2, y2, x1, y1, px1, py1)
				surface.SetDrawColor(112, 99, 84, 165)
				surface.DrawLine(px2, py2, x2, y2)
				surface.DrawLine(px1, py1, x1, y1)
				surface.SetDrawColor(120, 110, 96, 60)
				surface.DrawLine(x1, y1, x2, y2)
			end
			px1, py1, px2, py2 = x1, y1, x2, y2
		end
	end

	function SWEP:DrawMinigame()

'@
$srv=@'
	util.AddNetworkString("BandageMinigameTick")
	util.AddNetworkString("BandageMinigameStart")

	-- Reachable, conscious, and the thing in their hands.
	local function CanDress(ply, wep, target)
		if not IsValid(ply) or not ply:Alive() or (ply.organism and ply.organism.otrub) then return false end
		if not IsValid(wep) or wep:GetOwner() ~= ply or ply:GetActiveWeapon() ~= wep or not wep.UseMinigame then return false end
		if not IsValid(target) or target.organism == nil then return false end
		local body = hg.GetCurrentCharacter(target) or target
		local own = hg.GetCurrentCharacter(ply) or ply
		return body == own or target == ply or body:GetPos():DistToSqr(own:GetPos()) < 170 * 170
	end

	-- The server keeps the time: a wrap can't be over before the hands could have done it.
	net.Receive("BandageMinigameStart", function(_, ply)
		local wep, target = net.ReadEntity(), net.ReadEntity()
		local turns, bone = net.ReadUInt(3), net.ReadString()
		if #bone > 64 or (ply.hgWrapNext or 0) > CurTime() or not CanDress(ply, wep, target) then return end
		ply.hgWrapNext = CurTime() + 0.25
		local load = WrapLoad(target.organism, bone ~= "" and bone or nil)
		turns = math.max(turns, WrapTurns(load) - 1, 1)
		ply.hgWrap = { wep = wep, target = target, bone = bone, at = CurTime(), time = turns * 360 / WRAP_SPEED * 0.95, drain = math.max(load * 0.9, 3) + 1, used = 0 }
	end)

	local function WrapOf(ply, wep, target)
		local s = ply.hgWrap
		if s and s.wep == wep and s.target == target and CanDress(ply, wep, target) then return s, (CurTime() - s.at) / s.time end
	end

'@
$tickOld=Cut-Text "		if not IsValid(wep) or not IsValid(ply) or wep:GetOwner() ~= ply then return end`n		if not wep.UseMinigame or not wep.BandageTick" "		local character = hg.GetCurrentCharacter(target) or target"
$tickNew=@'
		if not (amount > 0 and amount <= 10) then return end
		local s, part = WrapOf(ply, wep, target)
		if not s or not wep.BandageTick then return end
		-- no more cloth than there was time for
		if s.used + amount > 0.6 + s.drain * math.min(part * 1.1, 1) then return end
		s.used = s.used + amount
		bone = s.bone

'@
$i=$t.IndexOf('net.Receive("BandageMinigameComplete"'); $compOld=$t.Substring($i,$t.LastIndexOf("	end)`nend")-$i+"	end)`nend".Length)
$compNew=@'
local function Finish(ply, wep, mode, s)
		if not CanDress(ply, wep, s.target) then return end
		local bone = s.bone ~= "" and s.bone or nil
		-- the minigame replaces the hold-to-heal animation; without this the
		-- heal-anim gate in SWEP:Heal early-returns and the bandage never drains
		if wep.SetHolding then wep:SetHolding(100) end

		if mode == 1 then
			wep.healbuddy = ply
		elseif mode == 2 then
			if IsValid(wep:GetNWEntity("fakeGun")) then return end
			wep.healbuddy = s.target
		else
			return
		end
		local done = wep:Heal(wep.healbuddy, wep.mode, bone)
		if(done and wep.PostHeal)then
			wep:PostHeal(wep.healbuddy, wep.mode)
		end
		wep:SetNetVar("modeValues",wep.modeValues)
	end

	net.Receive("BandageMinigameComplete", function(len, ply)
		local wep = net.ReadEntity()
		local mode = net.ReadInt(3)
		local s = WrapOf(ply, wep, net.ReadEntity())
		if not s then return end
		ply.hgWrap = nil
		-- the network may bring it in a little early; anything more is not possible
		local left = s.at + s.time - CurTime()
		if left > 0.8 then return end
		if left <= 0 then Finish(ply, wep, mode, s) return end
		timer.Simple(left, function() if IsValid(ply) then Finish(ply, wep, mode, s) end end)
	end)
end
'@
$pairs=@(,@($head,$shared.TrimEnd())
,@($loadOld,$loadNew)
,@($slipOld,$slipNew)
,@($capOld,$capNew)
,@($drawOld,$drawNew)
,@("	function SWEP:DrawMinigame()`n",$art)
,@('	util.AddNetworkString("BandageMinigameTick")
',$srv)
,@($tickOld,$tickNew)
,@($compOld,$compNew.TrimEnd())
,@("		local shake = painK * size * 0.03`n","		local wave = self.MinigamePulseAt and now - self.MinigamePulseAt or 9`n		local cramp = wave < 0.92 and (wave < 0.42 and wave / 0.42 * 0.4 or 1) or 0`n		local shake = size * (0.035 * painK + 0.05 * cramp * (0.4 + painK))`n")
,@("		-- pain / slip notes under the percentage`n",@'
		-- the wave of pain: a ring closes in on the roll, then holds red while the hands cramp
		if wave < 0.92 then
			local near = math.Clamp(wave / 0.42, 0, 1)
			local rr = rs * Lerp(near * near, 1.7, 0.72)
			surface.SetDrawColor(214, 64, 52, (wave < 0.42 and 60 + 130 * near or 220 * (1 - (wave - 0.42) / 0.5 * 0.5)) * intro)
			draw.NoTexture()
			Ring(rx, ry, rr, rr + math.max(2, size * (0.014 + 0.05 * (self.MinigameStrain or 0))), 0, 360, 8)
			surface.SetMaterial(gradMat)
			surface.SetDrawColor(120, 8, 8, 70 * painK * cramp * intro)
			surface.DrawTexturedRect(0, H * 0.7, W, H * 0.3)
			surface.DrawTexturedRectRotated(W / 2, H * 0.15, W, H * 0.3, 180)
		end

		-- pain / slip notes under the percentage

'@)
,@('		elseif painK > 0.35 then','		elseif wave > 0.05 and wave < 0.92 then
			Spaced("HOLD STILL", "FracBand_Label", cx, noteY, Color(224, 92, 78, 255 * intro), TEXT_ALIGN_CENTER, 3)
		elseif painK > 0.35 then')
)
Swap-Text $f $pairs
Publish-File $f
