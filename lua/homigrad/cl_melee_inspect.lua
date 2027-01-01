-- Looking over a melee weapon (hg_inspect, the same command and wheel entry as for
-- guns). Nothing here is made for one model: the first time a weapon is looked at its
-- mesh is measured in the hand that holds it (which way it points, which side is flat,
-- how long it is), and every pose is written in those terms. So the blade really faces
-- you and the other hand really touches it, whatever the model.
--
-- hg.MeleeInspectHands is called from hg.MainTPIKFunction (cl_tpik.lua) after the
-- weapon has put the hands where they belong; the weapon itself hangs on the right
-- hand (weapon_melee.lua DrawWorldModel2) and follows by itself.

local MI = {}
hg = hg or {}
hg.MeleeInspect = MI
local H -- hg.FracHands

---------------------------------------------------------------------------
-- which way each weapon is looked at
---------------------------------------------------------------------------
local KIND = {
	knife = {  },
	wipe = { "weapon_buck200knife", "weapon_kitchenknife" },
	point = { "weapon_kabar", "weapon_bayonet", "weapon_tridagger", "weapon_melee" },
	sog = { "weapon_sogknife", "weapon_hg_kukri" },
	flip = { "weapon_pocketknife", "weapon_hg_throwingknife" },
	snip = { "weapon_hg_scissors" },
	fine = { "weapon_scalpel", "weapon_hg_razor", "weapon_hg_shuriken", "weapon_hg_pushdagger" },
	driver = { "weapon_screwdriver" },
	glass = { "weapon_hg_glassshard", "weapon_hg_glassshard_taped", "weapon_hg_bottlebroken" },
	blade = { "weapon_hg_machete" },
	chop = { "weapon_hg_cleaver", "weapon_hg_taiga" },
	sword = { "weapon_hg_katana" },
	salute = { "weapon_hg_zweihander", "weapon_hg_dragonslayer" },
	axe = { "weapon_hatchet", "weapon_hatchethmcd" },
	toss = { "weapon_tomahawk" },
	hammer = { "weapon_hammer", "weapon_hg_wrench" },
	blunt = { "weapon_hg_tonfa", "weapon_gymnasticstick", "weapon_table_leg", "weapon_chair_leg", "weapon_hg_crowbar_gordon" },
	pipe = { "weapon_leadpipe" },
	stun = { "weapon_hg_stunstick" },
	pan = { "weapon_pan" },
	bat = { "weapon_bat", "weapon_batmetal", "weapon_hg_treebranch" },
	golf = { "weapon_golfclub" },
	heavy = { "weapon_hg_mace" },
	haul = { "weapon_hg_sledgehammer", "weapon_hg_pickaxe" },
	head = { "weapon_hg_axe", "weapon_hg_fireaxe", "weapon_hg_fubar", "weapon_hg_crowbar", "weapon_hg_crovel" },
	pole = { "weapon_hg_spear", "weapon_hg_spear_pro", "weapon_hg_spear_knife", "weapon_hg_pitchfork" },
	shovel = { "weapon_hg_shovel" },
	cue = { "weapon_hg_cuestick" },
	brick = { "weapon_brick" },
	mug = { "weapon_hg_mug" },
	bottle = { "weapon_hg_bottle" },
	drill = { "weapon_drill" },
	bulk = { "weapon_hg_cinderblock", "weapon_ballistic_shield", "weapon_ram", "weapon_hg_skateboard" },
	pot = { "weapon_hg_metalpot" },
	shake = { "weapon_hg_extinguisher" },
	wire = { "weapon_fiberwire", "weapon_hg_chain", "weapon_hg_faultywiring" },
}
local kindOf = {}
for kind, list in pairs(KIND) do for _, class in ipairs(list) do kindOf[class] = kind end end
-- held with both hands along a long shaft; carried head forward
local LONG = { bat = true, golf = true, heavy = true, head = true, shovel = true }
local SPEAR = {}
for _, class in ipairs(KIND.pole) do SPEAR[class] = true end
for _, class in ipairs(KIND.cue) do SPEAR[class] = true end
-- its light end is the bulkier one
local BACKWARDS = { weapon_hg_fubar = true }

function MI.Kind(wep)
	local kind = kindOf[wep:GetClass()] or wep.InspectKind
	if kind then return kind end
	-- anything added later: both hands on it, or by its length
	if wep.setlh then return "head" end
	local m = wep.hgMeasure
	return m and (m.len > 17 and "blunt" or m.len > 11 and "blade") or "knife"
end

