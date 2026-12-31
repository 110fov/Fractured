-- Settings > Performance and Settings > Server performance.
-- The pages themselves are ordinary option lists (cl_settings_menu.lua).

local PRESET = {
	-- lowest, low, medium, high
	abl_quality                 = { 0, 1, 2, 3 },
	abl_pool_envmap             = { 0, 1, 1, 1 },
	hg_stairs_pose              = { 0, 1, 1, 1 },
	abl_max_traces              = { 40, 80, 120, 150 },
	abl_draw_distance           = { 1200, 2000, 2800, 3500 },
	abl_wound_max               = { 4, 8, 12, 14 },
	hg_blood_fps                = { 12, 16, 20, 24 },
	hg_blood_quality            = { 1, 1, 1, 1 },
	hg_mouth_drips              = { 0, 1, 2, 2 },
	hg_weapon_blood             = { 0, 1, 1, 1 },
	hg_blood_draw_distance      = { 400, 700, 1024, 1024 },
	hg_artery_decals            = { 0, 1, 1, 1 },
	hg_perf_pose_reuse          = { 1, 1, 1, 1 },
	hg_perf_shadow_dist         = { 0, 250, 500, 700 },
	hg_shadow_max_exact         = { 0, 4, 10, 16 },
	hg_shadow_fps               = { 15, 24, 40, 0 },
	hg_shadow_weapons           = { 0, 1, 2, 2 },
	hg_shadow_people_dist       = { 600, 1500, 3000, 0 },
	hg_shadow_corpses           = { 0, 1, 1, 1 },
	hg_shadow_things            = { 0, 1, 1, 1 },
	hg_shadow_things_dist       = { 400, 800, 2000, 0 },
	hg_perf_max_corpses         = { 6, 12, 0, 0 },
	hg_tpik_autoscale           = { 1, 1, 1, 1 },
	hg_tpik_distance            = { 300, 500, 800, 1024 },
	hg_anims_draw_distance      = { 400, 700, 1024, 1024 },
	hg_anim_fps                 = { 24, 30, 45, 66 },
	hg_attachment_draw_distance = { 300, 600, 1200, 0 },
	hg_maxsmoketrails           = { 1, 3, 5, 7 },
	hg_burn_decal_max           = { 4, 8, 14, 20 },
	hg_burn_smoke_max           = { 1, 3, 5, 6 },
	hg_dynamic_fabric           = { 0, 0, 1, 1 },
	hg_potatopc                 = { 1, 0, 0, 0 },
	hg_oil_quality              = { 0, 1, 2, 3 },
	hg_boom_fx                  = { 0, 1, 2, 2 },
	r_decals                    = { 200, 500, 1024, 2048 },
	r_shadows                   = { 0, 1, 1, 1 },
	r_WaterDrawReflection       = { 0, 0, 1, 1 },
	r_WaterDrawRefraction       = { 0, 1, 1, 1 },
	r_drawdetailprops           = { 0, 1, 1, 1 },
	r_dynamic                   = { 0, 1, 1, 1 },
	r_3dsky                     = { 0, 1, 1, 1 },
	cl_ejectbrass               = { 0, 1, 1, 1 },
	gmod_mcore_test             = { 1, 1, 1, 1 },
	hg_perf_walls               = { 1, 1, 1, 1 },
	hg_perf_unseen              = { 1, 1, 1, 1 },
	hg_perf_crowd               = { 4, 8, 10, 16 },
	hg_perf_casings             = { 40, 100, 200, 400 },
	hg_perf_casings_dist        = { 300, 500, 700, 1200 },
	hg_perf_loose               = { 1, 1, 1, 1 },
	hg_perf_reflect             = { 1, 1, 1, 1 },
	hg_fps_threads              = { 1, 1, 1, 1 },
	hg_fps_extras               = { 1, 1, 1, 1 },
}

local cvPreset = CreateClientConVar("hg_perf_preset", "0", true, false, "Performance preset last picked: 0 own, 1 lowest, 2 low, 3 medium, 4 high", 0, 4)
cvars.AddChangeCallback("hg_perf_preset", function(_, old, new)
	local n = tonumber(new) or 0
	if n < 1 or new == old then return end
	for name, v in pairs(PRESET) do
		if GetConVar(name) and v[n] then RunConsoleCommand(name, tostring(v[n])) end
	end
end, "hg_perf_preset")

