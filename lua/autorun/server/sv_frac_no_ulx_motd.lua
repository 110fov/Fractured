-- Fractured shows its own MOTD (autorun/client/cl_motd.lua). ULX also opens one for
-- everybody who joins, and on a listen server it does so before it has read its own
-- settings: the window then only says "MOTD Generator error. Could not parse settings
-- file." ULX's own window is left out; "ulx motd" still opens it for whoever wants it.
local function Off() hook.Remove("PlayerInitialSpawn", "showMotd") end
hook.Add("Initialize", "FracNoUlxMotd", Off)
hook.Add("InitPostEntity", "FracNoUlxMotd", Off)
Off()