if not CLIENT then return end

--[[ Blood detail: Maximum (hg_blood_quality 2).
	The blood addon that draws Fractured's cuts and bruises (lua/advancedblood) can do a
	lot more: blood as a film that runs over the body and round what stands out of it
	(brow, nose, ears, chin), drops that hang and fall, streams, pools that spread over
	the floor, stains with a surface of their own instead of engine decals (so the
	engine's decal limit does not count). All that is held at nothing in its
	sh_config.lua. Here it is let loose, for the player who asked for it and nobody else:
	it is worked out on their own computer from what everybody is sent anyway. What is
	random in it is drawn from the number the server gave each hit, so two players with
	this setting see the same.

	With it on, Fractured's own particles are not drawn (abl_zcity_takeover). ]]

local cvQuality = CreateClientConVar("hg_blood_quality", "1", true, false, "How much work goes into blood: 1 = normal, 2 = maximum (costs a lot of frames)", 1, 2)

function hg.MaxBlood()
	return ABL ~= nil and ABL.Config ~= nil and cvQuality:GetInt() >= 2 and ABL.Enabled()
end

---------------------------------------------------------------------------
-- the numbers
---------------------------------------------------------------------------
local TIERS = {
	[5] = { bodyflow = true, flowHz = 60, runoffHz = 60, drops = 130, secondary = 1, satellites = 1 },
	[4] = { bodyflow = true, flowHz = 30, runoffHz = 30, drops = 70, secondary = 0.7, satellites = 0.7 },
	[3] = { bodyflow = true, flowHz = 15, runoffHz = 15, drops = 40, secondary = 0.3, satellites = 0.3 },
	[2] = { flowHz = 8, runoffHz = 8, drops = 12, particlesOnly = false },
	[1] = { flowHz = 4, runoffHz = 4, drops = 4 },
}
local NUMBERS = {
	Body = { maxPerSource = 24, flingAccel = 2900 },
	Flow = { maxNodes = 70, maxNodesSrc = 900, worldChans = 24, worldShare = 0.35, landChans = 6, maxChans = 26, branchMax = 2, bakeDist = 260, lineDist = 260, haloDist = 300 },
	-- (liquidTint: in the shade fresh blood shone like paint)
	-- (cell: how fine the film is. share, paintShare: how much of the time that passes the running of
	-- it and the painting of it may take, all bodies together: cl_film.lua, cl_filmdraw.lua)
	Film = { cell = 0.38, share = 0.075, paintShare = 0.075, liquidTint = 0.8, dropRate = 9, maxCells = 12000, rippleDist = 140, fullCount = 2, fullDist = 300, glossDist = 260, drawDist = 1500 },
	-- (split 0: with it the liquid lay over cloth like red tape)
	V19 = { split = 0, b2 = 1, surface = 1, dye = 1, lerp = 1, waves = 1, pendPaint = 1, pendant = 1, pendDist = 220, pendMax = 8, pendSpawn = 1, poolModelLight = 1, poolDepthColour = 1, poolBodyFill = 1, steer = 1, foldWarp = 0.6 },
	P20 = { flux = 1, dye = 1, liquid = 1, ageLiquid = 1, env = 1 },
	-- (envStrength: the sky mirrored in a thin wet layer made it grey and pink)
	Pool = { maxBlobs = 10, maxSats = 14, envStrength = 0.3 },
	-- (wide: read by D.Link, cl_droplets.lua. A stream holds together longer and is easier to see)
	StreamBreak = { k = 0.09, max = 0.5, wide = 1.7 },
	Stain = { cellCap = 6 },
	Ground = { cellCap = 6, rate = 180, drawDist = 1800, bodyDist = 340, smallDist = 175, glossDist = 260 },
	Impact = { maxSecondary = 7, maxGeneration = 2 },
	-- (bigGrow, extraMarks: read by cl_wounds.lua and cl_woundfx.lua)
	Wound = { swing = 1, maxRecords = 160, bigGrow = 1, extraMarks = 1 },
	WoundFX = { maxPerSource = 40, extraMarks = 1 },
}
local CONVARS = {
	abl_quality = "4", abl_wound_max = "40", abl_budget_ms = "7", abl_max_droplets = "900", abl_max_blobs = "260",
	abl_max_body_segments = "5000", abl_max_pools = "56", abl_max_pools_per_body = "5", abl_pool_max_size = "72", abl_max_runoff = "140",
	abl_max_overlays = "500", abl_max_particles = "500", abl_max_ground_stains = "1100", abl_max_ground_stains_per_body = "500",
	abl_max_body_decals = "24", abl_max_traces = "450", abl_body_catch = "1", abl_sounds = "1", abl_liquid_v19 = "1", abl_liquid_p20 = "1",
	abl_zcity_takeover = "1",
}

local kept -- what everything was before
local function Set(on)
	local C = ABL and ABL.Config
	if not C or (kept ~= nil) == on then return end
	if on then
		kept = { t = {}, v = {} }
		local function Put(tab, vals)
			local old = { tab = tab, vals = {}, new = vals }
			for k, v in pairs(vals) do old.vals[k] = tab[k] tab[k] = v end
			kept.t[#kept.t + 1] = old
		end
		for i, vals in pairs(TIERS) do Put(C.LODTiers[i], vals) end
		for name, vals in pairs(NUMBERS) do if C[name] then Put(C[name], vals) end end
		for name, v in pairs(CONVARS) do
			local cv = GetConVar(name)
			-- (kept on disk too: the game may be closed with this on, and these are saved)
			if cv then
				kept.v[name] = cookie.GetString("hg_max_blood_" .. name) or cv:GetString()
				cookie.Set("hg_max_blood_" .. name, kept.v[name])
				RunConsoleCommand(name, v)
			end
		end
	else
		for _, old in ipairs(kept.t) do for k in pairs(old.new) do old.tab[k] = old.vals[k] end end
		for name, v in pairs(kept.v) do RunConsoleCommand(name, v) cookie.Delete("hg_max_blood_" .. name) end
		kept = nil
	end
	-- what is already lying there was made by the other rules
	timer.Simple(0.05, function() if ABL.ClearAll then pcall(ABL.ClearAll) end end)
end

-- (sh_config.lua puts its own values back a moment after loading: after that)
local ready = false
timer.Simple(1.5, function() ready = true end)
hook.Add("Think", "hg_max_blood", function()
	if not ready or not ABL or not ABL.Loaded then return end
	local on = cvQuality:GetInt() >= 2
	if on ~= (kept ~= nil) then Set(on) end
end)
-- (left on when the game was closed, and turned down since: what was kept goes back)
timer.Simple(1.6, function()
	if cvQuality:GetInt() >= 2 then return end
	for name in pairs(CONVARS) do
		local v = cookie.GetString("hg_max_blood_" .. name)
		if v and GetConVar(name) then RunConsoleCommand(name, v) cookie.Delete("hg_max_blood_" .. name) end
	end
end)

---------------------------------------------------------------------------
-- the nose and the mouth bleed like wounds: down the lips and the chin, and off it
---------------------------------------------------------------------------
local HEAD = "ValveBiped.Bip01_Head1"
local spots = {} -- model -> places in the head bone's space

local function Spots(body)
	local mdl = body:GetModel()
	if spots[mdl] then return spots[mdl] end
	local bone = body:LookupBone(HEAD)
	local m = bone and body:GetBoneMatrix(bone)
	local id = body:LookupAttachment("eyes")
	local a = id and id > 0 and body:GetAttachment(id)
	if not (m and a) then return end
	local f, r, u = a.Ang:Forward(), a.Ang:Right(), a.Ang:Up()
	local function L(p) return (WorldToLocal(p, angle_zero, m:GetTranslation(), m:GetAngles())) end
	local s = {
		noseL = L(a.Pos + f * 1.5 - u * 2.05 - r * 0.28), noseR = L(a.Pos + f * 1.5 - u * 2.05 + r * 0.28),
		lipL = L(a.Pos + f * 1.0 - u * 3.3 - r * 0.75), lipR = L(a.Pos + f * 1.0 - u * 3.3 + r * 0.75),
		mouth = L(a.Pos + f * 1.6 - u * 3.2),
		face = L(a.Pos + f * 2 - u * 3.2) - L(a.Pos - u * 3.2),
	}
	spots[mdl] = s
	return s
end

-- an opened wrist: the list only names the forearm, and it bled from the elbow
ABL = ABL or {}
local WRISTS = { lwristartery = "L", rwristartery = "R" }
function ABL.PlaceWound(src, w)
	local side = WRISTS[w[7] or ""]
	local body = side and src.body
	if not IsValid(body) then return end
	local fb, hb = body:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm"), body:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local fm, hm = fb and ABL.BoneMatrix(body, fb), hb and ABL.BoneMatrix(body, hb)
	if not fm or not hm then return end
	local elbow, wrist = fm:GetTranslation(), hm:GetTranslation()
	-- the inside of it, a thumb above the hand
	local at = wrist + (elbow - wrist):GetNormalized() * 1.7 + hm:GetAngles():Right() * 1.1
	local out = table.Copy(w)
	out[2] = WorldToLocal(at, angle_zero, elbow, fm:GetAngles())
	return out
end

local OUT = Vector(-100, 0, 0)
local mouthBled, mouthAt = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local lists = setmetatable({}, { __mode = "k" })

-- (called by cl_sources.lua: more wounds for this character, in the layout of its own list)
ABL = ABL or {}
function ABL.ExtraWounds(key)
	if not kept or not IsValid(key) or not key:IsPlayer() or not key:Alive() then return end
	local now = CurTime()
	local nose = key:GetNWFloat("hg_nosebleed_end", 0) - now
	local lost = key:GetNWInt("hg_mouthblood", 0)
	if lost > (mouthBled[key] or 0) then mouthAt[key] = now end
	mouthBled[key] = lost
	local mouth = 28 - (now - (mouthAt[key] or -100))
	if nose <= 0 and mouth <= 0 then lists[key] = nil return end
	local body = ABL.ZC.GetBody(key)
	local s = IsValid(body) and Spots(body)
	if not s then return end
	local list = lists[key] or { born = now }
	lists[key] = list
	for i = #list, 1, -1 do list[i] = nil end
	local function Add(size, at) list[#list + 1] = { size, at, angle_zero, HEAD, list.born, OUT } end
	if nose > 0 then
		-- one side runs first, the other comes with a worse one
		local sev = math.Clamp(key:GetNWInt("hg_nosebleed_sev", 1), 1, 3)
		local ease = math.Clamp(nose / 12, 0.2, 1)
		local first = key:EntIndex() % 2 == 0
		Add((0.35 + sev * 0.5) * ease, first and s.noseL or s.noseR)
		if sev >= 2 then Add(sev * 0.35 * ease, first and s.noseR or s.noseL) end
	end
	if mouth > 0 then
		local size = math.Clamp(0.5 + lost * 0.16, 0.5, 2.4) * math.Clamp(mouth / 10, 0.15, 1)
		Add(size, key:EntIndex() % 2 == 0 and s.lipL or s.lipR)
	end
	return list
end

---------------------------------------------------------------------------
-- hit hard in the mouth: strings of blood and spit fly out of it the way the blow
-- went, hang together through the air and fall across the floor
---------------------------------------------------------------------------
local function MouthString(ev)
	local body = ev.body
	local s = IsValid(body) and body:GetBoneName(ev.bone) == HEAD and Spots(body)
	if not s then return end
	-- on the face, not the back of the head
	local out = s.face:GetNormalized()
	if (ev.lpos - s.mouth):Dot(out) < -4.5 or ev.lpos:DistToSqr(s.mouth) > 9 * 9 then return end
	local hard = math.Clamp((ev.damage - 2) / 7, 0, 1)
	if hard <= 0.05 then return end
	local rng = ABL.RNG((ev.seed or 0) * 6007 + 17)
	local m = body:GetBoneMatrix(ev.bone)
	local face = LocalToWorld(out, angle_zero, vector_origin, m:GetAngles())
	-- mostly where the fist was going, a bit forward out of the mouth, a bit up
	local way = (ev.dir * 1.0 + face * 0.75 + Vector(0, 0, 0.22)):GetNormalized()
	local side = way:Cross(vector_up)
	local owner = IsValid(ev.owner) and ev.owner or body
	local M = m:GetTranslation()
	local mouth = LocalToWorld(s.mouth, angle_zero, M, m:GetAngles())
	local src = ABL.Sources.byBody and ABL.Sources.byBody[body]
	local bv, D = owner:GetVelocity(), ABL.Drops
	-- Each string is let go in one piece: its front flies off, its end hardly leaves the lip, and
	-- the air draws it out between them. (The same drops at every frame rate and for everybody.)
	for i = 1, 1 + math.floor(hard * 2.2 + rng:Next()) do
		local dir = (way + side * rng:Range(-0.3, 0.3) + Vector(0, 0, rng:Range(-0.12, 0.2))):GetNormalized()
		local speed, bend, wave = rng:Range(130, 210) * (0.6 + hard * 0.6), side * rng:Range(-26, 26) + Vector(0, 0, rng:Range(-10, 16)), rng:Range(0, 6.28)
		local n = 16 + math.floor(hard * 12)
		local thick = rng:Range(0.16, 0.27) * (0.7 + hard * 0.5)
		local holder = {}
		for j = 0, n do
			local k = j / n -- 0 the front, 1 the end at the lip
			local v = dir * (speed * (1 - 0.86 * k)) + bend * (4 * k * (1 - k)) + vector_up * (math.sin(wave + k * 7) * 6 * k) + bv
			local p = mouth + dir * (1.6 * (1 - k))
			local d = D.Spawn(p.x, p.y, p.z, v.x, v.y, v.z, (k == 0 and 0.16 or 0.05) * rng:Range(0.8, 1.2), src, 0, 0)
			if not d then break end
			D.Link(d, holder, "string")
			-- (thick at its front, thin where it tears; in one piece for most of the way down)
			d.sw, d.tb = thick * (j == 0 and 1.7 or 1 - 0.6 * k), rng:Range(0.55, 0.8) + 0.35 * (1 - k)
		end
	end
end

-- (the hit message calls ABL.Emission.OnHit by name each time)
local function Wrap()
	local E = ABL and ABL.Emission
	if not (E and E.OnHit) or E.OnHit == E.hgWrapped then return end
	local orig = E.OnHit
	E.hgWrapped = function(ev, ...)
		if kept and not ev.replay and ev.class == ABL.Net.DMG_CLUB and IsValid(ev.body) then
			local ok, err = pcall(MouthString, ev)
			if not ok then ErrorNoHalt("[max blood] " .. tostring(err) .. "\n") end
		end
		return orig(ev, ...)
	end
	E.OnHit = E.hgWrapped
end
hook.Add("ABL_Loaded", "hg_max_blood", Wrap)
timer.Simple(0, Wrap)

concommand.Add("hg_max_blood_status", function()
	print("blood detail", cvQuality:GetInt(), "on", kept ~= nil, "bodies", ABL.Sources and #ABL.Sources.list, "drops", ABL.Drops and ABL.Drops.Count(), "pools", ABL.Pools and ABL.Pools.Count(), "ms", ABL.LOD and ABL.LOD.simMs, "scale", ABL.LOD and ABL.LOD.scale)
end)