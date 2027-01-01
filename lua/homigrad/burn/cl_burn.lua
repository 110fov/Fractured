--[[
	Burn progression (GoreBox-style) - CLIENT
	See sh_burn.lua for the overview.

	Everything you see is a smooth function of the body's heat:
	  * the heat shown on screen EASES toward the networked heat, so network updates never
	    make the look step or jump
	  * skin / clothing materials are clones of the body's own sub-materials with a burn overlay
	    ($detail) on top. The overlay has 32 keyframes that each differ from the next by only a few
	    percent (redness -> raw / blisters that dry out -> leathery cracked skin -> black crust),
	    and the tint is interpolated continuously in between
	  * decals are added one at a time as the heat rises
	  * smoke wisps fade in with how charred the body is
]]

hg = hg or {}
hg.Burn = hg.Burn or {}
local Burn = hg.Burn

local cl_visuals    = CreateClientConVar("hg_burn_visuals",     "1",    true, false, "Show burnt skin / clothing textures on bodies.", 0, 1)
local cl_decals     = CreateClientConVar("hg_burn_decals",      "1",    true, false, "Place burn decals on burnt bodies.", 0, 1)
local cl_decal_max  = CreateClientConVar("hg_burn_decal_max",   "20",   true, false, "Max burn decals per body.", 0, 80)
local cl_smoke      = CreateClientConVar("hg_burn_smoke",       "1",    true, false, "Smoke wisps rising from charred bodies.", 0, 1)
local cl_smoke_dist = CreateClientConVar("hg_burn_smoke_dist",  "1200", true, false, "Max distance for burn smoke wisps.", 100, 6000)
local cl_smoke_max  = CreateClientConVar("hg_burn_smoke_max",   "6",    true, false, "Max bodies emitting smoke at the same time.", 0, 40)
local cl_ease       = CreateClientConVar("hg_burn_smoothing",   "1.5",  true, false, "How quickly the shown burn catches up with the real one (lower = slower, smoother).", 0.3, 20)
local cl_scale      = CreateClientConVar("hg_burn_detail_scale", "8",   true, false, "How many times the burn texture repeats across the body texture. Higher = finer cracks / grain.", 1, 64)

-- ---------------------------------------------------------------------------
-- Look
-- ---------------------------------------------------------------------------

local KEYFRAMES = 32

local OVERLAY = { skin = {}, cloth = {} }
for i = 0, KEYFRAMES - 1 do
	OVERLAY.skin[i]  = "remorse/burn/skin_k" .. i
	OVERLAY.cloth[i] = "remorse/burn/cloth_k" .. i
end

-- Tint multiplied onto the original texture, interpolated linearly between the heat anchors
-- (none, start of singed, blistered, charred, deep char). Skin goes brick red -> brown -> black.
local TINT = {
	skin = {
		Vector(1.00, 1.00, 1.00),
		Vector(1.00, 0.88, 0.76),
		Vector(0.86, 0.66, 0.52),
		Vector(0.40, 0.32, 0.27),
		Vector(0.16, 0.13, 0.12),
	},
	cloth = {
		Vector(1.00, 1.00, 1.00),
		Vector(0.84, 0.80, 0.76),
		Vector(0.56, 0.52, 0.48),
		Vector(0.28, 0.26, 0.24),
		Vector(0.10, 0.095, 0.09),
	},
}

local SWITCH_AT = 0.6 -- keyframe hysteresis

local function sampleTint(kind, heat, anchors)
	local T = TINT[kind]
	if heat <= anchors[1] then return T[1] end
	for i = 1, 4 do
		if heat <= anchors[i + 1] then
			local f = (heat - anchors[i]) / (anchors[i + 1] - anchors[i])
			return LerpVector(f, T[i], T[i + 1])
		end
	end
	return T[5]
end

