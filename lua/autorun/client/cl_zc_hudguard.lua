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
	"PostRenderVGUI", "RenderScreenspaceEffects", "HUDShouldDraw",
	"PlayerBindPress", "CreateMove", "Think", "CalcView",
}

local LOG = "zc_hud_errors.txt"
local wrappers = setmetatable({}, {__mode = "k"}) -- wrapper fn -> true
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

local function Wrap(event, id, fn)
	local wrapper = function(...)
		local res = {xpcall(fn, debug.traceback, ...)}
		if not res[1] then
			Report(event, id, res[2])
			return
		end
		return unpack(res, 2, table.maxn(res))
	end
	wrappers[wrapper] = true
	return wrapper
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
						hook.Add(event, id, Wrap(event, id, fn))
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
