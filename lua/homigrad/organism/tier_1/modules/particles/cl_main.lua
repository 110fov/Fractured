local fps = 1 / 24
local delay = 0
local math_min = math.min
local CurTime, FrameTime = CurTime, FrameTime
bloodparticles_hook = bloodparticles_hook or {}
local bloodparticles_hook = bloodparticles_hook

local hg_blood_fps = ConVarExists("hg_blood_fps") and GetConVar("hg_blood_fps") or CreateClientConVar("hg_blood_fps", 24, true, nil, "fps to draw blood", 12, 165)

hook.Add("PostDrawOpaqueRenderables", "bloodpartciels", function()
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
