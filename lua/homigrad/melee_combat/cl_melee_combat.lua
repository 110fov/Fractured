-- Melee combat, client part: block / parry / clash particles and the kick-catch hand pose.
-- See sh_melee_combat.lua for how it all works.

-- this file loads before sh_melee_combat.lua (alphabetical), so share the table instead of reading it
hg.MeleeCombat = hg.MeleeCombat or {}
local MC = hg.MeleeCombat

-- how big the effect is per tier: weak, strong, parry, clash, broken, smash
local INTENSITY = {0.6, 1, 1.8, 2.2, 1.5, 2.2}

local gravity = Vector(0, 0, -600)
local sparkMat, flareMat = "effects/spark", "effects/yellowflare"
local ringMat, sliceMat = "particle/particle_ring_refract_01", "effects/ma2_slice"
local dustMat = "particle/smokesprites_0009" -- (particle_smokegrenade is as good as invisible here)

local debrisKinds = {
	wood = {flecks = {"effects/fleck_wood1", "effects/fleck_wood2"}, color = Color(190, 150, 105), dust = Color(140, 115, 90)},
	stone = {flecks = {"effects/fleck_cement1", "effects/fleck_cement2"}, color = Color(130, 130, 130), dust = Color(150, 150, 150)},
}

local function puff(emitter, pos, normal, intensity, color, alpha)
	for i = 1, math.floor(2 * intensity) + 1 do
		local p = emitter:Add(dustMat, pos)
		if p then
			p:SetVelocity((normal + VectorRand() * 0.6):GetNormalized() * math.Rand(15, 45))
			p:SetDieTime(math.Rand(0.5, 1.1))
			p:SetStartAlpha(alpha)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(1.5, 3.5))
			p:SetEndSize(math.Rand(8, 14) * math.min(intensity, 1.5))
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-1, 1))
			p:SetAirResistance(80)
			p:SetColor(color.r, color.g, color.b)
		end
	end
end

