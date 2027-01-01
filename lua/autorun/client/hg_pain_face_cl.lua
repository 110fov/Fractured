-- Animated faces: pain faces that match the sound being made, and animated
-- death faces on corpses (after Artagdoll's RagdollFaceAnimator).
--
-- LIVING (driven from hg.mouthmove, so it runs right where the gamemode
-- would otherwise reset the jaw):
--   * every vocal sound the server reports (HG_FaceSound) plays a matching
--     expression with a lip-sync envelope shaped for that kind of sound:
--       scream  - mouth wide, brows knitted, eyes screwed up, wobbling
--       pain    - grunt that peaks early, teeth bared
--       moan    - drooping, quivering brows, slow wavering jaw
--       cough   - eyes squeezed shut, jaw in short bursts
--       breath  - gasping, brows up, nostrils flared
--       speech  - syllable chatter
--       choke   - neck slash voices: driven by the REAL audio level
--   * between sounds: a held grimace scaled by pain, fear (raised brows,
--     panting) scaled by blood loss, tremor when it is bad
--   * blinking (faster in pain), eyes shut while unconscious
--   * voice chat and voice lines shape the whole mouth, sound by sound (aa_hg_lips_cl.lua)
-- DEAD (Think hook on the corpse):
--   agony (Artagdoll's death face) with tremor, agonal gasps, darting
--   eyes, fluttering lids, eyes rolling up -> slow relax into a dead face:
--   slack jaw, lids part-way, fixed unfocused stare. Instant deaths get a
--   short startle instead, people who die unconscious just go slack.

hg = hg or {}
hg.Face = hg.Face or {}
local WRIST = { Face = function(ply) return hg.WristFace(ply) end } -- (homigrad/cl_frac_hands.lua)
local Face = hg.Face

local KIND_PAIN, KIND_SCREAM, KIND_MOAN, KIND_COUGH, KIND_BREATH, KIND_SPEECH, KIND_CHOKE = 1, 2, 3, 4, 5, 6, 7
Face.KIND_COUGH, Face.KIND_CHOKE = KIND_COUGH, KIND_CHOKE

-- Base flex names; each one also matches left_<name> / right_<name>.
local EXPR = {
	grimace = { lowerer = 0.8, lid_tightener = 0.7, cheek_raiser = 0.55, upper_raiser = 0.45,
		stretcher = 0.45, wrinkler = 0.45, jaw_clencher = 0.6, tightener = 0.3, corner_depressor = 0.2 },
	pain    = { lowerer = 0.95, lid_tightener = 0.9, cheek_raiser = 0.75, wrinkler = 0.65,
		upper_raiser = 0.65, stretcher = 0.75, corner_depressor = 0.3, part = 0.4 },
	scream  = { inner_raiser = 1, lowerer = 0.7, lid_tightener = 0.9, cheek_raiser = 0.8, wrinkler = 0.75,
		upper_raiser = 0.85, stretcher = 0.7, corner_depressor = 0.4, part = 0.8, mouth_drop = 0.75, lower_lip = 0.45 },
	moan    = { inner_raiser = 0.95, lowerer = 0.3, corner_depressor = 0.85, chin_raiser = 0.5,
		lid_droop = 0.4, part = 0.25, puckerer = 0.15 },
	cough   = { lid_closer = 0.8, lid_tightener = 0.9, wrinkler = 0.8, lowerer = 0.8, cheek_raiser = 0.65,
		upper_raiser = 0.6, funneler = 0.3, part = 0.3 },
	breath  = { inner_raiser = 0.6, outer_raiser = 0.35, lid_raiser = 0.45, part = 0.7, dilator = 0.7 },
	speech  = { part = 0.15 },
	choke   = { inner_raiser = 1, lowerer = 0.6, lid_tightener = 0.85, cheek_raiser = 0.7, wrinkler = 0.85,
		upper_raiser = 0.75, stretcher = 0.9, corner_depressor = 0.65, part = 0.6, dilator = 0.4 },
	fear    = { inner_raiser = 0.9, outer_raiser = 0.55, lid_raiser = 0.55, stretcher = 0.4,
		corner_depressor = 0.25, part = 0.2, dilator = 0.5 },
	-- Artagdoll's death face, plus a little more anguish
	-- pushing at a loose tooth with the tongue, and spitting it out (homigrad/cl_toothspit.lua)
	probe   = { lowerer = 0.5, lid_tightener = 0.45, tightener = 0.55, puckerer = 0.35, chin_raiser = 0.45, corner_depressor = 0.25 },
	spit    = { puckerer = 1, funneler = 0.6, lowerer = 0.55, lid_tightener = 0.6, chin_raiser = 0.35 },
	agony   = { inner_raiser = 1, mouth_drop = 0.65, chin_raiser = 0.23, lowerer = 0.35,
		lid_tightener = 0.35, corner_depressor = 0.45, stretcher = 0.3 },
	startle = { inner_raiser = 0.85, outer_raiser = 0.8, lid_raiser = 0.75, part = 0.45, mouth_drop = 0.35 },
	dead    = { lid_droop = 0.3, corner_depressor = 0.12, part = 0.2 },
	-- how somebody feels (homigrad/sh_mood_show.lua)
	sad     = { inner_raiser = 0.95, lowerer = 0.3, corner_depressor = 0.85, chin_raiser = 0.5, lid_droop = 0.35 },
	furious = { lowerer = 1, lid_tightener = 0.65, wrinkler = 0.55, upper_raiser = 0.4, tightener = 0.5, jaw_clencher = 0.7, lid_raiser = 0.2 },
	glad    = { corner_puller = 0.9, smile = 0.55, cheek_raiser = 0.6, part = 0.2, outer_raiser = 0.2 },
	-- everybody, to somebody full of TZP (homigrad/cl_tzp_faces.lua)
	goofy   = { corner_puller = 1, smile = 1, part = 0.75, lower_lip = 0.35, upper_raiser = 0.25, lid_raiser = 1, outer_raiser = 1, inner_raiser = 0.85 },
	wary    = { lowerer = 0.4, inner_raiser = 0.4, lid_raiser = 0.55, tightener = 0.4, presser = 0.3, stretcher = 0.2 },
	resolve = { lowerer = 0.6, lid_tightener = 0.45, tightener = 0.45, chin_raiser = 0.35, jaw_clencher = 0.4 },
	wired   = { lid_raiser = 0.9, outer_raiser = 0.35, dilator = 0.8, part = 0.35, stretcher = 0.25 },
	squint  = { lid_tightener = 1, cheek_raiser = 0.5, lowerer = 0.55, wrinkler = 0.3 },
	-- holding breath: eyes narrowed, lips pressed shut, jaw set
	holdbreath = { lid_tightener = 0.85, cheek_raiser = 0.45, lowerer = 0.4, wrinkler = 0.2,
		tightener = 0.7, chin_raiser = 0.4, jaw_clencher = 0.6, puckerer = 0.15 },
}

-- the shapes a mouth makes when it talks
for name, tbl in pairs(hg.Lips and hg.Lips.SHAPES or {}) do EXPR["lip_" .. name] = tbl end

local JAW = { jaw_drop = 1, part = 0.5, mouth_drop = 0.45, lower_lip = 0.3 }
local MOUTH = { jaw_drop = 1, mouth_drop = 1, jaw_sideways = 1 }
-- broken jaw: the dropped side of the mouth (left_/right_ prefixed flexes)
local JAW_SKEW = { mouth_drop = 0.3, part = 0.18, corner_depressor = 0.3, stretcher = 0.16, lower_lip = 0.1 }
-- the faces barely open their mouths however far they are told to: for a jaw off its
-- hinge the whole face is worked harder, and everything but the jaw that much less
local JAW_SCALE = 2.2

-- a mouth full of something (an accessory with mouthful = true: the grapes). Held wide open around
-- it in a grin: where it sits was measured on exactly this face, so nothing may shut it. Every
-- part of a mouth counts in full from 1 on, and some fall away again when they are pushed too far
local FULL = { jaw_drop = 0.78, mouth_drop = 0.92, part = 1, lower_lip = 0.31, upper_raiser = 1, corner_puller = 0.47, smile = 1, stretcher = 0.75 }
local FULL_SCALE = 1.8
local FULL_SHUT = { puckerer = 1, funneler = 1, chin_raiser = 1, tightener = 1, presser = 1, bite = 1, jaw_clencher = 1, corner_depressor = 1 }
EXPR.stuffed = { lid_raiser = 1, outer_raiser = 1, inner_raiser = 0.5 }

-- FACS-named models (au1, au4 ...)
local ALIAS = {
	inner_raiser = "au1", outer_raiser = "au2", lowerer = "au4", lid_raiser = "au5",
	cheek_raiser = "au6", lid_tightener = "au7", wrinkler = "au9", upper_raiser = "au10",
	corner_depressor = "au15", chin_raiser = "au17", puckerer = "au18", stretcher = "au20",
	funneler = "au22", tightener = "au23", presser = "au24", bite = "au32", corner_puller = "au12", part = "au25", jaw_drop = "au26", mouth_drop = "au27",
}

local KIND_EXPR = { "pain", "scream", "moan", "cough", "breath", "speech", "choke" }
local KIND_JAW  = { 0.7, 1.0, 0.4, 0.85, 0.6, 0.5, 0.9 }

local FACE_FAR_SQR = 1500 * 1500

local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- ===== per-model flex lookup =====
local models = {}

local function ModelInfo(ent)
	if not (ent.GetFlexNum and ent.GetFlexName and ent.SetFlexWeight) then return end
	local mdl = ent:GetModel()
	if not mdl or mdl == "" then return end
	local info = models[mdl]
	if info ~= nil then return info or nil end

	local n = ent:GetFlexNum() or 0
	local byName = {}
	for i = 0, n - 1 do
		local nm = ent:GetFlexName(i)
		if nm then byName[string.lower(nm)] = i end
	end

	local function resolve(tbl)
		local out = {}
		for base, w in pairs(tbl) do
			for _, nm in ipairs({ base, "left_" .. base, "right_" .. base, ALIAS[base] or "" }) do
				local id = byName[nm]
				if id then out[id] = math.max(out[id] or 0, w) end
			end
		end
		return out
	end

	info = { expr = {}, jaw = resolve(JAW), mouth = resolve(MOUTH), clench = resolve({ jaw_clencher = 1, chin_raiser = 1, tightener = 1, puckerer = 1 }), blink = byName["blink"], list = {},
		full = resolve(FULL), shut = resolve(FULL_SHUT), drop = resolve({ mouth_drop = 1 }) }
	local owned = {}
	-- one-sided mouth flexes, for a broken jaw hanging crooked
	local function side(prefix)
		local out = {}
		for base, w in pairs(JAW_SKEW) do
			local id = byName[prefix .. base]
			if id then out[id] = w owned[id] = true end
		end
		return next(out) and out or nil
	end
	info.skew = { side("left_"), side("right_") }
	-- the whole jaw pushed off its hinge, on the models that can
	local slide = byName["jaw_sideways"]
	if slide then
		owned[slide] = true
		for i = 1, 2 do info.skew[i] = info.skew[i] or {} info.skew[i][slide] = i == 1 and -0.7 or 0.7 end
		info.slide = slide
	end
	for name, tbl in pairs(EXPR) do
		info.expr[name] = resolve(tbl)
		for id in pairs(info.expr[name]) do owned[id] = true end
	end
	for id in pairs(info.jaw) do owned[id] = true end
	for id in pairs(info.full) do owned[id] = true end
	if info.blink then owned[info.blink] = nil end -- written on its own
	for id in pairs(owned) do info.list[#info.list + 1] = id end

	if #info.list == 0 and not info.blink then
		models[mdl] = false
		return
	end
	models[mdl] = info
	return info
end

-- ===== shared target buffer + writer =====
local tgt = {}
local faces = setmetatable({}, { __mode = "k" }) -- [ent] = { cur = {}, blink = 0, ... }

local function FaceState(ent)
	local fs = faces[ent]
	if not fs then
		fs = { cur = {}, blink = 0, nextBlink = CurTime() + math.Rand(1, 4) }
		faces[ent] = fs
	end
	return fs
end

local function Max(info, name, k, tremor, now)
	if k <= 0.001 then return end
	local e = info.expr[name]
	if not e then return end
	for id, w in pairs(e) do
		local v = w * k
		if tremor and tremor > 0 then
			v = v * (1 + tremor * math.sin(now * 17 + id * 1.37) * math.sin(now * 5.3 + id))
		end
		if v > (tgt[id] or 0) then tgt[id] = v end
	end
end

local function AddJaw(info, amount)
	if amount <= 0 then return end
	for id, w in pairs(info.jaw) do tgt[id] = (tgt[id] or 0) + amount * w end
end

-- broken jaw: one side of the mouth hangs lower than the other, with a slow
-- unsteady wobble (the jaw no longer sits in its joint). side = 1 or 2.
local function JawSkew(info, side, k, now, seed)
	local s = info.skew and info.skew[side]
	if not s or k <= 0 then return end
	local wob = 1 + 0.12 * math.sin(now * 1.9 + seed) + 0.06 * math.sin(now * 5.7 + seed * 2)
	for id, w in pairs(s) do tgt[id] = (tgt[id] or 0) + w * k * wob end
end

-- ent: whose face, on: hanging or not. Before the targets are written
local function JawHang(ent, fs, info, on)
	local cur = ent:GetFlexScale() or 1
	if not on then
		if fs.scaled then
			if math.abs(cur - fs.scaled) < 0.01 then ent:SetFlexScale(fs.scaleWas or 1) end
			fs.scaled, fs.scaleWas = nil, nil
		end
		return
	end
	-- somebody else set it since (a class with its own face): theirs is what it goes back to
	if not fs.scaled or math.abs(cur - fs.scaled) > 0.01 then fs.scaleWas = cur end
	fs.scaled = math.max(JAW_SCALE, fs.scaleWas or 1)
	if cur ~= fs.scaled then ent:SetFlexScale(fs.scaled) end
	for id, v in pairs(tgt) do
		if not info.mouth[id] then tgt[id] = v / fs.scaled end
	end
end

-- that grin is wider than a face goes. k: how much of it
local function Grin(ent, fs, k)
	local cur = ent:GetFlexScale() or 1
	if k <= 0.02 then
		if fs.grin then
			if math.abs(cur - fs.grin) < 0.01 then ent:SetFlexScale(fs.grinWas or 1) end
			fs.grin, fs.grinWas = nil, nil
		end
		return
	end
	if not fs.grin or math.abs(cur - fs.grin) > 0.01 then fs.grinWas = cur end
	fs.grin = fs.grinWas + math.max(1.8 - fs.grinWas, 0) * k
	if math.abs(cur - fs.grin) > 0.001 then ent:SetFlexScale(fs.grin) end
end

-- is there something in that mouth? (a mask over it: nothing to see, and nothing to hold)
local function Mouthful(list)
	local all = hg.Accessories
	if not all or not list then return false end
	if not istable(list) then return all[list] and all[list].mouthful or false end
	for i = 1, #list do
		local a = all[list[i]]
		if a and a.mouthful then return true end
	end
	return false
end
local function Stuffed(ent, ply)
	if ply and ply.armors and ply.armors.face then return false end
	return Mouthful(ply and ply:GetNetVar("Accessories") or ent:GetNetVar("Accessories") or ent.PredictedAccessories)
end
-- k: how much of it, talk: how hard they try to talk around it. After the scale is set, before the targets are written
local function HoldOpen(ent, info, k, talk)
	local s = math.max(ent:GetFlexScale() or 1, 1)
	for id, v in pairs(tgt) do
		if not info.full[id] then tgt[id] = Lerp(k, v, info.shut[id] and 0 or v / s) end
	end
	for id, w in pairs(info.full) do
		if info.drop[id] then w = w * (1 - 0.75 * talk) end
		tgt[id] = Lerp(k, tgt[id] or 0, math.min(w * FULL_SCALE / s, 1))
	end
end
-- somebody who only stands in a menu or a picture: nothing else works their face
function Face.Figure(ent, list)
	local on = list == true or Mouthful(list)
	if not on and not ent.fracFull then return end
	local info = ModelInfo(ent)
	if not info then return end
	for id, w in pairs(info.full) do ent:SetFlexWeight(id, on and w or 0) end
	for id, w in pairs(info.expr.stuffed) do ent:SetFlexWeight(id, on and w / FULL_SCALE or 0) end
	ent:SetFlexScale(on and FULL_SCALE or 1)
	ent.fracFull = on or nil
end

local function JawBrokenOf(ply)
	if ply == LocalPlayer() and ply.organism then
		local org = ply.organism
		if org.jaw == 1 or org.jawdislocation then return true end
	end
	return ply:GetNWBool("HG_JawBroken", false)
end

local ENT = FindMetaTable("Entity")
local GetFlexWeight, SetFlexWeight = ENT.GetFlexWeight, ENT.SetFlexWeight
local function Write(ent, fs, info, dt, up, down, blinkTarget, blinkRate)
	for _, id in ipairs(info.list) do
		local t = math.Clamp(tgt[id] or 0, id == info.slide and -1 or 0, 1)
		local c = fs.cur[id] or 0
		-- (not a number: it would stay in the face for good, and could pull it across the whole map)
		if t ~= t then t = 0 end
		if c ~= c then c = 0 end
		c = c + (t - c) * math.min(1, dt * ((t > c) and up or down))
		fs.cur[id] = c
		SetFlexWeight(ent, id, c)
	end
	if info.blink and blinkTarget then
		local c = fs.blink or 0
		if blinkTarget ~= blinkTarget then blinkTarget = 0 end
		if c ~= c then c = 0 end
		c = c + (blinkTarget - c) * math.min(1, dt * (blinkRate or 40))
		fs.blink = c
		ent:SetFlexWeight(info.blink, math.Clamp(c, 0, 1))
	end
end

-- The last look at a face before it is drawn (homigrad/sh_utility.lua). A number far too big in
-- it throws the lips across the whole map, as flat sheets in the colours of the skin. The widest
-- one meant to be is 6 (homigrad/funban), and 9 for how strongly a face is worked (the painkillers).
local WIDEST, STRONGEST = 7, 10
function hg.FaceSane(ent)
	-- (once a picture, not in every pass of it)
	local token = hg.Perf and hg.Perf.Token and hg.Perf.Token()
	if token then
		if ent.hgFaceSaneAt == token then return end
		ent.hgFaceSaneAt = token
	end
	local bad
	local s = ent:GetFlexScale()
	if s and not (s >= -STRONGEST and s <= STRONGEST) then
		bad = "scale " .. tostring(s)
		ent:SetFlexScale(1)
	end
	for id = 0, (ent:GetFlexNum() or 0) - 1 do
		local w = GetFlexWeight(ent, id)
		if not (w >= -WIDEST and w <= WIDEST) then
			bad = (bad and bad .. ", " or "") .. tostring(ent:GetFlexName(id)) .. " " .. tostring(w)
			ent:SetFlexWeight(id, 0)
		end
	end
	if bad then Face.bad = os.date("%H:%M:%S ") .. tostring(ent:GetModel()) .. ": " .. bad end
	return bad
end

-- hg_face_report: everything there is to know about the faces around, into garrysmod/data/fractured_face_report.txt.
-- For when one looks wrong: type it while it does
concommand.Add("hg_face_report", function()
	local out = { os.date("%Y-%m-%d %H:%M:%S ") .. game.GetMap(), "last bad number: " .. (Face.bad or "none") }
	for _, name in ipairs({ "mat_queue_mode", "gmod_mcore_test", "r_flex", "mat_dxlevel" }) do
		local cv = GetConVar(name)
		if cv then out[#out + 1] = name .. " " .. cv:GetString() end
	end
	for _, e in ents.Iterator() do
		if e:IsPlayer() or e:IsRagdoll() then
			out[#out + 1] = ("\n%s  %s  scale %s  speed %d"):format(tostring(e), tostring(e:GetModel()), tostring(e:GetFlexScale()), e:GetVelocity():Length())
			for id = 0, (e:GetFlexNum() or 0) - 1 do
				local w = e:GetFlexWeight(id)
				if w ~= 0 then out[#out + 1] = ("  %d %s %s"):format(id, tostring(e:GetFlexName(id)), tostring(w)) end
			end
			local head = e:LookupBone("ValveBiped.Bip01_Head1")
			local m = head and e:GetBoneMatrix(head)
			if m then out[#out + 1] = "  head at " .. tostring(m:GetTranslation()) .. " size " .. tostring(m:GetScale()) .. ", body at " .. tostring(e:GetPos()) end
		end
	end
	file.Write("fractured_face_report.txt", table.concat(out, "\n"))
	print("[face] written to garrysmod/data/fractured_face_report.txt")
end)

local function Clear(ent)
	if not IsValid(ent) then return end
	if faces[ent] and faces[ent].grin then Grin(ent, faces[ent], 0) end
	local info = ModelInfo(ent)
	if info then
		for _, id in ipairs(info.list) do ent:SetFlexWeight(id, 0) end
		if info.blink then ent:SetFlexWeight(info.blink, 0) end
	end
	faces[ent] = nil
end

-- ===== sound events =====
local events = setmetatable({}, { __mode = "k" }) -- [ply] = event
local lastBody = setmetatable({}, { __mode = "k" })
local lastMood = setmetatable({}, { __mode = "k" }) -- [ply] = { pain, out, t }
local deaths = setmetatable({}, { __mode = "k" }) -- [corpse] = death face sequence

local function Noise(t, s)
	return (math.sin(t * 7.3 + s) + math.sin(t * 12.9 + s * 1.7) * 0.6 + math.sin(t * 3.1 + s * 0.3) * 0.4) / 2
end

-- ===== real loudness for emitted sounds (Fractured) =====
-- The server says which file a player sound is. Nearby clients play a
-- silent copy of it in sync and read its level, so the jaw opens on the loud
-- parts and closes on the quiet ones; how wide overall follows how loudly it
-- was emitted (ev.loud). If the file can't be read (soundscripts, missing,
-- or the stream reports no level) the simulated curve below is used.
local MV = {
	cvar = CreateClientConVar("hg_mouth_volume", "1", true, false, "Jaw follows the real loudness of player sounds", 0, 1),
	MAX = 4, -- analysis streams at once
	RANGE = 1500 * 1500,
	exists = {},
	PREFIX = "^[%*#@><%^%)}%$!%?]+",
}
function MV.Path(name)
	if not isstring(name) or name == "" then return end
	local p = string.lower(string.gsub(name, MV.PREFIX, ""))
	p = string.gsub(p, "\\", "/")
	if not (p:sub(-4) == ".wav" or p:sub(-4) == ".mp3" or p:sub(-4) == ".ogg") then return end
	local full = "sound/" .. p
	local ok = MV.exists[full]
	if ok == nil then ok = file.Exists(full, "GAME") MV.exists[full] = ok end
	return ok and full or nil
end
function MV.Stop(ev)
	if ev and ev.ach then
		if IsValid(ev.ach) then ev.ach:Stop() end
		ev.ach = nil
	end
end
-- counted live (events can be dropped elsewhere without stopping their stream;
-- such a stream just runs out silently and stops counting)
function MV.Live()
	local n = 0
	for _, e in pairs(events) do
		if e.achPending or (e.ach and IsValid(e.ach) and e.ach:GetState() == GMOD_CHANNEL_PLAYING) then n = n + 1 end
	end
	return n
end
function MV.Start(ply, ev, name, pitch)
	if not MV.cvar:GetBool() or MV.Live() >= MV.MAX then return end
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	if body:IsDormant() or body:GetPos():DistToSqr(EyePos()) > MV.RANGE then return end
	local path = MV.Path(name)
	if not path then return end
	ev.achPending = true
	sound.PlayFile(path, "noplay", function(ch)
		ev.achPending = nil
		if not IsValid(ch) then return end
		local t = CurTime() - ev.start
		if events[ply] ~= ev or ev.endAt or t >= ev.dur then ch:Stop() return end
		ch:SetVolume(0)
		ch:SetPlaybackRate(math.Clamp((pitch or 100) / 100, 0.5, 2))
		if t > 0.05 then ch:SetTime(t * ch:GetPlaybackRate()) end -- catch up with the real sound
		ch:Play()
		ev.ach, ev.achT, ev.peak = ch, CurTime(), 0
	end)
end
-- jaw shape 0..1 from the analysis stream, or nil to use the simulated curve
function MV.Level(ev, now)
	local ch = ev.ach
	if not ch then return end
	if not IsValid(ch) or ch:GetState() == GMOD_CHANNEL_STOPPED then MV.Stop(ev) ev.achDead = true return end
	local l, r = ch:GetLevel()
	local lv = math.max(l or 0, r or 0)
	if lv ~= lv then lv = 0 end
	ev.peak = math.max((ev.peak or 0) * 0.996, lv)
	if ev.peak < 0.003 then
		-- nothing readable after a moment: give up on this one
		if now - (ev.achT or now) > 0.3 then MV.Stop(ev) ev.achDead = true end
		return
	end
	local rel = math.Clamp(lv / math.max(ev.peak * 0.8, 0.04), 0, 1) ^ 0.8
	ev.lv = (ev.lv or 0) + (rel - (ev.lv or 0)) * ((rel > (ev.lv or 0)) and 0.6 or 0.2)
	return ev.lv
end

-- mouth opening for this instant, or nil once the sound is over
local function Lip(ev, now)
	if ev.ach then
		local t = now - ev.start
		if t > ev.dur + 0.15 then MV.Stop(ev) return nil end
		local lv = MV.Level(ev, now)
		if lv then return lv end
	end
	if ev.ch ~= nil then
		local ch = ev.ch
		if not IsValid(ch) or ch:GetState() == GMOD_CHANNEL_STOPPED then return nil end
		local l, r = ch:GetLevel()
		local lv = math.max(l or 0, r or 0) * 2.6
		if lv ~= lv then lv = 0 end
		-- fast open, slower close, like a real jaw
		ev.lv = (ev.lv or 0) + (lv - (ev.lv or 0)) * ((lv > (ev.lv or 0)) and 0.6 or 0.18)
		return math.Clamp(ev.lv, 0, 1)
	end

	local t = now - ev.start
	if t > ev.dur then return nil end
	local att = Smooth(t / math.min(0.07, ev.dur * 0.25))
	local rel = Smooth((ev.dur - t) / math.min(0.3, ev.dur * 0.35))
	local s, n = ev.seed, Noise(t, ev.seed)
	local k, m = ev.kind
	if k == KIND_SCREAM or k == KIND_CHOKE then
		m = 0.85 + 0.15 * n
	elseif k == KIND_PAIN then
		m = (0.75 + 0.25 * n) * (1 - 0.35 * Smooth(t / ev.dur))
	elseif k == KIND_MOAN then
		m = 0.55 + 0.3 * math.sin(t * 3.2 + s) + 0.1 * n
	elseif k == KIND_COUGH then
		m = 0.12 + 0.88 * math.max(0, math.sin(t * math.pi * 2 * 3.1 + s)) ^ 0.6
	elseif k == KIND_BREATH then
		m = math.sin(math.Clamp(t / ev.dur, 0, 1) * math.pi)
	else
		local syl = math.abs(math.sin(t * math.pi * 5.2 + s + n * 0.8))
		m = 0.1 + 0.9 * syl ^ 1.5 * (0.7 + 0.3 * n)
	end
	return math.Clamp(att * rel * m, 0, 1)
end

net.Receive("HG_FaceSound", function()
	local ply = net.ReadEntity()
	local kind = net.ReadUInt(3)
	local dur = net.ReadUInt(10) / 100
	local inten = net.ReadUInt(8) / 255
	local name = net.ReadString()
	local loud = net.ReadUInt(8) / 255
	local pitch = net.ReadUInt(8)
	if not IsValid(ply) or not KIND_EXPR[kind] then return end
	-- a voice driven by real audio (neck slash) wins over a simulated one
	local cur = events[ply]
	if cur and cur.ch ~= nil and IsValid(cur.ch) and not cur.endAt then return end
	MV.Stop(cur)
	local ev = { kind = kind, start = CurTime(), dur = dur, inten = math.max(inten, 0.4), seed = math.Rand(0, 100),
		loud = math.Clamp(loud, 0.2, 1) }
	events[ply] = ev
	MV.Start(ply, ev, name, pitch)
end)

-- Drive the face from a playing IGModAudioChannel (real lip sync).
function Face.AttachChannel(ply, ch, kind)
	if not IsValid(ply) or not IsValid(ch) then return end
	events[ply] = { kind = kind or KIND_CHOKE, start = CurTime(), dur = 0, inten = 1, seed = math.Rand(0, 100), ch = ch }
end

-- the shapes that are on just now
local function Shapes(info, m, k, now)
	for name, w in pairs(m.w) do
		if w > 0.02 then Max(info, "lip_" .. name, w * k, 0, now) end
	end
end

local function Blink(fs, now, rate)
	if now >= fs.nextBlink then
		fs.blinkStart = now
		fs.nextBlink = now + math.Rand(2, 6) / rate
	end
	local p = fs.blinkStart and (now - fs.blinkStart) / 0.17 or 1
	if p >= 1 then return 0 end
	return math.sin(p * math.pi)
end

-- Called from hg.mouthmove for every living player. Returns true when this
-- system drove the face (the old jaw/blink code then stays out of it).
function Face.Apply(ply, ent, voice)
	if not IsValid(ply) or not IsValid(ent) then return false end
	local info = ModelInfo(ent)
	if not info then return false end

	local now = CurTime()
	local fs = FaceState(ent)
	local dt = math.Clamp(now - (fs.last or now), 0, 0.1)
	if fs.last == now then return true end -- already done this frame
	fs.last = now

	local prev = lastBody[ply]
	if IsValid(prev) and prev ~= ent and not deaths[prev] then Clear(prev) end
	lastBody[ply] = ent

	table.Empty(tgt)

	local org = ply.organism
	local out = ply:GetNWBool("HG_FaceOut", false) or (org and org.otrub) or false
	local pain = ply:GetNWFloat("HG_FacePain", 0)
	local fear = ply:GetNWFloat("HG_FaceFear", 0)
	if ply == LocalPlayer() and org then
		pain = math.Clamp((org.pain or 0) / 100, 0, 1)
		fear = math.max(fear, math.Clamp((4500 - (org.blood or 5000)) / 2000, 0, 1))
	end
	if ply == LocalPlayer() and Face.testPain then pain = Face.testPain end

	local mood = lastMood[ply] or {}
	lastMood[ply] = mood
	mood.pain, mood.out, mood.t = pain, out, now

	-- faces are unreadable past this range: keep the mood (death faces use
	-- it) but skip the ~20 flex writes per player per frame
	if ply ~= LocalPlayer() and ent:GetPos():DistToSqr(EyePos()) > FACE_FAR_SQR then
		if events[ply] and not events[ply].ch and now - events[ply].start > events[ply].dur then
			events[ply] = nil
		end
		return true
	end

	local jaw, blinkHold = 0, 0
	local talking = false
	local blinkRate = 40
	if ply.hgTooth and hg.ToothFace and not out then
		local name, k, open = hg.ToothFace(ply)
		if name then
			Max(info, name, k, 0, now)
			AddJaw(info, open)
		end
	end
	-- making something, or a needle going in (homigrad/sh_craft_hands.lua, sh_inject.lua)
	local busy = not out and (ply.hgCraft and hg.Craft or ply.hgDress and hg.Dress or ply.hgGive and hg.Give or (ply.ZC_AA_Ease or 0) > 0.01 and hg.WristFace and WRIST)
	if busy and busy.Face then
		local list, open, shut = busy.Face(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = shut or 0
		end
	end

	-- a weapon being pulled out: both of them (homigrad/cl_pullout_pose.lua)
	if not out and hg.Pullout and hg.Pullout.Face then
		local list, open, shut = hg.Pullout.Face(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- how they feel (homigrad/sh_mood_show.lua)
	if not out and hg.MoodFace then
		local list, open, shut = hg.MoodFace(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.05 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- sneezing (homigrad/sh_sneeze.lua)
	if not out and ply.hgSneeze and hg.Sneezing then
		local list, open, shut = hg.Sneezing.Face(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- breathing in TZP (weapons/weapon_tzp.lua)
	if not out and hg.TZP and hg.TZP.Face then
		local list, open, shut = hg.TZP.Face(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- the mouth pulled open for a cyanide capsule (homigrad/sh_poison_feed.lua). Out cold: only the jaw
	local fedOpen = 0
	if hg.Fed and hg.Fed.Face then
		local list, open, shut = hg.Fed.Face(ply)
		if list and out then fedOpen = open or 0
		elseif list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	-- a fury coming on (modes/beatdown/cl_beatdown_cam.lua)
	if not out and hg.BeatdownFace then
		local list, open, shut = hg.BeatdownFace(ply)
		if list then
			for name, k in pairs(list) do Max(info, name, k, k > 0.8 and 0.12 or 0, now) end
			if (open or 0) > 0 then AddJaw(info, open) end
			blinkHold = math.max(blinkHold or 0, shut or 0)
		end
	end

	if out then
		events[ply] = nil
		jaw, blinkHold, blinkRate = math.max(0.18, fedOpen), 1, 4
		-- open throat: the face stays locked for a moment before it goes slack,
		-- the lids not quite shut
		if ply:GetNWBool("ZC_NeckActive", false) then
			mood.neckOut = mood.neckOut or now
			local t = now - mood.neckOut
			local k = 1 - Smooth((t - 1.2) / 2.2)
			Max(info, "grimace", 0.75 * k, 0.3, now)
			Max(info, "agony", 0.6 * k, 0.1, now)
			jaw = 0.18 + 0.12 * k * math.abs(math.sin(now * 2.3))
			blinkHold = 1 - 0.45 * k
		end
	else
		mood.neckOut = nil
		local tremor = math.Clamp((pain - 0.45) * 0.5, 0, 0.25)
		-- Fractured: pain reads on the face from moderate levels up (sqrt curve,
		-- pain 0.3 -> ~0.4 grimace), throbs slowly instead of sitting frozen,
		-- and sharpens into the full pain face when it is severe
		local seedP = ply:EntIndex() * 0.7
		local ps = math.sqrt(math.max(pain, 0))
		local throb = 1 - 0.15 * (0.5 + 0.5 * math.sin(now * 4.4 + seedP))
		Max(info, "grimace", math.Clamp((ps - 0.2) * 1.25, 0, 0.9) * throb, tremor, now)
		if ps > 0.75 then Max(info, "pain", math.min((ps - 0.75) * 2.4, 0.6) * throb, tremor, now) end
		Max(info, "fear", fear * 0.75, 0, now)

		-- wince: a sudden rise in pain (a hit, a bone going) squeezes the face
		-- for a moment. Read from the pain value itself, so no networking.
		mood.base = mood.base or pain
		if pain - mood.base > 0.07 and now - (mood.winceT or 0) > 0.8 then
			mood.winceT, mood.winceK = now, math.Clamp((pain - mood.base) * 4, 0.45, 1)
		end
		mood.base = mood.base + (pain - mood.base) * math.min(1, dt * 1.5)
		if Face.testWince then mood.winceT, mood.winceK, Face.testWince = now, 1, nil end
		local wt = mood.winceT and (now - mood.winceT) or 99
		if wt < 0.75 then
			local wk = mood.winceK * Smooth(wt / 0.06) * (1 - Smooth((wt - 0.15) / 0.6))
			Max(info, "pain", wk, 0.15, now)
			Max(info, "squint", wk * 0.9, 0, now)
			blinkHold = math.max(blinkHold, wk * 0.55)
		end

		-- open throat: the face goes through it with them. Three looks run into
		-- each other: wide-eyed panic, the pain itself, and the fight for air
		if ply:GetNWBool("ZC_NeckActive", false) then
			local seed = ply:EntIndex() * 1.3
			local hurt = ply:GetNWFloat("ZC_NeckPain", 0.6)
			local hands = ply:GetNWInt("ZC_NeckHands", 0)
			local a = now * (0.55 + 0.35 * hurt) + seed
			local panic = Smooth(0.5 + 0.75 * math.sin(a))
			local agony = Smooth(0.45 + 0.75 * math.sin(a + 2.1)) * (0.45 + 0.55 * hurt)
			local gasp = Smooth(0.4 + 0.8 * math.sin(a * 1.9 + 4.2))
			Max(info, "fear", (0.45 + 0.45 * panic) * (1 - 0.5 * agony), 0.06, now)
			Max(info, "startle", 0.45 * panic * (1 - agony), 0, now)
			Max(info, "choke", 0.3 + 0.55 * agony, 0.14, now)
			Max(info, "pain", 0.85 * agony * hurt, 0.12, now)
			Max(info, "squint", 0.85 * agony, 0.1, now)
			-- the mouth works for air: wide on the way in, trembling shut again
			local pull = math.max(math.sin(now * (3.1 + 2.2 * hurt) + seed), 0) ^ 1.5
			jaw = math.max(jaw, 0.1 + (0.18 + 0.42 * gasp) * pull * (1 - 0.35 * agony))
			-- whole body locked: teeth clenched, eyes screwed shut
			local fists = math.floor(hands / 8) == 3 or hands % 8 == 3
			mood.lock = Lerp(math.min(1, dt * 9), mood.lock or 0, fists and 1 or 0)
			if mood.lock > 0.02 then
				Max(info, "scream", 0.7 * mood.lock, 0.2, now)
				Max(info, "grimace", mood.lock, 0.25, now)
				jaw = Lerp(mood.lock, jaw, 0.08)
			end
			blinkHold = math.max(blinkHold, 0.6 * agony, 0.8 * mood.lock)
			-- the lids get heavy as the blood goes
			blinkHold = math.max(blinkHold, math.max(fear - 0.55, 0) * (0.8 + 0.4 * math.sin(now * 0.8 + seed)))
		end

		-- in a chokehold: eyes wide and teeth bared at first, then screwed shut and
		-- gaping for air, and the face goes slack as they do
		if ply:GetNWBool("BeingChoked", false) then
			mood.chokeT = mood.chokeT or now
			local held, seed = now - mood.chokeT, ply:EntIndex() * 1.7
			local v = math.Clamp(ply:GetNWFloat("ChokeVigor", 1), 0, 1)
			local inn = Smooth(held / 0.2)
			local alarm = 1 - Smooth((held - 0.8) / 1.6)
			local wave = 0.5 + 0.5 * math.sin(now * (1.2 + 2 * v) + seed)
			local strain = (0.45 + 0.55 * wave) * (0.35 + 0.65 * v)
			Max(info, "startle", 0.8 * alarm * inn, 0, now)
			Max(info, "fear", (0.35 + 0.4 * (1 - wave)) * inn, 0.05, now)
			Max(info, "choke", (0.4 + 0.6 * strain) * inn, 0.14 * v, now)
			Max(info, "pain", 0.95 * strain * inn, 0.14 * v, now)
			Max(info, "grimace", 0.8 * strain * inn, 0.1 * v, now)
			Max(info, "squint", 0.9 * strain * (1 - alarm) * inn, 0.06, now)
			local gulp = math.max(math.sin(now * (2.2 + 3 * v) + seed * 2), 0) ^ 1.4
			jaw = math.max(jaw, (0.16 + 0.5 * gulp * (0.4 + 0.6 * v)) * inn)
			-- they have understood that they are not getting out: eyes torn open, darting mouth
			local lost = ply:GetNWFloat("ChokePanic", 0)
			mood.chokeP = Lerp(math.min(1, dt * 5), mood.chokeP or 0, lost)
			lost = mood.chokeP * (0.35 + 0.65 * v)
			if lost > 0.02 then
				Max(info, "startle", lost, 0.12, now)
				Max(info, "fear", lost, 0.16, now)
				jaw = math.max(jaw, lost * (0.22 + 0.3 * math.abs(math.sin(now * 7.3 + seed))))
			end
			blinkHold = math.max(blinkHold, 0.55 * strain * (1 - alarm) * (1 - lost), (1 - v) * 0.75 * (1 - alarm))
		else
			mood.chokeT = nil
		end

		-- holding breath: a squint that tightens the longer it's held, starting
		-- to shake near the end; the mouth stays shut (no panting)
		local holding = ply:GetNWBool("HG_HoldBreath", false)
		if ply == LocalPlayer() and org then holding = org.holdingbreath and true or false end
		if holding then
			mood.breathT = mood.breathT or now
			local held = now - mood.breathT
			local strain = Smooth(held / 8)
			local seedB = ply:EntIndex() * 0.9
			local k = Smooth(held / 0.25) * (0.6 + 0.35 * strain)
				* (1 + 0.06 * strain * math.sin(now * 3.1 + seedB))
			Max(info, "holdbreath", k, 0.12 * strain, now)
			blinkHold = math.max(blinkHold, 0.18 + 0.17 * strain)
		else
			mood.breathT = nil
		end

		-- hurt / bleeding people breathe through the mouth
		local pant = math.max(pain - 0.4, fear - 0.2, 0)
		if pant > 0 and not holding then jaw = math.max(jaw, pant * (0.12 + 0.1 * math.sin(now * (3 + pant * 3)))) end

		local ev = events[ply]
		if ev then
			local lip = Lip(ev, now)
			if lip == nil then
				ev.endAt = ev.endAt or now
				lip = 0
			end
			local w = Smooth((now - ev.start) / 0.08)
			if ev.endAt then
				w = w * (1 - Smooth((now - ev.endAt) / 0.5))
				if now - ev.endAt > 0.5 then events[ply] = nil end
			end
			Max(info, KIND_EXPR[ev.kind], w * ev.inten, 0.12, now)
			-- what is being said, off the real sound. Close by only
			local ch = ev.ach or ev.ch
			if hg.Lips and ch and IsValid(ch) and lip > 0 and not ev.endAt and ent:GetPos():DistToSqr(EyePos()) < 700 * 700 then
				ev.lips = ev.lips or hg.Lips.New()
				local open = hg.Lips.FromSound(ev.lips, ch, lip, now, dt)
				local k = ev.kind == KIND_SPEECH and 1 or (ev.kind == KIND_SCREAM or ev.kind == KIND_CHOKE) and 0.4 or 0.65
				Shapes(info, ev.lips, k, now)
				lip = Lerp(k, lip, open * 1.25)
				talking = true
			end
			-- how wide: emitted loudness when the server sent it, else intensity
			jaw = jaw + lip * KIND_JAW[ev.kind] * (ev.loud and (0.3 + 0.85 * ev.loud) or ev.inten)
			mood.voiced = now
			-- (homigrad/sh_foam.lua: words bubble)
			if ev.kind ~= KIND_BREATH then ply.hgVoiced, ply.hgVoicedAt = lip, now end
			if ev.kind ~= KIND_SPEECH and ev.kind ~= KIND_BREATH and ev.kind ~= KIND_MOAN then
				blinkHold = math.max(blinkHold, (ev.kind == KIND_COUGH and 0.75 or 0.3) * w * ev.inten)
			end
		end

		if ply.suiciding then blinkHold = 1 end
		-- gas or worse in the eyes (homigrad/sh_eyes_hurt.lua)
		local eyesK = hg.EyesHurt and hg.EyesHurt.K(ply) or 0
		if eyesK > 0.03 then
			blinkHold = math.max(blinkHold, math.min(eyesK * 2, 1))
			Max(info, "agony", math.min(eyesK * 1.3, 1), 0.14, now)
			jaw = math.max(jaw, eyesK * (0.3 + 0.12 * math.sin(now * 5 + ply:EntIndex())))
		end
	end

	-- an overdose (homigrad/sh_overdose.lua): nothing in the face is held up any more, one side
	-- even less than the other; the lids come down with the head, the eyes roll up under them
	local od = ply:GetNWFloat("hgOD", 0)
	if od > 0.04 and hg.Overdose and hg.Overdose.Nod then
		local nod, caught = hg.Overdose.Nod(ply, now)
		local seedO = ply:EntIndex() * 1.9
		mood.od = Lerp(math.min(1, dt * 2), mood.od or 0, od)
		local k = mood.od
		Max(info, "moan", math.min(k * 1.3, 0.85), 0.05, now)
		Max(info, "startle", 0.7 * caught * k, 0, now)
		Max(info, "agony", 0.45 * k * Smooth(math.sin(now * 0.7 + seedO) * 2 - 0.6), 0.12, now)
		jaw = math.max(jaw, k * (0.24 + 0.2 * nod + 0.08 * math.sin(now * 1.1 + seedO)))
		JawSkew(info, ply:EntIndex() % 2 + 1, 1.3 * k, now, seedO)
		local flutter = 0.12 * math.max(math.sin(now * 19 + seedO), 0) * Smooth(math.sin(now * 0.9 + seedO) * 3)
		if out then
			-- out of it, the lids do not close all the way
			blinkHold, blinkRate = 0.62 + flutter, 5
		else
			blinkHold = math.max(blinkHold, k * (0.42 + 0.45 * nod) + flutter * k - 0.5 * caught * k)
		end
		if k > 0.12 and ent.SetEyeTarget then
			local a = ent:EyeAngles()
			local up = Smooth(math.sin(now * 0.55 + seedO) * 1.6 + 1.2 * k - 0.5) * k
			local side = math.sin(now * 0.8 + seedO) * 22 * k
			if ent:IsRagdoll() then
				ent:SetEyeTarget(Vector(100, side, 130 * up))
			else
				ent:SetEyeTarget(ply:EyePos() + a:Forward() * 60 + a:Right() * side + Vector(0, 0, 95 * up))
			end
		end
	else
		mood.od = nil
	end

	-- microphones
	if (voice or 0) > 0 or mood.lips then
		local lips = hg.Lips
		if lips then
			mood.lips = mood.lips or lips.New()
			local on = ply:IsSpeaking()
			local vol = on and ply:VoiceVolume() or 0
			if on and vol <= 0 and ply == LocalPlayer() then vol = lips.Pretend(now, 1) end
			local open, yell = lips.FromMic(mood.lips, vol, now, dt)
			local can = out and 0 or 1
			Shapes(info, mood.lips, can * (1 - 0.7 * yell), now)
			Max(info, "scream", yell * can, 0.1, now)
			Max(info, "lip_brow", 0.6 * math.Clamp((mood.lips.slow or 0) * 3, 0, 1) * can, 0, now)
			blinkHold = math.max(blinkHold, 0.35 * yell)
			jaw, talking = math.max(jaw, math.min(open * can, 1)), true
			if on then mood.spoke = now elseif now - (mood.spoke or 0) > 1 then mood.lips = nil end
		else
			jaw = math.max(jaw, math.min(voice or 0, 1))
		end
	elseif ply == LocalPlayer() and ply:IsSpeaking() then
		mood.lips = hg.Lips and hg.Lips.New()
	end
	if hg.Lips and hg.Lips.test and ply == hg.Lips.testOn then
		Max(info, "lip_" .. hg.Lips.test, 1, 0, now)
		jaw = hg.Lips.JAW[hg.Lips.test]
	end

	-- broken jaw: it hangs open and crooked; talking only works it a little
	local broken = JawBrokenOf(ply)
	local seed = ply:EntIndex() * 2.1
	if broken then
		-- it can't be closed: the mouth stays wide open, sags further on every
		-- breath out and jerks when they try to talk with it
		local sag = 0.06 * math.sin(now * 1.7 + seed) + 0.03 * math.sin(now * 5.1 + seed)
		jaw = 0.74 + sag + jaw * 0.26
		-- nothing holds the lips shut either
		for _, name in ipairs({ "grimace", "holdbreath" }) do
			for id in pairs(info.expr[name]) do
				if info.clench[id] then tgt[id] = 0 end
			end
		end
		if not out then
			Max(info, "squint", 0.4, 0.08, now)
			Max(info, "moan", 0.45, 0.06, now)
		end
	end
	AddJaw(info, jaw)
	if broken then
		-- both sides come down with it or the lip is pinched to a point; one hangs lower
		for id in pairs(info.mouth) do tgt[id] = math.max(tgt[id] or 0, jaw * 0.86) end
		JawSkew(info, ply:EntIndex() % 2 + 1, 1.25, now, seed)
	end
	JawHang(ent, fs, info, broken)
	local full = not broken and Stuffed(ent, ply) and 1 or 0
	fs.full = math.Approach(fs.full or full, full, dt * 5)
	if fs.full > 0 and not out then Max(info, "stuffed", fs.full * (1 - math.min(pain * 2, 1)), 0, now) end
	Grin(ent, fs, math.max(fs.full, not broken and not out and hg.TZP and hg.TZP.Goofy and hg.TZP.Goofy(ply) or 0))
	if fs.full > 0 then HoldOpen(ent, info, fs.full, talking and math.Clamp(jaw, 0, 1) or 0) end

	local blink = 0
	if info.blink then
		blink = out and (mood.od and blinkHold or 1) or math.max(Blink(fs, now, 1 + pain * 1.5), blinkHold)
	end
	-- (a mouth that talks has to be quick)
	Write(ent, fs, info, dt, talking and 34 or 16, talking and 26 or 7, info.blink and blink, blinkRate)
	return true
end

-- ===== death faces =====
local deadSeen = setmetatable({}, { __mode = "k" }) -- [ply] = corpse / false

local function Pick(a, b) return math.Rand(a, b) end

local function StartDeath(ply, corpse, now)
	local mood = lastMood[ply] or {}
	local recent = mood.t and (now - mood.t) < 1.5
	local pain = recent and (mood.pain or 0) or 0
	local calm = recent and mood.out or false
	local hurt = pain > 0.2 or (mood.voiced and now - mood.voiced < 4)
	local quick = not calm and not hurt

	local d = {
		start = now, seed = math.Rand(0, 100),
		calm = calm, quick = quick,
		agony = calm and 0.3 or (quick and Pick(0.25, 0.5) or Pick(1.4, 2.4) + pain * 1.2),
		relax = calm and Pick(1.5, 2.5) or Pick(1.8, 3.2),
		eyeCur = Vector(100, 0, 0), eyeTgt = Vector(100, 0, 0), eyeNext = 0,
		deadJaw = Pick(0.18, 0.5),
		-- a broken jaw stays broken on the corpse: hangs wider, crooked
		jawSide = ply:GetNWBool("HG_JawBroken", false) and (ply:EntIndex() % 2 + 1) or nil,
		stare = Vector(1000, Pick(-40, 40), Pick(-140, -40)),
		gasps = {},
	}
	local r = math.random()
	if calm then
		d.deadLid = Pick(0.6, 0.95)
	elseif r < 0.4 then
		d.deadLid = Pick(0.08, 0.3)
	elseif r < 0.8 then
		d.deadLid = Pick(0.4, 0.65)
	else
		d.deadLid = Pick(0.75, 0.9)
	end
	-- agonal gasps through the agony stretch
	if not calm and not quick then
		local t = Pick(0.15, 0.4)
		while t < d.agony + d.relax * 0.4 and #d.gasps < 3 do
			d.gasps[#d.gasps + 1] = t
			t = t + Pick(0.7, 1.4)
		end
	end
	if d.jawSide then d.deadJaw = Pick(0.7, 0.9) end
	deaths[corpse] = d
end

local function GaspCurve(gt)
	if gt < 0 or gt > 1.1 then return 0 end
	if gt < 0.35 then return Smooth(gt / 0.35) end
	if gt < 0.5 then return 1 end
	return 1 - Smooth((gt - 0.5) / 0.6)
end

local function DeadJaw(info, d, jaw, now)
	jaw = math.max(jaw, 0.6)
	for id in pairs(info.mouth) do tgt[id] = math.max(tgt[id] or 0, jaw * 0.86) end
	JawSkew(info, d.jawSide, 1, now, d.seed)
end

-- it stays in there
local function DeadFull(corpse, fs, info, d)
	if d.jawSide then return end
	local on = Stuffed(corpse)
	if not on and not fs.grin then return end
	Grin(corpse, fs, on and 1 or 0)
	if on then HoldOpen(corpse, info, 1, 0) end
end

local function AnimateDeath(corpse, d, now)
	local info = ModelInfo(corpse)
	if not info then deaths[corpse] = nil return end
	local fs = FaceState(corpse)

	if d.done then
		-- hold the dead face (cheap refresh in case something reset it)
		if now >= (d.refresh or 0) then
			d.refresh = now + 2
			table.Empty(tgt)
			Max(info, "dead", 1, 0, now)
			AddJaw(info, d.deadJaw)
			if d.jawSide then DeadJaw(info, d, d.deadJaw, 0) end
			JawHang(corpse, fs, info, d.jawSide)
			DeadFull(corpse, fs, info, d)
			Write(corpse, fs, info, 1, 50, 50, info.blink and d.deadLid, 50)
			corpse:SetEyeTarget(d.stare)
		end
		return
	end

	local dt = math.Clamp(now - (fs.last or now), 0, 0.1)
	fs.last = now
	table.Empty(tgt)

	local t = now - d.start
	local jaw, blink

	-- gasps happen in both phases (they fade with the relax)
	local gasp = 0
	for _, g in ipairs(d.gasps) do gasp = math.max(gasp, GaspCurve(t - g)) end

	if t < d.agony then
		local u = t / d.agony
		if d.calm then
			jaw, blink = 0.18, 1
		elseif d.quick then
			Max(info, "startle", Smooth(t / 0.06), 0, now)
			jaw, blink = 0.3, 0
		else
			local k = Smooth(t / 0.15) * (1 - 0.25 * u)
			Max(info, "agony", k, 0.18, now)
			Max(info, "grimace", k * 0.5 * (1 - u), 0.2, now)
			jaw = 0.12 + gasp * 0.6
			-- lids flutter, more as they fade
			blink = 0.1 + (0.2 + 0.3 * u) * math.max(0, math.sin(t * 9 + d.seed)) ^ 4

			-- eyes dart around, then roll up as they go
			if now >= d.eyeNext then
				if u > 0.7 then
					d.eyeTgt = Vector(100, Pick(-6, 6), Pick(45, 65))
					d.eyeNext = now + Pick(0.3, 0.6)
				else
					d.eyeTgt = Vector(100, Pick(-40, 40), Pick(-25, 30))
					d.eyeNext = now + Pick(0.12, 0.45) * (1 + u)
				end
			end
			d.eyeCur = LerpVector(math.min(1, dt * 12), d.eyeCur, d.eyeTgt)
			corpse:SetEyeTarget(d.eyeCur + Vector(0, math.sin(now * 40) * 0.8, math.cos(now * 47) * 0.8))
		end
	else
		local u = Smooth((t - d.agony) / d.relax)
		if not d.calm then
			Max(info, d.quick and "startle" or "agony", (1 - u) * 0.8, 0.1 * (1 - u), now)
		end
		Max(info, "dead", u, 0, now)
		jaw = Lerp(u, d.calm and 0.18 or 0.15, d.deadJaw) + gasp * 0.5 * (1 - u)
		blink = Lerp(u, d.calm and 1 or 0.15, d.deadLid)

		if not d.calm then
			d.eyeCur = LerpVector(math.min(1, dt * 2), d.eyeCur, d.stare)
			corpse:SetEyeTarget(d.eyeCur)
		end
		if t > d.agony + d.relax + 0.3 then
			d.done = true
			d.refresh = 0
		end
	end

	AddJaw(info, jaw)
	if d.jawSide then DeadJaw(info, d, jaw, now) end
	JawHang(corpse, fs, info, d.jawSide)
	DeadFull(corpse, fs, info, d)
	Write(corpse, fs, info, dt, 10, 3.5, info.blink and blink, 18)
end

hook.Add("Think", "HG_FaceDeath", function()
	local now = CurTime()

	for _, ply in player.Iterator() do
		if ply:Alive() then
			deadSeen[ply] = nil
			ply.hgFaceDeadSince = nil
		elseif not deadSeen[ply] then
			ply.hgFaceDeadSince = ply.hgFaceDeadSince or now
			local corpse = ply:GetNWEntity("RagdollDeath")
			if not IsValid(corpse) then
				local b = lastBody[ply]
				if IsValid(b) and not b:IsPlayer() then corpse = b end
			end
			if IsValid(corpse) and not corpse:IsPlayer() then
				deadSeen[ply] = true
				if not deaths[corpse] then StartDeath(ply, corpse, now) end
				events[ply] = nil
			elseif now - ply.hgFaceDeadSince > 3 then
				deadSeen[ply] = true -- no corpse showed up; give up
			end
		end
	end

	local lp = LocalPlayer()
	local eye = IsValid(lp) and lp:EyePos() or vector_origin
	for corpse, d in pairs(deaths) do
		if not IsValid(corpse) then
			deaths[corpse] = nil
		elseif d.done or corpse:GetPos():DistToSqr(eye) < 2500 * 2500 then
			AnimateDeath(corpse, d, now)
		else
			-- out of range while animating: skip straight to the end state
			d.done = true
			d.refresh = 0
		end
	end
end)


-- face_pain_test [0-1|off]: show your own face at this pain level (third
-- person to see it). face_wince_test: one wince.
concommand.Add("face_pain_test", function(_, _, args)
	local a = args[1]
	if not a or a == "off" then Face.testPain = nil print("[face] pain test off") return end
	Face.testPain = math.Clamp(tonumber(a) or 0.5, 0, 1)
	print("[face] showing pain " .. Face.testPain .. " on your face (face_pain_test off to stop)")
end)
concommand.Add("face_wince_test", function() Face.testWince = true end)