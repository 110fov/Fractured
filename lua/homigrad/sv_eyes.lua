if SERVER then
    util.AddNetworkString("hg_teye")

    -- Eyes toggle from client
    net.Receive("hg_teye", function(len, ply)
        local val = net.ReadUInt(2) == 1
        local org = hg and hg.organism and hg.organism.list and hg.organism.list[ply] or nil
        if not IsValid(ply) or not ply:Alive() then
            -- Dead players cannot close eyes; ensure open
            ply:SetNWBool("hg_eye_closed", false)
            return
        end
        if org and org.otrub then
            -- While unconscious, disallow manual eye closure and force eyes open
            ply:SetNWBool("hg_eye_closed", false)
            return
        end
        ply:SetNWBool("hg_eye_closed", val)
    end)

    -- Reset eyes when players respawn
    hook.Add("PlayerSpawn", "hg_reset_eyes_on_spawn", function(ply)
        -- Ensure eyes are open on spawn
        ply:SetNWBool("hg_eye_closed", false)
    end)

    -- Ensure eyes open on death
    hook.Add("PlayerDeath", "hg_reset_eyes_on_death", function(ply)
        ply:SetNWBool("hg_eye_closed", false)
    end)

    -- Periodic check to ensure unconscious players have eyes open
    timer.Create("hg_eyes_tick", 1, 0, function()
        for _, ply in ipairs(player.GetAll()) do
            local org = hg and hg.organism and hg.organism.list and hg.organism.list[ply] or nil
            if org then
                -- While unconscious (otrub), ensure eyes remain open
                if org.otrub then
                    ply:SetNWBool("hg_eye_closed", false)
                end
            end
        end
    end)
end
