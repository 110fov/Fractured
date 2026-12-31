-- Configuration: convars, bleeding profiles, surface categories, LOD tiers, physical constants.
-- Units: 1 game unit = 1 inch (2.54 cm). Blood volume is tracked in millilitres (ml).
-- Fractured: only cuts, 3D wounds and bruises are on. Drops, pools and streaks stay off, Fractured's own blood is untouched.

local C = {}
ABL.Config = C

------------------------------------------------------------------------------------------
-- Convars
------------------------------------------------------------------------------------------
local SVFLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED)

C.sv = {
	enabled      = CreateConVar("abl_enabled", "1", SVFLAGS, "AdvancedBlood master switch (server authoritative).", 0, 1),
	volume       = CreateConVar("abl_volume_scale", "1", SVFLAGS, "Visual blood volume multiplier (1 = matches Z-City bleed rates).", 0.1, 4),
	drying       = CreateConVar("abl_drying_scale", "1", SVFLAGS, "Drying time multiplier (2 = blood stays wet twice as long).", 0.1, 10),
	envTemp      = CreateConVar("abl_env_temperature", "20", SVFLAGS, "Air temperature in C for the drying and setting of ground pools (20 = neutral; warmer dries and sets faster).", -20, 50),
	envHumid     = CreateConVar("abl_env_humidity", "50", SVFLAGS, "Relative humidity in % for the drying of ground pools (50 = neutral; damp air dries slower).", 0, 100),
	netHits      = CreateConVar("abl_net_hits", "1", SVFLAGS, "Send compact wound-impact events to clients.", 0, 1),
	netCollide   = CreateConVar("abl_net_collisions", "0", SVFLAGS, "Send bloody ragdoll collision events to clients.", 0, 1),
	netReplay    = CreateConVar("abl_net_wound_replay", "1", SVFLAGS, "Keep the wounds a character carries on the server and tell them to clients that were not there when they were made.", 0, 1),
	persist      = CreateConVar("abl_persist", "0", SVFLAGS, "Track coarse pools on the server so late joiners see existing blood.", 0, 1),
	hitDecals    = CreateConVar("abl_zcity_hitdecals", "1", SVFLAGS, "Z-City's server-made blood decals and blood puffs.", 0, 1),
	dev          = CreateConVar("abl_dev", "0", SVFLAGS, "Enable admin developer commands (abl_dev_*).", 0, 1),
}

