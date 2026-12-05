include("shared.lua")

function ENT:Draw()
	self:DrawModel()
end

-- Brown poop splash: a short-lived tinted smoke burst plus the beer-splash
-- decals placed by the server. The stock smoke sprite is grayscale, so the
-- render color is what makes the cloud brown.
local poopPuffs = {}

local function BuildPuff(pos, normal)
	local puff = {
		pos = pos,
		start = CurTime(),
		drops = {},
	}

	local dirUp = isvector(normal) and normal:GetNormalized() or vector_up
	for i = 1, 9 do
		local dir = (dirUp * math.Rand(0.2, 1.0) + VectorRand() * 0.9):GetNormalized()
		puff.drops[i] = {
			dir = dir,
			dist = math.Rand(0, 18),
			size = math.Rand(5, 12),
			delay = math.Rand(0, 0.08),
			life = math.Rand(0.35, 0.75),
		}
	end

	poopPuffs[#poopPuffs + 1] = puff
end

net.Receive("HG_PoopSplash", function()
	local pos = net.ReadVector()
	local normal = net.ReadVector()
	BuildPuff(pos, normal)
end)

hook.Add("PostDrawTranslucentRenderables", "HG_PoopSplashDraw", function(bDepth, bSkybox)
	if bDepth or bSkybox or #poopPuffs == 0 then return end

	local mat = Material("particle/particle_smokegrenade")
	if mat:IsError() then
		mat = Material("sprites/light_glow02_add_noz")
	end
	if mat:IsError() then return end

	local now = CurTime()
	render.SetMaterial(mat)
	render.SetColorModulation(0.46, 0.29, 0.14)

	for i = #poopPuffs, 1, -1 do
		local puff = poopPuffs[i]
		local age = now - puff.start
		if age >= 1.0 then
			table.remove(poopPuffs, i)
		else
			local fade = 1 - age
			for _, drop in ipairs(puff.drops) do
				local t = math.Clamp((age - drop.delay) / drop.life, 0, 1)
				if t > 0 then
					local p = puff.pos + drop.dir * (drop.dist + t * 16)
					local size = drop.size * (0.7 + t * 1.8)
					local alpha = 210 * fade * (1 - t * 0.65)
					render.DrawSprite(p, size, size, Color(255, 255, 255, alpha))
				end
			end
		end
	end

	render.SetColorModulation(1, 1, 1)
end)
