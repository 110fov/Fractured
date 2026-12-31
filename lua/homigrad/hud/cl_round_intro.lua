-- Fractured round-start intro for every mode.
--
-- Each mode draws its own intro ("Deathmatch" / "You are a Fighter" /
-- objective) inside MODE:HUDPaint, which runs through the single hook
-- "zb_modehook_HUDPaint" (gamemode/loader.lua). For the first seconds of a
-- round that hook is wrapped: its centred text is captured instead of drawn,
-- sorted into title / role / extra lines / objective, and redrawn here in the
-- black and white serif look, over a black screen.
--
-- Homicide (and its variants), Slasher, Gang Wars, Indian War, Hide and Seek and
-- Neighborhood War and Lunatic Invasion draw their own intro; they are left alone.

local INTRO_END = 10 -- seconds after the round starts
local SKIP = { hmcd = true, slasher = true, gwars = true, indian_war = true, hideandseek = true, nwar = true, lunatics = true, beatdown = true, overdrive = true, vip = true, strange = true } -- these have their own intro

local function ModeKey()
	return zb and (zb.CROUND_MAIN or zb.CROUND) or nil
end

local function Skipped()
	local key = ModeKey()
	if not key then return true end
	if SKIP[key] then return true end
	local mode = zb.modes and zb.modes[key]
	local seen = {}
	while istable(mode) and not seen[mode] do
		seen[mode] = true
		if SKIP[mode.name] then return true end
		mode = mode.base and zb.modes[mode.base] or nil
	end
	return false
end

local function IntroStart()
	-- frac_intro_test plays it again right now
	if hg.FracIntroForce and CurTime() - hg.FracIntroForce < INTRO_END then return hg.FracIntroForce end
	return zb and zb.ROUND_START
end

local function IntroTime()
	if not zb then return nil end
	local start = IntroStart()
	if not start then return nil end
	local t = CurTime() - start
	if t < 0 or t > INTRO_END then return nil end
	return t
end

---------------------------------------------------------------------------
-- capture the mode's own intro text
---------------------------------------------------------------------------
local capture -- list being filled this frame
local last = { lines = {} } -- the most recent non-empty capture