if CLIENT then
	C.cl = {
		enabled     = CreateClientConVar("abl_cl_enabled", "1", true, false, "Client-side AdvancedBlood simulation/rendering.", 0, 1),
		quality     = CreateClientConVar("abl_quality", "3", true, false, "0 = low, 1 = medium, 2 = high, 3 = ultra, 4 = extreme.", 0, 4),
		wound3d     = CreateClientConVar("abl_wound_3d", "1", true, false, "1 = a wound has a recess behind its opening (real depth, seen through the opening); 0 = the painted opening alone.", 0, 1),
		woundMarks  = CreateClientConVar("abl_wound_marks", "1", true, false, "1 = wounds are drawn on bodies (openings, bruises, the blood round them); 0 = none are drawn.", 0, 1),
		woundMax    = CreateClientConVar("abl_wound_max", "14", true, false, "Wound marks kept for one character at the most; the oldest go first.", 2, 40),
		woundLife   = CreateClientConVar("abl_wound_life", "0", true, false, "Seconds a wound mark is kept on a body; then it fades and goes. 0 = as long as the body is there.", 0, 3600),
		woundDist   = CreateClientConVar("abl_wound_dist", "1100", true, false, "Units: further away than this a character's wounds are not drawn.", 100, 4000),
		wound3dDist = CreateClientConVar("abl_wound_3d_dist", "520", true, false, "Units: further away than this a wound is its painted opening alone (no recess).", 50, 2000),
		woundForm   = CreateClientConVar("abl_wound_form", "1", true, false, "1 = a wound is one piece of lit geometry on the body.", 0, 1),
		woundIntensity = CreateClientConVar("abl_wound_intensity", "1.4", true, false, "How strongly bruises and the blood round a wound are drawn (0.4 faint .. 1.6 strong).", 0.4, 1.6),
		woundDebug  = CreateClientConVar("abl_wound_debug", "0", false, false, "Debug wound placement.", 0, 1),
		budget      = CreateClientConVar("abl_budget_ms", "2.5", true, false, "Target CPU milliseconds per frame for the blood simulation.", 0.3, 20),
		simHz       = CreateClientConVar("abl_sim_hz", "165", true, false, "Target update rate (Hz) of high-priority blood.", 30, 240),
		maxDrops    = CreateClientConVar("abl_max_droplets", "0", true, false, "Hard cap: simulated droplets.", 0, 4000),
		maxBlobs    = CreateClientConVar("abl_max_blobs", "0", true, false, "Hard cap: body-surface blobs.", 0, 1000),
		maxSegs     = CreateClientConVar("abl_max_body_segments", "0", true, false, "Hard cap: body-surface streak segments.", 0, 20000),
		maxPools    = CreateClientConVar("abl_max_pools", "0", true, false, "Hard cap: pools of all characters together.", 0, 400),
		poolsPerBody = CreateClientConVar("abl_max_pools_per_body", "0", true, false, "Hard cap: pools kept for one bleeding character.", 0, 64),
		pools       = CreateClientConVar("abl_pools", "1", true, false, "Blood gathers in pools on the floor. 0 = drops and stains only.", 0, 1),
		poolMaxSize = CreateClientConVar("abl_pool_max_size", "48", true, false, "Units: a pool grows no wider than about this.", 0, 220),
		poolMinSize = CreateClientConVar("abl_pool_min_size", "0", true, false, "Units: drops form a pool only once they bring enough blood.", 0, 12),
		bodyCatch   = CreateClientConVar("abl_body_catch", "0", true, false, "Blood that lands on another character runs down that body.", 0, 1),
		maxRunoff   = CreateClientConVar("abl_max_runoff", "0", true, false, "Hard cap: world runoff rivulets.", 0, 600),
		maxOverlays = CreateClientConVar("abl_max_overlays", "0", true, false, "Hard cap: wet-stain overlays.", 0, 4000),
		maxParts    = CreateClientConVar("abl_max_particles", "0", true, false, "Hard cap: cheap GMod particles.", 0, 3000),
		maxTraces   = CreateClientConVar("abl_max_traces", "150", true, false, "Hard cap: collision traces per frame.", 10, 2000),
		maxGround   = CreateClientConVar("abl_max_ground_stains", "0", true, false, "Hard cap: blood stains from droplets landing on the ground.", 0, 4000),
		maxGroundBody = CreateClientConVar("abl_max_ground_stains_per_body", "0", true, false, "Hard cap: ground and wall stains kept of one character's blood.", 0, 4000),
		maxBodyDecals = CreateClientConVar("abl_max_body_decals", "0", true, false, "Hard cap: blood decals kept on one character's model.", 0, 40),
		decalRate   = CreateClientConVar("abl_decals_per_sec", "60", true, false, "Hard cap: engine decals placed per second.", 1, 1000),
		drawDist    = CreateClientConVar("abl_draw_distance", "3500", true, false, "Blood effects beyond this distance are skipped.", 256, 20000),
		sounds      = CreateClientConVar("abl_sounds", "0", true, false, "Drip / splash sounds.", 0, 1),
		takeover    = CreateClientConVar("abl_zcity_takeover", "0", true, false, "In Z-City: AdvancedBlood is the only blood on screen (1) or Z-City's own blood runs next to it (0).", 0, 1),
		fleshDecals = CreateClientConVar("abl_engine_hit_decals", "1", true, false, "Keep engine red splat decal (1) or clear it (0).", 0, 1),
		stainScale  = CreateClientConVar("abl_stain_scale", "1", true, false, "Stain size multiplier.", 0.25, 4),
		dropScale   = CreateClientConVar("abl_drop_size", "1", true, false, "Size of airborne drops.", 0.5, 3),
		debug       = CreateClientConVar("abl_debug", "0", false, false, "Debug overlay bitmask.", 0, 65535),
		debugHud    = CreateClientConVar("abl_debug_hud", "0", false, false, "Show the statistics HUD.", 0, 1),
		v19         = CreateClientConVar("abl_liquid_v19", "0", true, false, "Smooth wet liquid of phase 19.", 0, 1),
		p20         = CreateClientConVar("abl_liquid_p20", "0", true, false, "Blood on bodies as liquid of phase 20.", 0, 1),
	}
end

------------------------------------------------------------------------------------------
-- Physical constants (game-scaled)
------------------------------------------------------------------------------------------
C.ML_PER_CU = 16.387
C.MM_PER_UNIT = 25.4
C.DEFAULT_GRAVITY = 600

C.ZCity = {
	decals = { "^Normal%.Blood", "^Arterial%.Blood", "^Water%.Blood$" },
	engineDecals = { "^Blood$", "^Impact%.Flesh$" },
	effects = { BloodImpact = true, bloodspray = true },
	nearBody = 110,
	stumpSize = 10,
	burstVol = { 0.1, 0.35 },
}

C.Colors = {
	fresh   = { 100, 7, 12 },
	wet     = { 88, 6, 11 },
	aging   = { 66, 11, 11 },
	dried   = { 46, 16, 13 },
	body    = { 80, 6, 9 },
	decal   = { 255, 248, 248 },
}

C.Filter = {
	fresh = { 1.0, 0.72, 0.93 },
	aging = { 0.8, 0.86, 0.9 },
	dried = { 0.47, 1.0, 0.86 },
}
C.ToneRange = { 0.86, 1.08 }

C.VENOUS_K = 0.28
C.ARTERIAL_K = 0.0563
C.POSTMORTEM_OOZE = 0.18
C.POSTMORTEM_DECAY = 90