-- The game leaves this off, and with it a third of the frames. Switched on once; whoever
-- turns it off afterwards keeps it off.
hook.Add("InitPostEntity", "hg_mcore_once", function()
	timer.Simple(8, function()
		if cookie.GetString("fractured_mcore") == "1" then return end
		cookie.Set("fractured_mcore", "1")
		RunConsoleCommand("gmod_mcore_test", "1")
	end)
end)

local n = 0
local function Add(group, convar, title, desc, typ, min, max, dec)
	n = n + 1
	hg.settings:Add({ category = "Performance", convar = convar, title = title, desc = desc, type = typ, min = min, max = max, decimals = dec, order = n })
	hg.settings.tbl.Performance[convar].group = group
end

local G = "Start here"
hg.settings:Add({ category = "Performance", convar = "hg_perf_preset", title = "Preset", desc = "Sets everything on this page at once. Change single things afterwards if you like.",
	type = "choice", choices = { { 1, "Lowest" }, { 2, "Low" }, { 3, "Medium" }, { 4, "High" } }, order = 0 })
hg.settings.tbl.Performance.hg_perf_preset.group = G
Add(G, "hg_potatopc", "Potato PC mode", "Strips screen effects for very weak computers.", "bool")
Add(G, "gmod_mcore_test", "Use several processor cores", "Usually a clear gain. Turn it off if the picture flickers.", "bool")
Add(G, "hg_fps_threads", "Spread more work over the cores", "Bones, particles, ropes and models too. Off sets the game's own values again.", "bool")

G = "Out of sight"
Add(G, "hg_perf_walls", "Skip people behind walls", "Bodies the map hides from you are not drawn.", "bool")
Add(G, "hg_perf_unseen", "Rest faces you can't see", "Mouths and eyes only move on people in your picture.", "bool")
Add(G, "hg_perf_crowd", "Crowd limit", "With more people than this in view, the ones further away are posed every second frame. 0 turns it off.", "int", 0, 32)
Add(G, "hg_perf_load_ahead", "Load ahead when joining", "Seconds the loading screen may take for guns, loot and wounds, so they never freeze the game later. 0 is off.", "int", 0, 40)
Add(G, "hg_fps_extras", "Leave out sandbox extras", "Camera blur, frame blending and bone widgets. Nothing in a round uses them.", "bool")

G = "Players"
Add(G, "hg_perf_pose_reuse", "Pose everybody once per frame", "Shadows and water reuse the pose instead of working it out again. Looks the same.", "bool")
Add(G, "hg_tpik_distance", "Hands on weapons up to", "Beyond this, arms use the plain animation. 0 has no limit and is heavy.", "int", 0, 2048)
Add(G, "hg_tpik_autoscale", "Shorten that in a crowd", "The more people you see, the sooner far away arms are simplified.", "bool")
Add(G, "hg_anims_draw_distance", "Extra body movement up to", "Leaning, turning heads and the like. 0 has no limit.", "int", 0, 4096)
Add(G, "hg_anim_fps", "Body movement rate", "How often per second it is worked out.", "int", 15, 120)
Add(G, "hg_attachment_draw_distance", "Weapon attachments up to", "Scopes, lasers and grips on guns. 0 has no limit.", "int", 0, 4096)
Add(G, "hg_walk_pose", "Detailed walking", "Steps while turning, leaning into corners, creeping.", "bool")
Add(G, "hg_stairs_pose", "Stairs and slopes", "Feet stand on the real steps and the whole body works on the way up and down.", "bool")
Add(G, "hg_dynamic_fabric", "Moving clothes", "Cloth that swings with the body.", "bool")

G = "Blood and bodies"
-- (all of it is yours alone: two people with the same numbers here see the same blood)
n = n + 1
hg.settings:Add({ category = "Performance", convar = "hg_blood_quality", title = "Blood detail", type = "choice", min = 1, max = 2, order = n, choices = { { 1, "Normal" }, { 2, "Maximum" } },
	desc = "Maximum: blood runs down bodies and faces, drips, pools and stays. Costs a lot of frames." })
