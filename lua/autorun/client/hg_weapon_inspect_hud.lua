-- Animated black/white weapon inspect overlay.
-- Name + description hold for 5s, fade out, then the attachment labels show.
-- Everything is attached to the moving gun via its muzzle/hand position.

local ANIM_SPEED = 2.5
local OUT_FADE = 0.4 * ANIM_SPEED
local NAME_DELAY = 0.04 * ANIM_SPEED
local DESC_DELAY = 0.16 * ANIM_SPEED
local LINE_DELAY = 0.22 * ANIM_SPEED
local ATT_DELAY = 0.34 * ANIM_SPEED
local NAME_DUR = 0.34 * ANIM_SPEED
local NAME_TEXT_DUR = 0.3 * ANIM_SPEED
local DESC_DUR = 0.4 * ANIM_SPEED
local LINE_DUR = 0.3 * ANIM_SPEED
local ATT_STEP = 0.06 * ANIM_SPEED
local ATT_BOX_DUR = 0.3 * ANIM_SPEED
local ATT_LINE_DUR = 0.22 * ANIM_SPEED
local ATT_TEXT_DUR = 0.24 * ANIM_SPEED
local MAIN_HOLD = 5.0
local ATT_HOLD = 5.0
local ATT_START = MAIN_HOLD + OUT_FADE
local TOTAL = ATT_START + ATT_HOLD + OUT_FADE
local BOX_ALPHA = 204 -- 80%

hg.InspectedWeapons = hg.InspectedWeapons or {}

local function InsFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracIns_Name", 44, 500)
	mk("FracIns_Tag", 16, 400)
	mk("FracIns_Body", 20, 400)
	mk("FracIns_Small", 18, 400)
end
InsFonts()
hook.Add("OnScreenSizeChanged", "FracIns_Fonts", InsFonts)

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