------------------------------------------------------------------------------------------
-- Bleeding profiles
------------------------------------------------------------------------------------------
C.Profiles = {
	minor = {
		name = "MINOR", seep = 1.0, gush = 0.0, jet = 0.0,
		beat = 0.05, noiseSigma = 0.45, noiseTau = 5.0,
		spurtRate = 0.0, spurtSpeed = 0, beadMax = 0.22, spreadCap = 0.35,
		clot = { level = 0.08, shut = { 2.5, 7 }, open = { 2, 6 } },
	},
	moderate = {
		name = "MODERATE", seep = 1.0, gush = 0.0, jet = 0.0,
		beat = 0.10, noiseSigma = 0.35, noiseTau = 4.0,
		spurtRate = 0.03, spurtSpeed = 28, beadMax = 0.3, spreadCap = 0.6,
		clot = { level = 0.4, shut = { 1.5, 4 }, open = { 4, 11 } },
	},
	severe = {
		name = "SEVERE", seep = 0.88, gush = 0.12, jet = 0.0, gushSpeed = 22,
		beat = 0.18, noiseSigma = 0.3, noiseTau = 3.0,
		spurtRate = 0.08, spurtSpeed = 40, beadMax = 0.4, spreadCap = 1.0,
	},
	high = {
		name = "HIGH-OUTPUT", seep = 0.6, gush = 0.4, jet = 0.0, gushSpeed = 38,
		beat = 0.25, noiseSigma = 0.25, noiseTau = 2.5,
		spurtRate = 0.15, spurtSpeed = 55, beadMax = 0.5, spreadCap = 1.6,
	},
	pulsed = {
		name = "PULSED", seep = 0.18, gush = 0.0, jet = 0.82, jetSpeed = 120,
		beat = 0.65, noiseSigma = 0.2, noiseTau = 2.0,
		spurtRate = 0.0, spurtSpeed = 0, beadMax = 0.5, spreadCap = 1.2,
	},
}
C.ProfileRate = { minor = 1.0, moderate = 4.0, severe = 10.0 }
C.FRESH_WOUND_TIME = 3.0

C.HYDRO_VENOUS = 0.012
C.HYDRO_ARTERIAL = 0.003
C.HYDRO_MIN, C.HYDRO_MAX = 0.4, 1.6
C.HEART_BONE = "ValveBiped.Bip01_Spine2"
C.MOVE_PUMP = 1 / 400
C.MOVE_PUMP_MAX = 0.3

------------------------------------------------------------------------------------------
-- Surface categories
------------------------------------------------------------------------------------------
C.Surfaces = {
	default  = { adhesion = 1.0, spread = 1.0,  absorb = 0.2,  splash = 1.0,  runoff = 0.9,  film = 0.09, dry = 1.0, alpha = 0.95, tint = { 1, 1, 1 } },
	concrete = { adhesion = 1.1, spread = 1.0,  absorb = 0.25, splash = 1.0,  runoff = 0.8,  film = 0.085, dry = 1.1, alpha = 0.93, tint = { 1, 0.95, 0.95 } },
	metal    = { adhesion = 0.6, spread = 1.1,  absorb = 0.0,  splash = 1.25, runoff = 1.3,  film = 0.12, dry = 0.8, alpha = 1.0,  tint = { 1, 1, 1 } },
	wood     = { adhesion = 1.0, spread = 1.0,  absorb = 0.35, splash = 0.9,  runoff = 0.75, film = 0.09, dry = 1.1, alpha = 0.92, tint = { 0.95, 0.95, 0.95 } },
	glass    = { adhesion = 0.45, spread = 1.15, absorb = 0.0, splash = 1.35, runoff = 1.5,  film = 0.13, dry = 0.75, alpha = 0.9, tint = { 1.05, 1, 1 } },
	tile     = { adhesion = 0.55, spread = 1.1, absorb = 0.03, splash = 1.3,  runoff = 1.35, film = 0.12, dry = 0.8, alpha = 0.97, tint = { 1, 1, 1 } },
	stone    = { adhesion = 1.0, spread = 0.95, absorb = 0.2,  splash = 1.0,  runoff = 0.85, film = 0.1,  dry = 1.0, alpha = 0.93, tint = { 0.95, 0.95, 0.95 } },
	plastic  = { adhesion = 0.6, spread = 1.05, absorb = 0.0,  splash = 1.2,  runoff = 1.3,  film = 0.12, dry = 0.85, alpha = 0.97, tint = { 1, 1, 1 } },
	dirt     = { adhesion = 1.7, spread = 0.8,  absorb = 0.7,  splash = 0.6,  runoff = 0.25, film = 0.2,  dry = 1.4, alpha = 0.8,  tint = { 0.7, 0.8, 0.8 }, soak = true },
	grass    = { adhesion = 1.7, spread = 0.75, absorb = 0.65, splash = 0.5,  runoff = 0.2,  film = 0.22, dry = 1.2, alpha = 0.7,  tint = { 0.8, 0.9, 0.9 }, soak = true },
	fabric   = { adhesion = 2.2, spread = 1.35, absorb = 0.92, splash = 0.35, runoff = 0.05, film = 0.3,  dry = 0.7, alpha = 0.85, tint = { 0.85, 0.9, 0.9 }, soak = true },
	flesh    = { adhesion = 1.2, spread = 1.0,  absorb = 0.1,  splash = 0.8,  runoff = 0.9,  film = 0.1,  dry = 1.0, alpha = 0.95, tint = { 1, 1, 1 } },
	snow     = { adhesion = 1.5, spread = 1.2,  absorb = 0.8,  splash = 0.4,  runoff = 0.15, film = 0.25, dry = 0.3, alpha = 0.9,  tint = { 1.2, 1.1, 1.1 }, soak = true },
}