-- Which sub-materials are bare skin, which are never touched. Everything else is clothing.
local SKIN_PATTERNS = { "facemap", "cylmap", "/face", "face_", "head", "skin", "flesh", "arms", "gloves/hands" }
local SKIP_PATTERNS = { "eye", "teeth", "mouth", "tongue", "lens", "glass", "sprite" }

local kindCache = {}
local function kindOf(name)
	local k = kindCache[name]
	if k ~= nil then return k or nil end
	local lname = string.lower(name or "")
	k = "cloth"
	if lname == "" then
		k = false
	else
		for _, p in ipairs(SKIP_PATTERNS) do
			if string.find(lname, p, 1, true) then k = false break end
		end
		if k then
			for _, p in ipairs(SKIN_PATTERNS) do
				if string.find(lname, p, 1, true) then k = "skin" break end
			end
		end
	end
	kindCache[name] = k
	return k or nil
end

-- ---------------------------------------------------------------------------
-- Per-body state
-- ---------------------------------------------------------------------------

local tracked = setmetatable({}, { __mode = "k" }) -- ent -> state

local function newState(heat)
	return {
		shown = heat,     -- heat currently displayed (eases toward the real heat)
		slots = {},       -- slot -> { restore, kind, mat, name, kf, blend, tint, scaled }
		kf = nil,         -- keyframe currently displayed
		decals = 0,
		nextDecal = 0,
		nextSmoke = 0,
		p = 0,            -- overall burn progress 0..1, used by decals / smoke
	}
end

local function isOurs(sub)
	return sub ~= nil and sub ~= "" and string.find(sub, "hgburn_", 1, true) ~= nil
end