local function Grab(text, y, xalign, col)
	if not capture then return false end
	if xalign ~= TEXT_ALIGN_CENTER then return false end
	text = tostring(text or "")
	text = string.Trim(text)
	if text == "" then return true end
	capture[#capture + 1] = { text = text, y = tonumber(y) or 0, col = IsColor(col) and Color(col.r, col.g, col.b) or (istable(col) and Color(col.r or 255, col.g or 255, col.b or 255)) or Color(235, 235, 235) }
	return true
end

local realSimple, realOutlined, realDraw

local function Sort(list)
	local sh = ScrH()
	local out = { lines = {} }
	table.sort(list, function(a, b) return a.y < b.y end)
	for _, c in ipairs(list) do
		local role = string.match(c.text, "^[Yy]ou are (.+)$")
		if role and not out.role and #role < 48 then
			role = string.gsub(role, "^an? ", "")
			role = string.gsub(role, "^the ", "")
			out.role, out.roleCol = role, c.col
		elseif c.y < sh * 0.25 and not out.title then
			out.title = c.text
		elseif c.y > sh * 0.72 and not out.objective then
			out.objective = c.text
		elseif #out.lines < 4 then
			out.lines[#out.lines + 1] = c
		end
	end
	return out
end

-- Every intro wrapper -> the function it wraps (kept across refreshes).
hg.FracIntroInnerOf = hg.FracIntroInnerOf or setmetatable({}, { __mode = "k" })
local introInnerOf = hg.FracIntroInnerOf

-- Look through the HUD guard's error wrappers (cl_zc_hudguard.lua) and our
-- own older wrappers down to the mode's real hook. Without this, the guard's
-- wrapper around ours looked like a "new" hook every second and got wrapped
-- again, so the call chain grew ~2 levels a second until a new round's intro
-- overflowed the stack and crashed the game.
local function Peel(fn)
	local guardInner = ZC_HUDGUARD_INNER
	local sawCurrent = false
	for _ = 1, 256 do
		if fn == hg.FracIntroWrapper then sawCurrent = true end
		local nxt = (guardInner and guardInner[fn]) or introInnerOf[fn]
		if not nxt or nxt == fn then break end
		fn = nxt
	end
	return fn, sawCurrent
end

local WRAPPED
local function Wrap()
	local hooks = hook.GetTable().HUDPaint
	local fn = hooks and hooks["zb_modehook_HUDPaint"]
	if not fn then return end
	local inner, sawCurrent = Peel(fn)
	-- already wrapping exactly this mode hook (possibly inside a guard): done
	if sawCurrent and hg.FracIntroInner == inner then return end
	hg.FracIntroInner = inner
	WRAPPED = function(...)
		local t = IntroTime()
		if not t or Skipped() or (zb.ROUND_STATE ~= nil and zb.ROUND_STATE ~= 1 and zb.ROUND_STATE ~= 0) then
			return inner(...)
		end
		capture = {}
		realSimple, realOutlined, realDraw = draw.SimpleText, draw.SimpleTextOutlined, draw.DrawText
		draw.SimpleText = function(text, font, x, y, col, xa, ya, ...)
			if Grab(text, y, xa, col) then return 0, 0 end
			return realSimple(text, font, x, y, col, xa, ya, ...)
		end
		draw.SimpleTextOutlined = function(text, font, x, y, col, xa, ya, ...)
			if Grab(text, y, xa, col) then return 0, 0 end
			return realOutlined(text, font, x, y, col, xa, ya, ...)
		end
		draw.DrawText = function(text, font, x, y, col, xa, ...)
			if Grab(text, y, xa, col) then return 0, 0 end
			return realDraw(text, font, x, y, col, xa, ...)
		end
		local ok, a, b, c, d = pcall(inner, ...)
		draw.SimpleText, draw.SimpleTextOutlined, draw.DrawText = realSimple, realOutlined, realDraw
		local got = capture or {}
		capture = nil
		if #got > 0 then last = Sort(got) end
		if not ok then ErrorNoHalt(tostring(a) .. "\n") return end
		return a, b, c, d
	end
	introInnerOf[WRAPPED] = inner
	hg.FracIntroWrapper = WRAPPED
	hook.Add("HUDPaint", "zb_modehook_HUDPaint", WRAPPED)
end
-- this file (re)loaded: rebuild the wrapper once with this copy's code
hg.FracIntroWrapper = nil
Wrap()
-- the loader re-adds its hook on refresh; keep wrapping it
timer.Create("FracRoundIntro_Wrap", 1, 0, Wrap)

---------------------------------------------------------------------------
-- drawing (the look itself: hg.Kit.Intro in autorun/aa_frac_uikit.lua)
---------------------------------------------------------------------------
local function ModeTitle()
	if last.title then return last.title end
	local mode = zb.modes and zb.modes[ModeKey() or ""]
	local name = istable(mode) and mode.PrintName
	if name and name ~= "" then return name end
	return ModeKey() or ""
end

local lastRound
local staleRole -- the role you had last round; it is only shown once a new one arrives
hook.Add("PostDrawHUD", "FracRoundIntro", function()
	local t = IntroTime()
	if not t or Skipped() then return end
	-- a new round: forget the last one's text
	if lastRound ~= IntroStart() then
		lastRound = IntroStart()
		last = { lines = {} }
		staleRole = IsValid(LocalPlayer()) and LocalPlayer().role or nil
	end
	local lply = LocalPlayer()

	local role = last.role
	-- modes that hand out roles as a table (co-op, insurgency, ...)
	if not role and IsValid(lply) and istable(lply.role) and lply.role ~= staleRole and isstring(lply.role.name) and lply.role.name ~= "" then
		role = lply.role.name
		last.roleCol = IsColor(lply.role.color) and lply.role.color or last.roleCol
	end
	if not role and IsValid(lply) then
		local tn = team.GetName(lply:Team())
		if tn and tn ~= "" and tn ~= "Unassigned" and tn ~= "Joining/Connecting" and tn ~= "Spectator" then role, last.roleCol = tn, team.GetColor(lply:Team()) end
	end
	local title = ModeTitle()

	cam.Start2D()
	-- start clean: a mode's HUD can leave a transform or scissor behind
	render.SetScissorRect(0, 0, 0, 0, false)
	cam.PushModelMatrix(Matrix(), false)
	surface.SetAlphaMultiplier(1)
	hg.Kit.Intro(t, {
		len = INTRO_END,
		title = title ~= "" and title or nil,
		role = role,
		col = last.roleCol,
		lines = last.lines,
		goal = last.objective,
	})
	cam.PopModelMatrix()
	cam.End2D()
end)
concommand.Add("frac_intro_test", function()
	hg.FracIntroForce = CurTime()
end, nil, "Replay the round-start intro for the current mode")