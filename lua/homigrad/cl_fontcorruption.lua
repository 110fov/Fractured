local enabled = CreateClientConVar("hg_fontcorruption", 1, true, false, "Corrupt chat and status message fonts when pain or shock gets close to passing out, on heavy analgesia, or on overdose", 0, 1)

hg.FontCorruption = hg.FontCorruption or {}

local PASS_OUT_SHOCK = 30 -- sv_pain.lua: shock above this (times analgesia) starts passing out
local PASS_OUT_PAIN = 80 -- sv_pain.lua: pain above this pushes shock towards 70
local AGONY_PAIN = 60 -- sv_pain.lua: agony threshold
local ANALGESIA_START = 0.5 -- painkillers start distorting text above this
local ANALGESIA_FULL = 1.6 -- full strength at this dose

-- Family names as reported by the font files themselves (content/resources/fonts)
local families = {
	"Panic", -- Panic.ttf
	"Got heroin?", -- Got_Heroin.ttf
	"Antisocial", -- ANTI-SOC.TTF
	"Ghastly Panic", -- Ghastly Panic.ttf
	"Dirty Liar", -- dirtl___.ttf
	-- (ACID LABEL___ / DRUNK FONTS were .otf files that are not in the content
	-- pack, so the engine fell back to Tahoma and printed an error each time)
}

local fontCache = {}
local drawCache = {}
local drawCacheCount = 0
local messageStates = {}
local messageStateCount = 0

local function EnsureFonts(size)
	local px = math.max(1, math.Round(size or 16))
	local key = tostring(px)

	if fontCache[key] then
		return fontCache[key]
	end

	local fonts = {}

	for i = 1, #families do
		local name = "hg_corrupt_" .. key .. "_" .. i

		surface.CreateFont(name, {
			font = families[i],
			size = px,
			weight = 400,
			antialias = true,
			extended = true,
		})

		fonts[i] = name
	end

	fontCache[key] = fonts

	return fonts
end

function hg.FontCorruption.IsOverdose(org)
	if not org then return false end

	if (org.noradrenaline or 0) > 0.01 then return true end

	local analgesia = math.max(org.analgesia or 0, org.analgesiaAdd or 0)

	return analgesia >= 3.5
end

function hg.FontCorruption.GetSeverity(org)
	if not org then return 0 end

	-- Only extreme pain and shock corrupt text, and only when they are close
	-- to knocking the player out. Thresholds mirror sv_pain.lua:
	--   shock > 30 * analgesiaMul makes consciousness drop (passing out)
	--   pain  > 80 pushes shock towards 70
	local analgesiaMul = (org.analgesia or 0) * 4 + 1
	local shockLimit = PASS_OUT_SHOCK * analgesiaMul
	local shockStart = shockLimit * 0.5 -- starts distorting halfway to passing out
	local shock = 0

	if shockLimit > shockStart then
		shock = math.Clamp(((org.shock or 0) - shockStart) / (shockLimit - shockStart), 0, 1)
	end

	local painStart = PASS_OUT_PAIN * 0.4 -- starts well before passing out
	local pain = math.Clamp(((org.pain or 0) - painStart) / (PASS_OUT_PAIN - painStart), 0, 1)

	-- Heavy painkiller/analgesia doses also distort text: starts right above 1,
	-- full strength at 1.6
	local analgesia = math.max(org.analgesia or 0, org.analgesiaAdd or 0)
	local analgesiaSeverity = math.Clamp((analgesia - ANALGESIA_START) / (ANALGESIA_FULL - ANALGESIA_START), 0, 1)

	-- Agony or being a hair away from passing out breaks every character.
	if (org.pain or 0) > AGONY_PAIN or shock >= 0.9 then return 1 end

	return math.max(pain, shock, analgesiaSeverity)
end

function hg.FontCorruption.ShouldOrbit(org)
	if not org then return false end
	if hg.FontCorruption.IsOverdose(org) then return true end

	local stress = math.max(org.fear or 0, org.anxiety or 0, org.despair or 0, org.anger or 0)

	return (org.pain or 0) > AGONY_PAIN
		or stress >= 0.6
		or (org.disorientation or 0) >= 0.25
end

function hg.FontCorruption.ShouldCorrupt(org)
	if not enabled:GetBool() then return false end
	if hg.FontCorruption.IsOverdose(org) then return true end

	return hg.FontCorruption.GetSeverity(org) > 0.02