C.SurfaceNames = {
	concrete = "concrete", concrete_block = "concrete", plaster = "concrete", brick = "stone",
	rock = "stone", boulder = "stone", gravel = "dirt", porcelain = "tile", tile = "tile", ceramic = "tile",
	metal = "metal", metalpanel = "metal", metalgrate = "metal", metalvent = "metal", chainlink = "metal",
	metal_box = "metal", solidmetal = "metal", metal_barrel = "metal", floating_metal_barrel = "metal",
	metalvehicle = "metal", canister = "metal", paintcan = "metal", popcan = "metal", weapon = "metal",
	combine_metal = "metal", roller = "metal", slipperymetal = "metal", ladder = "metal", computer = "plastic",
	wood = "wood", wood_crate = "wood", wood_plank = "wood", wood_panel = "wood", wood_solid = "wood",
	wood_furniture = "wood", wood_box = "wood", wood_lowdensity = "wood",
	glass = "glass", glassbottle = "glass", combine_glass = "glass",
	dirt = "dirt", mud = "dirt", sand = "dirt", slipperyslime = "dirt", quicksand = "dirt", antlionsand = "dirt",
	grass = "grass", foliage = "grass",
	carpet = "fabric", cloth = "fabric", paper = "fabric", cardboard = "fabric", papercup = "fabric", mattress = "fabric",
	rubber = "plastic", rubbertire = "plastic", plastic = "plastic", plastic_box = "plastic", plastic_barrel = "plastic",
	flesh = "flesh", alienflesh = "flesh", bloodyflesh = "flesh", armorflesh = "flesh", zombieflesh = "flesh",
	snow = "snow", ice = "glass",
}

C.MatTypes = {
	[MAT_CONCRETE or 67] = "concrete", [MAT_METAL or 77] = "metal", [MAT_WOOD or 87] = "wood",
	[MAT_GLASS or 89] = "glass", [MAT_TILE or 84] = "tile", [MAT_DIRT or 68] = "dirt",
	[MAT_GRASS or 85] = "grass", [MAT_SAND or 78] = "dirt", [MAT_PLASTIC or 76] = "plastic",
	[MAT_FLESH or 70] = "flesh", [MAT_SNOW or 74] = "snow", [MAT_VENT or 86] = "metal",
	[MAT_GRATE or 71] = "metal", [MAT_COMPUTER or 80] = "plastic", [MAT_FOLIAGE or 79] = "grass",
	[MAT_SLOSH or 83] = "dirt",
}

------------------------------------------------------------------------------------------
-- LOD tiers
------------------------------------------------------------------------------------------
C.LOD_OFF, C.LOD_VERYFAR, C.LOD_LOW, C.LOD_MEDIUM, C.LOD_HIGH, C.LOD_ULTRA = 0, 1, 2, 3, 4, 5
C.LODNames = { [0] = "OFF", "VERYFAR", "LOW", "MEDIUM", "HIGH", "ULTRA" }
C.LODTiers = {
	[5] = { dist = 420,  bodyflow = false, hz = 165, flowHz = 0, runoffHz = 0, drops = 0, secondary = 0.0, satellites = 0.0, particlesOnly = false },
	[4] = { dist = 950,  bodyflow = false, hz = 82,  flowHz = 0, runoffHz = 0, drops = 0, secondary = 0.0, satellites = 0.0, particlesOnly = false },
	[3] = { dist = 1700, bodyflow = false, hz = 41,  flowHz = 0, runoffHz = 0, drops = 0, secondary = 0.0, satellites = 0.0, particlesOnly = false },
	[2] = { dist = 3000, bodyflow = false, hz = 20,  flowHz = 0, runoffHz = 0, drops = 0, secondary = 0.0, satellites = 0.0, particlesOnly = true },
	[1] = { dist = 6000, bodyflow = false, hz = 12,  flowHz = 0, runoffHz = 0, drops = 0, secondary = 0.0, satellites = 0.0, particlesOnly = true },
}
C.QualityScale = { [0] = 0.4, 0.6, 0.8, 1.0, 1.4 }

------------------------------------------------------------------------------------------
-- Simulation tuning
------------------------------------------------------------------------------------------
C.MAX_STEPS = 8
C.MAX_TICK = 1 / 30
C.MAX_FRAME = 0.25
C.MESH_KEEP = 24
C.MESH_IDLE = 60
C.DROP_TRACE_HZ = 66
C.DROP_LOOK_MAX = 0.12
C.DROP_BODY_HZ = 40
C.DROP_STRETCH = 0
C.JET_HZ = 90
C.StreamBreak = { k = 0.052, min = 0.04, max = 0.3 }

C.Body = {
	adhesion      = 0.15,
	wetAdhesion   = 0.35,
	speed         = 3.2,
	filmLoss      = 0.006,
	wetFilmLoss   = 0.35,
	minVol        = 0.006,
	pendant       = 0.045,
	edgePendant   = 0.03,
	inertia       = 0.55,
	flingAccel    = 5200,
	trailSpacing  = 0.8,
	trailPoints   = 22,
	offset        = 0.22,
	maxPerSource  = 0,
	nearDist      = 520,
	glossDist     = 240,
	domeDist      = 90,
	settleTime    = 6,
	stainOffset   = 0.07,
	holdMax       = 1.6,
	spreadCap     = 0.45,
	film          = 0.035,
	soak          = 0.02,
	bridge        = 0.7,
	contact       = 2.2,
}