-- a short ripple in the air where a parry or a smash lands (after meleecity's parry effect)
local function ring(emitter, pos, intensity)
	local p = emitter:Add(ringMat, pos)
	if not p then return end
	p:SetDieTime(0.25)
	p:SetStartAlpha(200)
	p:SetEndAlpha(0)
	p:SetStartSize(2)
	p:SetEndSize(9 + 7 * intensity)
	p:SetRoll(math.Rand(0, 360))
end

-- wood chips / long splinters, or stone chips, and dust
local function debris(kind, pos, normal, intensity, big)
	local emitter = ParticleEmitter(pos)
	if not emitter then return end

	for i = 1, math.Clamp(math.floor(9 * intensity) + 3, 6, 24) do
		local p = emitter:Add(kind.flecks[math.random(#kind.flecks)], pos)
		if p then
			p:SetVelocity((normal * 0.7 + VectorRand()):GetNormalized() * math.Rand(60, 200) * math.min(0.6 + intensity * 0.4, 1.5))
			p:SetDieTime(math.Rand(0.8, 1.8))
			p:SetStartAlpha(255)
			p:SetEndAlpha(0)
			local size = math.Rand(0.4, 1.7)
			p:SetStartSize(size)
			p:SetEndSize(size)
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-12, 12))
			p:SetGravity(gravity)
			p:SetAirResistance(30)
			p:SetCollide(true)
			p:SetBounce(0.3)
			p:SetLighting(true)
			p:SetColor(kind.color.r, kind.color.g, kind.color.b)
		end
	end

	-- splinters torn off along the grain: thin, fast and gone quickly
	if kind == debrisKinds.wood then
		for i = 1, math.Clamp(math.floor(5 * intensity), 2, 12) do
			local p = emitter:Add(kind.flecks[math.random(#kind.flecks)], pos)
			if p then
				p:SetVelocity((normal * 0.5 + VectorRand()):GetNormalized() * math.Rand(150, 300))
				p:SetDieTime(math.Rand(0.3, 0.7))
				p:SetStartAlpha(255)
				p:SetEndAlpha(0)
				p:SetStartSize(math.Rand(0.25, 0.5))
				p:SetEndSize(0.2)
				p:SetStartLength(math.Rand(3, 7))
				p:SetEndLength(2)
				p:SetGravity(gravity)
				p:SetCollide(true)
				p:SetBounce(0.2)
				p:SetLighting(true)
				p:SetColor(kind.color.r, kind.color.g, kind.color.b)
			end
		end
	end

	puff(emitter, pos, normal, intensity, kind.dust, 75)
	if big then ring(emitter, pos, intensity) end
	emitter:Finish()
end

-- Metal on metal: thin white-hot streaks, slower embers that fall and bounce, a flash with a cut
-- through it at the contact point and a warm light. Only used when BOTH weapons are metal.
local hg_melee_sparks = CreateClientConVar("hg_melee_sparks", "1", true, false, "Spark shower when two metal melee weapons meet", 0, 1)

local function metalClash(pos, normal, intensity, big)
	if not hg_melee_sparks:GetBool() then return end

	local emitter = ParticleEmitter(pos)
	if not emitter then return end

	-- sparks fly off sideways across the blades, not only back at the attacker
	local right = normal:Angle():Right()
	local power = math.min(0.7 + intensity * 0.3, 1.4)

	for i = 1, math.Clamp(math.floor(9 * intensity), 5, 20) do
		local p = emitter:Add(sparkMat, pos)
		if p then
			local dir = normal * math.Rand(0.1, 0.8) + right * math.Rand(-1.2, 1.2) + VectorRand() * 0.4
			dir:Normalize()
			p:SetVelocity(dir * math.Rand(300, 620) * power)
			p:SetDieTime(math.Rand(0.08, 0.22))
			p:SetStartAlpha(255)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.35, 0.8))
			p:SetEndSize(0)
			p:SetStartLength(math.Rand(8, 18) * power)
			p:SetEndLength(2)
			p:SetGravity(gravity)
			p:SetAirResistance(120)
			p:SetColor(255, math.random(225, 250), math.random(180, 225))
		end
	end

	for i = 1, math.Clamp(math.floor(10 * intensity), 4, 22) do
		local p = emitter:Add(sparkMat, pos)
		if p then
			local dir = normal * math.Rand(0.2, 0.9) + right * math.Rand(-1, 1) + VectorRand() * 0.45
			dir.z = dir.z + math.Rand(0, 0.5)
			dir:Normalize()
			p:SetVelocity(dir * math.Rand(110, 300) * power)
			p:SetDieTime(math.Rand(0.35, 0.9))
			p:SetStartAlpha(255)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.4, 0.9))
			p:SetEndSize(0)
			p:SetStartLength(math.Rand(2, 6))
			p:SetEndLength(0.5)
			p:SetGravity(gravity)
			p:SetAirResistance(40)
			p:SetCollide(true)
			p:SetBounce(0.45)
			p:SetColor(255, math.random(150, 205), math.random(60, 120))
		end
	end

	-- the flash where the edges meet, and a thin cut of light across it
	local f = emitter:Add(flareMat, pos)
	if f then
		f:SetDieTime(0.06 + 0.02 * intensity)
		f:SetStartAlpha(230)
		f:SetEndAlpha(0)
		f:SetStartSize(5 + 3 * intensity)
		f:SetEndSize(1)
		f:SetRoll(math.Rand(0, 360))
		f:SetColor(255, 225, 180)
	end
	if big then
		local s = emitter:Add(sliceMat, pos)
		if s then
			s:SetDieTime(0.09)
			s:SetStartAlpha(255)
			s:SetEndAlpha(0)
			s:SetStartSize(9 + 5 * intensity)
			s:SetEndSize(14 + 6 * intensity)
			s:SetRoll(math.Rand(0, 360))
			s:SetColor(255, 235, 205)
		end
		ring(emitter, pos, intensity)
	end

	puff(emitter, pos, normal, intensity * 0.5, color_white, 22)
	emitter:Finish()

	local light = DynamicLight(0)
	if light then
		light.pos = pos
		light.r, light.g, light.b = 255, 185, 110
		light.brightness = 1 + 0.5 * intensity
		light.size = 60 + 40 * intensity
		light.decay = 1200
		light.dietime = CurTime() + 0.12
	end
end
MC.MetalClashFx = metalClash

local function materialFx(mat, pos, normal, intensity, big)
	-- metal against anything softer doesn't spark, and flesh has no particles
	if debrisKinds[mat] then
		debris(debrisKinds[mat], pos, normal, intensity, big)
	elseif mat == "glass" then
		local ed = EffectData()
		ed:SetOrigin(pos)
		ed:SetNormal(normal)
		util.Effect("GlassImpact", ed)
	end
end

local function impactFx(tier, pos, normal, blockerMat, attackerMat)
	-- blocking with your arms: a weapon hitting flesh doesn't throw sparks or chips
	if blockerMat == "flesh" then return end

	local intensity = INTENSITY[tier] or 1
	-- a parry always throws sparks, whatever met
	if tier == MC.TIER.parry and not (blockerMat == "metal" and attackerMat == "metal") then metalClash(pos, normal, 0.9, true) end
	local big = tier >= MC.TIER.parry

	if blockerMat == "metal" and attackerMat == "metal" then
		metalClash(pos, normal, intensity, big)
		return
	end

	materialFx(blockerMat, pos, normal, intensity, big)
	if attackerMat ~= blockerMat then materialFx(attackerMat, pos, -normal, intensity * 0.8, false) end
end

-- ── the weapons react to each other ─────────────────────────────────────────────

-- How the blocker's weapon moves when it is hit: back (towards the blocker, negative = pushed out to
-- meet the blow), down, twist, tip (degrees) and how long it takes to settle.
local RECOIL = {
	{back = 2.2, down = 0.8, twist = 9, tip = 7, time = 0.4},       -- weak
	{back = 1.4, down = 0.3, twist = 6, tip = 4, time = 0.35},      -- strong
	{back = -3, down = -0.8, twist = -22, tip = -8, time = 0.45},   -- parry: beats the weapon aside
	{back = 2, down = 0, twist = 14, tip = 8, time = 0.4},          -- clash
	{back = 3.5, down = 3, twist = 26, tip = 16, time = 0.65},      -- broken
	{back = 4.5, down = 6, twist = 42, tip = 28, time = 0.85},      -- smash
}