hg.settings.tbl.Performance.hg_blood_quality.group = G
Add(G, "abl_quality", "Blood quality", "The heaviest setting in a big fight. 0 is low, 3 is ultra, 4 is extreme.", "int", 0, 4)
Add(G, "abl_max_traces", "Blood calculations per frame", "How much flying blood is checked against walls and floors.", "int", 10, 400)
Add(G, "abl_max_droplets", "Most blood drops", "0 lets the blood quality decide.", "int", 0, 4000)
Add(G, "abl_pools", "Blood pools", "Off, blood leaves drops and stains on the floor but never gathers in a pool.", "bool")
Add(G, "abl_pool_envmap", "Reflections in blood pools", "Wet blood mirrors the room (cubemaps). Off, it only has a soft shine.", "bool")
Add(G, "abl_max_pools", "Most blood pools", "0 lets the blood quality decide.", "int", 0, 400)
Add(G, "abl_max_ground_stains", "Most stains on the ground", "0 lets the blood quality decide.", "int", 0, 4000)
Add(G, "abl_draw_distance", "Blood up to", "Blood further away than this is not drawn.", "int", 500, 6000)
Add(G, "abl_wound_max", "Detailed wounds per body", "Wounds you can look into.", "int", 0, 30)
Add(G, "hg_blood_fps", "Bleeding rate", "Drops per second out of a wound.", "int", 5, 60)
Add(G, "hg_blood_draw_distance", "Bleeding up to", "Further away people do not visibly drip.", "int", 200, 4096)
Add(G, "hg_artery_decals", "Cut arteries on the skin", "The open cut on necks and limbs.", "bool")
Add(G, "hg_old_blood", "Old blood marks", "The simpler marks the game used to have on walls and floors.", "bool")
Add(G, "hg_blood_sprites", "Blood drops as pictures", "Off, flying blood is drawn as thin trails instead.", "bool")
Add(G, "hg_screen_blood", "Blood on your screen", "Drops on the glass when you are hit up close.", "bool")
Add(G, "hg_screen_blood_intensity", "How much of it", "1 is normal.", "float", 0, 2, 1)
Add(G, "hg_weapon_blood", "Blood on weapons", "Blades and clubs get bloodier the more they are used, and stay that way.", "bool")
Add(G, "hg_puke_effects", "Vomit", "Off, it is only heard.", "bool")
Add(G, "hg_foam_effects", "Foam at the mouth", "Seizures, overdoses and poison.", "bool")
Add(G, "hg_mouth_drips", "Strings hanging from the mouth", "Spit, vomit and blood that hang from the lips. 0 is off, 1 only near you, 2 everywhere.", "int", 0, 2)
Add(G, "hg_perf_max_corpses", "Corpses drawn at once", "Only the nearest ones. 0 draws all of them.", "int", 0, 40)

G = "Fire, smoke and guns"
Add(G, "hg_maxsmoketrails", "Smoke from barrels", "Most smoke trails at the same time.", "int", 0, 20)
Add(G, "hg_boom_fx", "Explosion effects", "Dust, sparks, smoke and the pressure wave of explosions. 0 is off, 1 light, 2 full.", "int", 0, 2)
Add(G, "hg_oil_quality", "Burning oil", "How many flames burning oil shows at once. 0 is few, 3 is many.", "int", 0, 3)
Add(G, "cl_ejectbrass", "Flying cartridges", "Empty cases thrown out by guns.", "bool")
Add(G, "hg_optimise_scopes", "Lighter scopes", "1 lowers detail around you while you scope in, 2 even more.", "int", 0, 2)
Add(G, "hg_burn_decal_max", "Burns per body", "Most burn marks on one person.", "int", 0, 40)
Add(G, "hg_burn_smoke_max", "Smoking bodies", "Most burned bodies that smoke at once.", "int", 0, 20)

