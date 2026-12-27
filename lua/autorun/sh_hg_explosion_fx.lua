-- Replaces the old stock/Jack explosion particles with the HD effects from the
-- 1800 explosion pack. Assets (particles/materials) live in addons/content.
-- Suppression, damage, sound and shrapnel code paths stay unchanged.

if CLIENT then
	game.AddParticles("particles/of_explosion_hd.pcf")
	game.AddParticles("particles/of_explosion_rtbr.pcf")
	game.AddParticles("particles/of_explosion_jb.pcf")
end

for _, sys in ipairs({
	"of_hd_explosion",
	"of_rtbr_explosion_rpg",
	"of_jb_explosion",
}) do
	PrecacheParticleSystem(sys)
end

if SERVER then
	-- Stop env_explosion drawing the stock fireball/particles; damage, sound
	-- and scorch decals are left alone.
	hook.Add("OnEntityCreated", "hg_explosion_fx_env_flags", function(ent)
		if not IsValid(ent) or ent:GetClass() ~= "env_explosion" then return end
		pcall(function()
			local flags = tonumber(ent:GetKeyValues().spawnflags or 0) or 0
			ent:SetKeyValue("spawnflags", bit.bor(flags, 4, 512))
		end)
	end)

	hook.Add("AcceptInput", "hg_explosion_fx_env_explode", function(ent, input)
		if not IsValid(ent) or ent:GetClass() ~= "env_explosion" then return end
		if string.lower(input or "") ~= "explode" then return end

		local magnitude = 0
		pcall(function()
			magnitude = tonumber(ent:GetKeyValues().iMagnitude or 0) or 0
		end)

		local fx = magnitude >= 150 and "of_rtbr_explosion_rpg" or "of_hd_explosion"
		ParticleEffect(fx, ent:GetPos(), Angle(0, math.random(0, 360), 0))
	end)
end
