-- "Server & Client Optimization / FPS boost" built in, with switches (Settings > Performance).
-- What it did wrong is put right: commands this version of the game does not have are left out
-- instead of printing errors, nothing is set again when it is set already, turning it off gives
-- the old values back, and glows (halos) stay, the modes draw their markers with them.
AddCSLuaFile()

local cvExtras = CreateConVar("hg_fps_extras", "1", FCVAR_ARCHIVE, "Leave out sandbox extras nobody uses here (camera blur, frame blending, bone widgets)", 0, 1)

local EXTRAS = {
	{ "PreventScreenClicks", "SuperDOFPreventClicks" },
	{ "PostRender", "RenderFrameBlend" },
	{ "PreRender", "PreRenderFrameBlend" },
	{ "Think", "DOFThink" },
	{ "RenderScreenspaceEffects", "RenderBokeh" },
	{ "NeedsDepthPass", "NeedsDepthPass_Bokeh" },
	{ "PostDrawEffects", "RenderWidgets" },
	{ "PlayerTick", "TickWidgets" },
}
local kept = {}
local function Extras()
	local out = cvExtras:GetBool()
	for i, h in ipairs(EXTRAS) do
		local now = (hook.GetTable()[h[1]] or {})[h[2]]
		if out and now then
			kept[i] = now
			hook.Remove(h[1], h[2])
		elseif not out and not now and kept[i] then
			hook.Add(h[1], h[2], kept[i])
		end
	end
end
hook.Add("PreGamemodeLoaded", "fractured_fps_extras", Extras)
hook.Add("InitPostEntity", "fractured_fps_extras", Extras)
cvars.AddChangeCallback("hg_fps_extras", function() timer.Simple(0, Extras) end, "fractured_fps")

if SERVER then return end

local cvThreads = CreateClientConVar("hg_fps_threads", "1", true, false, "Spread the drawing over the processor's cores", 0, 1)
local THREADS = {
	gmod_mcore_test = 1, mat_queue_mode = 2, cl_threaded_bone_setup = 1, cl_threaded_client_leaf_system = 1,
	r_threaded_client_shadow_manager = 1, r_threaded_particles = 1, r_threaded_renderables = 1,
	r_queued_ropes = 1, studio_queue_mode = 1, r_queued_props = 1, r_occludermincount = 1,
}
local function Threads()
	local on = cvThreads:GetBool()
	for name, want in pairs(THREADS) do
		local cv = GetConVar(name)
		if cv then
			local v = on and tostring(want) or cv:GetDefault()
			if cv:GetFloat() ~= tonumber(v) then RunConsoleCommand(name, v) end
		end
	end
end
hook.Add("InitPostEntity", "fractured_fps_threads", function()
	timer.Simple(3, function() if cvThreads:GetBool() then Threads() end end)
end)
cvars.AddChangeCallback("hg_fps_threads", function() timer.Simple(0, Threads) end, "fractured_fps")