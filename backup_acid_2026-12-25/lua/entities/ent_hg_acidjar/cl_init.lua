include("shared.lua")

local acidMat = Material("sprites/glow04_noz")

function ENT:Draw()
	if not self:GetNWBool("broken", false) then
		self:DrawModel()
		return
	end

	local pos = self:GetPos()
	local radius = self.AcidRadius or 160
	local t = CurTime()

	render.SetMaterial(acidMat)

	-- main puddle blob
	local pulse = math.sin(t * 2.5) * 6
	render.DrawSprite(pos + vector_up * 2, radius * 1.7 + pulse, radius * 1.7 + pulse, Color(150, 255, 60, 120))

	-- uneven edges so it doesn't look like a perfect circle
	for i = 1, 5 do
		local ang = (i / 5) * math.pi * 2 + t * 0.25
		local off = Vector(math.cos(ang), math.sin(ang), 0) * (radius * 0.55)
		local s = radius * (0.7 + 0.15 * math.sin(t * 1.7 + i))
		render.DrawSprite(pos + off + vector_up * 1.5, s, s, Color(120, 225, 40, 90))
	end
end
