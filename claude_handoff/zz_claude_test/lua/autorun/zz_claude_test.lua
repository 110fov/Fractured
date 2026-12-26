-- temporary test helper, removed after testing
CT = CT or {}
if SERVER then AddCSLuaFile() end
file.CreateDir("claude_test")
local realm = SERVER and "sv" or "cl"
local OUT, CMD = "claude_test/out_" .. realm .. ".txt", "claude_test/cmd_" .. realm .. ".txt"
function CT.Log(...)
	local t = {}
	for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
	file.Append(OUT, table.concat(t, " ") .. "\n")
end
local seen = {}
hook.Add("OnLuaError", "ct", function(err) if not seen[err] then seen[err] = true CT.Log("LUAERR", err) end end)
hook.Add("Think", "ct_cmd", function()
	if (CT.nextCmd or 0) > SysTime() then return end
	CT.nextCmd = SysTime() + 0.05
	if CLIENT and not IsValid(LocalPlayer()) then return end
	if not CT.hello then CT.hello = true CT.Log("hello " .. realm) end
	local s = file.Read(CMD, "DATA")
	if not s or not s:find("--END", 1, true) then return end
	file.Delete(CMD)
	local f = CompileString(s, "ct", false)
	if isstring(f) then CT.Log("COMPILE", f) return end
	local ok, e = pcall(f)
	CT.Log(ok and "ok" or "ERR " .. tostring(e))
end)
if SERVER then return end
local shots = {}
function CT.Screen(name) shots[#shots + 1] = { name = name } end
function CT.Shot(name, ent, yaw, dist, up) shots[#shots + 1] = { name = name, ent = ent, yaw = yaw, dist = dist, up = up } end
hook.Add("PostRender", "ct_shot", function()
	if not shots[1] then return end
	local list = shots
	shots = {}
	for _, s in ipairs(list) do
		if s.dist and IsValid(s.ent) then
			local c = s.ent:WorldSpaceCenter()
			local b = s.ent:LookupBone("ValveBiped.Bip01_Pelvis")
			if b and s.ent:IsRagdoll() then c = s.ent:GetBonePosition(b) end
			local at = c + Angle(0, s.yaw, 0):Forward() * s.dist + Vector(0, 0, s.up or 10)
			CT.shooting = true
			render.RenderView({ origin = at, angles = (c - at):Angle(), x = 0, y = 0, w = ScrW(), h = ScrH(), fov = 60, drawviewmodel = false, drawviewer = true, dopostprocess = false })
			CT.shooting = nil
		end
		local d = render.Capture({ format = "jpg", x = 0, y = 0, w = ScrW(), h = ScrH(), quality = 82 })
		if d then file.Write("claude_test/" .. s.name .. ".jpg", d) end
	end
end)
