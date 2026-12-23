-- Melee combat, client part: block / parry / clash particles and the kick-catch hand pose.
-- See sh_melee_combat.lua for how it all works.

-- this file loads before sh_melee_combat.lua (alphabetical), so share the table instead of reading it
hg.MeleeCombat = hg.MeleeCombat or {}
local MC = hg.MeleeCombat

-- how big the effect is per tier: weak, strong, parry, clash
local INTENSITY = {0.5, 1, 1.8, 2.2}

local woodFlecks = {"effects/fleck_wood1", "effects/fleck_wood2"}
local stoneFlecks = {"effects/fleck_cement1", "effects/fleck_cement2"}
local dustMat = "particle/particle_smokegrenade"

local function debris(pos, normal, intensity, flecks, color, dustColor)
	local emitter = ParticleEmitter(pos)
	if not emitter then return end

	for i = 1, math.floor(5 * intensity) + 2 do
		local p = emitter:Add(flecks[math.random(#flecks)], pos)
		if p then
			p:SetVelocity((normal + VectorRand() * 0.7):GetNormalized() * math.Rand(60, 170) * math.min(intensity, 1.5))
			p:SetDieTime(math.Rand(1, 2))
			p:SetStartAlpha(255)
			p:SetEndAlpha(255)
			local size = math.Rand(0.8, 2.2)
			p:SetStartSize(size)
			p:SetEndSize(size)
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-10, 10))
			p:SetGravity(Vector(0, 0, -500))
			p:SetCollide(true)
			p:SetBounce(0.3)
			p:SetColor(color.r, color.g, color.b)
		end
	end

	for i = 1, math.floor(2 * intensity) + 1 do
		local p = emitter:Add(dustMat, pos)
		if p then
			p:SetVelocity((normal + VectorRand() * 0.5):GetNormalized() * math.Rand(15, 40))
			p:SetDieTime(math.Rand(0.6, 1.2))
			p:SetStartAlpha(70)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(2, 4))
			p:SetEndSize(math.Rand(8, 14) * math.min(intensity, 1.5))
			p:SetRoll(math.Rand(0, 360))
			p:SetRollDelta(math.Rand(-1, 1))
			p:SetAirResistance(80)
			p:SetColor(dustColor.r, dustColor.g, dustColor.b)
		end
	end

	emitter:Finish()
end

local woodColor, woodDust = Color(150, 110, 70), Color(140, 115, 90)
local stoneColor, stoneDust = Color(130, 130, 130), Color(150, 150, 150)

-- Fractured: metal-on-metal clash. A shower of hot sparks that streak, fall,
-- bounce and fade, a short flash at the contact point and a warm light. Purely
-- visual. Only used when BOTH weapons are metal.
local hg_melee_sparks = CreateClientConVar("hg_melee_sparks", "1", true, false, "Spark shower when two metal melee weapons meet", 0, 1)
local sparkMat, flareMat = "effects/spark", "effects/yellowflare"
local sparkGrav = Vector(0, 0, -600)

local function metalClash(pos, normal, intensity)
	if not hg_melee_sparks:GetBool() then return end

	-- a small stock glint at the contact point
	local ed = EffectData()
	ed:SetOrigin(pos)
	ed:SetNormal(normal)
	ed:SetMagnitude(1)
	ed:SetScale(1)
	ed:SetRadius(2)
	util.Effect("MetalSpark", ed)

	local emitter = ParticleEmitter(pos)
	if not emitter then return end

	-- sparks fly off sideways across the blades, not only back at the attacker
	local right = normal:Angle():Right()
	for i = 1, math.Clamp(math.floor(10 * intensity), 4, 26) do
		local p = emitter:Add(sparkMat, pos)
		if p then
			local dir = normal * math.Rand(0.2, 0.9) + right * math.Rand(-1, 1) + VectorRand() * 0.45
			dir.z = dir.z + math.Rand(0, 0.5)
			dir:Normalize()
			p:SetVelocity(dir * math.Rand(120, 320) * math.min(0.7 + intensity * 0.3, 1.4))
			p:SetDieTime(math.Rand(0.25, 0.7))
			p:SetStartAlpha(255)
			p:SetEndAlpha(0)
			p:SetStartSize(math.Rand(0.6, 1.2))
			p:SetEndSize(0)
			p:SetStartLength(math.Rand(4, 9))
			p:SetEndLength(1)
			p:SetGravity(sparkGrav)
			p:SetAirResistance(40)
			p:SetCollide(true)
			p:SetBounce(0.35)
			p:SetColor(255, math.random(170, 220), math.random(90, 140))
		end
	end

	-- the flash where the edges meet
	local f = emitter:Add(flareMat, pos)
	if f then
		f:SetDieTime(0.07 + 0.02 * intensity)
		f:SetStartAlpha(220)
		f:SetEndAlpha(0)
		f:SetStartSize(5 + 3 * intensity)
		f:SetEndSize(1)
		f:SetRoll(math.Rand(0, 360))
		f:SetColor(255, 220, 170)
	end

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
	if mat == "metal" then
		-- metal against anything softer (wood, stone, glass) doesn't spark
		return
	elseif mat == "wood" then
		debris(pos, normal, intensity, woodFlecks, woodColor, woodDust)
	elseif mat == "stone" then
		debris(pos, normal, intensity, stoneFlecks, stoneColor, stoneDust)
	elseif mat == "glass" then
		local ed = EffectData()
		ed:SetOrigin(pos)
		ed:SetNormal(normal)
		util.Effect("GlassImpact", ed)
	end
	-- flesh (fists): no particles, the sound carries it
end

net.Receive("hg_meleefx", function()
	local pos = net.ReadVector()
	local normal = net.ReadNormal()
	local tier = net.ReadUInt(3)
	local blockerMat = MC.MAT_NAME[net.ReadUInt(3)] or "flesh"
	local attackerMat = MC.MAT_NAME[net.ReadUInt(3)] or "flesh"

	local intensity = INTENSITY[tier] or 1
	local big = tier >= MC.TIER.parry

	-- blocking with your arms: a weapon hitting flesh doesn't throw sparks or chips
	if blockerMat == "flesh" then return end

	-- Fractured: sparks only when both weapons are metal
	if blockerMat == "metal" and attackerMat == "metal" then
		metalClash(pos, normal, intensity)
		return
	end

	materialFx(blockerMat, pos, normal, intensity, big)
	if attackerMat ~= blockerMat and attackerMat ~= "flesh" then
		materialFx(attackerMat, pos, -normal, intensity * 0.8, big)
	end
end)

-- test: melee_clash_test [weak|strong|parry|clash] - plays the metal clash in front of you (client only)
concommand.Add("melee_clash_test", function(ply, _, args)
	if not IsValid(ply) then return end
	local tier = MC.TIER and MC.TIER[args[1] or "clash"] or 4
	local pos = ply:EyePos() + ply:GetAimVector() * 40
	metalClash(pos, -ply:GetAimVector(), INTENSITY[tier] or 1)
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