G = "Shadows"
Add(G, "r_shadows", "Shadows", "Shadows of people and objects. Off, nothing below matters.", "bool")
Add(G, "hg_perf_shadow_dist", "Exact poses up to", "Swings, aiming and missing limbs show in the shadow. Further away it is the plain walking pose. 40 units are about a metre, 0 is never.", "int", 0, 3000)
Add(G, "hg_shadow_max_exact", "Exact poses at once", "The nearest people come first.", "int", 0, 64)
Add(G, "hg_shadow_fps", "Shadow movement rate", "How often per second the shadows of people move. 0 is as often as the picture, up to 60.", "int", 0, 60)
Add(G, "hg_shadow_weapons", "Weapons in shadows", "0 is none, 1 what somebody holds, 2 what hangs on the back as well.", "int", 0, 2)
Add(G, "hg_shadow_people_dist", "Shadows of people up to", "Further away people have none at all. 0 has no limit.", "int", 0, 6000)
Add(G, "hg_shadow_own", "Your own shadow", "The one you see at your feet.", "bool")
Add(G, "hg_shadow_corpses", "Shadows of corpses", "Bodies on the ground.", "bool")
Add(G, "hg_shadow_things", "Shadows of objects", "Furniture, boxes, weapons on the floor.", "bool")
Add(G, "hg_shadow_things_dist", "Shadows of objects up to", "0 has no limit.", "int", 0, 6000)
Add(G, "hg_shadow_sun", "Shadows follow the sun", "Off, they fall the way the map wants. That comes back after a reconnect.", "bool")
Add(G, "hg_shadow_length", "Shadow reach", "How far away from somebody their shadow can still land: jumping, falling, on a roof, on a wall.", "int", 40, 400)
Add(G, "hg_shadow_dark", "Shadow darkness", "In percent.", "int", 0, 100)

G = "World"
Add(G, "r_WaterDrawReflection", "Reflections on water", "Draws the world a second time wherever there is water.", "bool")
Add(G, "hg_perf_reflect", "Only real reflections", "People are only drawn for the water when it can show them.", "bool")
Add(G, "r_WaterDrawRefraction", "Seeing through water", "Draws what is below the surface again.", "bool")
Add(G, "r_3dsky", "Distant scenery", "Buildings and hills outside the map.", "bool")
Add(G, "r_drawdetailprops", "Grass and small plants", "Little plants on the ground.", "bool")
Add(G, "r_dynamic", "Moving lights", "Light from muzzle flashes, fire and lamps.", "bool")
Add(G, "r_decals", "Marks on walls", "Most bullet holes and blood marks kept.", "int", 50, 4096)
Add(G, "hg_perf_casings", "Casings on the floor", "Casings and magazines kept, the oldest go first. 0 keeps all of them.", "int", 0, 1000)
Add(G, "hg_perf_casings_dist", "Casings seen up to", "40 units are about a metre. 0 is any distance.", "int", 0, 3000)
Add(G, "hg_perf_loose", "Weapons on the floor rest", "One that lies still is not put together again for every picture.", "bool")

---------------------------------------------------------------------------
-- the server's: values come from sh_perf_server.lua, only superadmins see it
---------------------------------------------------------------------------
hg.settingsUI = hg.settingsUI or {}
local UI = hg.settingsUI
UI.CategoryVisible = UI.CategoryVisible or {}
UI.CategoryVisible["Server performance"] = function()
	local lp = LocalPlayer()
	if not IsValid(lp) or not lp:IsSuperAdmin() then return false end
	if hg.PerfServerAsk then hg.PerfServerAsk() end
	return true
end

local function Remote(name, min, max)
	local function Get() return hg.PerfServerValues and hg.PerfServerValues[name] or "0" end
	return {
		GetString = Get,
		GetFloat = function() return tonumber(Get()) or 0 end,
		GetInt = function() return math.floor(tonumber(Get()) or 0) end,
		GetBool = function() return (tonumber(Get()) or 0) ~= 0 end,
		GetMin = function() return min end, GetMax = function() return max end,
		GetHelpText = function() return "" end, GetName = function() return name end,
	}
end

for i, e in ipairs(hg.PerfServer or {}) do
	local name = e[1]
	hg.settings:Add({ category = "Server performance", convar = name, title = e[2], desc = e[3], type = e[4], min = e[5], max = e[6], decimals = e[4] == "float" and 2 or 0, order = i })
	local o = hg.settings.tbl["Server performance"][name]
	o.group, o.cvarObj = e[7], Remote(name, e[5], e[6])
	o.set = function(value)
		value = tostring(value)
		hg.PerfServerValues[name] = value
		timer.Create("hg_perf_set_" .. name, 0.15, 1, function()
			net.Start("hg_perf_server")
			net.WriteString(name)
			net.WriteString(value)
			net.SendToServer()
		end)
	end
end