local function Reveal(p, text)
	if p <= 0 then return "" end
	return string.sub(text, 1, math.max(1, math.floor(#text * math.Clamp(p, 0, 1))))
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

local function DrawTextLine(text, font, x, y, alpha, align)
	draw.SimpleText(text, font, x + 1, y + 1, Color(0, 0, 0, alpha * 0.8), align or TEXT_ALIGN_LEFT)
	draw.SimpleText(text, font, x, y, Color(255, 255, 255, alpha), align or TEXT_ALIGN_LEFT)
end

local function DrawBox(x, y, w, h, alpha)
	surface.SetDrawColor(0, 0, 0, alpha * 0.85)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(255, 255, 255, alpha * 0.12)
	surface.DrawOutlinedRect(x, y, w, h, 1)
	surface.SetDrawColor(240, 240, 240, alpha)
	surface.DrawRect(x, y, 2, h)
end

local function Dot(x, y, alpha)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawRect(x - 2, y - 2, 4, 4)
	surface.SetDrawColor(255, 255, 255, alpha * 0.25)
	surface.DrawOutlinedRect(x - 5, y - 5, 10, 10, 1)
end

local function DrawAnimatedLine(x1, y1, x2, y2, p, alpha)
	if p <= 0 then return end
	local ex = Lerp(math.Clamp(p, 0, 1), x1, x2)
	local ey = Lerp(math.Clamp(p, 0, 1), y1, y2)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawLine(x1, y1, ex, ey)
	surface.SetDrawColor(255, 255, 255, alpha * 0.45)
	surface.DrawLine(x1, y1 + 1, ex, ey + 1)
end

local function ScreenOf(pos)
	if not pos then return end
	local scr = pos:ToScreen()
	if scr and (scr.visible ~= false) and scr.x > -64 and scr.x < ScrW() + 64
		and scr.y > -64 and scr.y < ScrH() + 64 then
		return scr
	end
end

local function PackAnchor(scr, topScr, bottomScr)
	return {
		x = scr.x,
		y = scr.y,
		top = topScr or { x = scr.x, y = scr.y - 10 },
		bottom = bottomScr or { x = scr.x, y = scr.y + 10 },
	}
end

local function WeaponAnchor(wep)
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

local function ClearWhite(wep)
	if IsValid(wep) then
		wep.hgInspectWhiteStart = nil
		wep.hgInspectWhiteEnd = nil
	end
end

local function ResetInspect()
	if IsValid(state.weapon) then
		ClearWhite(state.weapon)
		state.weapon.hudinspect = 0
		state.weapon.inspect = nil
	end
	state.weapon = nil
	state.token = 0
	state.earlyFadeStart = nil
	state.boxAnchor = nil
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
		state.nameSc = hg.FracScramble and hg.FracScramble(string.upper(WeaponName(wep))) or nil
		if state.nameSc then hg.FracScrambleStart(state.nameSc, NAME_DELAY, NAME_TEXT_DUR * 1.6) end

		-- Weapons without an authored clip still get the flat name/description
		-- inspect, but no attachment phase.
		local animated = HasInspectAnim(wep)
		wep.hgInspectNoAttachments = not animated
		hg.InspectedWeapons[wep:GetClass()] = true
		state.newDiscovery = hg.IsDiscovered and not hg.IsDiscovered(wep) or false
		if hg.ReportDiscovery then hg.ReportDiscovery(wep) end

		-- Start the body flash when the name and description are both arriving.
		wep.hgInspectFlashStart = animated and (now + math.max(NAME_DELAY, DESC_DELAY)) or nil

		if animated then
			-- The white attachment pass only runs during the attachment-name phase,
			-- starting when the first attachment text begins.
			wep.hgInspectWhiteStart = now + ATT_START + ATT_DELAY + ATT_STEP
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

	-- Reloading / attacking early cancels the local inspect. Fade the overlay
	-- out instead of letting the delayed attachment phase keep playing.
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

local function DrawAttachmentLabels(wep, attElapsed, attFade)
	local atts = wep.attachments
	if not atts or attElapsed <= 0 then return end

	-- Gather first: the placement of one label depends on the others.
	local entries = {}
	local index = 0
	for plc, att in pairs(atts) do
		index = index + 1
		local id = att[1]
		local model = id and wep.modelAtt and wep.modelAtt[plc]
		if IsValid(model) then
			local scr = ScreenOf(model:GetPos() + Vector(0, 0, 6))
			if scr then
				entries[#entries + 1] = {
					index = index,
					x = scr.x,
					y = scr.y,
					name = (hg.attachmentslaunguage and hg.attachmentslaunguage[id])
						or language.GetPhrase(id) or id,
				}
			end
		end
	end

	local placed = {}
	for _, e in ipairs(entries) do
		local t = attElapsed - ATT_DELAY - e.index * ATT_STEP
		if t > 0 then
			surface.SetFont("FracIns_Small")
			local tw, th = surface.GetTextSize(e.name)
			local bw, bh = tw + 14, th + 10
			local pad = 20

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
			for _, idx in ipairs(order) do
				local c = candidates[idx]
				c.x = math.Clamp(c.x, 8, ScrW() - bw - 8)
				c.y = math.Clamp(c.y, 8, ScrH() - bh - 8)

				local score = 0
				for _, r in ipairs(placed) do
					score = score + OverlapArea(c.x, c.y, bw, bh, r.x, r.y, r.w, r.h) * 20
				end
				-- Small preference for the first suitable direction.
				score = score + idx

				if not bestScore or score < bestScore then
					best = c
					bestScore = score
				end
			end

			if best then
				local p = EaseOut(t / ATT_BOX_DUR)
				local a = 255 * p * attFade
				local lx = math.Clamp(e.x, best.x, best.x + bw)
				local ly = math.Clamp(e.y, best.y, best.y + bh)

				DrawAnimatedLine(e.x, e.y, lx, ly, EaseOut(t / ATT_LINE_DUR), a)
				DrawBox(best.x, best.y, bw, bh, BOX_ALPHA * p * attFade)
				DrawTextLine(Reveal(t / ATT_TEXT_DUR, e.name),
					"FracIns_Small", best.x + 7, best.y + 5, a)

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

	-- R starts the fade-out early, including during the attachment-name phase.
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
	local name = WeaponName(wep)
	local desc = string.gsub(wep.Instructions or wep.Description or "", "<[^>]*>", "")

	local mainFade = 1
	if elapsed > MAIN_HOLD then
		mainFade = 1 - math.Clamp((elapsed - MAIN_HOLD) / OUT_FADE, 0, 1)
	end
	mainFade = mainFade * earlyFade

	local attElapsed = elapsed - ATT_START
	local attFade = 1
	if attElapsed > ATT_HOLD then
		attFade = 1 - math.Clamp((attElapsed - ATT_HOLD) / OUT_FADE, 0, 1)
	end
	attFade = attFade * earlyFade

	local mainOut = 255 * mainFade
	if mainFade > 0 then
		local nameP = EaseOut((elapsed - NAME_DELAY) / NAME_DUR)
		local descP = EaseOut((elapsed - DESC_DELAY) / DESC_DUR)

		local displayName = state.nameSc and hg.FracScrambleText(state.nameSc) or Reveal((elapsed - NAME_DELAY) / NAME_TEXT_DUR, string.upper(name))
		local tag = state.newDiscovery and "NEW DISCOVERY" or "INSPECTING"

		surface.SetFont("FracIns_Name")
		local nameW, nameH = surface.GetTextSize(string.upper(name))
		local descW = math.floor(ScrH() * 0.36)
		local descLines = Wrap(desc, "FracIns_Body", descW - 28)
		local lineH = math.floor(ScrH() * 0.024)

		local nameBoxW = math.max(ScrH() * 0.2, nameW + 40)
		local nameBoxH = nameH + math.floor(ScrH() * 0.03)
		local descBoxW = descW
		local descBoxH = 22 + math.max(#descLines, 1) * lineH

		-- Place the boxes once, near where the gun was when inspect started.
		-- They stay put so they cannot drift into the body, while the lines
		-- continue to follow the gun.
		local nameX = math.Clamp(boxAnchor.x + 70, 20, ScrW() - nameBoxW - 20)
		local nameY = math.Clamp(boxAnchor.y - 150 - nameBoxH, 20, ScrH() - nameBoxH - 20)
		local descX = math.Clamp(boxAnchor.x - 70 - descBoxW, 20, ScrW() - descBoxW - 20)
		local descY = math.Clamp(boxAnchor.y + 110, 20, ScrH() - descBoxH - 20)

		local nameEndX, nameEndY = nameX, nameY + nameBoxH - 1
		local descEndX, descEndY = descX + descBoxW, descY + descBoxH / 2

		-- Start exactly at two points on the weapon model.
		local lineP1 = EaseOut((elapsed - LINE_DELAY) / LINE_DUR)
		local lineP2 = EaseOut((elapsed - LINE_DELAY - ATT_STEP) / LINE_DUR)
		if lineP1 > 0 then Dot(anchor.top.x, anchor.top.y, mainOut * lineP1) end
		if lineP2 > 0 then Dot(anchor.bottom.x, anchor.bottom.y, mainOut * lineP2) end
		DrawAnimatedLine(anchor.top.x, anchor.top.y, nameEndX, nameEndY, lineP1, mainOut)
		DrawAnimatedLine(anchor.bottom.x, anchor.bottom.y, descEndX, descEndY, lineP2, mainOut)

		-- name: no box, just the title over a line that draws out from the lead line
		local nameAlpha = 255 * nameP * mainFade
		if nameAlpha > 0 then
			local tx = nameX + 14
			local tagV = state.newDiscovery and 255 or 160
			local pulse = state.newDiscovery and (0.65 + 0.35 * math.sin(RealTime() * 6)) or 1
			draw.SimpleText(tag, "FracIns_Tag", tx + 1, nameY + 1, Color(0, 0, 0, nameAlpha * 0.7), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(tag, "FracIns_Tag", tx, nameY, Color(tagV, tagV, tagV, nameAlpha * pulse), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			DrawTextLine(displayName, "FracIns_Name", tx, nameY + math.floor(ScrH() * 0.016), nameAlpha)
			surface.SetDrawColor(255, 255, 255, nameAlpha * 0.9)
			surface.DrawRect(nameX, nameEndY, nameBoxW * nameP, 1)
		end

		local descAlpha = 255 * descP * mainFade
		if descAlpha > 0 then
			DrawBox(descX, descY, descBoxW, descBoxH * (0.6 + 0.4 * descP), BOX_ALPHA * descP * mainFade)

			local total = 0
			for _, line in ipairs(descLines) do total = total + #line end
			local reveal = math.floor(total * math.Clamp(descP, 0, 1))
			local shown = 0
			for i, line in ipairs(descLines) do
				local take = math.Clamp(reveal - shown, 0, #line)
				if take > 0 then
					DrawTextLine(string.sub(line, 1, take), "FracIns_Body",
						descX + 16, descY + 11 + (i - 1) * lineH, descAlpha * 0.9)
				end
				shown = shown + #line
			end
		end
	end

	if not wep.hgInspectNoAttachments then
		DrawAttachmentLabels(wep, attElapsed, attFade)
	end
end)