C.Flow = {
	aspect     = 8,
	hMax       = 0.045,
	wCap       = 0.3,
	hBead      = 0.12,
	wSheet     = 1.0,
	kFlow      = 21900,
	maxSpeed   = 10,
	level      = 1.0,
	capillary  = 1.5,
	subHz      = 60,
	maxSub     = 8,
	farHz      = 12,
	stepShare  = 0.36,
	stepWait   = 0.25,
	nodeCost   = 1.3,
	nodePx     = 4,
	coarseMax  = 4,
	spacing    = 0.35,
	minSpacing = 0.2,
	minCell    = 0.2,
	maxNodes   = 0,
	maxNodesSrc = 0,
	cutFlow    = 0.3,
	cutLen     = 0.22,
	cutGrow    = 0.25,
	woundSoak  = 0.5,
	woundSoakSev = 1.0,
	woundSoakShare = 0.25,
	rootHold   = 0.002,
	rootRate   = 40,
	headFull   = 0.14,
	headShed   = 0.6,
	shedMax    = 0.03,
	trailVol   = 0.0016,
	gapDraw    = 0.6,
	spillSpeed = 1.2,
	meanderLen = 1.6,
	meanderAmp = 0.26,
	respawn    = 0.02,
	mergeDist  = 0.17,
	mergeMax   = 0.5,
	mergeWorld = 0.6,
	worldChans = 0,
	worldShare = 0,
	landDist   = 1.0,
	landChans  = 0,
	landFar    = 2.5,
	maxChans   = 0,
	checkEvery = 0.08,
	branchVol  = 0.02,
	branchCos  = 0.4,
	branchSpeed = 3.0,
	branchBend = 0.03,
	branchShare = 0.35,
	branchChance = 0.2,
	branchRate = 10,
	branchMax  = 0,
	branchEvery = 5,
	branchFree = 1.2,
	clotTime   = 60,
	clotVisc   = 30,
	shearTau   = 0.25,
	tempK      = 0.02,
	warmSkin   = 4,
	warmCloth  = 10,
	coolTau    = 3,
	narrowTau  = 2.5,
	widenTau   = 0.12,
	thinH      = 0.0025,
	thinTau    = 4,
	absorb     = 0.006,
	soakCap    = 0.06,
	soakDepth  = 0.02,
	filmDry    = 35,
	wetTime    = 45,
	stainDry   = 90,
	widthGain  = 2.2,
	widthWide  = 1.15,
	widthRef   = 0.06,
	minWidth   = 0.0012,
	lutRef     = 0.03,
	stainRef   = 0.006,
	stainMax   = 0.0055,
	bodyK      = 0.75,
	stainBody  = 0.45,
	stainRow   = 0.55,
	sheenK     = 3.0,
	specK      = 0.5,
	skyK       = 0.1,
	clothDull  = 0.4,
	ragSkin    = 0.07,
	ragCloth   = 0.22,
	specSlope  = 1.0,
	headGain   = 1.0,
	headShow   = 0.25,
	trackK     = 0.75,
	bakeDist   = 0,
	lineDist   = 0,
	haloDist   = 0,
	viewSpeed  = 8,
	viewMass   = 0.02,
}

