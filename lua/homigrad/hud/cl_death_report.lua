-- Death report screen (reference: death.png).
-- Selected through the "Death screen" setting (value 2), shown on death in every mode.
-- "Death screen detail" switches between medical and plain-English wound text.

local detailCvar = CreateClientConVar("hg_death_report_detail", "0", true, false, "Death report detail: 0 = detailed, 1 = simplified", 0, 1)

-- hg_death_style is owned by cl_death_shatter.lua; 2 = death report
local function ReportEnabled()
	local c = GetConVar("hg_death_style")
	return c ~= nil and c:GetInt() == 2
end

function hg.FracDeathReportEnabled()
	return ReportEnabled()
end

local T_GRID = 1.5          -- pure black for this long, then the grid fades in
local T_GRID_FADE = 0.6
local T_AREAS = 2.05        -- first area starts here
local AREA_TIME = 1.0       -- every area plays in one second, back to back
local DROP_DUR = 0.42       -- one line's drop-in time
local SIL_FADE = 0.45       -- silhouette fade-in
local SIL_LINE_DELAY = 0.08
local DOT_START = 0.4       -- hit dots begin fading in 0.4s into the human area
local DOT_FADE = 0.4
local FADE_OUT_TIME = 2.2
local LIST_LIMIT = 5
local GOODBYE_SOUND = "sound/fractured/music/goodbye.mp3"

---------------------------------------------------------------------------
-- Wound text
---------------------------------------------------------------------------

local DETAILED = {
	head = {
		bullet = "traumatic brain injury, cerebral laceration, intracranial hemorrhage, skull fracture, orbital trauma",
		blast = "traumatic brain injury, cerebral contusion, subdural hemorrhage, skull fracture, orbital trauma",
		slash = "scalp avulsion, cranial laceration, cerebral hemorrhage, skull fracture",
		blunt = "traumatic brain injury, depressed skull fracture, subdural hemorrhage, cerebral contusion",
		fire = "full-thickness cranial burns, cerebral edema, airway injury, orbital burns",
		fall = "diffuse axonal injury, basilar skull fracture, intracranial hemorrhage, cerebral edema",
		other = "traumatic brain injury, intracranial hemorrhage, skull fracture",
	},
	chest = {
		bullet = "myocardial perforation, pulmonary laceration, hemothorax, subclavian hemorrhage",
		blast = "pulmonary contusion, myocardial contusion, hemothorax, rib fractures",
		slash = "thoracic laceration, hemothorax, myocardial perforation, subclavian hemorrhage",
		blunt = "myocardial contusion, rib fractures, pulmonary contusion, hemothorax",
		fire = "full-thickness thoracic burns, inhalation injury, airway edema, pleural effusion",
		fall = "myocardial contusion, rib fractures, hemothorax, pulmonary contusion",
		other = "hemothorax, pulmonary laceration, myocardial contusion",
	},
	stomach = {
		bullet = "hepatic laceration, splenic rupture, mesenteric hemorrhage, hemoperitoneum",
		blast = "hepatic rupture, bowel perforation, splenic laceration, hemoperitoneum",
		slash = "abdominal evisceration, bowel laceration, hepatic laceration, hemoperitoneum",
		blunt = "hepatic laceration, splenic rupture, mesenteric hematoma, hemoperitoneum",
		fire = "full-thickness abdominal burns, bowel ischemia, internal hemorrhage",
		fall = "hepatic laceration, splenic rupture, mesenteric hemorrhage, hemoperitoneum",
		other = "hepatic laceration, splenic rupture, hemoperitoneum",
	},
	arms = {
		bullet = "brachial artery laceration, comminuted humeral fracture, radial nerve transection, severe hemorrhage",
		blast = "traumatic amputation, brachial artery hemorrhage, open fracture, soft tissue destruction",
		slash = "brachial laceration, arterial hemorrhage, tendon transection, radial nerve injury",
		blunt = "comminuted fracture, crush injury, compartment syndrome, brachial plexus injury",
		fire = "full-thickness burns, compartment syndrome, dermal necrosis, muscle injury",
		fall = "humeral fracture, shoulder dislocation, brachial plexus injury",
		other = "comminuted fracture, brachial artery laceration, severe hemorrhage",
	},
	legs = {
		bullet = "femoral artery hemorrhage, comminuted femoral fracture, popliteal vessel laceration, severe hemorrhage",
		blast = "traumatic amputation, femoral artery hemorrhage, open fracture, exsanguination",
		slash = "femoral laceration, arterial hemorrhage, tendon transection, deep soft tissue injury",
		blunt = "comminuted fracture, crush injury, compartment syndrome, femoral vessel injury",
		fire = "full-thickness burns, compartment syndrome, muscle necrosis, femoral vessel injury",
		fall = "femoral neck fracture, pelvic fracture, arterial hemorrhage, severe hemorrhage",
		other = "severe hemorrhage, comminuted fracture, femoral artery injury",
	},
}

local STOMACH_EXTRA = {
	bullet = "hepatic laceration, hemoperitoneum",
	blast = "hepatic rupture, bowel perforation",
	slash = "bowel laceration, evisceration",
	blunt = "splenic rupture, hemoperitoneum",
	fire = "bowel ischemia, internal hemorrhage",
	fall = "splenic rupture, hemoperitoneum",
	other = "hepatic laceration, hemoperitoneum",
}

