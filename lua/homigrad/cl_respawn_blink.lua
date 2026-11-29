if not CLIENT then return end

hook.Add("PlayerSpawn", "RespawnDazedBlink", function(ply)
    if ply ~= LocalPlayer() then return end
    local gm = engine.ActiveGamemode()
    if gm ~= "brawl" and gm ~= "sandbox" then return end
    hg = hg or {}
    hg.dazedUntil = CurTime() + 6
end)