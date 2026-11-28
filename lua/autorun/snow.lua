AddCSLuaFile()

local mat_whitelist = {
	["grass"] = true,
	["dirt"] = true,
	["paper"] = true,
	["antlionsand"] = true,
}

if SERVER then
	hook.Add("KeyPress", "snow_pickup", function(ply, key)
		if key == IN_USE then
			if not (hg and hg.ColdMaps and hg.ColdMaps[game.GetMap()]) then return end
			if (ply.SnowPickupCD or 0) > CurTime() then return end
			
			local tr = util.TraceLine({
				start = ply:GetShootPos(),
				endpos = ply:GetShootPos() + ply:GetAimVector() * 100,
				filter = ply
			})

			if tr.Hit then
				local mat = string.lower(util.GetSurfacePropName(tr.SurfaceProps))
				if mat_whitelist[mat] then
					ply:EmitSound("player/footsteps/snow1.wav", 65, math.Rand(90, 110))
					ply:Give("weapon_hg_snowball")
					ply.SnowPickupCD = CurTime() + 1
				end
			end
		end
	end)

	hook.Add("Think", "snow_fire_extinguish", function()
		if (hg.nextSnowFireCheck or 0) > CurTime() then return end
		hg.nextSnowFireCheck = CurTime() + 0.2
	
		if not (hg and hg.ColdMaps and hg.ColdMaps[game.GetMap()]) then return end
	
		for _, ply in ipairs(player.GetAll()) do
			if not ply:Alive() then continue end
	
			local entsToCheck = {ply}
			local rag = ply.GetRagdollEntity and ply:GetRagdollEntity()
			if IsValid(rag) then
				table.insert(entsToCheck, rag)
			end
			if IsValid(ply.FakeRagdoll) and ply.FakeRagdoll ~= rag then
				table.insert(entsToCheck, ply.FakeRagdoll)
			end
	
			for _, ent in ipairs(entsToCheck) do
				if ent.fires and table.Count(ent.fires) > 0 then
					-- Check exposure
					if not util.IsSkyboxVisibleFromPoint(ent:GetPos()) then continue end
					
					local isRolling = false
					-- Check rolling: if it's a ragdoll and moving
					if ent:GetClass() == "prop_ragdoll" then
						local vel = ent:GetVelocity():Length()
						if vel > 50 then
							isRolling = true
						end
					end
					
					for fire, _ in pairs(ent.fires) do
						if IsValid(fire) and fire.SoftExtinguish then
							local extinguishAmount = 0.5 
							if isRolling then
								extinguishAmount = extinguishAmount + 3.0 -- Stronger bonus
							end
							fire:SoftExtinguish(extinguishAmount)
						end
					end
				end
			end
		end
	end)
end

if CLIENT then

local snow_enabled = CreateClientConVar("snowflakes_enabled", "0", false, false)
local emitter = ParticleEmitter(Vector(), false)

// change grass to snow
local spawned = false
hook.Add("InitPostEntity", "snow_initialize", function()
	if not snow_enabled or not snow_enabled:GetBool() then return end
	for k, v in ipairs(game.GetWorld():GetBrushSurfaces()) do
		local mat = string.lower(v:GetMaterial():GetString("$surfaceprop") or "")
		if mat_whitelist[mat] then
			v:GetMaterial():SetTexture("$basetexture", "nature/snowfloor001a")
			v:GetMaterial():SetTexture("$basetexture2", "nature/snowfloor001a")
			v:GetMaterial():SetVector("$color2", Vector(0.6, 0.6, 0.6))	// snow is kinda bright, tone it down a bit.
		end
	end
	Material("infmap/flatgrass"):SetTexture("$basetexture", "nature/snowfloor001a")
	Material("infmap/flatgrass"):SetVector("$color2", Vector(0.75, 0.75, 0.75))
	spawned = true
end)

hook.Add("Think", "snow_spawn", function()
	if !snow_enabled or !snow_enabled:GetBool() then return end
	if !util.IsSkyboxVisibleFromPoint(EyePos()) then return end
	if !spawned then return end

	for i = 1, 10 do
		local startpos = EyePos() + Vector(math.Rand(-3000, 3000), math.Rand(-3000, 3000), math.Rand(1000, 2000))
		local particle = emitter:Add("particle/particle_glow_04", startpos)
		if particle then
			local tr = util.QuickTrace(startpos, Vector(0, 0, -2000)).HitPos
			local dietime = (startpos[3] - tr[3]) * 0.0035	// weird conversion
			particle:SetDieTime(math.min(dietime, 10)) 
		
			particle:SetStartAlpha(255)
			particle:SetEndAlpha(255) 
			particle:SetAirResistance(120)
		
			local flake_size = math.Rand(5, 10)
			particle:SetStartSize(flake_size) 
			particle:SetEndSize(flake_size) 
		
			particle:SetGravity(Vector(0, 0, -600)) 
			particle:SetVelocity(Vector(0, 0, -600))
			particle:SetNextThink(CurTime())
		end
	end
end)

local function calc_fog(mult)
	if not snow_enabled or not snow_enabled:GetBool() then return end
	render.FogStart(0)
	render.FogMaxDensity(1)	// magic numbers that look good
	render.FogColor(240, 240, 240)
	render.FogEnd(20000 * (mult or 1))
	render.FogMode(MATERIAL_FOG_LINEAR)
	return true
end
hook.Add("SetupWorldFog", "!snowfog", calc_fog)
hook.Add("SetupSkyboxFog", "!snowfog", calc_fog)
end