C.Film = {
	cell        = 0.3,
	canvas      = 256,
	border      = 2,
	trim        = 0.03,
	overlapDist = 2.5,
	minUsable   = 0.6,
	minBody     = 0.5,
	inside      = { "mouth" },
	seam        = 1.3,
	bridge      = 2.2,
	step        = 0.05,
	maxSteps    = 2,
	lim         = 0.4,
	limRun      = 0.8,
	downFirst   = 1,
	sweep       = 1,
	visc        = 1.3,
	filmSkin    = 0.022,
	filmCloth   = 0.03,
	pinAmp      = 3,
	pinScale    = 2.4,
	level       = 3,
	filmMax     = 0.085,
	slope       = 1.5,
	res         = 0.15,
	memory      = 0.25,
	tension     = 0.45,
	hold        = 0.07,
	holdUp      = 1.0,
	holdDown    = 0.028,
	shedRate    = 0.4,
	dropVol     = 0.045,
	dropWait    = 1.5,
	dropLeast   = 0.3,
	gapDrip     = 0.5,
	dropRate    = 0,
	dropBigMax  = 6,
	idleSteps   = 10,
	source      = 0.03,
	openMin     = 0.05,
	openMax     = 0.75,
	reliefCloth = 0.6,
	reliefSkin  = 0.15,
	reliefScale = 2.6,
	reliefTall  = 0.35,
	reliefLevel = 0.75,
	reliefFine  = 0.3,
	round       = 0.75,
	roundMax    = 0.35,
	grain       = 0.008,
	soakDepth   = 0.012,
	soakTau     = 0.8,
	soakUneven  = 0.25,
	wickFrom    = 0.3,
	wickRate    = 0.10,
	wickDown    = 0.8,
	wickUneven  = 0.9,
	wickPatch   = 3.2,
	wickReach   = 2.2,
	wickReachSkin = 1.2,
	wickGrow    = 1.0,
	wickGrowTau = 15,
	wickGrowMax = 3.2,
	wickWet     = 60,
	wickUp      = 1.5,
	hemReach    = 3,
	edgeHold    = 0.045,
	skinSoak    = 0.12,
	wickSkin    = 0.3,
	wickFromSkin = 0.6,
	dryRate     = 0.0001,
	dryEdge     = 0.5,
	wetTime     = 45,
	maxCells    = 0,
	stepShare   = 0.4,
	showMin     = 0.0012,
	openCover   = 2.6,
	coverSoak   = 0.5,
	edgeNoise   = 0.10,
	deepRef     = 0.03,
	palette = {
		wetThin = { 112, 14, 16 },
		wetBody = { 92, 10, 12 },
		wetDeep = { 70, 7, 8 },
		wetDeepOld = { 60, 6, 7 },
		dryThin = { 80, 26, 19 },
		dryBody = { 64, 18, 13 },
		dryDeep = { 42, 11, 9 },
	},
	mottle      = 0.16,
	grainTone   = 0.05,
	wetRef      = 0.006,
	soakShine   = 0.05,
	dryShine    = 0.03,
	phongExp    = 130,
	phongBoost  = 1.3,
	flatShine   = 0.04,
	shineSlope  = 0.35,
	relief      = 8,
	reliefMax   = 0.5,
	glint       = 0.10,
	ease        = 0.3,
	smooth      = 1,
	smoothOff   = 0,
	paintEvery  = 0.12,
	paintNear   = 0.066,
	paintNearDist = 150,
	paintWork   = 30,
	paintCalm   = 0.3,
	paintTexels = 240,
	paintSteps  = 20,
	paintTurns  = 6,
	paintBusy   = 250,
	paintSkip   = 1,
	idleFree    = 4,
	idleSpare   = 6,
	idleLong    = 120,
	glossDist   = 0,
	drawDist    = 0,
	material    = 1,
	topLo       = 0.0015,
	topHi       = 0.004,
	liqThin     = 0.75,
	liqFull     = 1.25,
	liqDeep     = 0.03,
	rim         = 0.5,
	liquidTint  = 1.0,
	bead        = 0.8,
	beadMax     = 1.2,
	beadDeep    = 0.012,
	reliefLiquid = 4,
	clothShowWas = 0.2,
	deepTint    = 1.0,
	deepPass    = 1,
	clothShow   = 0.6,
	soakDeep    = 1.0,
	deepLiquid  = 0.045,
	liquidShow  = 0.2,
	liquidPasses = 2,
	softPx      = 0,
	softMin     = 0.006,
	softDist    = 380,
	dirTau      = 0.3,
	speedTau    = 0.5,
	streak      = 0.09,
	streakH     = 0.0025,
	rippleTilt  = 0.16,
	rippleFull  = 1.2,
	rippleLen   = { 9, 5 },
	rippleRun   = { 1.0, 1.8 },
	rippleEvery = 0.1,
	rippleCells = 320,
	rippleDist  = 0,
	rippleWith  = { 1.3, 1.8 },
	ageTone     = 0.14,
	fullCount   = 0,
	fullDist    = 0,
	rimGrow     = 0.35,
	rimMax      = 1.8,
}

C.V19 = {
	split = 0, alphaK = 1, b2 = 0, surface = 0, depthGain = 1.5, rimK = 0.7, slopeSoft = 0.6, lumps = 0.4,
	flatShine = 0.04, phongExp = 130, phongBoost = 1.3, rim = 0.15, ease = 1, easeMax = 200, snap = 1,
	depthTone = 1, deepScale = 0.05, mottleLiquid = 0.6, feather = 1, featherW = 0.25, featherAmt = 0.4,
	featherTint = { 0.85, 0.25, 0.25 }, clothRelief = 1, dye = 0, dyeShow = 1.0, dyeLiquid = 0.6,
	lerp = 0, lerpMax = 4, lerpPool = 12, waves = 0, waveHz = { 1.0, 1.6 }, waveTilt = 0.10, waveAcross = 1,
	rippleNear = 0.066, waveMinCells = 4, fade = 1, nearIn = 0.9, fadeFrom = 0.75, fullKeep = 40,
	pendPaint = 0, pendMaxDepth = 0.04, touchByChange = 1, touchAbs = 0.0012, touchRel = 0.12,
	touchLiquidEdge = 1, fullIsWall = 1, reachField = 1, reachPatch = 0.5, reachLo = 0.25, reachHi = 1.1,
	reachContrast = 1.5, reachRun = 1, reachRunGrow = 0.9, reachRunLen = 30, reachNear = 1.0,
	reachNearLen = 8, reachNearRate = 0, steer = 0, steerMin = 0.25, steerHalf = 0.75, foldWarp = 0,
	foldWarpLen = 6, pendant = 0, pendDist = 0, pendMax = 0, pendTau = 0.06, pendSpawn = 0,
	pendKick = 0.5, pendExp = 30, pendBoost = 0.8, dropHyst = 1, dropLightTau = 0.2, poolModelLight = 0,
	poolLightScale = 1.0, poolLightEase = 0.25, poolDepthColour = 0, poolDeepScale = 0.08, poolNoTint = 1,
	poolEdgePx = 1, poolEdgeWidth = 0.75, poolBodyFill = 0, poolFillShade = 0.75, woundBlotFade = 1,
	holeRed = 0.22, woundFade = 1, woundBand = 0.14, woundLightTau = 0.3, bindAtDeath = 1,
}

