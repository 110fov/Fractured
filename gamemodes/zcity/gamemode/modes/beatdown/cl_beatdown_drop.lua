local MODE = MODE

-- Beatdown, supply drops: a plane is heard, comes over the roofs, and something leaves it.
-- (the crate itself: lua/entities/ent_hg_supplydrop.lua)

local S = MODE.BeatUI or { feed = {}, num = {} }
MODE.BeatUI = S
local clamp, sin, max, min = math.Clamp, math.sin, math.max, math.min
local MDL = "models/fractured/supply_plane.mdl"
local SPEED, SIZE, LONG = 1250, 3.1, 9 -- units a second, how big, seconds it is there
local GLOW = Material("sprites/light_glow02_add")

local planes = S.planes or {}
S.planes = planes

net.Receive("bd_drop", function()
	local pos, z, yaw = net.ReadVector(), net.ReadFloat(), net.ReadFloat()
	S.drops = S.drops or {}
	S.drops[#S.drops + 1] = { pos = pos, at = RealTime() }
	-- it flies above wherever the crate starts, and never lower than the roofs
	local high = max(z + 90, pos.z + 1150)
	planes[#planes + 1] = { pos = Vector(pos.x, pos.y, high), dir = Angle(0, yaw, 0):Forward(), yaw = yaw, born = CurTime(), over = MODE.BD_PLANE or 3.4 }
	sound.Play("fractured/drop/plane.wav", pos + Vector(0, 0, 500), 115, 100, 0.9)
	-- (and not only for whoever stands below it)
	local lp = LocalPlayer()
	if IsValid(lp) then lp:EmitSound("fractured/drop/plane.wav", 0, 100, 0.22, CHAN_STATIC) end
end)

local mdl
hook.Add("PostDrawOpaqueRenderables", "Beatdown_Plane", function(depth, sky)
	if depth or sky or #planes == 0 then return end
	local now = CurTime()
	for i = #planes, 1, -1 do
		local p = planes[i]
		local t = now - p.born
		if t > LONG or t < -1 then table.remove(planes, i)
		else
			if not IsValid(mdl) then
				mdl = ClientsideModel(MDL, RENDERGROUP_OPAQUE)
				if not IsValid(mdl) then return end
				mdl:SetNoDraw(true)
				local m = Matrix()
				m:Scale(Vector(SIZE, SIZE, SIZE))
				mdl:EnableMatrix("RenderMultiply", m)
			end
			local at = p.pos + p.dir * ((t - p.over) * SPEED) + Vector(0, 0, 10 * sin(t * 1.1))
			local roll = 3 * sin(t * 0.8) + 9 * clamp((t - p.over - 0.6) / 2, 0, 1)
			mdl:SetPos(at)
			mdl:SetAngles(Angle(-1.5 + sin(t * 0.9), p.yaw, roll))
			mdl:SetupBones()
			render.SuppressEngineLighting(true)
			render.ResetModelLighting(0.34, 0.36, 0.4)
			render.SetModelLighting(BOX_TOP, 1.1, 1.08, 1)
			render.SetModelLighting(BOX_FRONT, 0.6, 0.6, 0.6)
			render.SetModelLighting(BOX_BOTTOM, 0.2, 0.22, 0.24)
			-- (it comes out of the haze and goes back into it)
			local a = clamp(t / 0.8, 0, 1) * clamp((LONG - t) / 1.4, 0, 1)
			if a < 1 then render.SetBlend(a) end
			mdl:DrawModel()
			render.SetBlend(1)
			render.SuppressEngineLighting(false)
			local ang = mdl:GetAngles()
			local r, u = ang:Right(), ang:Up()
			local f = ang:Forward()
			render.SetMaterial(GLOW)
			render.DrawSprite(at - r * (122 * SIZE) + u * 14 + f * 12, 60, 60, Color(255, 40, 30, 230 * a))
			render.DrawSprite(at + r * (122 * SIZE) + u * 14 + f * 12, 60, 60, Color(40, 255, 90, 230 * a))
			local k = max(0, 1 - (t % 0.9) / 0.12)
			if k > 0 then render.DrawSprite(at + f * (-72 * SIZE) + u * (36 * SIZE), 150 * k, 150 * k, Color(255, 255, 255, 255 * a)) end
		end
	end
end)

-- what was in it: a small warm light on each, so that it is seen in the grass
local loot, look = {}, 0
hook.Add("PostDrawTranslucentRenderables", "Beatdown_Loot", function(depth, sky)
	if depth or sky or not MODE.BDActive() then return end
	local now = RealTime()
	if now > look then
		look = now + 0.4
		loot = {}
		for _, e in ents.Iterator() do if (e:IsWeapon() or e.Base == "armor_base") and e:GetNWBool("bd_loot") and not IsValid(e:GetOwner()) then loot[#loot + 1] = e end end
	end
	if #loot == 0 then return end
	local eye = EyePos()
	render.SetMaterial(GLOW)
	for _, e in ipairs(loot) do
		if IsValid(e) and not IsValid(e:GetOwner()) then
			local at = e:WorldSpaceCenter()
			local far = at:Distance(eye)
			local a = clamp((far - 40) / 60, 0, 1) * clamp((900 - far) / 300, 0, 1)
			if a > 0 then
				local b = 0.8 + 0.2 * sin(now * 4 + e:EntIndex())
				render.DrawSprite(at + Vector(0, 0, 3), 34 * b, 34 * b, Color(255, 214, 140, 120 * a))
				render.DrawSprite(at + Vector(0, 0, 3), 9 * b, 9 * b, Color(255, 244, 214, 200 * a))
			end
		end
	end
end)