end

local function Tokenize(text)
	local tokens = {}
	local pos = 1
	local len = #text

	while pos <= len do
		local first, last = text:find("&[%w#]+;", pos)

		if first == pos then
			tokens[#tokens + 1] = { text = text:sub(first, last), entity = true }
			pos = last + 1
		else
			local ch = utf8.char(utf8.codepoint(text, pos))
			tokens[#tokens + 1] = { text = ch }
			pos = pos + #ch
		end
	end

	return tokens
end

local function SplitMarkup(str)
	local parts = {}
	local pos = 1
	local len = #str

	while pos <= len do
		local first, last = str:find("<[^>]*>", pos)

		if not first then
			parts[#parts + 1] = { text = str:sub(pos) }
			break
		end

		if first > pos then
			parts[#parts + 1] = { text = str:sub(pos, first - 1) }
		end

		parts[#parts + 1] = { tag = str:sub(first, last) }
		pos = last + 1
	end

	return parts
end

local function IsEligible(token)
	return not token.entity and token.text:find("%S") != nil
end

local function PickChosen(eligible, severity, overdose)
	local chosen = {}
	if #eligible == 0 then return chosen end

	local count

	if overdose or severity >= 0.9 then
		-- Agony, near passing out or overdose: every character breaks.
		count = #eligible
	elseif severity > 0.02 then
		-- No hard character limit. Severity gives the range; the actual amount
		-- is randomized between half and the full severity share.
		local base = severity * #eligible
		local minCount = math.max(1, math.floor(base * 0.5))
		local maxCount = math.max(minCount, math.ceil(base * 1.1))
		count = math.random(minCount, math.min(maxCount, #eligible))
	else
		return chosen
	end

	local pool = table.Copy(eligible)

	for _ = 1, count do
		local pick = math.random(#pool)
		chosen[pool[pick]] = true
		table.remove(pool, pick)
	end

	return chosen
end

-- One decision per message: the font, the corrupted character positions and
-- whether the message drifts are all locked when the message starts. Later
-- pain changes do not alter or revert an existing message; only the next one.
local function BuildMessageState(fullText, org, size)
	local severity = hg.FontCorruption.GetSeverity(org)
	local overdose = hg.FontCorruption.IsOverdose(org)
	local chosen = {}

	if enabled:GetBool() and (overdose or severity > 0.08) then
		local tokens = Tokenize(fullText)
		local eligible = {}

		for i = 1, #tokens do
			if IsEligible(tokens[i]) then
				eligible[#eligible + 1] = i
			end
		end

		chosen = PickChosen(eligible, severity, overdose)
	end

	local fonts = EnsureFonts(size)

	return {
		severity = severity,
		chosen = chosen,
		fontIndex = math.random(#fonts),
		orbit = hg.FontCorruption.ShouldOrbit(org),
	}
end

local function GetMessageState(key, fullText, org, size)
	if istable(key) then
		local state = key.__hgFontCorruption
		if state then return state end

		state = BuildMessageState(fullText, org, size)
		key.__hgFontCorruption = state
		return state
	end

	key = tostring(key or fullText or "")
	local state = messageStates[key]

	if not state then
		if messageStateCount > 128 then
			messageStates = {}
			messageStateCount = 0
		end

		state = BuildMessageState(fullText, org, size)
		messageStates[key] = state
		messageStateCount = messageStateCount + 1
	end

	return state
end

function hg.FontCorruption.CorruptMarkup(str, org, size)
	if not enabled:GetBool() or not str or str == "" then return str end

	local parts = SplitMarkup(str)
	local plain = {}

	for pi = 1, #parts do
		if parts[pi].text then plain[#plain + 1] = parts[pi].text end
	end

	local state = GetMessageState(str, table.concat(plain), org, size)
	if not state.fontIndex or table.IsEmpty(state.chosen) then return str end

	local tokenIndex = 0
	local fonts = EnsureFonts(size)
	local corruptFont = fonts[state.fontIndex]
	local out = {}

	for pi = 1, #parts do
		local part = parts[pi]

		if part.tag then
			out[#out + 1] = part.tag
		else
			local tokens = Tokenize(part.text)

			for ti = 1, #tokens do
				local token = tokens[ti]
				tokenIndex = tokenIndex + 1

				if state.chosen[tokenIndex] then
					out[#out + 1] = "<font=" .. corruptFont .. ">" .. token.text .. "</font>"
				else
					out[#out + 1] = token.text
				end
			end
		end
	end

	return table.concat(out)
end

local function BuildDrawData(text, baseFont, chosen, corruptFont, size)
	local tokens = Tokenize(text)
	local items = {}
	local totalWidth = 0
	local lineHeight = 0

	for i = 1, #tokens do
		local token = tokens[i]
		local font = chosen[i] and corruptFont or baseFont

		surface.SetFont(font)

		local w, h = surface.GetTextSize(token.text)

		items[i] = { text = token.text, font = font, w = w, h = h }
		totalWidth = totalWidth + w

		if h > lineHeight then lineHeight = h end
	end

	return { items = items, totalWidth = totalWidth, lineHeight = lineHeight }
end

function hg.FontCorruption.DrawText(text, baseFont, x, y, color, alignX, alignY, org, size, outlineColor, outlineWidth, messageKey, fullText)
	if not enabled:GetBool() or not text or text == "" then
		return draw.SimpleTextOutlined(text, baseFont, x, y, color, alignX, alignY, outlineWidth or 1.5, outlineColor or color_black)
	end

	fullText = fullText or text
	local state = GetMessageState(messageKey or fullText, fullText, org, size)

	local hasCorruption = not table.IsEmpty(state.chosen)

	-- Live state is not consulted again: orbit/corruption are fixed at message
	-- start. Existing text therefore never re-rolls or reverts.
	if not hasCorruption and not state.orbit then
		return draw.SimpleTextOutlined(text, baseFont, x, y, color, alignX, alignY, outlineWidth or 1.5, outlineColor or color_black)
	end

	local fonts = EnsureFonts(size)
	local corruptFont = fonts[state.fontIndex]
	local key = text .. "\1" .. tostring(baseFont) .. "\1" .. tostring(size) .. "\1" .. tostring(state)
	local data = drawCache[key]

	if not data then
		if drawCacheCount > 256 then
			drawCache = {}
			drawCacheCount = 0
		end

		data = BuildDrawData(text, baseFont, state.chosen, corruptFont, size)
		drawCache[key] = data
		drawCacheCount = drawCacheCount + 1
	end

	local startX = x
	local startY = y

	if alignX == TEXT_ALIGN_CENTER then
		startX = x - data.totalWidth * 0.5
	elseif alignX == TEXT_ALIGN_RIGHT then
		startX = x - data.totalWidth
	end

	if alignY == TEXT_ALIGN_CENTER then
		startY = y - data.lineHeight * 0.5
	elseif alignY == TEXT_ALIGN_BOTTOM then
		startY = y - data.lineHeight
	end

	-- Severe pain, stress, disorientation or overdose makes the whole message
	-- drift in a small circle, like the Overstimulated arrival timers.
	if state.orbit then
		local severity = math.max(state.severity, 0.25)
		local orbit = CurTime() * (0.8 + severity * 0.9)
		local radius = ScreenScale(1.5 + 3.5 * severity)

		startX = startX + math.cos(orbit) * radius
		startY = startY + math.sin(orbit) * radius
	end

	outlineWidth = outlineWidth or 1.5
	outlineColor = outlineColor or color_black

	local alpha = color.a or 255
	local cursorX = startX

	for i = 1, #data.items do
		local item = data.items[i]
		local itemY = startY + (data.lineHeight - item.h)

		surface.SetFont(item.font)

		surface.SetTextPos(cursorX + outlineWidth, itemY + outlineWidth)
		surface.SetTextColor(outlineColor.r, outlineColor.g, outlineColor.b, alpha)
		surface.DrawText(item.text)

		surface.SetTextPos(cursorX, itemY)
		surface.SetTextColor(color.r, color.g, color.b, alpha)
		surface.DrawText(item.text)

		cursorX = cursorX + item.w
	end
end

EnsureFonts(ScreenScale(9))
EnsureFonts(ScreenScale(7))

hook.Add("OnScreenSizeChanged", "hg_fontcorruption", function()
	local chatSize = GetConVar("zchat_fontsize")

	EnsureFonts(ScreenScale(9))
	EnsureFonts(ScreenScale(chatSize and chatSize:GetFloat() or 7))
end)