local function blockRecoil(wep, tier)
	if not (IsValid(wep) and wep.HitStopPose) then return end
	wep.hgBlockAt, wep.hgBlockTier = CurTime(), tier
	wep.hgBlockSide = math.random(2) == 1 and 1 or -1
end

-- Called from weapon_melee's drawing code after its own pose, for as long as hgBlockAt is set.
function MC.BlockPose(wep, pos, ang)
	local recoil = RECOIL[wep.hgBlockTier] or RECOIL[1]
	local owner = wep:GetOwner()
	local t = CurTime() - wep.hgBlockAt
	if t < 0 or t > recoil.time or not IsValid(owner) then
		wep.hgBlockAt = nil
		return pos, ang
	end

	-- snaps out in a few hundredths of a second, then settles back
	local frac = t / recoil.time
	local k = math.min(t / 0.035, 1) * (1 - frac) ^ 2
	local shake = math.sin(t * 85) * k * 1.6
	local side = wep.hgBlockSide or 1

	local eye = owner:EyeAngles()
	local fwd, right = eye:Forward(), eye:Right()
	pos = pos - fwd * (recoil.back * k) - eye:Up() * (recoil.down * k) + right * (side * recoil.twist * 0.06 * k)
	ang:RotateAroundAxis(fwd, side * recoil.twist * k + shake)
	ang:RotateAroundAxis(right, recoil.tip * k + shake)
	return pos, ang
end

-- The attacker's weapon is thrown back: the swing runs backwards from where it was stopped.
local function swingBounce(wep)
	if not (IsValid(wep) and wep.HitStopPose) then return end
	hg.MeleeHit.Thrown(wep)
end

local function weaponsReact(tier, blockerWep, attackerWep)
	blockRecoil(blockerWep, tier)

	if tier == MC.TIER.parry then
		swingBounce(attackerWep)
	elseif tier == MC.TIER.clash then
		swingBounce(blockerWep)
		swingBounce(attackerWep)
	elseif tier <= MC.TIER.strong and IsValid(attackerWep) and attackerWep.HitStopPose then
		-- held: the attacker's weapon jars in the hands (a guard that gives way doesn't stop it)
		attackerWep.hgStopAt, attackerWep.hgStopPow = CurTime(), 1.1
	end
end