if CLIENT then
	function C.V19On(name)
		local v = C.V19[name]
		return v ~= nil and v ~= 0 and v ~= false and C.cl.v19:GetBool()
	end
end

C.P20 = {
	flux = 0, fluxMax = 0.5, fluxSubMax = 3, het = 1, hetScale = 2.5, hetContrast = 2.5,
	hetPin = 1.0, hetRet = 1.0, hetPocket = 0.02, sill = 1, sillMax = 0.05, sillFrom = 0.55,
	sillTall = 3, underCloth = 1, underReach = 12, underRate = 0.6, underFall = 4, capWick = 1,
	wickD = 0.04, wickM = 3, wickG = 0.6, wickFrom = 0.02, soakStep = 1, soakTau = 0.35,
	soakDepth = 0.024, dryRun = 1, capPocket = 1, seamFacing = 1, dye = 0, dyeR = 0.9,
	dyeG = 3.4, dyeB = 3.2, dyeDry = 1.5, dyeEdge = 0.08, dyeDark = 0.35, liquid = 0,
	liqOpaque = 0.004, liqTone = 0.03, ageLiquid = 0, ease = 0.08, env = 0, envTint = 0.12,
}

if CLIENT then
	function C.P20On(name)
		local v = C.P20[name]
		return v ~= nil and v ~= 0 and v ~= false and C.cl.p20:GetBool() and C.cl.v19:GetBool()
	end
end

C.Runoff = {
	adhesion = 0.20, speed = 5.5, filmLoss = 0.008, pendant = 0.06, checkDist = 1.4,
	trailSpacing = 1.1, trailPoints = 40, offset = 0.12, coag = 75, forkVol = 0.9,
	forkRate = 0.25, collect = 0.6,
}

C.Pool = {
	minVolume = 2.0, minVolumeRunoff = 0.2, mergeFactor = 0.9, gather = 10, seepShare = true,
	leaveFade = 2.5, leaveMax = 6, glintMax = 0.3, overflow = 0.05, sheen = 0.9,
	envStrength = 1.0, envSaturation = "[0.35 0.35 0.35]", mirrorMax = 0.14, slopeRun = 0.08,
	slopeCreep = 0.08, life = 900, fade = 25, dryBase = 240, offset = 0.12, maxBlobs = 0,
	maxSats = 0, probeDirs = 16, spreadTau = 1.1, matureTau = 2.5, edgeNoise = 0.075,
	noiseWorld = 26, sheenWorld = 40, crackWorld = 9, wetRamp = 0.125, maxCanvas = 110,
	palette = {
		wetFresh = { rim = { 112, 16, 19 }, body = { 92, 9, 13 } },
		wetAged  = { rim = { 106, 18, 20 }, body = { 64, 5, 9 } },
		dryFresh = { rim = { 52, 17, 14 },  body = { 72, 25, 19 } },
		dryOld   = { rim = { 46, 17, 14 },  body = { 66, 27, 21 } },
		thin     = { rim = { 118, 19, 22 }, body = { 98, 11, 14 } },
		wetDeep  = { 72, 6, 9 },
		dryThin  = { 83, 45, 41 },
		dryBody  = { 84, 35, 23 },
		dryDeep  = { 52, 21, 15 },
	},
	rimTranslucency = 0.5, rimBand = 0, filterGain = { 5.7, 9.4, 8.3 }, glint = 0.5,
	sim = {
		res = 0.25, memory = 0.35,
		rough = { default = 0.9, concrete = 1.2, metal = 0.3, wood = 1.0, glass = 0.2, tile = 0.4, stone = 1.2, plastic = 0.3, dirt = 1.6, grass = 1.8, fabric = 1.2, flesh = 0.6, snow = 1.0 },
		clot = { default = 1, fabric = 1.4, dirt = 1.3, grass = 1.2, snow = 0.8 },
		clotK = 3, tension = 0.35, edge = 0.3, rim = 0.07, crackWorld = 12, crackFrom = 0.8,
		crackSpan = 1.0, crackMax = 0.8, budget = 0.6, evap = 0.00028, soak = 0.55, edgeDry = 1.3,
		edgeWet = 0.7, exitNear = 3, exitFar = 10, edgeDrying = 2.5, rimShade = 0.8, rimGlow = 0.3,
		rimReach = 0.09, ease = 0.2, easeMax = 2.5, easeBirth = 0.9, morph = 0.6, paintDuty = 0.0165,
	},
}

C.Stain = {
	dryBase = 70, cellSize = 3, cellCap = 0, offset = 0.1, trailLife = 900,
}

C.Ground = {
	agingK = 0.45, offset = 0.07, cellCap = 0, rate = 0, tinyD = 0.3, maxHalf = 14,
	maxDry = 400, drawDist = 0, filmGB = 0.3, sheen = 0.5, capAspect = 0.62, capHigh = 0.15,
	contactTan = 0.78, edgeMax = 24, bodyOpaque = 0.006, bodyDeep = 0.03, deepDark = 0.4,
	bodyMin = 0.0025, crownTan = 0.1, rimTan = 1.6, filmWide = 0.35, bodyDry = 0.2,
	bodyDist = 0, bodySmall = 0.1, smallDist = 0, reliefLoad = 360, reliefRate = 200,
	reliefStep = 0.03, glossStep = 0.01, reliefMost = 60, reliefWait = 0.3, mirrorWait = 0.5,
	mirrorMax = 0.03, glossExp = 300, glossBoost = 3, glossMin = 0.004, glossFull = 0.012,
	glossShade = 0.3, glossDist = 0,
}

