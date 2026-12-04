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

local function sparks(pos, normal, intensity, big)
	local ed = EffectData()
	ed:SetOrigin(pos)
	ed:SetNormal(normal)
	ed:SetMagnitude(math.max(1, math.floor(2 * intensity)))
	ed:SetScale(intensity)
	ed:SetRadius(4 * intensity)
	util.Effect("MetalSpark", ed)
	if intensity >= 1 then util.Effect("Sparks", ed) end
	if big then util.Effect("ManhackSparks", ed) end

	if big then
		local light = DynamicLight(0)
		if light then
			light.pos = pos
			light.r, light.g, light.b = 255, 190, 110
			light.brightness = 2
			light.size = 90 * intensity
			light.decay = 900
			light.dietime = CurTime() + 0.15
		end
	end
end

local function materialFx(mat, pos, normal, intensity, big)
	if mat == "metal" then
		sparks(pos, normal, intensity, big)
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

	materialFx(blockerMat, pos, normal, intensity, big)
	if attackerMat ~= blockerMat and attackerMat ~= "flesh" then
		materialFx(attackerMat, pos, -normal, intensity * 0.8, big)
	end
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
