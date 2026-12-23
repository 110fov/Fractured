-- Animated black/white weapon inspect overlay.
-- The gun flashes white / black, then everything comes out of it at once:
-- the name (with a row of facts under it), the description and a label on
-- every attachment. It all holds for a few seconds and fades out together.
-- Lines start on the moving gun; the boxes stay where they first opened.

local ANIM_SPEED = 2.5
local OUT_FADE = 0.4 * ANIM_SPEED
local NAME_DELAY = 0.04 * ANIM_SPEED
local DESC_DELAY = 0.16 * ANIM_SPEED
local LINE_DELAY = 0.1 * ANIM_SPEED
local ATT_DELAY = 0.22 * ANIM_SPEED
local NAME_DUR = 0.34 * ANIM_SPEED
local NAME_TEXT_DUR = 0.3 * ANIM_SPEED
local DESC_DUR = 0.4 * ANIM_SPEED
local LINE_DUR = 0.22 * ANIM_SPEED
local ATT_STEP = 0.06 * ANIM_SPEED
local ATT_BOX_DUR = 0.3 * ANIM_SPEED
local ATT_LINE_DUR = 0.22 * ANIM_SPEED
local ATT_TEXT_DUR = 0.24 * ANIM_SPEED
local MAIN_HOLD = 6.0
local TOTAL = MAIN_HOLD + OUT_FADE
local FLASH_TIME = 0.8 -- white / black / white / black

hg.InspectedWeapons = hg.InspectedWeapons or {}

local function U(n) return math.floor(n * ScrH() / 1080) end

local function InsFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracIns_Name", 44, 500)
	mk("FracIns_Tag", 16, 400)
	mk("FracIns_Body", 20, 400)
	mk("FracIns_Small", 18, 400)
	mk("FracIns_Tiny", 13, 400)
end
InsFonts()
hook.Add("OnScreenSizeChanged", "FracIns_Fonts", InsFonts)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end