local SIMPLE = {
	head = {
		bullet = "severe head injury, bleeding in the brain, fractured skull, eye damage",
		blast = "severe head injury, brain swelling, bleeding in the brain, fractured skull",
		slash = "deep head wound, heavy bleeding, damaged brain, fractured skull",
		blunt = "severe head injury, crushed skull, bleeding in the brain",
		fire = "severe burns to the head, brain swelling, damaged airways, eye damage",
		fall = "severe head injury, bleeding in the brain, fractured skull base",
		other = "severe head injury, bleeding in the brain, fractured skull",
	},
	chest = {
		bullet = "collapsed lung, heart damage, heavy bleeding inside the chest",
		blast = "bruised lungs, bruised heart, collapsed lung, broken ribs",
		slash = "deep chest wound, collapsed lung, heart damage, heavy bleeding",
		blunt = "bruised heart, broken ribs, bruised lungs, collapsed lung",
		fire = "severe burns to the chest, damaged airways, fluid in the lungs",
		fall = "bruised heart, broken ribs, collapsed lung, bruised lungs",
		other = "collapsed lung, damaged lungs, bruised heart",
	},
	stomach = {
		bullet = "damaged liver and spleen, internal bleeding, torn blood vessels",
		blast = "ruptured organs, torn bowel, internal bleeding",
		slash = "open belly wound, torn bowel, damaged liver, internal bleeding",
		blunt = "damaged liver and spleen, internal bleeding, bruised organs",
		fire = "severe burns to the belly, damaged bowel, internal bleeding",
		fall = "damaged liver and spleen, internal bleeding",
		other = "internal bleeding, damaged organs",
	},
	arms = {
		bullet = "broken arm, heavy bleeding, severed artery, nerve damage",
		blast = "arm blown off, heavy bleeding, open fracture, severe tissue damage",
		slash = "deep arm wound, severed artery, heavy bleeding, damaged tendons",
		blunt = "crushed arm, broken bones, severe swelling, nerve damage",
		fire = "severe burns to the arm, severe swelling, dead tissue",
		fall = "broken arm, dislocated shoulder, nerve damage",
		other = "broken arm, severe bleeding, heavy blood loss",
	},
	legs = {
		bullet = "broken leg, severed artery, heavy bleeding, extreme blood loss",
		blast = "leg blown off, severed artery, heavy bleeding, extreme blood loss",
		slash = "deep leg wound, severed artery, heavy bleeding, damaged tendons",
		blunt = "crushed leg, broken bones, severe swelling, damaged blood vessels",
		fire = "severe burns to the leg, severe swelling, dead tissue",
		fall = "broken hip, fractured pelvis, heavy bleeding, extreme blood loss",
		other = "heavy bleeding, broken leg, severed artery",
	},
}

local CAUSE_ORDER = { "blast", "bullet", "slash", "blunt", "fire", "fall", "drown", "shock", "other" }

local function DominantCause(types)
	local best, bestN = "other", 0
	for _, key in ipairs(CAUSE_ORDER) do
		local n = types and types[key] or 0
		if n > bestN then best, bestN = key, n end
	end
	return best
end

---------------------------------------------------------------------------
-- Real injuries, keyed by the organism organ/bone key the hit actually damaged.
-- "pen" = bullet/slash, "blunt" = blast/blunt/fall/shock; the DETAILED/SIMPLE
-- tables above are only the fallback when no organism damage was tracked
-- (burns, explosions, falls).
---------------------------------------------------------------------------

local ORGAN_ORDER = {
	"brain", "skull", "jaw", "eyeL", "eyeR", "arteria", "trachea", "spine3",
	"heart", "lungsL", "lungsR", "chest", "spine2", "spineartery",
	"liver", "stomach", "intestines", "pelvis", "spine1",
	"larmartery", "rarmartery", "larmup", "rarmup", "larmdown", "rarmdown", "lwristartery", "rwristartery",
	"llegartery", "rlegartery", "llegup", "rlegup", "llegdown", "rlegdown", "lfibularartery", "rfibularartery",
}

local ORGAN_INJ = {
	brain = { pen = "cerebral laceration, intracranial hemorrhage", blunt = "cerebral contusion, intracranial hemorrhage", simplePen = "brain damage, bleeding in the brain", simpleBlunt = "brain swelling, bleeding in the brain" },
	skull = { pen = "skull fracture", blunt = "depressed skull fracture", simplePen = "fractured skull", simpleBlunt = "crushed skull" },
	jaw = { pen = "mandibular fracture", blunt = "mandibular fracture", simplePen = "broken jaw", simpleBlunt = "broken jaw" },
	eyeL = { pen = "orbital rupture, ocular hemorrhage", blunt = "orbital blowout fracture, ocular hemorrhage", simplePen = "eye damage, bleeding in the eye socket", simpleBlunt = "eye damage, bleeding in the eye socket" },
	eyeR = { pen = "orbital rupture, ocular hemorrhage", blunt = "orbital blowout fracture, ocular hemorrhage", simplePen = "eye damage, bleeding in the eye socket", simpleBlunt = "eye damage, bleeding in the eye socket" },
	arteria = { pen = "carotid artery laceration", blunt = "carotid artery rupture", simplePen = "severed neck artery, heavy bleeding", simpleBlunt = "torn neck artery, heavy bleeding" },
	trachea = { pen = "tracheal perforation", blunt = "tracheal rupture", simplePen = "punctured windpipe", simpleBlunt = "crushed windpipe" },
	spine3 = { pen = "cervical spine fracture", blunt = "cervical spine fracture", simplePen = "broken neck", simpleBlunt = "broken neck" },
	heart = { pen = "myocardial perforation, hemopericardium", blunt = "myocardial contusion", simplePen = "punctured heart, heart damage", simpleBlunt = "bruised heart" },
	lungsL = { pen = "pulmonary laceration, hemothorax", blunt = "pulmonary contusion, hemothorax", simplePen = "punctured lung, collapsed lung", simpleBlunt = "bruised lung, collapsed lung" },
	lungsR = { pen = "pulmonary laceration, hemothorax", blunt = "pulmonary contusion, hemothorax", simplePen = "punctured lung, collapsed lung", simpleBlunt = "bruised lung, collapsed lung" },
	chest = { pen = "rib fractures", blunt = "rib fractures", simplePen = "broken ribs", simpleBlunt = "broken ribs" },
	spine2 = { pen = "thoracic spine fracture", blunt = "thoracic spine fracture", simplePen = "broken upper spine", simpleBlunt = "broken upper spine" },
	spineartery = { pen = "spinal artery hemorrhage", blunt = "spinal artery hemorrhage", simplePen = "bleeding around the spine", simpleBlunt = "bleeding around the spine" },
	liver = { pen = "hepatic laceration, hemoperitoneum", blunt = "hepatic rupture, hemoperitoneum", simplePen = "torn liver, internal bleeding", simpleBlunt = "ruptured liver, internal bleeding" },
	stomach = { pen = "gastric perforation", blunt = "gastric rupture", simplePen = "punctured stomach", simpleBlunt = "ruptured stomach" },
	intestines = { pen = "mesenteric hemorrhage, bowel perforation", blunt = "bowel perforation, hemoperitoneum", simplePen = "torn bowel, internal bleeding", simpleBlunt = "torn bowel, internal bleeding" },
	pelvis = { pen = "pelvic fracture", blunt = "pelvic fracture", simplePen = "broken pelvis", simpleBlunt = "broken pelvis" },
	spine1 = { pen = "lumbar spine fracture", blunt = "lumbar spine fracture", simplePen = "broken lower spine", simpleBlunt = "broken lower spine" },
	larmartery = { pen = "brachial artery laceration", blunt = "brachial artery rupture", simplePen = "severed arm artery, heavy bleeding", simpleBlunt = "torn arm artery, heavy bleeding" },
	rarmartery = { pen = "brachial artery laceration", blunt = "brachial artery rupture", simplePen = "severed arm artery, heavy bleeding", simpleBlunt = "torn arm artery, heavy bleeding" },
	larmup = { pen = "humeral fracture", blunt = "humeral fracture", simplePen = "broken upper arm", simpleBlunt = "broken upper arm" },
	rarmup = { pen = "humeral fracture", blunt = "humeral fracture", simplePen = "broken upper arm", simpleBlunt = "broken upper arm" },
	larmdown = { pen = "forearm fracture", blunt = "forearm fracture", simplePen = "broken forearm", simpleBlunt = "broken forearm" },
	rarmdown = { pen = "forearm fracture", blunt = "forearm fracture", simplePen = "broken forearm", simpleBlunt = "broken forearm" },
	lwristartery = { pen = "radial artery laceration", blunt = "radial artery rupture", simplePen = "deep wrist cut, heavy bleeding", simpleBlunt = "torn wrist artery, heavy bleeding" },
	rwristartery = { pen = "radial artery laceration", blunt = "radial artery rupture", simplePen = "deep wrist cut, heavy bleeding", simpleBlunt = "torn wrist artery, heavy bleeding" },
	llegartery = { pen = "femoral artery laceration", blunt = "femoral artery rupture", simplePen = "severed leg artery, heavy bleeding", simpleBlunt = "torn leg artery, heavy bleeding" },
	rlegartery = { pen = "femoral artery laceration", blunt = "femoral artery rupture", simplePen = "severed leg artery, heavy bleeding", simpleBlunt = "torn leg artery, heavy bleeding" },
	llegup = { pen = "femoral fracture", blunt = "femoral fracture", simplePen = "broken thigh", simpleBlunt = "broken thigh" },
	rlegup = { pen = "femoral fracture", blunt = "femoral fracture", simplePen = "broken thigh", simpleBlunt = "broken thigh" },
	llegdown = { pen = "tibial fracture", blunt = "tibial fracture", simplePen = "broken shin", simpleBlunt = "broken shin" },
	rlegdown = { pen = "tibial fracture", blunt = "tibial fracture", simplePen = "broken shin", simpleBlunt = "broken shin" },
	lfibularartery = { pen = "fibular artery laceration", blunt = "fibular artery rupture", simplePen = "deep calf wound, heavy bleeding", simpleBlunt = "torn calf artery, heavy bleeding" },
	rfibularartery = { pen = "fibular artery laceration", blunt = "fibular artery rupture", simplePen = "deep calf wound, heavy bleeding", simpleBlunt = "torn calf artery, heavy bleeding" },
}

