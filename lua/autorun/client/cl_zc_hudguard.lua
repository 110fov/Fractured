-- ============================================================================
-- HUD guard
--
-- In GMod, when one hook errors, hook.Call stops right there: every hook after
-- it (and the gamemode's own function) is skipped for that frame. A single
-- broken HUDPaint hook that errors every frame therefore wipes the whole HUD:
-- no text, no weapon selector, no round intro.
--
-- This wraps every hook on the drawing / input events below in its own
-- protected call, so a broken hook only loses itself. Each failing hook is
-- reported once in the console and written to garrysmod/data/zc_hud_errors.txt
-- with its event, hook name and stack, so the real bug can be fixed.
-- ============================================================================

local EVENTS = {
	"HUDPaint", "HUDPaintBackground", "PreDrawHUD", "PostDrawHUD", "DrawOverlay",
	"PostRenderVGUI", "RenderScreenspaceEffects", -- (not HUDShouldDraw: 40 questions a frame, times every hook)
	"PlayerBindPress", "CreateMove", "Think", "CalcView",
}

local LOG = "zc_hud_errors.txt"
-- Kept across Lua refreshes: a local table here was recreated on refresh, so
-- the guard no longer recognised its own wrappers and wrapped them again.
-- ZC_HUDGUARD_INNER maps each wrapper to the function it guards, so other code
-- (cl_round_intro.lua) can look through the guard instead of stacking layers.
ZC_HUDGUARD_WRAPPERS = ZC_HUDGUARD_WRAPPERS or setmetatable({}, {__mode = "k"}) -- wrapper fn -> true
ZC_HUDGUARD_INNER = ZC_HUDGUARD_INNER or setmetatable({}, {__mode = "k"})       -- wrapper fn -> guarded fn
ZC_HUDGUARD_INFO = ZC_HUDGUARD_INFO or setmetatable({}, {__mode = "k"})         -- wrapper fn -> "event / id"
local wrappers = ZC_HUDGUARD_WRAPPERS
local innerOf = ZC_HUDGUARD_INNER
local guardInfo = ZC_HUDGUARD_INFO
local reported = {}

local function Report(event, id, err)
	local key = event .. "|" .. tostring(id) .. "|" .. tostring(err)
	if reported[key] then return end
	reported[key] = true

	local name = isstring(id) and id or tostring(id)
	local msg = string.format("[hudguard] %s hook '%s' failed (the rest of the HUD keeps drawing):\n%s\n", event, name, tostring(err))
	MsgC(Color(255, 90, 90), msg)
	file.Append(LOG, os.date("%Y-%m-%d %H:%M:%S ") .. msg .. "\n")
end

-- No table per call: {xpcall(...)} + unpack allocated garbage on every call
-- of every HUD/Think/CalcView/HUDShouldDraw hook (dozens of times a frame),
-- and the garbage collector cleared it in visible hitches.
-- During a round-start profile (zc_hookguard.lua) each call is also timed.
local function Wrap(event, id, fn)
	local key = event .. " / " .. tostring(id)
	local function pass(ok, ...)
		if ok then return ... end
		Report(event, id, (...))
	end
	local function timed(s, ...)
		local P = ZC_PROF
		if P and P.Add then P.Add(key, SysTime() - s) end
		return pass(...)
	end
	local wrapper = function(...)
		local P = ZC_PROF
		if P and P.on then return timed(SysTime(), xpcall(fn, debug.traceback, ...)) end
		return pass(xpcall(fn, debug.traceback, ...))
	end
	wrappers[wrapper] = true
	innerOf[wrapper] = fn
	guardInfo[wrapper] = key
	return wrapper
end

-- Wrapping an already-guarded hook again is both wasted work and, worse, it
-- hides our wrapper from addons that wrap the current hook on a timer and
-- compare against their previous wrapper (the phone addon's CanBeSeenOrNot
-- and zchat's head painter did that). They would see our new wrapper as a
-- foreign function every few seconds and add another layer for the whole
-- session. A function closing over our guarded wrapper is already protected
-- by the inner guard, so leave it untouched and keep its identity.
local function WrapsGuarded(fn, key, depth)
	if not isfunction(fn) or not (debug and debug.getupvalue) then return false end
	depth = depth or 0
	if depth > 3 then return false end
	local i = 1
	while true do
		local name, val = debug.getupvalue(fn, i)
		if not name then break end
		if isfunction(val) then
			if wrappers[val] and guardInfo[val] == key then return true end
			if depth < 3 and not wrappers[val] and WrapsGuarded(val, key, depth + 1) then return true end
		end
		i = i + 1
	end
	return false
end

local function Guard()
	local all = hook.GetTable()
	for _, event in ipairs(EVENTS) do
		local list = all[event]
		if list then
			for id, fn in pairs(list) do
				if isfunction(fn) and not wrappers[fn] then
					-- object-bound hooks (entity / panel ids) only while their object is valid
					if isstring(id) or (not isnumber(id) and not isbool(id) and id.IsValid and id:IsValid()) then
						local key = event .. " / " .. tostring(id)
						if not WrapsGuarded(fn, key) then
							hook.Add(event, id, Wrap(event, id, fn))
						end
					end
				end
			end
		end
	end
end

file.Write(LOG, os.date("%Y-%m-%d %H:%M:%S ") .. "[hudguard] session started\n")

-- hooks keep being added while the gamemode and addons load and while rounds change modes
timer.Create("zc_hudguard", 1, 0, Guard)
hook.Add("InitPostEntity", "zc_hudguard_init", function() timer.Simple(0, Guard) end)
Guard()