-- Fractured: ZCity's clothes are light grey textures, coloured at draw time by a
-- PlayerColor proxy (only where the texture's alpha says so: $blendtintbybasealpha).
-- A clone has no proxies, so burning clothes lost their colour and turned white.
-- The clone keeps the alpha mask now and the wearer's colour goes into its tint.
local UNSET = Vector(-1, -1, -1)
local COLOR_DEFAULT = Vector(0.24, 0.35, 0.42) -- what the proxy uses without a colour

local function wearerColor(ent)
	local col
	if ent:IsPlayer() then
		col = ent:GetPlayerColor()
	else
		-- Entity:GetPlayerColor() (cl_fake) returns black for "never set": ask directly
		col = ent:GetNWVector("PlayerColor", UNSET)
		if col.x < 0 then
			local owner = ent:GetNWEntity("ply")
			col = IsValid(owner) and owner:IsPlayer() and owner:GetPlayerColor() or COLOR_DEFAULT
		end
	end
	-- same limits as the Clamp proxy in the clothing materials
	return math.Clamp(col.x, 0.01, 1.25), math.Clamp(col.y, 0.01, 1.25), math.Clamp(col.z, 0.01, 1.25)
end

-- does this material take the player colour?
local coloredCache = {}
local function isColored(name, mat)
	if mat:GetInt("$blendtintbybasealpha") == 1 then return true end
	local c = coloredCache[name]
	if c == nil then
		c = false
		if string.sub(name, 1, 1) ~= "!" then
			local path = string.lower(string.gsub(name, "%.vmt$", ""))
			local vmt = file.Read("materials/" .. path .. ".vmt", "GAME")
			c = vmt ~= nil and string.find(string.lower(vmt), "playercolor", 1, true) ~= nil
		end
		coloredCache[name] = c
	end
	return c
end

-- Clone of the body's current sub-material, with the burn overlay on top.
local function getBurnMat(ent, slot, srcName)
	local srcMat = Material(srcName)
	if not srcMat or srcMat:IsError() then return nil end
	local base = srcMat:GetTexture("$basetexture")
	if not base then return nil end

	-- these pick the shader variant when the material is made and cannot be changed
	-- on a reused one, so they are part of the name (a new outfit on the same slot)
	local masked = srcMat:GetInt("$blendtintbybasealpha") == 1
	local nocull = srcMat:GetInt("$nocull") == 1
	local alphatest = srcMat:GetInt("$alphatest") == 1
	local translucent = srcMat:GetInt("$translucent") == 1
	local name = "hgburn_" .. ent:EntIndex() .. "_" .. slot .. "_"
		.. (masked and 1 or 0) .. (nocull and 1 or 0) .. (alphatest and 1 or 0) .. (translucent and 1 or 0)
	local params = {
		["$basetexture"]       = base:GetName(),
		["$model"]             = 1,
		["$halflambert"]       = 1,
		["$detail"]            = OVERLAY.cloth[0], -- must exist at creation so the shader gets the detail pass
		["$detailscale"]       = 2,
		["$detailblendfactor"] = 0,
		["$detailblendmode"]   = 2,                -- translucent detail: overlay alpha = coverage
		["$color2"]            = "[1 1 1]",
	}
	if masked then
		params["$blendtintbybasealpha"] = 1
		params["$blendtintcoloroverbase"] = srcMat:GetFloat("$blendtintcoloroverbase") or 0
	end
	if nocull then params["$nocull"] = 1 end
	if alphatest then
		params["$alphatest"] = 1
		params["$alphatestreference"] = srcMat:GetFloat("$alphatestreference") or 0.5
	end
	if translucent then params["$translucent"] = 1 end

	local mat = CreateMaterial(name, "VertexLitGeneric", params)
	if not mat or mat:IsError() then return nil end
	mat:SetTexture("$basetexture", base) -- CreateMaterial returns the cached material when the name is reused
	return mat, name, isColored(srcName, srcMat)
end

-- What was there before it burnt. With a new life the server sends the clothes again: the name in the slot is the
-- clean one then, but the burnt one is still what gets drawn. So it is always taken off and put on once more.
local function putBack(ent, slot, was)
	local cur = ent:GetSubMaterial(slot) or ""
	if isOurs(cur) then cur = was or "" end
	ent:SetSubMaterial(slot, nil)
	if cur ~= "" and not isOurs(cur) then ent:SetSubMaterial(slot, cur) end
end

local function restoreBody(ent, st)
	for slot, entry in pairs(st.slots) do putBack(ent, slot, entry.restore) end
	st.slots = {}
	st.kf = nil
end

-- ---------------------------------------------------------------------------
-- Materials: keyframe switching + continuous strength / tint
-- ---------------------------------------------------------------------------

local function applyLook(ent, st, heat)
	local p = Burn.Progress(heat)
	st.p = p

	if p <= 0.002 then
		if next(st.slots) then restoreBody(ent, st) end
		return
	end

	-- which keyframe should be showing? (hysteresis so it never flickers between two)
	local kpos = p * (KEYFRAMES - 1)
	if st.kf == nil or math.abs(kpos - st.kf) >= SWITCH_AT then
		st.kf = math.Clamp(math.floor(kpos + 0.5), 0, KEYFRAMES - 1)
	end

	local anchors = Burn.GetAnchors()
	local tints = {
		skin  = sampleTint("skin", heat, anchors),
		cloth = sampleTint("cloth", heat, anchors),
	}
	local scale = cl_scale:GetFloat()
	local wr, wg, wb -- the wearer's colour, looked up once when a slot needs it

	local mats = ent:GetMaterials()
	if not mats then return end

	for i = 1, #mats do
		local kind = kindOf(mats[i])
		if kind then
			local slot = i - 1
			local cur = ent:GetSubMaterial(slot) or ""
			local ours = isOurs(cur)
			local entry = st.slots[slot]

			-- Fractured: equipment / armor hides slots with "NULL" (and some models use nodraw).
			-- Never re-texture a hidden slot, that would make the hidden part visible again.
			local lcur = string.lower(cur)
			if not ours and (lcur == "null" or string.find(lcur, "nodraw", 1, true) or string.find(lcur, "invisible", 1, true)) then
				st.slots[slot] = nil
				continue
			end

			if not ours or not entry or not entry.mat then
				-- first time, or the game re-set the sub-material (new outfit, respawn, ...)
				local restore = cur
				if ours then restore = (entry and entry.restore) or "" end
				local src = (restore ~= "" and restore) or mats[i]
				local mat, name, colored = getBurnMat(ent, slot, src)
				if mat then
					entry = { restore = restore, kind = kind, mat = mat, name = name, colored = colored }
					st.slots[slot] = entry
					if Burn.kept then
						Burn.kept[ent] = Burn.kept[ent] or {}
						Burn.kept[ent][slot] = restore
					end
					mat:SetFloat("$detailblendfactor", 1)
					ent:SetSubMaterial(slot, "!" .. name)
				else
					entry = nil
					st.slots[slot] = nil
				end
			end

			if entry then
				local mat = entry.mat
				if entry.scale ~= scale then
					mat:SetFloat("$detailscale", scale)
					entry.scale = scale
				end
				if entry.kf ~= st.kf then
					mat:SetTexture("$detail", OVERLAY[kind][st.kf])
					entry.kf = st.kf
				end
				local tint = tints[kind]
				if entry.colored then
					if not wr then wr, wg, wb = wearerColor(ent) end
					tint = Vector(tint.x * wr, tint.y * wg, tint.z * wb)
				end
				local old = entry.tint
				if not old or math.abs(old.x - tint.x) + math.abs(old.y - tint.y) + math.abs(old.z - tint.z) > 0.004 then
					mat:SetVector("$color2", tint)
					entry.tint = Vector(tint.x, tint.y, tint.z)
				end
			end
		end
	end
end

-- ---------------------------------------------------------------------------
-- Decals (added one by one as the heat rises)
-- ---------------------------------------------------------------------------

local DECAL_SETS = {
	scorch  = { "decals/hgburn/scorch1", "decals/hgburn/scorch2", "decals/hgburn/scorch3" },
	wound   = { "decals/hgburn/wound1", "decals/hgburn/wound2" },
	char    = { "decals/hgburn/char1", "decals/hgburn/char2" },
}

local DECAL_BONES = {
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot",
}

local decalMats = {}
local function getDecalMat(path)
	local m = decalMats[path]
	if m == nil then
		m = Material(path)
		if not m or m:IsError() then m = false end
		decalMats[path] = m
	end
	return m or nil
end

-- the kind of mark follows the burn: scorch marks early, blisters mid, char marks late
local function pickDecal(p)
	local wScorch = 1 - 0.65 * math.Clamp(p / 0.6, 0, 1)
	local wWound = math.Clamp((p - 0.12) / 0.3, 0, 1) * math.Clamp((0.85 - p) / 0.35, 0.1, 1)
	local wChar = math.Clamp((p - 0.55) / 0.4, 0, 1)
	local r = math.Rand(0, wScorch + wWound + wChar)

	local set, size
	if r < wScorch then
		set, size = "scorch", math.Rand(0.8, 1.6)
	elseif r < wScorch + wWound then
		set, size = "wound", math.Rand(0.7, 1.3)
	else
		set, size = "char", math.Rand(0.9, 1.6)
	end
	local list = DECAL_SETS[set]
	return getDecalMat(list[math.random(#list)]), size
end

local color_decal = Color(255, 255, 255, 235)

local function placeDecal(ent, p)
	local bone = ent:LookupBone(DECAL_BONES[math.random(#DECAL_BONES)])
	if not bone then return false end
	local pos = ent:GetBonePosition(bone)
	if not pos then return false end

	local mat, size = pickDecal(p)
	if not mat then return false end

	local dir = VectorRand()
	dir:Normalize()
	local tr = util.TraceLine({
		start = pos + dir * 24,
		endpos = pos - dir * 4,
		mask = MASK_SHOT,
		ignoreworld = true,
		filter = function(e) return e == ent end,
	})
	if not tr.Hit or tr.Entity ~= ent then return false end

	util.DecalEx(mat, ent, tr.HitPos + tr.HitNormal, tr.HitNormal, color_decal, size, size)
	return true
end

local function decalTick(now)
	if not cl_decals:GetBool() then return end
	local max = cl_decal_max:GetInt()

	for ent, st in pairs(tracked) do
		if IsValid(ent) and not ent:IsDormant() then
			-- Fractured: the server bumps hg_burn_dw whenever it wipes this body's decals
			-- (e.g. the bullet decal guard). Start counting again so the marks come back.
			local dw = ent:GetNW2Int("hg_burn_dw", 0)
			if st.dw ~= dw then
				if st.dw ~= nil then st.decals = 0 end
				st.dw = dw
			end

			-- number of marks follows the burn smoothly
			local dp = math.Clamp((st.p - 0.08) / 0.85, 0, 1)
			local want = math.floor(max * dp + 0.5)
			local behind = want - st.decals

			if behind > 0 then
				local n = 0
				if behind > 6 then
					n = 2                         -- catching up (body just came into view)
				elseif now >= st.nextDecal then
					n = 1
					st.nextDecal = now + math.Rand(0.25, 0.5)
				end
				for _ = 1, n do
					for _ = 1, 3 do               -- a few tries: the trace can miss
						if placeDecal(ent, st.p) then
							st.decals = st.decals + 1
							break
						end
					end
				end
			end
		end
	end
end

-- ---------------------------------------------------------------------------
-- Smoke wisps (fade in with how charred the body is)
-- ---------------------------------------------------------------------------

local SMOKE_MATS = {}
for i = 1, 16 do SMOKE_MATS[i] = string.format("particle/smokesprites_%04d", i) end

local SMOKE_BONES = {
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand",
}

local function emitWisp(ent, strength)
	local bone = ent:LookupBone(SMOKE_BONES[math.random(#SMOKE_BONES)])
	local pos = bone and ent:GetBonePosition(bone) or ent:WorldSpaceCenter()
	if not pos then return end
	pos = pos + VectorRand() * 3

	local em = ParticleEmitter(pos, false)
	if not em then return end

	local p = em:Add(SMOKE_MATS[math.random(#SMOKE_MATS)], pos)
	if p then
		p:SetVelocity(Vector(math.Rand(-6, 6), math.Rand(-6, 6), math.Rand(18, 34)))
		p:SetGravity(Vector(0, 0, 6))
		p:SetAirResistance(60)
		p:SetDieTime(math.Rand(1.6, 2.8))
		p:SetStartAlpha(Lerp(strength, 28, 100) * math.Rand(0.8, 1.15))
		p:SetEndAlpha(0)
		p:SetStartSize(math.Rand(1.5, 3))
		p:SetEndSize(math.Rand(10, 18))
		p:SetRoll(math.Rand(0, 360))
		p:SetRollDelta(math.Rand(-0.6, 0.6))
		local c = math.random(55, 95)
		p:SetColor(c, c, c)
		p:SetCollide(false)
	end
	em:Finish()
end

local function smokeTick(now)
	if not cl_smoke:GetBool() then return end

	local eye = EyePos()
	local maxDist2 = cl_smoke_dist:GetFloat() ^ 2
	local smokeTime = Burn.cv.smoketime:GetFloat()

	local cands = {}
	for ent, st in pairs(tracked) do
		if IsValid(ent) and st.p >= 0.5 and not ent:IsDormant() then
			local d2 = ent:GetPos():DistToSqr(eye)
			if d2 < maxDist2 then
				local active = ent:IsOnFire()
				if not active and st.p >= 0.9 then
					-- heavily charred: keeps smoking for a while after the flames are out (0 = forever)
					active = smokeTime <= 0 or (CurTime() - ent:GetNW2Float("hg_burn_last", -100000)) < smokeTime
				end
				if active then cands[#cands + 1] = { ent, st, d2 } end
			end
		end
	end

	table.sort(cands, function(a, b) return a[3] < b[3] end)

	for i = 1, math.min(#cands, cl_smoke_max:GetInt()) do
		local ent, st = cands[i][1], cands[i][2]
		if now >= st.nextSmoke then
			local sm = math.Clamp((st.p - 0.5) / 0.5, 0, 1)
			st.nextSmoke = now + Lerp(sm, 0.6, 0.14) * math.Rand(0.8, 1.25)
			emitWisp(ent, sm)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Main loops
-- ---------------------------------------------------------------------------

-- A new life (cl_burnmarks.lua gets the word from the server): the burns go at once
-- instead of easing away over the next seconds, along with any burnt material that
-- nobody is keeping track of any more.
local kept = setmetatable({}, { __mode = "k" }) -- [ent][slot] = what was there before it burnt
Burn.kept = kept
local stale = setmetatable({}, { __mode = "k" }) -- [ply] = heat of the last life, until it reads 0

function Burn.ResetBody(ply)
	local st = tracked[ply]
	if st then restoreBody(ply, st) end
	tracked[ply] = nil
	local was = kept[ply] or {}
	for slot = 0, #(ply:GetMaterials() or {}) - 1 do
		if was[slot] or isOurs(ply:GetSubMaterial(slot)) then putBack(ply, slot, was[slot]) end
	end
	local h = Burn.GetHeat(ply)
	-- (however long the word that it is 0 again takes to get here)
	stale[ply] = h > 0 and { h } or nil
end

-- finds burnt bodies (players + ragdolls) and starts tracking them
local function scan()
	if not Burn.cv.enabled:GetBool() then return end
	for _, ply in ipairs(player.GetAll()) do
		if not tracked[ply] then
			local h = Burn.GetHeat(ply)
			local old = stale[ply]
			if old then
				if h == old[1] then h = 0 else stale[ply] = nil end
			end
			if h > 0 then
				tracked[ply] = newState(h)
			else
				-- not burnt, and still wearing burnt skin or clothes: something put them back on
				for slot = 0, #(ply:GetMaterials() or {}) - 1 do
					if isOurs(ply:GetSubMaterial(slot)) then
						local was = kept[ply] and kept[ply][slot]
						ply:SetSubMaterial(slot, was and was ~= "" and not isOurs(was) and was or nil)
					end
				end
			end
		end
	end
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if not tracked[rag] then
			local h = Burn.GetHeat(rag)
			if h > 0 then tracked[rag] = newState(h) end
		end
	end
end

local lastTick = RealTime()

local function update()
	local now = RealTime()
	local dt = math.Clamp(now - lastTick, 0.001, 0.25)
	lastTick = now

	local enabled = Burn.cv.enabled:GetBool()
	local visuals = cl_visuals:GetBool()
	local rate = cl_ease:GetFloat()

	for ent, st in pairs(tracked) do
		if not IsValid(ent) then
			tracked[ent] = nil
		else
			local target = enabled and Burn.GetHeat(ent) or 0

			-- ease the displayed heat toward the real one
			if ent:IsPlayer() and not ent:Alive() then
				st.shown = target -- dead players are not drawn; snap so a respawn starts clean
			else
				local diff = target - st.shown
				if math.abs(diff) < 0.02 then
					st.shown = target
				else
					st.shown = st.shown + diff * (1 - math.exp(-dt * rate))
				end
			end

			if st.shown <= 0 and target <= 0 then
				-- fully healed
				restoreBody(ent, st)
				if st.decals > 0 then ent:RemoveAllDecals() end
				tracked[ent] = nil
			elseif visuals then
				applyLook(ent, st, st.shown)
			elseif next(st.slots) then
				restoreBody(ent, st)
			end
		end
	end

	decalTick(now)
	smokeTick(now)
end

timer.Create("hg_burn_scan", 0.25, 0, scan)
timer.Create("hg_burn_update", 0.04, 0, update)

hook.Add("EntityRemoved", "hg_burn_forget", function(ent, fullUpdate)
	if fullUpdate then return end -- still there, and still wearing it
	tracked[ent] = nil
end)