local FIRE_SPECIAL = {
	lungsL = { "inhalation injury, pulmonary edema", "burned lungs, damaged airways" },
	lungsR = { "inhalation injury, pulmonary edema", "burned lungs, damaged airways" },
	trachea = { "thermal airway injury, airway edema", "burned windpipe, swollen airways" },
	_default = { "full-thickness burns, tissue necrosis", "severe burns" },
}

local function AddPhrases(out, seen, str)
	if not str then return end
	for part in string.gmatch(str, "[^,]+") do
		part = part:match("^%s*(.-)%s*$")
		if part ~= "" and not seen[part] then
			seen[part] = true
			out[#out + 1] = part
		end
	end
end

local function OrganInjuries(organ, cause, simple, out, seen)
	if cause == "fire" then
		local sp = FIRE_SPECIAL[organ] or FIRE_SPECIAL._default
		AddPhrases(out, seen, simple and sp[2] or sp[1])
		return
	end
	local def = ORGAN_INJ[organ]
	if not def then return end
	local penetrating = cause == "bullet" or cause == "slash"
	if simple then
		AddPhrases(out, seen, def[penetrating and "simplePen" or "simpleBlunt"])
	else
		AddPhrases(out, seen, def[penetrating and "pen" or "blunt"])
	end
end

local BLOCKS = {
	{ key = "head", label = "head", groups = { HITGROUP_HEAD } },
	{ key = "torso", label = "chest", groups = { HITGROUP_CHEST, HITGROUP_STOMACH } },
	{ key = "arms", label = "arms", groups = { HITGROUP_LEFTARM, HITGROUP_RIGHTARM } },
	{ key = "legs", label = "legs", groups = { HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG } },
}

---------------------------------------------------------------------------
-- Silhouette art: pre-tinted region masks under materials/frac_deathreport/.
-- Group design units are 930 wide x 1010 tall; the cropped body image
-- (170 x 448 px) is drawn 1.5x at x 462.5..717.5, y 60..732.
---------------------------------------------------------------------------

local CX = 590

local SIL_L, SIL_T, SIL_W, SIL_H = 462.5, 60, 255, 672

local SIL_REGIONS = {
	[HITGROUP_HEAD] = { mat = "head", limb = false },
	[HITGROUP_CHEST] = { mat = "chest", limb = false },
	[HITGROUP_STOMACH] = { mat = "stomach", limb = false },
	[HITGROUP_LEFTARM] = { mat = "leftarm", limb = true },
	[HITGROUP_RIGHTARM] = { mat = "rightarm", limb = true },
	[HITGROUP_LEFTLEG] = { mat = "leftleg", limb = true },
	[HITGROUP_RIGHTLEG] = { mat = "rightleg", limb = true },
}
-- white silhouette region masks from materials/frac_deathreport/ (direct .png materials);
-- the body is the union of all seven masks and damaged regions are tinted on top
local SIL_MATS = {}
for _, name in ipairs({ "head", "chest", "stomach", "leftarm", "rightarm", "leftleg", "rightleg" }) do
	SIL_MATS[name] = Material("frac_deathreport/sil_" .. name .. ".png")
end

local GROUP_ANCHOR = {
	[HITGROUP_HEAD] = { -26, 110 },
	[HITGROUP_CHEST] = { -46, 255 },
	[HITGROUP_STOMACH] = { -52, 385 },
	[HITGROUP_LEFTARM] = { -82, 320 },
	[HITGROUP_RIGHTARM] = { 64, 290 },
	[HITGROUP_LEFTLEG] = { -38, 560 },
	[HITGROUP_RIGHTLEG] = { 20, 560 },
}

local COL_BLACK = { 20, 20, 20 }

local function SCol(p, a, b) return math.floor(a + (b - a) * p + 0.5) end

-- Region tint by severity: faint see-through red -> brighter, more opaque red
-- -> dark red; a limb the organism actually lost (amputated) is pure black.
local function SeverityColor(rec, limb)
	if limb and rec.amputated then return { 18, 18, 18, 255 } end
	local sev = math.Clamp(math.max((rec.harm or 0) / 3.0, (rec.maxHit or 0) / 2.2), 0, 1)
	if sev <= 0.5 then
		local k = sev / 0.5
		return { SCol(k, 225, 235), SCol(k, 65, 26), SCol(k, 65, 22), SCol(k, 60, 190) }
	end
	local k = (sev - 0.5) / 0.5
	return { SCol(k, 235, 100), SCol(k, 26, 6), SCol(k, 22, 6), SCol(k, 190, 255) }
end

---------------------------------------------------------------------------
-- Text helpers / fonts
---------------------------------------------------------------------------

local fontCache = {}
local function FontFor(px)
	px = math.max(8, math.floor(px + 0.5))
	local name = fontCache[px]
	if not name then
		name = "FracDeathReport_" .. px
		surface.CreateFont(name, { font = "Ernesto", size = px, weight = 400, antialias = true, extended = false })
		fontCache[px] = name
	end
	return name
end

local function Measure(text, font)
	surface.SetFont(font)
	local w, h = surface.GetTextSize(text)
	return w, h
end

local function Truncate(text, font, maxWidth)
	if not text then return "" end
	surface.SetFont(font)
	if surface.GetTextSize(text) <= maxWidth then return text end
	local out = text
	while #out > 1 and surface.GetTextSize(out .. "...") > maxWidth do
		out = string.sub(out, 1, #out - 1)
	end
	return out .. "..."
end

local function WrapText(text, font, maxWidth)
	surface.SetFont(font)
	local lines, cur = {}, ""
	for word in string.gmatch(text, "%S+") do
		local trial = cur == "" and word or (cur .. " " .. word)
		if cur ~= "" and surface.GetTextSize(trial) > maxWidth then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = trial
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	return lines
end

local function Accuracy(data)
	if (data.shots or 0) > 0 then
		return string.format("%.0f%%", (data.hits or 0) / data.shots * 100)
	end
	return "-"
end

local function EaseOut(p) return 1 - (1 - math.Clamp(p, 0, 1)) ^ 3 end
local function EaseInOut(p) p = math.Clamp(p, 0, 1) return p * p * (3 - 2 * p) end

---------------------------------------------------------------------------
-- Layout: horizontal positions come from the screen width, vertical sizes from
-- the screen height, and the right-hand group scales separately to fit the room
-- left beside the stats column (so 16:9, 4:3 and square each lay out cleanly).
---------------------------------------------------------------------------

local LEFT_LABELS = { "your stats", "kills", "headshots", "preferred weapon", "accuracy", "bullets fired", "karma", "karma earned", "karma lost", "[scroll]", "dealt damage to", "damage dealt to you" }

local function ComputeMetrics(w, h, data)
	local vs = h / 1080
	local mainPx = math.floor(math.min(43 * vs, w * 0.034 + 0.5))
	if mainPx < 12 then mainPx = 12 end
	local lineH = math.floor(mainPx * 1.16 + 0.5)
	local mainFont = FontFor(mainPx)

	local leftX = math.max(3, math.floor(w * 0.004))
	local leftTop = math.max(3, math.floor(h * 0.008))
	local leftPad = math.max(2, math.floor(w * 0.004))

	local labelW = 0
	for _, lbl in ipairs(LEFT_LABELS) do
		local tw = Measure(lbl, mainFont)
		if tw > labelW then labelW = tw end
	end
	local values = {
		tostring(data.kills or 0),
		tostring(data.headshots or 0),
		(data.weapon ~= "" and data.weapon) or "-",
		Accuracy(data),
		tostring(data.shots or 0),
		tostring(data.karma or 0),
		tostring(data.karmaEarned or 0),
		tostring(data.karmaLost or 0),
	}
	local valW = 0
	for _, v in ipairs(values) do
		local tw = Measure(v, mainFont)
		if tw > valW then valW = tw end
	end
	valW = math.min(valW, math.floor(160 * vs))
	local valGap = math.floor(mainPx * 0.45)
	local leftW = math.max(labelW + valGap + valW, math.floor(180 * vs)) + leftPad
	leftW = math.min(leftW, math.floor(w * 0.48))

	local gap = math.max(8, math.floor(w * 0.012))
	local rightX1 = w - math.max(4, math.floor(w * 0.01))
	local rightX0 = leftX + leftW + gap
	local avail = rightX1 - rightX0

	local designW, designH = 930, 1010
	local rs = avail / (designW * vs)
	if rs > 1 then rs = 1 end
	if rs < 0.35 then rs = 0.35 end
	local u = vs * rs
	local groupW, groupH = designW * u, designH * u
	local gx = rightX1 - groupW
	local gy = math.floor(h * 0.985 - groupH)
	if gy < math.floor(h * 0.012) then gy = math.floor(h * 0.012) end

	local descPx = math.max(11, math.floor(27 * u + 0.5))
	local killPx = math.max(12, math.floor(40 * u + 0.5))
	local headerPx = math.max(12, math.floor(43 * u + 0.5))

	local bandL = leftX + leftW + gap
	local bandR = gx + 440 * u
	if bandR < bandL + 60 then bandR = bandL + 60 end

	return {
		w = w, h = h, vs = vs, u = u,
		mainPx = mainPx, mainFont = mainFont, lineH = lineH,
		leftX = leftX, leftTop = leftTop, leftW = leftW, leftPad = leftPad, valW = valW,
		leftBottom = h - math.max(4, math.floor(h * 0.008)),
		gap = gap, gx = gx, gy = gy, groupW = groupW,
		descFont = FontFor(descPx), descLineH = math.max(descPx + 3, math.floor(descPx * 1.14 + 0.5)),
		killFont = FontFor(killPx), killLineH = math.max(killPx + 2, math.floor(killPx * 1.12 + 0.5)),
		headerFont = FontFor(headerPx),
		bandL = bandL, bandR = bandR, bandCx = (bandL + bandR) * 0.5, bandW = bandR - bandL,
	}
end

---------------------------------------------------------------------------
-- Sequence state
---------------------------------------------------------------------------

local S = nil
local panel = nil
local pendingData = nil
local DrawReport

local function EnsurePanel()
	if IsValid(panel) then return panel end
	panel = vgui.Create("DPanel")
	panel:SetPos(0, 0)
	panel:SetSize(ScrW(), ScrH())
	panel:SetMouseInputEnabled(false)
	panel:SetKeyboardInputEnabled(false)
	panel:SetZPos(600)
	panel.Paint = function(_, w, h)
		if S then DrawReport(S, w, h) end
	end
	return panel
end

local function DestroySequence()
	if S and S.goodbye then
		S.goodbye:Stop()
		S.goodbye = nil
	end
	S = nil
	if IsValid(panel) then panel:Remove() end
	panel = nil
end

local function BuildSequence(seq)
	local M = seq.metrics
	local data = seq.data
	local simple = detailCvar:GetInt() == 1

	local byGroup = {}
	for _, rec in ipairs(data.wounds or {}) do
		if rec and rec.group then byGroup[rec.group] = rec end
	end
	seq.byGroup = byGroup

	local blocks = {}
	local wrapWidth = math.max(60, math.floor(405 * M.u))
	local maxPhrases = simple and 4 or 6

	for _, def in ipairs(BLOCKS) do
		local any, primaryGroup, primaryHarm = false, nil, -1
		local groupsHit = {}
		local totalHarm, amputated = 0, false
		for _, gm in ipairs(def.groups) do
			local rec = byGroup[gm]
			if rec and ((rec.hits or 0) > 0 or rec.amputated) then
				any = true
				groupsHit[#groupsHit + 1] = gm
				totalHarm = totalHarm + (rec.harm or 0)
				if (rec.harm or 0) > primaryHarm then primaryHarm = rec.harm or 0 primaryGroup = gm end
				if rec.amputated then amputated = true end
			end
		end
		if any then
			local phrases, seen = {}, {}

			-- 1) real injuries from the organs and bones the hits actually damaged
			local full = false
			for _, gm in ipairs(groupsHit) do
				local rec = byGroup[gm]
				local cause = DominantCause(rec.types)
				if istable(rec.organs) then
					for _, organ in ipairs(ORGAN_ORDER) do
						if rec.organs[organ] then
							OrganInjuries(organ, cause, simple, phrases, seen)
							if #phrases >= maxPhrases then full = true break end
						end
					end
				end
				if full then break end
			end

			-- 2) burns, blasts, falls (no tracked organ damage): cause-based injuries for the region
			if #phrases == 0 then
				local fallback = simple and SIMPLE or DETAILED
				if def.key == "torso" then
					local chest, stomach = byGroup[HITGROUP_CHEST], byGroup[HITGROUP_STOMACH]
					local chestHit = chest and (chest.hits or 0) > 0
					local stomachHit = stomach and (stomach.hits or 0) > 0
					if chestHit then
						AddPhrases(phrases, seen, fallback.chest[DominantCause(chest.types)])
						if stomachHit then
							if simple then
								AddPhrases(phrases, seen, "internal bleeding")
							else
								AddPhrases(phrases, seen, STOMACH_EXTRA[DominantCause(stomach.types)])
							end
						end
					elseif stomachHit then
						AddPhrases(phrases, seen, fallback.stomach[DominantCause(stomach.types)])
					end
				else
					local rec = byGroup[primaryGroup]
					AddPhrases(phrases, seen, fallback[def.key][DominantCause(rec and rec.types or {})])
				end
			end

			-- 3) severity / lost limb additions
			if amputated then
				while #phrases > (simple and 2 or 3) do table.remove(phrases) end
				AddPhrases(phrases, seen, simple and "limb destroyed, extreme blood loss" or "traumatic amputation, exsanguination")
			elseif totalHarm >= 2.2 then
				AddPhrases(phrases, seen, simple and "heavy bleeding" or "severe hemorrhage")
			end
			while #phrases > maxPhrases do table.remove(phrases) end

			blocks[#blocks + 1] = {
				key = def.key, label = def.label, groups = groupsHit,
				lines = WrapText(table.concat(phrases, ", "), M.descFont, wrapWidth),
				anchorGroup = primaryGroup, amputated = amputated,
			}
		end
	end
	seq.blocks = blocks

	-- stack wound blocks beside the silhouette
	local gapPx = math.max(3, math.floor(12 * M.u))
	local y = M.gy + math.floor(84 * M.u)
	for _, b in ipairs(blocks) do
		b.topY = y
		y = y + #b.lines * M.descLineH + gapPx
	end

	-- header tags
	local regions = {}
	for _, b in ipairs(blocks) do regions[#regions + 1] = b.label end
	seq.headerText = "[" .. (#regions > 0 and table.concat(regions, ", ") or "no visible wounds") .. "]"

	-- item queue, in play order: human + descriptions -> killed by -> your stats
	-- -> dealt/taken damage -> closing lines; left-column rows still stack top to bottom
	local items = {}
	local row = 0
	local function AddLeft(text, value, dim)
		local it = { kind = "left", text = text, value = value, dim = dim or false, row = row }
		items[#items + 1] = it
		row = row + 1
		return it
	end

	-- area 1: silhouette, tags, wound text, hit dots
	items[#items + 1] = { kind = "sil" }
	seq.silItem = items[#items]
	local woundItems = {}
	for _, b in ipairs(blocks) do
		b.lineItems = {}
		for li = 1, #b.lines do
			local it = { kind = "wound", block = b, line = li }
			items[#items + 1] = it
			woundItems[#woundItems + 1] = it
			b.lineItems[li] = it
			if not b.firstItem then b.firstItem = it end
		end
	end

	-- area 2: killed by
	local killLines
	if data.killer then
		killLines = {
			"killed by",
			"in-game user: " .. (data.killer.name or ""),
			"username: " .. (data.killer.nick or ""),
			"steamid: " .. (data.killer.steamid or ""),
		}
	else
		killLines = { "killed by", data.suicide and "yourself" or "the environment" }
	end
	local killItems = {}
	for _, line in ipairs(killLines) do
		local it = { kind = "kill", text = line }
		items[#items + 1] = it
		killItems[#killItems + 1] = it
	end

	-- area 3: your stats
	local statsItems = {}
	statsItems[#statsItems + 1] = AddLeft("your stats")
	statsItems[#statsItems + 1] = AddLeft("kills", tostring(data.kills or 0))
	statsItems[#statsItems + 1] = AddLeft("headshots", tostring(data.headshots or 0))
	statsItems[#statsItems + 1] = AddLeft("preferred weapon", (data.weapon ~= "" and data.weapon) or "-")
	statsItems[#statsItems + 1] = AddLeft("accuracy", Accuracy(data))
	statsItems[#statsItems + 1] = AddLeft("bullets fired", tostring(data.shots or 0))
	statsItems[#statsItems + 1] = AddLeft("karma", tostring(data.karma or 0))
	statsItems[#statsItems + 1] = AddLeft("karma earned", tostring(data.karmaEarned or 0))
	statsItems[#statsItems + 1] = AddLeft("karma lost", tostring(data.karmaLost or 0))
	statsItems[#statsItems + 1] = AddLeft("[scroll]", nil, true)

	-- area 4: dealt damage to / damage dealt to you
	local dealtItems = {}
	dealtItems[#dealtItems + 1] = AddLeft("dealt damage to")
	local dealt = data.dealtTo or {}
	for i, e in ipairs(dealt) do
		if i > LIST_LIMIT then break end
		dealtItems[#dealtItems + 1] = AddLeft(e.name or "?", nil)
	end
	if #dealt == 0 then dealtItems[#dealtItems + 1] = AddLeft("(nobody)", nil, true)
	elseif #dealt > LIST_LIMIT then dealtItems[#dealtItems + 1] = AddLeft("+ " .. (#dealt - LIST_LIMIT) .. " more", nil, true) end
	dealtItems[#dealtItems + 1] = AddLeft("damage dealt to you")
	local taken = data.takenFrom or {}
	for i, e in ipairs(taken) do
		if i > LIST_LIMIT then break end
		dealtItems[#dealtItems + 1] = AddLeft((e.name or "?") .. " - " .. tostring(e.dmg or 0), nil)
	end
	if #taken == 0 then dealtItems[#dealtItems + 1] = AddLeft("(nobody)", nil, true)
	elseif #taken > LIST_LIMIT then dealtItems[#dealtItems + 1] = AddLeft("+ " .. (#taken - LIST_LIMIT) .. " more", nil, true) end
	seq.leftCount = row

	-- area 5: closing lines
	local msgItem = { kind = "center", text = "better luck next time!" }
	local promptItem = { kind = "center", text = "[space to continue]", prompt = true }
	items[#items + 1] = msgItem
	items[#items + 1] = promptItem
	local centerItems = { msgItem, promptItem }

	-- every area plays in one second, back to back; lines inside an area cascade
	local function ScheduleArea(list, t0)
		local n = #list
		if n <= 0 then return end
		local stagger = n > 1 and (AREA_TIME - DROP_DUR) / (n - 1) or 0
		for i, it in ipairs(list) do
			it.start = t0 + (i - 1) * stagger
			it.dur = DROP_DUR
		end
	end

	local t = seq.t0 + T_AREAS
	seq.silStart = t
	seq.silItem.start = t
	seq.silItem.dur = SIL_FADE
	local wc = #woundItems
	local wStagger = 0
	if wc > 1 then
		wStagger = math.max(0.02, math.min(0.07, (AREA_TIME - SIL_LINE_DELAY - DROP_DUR) / (wc - 1)))
	end
	for i, it in ipairs(woundItems) do
		it.start = t + SIL_LINE_DELAY + (i - 1) * wStagger
		it.dur = DROP_DUR
	end
	t = t + AREA_TIME
	ScheduleArea(killItems, t); t = t + AREA_TIME
	ScheduleArea(statsItems, t); t = t + AREA_TIME
	ScheduleArea(dealtItems, t); t = t + AREA_TIME
	ScheduleArea(centerItems, t)

	for i, it in ipairs(items) do it.index = i end
	seq.items = items
	seq.promptItem = promptItem
	seq.leftItems = {}
	for _, it in ipairs(items) do
		if it.kind == "left" then seq.leftItems[#seq.leftItems + 1] = it end
	end

	local viewH = M.leftBottom - M.leftTop
	seq.scrollMax = math.max(0, row * M.lineH - viewH)
	seq.scroll = math.min(seq.scroll or 0, seq.scrollMax)
	seq.scrollTarget = math.min(seq.scrollTarget or 0, seq.scrollMax)
end

local function BeginSequence(data, preview)
	DestroySequence()
	S = {
		t0 = RealTime(),
		data = data,
		scroll = 0, scrollTarget = 0, scrollMax = 0,
		skipped = false, followedFor = 0,
		preview = preview == true,
	}
	pendingData = nil
	EnsurePanel()
end

local function PromptAvailable()
	if not S or not S.items then return false end
	if S.skipped then return true end
	return S.promptItem and RealTime() >= S.promptItem.start
end

local function StartContinue()
	if not S or S.fading then return end
	S.fading = { t0 = RealTime(), dur = FADE_OUT_TIME }
	S.skipped = true
	if hg.PlayFadeSound then
		S.goodbye = hg.PlayFadeSound(GOODBYE_SOUND, 0.7, 0.3)
	end
end

local function SkipSequence()
	if not S or S.skipped then return end
	S.skipped = true
	S.scrollTarget = 0
	S.followedFor = 99999
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function ItemProgress(seq, it, now)
	if not it then return 0, 0 end
	local p = math.Clamp((now - it.start) / (it.dur or DROP_DUR), 0, 1)
	if seq.skipped then p = 1 end
	return p, EaseOut(p)
end

DrawReport = function(seq, w, h)
	local now = RealTime()
	local M = seq.metrics

	if not M or not seq.items then
		-- payload not here yet: just black
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
		return
	end

	local t = now - seq.t0
	local gf = 1
	if seq.fading then
		local fp = math.Clamp((now - seq.fading.t0) / seq.fading.dur, 0, 1)
		gf = 1 - EaseInOut(fp)
	end

	if t < T_GRID and not seq.skipped then
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
		return
	end

	local gridP = 1
	if not seq.skipped then
		gridP = EaseInOut(math.Clamp((t - T_GRID) / T_GRID_FADE, 0, 1))
	end
	if gridP < 1 then
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawRect(0, 0, w, h)
	end

	surface.SetDrawColor(9, 9, 9, math.floor(255 * gridP * gf))
	surface.DrawRect(0, 0, w, h)

	-- grid drifting left and down
	local cellW = math.max(40, math.floor(128 * M.vs))
	local cellH = math.max(40, math.floor(115 * M.vs))
	local rt = RealTime()
	local lw = math.max(1, math.floor(1.5 * M.vs))
	surface.SetDrawColor(30, 30, 30, math.floor(255 * gridP * gf))
	local xStart = -((rt * 16 * M.vs) % cellW)
	for x = xStart, w, cellW do
		surface.DrawRect(math.floor(x), 0, lw, h)
	end
	local yStart = ((rt * 12 * M.vs) % cellH) - cellH
	for y = yStart, h, cellH do
		surface.DrawRect(0, math.floor(y), w, lw)
	end

	local ta = math.floor(255 * gf)
	draw.NoTexture()

	-- stats column
	local viewH = M.leftBottom - M.leftTop
	for _, it in ipairs(seq.leftItems or {}) do
		local p, e = ItemProgress(seq, it, now)
		if p > 0 then
			local y = M.leftTop + it.row * M.lineH - (seq.scroll or 0) - (1 - e) * M.lineH * 0.85
			if y > -M.lineH and y < h then
				local a = math.floor(ta * e)
				local ty = y + math.floor(M.lineH * 0.08)
				if it.value then
					local label = Truncate(it.text, M.mainFont, M.leftW - M.valW - math.floor(M.mainPx * 0.4))
					local val = Truncate(it.value, M.mainFont, M.valW)
					draw.SimpleText(label, M.mainFont, M.leftX, ty, Color(245, 245, 245, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					draw.SimpleText(val, M.mainFont, M.leftX + M.leftW, ty, Color(245, 245, 245, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
				else
					local txt = Truncate(it.text, M.mainFont, M.leftW)
					local c = it.dim and Color(110, 110, 110, a) or Color(245, 245, 245, a)
					draw.SimpleText(txt, M.mainFont, M.leftX, ty, c, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				end
			end
		end
	end

	-- silhouette + header
	if seq.silItem then
		local sp, se = ItemProgress(seq, seq.silItem, now)
		if sp > 0 then
			local sa = math.floor(255 * se * gf)
			local sx = M.gx + SIL_L * M.u
			local sy = M.gy + SIL_T * M.u
			local sw = SIL_W * M.u
			local sh = SIL_H * M.u
			local function DrawMat(mat, col, alpha)
				if not mat then return end
				surface.SetMaterial(mat)
				surface.SetDrawColor(col[1], col[2], col[3], alpha)
				surface.DrawTexturedRect(sx, sy, sw, sh)
			end
			-- white body = union of the seven overlapping region masks
			local white = { 250, 250, 250 }
			for gm, reg in pairs(SIL_REGIONS) do
				DrawMat(SIL_MATS[reg.mat], white, sa)
			end
			local byGroup = seq.byGroup or {}
			local vis = se * gf
			for gm, reg in pairs(SIL_REGIONS) do
				local rec = byGroup[gm]
				if rec and ((rec.hits or 0) > 0 or rec.amputated) then
					local col = SeverityColor(rec, reg.limb)
					DrawMat(SIL_MATS[reg.mat], col, math.floor(col[4] * vis + 0.5))
				end
			end

			local ha = math.floor(ta * se)
			local hx = M.gx + 924 * M.u
			local hy = M.gy + 6 * M.u - (1 - se) * M.lineH * 0.8
			draw.SimpleText(seq.headerText or "", M.headerFont, hx, hy, Color(245, 245, 245, ha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
		end
	end

	-- wound blocks: leader lines, text, hit dots fading in
	local dotR = math.max(3, 8.5 * M.u)
	for _, b in ipairs(seq.blocks or {}) do
		local firstP = 0
		if b.firstItem then firstP = math.Clamp((now - b.firstItem.start) / (b.firstItem.dur or DROP_DUR), 0, 1) end
		if seq.skipped then firstP = 1 end

		if firstP > 0 then
			local lp = EaseOut(firstP)
			local la = math.floor(245 * lp * gf)
			local anchor = GROUP_ANCHOR[b.anchorGroup] or GROUP_ANCHOR[HITGROUP_CHEST]
			local ax = M.gx + (CX + anchor[1]) * M.u
			local ay = M.gy + anchor[2] * M.u
			local sx = M.gx + 412 * M.u
			local sy = b.topY + M.descLineH * 0.5
			local midX = ax - 28 * M.u
			if midX < sx then midX = sx end
			draw.NoTexture()
			surface.SetDrawColor(240, 240, 240, la)
			surface.DrawLine(sx, sy, midX, sy)
			surface.DrawLine(midX, sy, ax, ay)
		end

		for li, lineText in ipairs(b.lines) do
			local it = b.lineItems and b.lineItems[li]
			local p, e = ItemProgress(seq, it, now)
			if p > 0 then
				local x = M.gx + 8 * M.u
				local finalY = b.topY + (li - 1) * M.descLineH
				local y = finalY - (1 - e) * M.descLineH * 0.8
				draw.SimpleText(lineText, M.descFont, x, y, Color(240, 240, 240, math.floor(255 * e * gf)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
		end

		local dotP = 0
		if seq.silStart then dotP = math.Clamp((now - (seq.silStart + DOT_START)) / DOT_FADE, 0, 1) end
		if seq.skipped then dotP = 1 end
		if dotP > 0 then
			draw.NoTexture()
			surface.SetDrawColor(COL_BLACK[1], COL_BLACK[2], COL_BLACK[3], math.floor(255 * dotP * gf))
			for _, gm in ipairs(b.groups) do
				local rec = seq.byGroup and seq.byGroup[gm]
				if rec and istable(rec.dots) then
					for _, d in ipairs(rec.dots) do
						local px = M.gx + d.x * M.u
						local py = M.gy + d.y * M.u
						local poly = {}
						for k = 0, 9 do
							local a = (k / 10) * math.pi * 2
							poly[k + 1] = { x = px + math.cos(a) * dotR, y = py + math.sin(a) * dotR }
						end
						surface.DrawPoly(poly)
					end
				end
			end
		end
	end

	-- killed by
	local killRow = 0
	for _, it in ipairs(seq.items) do
		if it.kind == "kill" then
			local p, e = ItemProgress(seq, it, now)
			if p > 0 then
				local finalY = M.gy + 760 * M.u + killRow * M.killLineH
				local y = finalY - (1 - e) * M.killLineH * 0.85
				local txt = Truncate(it.text, M.killFont, math.max(40, M.groupW - 380 * M.u - 18 * M.u))
				draw.SimpleText(txt, M.killFont, M.gx + 380 * M.u, y, Color(245, 245, 245, math.floor(255 * e * gf)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			end
			killRow = killRow + 1
		end
	end

	-- centre message and prompt
	for _, it in ipairs(seq.items) do
		if it.kind == "center" then
			local p, e = ItemProgress(seq, it, now)
			if p > 0 then
				local px = math.floor(44 * M.vs + 0.5)
				if px < 12 then px = 12 end
				local text = it.text
				surface.SetFont(FontFor(px))
				local tw = surface.GetTextSize(text)
				if tw > M.bandW and tw > 0 then
					px = math.max(10, math.floor(px * M.bandW / tw))
				end
				local font = FontFor(px)
				local finalY = it.prompt and (h * 0.885) or (h * 0.68)
				local y = finalY - (1 - e) * px * 0.85
				local c = it.prompt and Color(118, 118, 118, math.floor(255 * e * gf)) or Color(245, 245, 245, math.floor(255 * e * gf))
				draw.SimpleText(text, font, M.bandCx, y, c, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------

hook.Add("Think", "FracDeathReport_Tick", function()
	if IsValid(panel) then
		if panel:GetWide() ~= ScrW() or panel:GetTall() ~= ScrH() then panel:SetSize(ScrW(), ScrH()) end
	end
	if not S then
		if IsValid(panel) then panel:Remove() panel = nil end
		return
	end

	local lp = LocalPlayer()
	if not IsValid(lp) then
		DestroySequence()
		return
	end
	if not S.preview then
		if not ReportEnabled() then
			DestroySequence()
			return
		end
		if lp:Alive() and not S.fading then
			DestroySequence()
			return
		end
	end

	if S.data and (not S.items or not S.metrics or S.metrics.w ~= ScrW() or S.metrics.h ~= ScrH()) then
		S.metrics = ComputeMetrics(ScrW(), ScrH(), S.data)
		BuildSequence(S)
	end

	if S.metrics then
		local M = S.metrics
		local viewH = M.leftBottom - M.leftTop
		S.scrollMax = math.max(0, (S.leftCount or 0) * M.lineH - viewH)
		S.scrollTarget = math.Clamp(S.scrollTarget or 0, 0, S.scrollMax)
		S.scroll = (S.scroll or 0) + (S.scrollTarget - (S.scroll or 0)) * math.min(1, FrameTime() * 14)

		-- keep the newest stats line on screen once, while the list animates in
		if S.leftItems and not S.skipped then
			local now = RealTime()
			local newest
			for i = #S.leftItems, 1, -1 do
				if now >= S.leftItems[i].start then newest = S.leftItems[i] break end
			end
			if newest and newest.index ~= S.followedFor then
				S.followedFor = newest.index
				local bottom = (newest.row + 1) * M.lineH
				if bottom - S.scrollTarget > viewH then
					S.scrollTarget = math.min(S.scrollMax, bottom - viewH + M.lineH * 0.25)
				end
			end
		end
	end

	if S.fading and RealTime() - S.fading.t0 >= S.fading.dur then
		local bye = S.goodbye
		S.goodbye = nil
		DestroySequence()
		if bye then bye:FadeOut(1.2) end
	end
end)

hook.Add("Player_Death", "FracDeathReport_Start", function(ply)
	if ply ~= LocalPlayer() then return end
	if not ReportEnabled() then return end
	local mode = CurrentRound and CurrentRound()
	if mode and mode.NoDeathScreen then return end
	if S then
		if not S.data then S.data = pendingData or S.data end
		pendingData = nil
		return
	end
	BeginSequence(pendingData)
end)

hook.Add("Player Spawn", "FracDeathReport_Stop", function(ply)
	if ply ~= LocalPlayer() then return end
	pendingData = nil
	if S then DestroySequence() end
end)

net.Receive("frac_deathreport", function()
	local data = net.ReadTable()
	if not istable(data) then return end
	if S then
		if not S.data then S.data = data end
		pendingData = nil
		return
	end
	local lp = LocalPlayer()
	if ReportEnabled() and IsValid(lp) and not lp:Alive() then
		BeginSequence(data)
	else
		pendingData = data
	end
end)

-- round-end cards take over from the report
for _, name in ipairs({ "frac_roundend", "CS_Roundover" }) do
	net.Receive(name, function()
		if S then DestroySequence() end
	end)
end

hook.Add("PlayerBindPress", "FracDeathReport_Input", function(ply, bind, pressed)
	if ply ~= LocalPlayer() or not S then return end

	if bind == "+jump" then
		if pressed then
			if S.fading then return true end
			if PromptAvailable() then
				StartContinue()
			else
				SkipSequence()
			end
		end
		return true
	end

	if (bind == "invprev" or bind == "invnext") and pressed then
		if not S.fading and S.metrics then
			local dir = bind == "invprev" and -1 or 1
			S.scrollTarget = math.Clamp((S.scrollTarget or 0) + dir * S.metrics.lineH * 1.5, 0, S.scrollMax or 0)
		end
		return true
	end
end)

-- preview the report without dying (also ignores the Death screen setting)
concommand.Add("deathreport_test", function()
	BeginSequence({
		kills = 3, headshots = 1, weapon = "AK-74", shots = 47, hits = 12,
		karma = 94, karmaEarned = 4, karmaLost = 10,
		dealtTo = { { name = "Viktor Petrov", dmg = 310 }, { name = "Maksim Orlov", dmg = 145 } },
		takenFrom = { { name = "Viktor Petrov", dmg = 240 }, { name = "Maksim Orlov", dmg = 60 } },
		killer = { name = "Viktor Petrov", nick = "pivo_enjoyer", steamid = "76561198012345678" },
		suicide = false,
		wounds = {
			{ group = HITGROUP_HEAD, hits = 2, harm = 1.2, maxHit = 0.6, types = { bullet = 2 }, organs = { brain = 1, skull = 2 }, dots = { { x = 575, y = 98 }, { x = 596, y = 118 } } },
			{ group = HITGROUP_CHEST, hits = 2, harm = 1.4, maxHit = 0.8, types = { bullet = 2 }, organs = { lungsL = 1, heart = 1, chest = 2 }, dots = { { x = 572, y = 236 }, { x = 606, y = 274 } } },
			{ group = HITGROUP_STOMACH, hits = 1, harm = 0.5, maxHit = 0.5, types = { bullet = 1 }, organs = { stomach = 1, intestines = 1 }, dots = { { x = 586, y = 372 } } },
			{ group = HITGROUP_LEFTLEG, hits = 3, harm = 2.6, maxHit = 1.1, types = { bullet = 2, blast = 1 }, organs = { llegup = 2, llegartery = 1 }, amputated = true, dots = { { x = 552, y = 520 }, { x = 560, y = 610 }, { x = 548, y = 680 } } },
		},
	}, true)
end)
