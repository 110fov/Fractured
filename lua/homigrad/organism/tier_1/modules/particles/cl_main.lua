local fps = 1 / 24
local delay = 0
local math_min = math.min
local CurTime, FrameTime = CurTime, FrameTime
bloodparticles_hook = bloodparticles_hook or {}
local bloodparticles_hook = bloodparticles_hook

local hg_blood_fps = ConVarExists("hg_blood_fps") and GetConVar("hg_blood_fps") or CreateClientConVar("hg_blood_fps", 24, true, nil, "fps to draw blood", 12, 165)

-- what blood looks like on the ground and on people, and the pieces of them, loaded a little at a
-- time after joining: the first wound of a round stopped the picture while all of it came from the disk
local PIECES = { "models/fractured/waist_top.mdl", "models/fractured/waist_legs.mdl", "models/gleb/zcity/headboom.mdl", "models/noob_dev2323/gib/intestine.mdl", "models/gibs/hgibs.mdl", "models/gibs/hgibs_spine.mdl", "models/gibs/hgibs_scapula.mdl", "models/gibs/hgibs_rib.mdl" }
for i = 1, 5 do PIECES[#PIECES + 1] = "models/fractured/headboom_" .. i .. ".mdl" end
for i = 1, 6 do PIECES[#PIECES + 1] = "models/mosi/fnv/props/gore/gorehead0" .. i .. ".mdl" end
for i = 1, 3 do
	PIECES[#PIECES + 1] = "models/mosi/fnv/props/gore/meatbit0" .. i .. ".mdl"
	PIECES[#PIECES + 1] = "models/mosi/fnv/props/gore/gorearm0" .. i .. ".mdl"
end
for _, n in ipairs({ "gorearm", "goreleg02", "gorelegb02" }) do PIECES[#PIECES + 1] = "models/mosi/fnv/props/gore/" .. n .. ".mdl" end
for _, n in ipairs({ "hand_l", "hand_r", "foot_l", "foot_r" }) do
	for i = 1, 2 do PIECES[#PIECES + 1] = "models/fractured/gib_" .. n .. i .. ".mdl" end
end

local function WarmModels()
	local list = table.Copy(PIECES)
	timer.Create("hg_gib_warm", 0.2, #list, function()
		local mdl = table.remove(list, 1)
		if not file.Exists(mdl, "GAME") then return end
		local e = ClientsideModel(mdl)
		if not IsValid(e) then return end
		e:SetNoDraw(true)
		-- (drawn once, one pixel large)
		hook.Add("PostRenderVGUI", "hg_gib_warm", function()
			hook.Remove("PostRenderVGUI", "hg_gib_warm")
			if not IsValid(e) then return end
			e:SetPos(Vector(60, 0, 0))
			cam.Start3D(vector_origin, angle_zero, 40, 0, 0, 1, 1)
				e:DrawModel()
			cam.End3D()
			SafeRemoveEntityDelayed(e, 0)
		end)
	end)
end
hook.Add("InitPostEntity", "hg_blood_warm", function()
	local list = {}
	for i = 1, 10 do list[#list + 1] = "decals/z_blood" .. i end
	for i = 1, 5 do list[#list + 1] = "zcblood/drops/drop1_" .. i list[#list + 1] = "zcblood/drops/adrop1_" .. i end
	for _, n in ipairs({ "belly_in", "belly_rim", "gut_rope", "limb_cut1", "limb_cut2", "limb_soak", "stump_scalp" }) do list[#list + 1] = "models/fractured/" .. n end
	timer.Create("hg_blood_warm", 0.15, #list, function()
		local mat = Material(table.remove(list, 1))
		if not mat or mat:IsError() then return end
		-- (it is only really there once it has been drawn)
		hook.Add("PostRenderVGUI", "hg_blood_warm", function()
			hook.Remove("PostRenderVGUI", "hg_blood_warm")
			surface.SetMaterial(mat)
			surface.SetDrawColor(255, 255, 255, 1)
			surface.DrawTexturedRect(0, 0, 1, 1)
		end)
		if not list[1] then WarmModels() end
	end)
end)

hook.Add("PostDrawOpaqueRenderables", "bloodpartciels", function(depth, sky, sky3d)
	-- (this comes several times a frame: once is what is seen)
	if depth or sky or sky3d then return end
	local time = CurTime()
	-- Each droplet runs a trace on every physics step. Cap the effective step
	-- rate so a high hg_blood_fps setting cannot turn a blood-heavy fight into
	-- hundreds of traces per frame.
	local fps = math.max(1 / hg_blood_fps:GetInt(), 1 / 20)
	if not bloodparticles_hook then return end
	local animpos = math_min((delay - time) / fps, 1)
	if not bloodparticles_hook[1] then return end
	
	bloodparticles_hook[1](animpos,fps)
	bloodparticles_hook[3](animpos,fps)

	if delay < time then
		delay = time + fps

		bloodparticles_hook[2](fps)
		bloodparticles_hook[4](fps)
	end
end)

hook.Add("PostCleanupMap","remove_decals",function()
	table.Empty(bloodparticles1)
	table.Empty(bloodparticles2)
end)