---------------------------------------------------------------------------
-- The poses the hand passes through (it never stops at one: a single curve runs
-- through all of them, from the way the weapon is held and back to it).
-- p: the right hand from the eyes, forward / right / up. a: where the weapon points.
-- n: where its flat side faces (which of the two is settled by what the wrist can do);
-- without it the hand simply goes on where the forearm points.
-- They only ask: the arm may have no way to lie like that, then the hand comes as near
-- as a wrist bends (cl_frac_hands.lua). An upright blade needs the elbow out to the
-- side, one across the view needs it down, so nothing here points along the forearm.
-- roll: turned about its own length.
-- l: what the left hand does there, k: how far along the weapon.
--   run    the palm slides along the flat     edge   the thumb tries the edge
--   tip    a fingertip on the point           palm   lies open under the head
--   knock  knuckles against it                wipe   closed round it, wiping it off
-- sl: the left hand, still round the shaft, slides this far towards the head
-- (when it holds the lower end it can't pass the other: then it does lb instead)
-- fly: { from, to, turns, inches } it leaves the hand, turns over in the air beside the
-- arm and is caught again
-- shake: { from, to, inches, per second } along its own length
---------------------------------------------------------------------------
local ONE = {
	-- a look at both sides, then two short cuts through the air
	knife = { len = 5.6,
		{ 0.7, p = { 13, 3.2, -5.2 }, a = { 0.12, 0.12, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.5, p = { 12.7, 3, -5 }, a = { 0.12, 0.42, 0.9 }, n = { -0.95, 0.15, 0 } },
		{ 2.3, p = { 12.8, 3.8, -5.3 }, a = { 0.34, -0.88, 0.24 }, n = { 0.88, 0.35, -0.3 } },
		{ 2.9, p = { 13.4, 5.4, -4.2 }, a = { 0.3, 0.2, 0.93 } },
		{ 3.2, p = { 15, 1.8, -6.4 }, a = { 0.1, -0.96, 0.22 } },
		{ 3.6, p = { 13.8, 2, -5.6 }, a = { 0.12, -0.9, 0.4 } },
		{ 3.92, p = { 15.6, 6.4, -6 }, a = { 0.3, 0.45, 0.84 } },
		{ 4.7, p = { 13.2, 4, -5.6 }, a = { 0.4, -0.1, 0.9 }, n = { -0.8, -0.5, 0.2 } },
		sounds = { { 0.15, "cloth" }, { 1.9, "cloth" }, { 3.02, "swish" }, { 3.72, "swish" }, { 4.8, "grip" } } },
	-- one side, over in the fingers, the other side close to the eye, over again
	wipe = { len = 5.6,
		{ 0.7, p = { 12.6, 3.2, -5 }, a = { 0.12, 0.1, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.4, p = { 12.6, 3.8, -5.6 }, a = { 0.3, -0.62, 0.72 }, n = { 0.9, 0.3, -0.2 } },
		{ 2.2, p = { 12.4, 3.8, -5.4 }, a = { 0.3, -0.7, 0.64 }, n = { 0.9, 0.3, -0.2 }, roll = 24 },
		{ 3, p = { 11.4, 2.6, -4 }, a = { 0.1, 0.3, 0.94 }, n = { -0.97, 0.1, 0.05 } },
		{ 3.8, p = { 11.4, 2.7, -4.1 }, a = { 0.12, 0.02, 0.98 }, n = { -0.75, -0.62, 0.12 } },
		{ 4.7, p = { 13, 3.6, -5.4 }, a = { 0.38, -0.1, 0.9 }, n = { -0.85, -0.4, 0.2 } },
		sounds = { { 0.15, "cloth" }, { 2.7, "cloth" }, { 4.9, "cloth" } } },
	-- these are held point down: turned over in the hand first (Over), then one short thrust
	point = { len = 5.6,
		{ 0.7, p = { 12.8, 3.2, -5.1 }, a = { 0.12, 0.15, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.4, p = { 12.4, 3, -4.9 }, a = { 0.12, 0.1, 0.98 }, n = { -0.72, -0.68, 0.12 }, roll = 20 },
		{ 2.2, p = { 12.4, 3.8, -5.4 }, a = { 0.3, -0.66, 0.68 }, n = { 0.9, 0.3, -0.2 } },
		{ 2.9, p = { 12.2, 3.6, -5.2 }, a = { 0.3, -0.72, 0.62 }, n = { 0.9, 0.3, -0.2 }, roll = -20 },
		{ 3.75, p = { 11.4, 4.6, -5.6 }, a = { 0.82, -0.3, 0.48 } },
		{ 4.05, p = { 16.4, 2.8, -5 }, a = { 0.94, -0.26, 0.2 } },
		{ 4.8, p = { 12.8, 4, -5.6 }, a = { 0.38, -0.15, 0.9 } },
		sounds = { { 0.12, "cloth" }, { 3.4, "cloth" }, { 3.88, "swish" }, { 4.9, "grip" } } },
	-- point down as well: both flats of it, a look at the edge, a cut backwards
	sog = { len = 6,
		{ 0.75, p = { 13, 3.2, -5.2 }, a = { 0.12, 0.15, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.5, p = { 12.4, 3.6, -5.4 }, a = { 0.3, -0.6, 0.74 }, n = { 0.9, 0.3, -0.2 } },
		{ 2.5, p = { 11.8, 3, -4.6 }, a = { 0.16, 0.22, 0.95 }, n = { -0.94, -0.2, 0.05 }, roll = 26 },
		{ 3.4, p = { 12, 3.4, -4.6 }, a = { 0.3, -0.92, 0.2 }, n = { 0.88, 0.35, -0.3 }, roll = 34 },
		{ 4.15, p = { 12.4, 0.4, -5 }, a = { 0.2, -0.96, 0.1 } },
		{ 4.45, p = { 15.8, 7.2, -6.4 }, a = { 0.4, 0.45, 0.8 } },
		{ 5.2, p = { 12.8, 4.2, -5.8 }, a = { 0.4, -0.1, 0.9 } },
		sounds = { { 0.15, "cloth" }, { 2.95, "cloth" }, { 4.26, "swish" }, { 5.3, "grip" } } },
	-- tossed, over once in the air, caught
	flip = { len = 5.2,
		{ 0.65, p = { 12.6, 3.1, -4.9 }, a = { 0.12, 0.2, 0.97 }, n = { -1, 0, 0.12 } },
		{ 1.3, p = { 12.3, 3, -4.8 }, a = { 0.12, 0.05, 0.98 }, n = { -0.75, -0.65, 0.12 } },
		{ 2, p = { 13.6, 3.6, -6.6 }, a = { 0.2, -0.15, 0.97 }, n = { -0.9, -0.35, 0.2 } },
		{ 2.8, p = { 13.6, 3.6, -6.4 }, a = { 0.2, -0.12, 0.97 }, n = { -0.9, -0.35, 0.2 } },
		{ 3.5, p = { 12.5, 3.8, -5.2 }, a = { 0.33, -0.88, 0.3 }, n = { 0.88, 0.35, -0.3 } },
		{ 4.3, p = { 12.8, 3.5, -5.3 }, a = { 0.72, -0.25, 0.65 } },
		fly = { 2.15, 2.68, 1, 9 }, sounds = { { 0.12, "cloth" }, { 2.12, "swish" }, { 2.67, "grip" }, { 4.4, "cloth" } } },
	-- held up in front of them, snipped twice, looked at along the blades, and once more (weapon_hg_scissors.lua: SNIPS)
	snip = { len = 5,
		{ 0.6, p = { 13, 3.2, -4.8 }, a = { 0.25, -0.25, 0.94 }, n = { -0.95, 0.1, 0.2 } },
		{ 1.75, p = { 13.2, 3, -4.7 }, a = { 0.3, -0.32, 0.9 }, n = { -0.94, 0.05, 0.2 } },
		{ 2.5, p = { 12.2, 3, -4.6 }, a = { 0.2, -0.75, 0.62 }, n = { 0.6, 0.6, 0.5 } },
		{ 3.2, p = { 13.4, 3.4, -5.4 }, a = { 0.72, -0.35, 0.6 }, n = { -0.5, 0.25, 0.82 } },
		{ 4.1, p = { 14, 3.4, -5.4 }, a = { 0.78, -0.3, 0.55 }, n = { -0.5, 0.25, 0.82 } },
		sounds = { { 0.12, "cloth" }, { 1.02, "snip" }, { 1.46, "snip" }, { 2.3, "cloth" }, { 3.62, "snip" }, { 4.5, "cloth" } } },
	-- close to the eye, turned very slowly, the thumb on its edge
	fine = { len = 5.6,
		{ 0.8, p = { 10.8, 2.7, -3.8 }, a = { 0.12, 0.15, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.9, p = { 10.3, 2.5, -3.5 }, a = { 0.1, 0.35, 0.93 }, n = { -0.97, 0.1, 0.05 }, roll = 24 },
		{ 2.8, p = { 10.8, 2.9, -3.8 }, a = { 0.1, 0.05, 0.99 }, n = { -0.8, -0.58, 0.1 }, l = "edge", k = 0.75 },
		{ 3.6, p = { 10.8, 2.9, -3.8 }, a = { 0.1, 0.02, 0.99 }, n = { -0.76, -0.62, 0.1 }, l = "edge", k = 0.95 },
		{ 4.4, p = { 12.4, 3.5, -5.1 }, a = { 0.3, -0.2, 0.92 }, n = { -0.85, -0.45, 0.2 } },
		sounds = { { 0.12, "cloth" }, { 3.6, "prick" }, { 4.5, "cloth" } } },
	-- rolled between the fingers, its tip tried
	driver = { len = 5.4,
		{ 0.7, p = { 11.6, 3, -4.4 }, a = { 0.12, 0.1, 0.98 }, n = { -1, 0, 0.12 }, roll = 30 },
		{ 1.3, p = { 11.4, 2.9, -4.3 }, a = { 0.12, 0.15, 0.98 }, n = { -1, 0, 0.12 }, roll = -40 },
		{ 1.9, p = { 11.5, 3, -4.4 }, a = { 0.12, 0.1, 0.98 }, n = { -1, 0, 0.12 }, roll = 35 },
		{ 2.8, p = { 12, 3.6, -5 }, a = { 0.32, -0.66, 0.68 }, n = { 0.9, 0.3, -0.2 } },
		{ 3.4, p = { 11.6, 3.2, -4.6 }, a = { 0.32, -0.5, 0.8 }, n = { 0.9, 0.3, -0.2 }, roll = -25 },
		{ 4.3, p = { 12.8, 3.8, -5.4 }, a = { 0.36, -0.25, 0.9 } },
		sounds = { { 0.12, "cloth" }, { 1, "cloth" }, { 4.4, "grip" } } },
	-- held up to the light, turned, and a finger that finds out it is sharp
	glass = { len = 5.6,
		{ 0.8, p = { 12, 2.6, -2.4 }, a = { 0.15, 0.1, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.6, p = { 11.8, 2.4, -1.9 }, a = { 0.12, 0.35, 0.93 }, n = { -0.97, 0.1, 0.05 }, roll = 32 },
		{ 2.4, p = { 11.8, 2.6, -2.1 }, a = { 0.12, 0, 0.99 }, n = { -0.8, -0.58, 0.1 }, roll = -30 },
		{ 3.2, p = { 11.6, 3.9, -4.7 }, a = { 0.3, -0.88, 0.32 }, n = { 0.88, 0.35, -0.3 }, l = "tip", k = 0.94 },
		{ 3.7, p = { 11.6, 3.8, -4.6 }, a = { 0.3, -0.88, 0.34 }, n = { 0.88, 0.35, -0.3 }, l = "tip", k = 1 },
		{ 4, p = { 12.8, 4.5, -5.4 }, a = { 0.25, -0.62, 0.74 } },
		{ 4.7, p = { 13, 3.9, -5.6 }, a = { 0.65, -0.15, 0.75 } },
		sounds = { { 0.12, "cloth" }, { 2.7, "cloth" }, { 3.72, "prick" }, { 4.7, "cloth" } } },
	-- the palm along it, two wide cuts
	blade = { len = 6.4,
		{ 0.8, p = { 13.6, 4.2, -6.8 }, a = { 0.16, 0.1, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.6, p = { 13.4, 5, -6.6 }, a = { 0.34, -0.91, 0.14 }, n = { 0.88, 0.35, -0.3 }, l = "run", k = 0.18 },
		{ 2.7, p = { 13.8, 6, -6.4 }, a = { 0.34, -0.91, 0.18 }, n = { 0.88, 0.35, -0.3 }, l = "run", k = 0.9 },
		{ 3.4, p = { 13, 7.6, -3.6 }, a = { 0.35, 0.3, 0.88 } },
		{ 3.76, p = { 15.4, 1.6, -8.2 }, a = { 0.1, -0.97, 0.18 } },
		{ 4.2, p = { 14, 1.8, -6.6 }, a = { 0.12, -0.9, 0.4 } },
		{ 4.56, p = { 16, 7.6, -7.4 }, a = { 0.34, 0.45, 0.82 } },
		{ 5.4, p = { 13.4, 4.8, -6.8 }, a = { 0.45, -0.1, 0.88 }, n = { -0.8, -0.5, 0.2 } },
		sounds = { { 0.15, "cloth" }, { 1.7, "slide" }, { 3.1, "cloth" }, { 3.55, "swish" }, { 4.34, "swish" }, { 5.5, "grip" } } },
	-- its flat smacked into the palm, then the thumb on the edge
	chop = { len = 5.9,
		{ 0.75, p = { 13.2, 4, -6.2 }, a = { 0.16, 0.12, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.5, p = { 12.4, 4.4, -5.6 }, a = { 0.34, -0.84, 0.42 }, n = { 0.4, 0.2, -0.9 }, l = "palm", k = 0.75 },
		{ 1.85, p = { 12.5, 4.4, -6.4 }, a = { 0.34, -0.93, 0.1 }, n = { 0.4, 0.15, -0.9 }, l = "palm", k = 0.75 },
		{ 2.25, p = { 12.4, 4.4, -5.5 }, a = { 0.34, -0.82, 0.46 }, n = { 0.4, 0.2, -0.9 }, l = "palm", k = 0.75 },
		{ 2.6, p = { 12.5, 4.4, -6.4 }, a = { 0.34, -0.93, 0.1 }, n = { 0.4, 0.15, -0.9 }, l = "palm", k = 0.75 },
		{ 3.5, p = { 12.4, 3.6, -5.8 }, a = { 0.12, 0.05, 0.99 }, n = { -0.8, -0.58, 0.1 }, l = "edge", k = 0.7 },
		{ 4.3, p = { 12.4, 3.6, -5.8 }, a = { 0.12, 0.02, 0.99 }, n = { -0.76, -0.62, 0.1 }, l = "edge", k = 0.92 },
		{ 5, p = { 13.2, 4.2, -6.2 }, a = { 0.4, -0.2, 0.88 }, n = { -0.85, -0.4, 0.2 } },
		sounds = { { 0.15, "cloth" }, { 1.88, "slap" }, { 2.63, "slap" }, { 3.6, "slide" }, { 5.1, "cloth" } } },
	-- across, along its length, both sides of it upright, and one clean flick
	sword = { len = 7,
		{ 0.95, p = { 13, 4.4, -8 }, a = { 0.2, 0.05, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.9, p = { 12.8, 5, -7.6 }, a = { 0.34, -0.92, 0.16 }, n = { 0.88, 0.35, -0.3 }, l = "run", k = 0.12 },
		{ 3.1, p = { 13.1, 5.8, -7.3 }, a = { 0.36, -0.91, 0.18 }, n = { 0.88, 0.35, -0.3 }, l = "run", k = 0.5 },
		{ 4, p = { 12, 3, -7.4 }, a = { 0.08, 0.05, 0.99 }, n = { -0.8, -0.58, 0.1 } },
		{ 4.7, p = { 12, 3.2, -7.3 }, a = { 0.1, 0.3, 0.95 }, n = { -0.97, 0.1, 0.05 } },
		{ 5.25, p = { 12.8, 5, -5.8 }, a = { 0.2, -0.3, 0.93 } },
		{ 5.6, p = { 15.2, 8, -9.6 }, a = { 0.45, 0.62, 0.62 } },
		{ 6.1, p = { 14, 6.4, -8.4 }, a = { 0.35, 0.2, 0.9 } },
		sounds = { { 0.2, "cloth" }, { 2, "slide" }, { 3.6, "cloth" }, { 5.4, "swish" }, { 6.3, "grip" } } },
	-- upright before the face, then lowered across
	salute = { len = 6.8,
		{ 1, p = { 11.6, 2.4, -9.6 }, a = { 0.12, -0.02, 0.99 }, n = { -1, 0, 0.12 } },
		{ 2.1, p = { 11, 1.8, -8.6 }, a = { 0.06, -0.02, 1 }, n = { -0.97, -0.25, 0.05 } },
		{ 3, p = { 11, 1.9, -8.7 }, a = { 0.06, 0.02, 1 }, n = { -0.8, -0.58, 0.1 } },
		{ 4, p = { 13, 5, -8.2 }, a = { 0.5, -0.7, 0.5 } },
		{ 4.8, p = { 13.2, 5, -8 }, a = { 0.52, -0.74, 0.42 } },
		{ 5.8, p = { 13, 4.8, -8.8 }, a = { 0.35, -0.2, 0.92 } },
		sounds = { { 0.25, "cloth" }, { 1.9, "grip" }, { 3.3, "cloth" }, { 5, "cloth" }, { 6.1, "grip" } } },
	-- the thumb along the edge, the back of the head weighed in the palm
	axe = { len = 5.8,
		{ 0.75, p = { 13.2, 4, -8.8 }, a = { 0.12, 0.08, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.6, p = { 12.8, 3.8, -8.5 }, a = { 0.1, 0, 0.99 }, n = { -0.9, -0.4, 0.1 }, l = "edge", k = 0.86 },
		{ 2.6, p = { 12.7, 3.8, -8.3 }, a = { 0.1, -0.03, 0.99 }, n = { -0.85, -0.5, 0.1 }, l = "edge", k = 0.98 },
		{ 3.4, p = { 12.8, 4.4, -7.6 }, a = { 0.32, -0.86, 0.38 }, n = { 0.8, 0.35, -0.45 }, l = "palm", k = 0.9 },
		{ 3.8, p = { 12.8, 4.4, -8.2 }, a = { 0.33, -0.93, 0.1 }, n = { 0.8, 0.35, -0.45 }, l = "palm", k = 0.9 },
		{ 4.8, p = { 13.4, 4.4, -8.4 }, a = { 0.6, -0.12, 0.78 } },
		sounds = { { 0.15, "cloth" }, { 1.8, "slide" }, { 3.82, "slap" }, { 4.9, "cloth" } } },
	-- thrown up, over once, caught by the handle
	toss = { len = 5.6,
		{ 0.75, p = { 13.2, 3.9, -8.6 }, a = { 0.12, 0.08, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.5, p = { 12.9, 3.8, -8.4 }, a = { 0.1, -0.02, 0.99 }, n = { -0.85, -0.5, 0.1 }, l = "edge", k = 0.92 },
		{ 2.2, p = { 13.6, 4.4, -9.8 }, a = { 0.16, -0.05, 0.98 }, n = { -0.95, -0.25, 0.15 } },
		{ 3.2, p = { 13.6, 4.4, -9.6 }, a = { 0.16, -0.05, 0.98 }, n = { -0.95, -0.25, 0.15 } },
		{ 3.9, p = { 12.8, 4.4, -8 }, a = { 0.33, -0.9, 0.2 }, n = { 0.88, 0.35, -0.3 } },
		{ 4.7, p = { 13.3, 4.4, -8.4 }, a = { 0.65, -0.15, 0.75 } },
		fly = { 2.4, 3.04, 1, 12 }, sounds = { { 0.15, "cloth" }, { 1.45, "slide" }, { 2.38, "swish" }, { 3.03, "slap" }, { 4.8, "cloth" } } },
	-- twice into the palm, then the other end of the head
	hammer = { len = 5.8,
		{ 0.75, p = { 13, 4.2, -8 }, a = { 0.14, 0.05, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.4, p = { 12.5, 4.2, -7.2 }, a = { 0.33, -0.84, 0.43 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.86 },
		{ 1.76, p = { 12.6, 4.2, -8 }, a = { 0.33, -0.94, 0.08 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.86 },
		{ 2.14, p = { 12.5, 4.2, -7.1 }, a = { 0.33, -0.82, 0.47 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.86 },
		{ 2.5, p = { 12.6, 4.2, -8 }, a = { 0.33, -0.94, 0.08 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.86 },
		{ 3.4, p = { 12.2, 3.6, -7.2 }, a = { 0.1, 0.12, 0.98 }, n = { -0.95, 0.1, 0.05 }, roll = 38 },
		{ 4.3, p = { 12.2, 3.6, -7.3 }, a = { 0.1, 0, 0.99 }, n = { -0.85, -0.5, 0.1 }, roll = -38 },
		{ 5, p = { 13, 4.3, -8 }, a = { 0.6, -0.12, 0.78 } },
		sounds = { { 0.15, "cloth" }, { 1.79, "slap" }, { 2.53, "slap" }, { 3.1, "cloth" }, { 5.1, "grip" } } },
	-- a slow turn, three taps in the palm, each a little harder
	blunt = { len = 5.6,
		{ 0.8, p = { 13, 4.4, -8.2 }, a = { 0.14, 0.05, 0.98 }, n = { -1, 0, 0.12 }, roll = 30 },
		{ 1.6, p = { 12.8, 4.2, -8 }, a = { 0.14, 0.1, 0.98 }, n = { -0.95, -0.2, 0.1 }, roll = -32 },
		{ 2.3, p = { 12.5, 4.3, -7.5 }, a = { 0.33, -0.86, 0.38 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 2.6, p = { 12.6, 4.3, -8.1 }, a = { 0.33, -0.94, 0.1 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 2.95, p = { 12.5, 4.3, -7.3 }, a = { 0.33, -0.83, 0.44 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 3.25, p = { 12.6, 4.3, -8.1 }, a = { 0.33, -0.94, 0.08 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 3.65, p = { 12.4, 4.3, -7 }, a = { 0.33, -0.8, 0.5 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 3.95, p = { 12.6, 4.3, -8.2 }, a = { 0.33, -0.94, 0.05 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 4.8, p = { 13, 4.4, -8 }, a = { 0.6, -0.12, 0.78 } },
		sounds = { { 0.15, "cloth" }, { 2.62, "slap" }, { 3.28, "slap" }, { 3.98, "slap" }, { 4.9, "grip" } } },
	-- looked through like a telescope
	pipe = { len = 5.8,
		{ 0.75, p = { 13, 4.2, -7.8 }, a = { 0.14, 0.05, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.7, p = { 10.8, 2.3, -2.9 }, a = { 0.97, -0.12, 0.16 }, n = { -0.1, 0.3, 0.95 }, roll = 20 },
		{ 2.7, p = { 10.6, 2, -2.5 }, a = { 0.98, -0.1, 0.12 }, n = { -0.1, 0.3, 0.95 }, roll = -25 },
		{ 3.6, p = { 12.5, 4.3, -7.2 }, a = { 0.33, -0.83, 0.44 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 3.95, p = { 12.6, 4.3, -8.1 }, a = { 0.33, -0.94, 0.07 }, n = { 0.85, 0.35, -0.4 }, l = "palm", k = 0.8 },
		{ 4.9, p = { 13, 4.4, -8 }, a = { 0.6, -0.12, 0.78 } },
		sounds = { { 0.15, "cloth" }, { 1.2, "cloth" }, { 3.98, "slap" }, { 5, "grip" } } },
	-- away from the body, and on for a moment
	stun = { len = 5.6,
		{ 0.75, p = { 13, 4.2, -7.8 }, a = { 0.14, 0.05, 0.98 }, n = { -1, 0, 0.12 }, roll = 25 },
		{ 1.5, p = { 12.8, 4, -7.6 }, a = { 0.14, 0.1, 0.98 }, n = { -0.95, -0.2, 0.1 }, roll = -25 },
		{ 2.2, p = { 15.4, 3.2, -6.8 }, a = { 0.4, -0.3, 0.87 }, n = { -0.85, -0.45, 0.2 } },
		{ 3.3, p = { 15.3, 3.1, -6.7 }, a = { 0.4, -0.32, 0.86 }, n = { -0.85, -0.45, 0.2 } },
		{ 4.4, p = { 13, 4.4, -8 }, a = { 0.36, -0.05, 0.92 }, n = { -0.85, -0.45, 0.2 } },
		shake = { 2.35, 3.05, 0.09, 31 },
		sounds = { { 0.15, "cloth" }, { 2.35, "spark" }, { 2.66, "spark" }, { 2.95, "spark" }, { 4.5, "grip" } } },
	-- your own face in it, two knocks
	pan = { len = 5.6,
		{ 0.8, p = { 12.4, 3.4, -7.6 }, a = { 0.1, 0.05, 0.99 }, n = { -1, 0, 0.1 } },
		{ 1.7, p = { 11.6, 3, -7 }, a = { 0.05, 0.12, 0.99 }, n = { -0.97, -0.2, 0.05 } },
		{ 2.5, p = { 12.6, 3.7, -7.6 }, a = { 0.12, -0.05, 0.99 }, n = { -0.85, -0.5, 0.1 }, l = "knock", k = 0.75 },
		{ 3.9, p = { 12.6, 3.7, -7.6 }, a = { 0.12, -0.05, 0.99 }, n = { -0.85, -0.5, 0.1 }, l = "knock", k = 0.75 },
		{ 4.7, p = { 13, 4.2, -8 }, a = { 0.6, -0.12, 0.78 } },
		sounds = { { 0.15, "cloth" }, { 3.32, "ding" }, { 3.68, "ding" }, { 4.8, "cloth" } } },
	-- looked over, then up by the shoulder: waiting for the ball
	bat = { len = 6.6,
		{ 0.95, p = { 12.4, 5.2, -9.6 }, a = { 0.2, -0.05, 0.98 }, n = { -1, 0, 0.12 } },
		{ 2, p = { 11.8, 6, -8.4 }, a = { 0.25, -0.94, 0.2 }, n = { 0.88, 0.35, -0.3 }, roll = 35, sl = 0.5, lb = "palm", k = 0.7 },
		{ 2.9, p = { 11.8, 6, -8.3 }, a = { 0.25, -0.94, 0.22 }, n = { 0.88, 0.35, -0.3 }, roll = -30, sl = 0.5, lb = "palm", k = 0.7 },
		{ 3.7, p = { 12, 6.2, -7.6 }, a = { 0.02, 0.2, 0.98 }, n = { -1, 0, 0.12 } },
		{ 4.1, p = { 12.4, 5.6, -7.2 }, a = { 0.26, 0, 0.96 }, n = { -1, 0, 0.12 } },
		{ 4.5, p = { 12, 6.2, -7.6 }, a = { 0, 0.18, 0.98 }, n = { -1, 0, 0.12 } },
		{ 4.9, p = { 12.4, 5.6, -7.2 }, a = { 0.28, 0, 0.96 }, n = { -1, 0, 0.12 } },
		{ 5.7, p = { 12.6, 5.4, -9 }, a = { 0.2, 0, 0.98 }, n = { -0.95, -0.25, 0.2 } },
		sounds = { { 0.2, "cloth" }, { 1.6, "slide" }, { 3.3, "cloth" }, { 4.2, "cloth" }, { 5.2, "cloth" }, { 6, "grip" } } },
	-- the face of it looked at, and a couple of easy practice swings at nothing
	golf = { len = 6.2,
		{ 0.9, p = { 12.2, 5.2, -9 }, a = { 0.2, -0.05, 0.98 }, n = { -1, 0, 0.12 } },
		{ 1.9, p = { 11.8, 6, -8.2 }, a = { 0.25, -0.94, 0.2 }, n = { 0.88, 0.35, -0.3 }, roll = 30, sl = 0.7, lb = "edge", k = 0.9 },
		{ 2.8, p = { 11.8, 6, -8 }, a = { 0.25, -0.94, 0.24 }, n = { 0.88, 0.35, -0.3 }, roll = -28, sl = 0.7 },
		{ 3.4, p = { 12.6, 6.6, -9 }, a = { 0.3, -0.7, 0.64 } },
		{ 3.8, p = { 13.4, 3.4, -11 }, a = { 0.34, -0.9, -0.24 } },
		{ 4.3, p = { 12.6, 6.4, -9.2 }, a = { 0.3, -0.72, 0.62 } },
		{ 4.7, p = { 13.4, 3.2, -11 }, a = { 0.34, -0.9, -0.26 } },
		{ 5.4, p = { 12.6, 5.4, -9 }, a = { 0.25, -0.3, 0.92 } },
		sounds = { { 0.2, "cloth" }, { 1.6, "slide" }, { 3, "cloth" }, { 3.62, "swish" }, { 4.52, "swish" }, { 5.7, "grip" } } },
	-- the weight of it: heaved up and let drop into the hands
	heavy = { len = 6.8,
		{ 1.05, p = { 12.2, 5.6, -9.8 }, a = { 0.24, -0.2, 0.95 }, n = { -1, 0, 0.12 } },
		{ 2.1, p = { 11.8, 6.2, -8.6 }, a = { 0.24, -0.94, 0.24 }, n = { 0.88, 0.35, -0.3 }, roll = 32, sl = 0.8, lb = "palm", k = 0.74 },
		{ 3.1, p = { 11.8, 6.2, -8.4 }, a = { 0.24, -0.94, 0.26 }, n = { 0.88, 0.35, -0.3 }, roll = -30, sl = 0.9, lb = "palm", k = 0.74 },
		{ 4, p = { 12.6, 5.2, -7.8 }, a = { 0.3, -0.3, 0.9 }, n = { -0.95, -0.25, 0.2 } },
		{ 4.5, p = { 13, 5.4, -11.4 }, a = { 0.42, -0.42, 0.8 }, n = { -0.95, -0.25, 0.2 } },
		{ 5.1, p = { 12.8, 5.3, -9 }, a = { 0.34, -0.3, 0.89 }, n = { -0.95, -0.25, 0.2 } },
		{ 5.9, p = { 12.8, 5.3, -9.3 }, a = { 0.4, -0.25, 0.88 }, n = { -0.9, -0.35, 0.2 } },
		sounds = { { 0.2, "cloth" }, { 1.7, "slide" }, { 2.7, "cloth" }, { 3.8, "cloth" }, { 4.44, "slap" }, { 5.9, "cloth" } } },
	-- the head brought close and turned over, then one short chop
	head = { len = 6.6,
		{ 0.95, p = { 12.4, 5.6, -9.6 }, a = { 0.22, -0.15, 0.96 }, n = { -1, 0, 0.12 } },
		{ 2, p = { 11.6, 6.4, -8.3 }, a = { 0.2, -0.95, 0.22 }, n = { 0.88, 0.3, -0.35 }, sl = 0.9, lb = "edge", k = 0.86 },
		{ 2.9, p = { 11.5, 6.3, -8 }, a = { 0.2, -0.94, 0.28 }, n = { 0.88, 0.3, -0.35 }, roll = 36, sl = 1, lb = "edge", k = 0.94 },
		{ 3.8, p = { 11.6, 6.4, -8.2 }, a = { 0.22, -0.94, 0.25 }, n = { 0.88, 0.3, -0.35 }, roll = -34, sl = 0.9 },
		{ 4.6, p = { 11.8, 6.4, -6 }, a = { 0.02, 0.12, 0.99 }, n = { -1, 0, 0.12 } },
		{ 4.94, p = { 14.6, 4, -10.4 }, a = { 0.36, -0.56, 0.74 } },
		{ 5.7, p = { 12.8, 5.3, -9 }, a = { 0.22, -0.2, 0.95 }, n = { -0.95, -0.25, 0.2 } },
		sounds = { { 0.2, "cloth" }, { 1.6, "slide" }, { 2.6, "cloth" }, { 4.1, "cloth" }, { 4.76, "swish" }, { 5.3, "slide" }, { 6.1, "grip" } } },
	-- the blade of it turned to you, a knock to get the dirt off
	shovel = { len = 6.4,
		{ 0.95, p = { 12.2, 5.8, -9.4 }, a = { 0.24, -0.25, 0.94 }, n = { -1, 0, 0.12 } },
		{ 1.9, p = { 11.8, 6.2, -8.4 }, a = { 0.24, -0.94, 0.24 }, n = { 0.88, 0.35, -0.3 }, roll = 30, sl = 0.9 },
		{ 2.8, p = { 11.8, 6.2, -8.2 }, a = { 0.24, -0.94, 0.26 }, n = { 0.88, 0.35, -0.3 }, roll = -30, sl = 0.9 },
		{ 3.7, p = { 12.4, 6, -7.4 }, a = { 0.28, -0.7, 0.66 } },
		{ 4, p = { 13.4, 5, -11 }, a = { 0.32, -0.92, -0.2 } },
		{ 4.35, p = { 12.8, 5.4, -9.8 }, a = { 0.32, -0.93, 0.02 } },
		{ 5.4, p = { 12.6, 5.4, -9 }, a = { 0.24, -0.3, 0.92 }, n = { -0.95, -0.25, 0.2 } },
		sounds = { { 0.2, "cloth" }, { 1.5, "slide" }, { 2.4, "cloth" }, { 3.98, "thud" }, { 5, "cloth" }, { 5.9, "grip" } } },
	-- up out of the hand and back into it, to feel the weight
	brick = { len = 5.4,
		{ 0.75, p = { 12.8, 3.8, -6.8 }, a = { 0.12, 0.05, 0.98 }, n = { -1, 0, 0.1 } },
		{ 1.6, p = { 12.2, 3.5, -6.4 }, a = { 0.1, 0.25, 0.95 }, n = { -0.95, -0.1, 0.1 }, roll = 30 },
		{ 2.3, p = { 13, 3.9, -7.8 }, a = { 0.12, -0.2, 0.96 }, n = { -0.9, -0.35, 0.1 } },
		{ 3.2, p = { 13, 3.9, -7.6 }, a = { 0.12, -0.2, 0.96 }, n = { -0.9, -0.35, 0.1 } },
		{ 3.9, p = { 12.6, 3.8, -7 }, a = { 0.14, -0.1, 0.97 }, n = { -0.9, -0.35, 0.1 }, roll = -30 },
		{ 4.6, p = { 13, 4.1, -7.3 }, a = { 0.3, -0.15, 0.94 }, n = { -0.9, -0.35, 0.15 } },
		fly = { 2.45, 2.92, 0, 6.5 }, sounds = { { 0.15, "cloth" }, { 2.44, "cloth" }, { 2.92, "slap" }, { 4.6, "cloth" } } },
	-- anything left in it?
	mug = { len = 5.2,
		{ 0.75, p = { 12.4, 3.6, -6.6 }, a = { 0.12, 0, 0.99 }, n = { -1, 0, 0.1 } },
		{ 1.6, p = { 11.6, 3, -7.6 }, a = { -0.22, -0.1, 0.97 }, n = { -0.97, 0, -0.22 } },
		{ 2.4, p = { 11.5, 2.9, -7.5 }, a = { -0.28, -0.05, 0.96 }, n = { -0.96, 0, -0.28 }, roll = 18 },
		{ 3, p = { 12.4, 3.5, -6.6 }, a = { 0.12, -0.05, 0.99 }, n = { -0.9, -0.3, 0.1 }, l = "knock", k = 0.5 },
		{ 3.9, p = { 12.4, 3.5, -6.6 }, a = { 0.12, -0.05, 0.99 }, n = { -0.9, -0.3, 0.1 }, l = "knock", k = 0.5 },
		{ 4.5, p = { 13, 4, -7.2 }, a = { 0.28, -0.1, 0.95 }, n = { -0.9, -0.35, 0.15 } },
		sounds = { { 0.15, "cloth" }, { 2.6, "cloth" }, { 3.32, "ding" }, { 3.68, "ding" }, { 4.6, "cloth" } } },
	-- shaken, then held against the light
	bottle = { len = 5.4,
		{ 0.75, p = { 13, 3.8, -7 }, a = { 0.12, 0, 0.99 }, n = { -1, 0, 0.1 } },
		{ 1.8, p = { 13, 3.7, -6.6 }, a = { 0.12, 0.05, 0.99 }, n = { -0.95, -0.2, 0.1 } },
		{ 2.7, p = { 12, 2.9, -3.6 }, a = { 0.12, 0.3, 0.95 }, n = { -0.95, -0.1, 0.1 }, roll = 28 },
		{ 3.6, p = { 12, 2.9, -3.4 }, a = { 0.12, -0.05, 0.99 }, n = { -0.88, -0.4, 0.1 }, roll = -28 },
		{ 4.5, p = { 13, 4.1, -7 }, a = { 0.3, -0.1, 0.95 }, n = { -0.9, -0.35, 0.15 } },
		shake = { 1.15, 1.85, 0.9, 5.7 }, sounds = { { 0.15, "cloth" }, { 1.2, "swish" }, { 1.5, "swish" }, { 2.2, "cloth" }, { 4.6, "cloth" } } },
	-- up beside your face: two short bursts
	drill = { len = 5,
		{ 0.75, p = { 12.8, 4, -6 }, a = { 0.6, -0.3, 0.74 }, n = { -0.2, 1, 0.1 } },
		{ 1.6, p = { 12.6, 3.8, -5.6 }, a = { 0.55, -0.5, 0.66 }, n = { -0.2, 1, 0.1 } },
		{ 2.9, p = { 12.6, 3.8, -5.6 }, a = { 0.55, -0.5, 0.66 }, n = { -0.2, 1, 0.1 } },
		{ 3.7, p = { 12.4, 3.9, -5.8 }, a = { 0.4, -0.72, 0.56 }, n = { -0.2, 0.9, 0.4 }, roll = -20 },
		{ 4.3, p = { 13, 4.1, -6.4 }, a = { 0.75, -0.3, 0.55 }, n = { -0.2, 1, 0.1 } },
		shake = { 1.7, 2.75, 0.05, 27 }, sounds = { { 0.15, "cloth" }, { 1.7, "rev" }, { 2.35, "rev" }, { 3.2, "cloth" }, { 4.4, "grip" } } },
}

-- Both hands stay where they grip and the whole thing is turned between them.
-- { time, { forward, right, up }, { nose up, turned left, rolled }, pulled apart }
-- from the way it is held, in inches and degrees
local TWO = {
	bulk = { len = 5.4, sounds = { { 0.2, "cloth" }, { 1.9, "cloth" }, { 3.55, "slap" }, { 4.4, "cloth" } },
		{ 0.9, { -1, -0.5, 2.2 }, { 8, 12, 8 } }, { 1.8, { -1, -0.8, 2.6 }, { 5, 18, -16 } }, { 2.7, { -1, 0.5, 2.7 }, { -4, -14, 16 } },
		{ 3.2, { 0, 0, 3.6 }, { 5, 0, 0 } }, { 3.52, { 0, 0, -2 }, { -6, 0, 0 } }, { 4.1, { 0, 0, 0.9 }, { 4, 0, 0 } } },
	-- the point raised and looked at from both sides, then two short jabs
	pole = { len = 6, sounds = { { 0.2, "cloth" }, { 1.4, "cloth" }, { 3.42, "swish" }, { 4.12, "swish" }, { 5.2, "grip" } },
		{ 0.9, { -1, 1, 3.4 }, { 14, 6, 0 } }, { 1.7, { -1.5, 1.2, 4 }, { 22, -8, 22 } }, { 2.5, { -1.5, 1, 4 }, { 20, 4, -20 } },
		{ 3.2, { -3, 1, 2.2 }, { 10, -4, 0 } }, { 3.5, { 4.5, -1, 2.8 }, { 10, -6, 0 } }, { 3.9, { -2.5, 1, 2.4 }, { 10, -4, 0 } }, { 4.2, { 5, -1, 3.2 }, { 12, -6, 0 } },
		{ 5, { 0, 0.4, 1.2 }, { 5, 0, 0 } } },
	-- the left hand holds it near the head, so both stay on: heaved up, tilted to see one
	-- face and the other, then hoisted once more and let drop into the hands
	haul = { len = 6, sounds = { { 0.2, "cloth" }, { 1.5, "cloth" }, { 2.6, "cloth" }, { 4.2, "slap" }, { 5.1, "grip" } },
		{ 0.9, { 1, 0.6, 1.2 }, { 10, 0, 10 } }, { 1.8, { 1.6, 0.4, 1.8 }, { 26, -16, -8 } }, { 2.9, { 1.6, 0.8, 1.6 }, { -14, 14, -4 } },
		{ 3.75, { 1, 0.4, 4 }, { 14, 0, 12 } }, { 4.2, { 0.6, 0.2, -2.4 }, { -5, 0, -5 } }, { 4.65, { 0.4, 0, 0.7 }, { 3, 0, 3 } }, { 5.3, { 0, 0, 0.2 }, { 1, 0, 0 } } },
	-- lined up, two strokes to get the feel and one that counts
	cue = { len = 6, sounds = { { 0.2, "cloth" }, { 1.4, "cloth" }, { 4.15, "swish" }, { 5.2, "grip" } },
		{ 0.9, { -1, 1, 3 }, { 10, 4, 0 } }, { 1.6, { -1, 1.4, 4.2 }, { 14, -12, 0 } }, { 2.2, { -2.5, 1.4, 4.2 }, { 14, -12, 0 } }, { 2.6, { 1, 0.8, 4.2 }, { 14, -12, 0 } },
		{ 3.1, { -2.5, 1.4, 4.2 }, { 14, -12, 0 } }, { 3.5, { 1, 0.8, 4.2 }, { 14, -12, 0 } }, { 4, { -3.4, 1.6, 4 }, { 14, -12, 0 } }, { 4.25, { 5, -0.4, 4 }, { 14, -12, 0 } },
		{ 5, { 0, 0.4, 1.4 }, { 5, 0, 0 } } },
	-- tipped towards you to look inside
	pot = { len = 4.8, sounds = { { 0.2, "cloth" }, { 1.5, "cloth" }, { 3.6, "ding" }, { 4, "cloth" } },
		{ 0.9, { -1, 0, 2 }, { 24, 0, 0 } }, { 1.7, { -1.5, -0.4, 2.6 }, { 36, 6, 8 } }, { 2.6, { -1.5, 0.4, 2.6 }, { 34, -6, -8 } },
		{ 3.6, { 0, 0, 0.6 }, { 4, 0, 0 } } },
	-- is there anything left in it: shaken
	shake = { len = 4.8, sounds = { { 0.2, "cloth" }, { 1.36, "swish" }, { 1.76, "swish" }, { 2.16, "swish" }, { 3.6, "cloth" } },
		{ 0.9, { -1, 0, 1.6 }, { 8, 8, 6 } }, { 1.3, { -0.5, 0, 3 }, { 8, 4, 0 } }, { 1.5, { -0.5, 0, -0.8 }, { 6, 4, 0 } }, { 1.7, { -0.5, 0, 3 }, { 8, 0, 0 } },
		{ 1.9, { -0.5, 0, -0.8 }, { 6, 0, 0 } }, { 2.1, { -0.5, 0, 2.6 }, { 8, 0, 0 } }, { 2.9, { -1, 0.4, 2.4 }, { 12, -14, 10 } }, { 3.8, { 0, 0, 0.8 }, { 4, 0, 0 } } },
	wire = { len = 5.2, sounds = { { 0.2, "cloth" }, { 1.44, "wire" }, { 2.5, "wire" }, { 4.2, "cloth" } },
		{ 0.8, { 1.4, 0, -1.6 }, { 8, 0, 8 } }, { 1.44, { 1.6, 0, -1.2 }, { 12, 8, -14 }, 1.4 }, { 2, { 1.2, 0, -1.6 }, { 10, 4, -4 }, 0 },
		{ 2.5, { 1.6, 0, -1.2 }, { 10, -8, 14 }, 1.6 }, { 3.2, { 1, 0, -1.4 }, { 14, 0, 4 }, 0 }, { 4.1, { 0.5, 0, -0.8 }, { 8, 0, 0 }, 0.4 } },
}

-- What the weapon does of its own accord, in the hand but not fixed to it.
-- { from, to, how, turns }
--   twirl  round the first finger, end over end, the other fingers out of its way
--   roll   about its own length, between the fingers
--   slide  drops through the hand by so many inches and is pushed up again
-- A weapon both hands are on can only be rolled.
local FREE = {
	knife = { { 0.95, 1.65, "twirl", 1 }, { 4.15, 4.8, "roll", 1 } },
	wipe = { { 0.9, 1.6, "twirl", 1 }, { 2.3, 2.95, "roll", 1 }, { 4, 4.75, "twirl", 1 } },
	point = { { 0.85, 1.5, "twirl", 1 }, { 2.25, 2.95, "roll", 1 }, { 4.35, 5, "roll", 1 } },
	sog = { { 1.05, 1.75, "twirl", 1 }, { 1.95, 2.6, "roll", 1 }, { 3.05, 3.75, "twirl", -1 }, { 4.8, 5.4, "roll", 1 } },
	snip = {},
	flip = { { 0.85, 1.65, "twirl", 2 }, { 3.55, 4.4, "twirl", -1 } },
	fine = { { 1.05, 2, "roll", 1 }, { 4.25, 4.95, "twirl", 1 } },
	driver = { { 0.75, 1.95, "roll", 3 }, { 2.4, 3.1, "twirl", 1 }, { 3.95, 4.7, "twirl", 1 } },
	glass = { { 1, 2.3, "roll", 1 } },
	blade = { { 4.75, 5.5, "twirl", 1 } },
	chop = { { 4.65, 5.3, "twirl", 1 } },
	sword = { { 4.3, 4.95, "roll", 1 }, { 5.75, 6.45, "twirl", 1 } },
	salute = { { 2.4, 3.5, "roll", 1 }, { 4.9, 5.7, "roll", -1 } },
	axe = { { 4.2, 4.75, "roll", 1 }, { 4.85, 5.4, "slide", 3.5 } },
	toss = { { 3.9, 4.8, "roll", 2 } },
	hammer = { { 3.2, 3.75, "roll", 1 }, { 4.1, 4.9, "twirl", 1 } },
	blunt = { { 0.7, 1.7, "roll", 2 }, { 4.4, 5.1, "twirl", 1 } },
	pipe = { { 1.9, 3, "roll", 2 }, { 4.5, 5.2, "twirl", 1 } },
	stun = { { 0.9, 1.7, "roll", 1 }, { 3.5, 4.5, "twirl", 2 } },
	pan = { { 1, 1.65, "roll", 1 }, { 4.3, 5, "twirl", 1 } },
	bat = { { 1.1, 1.8, "roll", 1 }, { 2.95, 3.65, "roll", 2 }, { 5, 5.6, "roll", -1 } },
	golf = { { 2.2, 3, "roll", 1 }, { 4.9, 5.5, "roll", -1 } },
	heavy = { { 3.15, 3.9, "roll", 1 }, { 5.3, 6, "roll", -1 } },
	head = { { 3, 3.7, "roll", 1 }, { 5.2, 5.9, "roll", -1 } },
	shovel = { { 2.85, 3.5, "roll", 1 }, { 4.6, 5.3, "roll", -1 } },
	brick = { { 0.95, 1.7, "roll", 1 }, { 3.3, 4.1, "roll", -1 } },
	mug = { { 4, 4.7, "twirl", 1 } },
	bottle = { { 1.95, 2.6, "roll", 1 }, { 3.75, 4.6, "twirl", 1 } },
	drill = { { 3.45, 4.2, "twirl", 1 } },
	pole = { { 1, 1.9, "roll", 1 }, { 4.4, 5.1, "roll", -1 } },
	cue = { { 0.6, 1.5, "roll", 2 }, { 4.6, 5.3, "roll", -1 } },
	haul = { { 2, 2.8, "roll", 1 }, { 4.7, 5.3, "roll", -1 } },
}
-- how loosely it sits: a light thing in one hand gives the most
local LOOSE = { sword = 0.7, blade = 0.8, salute = 0.45, bat = 0.5, golf = 0.6, heavy = 0.4, head = 0.45, shovel = 0.5, pole = 0.4, haul = 0.4, cue = 0.5, bulk = 0.3, wire = 0, pot = 0.4, shake = 0.4 }

-- everything in a little less of a hurry than it is written
local PACE = 1.05
local SOUNDS = {
	cloth = function() return "player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 0.35, math.random(100, 116) end,
	snip = function() return "fractured/med/snip.wav", 0.55, math.random(98, 108) end,
	slide = function() return "weapons/knife/knife_deploy1.wav", 0.16, math.random(84, 92) end,
	wipe = function() return "player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 0.6, math.random(84, 92) end,
	grip = function() return "physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", 0.12, math.random(120, 135) end,
	slap = function() return "physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 0.32, math.random(112, 126) end,
	swish = function() return "weapons/iceaxe/iceaxe_swing1.wav", 0.18, math.random(108, 122) end,
	knock = function() return "physics/body/body_medium_impact_soft" .. math.random(7) .. ".wav", 0.3, math.random(135, 150) end,
	ding = function() return "physics/metal/metal_solid_impact_soft" .. math.random(3) .. ".wav", 0.22, math.random(128, 145) end,
	thud = function() return "physics/concrete/concrete_impact_soft" .. math.random(3) .. ".wav", 0.3, math.random(95, 108) end,
	prick = function() return "player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 0.4, 135 end,
	wire = function() return "weapons/crossbow/bolt_load1.wav", 0.12, math.random(140, 155) end,
	spark = function(wep)
		local at = MI.Middle(wep, 0.92)
		if at then
			local fx = EffectData()
			fx:SetOrigin(at)
			fx:SetNormal(VectorRand())
			fx:SetMagnitude(1)
			fx:SetScale(1)
			fx:SetRadius(1)
			util.Effect("ElectricSpark", fx, true, true)
		end
		return "weapons/stunstick/spark" .. math.random(3) .. ".wav", 0.3, math.random(98, 112)
	end,
	rev = function() return "drill.mp3", 0.3, math.random(98, 106) end,
}
---------------------------------------------------------------------------
-- measuring: the points of what is really drawn, seen from the right hand
---------------------------------------------------------------------------
local measured = {}
local MAX_POINTS = 700

local function Points(model, skinned)
	local all, binds = util.GetModelMeshes(model:GetModel())
	if not all then return end
	-- what is not drawn does not count: many held models come with a pair of arms, a torch
	local hidden = {}
	for i, name in ipairs(model:GetMaterials() or {}) do
		if string.upper(model:GetSubMaterial(i - 1) or "") == "NULL" then hidden[string.lower(name)] = true end
	end
	local meshes = {}
	for _, part in ipairs(all) do
		local name = string.lower(part.material or "")
		if not hidden[name] and not string.find(name, "/hands", 1, true) and not string.find(name, "sleeve", 1, true) and not string.find(name, "maglite", 1, true) then meshes[#meshes + 1] = part end
	end
	if #meshes == 0 then meshes = all end
	local total = 0
	for _, part in ipairs(meshes) do total = total + #(part.triangles or {}) end
	local every = math.max(math.floor(total / MAX_POINTS), 1)
	local out, scale = {}, model:GetModelScale() or 1
	-- drawn bigger or smaller than it was made: the bones know nothing about that
	local root = scale ~= 1 and model:GetPos()
	local i = 0
	local mats, names = {}, {}
	for _, part in ipairs(meshes) do
		for _, v in ipairs(part.triangles or {}) do
			i = i + 1
			if i % every == 0 then
				local w = v.weights and v.weights[1]
				local id = w and w.bone or 0
				local name = names[id]
				if name == nil then
					name = model:GetBoneName(id) or ""
					names[id] = name
				end
				-- the arms that come with a held model are never drawn
				if not (skinned and (string.find(name, "Bip01", 1, true) or string.find(name, "Finger", 1, true))) then
					local m = mats[id]
					if m == nil then
						local bm, bind = model:GetBoneMatrix(id), binds and binds[id]
						m = bm and bind and bind.matrix and bm * bind.matrix or false
						if root and bm and math.abs(bm:GetScale().x - 1) > 0.01 then root = false end
						mats[id] = m
					end
					local p = m and m * v.pos
					if p and root then p = root + (p - root) * scale end
					out[#out + 1] = p or model:LocalToWorld(v.pos * scale)
				end
			end
		end
	end
	return out
end

-- axis: grip to tip. flat: the thinnest way through it. len / back: how far it goes
-- past the hand on either side. All in the space of the right hand
function MI.Measure(wep)
	local class = wep:GetClass()
	-- (a hammer lies the other way round in its second mode)
	if wep.ModePoses then class = class .. wep:GetNetVar("AttackMode", 1) end
	local m = measured[class]
	if m ~= nil then return m or nil end
	local hm = wep.hgDrawnHand
	-- drawn, swung or turned over right now: that is not how it is held, and the numbers
	-- are kept for the whole game
	local moving = wep.hgSwapAt or not wep.cycling and (wep.animtime or 0) > CurTime()
	if wep.hgStillAt and CurTime() - wep.hgStillAt > 4 then wep.hgStillAt = nil end
	if moving and CurTime() - (wep.hgStillAt or CurTime()) < 1.5 then
		wep.hgStillAt = wep.hgStillAt or CurTime()
		wep.hgDrawnHand = nil
		return
	end
	wep.hgStillAt = nil
	if not hm then wep.hgWantMeasure = true return end -- the next time it is drawn
	wep.hgWantMeasure, wep.hgDrawnHand = nil, nil
	local holder = wep.worldModel
	local seen = IsValid(wep.worldModel2) and wep.worldModel2 or holder
	if not IsValid(seen) then return end
	measured[class] = false
	local pts = Points(seen, seen == holder)
	if not pts or #pts < 8 then return end
	local hp, ha = hm:GetTranslation(), hm:GetAngles()
	local mid = Vector()
	for i, p in ipairs(pts) do
		p = WorldToLocal(p, angle_zero, hp, ha)
		pts[i] = p
		mid:Add(p)
	end
	mid:Div(#pts)
	-- the longest line through it: the farthest point from the middle, then the
	-- farthest from that
	local function Far(from)
		local best, d = pts[1], -1
		for _, p in ipairs(pts) do
			local q = p:DistToSqr(from)
			if q > d then best, d = p, q end
		end
		return best
	end
	local a = Far(mid)
	local b = Far(a)
	local grip = Vector(3.4, 0.9, 0) -- the middle of the closed hand
	local swap = a:DistToSqr(grip) > b:DistToSqr(grip)
	-- a spear: the left hand leads, so its point is on the little finger's side of the right one
	if SPEAR[class] then swap = a.z > b.z end
	-- a bat, a sledgehammer: the head is the thick end, wherever the hands are
	if LONG[kindOf[class]] then
		local ax, l = (b - a):GetNormalized(), a:Distance(b)
		local wa, wb, na, nb = 0, 0, 0, 0
		for _, p in ipairs(pts) do
			local d = (p - a):Dot(ax)
			local off = (p - a - ax * d):Length()
			if d < l * 0.22 then wa, na = wa + off, na + 1 elseif d > l * 0.78 then wb, nb = wb + off, nb + 1 end
		end
		if na > 4 and nb > 4 then wa, wb = wa / na, wb / nb if math.max(wa, wb) > math.min(wa, wb) * 1.25 then swap = wa > wb end end
	end
	if swap ~= (BACKWARDS[class] or false) then a, b = b, a end
	local axis = b - a
	axis:Normalize()
	if wep.BladeAxis then axis = Vector(wep.BladeAxis) end
	-- across it: the direction it is widest in, and the flat is square to that
	local s1 = axis:Cross(math.abs(axis.z) < 0.8 and Vector(0, 0, 1) or Vector(1, 0, 0))
	s1:Normalize()
	local s2 = axis:Cross(s1)
	local xx, yy, xy, len, back = 0, 0, 0, -99, 99
	local off = mid - axis * mid:Dot(axis)
	for _, p in ipairs(pts) do
		local d = (p - grip):Dot(axis)
		len, back = math.max(len, d), math.min(back, d)
		if d > 2 then
			local q = p - off
			local x, y = q:Dot(s1), q:Dot(s2)
			xx, yy, xy = xx + x * x, yy + y * y, xy + x * y
		end
	end
	local turn = 0.5 * math.atan2(2 * xy, xx - yy)
	local wide = s1 * math.cos(turn) + s2 * math.sin(turn)
	local flat = axis:Cross(wide)
	flat:Normalize()
	-- 0 for a sheet of metal, 1 for something round
	local mean, dev = (xx + yy) * 0.5, math.sqrt(((xx - yy) * 0.5) ^ 2 + xy * xy)
	local round = mean + dev > 0 and math.sqrt(math.max(mean - dev, 0) / (mean + dev)) or 1
	m = { axis = axis, flat = flat, round = round, len = math.Clamp(len, 3, 60), back = back, grip = grip, line = off - axis * off:Dot(axis) }
	-- the middle of the thing itself every tenth of the way from the hand to its end: hardly
	-- one of them goes through the middle of the hand
	local sum, count = {}, {}
	for _, p in ipairs(pts) do
		local k = math.min(math.floor((p - grip):Dot(axis) / m.len * 10 + 0.5), 10)
		if k >= 0 then
			sum[k] = (sum[k] or Vector()) + p
			count[k] = (count[k] or 0) + 1
		end
	end
	local core, last = {}, nil
	for k = 0, 10 do
		if sum[k] then
			local at = sum[k] / count[k]
			core[k] = at - axis * (at - grip):Dot(axis)
			-- a plain handle has no points of its own between its ends
			for j = (last or -1) + 1, k - 1 do
				core[j] = last and LerpVector((j - last) / (k - last), core[last], core[k]) or core[k]
			end
			last = k
		end
	end
	for k = (last or -1) + 1, 10 do core[k] = last and core[last] or grip end
	m.core = core
	-- The visible ends, including their offset from the grip/longest axis.
	-- A contact animation needs the butt itself rather than a point on that axis.
	local tip, heel, nt, nh = Vector(), Vector(), 0, 0
	for _, p in ipairs(pts) do
		local d = (p - grip):Dot(axis)
		if d >= len - 0.12 then tip, nt = tip + p, nt + 1 end
		if d <= back + 0.2 then heel, nh = heel + p, nh + 1 end
	end
	m.tip, m.butt = nt > 0 and tip / nt or nil, nh > 0 and heel / nh or nil
	measured[class] = m
	wep.hgMeasure = m
	return m
end

---------------------------------------------------------------------------
-- playing it
---------------------------------------------------------------------------
local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function Sound(wep, st, list, t)
	for i, s in ipairs(list or {}) do
		if t >= s[1] and (st.heard or 0) < i then
			st.heard = i
			local path, vol, pitch = SOUNDS[s[2]](wep)
			wep:EmitSound(path, 60, pitch, vol, CHAN_AUTO)
		end
	end
end

---------------------------------------------------------------------------
-- one curve through every pose: it slows where it turns round and nowhere else,
-- never swings past a pose, and speed is never lost or gained in a jump
---------------------------------------------------------------------------
local function Slope(h1, d1, h2, d2)
	if d1 * d2 <= 0 then return 0 end
	local a, b = 2 * h2 + h1, h2 + 2 * h1
	return (a + b) / (a / d1 + b / d2)
end
-- tm: the times, get(i): the value at pose i, i: the pose before t
local function Curve(tm, get, i, t)
	local h = tm[i + 1] - tm[i]
	local y1, y2 = get(i), get(i + 1)
	local d = (y2 - y1) / h
	local m1, m2 = 0, 0
	if tm[i - 1] then
		local hb = tm[i] - tm[i - 1]
		m1 = Slope(hb, (y1 - get(i - 1)) / hb, h, d)
	end
	if tm[i + 2] then
		local ha = tm[i + 2] - tm[i + 1]
		m2 = Slope(h, d, ha, (get(i + 2) - y2) / ha)
	end
	local s = math.Clamp((t - tm[i]) / h, 0, 1)
	local s2, s3 = s * s, s * s * s
	return (2 * s3 - 3 * s2 + 1) * y1 + (s3 - 2 * s2 + s) * h * m1 + (3 * s2 - 2 * s3) * y2 + (s3 - s2) * h * m2
end
local function Times(def)
	if def.times then return def.times end
	local tm = { 0 }
	for i, key in ipairs(def) do tm[i + 1] = key[1] end
	tm[#tm + 1] = def.len
	def.times = tm
	return tm
end
local function At(tm, t)
	for i = #tm - 1, 1, -1 do if t >= tm[i] then return i end end
	return 1
end

-- what an arm does with that: it has weight, so it follows without a corner
local function Follow(st, name, want, dt, time)
	local x, v = st.x[name], st.v[name] or 0
	if not x then st.x[name] = want return want end
	if dt <= 0 then return x end
	local o = 2 / time
	local e = math.exp(-o * dt)
	local c = x - want
	local q = (v + o * c) * dt
	st.v[name] = (v - o * q) * e
	x = want + (c + q) * e
	st.x[name] = x
	return x
end
local function Smoother(x)
	x = math.Clamp(x, 0, 1)
	return x * x * x * (x * (x * 6 - 15) + 10)
end

-- turning is done with quaternions { x, y, z, w }: half a turn is as even as a small one
local function Quat(fw, up)
	local lf = up:Cross(fw)
	local a, b, c, d, e, g, h, i, j = fw.x, lf.x, up.x, fw.y, lf.y, up.y, fw.z, lf.z, up.z
	local tr = a + e + j
	if tr > 0 then
		local s = math.sqrt(tr + 1) * 2
		return { (i - g) / s, (c - h) / s, (d - b) / s, s / 4 }
	elseif a > e and a > j then
		local s = math.sqrt(1 + a - e - j) * 2
		return { s / 4, (b + d) / s, (c + h) / s, (i - g) / s }
	elseif e > j then
		local s = math.sqrt(1 + e - a - j) * 2
		return { (b + d) / s, s / 4, (g + i) / s, (c - h) / s }
	end
	local s = math.sqrt(1 + j - a - e) * 2
	return { (c + h) / s, (g + i) / s, s / 4, (d - b) / s }
end
local function Dot4(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] + a[4] * b[4] end
-- the same turn, written the way that is nearer to `to`
local function Near(q, to)
	if Dot4(q, to) >= 0 then return q end
	return { -q[1], -q[2], -q[3], -q[4] }
end
-- back to where it points and where its flat faces
local function Axes(q)
	local l = math.sqrt(Dot4(q, q))
	if l < 0.0001 then return Vector(1, 0, 0), Vector(0, 0, 1) end
	local x, y, z, w = q[1] / l, q[2] / l, q[3] / l, q[4] / l
	return Vector(1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w)),
		Vector(2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y))
end
-- part of the way from one angle to another
local function Between(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	local q = Quat(a:Forward(), a:Up())
	local p = Near(Quat(b:Forward(), b:Up()), q)
	local o = {}
	for i = 1, 4 do o[i] = Lerp(k, q[i], p[i]) end
	local fw, up = Axes(o)
	return fw:AngleEx(up)
end-- the arm runs out of length gently instead of against a wall
local function Reach(fr, side, pos, len)
	local s = fr[side]
	local d = pos - s
	local l = d:Length()
	local soft = len - 4
	if l <= soft then return pos end
	return s + d * ((len - 4 * math.exp((soft - l) / 4)) / l)
end

local function Busy(wep, ply)
	if wep.GetInAttack and wep:GetInAttack() or wep.GetBlocking and wep:GetBlocking() then return true end
	if ply.suiciding or ply:GetNWFloat("InLegKick", 0) > CurTime() or wep.hgCharge or wep.hgSwapAt then return true end
	return hg.KeyDown(ply, IN_ATTACK) or hg.KeyDown(ply, IN_ATTACK2) or hg.KeyDown(ply, IN_RELOAD) or ply:IsSprinting()
end

local EYE = Angle()
-- the frame the poses are in: your view, but not all the way up or down with it.
-- Turning the head, the hands come after it a little late
local function View(ply, st, dt)
	local eye = hg.eye(ply)
	if not eye then return end
	local look = ply:EyeAngles()
	local p, y = math.Clamp(math.NormalizeAngle(look.p), -40, 50), look.y
	if st.lookY and dt > 0 then
		st.lagY = math.Clamp((st.lagY or 0) - math.NormalizeAngle(y - st.lookY) * 0.22, -5, 5) * math.exp(-dt * 7)
		st.lagP = math.Clamp((st.lagP or 0) - (p - st.lookP) * 0.22, -4, 4) * math.exp(-dt * 7)
	end
	if dt > 0 or not st.lookY then st.lookY, st.lookP = y, p end
	EYE.p, EYE.y, EYE.r = p + Follow(st, "lagP", st.lagP or 0, dt, 0.09), y + Follow(st, "lagY", st.lagY or 0, dt, 0.09), 0
	return eye, EYE:Forward(), EYE:Right(), EYE:Up()
end

-- where the palm is and how it lies, for each thing the left hand can do
local function LeftPose(want, st, m, tip, flat, grip, k, eye, f, r, u)
	-- no higher than this: from there on the sleeve would hang across your eyes
	local up = tip:Dot(u)
	if up > 0.1 then k = math.min(k, math.max((-5 - (grip - eye):Dot(u)) / (m.len * up), 0.1)) end
	local point = grip + tip * (m.len * k)
	-- the side the hand comes from: below, and away from the eyes. Decided once
	if not st.under then st.under = flat:Dot(u - f * 0.4) > 0 and -1 or 1 end
	local under = flat * st.under
	local edge = tip:Cross(flat)
	if not st.edge then st.edge = edge:Dot(r) > 0 and -1 or 1 end
	edge = edge * st.edge
	if want == "run" then
		return point + under * 1.3, r * 0.75 + f * 0.6 + u * 0.15, -under, { -8, -14, -8, amp = 0.05, rate = 2 }, under
	elseif want == "wipe" then
		-- thumb on one side, fingers round the other
		return point + under * 0.7 - edge * 0.6, r * 0.75 + f * 0.6 + u * 0.15, -under, { -34, -44, -30, amp = 0.05, rate = 3, thumb = Angle(-14, 18, 0) }, under
	elseif want == "edge" then
		return point + edge * 3 - r * 1.2 - u * 0.8, u * 0.7 + r * 0.55 + f * 0.3, -edge,
			{ -30, -46, -24, amp = 0.05, rate = 3, thumb = Angle(-10, 14, 0) }, edge
	elseif want == "tip" then
		return point + tip * 4.4 - u * 1.4, -tip + u * 0.35, r * 0.4 - u * 0.9, { -6, -10, -6 }, tip
	elseif want == "knock" then
		-- twice, from the wrist
		local s = st.t - 3.14
		local hit = s > 0 and s < 0.72 and math.sin(s / 0.36 * math.pi) ^ 2 or 0
		return point - r * (5.4 - 1.8 * hit) + u * 0.6, r * 0.7 + f * 0.6 + u * 0.2, -u * 0.8 - f * 0.3, { -62, -70, -40 }, -r
	end
	-- palm: open where the head will come down, giving as it lands
	local down = (f * 0.32 - r * 0.94 + u * 0.1):GetNormalized()
	local give = math.max(0, 1 - (point - (grip + down * (m.len * k))):Length() / 5)
	return grip + down * (m.len * k) - u * (1.8 + 0.5 * give), f * 0.75 + r * 0.55, u, { -16, -26, -16, amp = 0.1, rate = 5 }, -u
end

-- the side of it that is turned to where the pose wants the flat: `by` degrees round it
local function Side(m, by)
	local q = Angle()
	q:RotateAroundAxis(m.axis, by)
	local n = Vector(m.flat)
	n:Rotate(q)
	return n
end
-- the hand that makes the weapon lie like that
local function Hold(m, side) return (select(2, WorldToLocal(vector_origin, angle_zero, vector_origin, m.axis:AngleEx(side)))) end
local function Arm(ply, fr, side, pos, ang)
	local pole = H.ElbowFor(fr, side, pos, ang)
	local elbow = H.Elbow(ply, fr[side], pole, pos)
	return pole, (pos - elbow):GetNormalized()
end
-- From one pose to the next there are two ways round: the one that is easier on the
-- wrist, and of two that are the same to it the shorter one. from / to: { Q, p, roll }
local function Way(arm, from, to)
	local a, b = from[1], to[1]
	local d = Dot4(a, b)
	if math.abs(d) > 0.92 then return Near(b, a) end
	local best, pick
	for _, s in ipairs({ 1, -1 }) do
		local q = { b[1] * s, b[2] * s, b[3] * s, b[4] * s }
		local sum = (math.deg(math.acos(math.Clamp(d * s, -1, 1))) * 0.22) ^ 2
		for _, k in ipairs({ 0.25, 0.5, 0.75 }) do
			local j = 1 - k
			sum = sum + arm({ a[1] * j + q[1] * k, a[2] * j + q[2] * k, a[3] * j + q[3] * k, a[4] * j + q[4] * k },
				{ from[2][1] * j + to[2][1] * k, from[2][2] * j + to[2][2] * k, from[2][3] * j + to[2][3] * k }, from[3] * j + to[3] * k)
		end
		if not best or sum < best then best, pick = sum, q end
	end
	return pick
end

-- Every weapon lies in the hand its own way, and a wrist can't do everything. Which side
-- is shown is what suits it best over all the poses (either flat of a blade will do,
-- something round has none), then each pose may be turned a little further about the
-- weapon's own length. Worked out once per weapon
local FACELESS = { blunt = true, pipe = true, stun = true, bat = true, driver = true, bottle = true, brick = true, heavy = true }
-- what it costs an arm to hold it like that
local function ArmCost(ply, fr, m, side, eye, f, r, u)
	local own = Hold(m, side)
	return function(Q, p, turn)
		local a, n = Axes(Q)
		a, n = f * a.x + r * a.y + u * a.z, f * n.x + r * n.y + u * n.z
		local _, ang = LocalToWorld(vector_origin, own, vector_origin, a:AngleEx(n))
		if turn ~= 0 then ang:RotateAroundAxis(a, turn) end
		local _, fore = Arm(ply, fr, "R", eye + f * p[1] + r * p[2] + u * p[3], ang)
		local _, off = H.Bend(fore, ang)
		local bend = math.deg(math.acos(math.Clamp(fore:Dot(ang:Forward()), -1, 1)))
		return off * off + bend * bend * 0.1
	end
end
local function Plan(ply, fr, def, m, eye, f, r, u, kind)
	m.plans = m.plans or {}
	local plan = m.plans[def]
	if plan then return plan end
	local face = FACELESS[kind] and 0 or 1 - (m.round or 0)
	local best, arm
	plan = { roll = {}, Q = {} }
	for by = 0, 330, 30 do
		local side = Side(m, by)
		local cost, sum = ArmCost(ply, fr, m, side, eye, f, r, u), (face * math.sin(math.rad(by)) * 34) ^ 2 * #def
		for _, key in ipairs(def) do
			local turn = key.roll or 0
			sum = sum + math.min(cost(key.Q, key.p, turn), cost(key.Q, key.p, turn + 40) + 250, cost(key.Q, key.p, turn - 40) + 250)
			if best and sum >= best then break end
		end
		if not best or sum < best then best, plan.side, arm = sum, side, cost end
	end
	for i, key in ipairs(def) do
		local least
		for turn = -70, 70, 10 do
			local c = arm(key.Q, key.p, (key.roll or 0) + turn) + (turn * (0.25 + 0.3 * face)) ^ 2
			if not least or c < least then least, plan.roll[i] = c, (key.roll or 0) + turn end
		end
		plan.Q[i] = i == 1 and key.Q or Way(arm, { plan.Q[i - 1], def[i - 1].p, plan.roll[i - 1] }, { key.Q, key.p, plan.roll[i] })
	end
	m.plans[def] = plan
	return plan
end
local function Bump(t, at, wide)
	local x = (t - at) / wide
	return math.abs(x) < 1 and math.cos(x * math.pi * 0.5) ^ 2 or 0
end

-- roughly where the forearm points with the hand there (forward, right, up from the eyes)
local function Straight(p)
	local from, to = Vector(-1, 7, -10), Vector(p[1], p[2], p[3])
	local d = to - from
	local l = d:Length()
	d:Normalize()
	local out = Vector(0, 0.75, -0.66)
	out = (out - d * out:Dot(d)):GetNormalized()
	return (d * (l * 0.5) - out * math.sqrt(math.max(137 - l * l * 0.25, 1))):GetNormalized()
end

---------------------------------------------------------------------------
-- the weapon itself. It has weight and is only held by fingers: when the hand turns it
-- stays behind for a moment, swings past and settles, and now and then it is let go to
-- spin. ang: how the hand lies, both: a second hand is on it
---------------------------------------------------------------------------
-- the turn from one angle to another, as an axis as long as it is wide (radians)
local function Turned(from, to)
	local a, b = Quat(from:Forward(), from:Up()), Quat(to:Forward(), to:Up())
	local x, y, z, w = -a[1], -a[2], -a[3], a[4]
	local qx = b[4] * x + b[1] * w + b[2] * z - b[3] * y
	local qy = b[4] * y - b[1] * z + b[2] * w + b[3] * x
	local qz = b[4] * z + b[1] * y - b[2] * x + b[3] * w
	local qw = b[4] * w - b[1] * x - b[2] * y - b[3] * z
	if qw < 0 then qx, qy, qz, qw = -qx, -qy, -qz, -qw end
	local out = Vector(qx, qy, qz)
	local s = out:Length()
	if s < 0.00001 then return Vector() end
	return out * (2 * math.atan2(s, qw) / s)
end

local function FreeNow(wpn, st, t)
	for i, k in ipairs(FREE[st.kind] or {}) do
		if t > k[1] and t < k[2] then return k, (t - k[1]) / (k[2] - k[1]), i end
	end
end

local function Loose(ply, wpn, st, m, t, w, dt, ang, fore, both)
	local out = { grip = m.grip }
	wpn.hgFree = out
	if m.about then
		local len = st.def.len
		local a, b = Smoother((t - 0.12) / 0.5), Smoother((len - 0.12 - t) / 0.55)
		out.over, out.overBy = m.about, 180 * m.way * math.min(a, b) * w
		local open = math.sin(math.min(a, b) * math.pi)
		if open > 0.02 then H.Fingers(ply, "R", { -20, -30, -18, w = open * w, amp = 0.3, rate = 9, lag = 0.9, thumb = Angle(-12, 14, 0) }) end
	end
	-- left behind by the hand
	local loose = (LOOSE[st.kind] or 1) * (both and 0.6 or 1)
	local e, ev = st.loose or Vector(), st.looseV or Vector()
	if st.looseAng and dt > 0 then
		local d = Turned(st.looseAng, ang)
		if d:Length() < 1.2 then e = e - d * (0.55 * loose) end
		local axis = LocalToWorld(m.axis, angle_zero, vector_origin, ang)
		-- its own weight pulls the end down
		local sag = axis:Cross(Vector(0, 0, -1)) * (0.05 * loose)
		local stiff, damp, left = 130, 13, dt
		while left > 0 do
			local h = math.min(left, 0.01)
			left = left - h
			ev = ev + ((sag - e) * stiff - ev * damp) * h
			e = e + ev * h
		end
		local l, max = e:Length(), 0.42 * loose
		if l > max and l > 0 then e = e * (max / l) end
	end
	if dt > 0 or not st.looseAng then st.looseAng = Angle(ang) end
	st.loose, st.looseV = e, ev
	local l = e:Length()
	if l > 0.001 then out.lag, out.lagBy = e / l, math.deg(l) * w end

	-- let go to spin
	local k, x, i = FreeNow(wpn, st, t)
	if not k then return end
	local how = both and "roll" or k[3]
	local env = math.min(Smooth(x / 0.16), Smooth((1 - x) / 0.16)) * w
	if (st.spun or 0) ~= i and x < 0.5 then
		st.spun = i
		if how == "twirl" then wpn:EmitSound("weapons/iceaxe/iceaxe_swing1.wav", 55, math.random(120, 135), 0.1, CHAN_AUTO)
		else wpn:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55, 122, 0.3, CHAN_AUTO) end
	elseif st.spun == i and x > 0.9 then
		st.spun = i + 0.5
		wpn:EmitSound("physics/flesh/flesh_impact_hard" .. math.random(6) .. ".wav", 55, math.random(125, 140), 0.1, CHAN_AUTO)
	end
	-- quick away, and caught before it has quite stopped
	local s = x < 0.5 and 0.5 * (x * 2) ^ 1.5 or 1 - 0.5 * ((1 - x) * 2) ^ 1.7
	local axis = LocalToWorld(m.axis, angle_zero, vector_origin, ang)
	if how == "slide" then
		local far = math.min(k[4], math.max(m.len - 5, 0))
		out.shift = axis * (-far * math.sin(x * math.pi) ^ 2 * w)
		H.Fingers(ply, "R", { -8, -12, -8, w = env * 0.8, amp = 0.08, rate = 5 })
		return
	end
	if how == "roll" then
		out.about, out.turn = axis, 360 * (k[3] == "roll" and k[4] or 1) * s * w
		out.line = true
		-- the fingers pass it on, one after the other
		H.Fingers(ply, "R", { -14, -24, -16, w = env * 0.8, amp = 0.55, rate = 11, lag = 1.2, thumb = Angle(-8, 10, 0) })
		if both then H.Fingers(ply, "L", { -14, -24, -16, w = env * 0.7, amp = 0.55, rate = 11, lag = 1.2 }) end
		return
	end
	-- beside the arm, across it, never through it
	local about = fore - axis * fore:Dot(axis)
	if about:LengthSqr() < 0.01 then about = axis:Cross(ang:Up()) end
	about:Normalize()
	out.about, out.turn = about, 360 * k[4] * s * w
	out.shift = about * (0.9 * env)
	out.pivot = m.grip + m.axis * 1.1
	H.Fingers(ply, "R", { -22, -34, -20, w = env, amp = 0.35, rate = 9, lag = 0.9, thumb = Angle(-14, 16, 0) })
end

-- what the hand does for it: a flick to start it, a give as it lands
local function Flick(st, t)
	local k, x = FreeNow(nil, st, t)
	local up, tilt = 0, 0
	for _, j in ipairs(FREE[st.kind] or {}) do
		local big = j[3] == "roll" and 0.45 or 1
		up = up + (0.9 * Bump(t, j[1] + 0.06, 0.16) - 1.1 * Bump(t, j[1] - 0.12, 0.16) - 0.8 * Bump(t, j[2] + 0.02, 0.14)) * big
		tilt = tilt + (11 * Bump(t, j[1] + 0.04, 0.2) - 8 * Bump(t, j[2] + 0.02, 0.18)) * big
	end
	return up, tilt, k and math.sin(x * math.pi) or 0
end

-- Held point down in one hand there is no way to look at it but over your own wrist. So it
-- is turned over in the fingers on the way up and back again on the way down, and in between
-- everything is done as if it had been held the usual way round all along
local function Over(m)
	if m.over then return m.over end
	-- it goes round past the finger tips, not through the wrist
	local ab = Vector(0, 1, 0)
	ab = ab - m.axis * ab:Dot(m.axis)
	ab:Normalize()
	local function R(v) return ab * (2 * ab:Dot(v)) - v end
	local o = {}
	for k, v in pairs(m) do o[k] = v end
	o.axis, o.flat, o.plans, o.about = R(m.axis), R(m.flat), nil, ab
	-- which way round goes forward
	local half = Angle()
	half:RotateAroundAxis(ab, 90)
	local mid = Vector(m.axis)
	mid:Rotate(half)
	o.way = mid.x > 0 and 1 or -1
	m.over = o
	return o
end

local function PoseOne(ply, wpn, st, def, t, w, dt)
	local m = wpn.hgMeasure
	if m and st.over == nil then
		local a, b = H.BoneMat(ply, "ValveBiped.Bip01_R_Hand"), H.BoneMat(ply, "ValveBiped.Bip01_L_Hand")
		-- (some give the left hand a place that is nowhere near it)
		local both = wpn.setlh and wpn.lhandik and a and b and m.len - m.back > 20 and a:GetTranslation():Distance(b:GetTranslation()) < 13
		st.over = m.axis.z > 0.5 and not SPEAR[wpn:GetClass()] and not both
	end
	if m and st.over then m = Over(m) end	local fr = H.Frame(ply)
	local hand, lhand = H.BoneMat(ply, "ValveBiped.Bip01_R_Hand"), H.BoneMat(ply, "ValveBiped.Bip01_L_Hand")
	local eye, f, r, u = View(ply, st, dt)
	if not m or not fr or not hand or not eye then return end
	local hp, ha = hand:GetTranslation(), hand:GetAngles()
	local lp, la = lhand and lhand:GetTranslation(), lhand and lhand:GetAngles()
	local free = lhand and hg.CanUseLeftHand(ply)
	local both = free and wpn.setlh and wpn.lhandik

	local function World(v) return f * v[1] + r * v[2] + u * v[3] end
	local function Local(v) return { v:Dot(f), v:Dot(r), v:Dot(u) } end
	local function Turn(a, n) return Quat(Vector(a:Dot(f), a:Dot(r), a:Dot(u)), Vector(n:Dot(f), n:Dot(r), n:Dot(u))) end
	-- the way it is held is the first pose and the last
	local a0 = LocalToWorld(m.axis, angle_zero, vector_origin, ha)
	-- only a left hand that really is on the weapon goes along with it
	if both and st.on == nil then
		local d = lp - LocalToWorld(m.grip, angle_zero, hp, ha)
		local along = d:Dot(a0)
		st.on = along > m.back - 5 and along < m.len + 4 and (d - a0 * along):Length() < 7
	end
	both = both and st.on and not st.over
	-- the left hand round the shaft: how far ahead of the right it holds
	local ahead = both and (lp - hp):Dot(a0) or 0
	if st.ahead == nil then st.ahead = both and ahead > 1 end

	if not def.ready then
		def.ready = true
		local n = #def
		for i, key in ipairs(def) do
			-- square to each other
			local a = Vector(key.a[1], key.a[2], key.a[3])
			a:Normalize()
			local b = key.n and Vector(key.n[1], key.n[2], key.n[3]) or Straight(key.p):Cross(a)
			b = b - a * b:Dot(a)
			b:Normalize()
			key.Q = Quat(a, b)
			-- on its way in and out the left hand already goes to where it will touch
			key.K = key.k
			for d = 1, n do
				if key.K then break end
				key.K = def[i + d] and def[i + d].k or def[i - d] and def[i - d].k
			end
		end
	end

	local tm = Times(def)
	local i = At(tm, t)
	local plan = Plan(ply, fr, def, m, eye, f, r, u, MI.Kind(wpn))
	local n0 = LocalToWorld(plan.side, angle_zero, vector_origin, ha)
	local held = { p = Local(hp - eye), Q = Turn(a0, n0) }
	-- (which way round to turn is settled once: half way round it could be either)
	if not st.first then
		local arm, now = ArmCost(ply, fr, m, plan.side, eye, f, r, u), { held.Q, held.p, 0 }
		st.first = Way(arm, { plan.Q[1], def[1].p, plan.roll[1] }, now)
		st.last = Way(arm, { plan.Q[#def], def[#def].p, plan.roll[#def] }, now)
	end
	local first, last = Near(held.Q, st.first), Near(held.Q, st.last)
	st.first, st.last = first, last
	local function Vec(field, time)
		local out = {}
		for j = 1, 3 do
			local want = Curve(tm, function(q) return (def[q - 1] or held)[field][j] end, i, t)
			out[j] = Follow(st, field .. j, want, dt, time)
		end
		return World(out)
	end
	-- the wrist turns a moment after the arm has started to move
	local q, x, v = {}, st.x, st.v
	for j = 1, 4 do
		q[j] = Curve(tm, function(n) return n == 1 and first[j] or (plan.Q[n - 1] or last)[j] end, i, t)
	end
	-- (looked at again before it was over: the last one may have been written the other way)
	if x.q1 and Dot4({ x.q1, x.q2, x.q3, x.q4 }, q) < 0 then
		for j = 1, 4 do x["q" .. j], v["q" .. j] = -x["q" .. j], -(v["q" .. j] or 0) end
	end
	for j = 1, 4 do q[j] = Follow(st, "q" .. j, q[j], dt, 0.17) end
	local axis, flat = Axes(q)
	axis, flat = World(axis), World(flat)
	local pos = eye + Vec("p", 0.13)
	local now = CurTime()
	-- a hand is never quite still
	pos = pos + r * (math.sin(now * 1.3) * 0.1 + math.sin(now * 2.17 + 1) * 0.05) + u * (math.sin(now * 1.9) * 0.12 + math.sin(now * 0.83) * 0.07)
	axis = axis + r * (math.sin(now * 1.1 + 2) * 0.012) + u * (math.sin(now * 1.47) * 0.012)
	axis:Normalize()
	flat = flat - axis * flat:Dot(axis)
	if flat:LengthSqr() < 0.01 then flat = axis:Cross(r) end
	flat:Normalize()
	local roll = Follow(st, "roll", Curve(tm, function(q) return plan.roll[q - 1] or 0 end, i, t), dt, 0.17)

	-- shaken, or thrown up: the hand gives before it and after it
	local shake, fly = def.shake, def.fly
	if shake and t > shake[1] and t < shake[2] then
		pos = pos + axis * (math.sin((t - shake[1]) * shake[4] * math.pi * 2) * shake[3] * math.sin((t - shake[1]) / (shake[2] - shake[1]) * math.pi) ^ 0.5)
	end
	if fly then pos = pos + u * (1.7 * Bump(t, fly[1], 0.16) - 1.5 * Bump(t, fly[1] - 0.2, 0.2) - 1.7 * Bump(t, fly[2] + 0.09, 0.15)) end
	local up, tilt, spinning = Flick(st, t)
	-- it goes a little round with what is turning on it
	pos = pos + u * up + r * (0.35 * spinning * math.sin(t * 13)) + u * (0.35 * spinning * math.cos(t * 13))

	local _, ang = LocalToWorld(vector_origin, Hold(m, plan.side), vector_origin, axis:AngleEx(flat))
	ang:RotateAroundAxis(r, tilt)
	-- a head right above the hand would be in your face
	if both and not st.ahead then pos = pos + f * (2.6 * Follow(st, "far", Curve(tm, function(q) return def[q - 1] and def[q - 1].sl or 0 end, i, t), dt, 0.14)) end
	pos = Reach(fr, "R", pos, 22.4)
	if roll ~= 0 then
		local about = LocalToWorld(m.axis, angle_zero, vector_origin, ang)
		local on = LocalToWorld(m.grip, angle_zero, pos, ang)
		local q, d = Angle(), pos - on
		q:RotateAroundAxis(about, roll)
		d:Rotate(q)
		pos = on + d
		ang:RotateAroundAxis(about, roll)
	end
	-- the arm it takes, and what its wrist makes of that
	local pole, fore = Arm(ply, fr, "R", pos, ang)
	-- (the way it is held is a way a hand can lie: coming from there and going back to it
	-- there is less and less to take off)
	local eased
	eased, st.bent = H.Bend(fore, ang)
	local ours = Smoother(math.min(t / def[1][1], 1)) * Smoother(math.Clamp((def.len - t) / (def.len - def[#def][1]), 0, 1))
	ang = Between(ours, ang, eased)
	pos = LerpVector(w, hp, pos)
	ang = Between(w, ha, ang)
	-- it is rolled by the right hand; round the shaft the left one lets it turn
	local still, stillAt = Angle(ang), Vector(pos)
	if roll ~= 0 then
		local about = LocalToWorld(m.axis, angle_zero, vector_origin, ang)
		local on = LocalToWorld(m.grip, angle_zero, pos, ang)
		local q, d = Angle(), pos - on
		q:RotateAroundAxis(about, -roll * w)
		d:Rotate(q)
		stillAt = on + d
		still:RotateAroundAxis(about, -roll * w)
	end
	H.Pole(ply, "R", pole, w * Smoother(t / 0.7))
	H.Place(ply, wpn, "R", pos, ang, 1)
	axis = LocalToWorld(m.axis, angle_zero, vector_origin, ang)
	flat = LocalToWorld(m.flat, angle_zero, vector_origin, ang)
	local grip = LocalToWorld(m.grip, angle_zero, pos, ang)

	if free then
		-- what the left hand should be at
		local A, B = def[i - 1], def[i]
		local s = (t - tm[i]) / (tm[i + 1] - tm[i])
		local function Want(key) return key and (key.l or not st.ahead and key.lb) or nil end
		local want = s > 0.4 and Want(B) or s <= 0.4 and Want(A) or nil
		if A and B and Want(A) and Want(A) == Want(B) then want = Want(A) end
		-- (one thing at a time: the last one is let go of first)
		if want and st.leftWas and want ~= st.leftWas and (st.lw or 0) > 0 then want = nil end
		if want then
			st.leftWas = want
			-- which side of it the hand goes to: by how it will lie there, not by how it lies now
			if not st.under then
				local j = Want(B) == want and i or i - 1
				local a, n = Axes(plan.Q[j])
				a, n = World(a), World(n)
				local _, there = LocalToWorld(vector_origin, Hold(m, plan.side), vector_origin, a:AngleEx(n))
				there:RotateAroundAxis(a, plan.roll[j])
				n = LocalToWorld(m.flat, angle_zero, vector_origin, there)
				st.under = n:Dot(u - f * 0.4) > 0 and -1 or 1
				st.edge = a:Cross(n):Dot(r) > 0 and -1 or 1
			end
		end
		if t > def.len - 0.9 then want = nil end
		st.lw = math.Approach(st.lw or 0, want and 1 or 0, dt / 0.52)
		if st.lw <= 0 then st.leftWas, st.under, st.edge = nil, nil, nil end
		local k = Follow(st, "k", Curve(tm, function(q) return def[q - 1] and def[q - 1].K or (def[q] or def[q - 2] or def[1]).K or 0.5 end, i, t), dt, 0.14)
		local slide = Follow(st, "slide", Curve(tm, function(q) return def[q - 1] and def[q - 1].sl or 0 end, i, t), dt, 0.14)

		-- where it is without that: round the weapon, or hanging as it was
		local bp, ba = lp, la
		if both then
			local rp, ra = WorldToLocal(lp, la, hp, ha)
			bp, ba = LocalToWorld(rp, ra, stillAt, still)
			if st.ahead then bp = bp + axis * (slide * w * math.Clamp(m.len - 6 - ahead, 0, 9)) end
		end
		local lw = Smoother(st.lw) * w
		if st.leftWas and lw > 0 then
			local palm, fingers, normal, curl, off = LeftPose(st.leftWas, st, m, axis, flat, grip, k, eye, f, r, u)
			local pa = H.PalmAngle(fingers, normal)
			local at = Reach(fr, "L", H.WristFor(palm, pa), 23)
			-- it comes round to it, not through it
			bp = LerpVector(lw, bp, at) + off * (2.4 * math.sin(lw * math.pi))
			ba = Between(lw, ba, pa)
			curl.w = lw
			H.Fingers(ply, "L", curl)
		end
		if both or lw > 0 then
			if both then bp = Reach(fr, "L", bp, 23.4) end
			local lpole, lfore = Arm(ply, fr, "L", bp, ba)
			local lk = both and w * Smoother(t / 0.7) or lw
			ba = Between(lk, ba, (H.Bend(lfore, ba)))
			H.Pole(ply, "L", lpole, lk)
			H.Place(ply, wpn, "L", bp, ba, 1)
		end
	end

	-- out of the hand and back: it turns beside the arm, across it, never through it
	wpn.hgFly = nil
	Loose(ply, wpn, st, m, t, w, dt, ang, fore, both)
	if fly and t > fly[1] and t < fly[2] then
		local s = (t - fly[1]) / (fly[2] - fly[1])
		local about = fore - axis * fore:Dot(axis)
		if about:LengthSqr() < 0.01 then about = axis:Cross(r) end
		about:Normalize()
		wpn.hgFly = { up = u * (4 * fly[4] * s * (1 - s) * w), about = about, turn = 360 * fly[3] * s }
		H.Fingers(ply, "R", { -10, -16, -10, w = w * math.min(Smooth(s / 0.1), Smooth((1 - s) / 0.08)), amp = 0.12, rate = 6, lag = 0.7 })
	end
end
local function PoseTwo(ply, wpn, st, def, t, w, dt)	local eye, f, r, u = View(ply, st, dt)
	local fr = H.Frame(ply)
	local mr, ml = H.BoneMat(ply, "ValveBiped.Bip01_R_Hand"), H.BoneMat(ply, "ValveBiped.Bip01_L_Hand")
	if not eye or not fr or not mr or not ml then return end
	local tm = Times(def)
	local i = At(tm, t)
	local function N(name, a, j, time)
		local want = Curve(tm, function(q)
			local key = def[q - 1]
			if not key then return 0 end
			return a == 4 and (key[4] or 0) or key[a][j]
		end, i, t)
		return Follow(st, name, want, dt, time) * w
	end
	local o = { N("o1", 2, 1, 0.13), N("o2", 2, 2, 0.13), N("o3", 2, 3, 0.13) }
	local g = { N("g1", 3, 1, 0.17), N("g2", 3, 2, 0.17), N("g3", 3, 3, 0.17) }
	local pull = N("pull", 4, 1, 0.12)
	local now = CurTime()
	o[3] = o[3] + (math.sin(now * 1.9) * 0.12 + math.sin(now * 0.83) * 0.07) * w
	local pr, pl = mr:GetTranslation(), ml:GetTranslation()
	local c = (pr + pl) * 0.5
	local shift, held = f * o[1] + r * o[2] + u * o[3], nil
	for _, h in ipairs({ { "R", mr, pr, 1 }, { "L", ml, pl, -1 } }) do
		if h[1] == "R" and hg.CanUseRightHand(ply) or h[1] == "L" and wpn.lhandik then
			local ang, d = h[2]:GetAngles(), h[3] - c
			local turn = Angle()
			turn:RotateAroundAxis(r, g[1])
			turn:RotateAroundAxis(u, g[2])
			turn:RotateAroundAxis(f, g[3])
			d:Rotate(turn)
			ang:RotateAroundAxis(r, g[1])
			ang:RotateAroundAxis(u, g[2])
			ang:RotateAroundAxis(f, g[3])
			H.Place(ply, wpn, h[1], LerpVector(w, h[3], Reach(fr, h[1], c + d + shift + r * (pull * h[4]), 23.4)), ang, 1)
			if h[1] == "R" then held = ang end
		end
	end
	-- (what grows out of a fist or hangs between two hands does not turn in them)
	if held and wpn.hgMeasure and st.kind ~= "wire" then Loose(ply, wpn, st, wpn.hgMeasure, t, w, dt, held, f, true) else wpn.hgFree = nil end
end

function hg.MeleeInspectHands(ply, ent, wpn)
	if ent ~= ply or not IsValid(wpn) or not wpn.ismelee2 or wpn.InspectPoint then return end
	local st = wpn.hgLook
	local now = CurTime()
	local on = (wpn.inspect or 0) > now
	if not on and not st then return end
	H = H or hg.FracHands
	-- put away in the middle of it: that is over when it comes out again (one long frame
	-- is only a hitch)
	local frame = FrameNumber()
	if st and now - st.at > 0.4 and frame - (st.frame or frame) > 3 then
		wpn.hgLook, wpn.hgFly, wpn.hgFree, wpn.hgHold = nil, nil, nil, nil
		if st.token == wpn.inspect then wpn.inspect = nil return end
		st = nil
		if not on then return end
	end
	if on and (not st or st.token ~= wpn.inspect) then
		-- measured as it is drawn: it takes a frame the very first time
		wpn.hgMeasure = MI.Measure(wpn)
		if not wpn.hgMeasure and wpn.hgWantMeasure and now - (wpn.hgAsked or 0) > 1 then wpn.hgAsked = now end
		if not wpn.hgMeasure and wpn.hgStillAt then return end
		if wpn.hgWantMeasure and now - (wpn.hgAsked or now) < 0.3 then return end
		local kind = MI.Kind(wpn)
		-- again before the last one is over: from wherever the hands are now
		if not (st and st.t < 0.3) then
			local old = st and st.w > 0 and st or nil
			st = { t = 0, at = now, kind = kind, w = old and old.w or 1, x = old and old.x or {}, v = old and old.v or {}, side = old and old.side }
			wpn.hgLook = st
		end
		st.token = wpn.inspect
		st.two = TWO[kind]
		st.def = st.two or ONE[kind]
		-- nothing to measure: it is only held up
		if not st.two and not wpn.hgMeasure then st.def, st.two = TWO.bulk, TWO.bulk end
	end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.frame = now, frame
	st.t = st.t + dt / PACE
	if on and st.t > 0.15 and Busy(wpn, ply) then
		wpn.inspect = nil
		on = false
	end
	local over = st.t >= st.def.len
	if over then on = false end
	-- at the end the hands are already back; wanted for something else, they let go quickly
	st.w = math.Approach(st.w, on and 1 or 0, dt / (on and 0.35 or over and 0.4 or 0.26))
	if st.w <= 0 and not on then
		if over then wpn.inspect = nil end
		wpn.hgLook, wpn.hgFly, wpn.hgFree = nil, nil, nil
		return
	end
	if on then Sound(wpn, st, st.def.sounds, st.t) end
	local w = Smoother(st.w)
	if st.two then PoseTwo(ply, wpn, st, st.def, st.t, w, dt) else PoseOne(ply, wpn, st, st.def, st.t, w, dt) end
end
-- the hand as the weapon sees it: where it is drawn from (weapon_melee.lua DrawWorldModel2)
function MI.Drawn(wep, mat)
	local m = wep.hgMeasure
	if not m then return mat end
	local free = wep.hgFree
	if free then
		local pos, ang = mat:GetTranslation(), mat:GetAngles()
		local function Rot(axis, by, pivot)
			local at = LocalToWorld(pivot, angle_zero, pos, ang)
			local turn = Angle()
			turn:RotateAroundAxis(axis, by)
			local off = pos - at
			off:Rotate(turn)
			ang:RotateAroundAxis(axis, by)
			pos = at + off
		end
		-- rolling, it turns about the line through its own middle, not through the palm
		if free.overBy and free.overBy ~= 0 then Rot((LocalToWorld(free.over, angle_zero, vector_origin, ang)), free.overBy, m.grip) end
		if free.turn then Rot(free.about, free.turn, free.line and LerpVector(0.5, m.grip, m.core[0] or m.grip) or free.pivot or m.grip) end
		if free.lag then Rot(free.lag, free.lagBy, m.grip) end
		if free.shift then pos = pos + free.shift end
		mat = Matrix()
		mat:SetTranslation(pos)
		mat:SetAngles(ang)
	end
	local fly = wep.hgFly
	if fly then
		local pos, ang = mat:GetTranslation(), mat:GetAngles()
		local pivot = LocalToWorld(m.grip + m.axis * (m.len * 0.42), angle_zero, pos, ang)
		local turn = Angle()
		turn:RotateAroundAxis(fly.about, fly.turn)
		local off = pos - pivot
		off:Rotate(turn)
		ang:RotateAroundAxis(fly.about, fly.turn)
		mat = Matrix()
		mat:SetTranslation(pivot + off + fly.up)
		mat:SetAngles(ang)
	end
	wep.hgSeen = mat
	return mat
end

-- a point on it, `k` of the way from the hand to its end. The lines of the read-out
-- start there (autorun/client/hg_weapon_inspect_hud.lua). From where it was drawn: the
-- bones a player has outside of drawing are not the ones the arms were posed with
function MI.Middle(wep, k)
	if wep.InspectPoint then return wep:InspectPoint(k) end -- looked over in its own way (the mace)
	local m, mat = wep.hgMeasure, wep.hgSeen
	if not wep.hgLook or not m or not mat then return end
	k = math.Clamp(k or 0.5, 0, 1)
	local i = math.min(math.floor(k * 10), 9)
	local at = LerpVector(k * 10 - i, m.core[i], m.core[i + 1]) + m.axis * (m.len * k)
	return (LocalToWorld(at, angle_zero, mat:GetTranslation(), mat:GetAngles()))
end
-- how long the whole of it takes
function MI.Length(wep)
	if wep.InspectLength then return wep:InspectLength() end
	local def = TWO[MI.Kind(wep)] or ONE[MI.Kind(wep)]
	return def and def.len * PACE or 5
end

-- others see it too
net.Receive("hg_melee_inspect", function()
	local wep = net.ReadEntity()
	if IsValid(wep) and wep.ismelee2 and wep:GetOwner() ~= LocalPlayer() then wep.inspect = CurTime() + 8 end
end)
