-- Enhanced Impact FX - ported into MeleeCity.
-- Assets live in "meleecity fractured content": materials/ and particles/.

game.AddParticles("particles/matin_impact_fx.pcf")

local IMPACT_PARTICLES = {
	"impact_concrete",
	"impact_metal",
	"impact_computer",
	"impact_dirt",
	"impact_wood",
	"impact_glass",
	"impact_water",
}

for _, particle in ipairs(IMPACT_PARTICLES) do
	PrecacheParticleSystem(particle)
end

if SERVER then
	resource.AddFile("particles/matin_impact_fx.pcf")

	hook.Add("EntityFireBullets", "MatinWaterImpact", function(ent, data)
		if not istable(data) then return end

		local oldCallback = data.Callback

		data.Callback = function(attacker, tr, dmg, ...)
			if istable(tr) and isvector(tr.StartPos) and isvector(tr.HitPos) then
				local waterTrace = util.TraceLine({
					start = tr.StartPos,
					endpos = tr.HitPos,
					mask = MASK_WATER,
				})

				if waterTrace.Hit then
					ParticleEffect("impact_water", waterTrace.HitPos, waterTrace.HitNormal:Angle())
				end
			end

			if isfunction(oldCallback) then
				return oldCallback(attacker, tr, dmg, ...)
			end
		end
	end)
end

if CLIENT then
	RunConsoleCommand("cl_new_impact_effects", "1")

	hook.Add("PopulateToolMenu", "MatinImpactSettings", function()
		spawnmenu.AddToolMenuOption("Utilities", "Matin Impact", "Matin_Menu", "Enable Impact", "", "", function(panel)
			panel:CheckBox("Enable Impact Effects?", "cl_new_impact_effects")
		end)
	end)
end