-- string.upper only knows ASCII; this also does Cyrillic (Russian setting)
local function Upper(s)
	s = string.upper(s or "")
	if not string.find(s, "[\208\209]") then return s end
	local out = {}
	for _, c in utf8.codes(s) do
		if c >= 0x430 and c <= 0x44F then c = c - 0x20 elseif c == 0x451 then c = 0x401 end
		out[#out + 1] = utf8.char(c)
	end
	return table.concat(out)
end

local state = {
	weapon = nil,
	start = 0,
	token = 0,
	earlyFadeStart = nil,
	boxAnchor = nil,
}

local function HasInspectAnim(wep)
	for _, key in ipairs({ "InspectAnimWepAng", "InspectAnimLH", "InspectAnimRH", "InspectAnimLHAng", "InspectAnimRHAng" }) do
		local list = wep[key]
		if istable(list) and #list > 1 then return true end
	end
	return false
end

local function WeaponName(wep)
	local class = wep:GetClass()
	local phrase = language.GetPhrase(class)
	if phrase ~= class then return phrase end
	return wep.PrintName or wep:GetPrintName() or class
end

local function EaseOut(t)
	t = math.Clamp(t, 0, 1)
	return 1 - (1 - t) ^ 3
end

-- the first part of a string, counted in letters (safe for Cyrillic)
local function ULen(s) return utf8.len(s) or #s end
local function USub(s, n)
	if n <= 0 then return "" end
	local len = utf8.len(s)
	if not len then return string.sub(s, 1, n) end
	if n >= len then return s end
	-- GMod's utf8.offset(s, n) is the start of the letter after the first n
	-- (n + 1 ran off the end one letter before the last and errored)
	local stop = utf8.offset(s, n)
	return stop and string.sub(s, 1, stop - 1) or s
end

local function Reveal(p, text)
	if p <= 0 then return "" end
	return USub(text, math.max(1, math.floor(ULen(text) * math.Clamp(p, 0, 1))))
end

local function Wrap(text, font, maxWidth)
	local lines = {}
	local line = ""

	surface.SetFont(font)
	for _, word in ipairs(string.Explode(" ", string.gsub(text or "", "\n", " "))) do
		local test = line == "" and word or (line .. " " .. word)
		if surface.GetTextSize(test) > maxWidth and line ~= "" then
			lines[#lines + 1] = line
			line = word
		else
			line = test
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local function DrawTextLine(text, font, x, y, alpha, align, col)
	draw.SimpleText(text, font, x + 1, y + 1, Color(0, 0, 0, alpha * 0.8), align or TEXT_ALIGN_LEFT)
	col = col or 255
	draw.SimpleText(text, font, x, y, Color(col, col, col, alpha), align or TEXT_ALIGN_LEFT)
end

-- the Fractured plate: a dark torn scrap (hg.Kit.Plate)
local function DrawBox(x, y, w, h, alpha, barRight)
	hg.Kit.Plate(x, y, w, h, alpha, math.floor(w) % 7)
end
local function Dot(x, y, alpha, t)
	local K = hg.Kit
	local k = (t or 0) % 1
	K.Glow(x, y, U(12), U(12), 0, 0, 0, alpha * 0.6)
	-- a drop of ink that spreads out from the point
	K.Glow(x, y, U(6) + U(12) * k, U(6) + U(12) * k, 236, 228, 212, alpha * 0.5 * (1 - k))
	K.Disc(x, y, math.max(2, U(3)), 236, 230, 218, alpha)
end
-- A lead line from the gun to a plate: it leaves the gun at an angle, bends
-- once and runs flat into the plate (elbowX/elbowY: the bend). It draws
-- itself out along that path, and a small light keeps running down it from
-- the gun to the plate.
local function DrawAnimatedLine(x1, y1, x2, y2, p, alpha, seed)
	if p <= 0 then return end
	p = math.Clamp(p, 0, 1)
	-- the bend: flat for the last stretch into the plate
	local run = math.min(math.abs(x2 - x1) * 0.45, U(70))
	local bx = x2 + (x1 < x2 and -run or run)
	local by = y2
	local l1 = math.sqrt((bx - x1) ^ 2 + (by - y1) ^ 2)
	local l2 = math.abs(x2 - bx)
	local total = math.max(l1 + l2, 1)
	local function At(d)
		if d <= l1 then
			local f = l1 > 0 and d / l1 or 1
			return Lerp(f, x1, bx), Lerp(f, y1, by)
		end
		local f = l2 > 0 and (d - l1) / l2 or 1
		return Lerp(f, bx, x2), by
	end
	local reach = total * p
	local ex, ey = At(reach)
	local K = hg.Kit
	local tk = math.max(1.2, U(1.7))
	local function Seg(ax, ay, cx, cy)
		K.Line(ax + 1, ay + 2, cx + 1, cy + 2, tk, 0, 0, 0, alpha * 0.55)
		K.Line(ax, ay, cx, cy, tk, 232, 226, 214, alpha)
	end
	if reach <= l1 then
		Seg(x1, y1, ex, ey)
	else
		Seg(x1, y1, bx, by)
		Seg(bx, by, ex, ey)
	end
	-- the growing tip glows while it's still drawing out
	if p < 1 then K.Glow(ex, ey, U(9), U(9), 255, 244, 224, alpha * 0.8) end
	draw.NoTexture()
	-- a light running down the line, once it's all there
	if p >= 1 then
		local k = (RealTime() * 0.6 + (seed or 0)) % 1
		local len = U(26)
		local d0 = (total + len) * k - len
		local steps = 6
		for i = 0, steps - 1 do
			local da, db = d0 + len * i / steps, d0 + len * (i + 1) / steps
			if db > 0 and da < total then
				local ax, ay = At(math.Clamp(da, 0, total))
				local bx2, by2 = At(math.Clamp(db, 0, total))
				surface.SetDrawColor(255, 255, 255, alpha * 0.9 * math.sin((i + 0.5) / steps * math.pi))
				surface.DrawLine(ax, ay - 1, bx2, by2 - 1)
				surface.DrawLine(ax, ay, bx2, by2)
			end
		end
	end
end

-- critically damped spring towards (tx, ty): it trails smoothly behind a
-- moving target and settles without wobble, whatever the frame rate
local function SpringTo(store, key, tx, ty, freq)
	local s = store[key]
	if not s then
		s = { x = tx, y = ty, vx = 0, vy = 0 }
		store[key] = s
		return tx, ty
	end
	local dt = math.min(FrameTime(), 0.05)
	local w = freq * 2 * math.pi
	local e = math.exp(-w * dt)
	local x, v = s.x - tx, s.vx
	s.x, s.vx = tx + (x + (v + x * w) * dt) * e, (v - (v + x * w) * w * dt) * e
	local y, vy = s.y - ty, s.vy
	s.y, s.vy = ty + (y + (vy + y * w) * dt) * e, (vy - (vy + y * w) * w * dt) * e
	return s.x, s.y
end

-- the same lines and plates for other readouts (Evaluate, homigrad/cl_evaluate.lua)
hg.InspectUI = {
	U = U, T = T, Upper = Upper, EaseOut = EaseOut, Reveal = Reveal,
	Text = DrawTextLine, Box = DrawBox, Dot = Dot, Line = DrawAnimatedLine, Spring = SpringTo,
}

local function ScreenOf(pos)
	if not pos then return end
	local scr = pos:ToScreen()
	if scr and (scr.visible ~= false) and scr.x > -64 and scr.x < ScrW() + 64
		and scr.y > -64 and scr.y < ScrH() + 64 then
		return scr
	end
end

-- A melee weapon is swung about while you look at it: the two ends of the lines glide after
-- it, the upper one always belongs to the title, and they never leave the screen or get
-- under the plates. Out of sight for a moment (or put away): they stay where they were.
local function MeleeAnchor(now, right)
	local e = state.ends
	if now then
		if not e then e = {} state.ends = e end
		local a, b = now.top, now.bottom
		if e.swap then a, b = b, a end
		-- (not back and forth while it lies level)
		if a.y > b.y + U(26) then
			e.swap = not e.swap
			a, b = b, a
		end
		e.ax, e.ay, e.bx, e.by = a.x, a.y, b.x, b.y
	end
	if not e then return end
	local m = U(24)
	local ax, ay = SpringTo(e, "a", math.Clamp(e.ax, m, right), math.Clamp(e.ay, m, ScrH() - m), 3)
	local bx, by = SpringTo(e, "b", math.Clamp(e.bx, m, right), math.Clamp(e.by, m, ScrH() - m), 3)
	return { x = (ax + bx) * 0.5, y = (ay + by) * 0.5, top = { x = ax, y = ay }, bottom = { x = bx, y = by } }
end

local function PackAnchor(scr, topScr, bottomScr)
	return {
		x = scr.x,
		y = scr.y,
		top = topScr or { x = scr.x, y = scr.y - 10 },
		bottom = bottomScr or { x = scr.x, y = scr.y + 10 },
	}
end

-- a point on a melee weapon, `k` of the way to its end; where that is out of sight (a very
-- long blade), as far up it as can be seen
local function MeleePoint(wep, k)
	while k > 0 do
		local scr = ScreenOf(hg.MeleeInspect.Middle(wep, k))
		if scr and scr.y > 8 and scr.y < ScrH() - 8 and scr.x > 8 and scr.x < ScrW() - 8 then return scr end
		k = k - 0.02
	end
end

local function WeaponAnchor(wep)
	-- a melee weapon: one line from its head, one from just above the hand
	if wep.ismelee2 and hg.MeleeInspect and hg.MeleeInspect.Middle(wep, 0) then
		local mid = MeleePoint(wep, 0.5) or ScreenOf(hg.MeleeInspect.Middle(wep, 0))
		local seen = mid and PackAnchor(mid, MeleePoint(wep, 0.78) or mid, MeleePoint(wep, 0.22) or mid) or nil
		local held = MeleeAnchor(seen, ScrW() * 0.68 - U(70))
		if held then return held end
	elseif wep.ismelee2 and state.ends then
		return MeleeAnchor(nil, ScrW() * 0.68 - U(70))
	end
	local wm = wep.GetWM and wep:GetWM()
	if IsValid(wm) then
		-- Two real points inside the gun's local bounding box. They are part of
		-- the weapon model, so the lines stay physically attached instead of
		-- starting at a screen-space offset.
		local mins, maxs = wm:OBBMins(), wm:OBBMaxs()
		local mid = (mins + maxs) * 0.5
		local halfSpan = (maxs.z - mins.z) * 0.22

		local topPos = wm:LocalToWorld(Vector(mid.x, mid.y, mid.z + halfSpan))
		local bottomPos = wm:LocalToWorld(Vector(mid.x, mid.y, mid.z - halfSpan))
		local topScr = ScreenOf(topPos)
		local bottomScr = ScreenOf(bottomPos)
		local scr = ScreenOf(wm:LocalToWorld(mid))

		if scr or topScr or bottomScr then
			return PackAnchor(scr or topScr or bottomScr, topScr, bottomScr)
		end

		local handPos
		local bone = wm:LookupBone("ValveBiped.Bip01_R_Hand") or wm:LookupBone("Weapon") or 0
		local mat = wm:GetBoneMatrix(bone)
		if mat then handPos = mat:GetTranslation() end

		local muzzlePos
		if wep.GetMuzzleAtt then
			local att = wep:GetMuzzleAtt(wm, true)
			muzzlePos = att and att.Pos or nil
		end

		local pos
		if handPos and muzzlePos then
			pos = (handPos + muzzlePos) * 0.5
		elseif muzzlePos then
			pos = muzzlePos
		elseif handPos then
			pos = handPos
		else
			pos = wm:GetRenderOrigin() or wm:GetPos()
		end

		scr = ScreenOf(pos)
		if scr then return PackAnchor(scr) end

		scr = ScreenOf(wm:GetRenderOrigin())
		if scr then return PackAnchor(scr) end
	end

	local character = hg.GetCurrentCharacter and hg.GetCurrentCharacter(LocalPlayer())
	if IsValid(character) then
		local hand = character:LookupBone("ValveBiped.Bip01_R_Hand")
		local mat = hand and character:GetBoneMatrix(hand)
		local scr = mat and ScreenOf(mat:GetTranslation())
		if scr then return PackAnchor(scr) end
	end

	local scr = ScreenOf(wep:GetPos())
	if scr then return PackAnchor(scr) end

	return PackAnchor({ x = ScrW() * 0.62, y = ScrH() * 0.62 })
end

---------------------------------------------------------------------------
-- the white / black flash when an inspect starts (only on this client).
-- Called right after a model is drawn: the gun (sh_worldmodel.lua) and its
-- attachments and mounts (sh_attachment.lua).
---------------------------------------------------------------------------
local matFlash = "models/debug/debugwhite"
function hg.InspectFlashOverlay(wep, model)
	local s = wep.hgInspectFlashStart
	if not s or not IsValid(model) then return end
	local t = CurTime() - s
	if t < 0 or t >= FLASH_TIME then return end

	local seg = FLASH_TIME / 4
	local idx = math.floor(t / seg)
	local pulse = math.sin((t - idx * seg) / seg * math.pi)
	if pulse <= 0.02 then return end
	local c = (idx % 2 == 0) and 1 or 0 -- white, black, white, black
	local strength = pulse * (1 - 0.35 * t / FLASH_TIME)

	local oldMat = model:GetMaterial()
	local r, g, b = render.GetColorModulation()
	model:SetMaterial(matFlash)
	render.SetColorModulation(c, c, c)
	render.SuppressEngineLighting(true)
	render.SetBlend(math.Clamp(strength, 0, 1) * 0.92)
	render.OverrideDepthEnable(true, false)
	model:DrawModel()
	render.OverrideDepthEnable(false)
	render.SetBlend(1)
	render.SuppressEngineLighting(false)
	render.SetColorModulation(r, g, b)
	model:SetMaterial(oldMat or "")
end

local function ClearWhite(wep)
	if IsValid(wep) then
		wep.hgInspectWhiteStart = nil
		wep.hgInspectWhiteEnd = nil
	end
end

local function ResetInspect()
	if IsValid(state.weapon) then
		ClearWhite(state.weapon)
		state.weapon.hgInspectFlashStart = nil
		state.weapon.hudinspect = 0
		-- a melee weapon puts itself away (homigrad/cl_melee_inspect.lua)
		if not state.weapon.ismelee2 then state.weapon.inspect = nil end
	end
	state.weapon = nil
	state.token = 0
	state.earlyFadeStart = nil
	state.boxAnchor = nil
	state.springs = nil
	state.ends = nil
	state.attSprings = nil
end

local function GetInspectState(wep, now)
	if not IsValid(wep) then return end

	local token = wep.hudinspect or 0
	if token > now and (state.weapon ~= wep or state.token ~= token) then
		if state.weapon and state.weapon ~= wep then ClearWhite(state.weapon) end
		state.weapon = wep
		state.start = now
		state.token = token
		state.earlyFadeStart = nil
		state.boxAnchor = nil
		state.springs = nil
		state.ends = nil
		state.attSprings = nil
		state.nameStr = Upper(T(WeaponName(wep)))
		state.nameSc = hg.FracScramble and hg.FracScramble(state.nameStr) or nil
		if state.nameSc then hg.FracScrambleStart(state.nameSc, NAME_DELAY, NAME_TEXT_DUR * 1.6) end
		state.desc = T((string.gsub(wep.Instructions or wep.Description or "", "<[^>]*>", "")))
		state.facts = hg.WeaponFacts and hg.WeaponFacts(wep:GetClass()) or {}

		-- Weapons without an authored clip still get the flat name/description
		-- inspect, but no attachment labels.
		local animated = HasInspectAnim(wep)
		wep.hgInspectNoAttachments = not animated
		hg.InspectedWeapons[wep:GetClass()] = true
		state.newDiscovery = hg.IsDiscovered and not hg.IsDiscovered(wep) or false
		if hg.ReportDiscovery then hg.ReportDiscovery(wep) end

		-- the gun flashes white / black the moment the inspect starts
		wep.hgInspectFlashStart = now
		surface.PlaySound("shitty/tap-resonant.wav")

		if animated then
			-- the attachments glow white while their labels are up
			wep.hgInspectWhiteStart = now + ATT_DELAY + ATT_STEP
			wep.hgInspectWhiteEnd = now + TOTAL
		else
			wep.hgInspectWhiteStart = nil
			wep.hgInspectWhiteEnd = nil
		end
	end

	if state.weapon ~= wep then
		ResetInspect()
		return
	end

	local elapsed = now - state.start
	if elapsed > TOTAL then
		ResetInspect()
		return
	end

	-- Reloading / attacking early cancels the local inspect: fade it all out.
	local naturalEnd = elapsed >= MAIN_HOLD - 0.2
	local inspectRunning = (wep.inspect or 0) > now
	if not naturalEnd and not inspectRunning and not state.earlyFadeStart then
		state.earlyFadeStart = now
		if IsValid(wep) then
			wep.hgInspectWhiteEnd = math.min(wep.hgInspectWhiteEnd or (now + OUT_FADE), now + OUT_FADE)
		end
	end

	return state.start, elapsed
end

local function OverlapArea(ax, ay, aw, ah, bx, by, bw, bh)
	local ox = math.max(0, math.min(ax + aw, bx + bw) - math.max(ax, bx))
	local oy = math.max(0, math.min(ay + ah, by + bh) - math.max(ay, by))
	return ox * oy
end

-- readable names for the attachment slots (hg.attachments.<slot>)
local SLOT_NAMES = {
	sight = "Sight", mount = "Mount", barrel = "Barrel", grip = "Grip",
	underbarrel = "Underbarrel", magwell = "Magazine", agsmag = "Magazine",
}

-- Where an attachment really is. A model's own position is often well away from
-- what you see (and its bounding box can be far bigger), so this takes the
-- middle of the actual mesh, once per model, relative to the bone it hangs on.
local meshCenters = {} -- [model path] = { bone, pos } or false
local function MeshCenter(mdl)
	local cached = meshCenters[mdl]
	if cached ~= nil then return cached end
	meshCenters[mdl] = false

	local meshes, binds = util.GetModelMeshes(mdl)
	if not meshes or not binds then return false end

	-- box around the vertices of each bone; the bone with the most wins
	local bones, best = {}, nil
	for _, part in ipairs(meshes) do
		for _, v in ipairs(part.verticies or part.triangles or {}) do
			local w = v.weights and v.weights[1]
			local id = w and w.bone or 0
			local b = bones[id]
			if not b then
				b = { bone = id, n = 0, mins = Vector(math.huge, math.huge, math.huge), maxs = Vector(-math.huge, -math.huge, -math.huge) }
				bones[id] = b
			end
			b.n = b.n + 1
			local pos, mins, maxs = v.pos, b.mins, b.maxs
			mins.x, mins.y, mins.z = math.min(mins.x, pos.x), math.min(mins.y, pos.y), math.min(mins.z, pos.z)
			maxs.x, maxs.y, maxs.z = math.max(maxs.x, pos.x), math.max(maxs.y, pos.y), math.max(maxs.z, pos.z)
			if not best or b.n > best.n then best = b end
		end
	end
	local bind = best and binds[best.bone]
	if not bind or not bind.matrix then return false end

	cached = { bone = best.bone, pos = bind.matrix * ((best.mins + best.maxs) * 0.5) }
	meshCenters[mdl] = cached
	return cached
end

local function AttachmentCenter(model)
	local c = MeshCenter(model:GetModel() or "")
	local mat = c and model:GetBoneMatrix(c.bone)
	if mat then return mat * c.pos end
	return model:LocalToWorld(model:OBBCenter())
end

-- placed: rects already on screen (the name and description) to keep clear of
local function DrawAttachmentLabels(wep, elapsed, fade, placed)
	local atts = wep.attachments
	if not atts or elapsed <= 0 then return end

	-- Gather first: the placement of one label depends on the others.
	local entries = {}
	local index = 0
	for plc, att in SortedPairs(atts) do
		index = index + 1
		local id = att[1]
		local model = id and wep.modelAtt and wep.modelAtt[plc]
		if IsValid(model) then
			local scr = ScreenOf(AttachmentCenter(model))
			if scr then
				entries[#entries + 1] = {
					index = index,
					x = scr.x,
					y = scr.y,
					slot = Upper(T(SLOT_NAMES[plc] or tostring(plc))),
					name = T((hg.attachmentslaunguage and hg.attachmentslaunguage[id])
						or language.GetPhrase(id) or id),
				}
			end
		end
	end

	for _, e in ipairs(entries) do
		local t = elapsed - ATT_DELAY - e.index * ATT_STEP
		if t > 0 then
			surface.SetFont("FracIns_Small")
			local tw, th = surface.GetTextSize(e.name)
			surface.SetFont("FracIns_Tiny")
			local sw2, sh2 = surface.GetTextSize(e.slot)
			local bw, bh = math.max(tw, sw2) + U(22), th + sh2 + U(10)
			local pad = U(60) -- the point is on the part itself: keep the plate off it

			local candidates = {
				{ x = e.x - bw / 2, y = e.y - bh - pad }, -- up
				{ x = e.x - bw / 2, y = e.y + pad }, -- down
				{ x = e.x + pad, y = e.y - bh / 2 }, -- right
				{ x = e.x - bw - pad, y = e.y - bh / 2 }, -- left
			}

			-- Prefer the roomier side for this attachment, then the others.
			local order = e.x < ScrW() * 0.5 and { 4, 1, 2, 3 } or { 3, 1, 2, 4 }
			if e.y < ScrH() * 0.35 then order = { 1, 2, 3, 4 }
			elseif e.y > ScrH() * 0.65 then order = { 2, 1, 3, 4 } end

			local best, bestScore
			for rank, idx in ipairs(order) do
				local c = candidates[idx]
				c.x = math.Clamp(c.x, 8, ScrW() - bw - 8)
				c.y = math.Clamp(c.y, 8, ScrH() - bh - 8)

				local score = rank
				for _, r in ipairs(placed) do
					score = score + OverlapArea(c.x, c.y, bw, bh, r.x, r.y, r.w, r.h) * 20
				end

				if not bestScore or score < bestScore then
					best = c
					bestScore = score
				end
			end

			if best then
				-- the plate glides out of the attachment and then follows it on
				-- a spring (also smooths it over when it switches sides)
				local springs = state.attSprings
				if not springs then springs = {} state.attSprings = springs end
				local key = e.index
				if not springs[key] then springs[key] = { x = e.x - bw / 2, y = e.y - bh / 2, vx = 0, vy = 0 } end
				local sx, sy = SpringTo(springs, key, best.x, best.y, 1.8)
				local rt = RealTime()
				best = {
					x = math.floor(sx + math.cos(rt * 1.1 + e.index) * U(2)),
					y = math.floor(sy + math.sin(rt * 1.3 + e.index * 1.7) * U(2)),
				}

				local p = EaseOut(t / ATT_BOX_DUR)
				local a = 255 * p * fade
				local lx = math.Clamp(e.x, best.x, best.x + bw)
				local ly = math.Clamp(e.y, best.y, best.y + bh)

				Dot(e.x, e.y, a, rt * 0.8 + e.index * 0.3)
				DrawAnimatedLine(e.x, e.y, lx, ly, EaseOut(t / ATT_LINE_DUR), a, e.index * 0.37)
				-- the plate opens out of where the line meets it
				local bh2 = bh * (0.35 + 0.65 * p)
				local by2 = best.y + (bh - bh2) * (ly > best.y + bh / 2 and 1 or 0)
				DrawBox(best.x, by2, bw, bh2, 235 * p * fade, lx >= best.x + bw - 1)
				if p > 0.6 then
					local ta = a * math.Clamp((p - 0.6) / 0.4, 0, 1)
					draw.SimpleText(e.slot, "FracIns_Tiny", best.x + U(11), best.y + U(4), Color(130, 130, 130, ta), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
					DrawTextLine(Reveal(t / ATT_TEXT_DUR, e.name), "FracIns_Small", best.x + U(11), best.y + U(4) + sh2, ta)
				end

				placed[#placed + 1] = { x = best.x, y = best.y, w = bw, h = bh }
			end
		end
	end
end

hook.Add("HUDPaint", "hg_weapon_inspect_hud", function()
	local ply = LocalPlayer()
	if not IsValid(ply) or not ply:Alive() then
		ResetInspect()
		return
	end

	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then
		ResetInspect()
		return
	end

	local now = CurTime()
	local start, elapsed = GetInspectState(wep, now)
	if not start then return end

	-- R starts the fade-out early.
	if input.IsKeyDown(KEY_R) and not state.earlyFadeStart then
		state.earlyFadeStart = now
		wep.hgInspectWhiteEnd = math.min(wep.hgInspectWhiteEnd or (now + OUT_FADE), now + OUT_FADE)
	end

	local earlyFade = 1
	if state.earlyFadeStart then
		earlyFade = 1 - math.Clamp((now - state.earlyFadeStart) / OUT_FADE, 0, 1)
		if earlyFade <= 0 then
			ResetInspect()
			return
		end
	end

	local anchor = WeaponAnchor(wep)
	if not state.boxAnchor then state.boxAnchor = { x = anchor.x, y = anchor.y } end
	local boxAnchor = state.boxAnchor
	local nameStr = state.nameStr or ""
	local desc = state.desc or ""
	local facts = state.facts or {}

	local fade = 1
	if elapsed > MAIN_HOLD then
		fade = 1 - math.Clamp((elapsed - MAIN_HOLD) / OUT_FADE, 0, 1)
	end
	fade = fade * earlyFade
	if fade <= 0 then return end
	local out = 255 * fade

	local nameP = EaseOut((elapsed - NAME_DELAY) / NAME_DUR)
	local descP = EaseOut((elapsed - DESC_DELAY) / DESC_DUR)

	local displayName = state.nameSc and hg.FracScrambleText(state.nameSc) or Reveal((elapsed - NAME_DELAY) / NAME_TEXT_DUR, nameStr)
	local tag = Upper(T(state.newDiscovery and "New discovery" or "Inspecting"))

	surface.SetFont("FracIns_Name")
	local nameW, nameH = surface.GetTextSize(nameStr)

	-- facts row: "CALIBRE 7.62x39   MAGAZINE 30   WEIGHT 3.2 kg"
	local factsH = #facts > 0 and U(22) or 0
	surface.SetFont("FracIns_Tiny")
	local factsW = 0
	for _, f in ipairs(facts) do
		f.lw = f.lw or surface.GetTextSize(Upper(f[1]))
	end
	surface.SetFont("FracIns_Small")
	for _, f in ipairs(facts) do
		f.vw = f.vw or surface.GetTextSize(f[2])
		factsW = factsW + f.lw + U(6) + f.vw + U(20)
	end

	local descW = math.floor(ScrH() * 0.36)
	local descLines = Wrap(desc, "FracIns_Body", descW - U(32))
	local lineH = math.floor(ScrH() * 0.024)

	local nameBoxW = math.max(ScrH() * 0.2, nameW + U(40), factsW + U(14))
	local nameBoxH = nameH + math.floor(ScrH() * 0.03)
	local descBoxW = descW
	local descHeadH = U(22)
	local descBoxH = U(14) + descHeadH + math.max(#descLines, 1) * lineH + U(8)

	-- The boxes travel with the gun: each one is on a soft spring towards
	-- its spot beside where the gun is now, so it trails a little behind as
	-- the gun moves and glides to a stop. How far they follow is capped
	-- around where the gun was when inspect started, so they can't drift
	-- into the body. On open they glide out from the gun itself.
	local lim = U(140)
	local fx = math.Clamp(anchor.x, boxAnchor.x - lim, boxAnchor.x + lim)
	local fy = math.Clamp(anchor.y, boxAnchor.y - lim, boxAnchor.y + lim)
	local springs = state.springs
	if not springs then
		springs = {}
		state.springs = springs
		-- start them at the gun, so they fly out of it
		springs.name = { x = anchor.top.x, y = anchor.top.y - nameBoxH, vx = 0, vy = 0 }
		springs.desc = { x = anchor.bottom.x - descBoxW, y = anchor.bottom.y, vx = 0, vy = 0 }
	end
	local rt0 = RealTime()
	local nameTX = math.Clamp(fx + U(70), 20, ScrW() - nameBoxW - 20)
	local nameTY = math.Clamp(fy - U(150) - nameBoxH, 20, ScrH() - nameBoxH - factsH - 20)
	local descTX = math.Clamp(fx - U(70) - descBoxW, 20, ScrW() - descBoxW - 20)
	local descTY = math.Clamp(fy + U(110), 20, ScrH() - descBoxH - 20)
	-- a melee weapon is turned about in front of you: both keep to the right of it
	local aside = wep.ismelee2
	if aside then
		local wide = math.max(nameBoxW, descBoxW)
		nameTX = math.Clamp(ScrW() * 0.68 + (fx - ScrW() * 0.5) * 0.12, 20, ScrW() - wide - 20)
		nameTY = math.Clamp(ScrH() * 0.3 + (fy - ScrH() * 0.6) * 0.12, 20, ScrH() - 20)
		descTX, descTY = nameTX, nameTY + nameBoxH + factsH + U(26)
	end
	local nameX, nameY = SpringTo(springs, "name", nameTX, nameTY, 1.5)
	local descX, descY = SpringTo(springs, "desc", descTX, descTY, 1.3)
	-- a slow float, out of step with each other, so they never sit dead still
	nameY = math.floor(nameY + math.sin(rt0 * 1.2) * U(3))
	nameX = math.floor(nameX + math.cos(rt0 * 0.9) * U(2))
	descY = math.floor(descY + math.sin(rt0 * 1.0 + 2) * U(3))
	descX = math.floor(descX + math.cos(rt0 * 0.8 + 1) * U(2))

	local nameEndX, nameEndY = nameX, nameY + nameBoxH - 1
	local descEndX, descEndY = aside and descX or descX + descBoxW, descY + descBoxH / 2

	-- Lines start exactly at two points on the weapon model.
	local lineP1 = EaseOut((elapsed - LINE_DELAY) / LINE_DUR)
	local lineP2 = EaseOut((elapsed - LINE_DELAY - ATT_STEP) / LINE_DUR)
	local rt = RealTime()
	if lineP1 > 0 then Dot(anchor.top.x, anchor.top.y, out * lineP1, rt * 0.8) end
	if lineP2 > 0 then Dot(anchor.bottom.x, anchor.bottom.y, out * lineP2, rt * 0.8 + 0.5) end
	DrawAnimatedLine(anchor.top.x, anchor.top.y, nameEndX, nameEndY, lineP1, out, 0)
	DrawAnimatedLine(anchor.bottom.x, anchor.bottom.y, descEndX, descEndY, lineP2, out, 0.5)

	-- name: no box, just the title over a line that runs on from the lead line
	local nameAlpha = 255 * nameP * fade
	if nameAlpha > 0 then
		local tx = nameX + U(14)
		local tagV = state.newDiscovery and 255 or 160
		local pulse = state.newDiscovery and (0.65 + 0.35 * math.sin(rt * 6)) or 1
		draw.SimpleText(tag, "FracIns_Tag", tx + 1, nameY + 1, Color(0, 0, 0, nameAlpha * 0.7), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(tag, "FracIns_Tag", tx, nameY, Color(tagV, tagV, tagV, nameAlpha * pulse), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		DrawTextLine(displayName, "FracIns_Name", tx, nameY + math.floor(ScrH() * 0.016), nameAlpha)

		-- the underline, with a small tick where the lead line meets it
		surface.SetDrawColor(255, 255, 255, nameAlpha * 0.9)
		surface.DrawRect(nameX, nameEndY, nameBoxW * nameP, 1)
		surface.SetDrawColor(255, 255, 255, nameAlpha * 0.35)
		surface.DrawRect(nameX, nameEndY + 1, nameBoxW * nameP, 1)
		surface.SetDrawColor(255, 255, 255, nameAlpha)
		surface.DrawRect(nameX + nameBoxW * nameP - 1, nameEndY - U(3), 1, U(7))

		-- a thin bar under it that runs down while the inspect holds
		local life = 1 - math.Clamp(elapsed / MAIN_HOLD, 0, 1)
		surface.SetDrawColor(255, 255, 255, nameAlpha * 0.25)
		surface.DrawRect(nameX, nameEndY + U(4), nameBoxW * nameP * life, 1)

		-- the facts, one after another
		local fx, fy = tx, nameEndY + U(9)
		for i, f in ipairs(facts) do
			local ka = math.Clamp((elapsed - NAME_DELAY - NAME_DUR * 0.5 - i * 0.12) / 0.3, 0, 1) * nameAlpha
			if ka > 0 then
				draw.SimpleText(Upper(f[1]), "FracIns_Tiny", fx, fy + U(3), Color(130, 130, 130, ka), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				DrawTextLine(f[2], "FracIns_Small", fx + f.lw + U(6), fy, ka, nil, 225)
			end
			fx = fx + f.lw + U(6) + f.vw + U(20)
		end
	end

	-- description plate
	local descAlpha = 255 * descP * fade
	if descAlpha > 0 then
		local h = descBoxH * (0.55 + 0.45 * descP)
		local y = descY + (descBoxH - h) / 2
		DrawBox(descX, y, descBoxW, h, 235 * descP * fade, not aside)

		if descP > 0.4 then
			local ha = descAlpha * math.Clamp((descP - 0.4) / 0.6, 0, 1)
			draw.SimpleText(Upper(T("Notes")), "FracIns_Tiny", descX + U(16), descY + U(10), Color(130, 130, 130, ha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			surface.SetDrawColor(255, 255, 255, ha * 0.1)
			surface.DrawRect(descX + U(16), descY + U(10) + descHeadH - U(4), descBoxW - U(32), 1)

			local total = 0
			for _, line in ipairs(descLines) do total = total + ULen(line) end
			local reveal = math.floor(total * math.Clamp((elapsed - DESC_DELAY) / (DESC_DUR * 1.4), 0, 1))
			local shown = 0
			for i, line in ipairs(descLines) do
				local len = ULen(line)
				local take = math.Clamp(reveal - shown, 0, len)
				if take > 0 then
					DrawTextLine(USub(line, take), "FracIns_Body",
						descX + U(16), descY + U(10) + descHeadH + (i - 1) * lineH, ha * 0.9, nil, 235)
				end
				shown = shown + len
			end
		end
	end

	-- attachment labels, at the same time as the rest, kept off the two plates
	if not wep.hgInspectNoAttachments then
		local placed = {
			{ x = nameX, y = nameY, w = nameBoxW, h = nameBoxH + factsH + U(10) },
			{ x = descX, y = descY, w = descBoxW, h = descBoxH },
		}
		DrawAttachmentLabels(wep, elapsed, fade, placed)
	end
end)