net.Receive("hg_meleefx", function()
	local pos = net.ReadVector()
	local normal = net.ReadNormal()
	local tier = net.ReadUInt(3)
	local blockerMat = MC.MAT_NAME[net.ReadUInt(3)] or "flesh"
	local attackerMat = MC.MAT_NAME[net.ReadUInt(3)] or "flesh"
	local blockerWep, attackerWep = net.ReadEntity(), net.ReadEntity()
	local stumbles = net.ReadUInt(2)
	local off = stumbles == 1 and blockerWep or stumbles == 2 and attackerWep or nil
	off = IsValid(off) and off:GetOwner()
	-- the body leans back for it (cl_item_hands.lua)
	if IsValid(off) and off:IsPlayer() then off.fracStumble = { at = CurTime(), side = math.random(2) == 1 and 1 or -1 } end

	weaponsReact(tier, blockerWep, attackerWep)
	impactFx(tier, pos, normal, blockerMat, attackerMat)

	util.ScreenShake(pos, 1 + 1.5 * (INTENSITY[tier] or 1), 25, 0.2, 90)
end)

-- ── test commands ───────────────────────────────────────────────────────────────

-- melee_clash_test [weak|strong|parry|clash|broken|smash] [blocker material] [attacker material]
-- plays that block in front of you with your held weapon reacting (only you see and hear it)
concommand.Add("melee_clash_test", function(ply, _, args)
	if not IsValid(ply) or not MC.TIER then return end
	local name = MC.TIER[args[1]] and args[1] or "clash"
	local blockerMat = MC.MAT[args[2]] and args[2] or "metal"
	local attackerMat = MC.MAT[args[3]] and args[3] or blockerMat
	local pos = ply:EyePos() + ply:GetAimVector() * 40

	blockRecoil(ply:GetActiveWeapon(), MC.TIER[name])
	impactFx(MC.TIER[name], pos, -ply:GetAimVector(), blockerMat, attackerMat)
	MC.ImpactSound(name, pos, blockerMat, attackerMat, MC.GetSize(ply:GetActiveWeapon()))
end, function(cmd, args)
	local out = {}
	for _, name in ipairs(MC.TIER_NAME or {}) do
		out[#out + 1] = cmd .. " " .. name .. " metal metal"
		out[#out + 1] = cmd .. " " .. name .. " wood metal"
	end
	return out
end)

-- melee_block_info: what the weapon in your hands can and can't block
concommand.Add("melee_block_info", function(ply)
	if not IsValid(ply) or not MC.ClassSizes then return end
	local wep = ply:GetActiveWeapon()
	if not (IsValid(wep) and wep.ismelee) then print("Hold a melee weapon first.") return end

	local guard = MC.GetSize(wep, true)
	local lists = {{}, {}, {}}
	for class, size in pairs(MC.ClassSizes) do
		local stored = weapons.GetStored(class)
		if stored then
			local diff = size - guard
			table.insert(lists[diff >= 3 and 3 or diff == 2 and 2 or 1], stored.PrintName or class)
		end
	end
	for _, list in ipairs(lists) do table.sort(list) end

	print(string.format("%s: guard size %d (%s), size rule is %s", wep.PrintName or wep:GetClass(), guard, MC.SIZE_NAME[guard] or "?", MC.cvBlockSize:GetBool() and "on" or "off"))
	print("Can block and parry: " .. table.concat(lists[1], ", "))
	print("Guard gets knocked down by: " .. (#lists[2] > 0 and table.concat(lists[2], ", ") or "nothing"))
	print("Guard gets smashed by: " .. (#lists[3] > 0 and table.concat(lists[3], ", ") or "nothing"))
end)
-- ── kick catch: the catcher's hands grab the kicker's foot ─────────────────────
-- Called from hg.MainTPIKFunction (cl_tpik.lua) before the arm IK runs.

local angRH, angLH = Angle(0, 0, 180), Angle(0, 0, 0)

function hg.KickCatchHands(ply, ent, wpn)
	if not IsValid(wpn) then return end
	local kicker = MC.GetHeldLeg(ply)
	if not kicker then return end

	local footBone = kicker:LookupBone("ValveBiped.Bip01_R_Foot")
	local calfBone = kicker:LookupBone("ValveBiped.Bip01_R_Calf")
	if not (footBone and calfBone) then return end

	local foot = kicker:GetBonePosition(footBone)
	local calf = kicker:GetBonePosition(calfBone)
	if not (foot and calf) then return end

	-- grip the leg just above the ankle, one hand on each side
	local along = foot - calf
	local len = along:Length()
	if len < 1 then return end
	along:Mul(1 / len)

	local grip = foot - along * 3
	hg.DragHandsToPos(ply, wpn, grip, true, 4, along, angRH, angLH)
end