C.Impact = {
	rho = 1060, sigma = 0.058, mu = 0.0040, kDeposit = 57, kCrown = 160, kBreakup = 420,
	maxSecondary = 0, maxGeneration = 0,
}

C.Wound = {
	contactDist = 3, nearDist = 16, mediumDist = 42, muzzleAhead = 22, maxRecords = 64,
	internalShare = 0.6, muscleShare = 0.15, credit = 30, govPrior = 0.55, govStart = 0.36,
	govFree = 0.8, govMin = 0.25, govTau = 1.6, creditTime = 20, surge = 0.15,
	onset = { arterial = 0.10, venous = 0.12, small = 0.25, smallSev = 1.6 },
	offset = 0.22, closeMax = 3, deathFall = 0.9, shareTau = 0.35, linkDist = 5, offBone = 5,
	cavityEnergy = { [0] = 0.25, 0.05, 0.15, 0.3, 0.6, 0.85, 1.0 },
	cavityVelocity = { [0] = 1.0, 0.6, 0.85, 1.15 },
	grazeDepth = 1.4,
	bluntMin = 0.1,
	stabRatio = 4, stabCos = 0.5, grazeCos = 0.45,
	pressureFull = 4300, pressureLow = 1700, pressureMin = 0.2,
	clotTime = 45, dryTime = 150, bruiseTime = 40, internalDelay = 5, grazeBleed = 0.12,
}

C.WoundStore = {
	perBody = 14, total = 600, age = 1500, again = 4, rate = 6, burst = 24, askDelay = 0.7, askAgain = 15,
}

C.WoundFX = {
	maxPerSource = 14, lifeFade = 4, drawDist = 1100, detailDist = 500, exitReach = 24,
	patchDrift = 0.035, warmDist = 1500, gloss = 0.34, cavDist = 520, cavMin = 0.30, cavMax = 1.20,
	cavLean = 1.1, formSegs = 44, lipEntry = 0.38, lipExit = 0.55, lipGraze = 0.42, lipCut = 0.30,
	lipMin = 0.035, lipMax = 0.16, lipCloth = 0.55, keyFit = true, rimSun = 2.6, rimShade = 0.9,
	rimGain = 1.25, rimEdge = 0.72, rimLip = 0.30, rimLipTint = 0.33, inAmbient = 0.8, inFill = 0.10,
	inKey = 0.85, inOwn = 0.24, bloodGlint = 0.7, rimGlint = 0.4, glintDist = 260, relief = 1,
	formDist = 420, blotFull = 4, soakFull = 14, blotFilm = 0.6, soakFilm = 0.6, brimFlow = 0.12,
	brimTau = 0.35, brimRise = 0.3, brimFall = 2.5, brimLevel = 0.03, inFilmR = 0.9, inFilmG = 1.3,
	poolFilm = { 0.5, 0.36 }, poolFlow = { 0.95, 0.82 },
	open = {
		defect1 = { 0.527, 0.488 }, defect2 = { 0.504, 0.426 }, defect3 = { 0.480, 0.512 }, defect4 = { 0.543, 0.527 },
		stellate1 = { 0.449, 0.598 }, stellate2 = { 0.449, 0.488 },
		tear1 = { 0.543, 0.246 }, tear2 = { 0.465, 0.285 }, tear3 = { 0.543, 0.426 }, tear4 = { 0.309, 0.254 },
		furrow1 = { 0.816, 0.160 }, furrow2 = { 0.816, 0.137 },
		clothhole1 = { 0.309, 0.316 }, clothhole2 = { 0.332, 0.363 }, clothhole3 = { 0.316, 0.316 },
		clothtear1 = { 0.582, 0.621 }, clothtear2 = { 0.527, 0.566 }, clothtear3 = { 0.527, 0.605 },
	},
}

------------------------------------------------------------------------------------------
-- Values saved by the workshop version are put back, so only wounds and bruises run
------------------------------------------------------------------------------------------
if SERVER then
	timer.Simple(0.1, function()
		RunConsoleCommand("abl_net_collisions", "0")
		RunConsoleCommand("abl_persist", "0")
		RunConsoleCommand("abl_zcity_hitdecals", "1")
	end)
end

if CLIENT then
	timer.Simple(0.1, function()
		RunConsoleCommand("abl_max_droplets", "0")
		RunConsoleCommand("abl_max_blobs", "0")
		RunConsoleCommand("abl_max_body_segments", "0")
		RunConsoleCommand("abl_max_pools", "0")
		RunConsoleCommand("abl_max_runoff", "0")
		RunConsoleCommand("abl_max_overlays", "0")
		RunConsoleCommand("abl_max_particles", "0")
		RunConsoleCommand("abl_max_ground_stains", "0")
		RunConsoleCommand("abl_max_body_decals", "0")
		RunConsoleCommand("abl_sounds", "0")
		RunConsoleCommand("abl_zcity_takeover", "0")
		RunConsoleCommand("abl_engine_hit_decals", "1")
		RunConsoleCommand("abl_liquid_v19", "0")
		RunConsoleCommand("abl_liquid_p20", "0")
	end)
end
