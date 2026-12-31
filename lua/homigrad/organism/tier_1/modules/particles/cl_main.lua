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

-- The general lag watch only fires below 40 fps for five seconds. Time the
-- first few decapitations separately, without wrapping hooks or net receivers.
local watch, captures, nextCapture = nil, 0, 0
function hg.StartHeadshotSample()
	if watch or captures >= 3 or SysTime() < nextCapture then return end
	local cv, lp = GetConVar("zc_lag_watch"), LocalPlayer()
	if not cv or not cv:GetBool() or not IsValid(lp) or not lp:IsSuperAdmin()
		or not system.HasFocus() or gui.IsGameUIVisible() then return end
	local now = SysTime()
	captures, nextCapture = captures + 1, now + 12
	watch = {start = now, frame = FrameNumber(), draw = 0, physics = 0, peak = 0, drops = 0, mist = 0, worst = 0, sim = 0, body = 0}
	local sample = watch
	timer.Simple(2, function()
		if watch ~= sample then return end
		watch = nil
		local span, frames = SysTime() - sample.start, FrameNumber() - sample.frame
		if span <= 0 or span > 3 or frames <= 0 or not cv:GetBool() or not system.HasFocus() or gui.IsGameUIVisible() then return end
		local log = "zc_headshot_profile.txt"
		if (file.Size(log, "DATA") or 0) > 32000 then file.Write(log, "") end
		file.Append(log, string.format("%s  %.2fs  %.1f fps  max drops %d mist %d  particle draw %.3f ms/frame  physics %.3f ms/frame  worst particle pass %.3f ms  worst frame %.2f ms  peak smoothed ABL sim %.3f ms body %.3f ms\n",
			os.date("%Y-%m-%d %H:%M:%S"), span, frames / span, sample.drops, sample.mist,
			sample.draw * 1000 / frames, sample.physics * 1000 / frames, sample.peak * 1000, sample.worst * 1000, sample.sim, sample.body))
	end)
end

hook.Add("PostDrawOpaqueRenderables", "bloodpartciels", function(depth, sky, sky3d)
	-- (this comes several times a frame: once is what is seen)
	if depth or sky or sky3d then return end
	-- (nor in water, mirrors and screens: every drop asks for the light where it is, and they cost as much there)
	if hg.viewAt and isvector(hg.viewAt) and EyePos():DistToSqr(hg.viewAt) > 9 then return end
	local time = CurTime()
	-- Each droplet runs a trace on every physics step. Cap the effective step
	-- rate so a high hg_blood_fps setting cannot turn a blood-heavy fight into
	-- hundreds of traces per frame.
	local fps = math.max(1 / hg_blood_fps:GetInt(), 1 / 20)
	if not bloodparticles_hook then return end
	local animpos = math_min((delay - time) / fps, 1)
	if not bloodparticles_hook[1] then return end
	
	local sample = watch
	if sample then
		sample.drops = math.max(sample.drops, #bloodparticles1)
		sample.mist = math.max(sample.mist, #bloodparticles2)
		sample.worst = math.max(sample.worst, RealFrameTime())
		local timing = ABL and ABL.Timing
		if timing then
			sample.sim = math.max(sample.sim, timing.sim or 0)
			sample.body = math.max(sample.body, timing.body or 0)
		end
	end
	local start = sample and SysTime()
	bloodparticles_hook[1](animpos,fps)
	bloodparticles_hook[3](animpos,fps)
	local drawn = sample and SysTime()

	if delay < time then
		delay = time + fps

		bloodparticles_hook[2](fps)
		bloodparticles_hook[4](fps)
	end
	if sample then
		local finish = SysTime()
		sample.draw = sample.draw + (drawn - start)
		sample.physics = sample.physics + (finish - drawn)
		sample.peak = math.max(sample.peak, finish - start)
	end
end)

hook.Add("PostCleanupMap","remove_decals",function()
	watch = nil
	table.Empty(bloodparticles1)
	table.Empty(bloodparticles2)
end)
