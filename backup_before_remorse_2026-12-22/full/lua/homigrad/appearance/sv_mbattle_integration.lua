
-- mbattle's "Bytes" currency only exists when an economy addon provides
-- Player:AddBytes. Without it the reward hooks threw "attempt to call method
-- 'AddBytes' (a nil value)" at the end of every round, so only grant (and only
-- notify about) bytes when the method is actually there.
local function giveBytes(ply, amount, msg)
	if not IsValid(ply) then return end
	if not isfunction(ply.AddBytes) then return end

	ply:AddBytes(amount)

	if hg.SendBytesNotification then
		hg.SendBytesNotification(ply, msg, amount)
	else
		ply:ChatPrint("[M-City] " .. msg .. " +" .. amount .. " Byte" .. (amount > 1 and "s" or ""))
	end
end

hook.Add("InitPostEntity", "Bytes_MBattle_Integration", function()
    if not zb then 
        print("[Bytes] Warning: mbattle (zb) global not found. Integration skipped.")
        return 
    end
    
    -- Detour zb:CheckWinner to capture the winner
    local oldCheckWinner = zb.CheckWinner
    zb.LastWinner = nil
    
    function zb:CheckWinner(tbl)
        local should, winner = oldCheckWinner(self, tbl)
        if should then
            zb.LastWinner = winner
        end
        return should, winner
    end
    
    -- Hook Round End to distribute rewards
    hook.Add("ZB_EndRound", "Bytes_RoundRewards", function()
        local winner = zb.LastWinner
        local modeName = "unknown"
        if CurrentRound and CurrentRound() then
             modeName = CurrentRound().name or "unknown"
        end
        
        -- Fallback for DM mode (which doesn't use zb:CheckWinner)
        if modeName == "dm" then
            -- In DM, the winner is the last alive player
            -- sv_dm.lua uses zb:CheckAlive(true)[1]
            if zb.CheckAlive then
                local alive = zb:CheckAlive(true)
                if alive and #alive == 1 then
                    winner = alive[1]
                elseif alive and #alive == 0 then
                    winner = 3 -- Everyone died
                end
            end
        end
        
        -- Fallback for other modes if winner is nil
        if winner == nil then
             -- Try to guess for TDM?
             if modeName == "tdm" or modeName == "tdm_cstrike" then
                 -- TDM uses zb:CheckWinner usually, so it should be captured.
                 -- If not, maybe we can re-check?
                 if zb.CheckAliveTeams then
                    local aliveTeams = zb:CheckAliveTeams(true)
                    if oldCheckWinner then
                        local should, w = oldCheckWinner(zb, aliveTeams)
                        if should then winner = w end
                    end
                 end
             end
        end

        -- Reset for next round
        zb.LastWinner = nil
        
        if winner == nil then
            print("[Bytes] Warning: Could not determine round winner for mode: " .. tostring(modeName))
            return
        end
        
        -- Distribute Rewards
        -- Use a table to track who has been rewarded to prevent duplicates
        local rewardedPlayers = {}

        -- Special handling for Brawl Mode
        if modeName == "brawl" and zb.modes.brawl and zb.modes.brawl._leaderboard then
            for i, rankData in ipairs(zb.modes.brawl._leaderboard) do
                local ply = rankData.ply
                if not IsValid(ply) then continue end
                if ply:Team() == TEAM_SPECTATOR then continue end
                
                rewardedPlayers[ply] = true
                
                local amount = 10
                local msg = "Participation"
                
                if i == 1 then amount = 85; msg = "1st Place!" end
                if i == 2 then amount = 55; msg = "2nd Place!" end
                if i == 3 then amount = 35; msg = "3rd Place!" end
                
                giveBytes(ply, amount, msg)
            end
        end
        
        for _, ply in ipairs(player.GetAll()) do
             if ply:Team() == TEAM_SPECTATOR then continue end
             if rewardedPlayers[ply] then continue end -- Skip if already rewarded
             
             rewardedPlayers[ply] = true
             
             local isWinner = false
             
             -- Special handling for Homicide (Elephant, etc.) where Team() is not used for win check
             if modeName == "hmcd" or modeName == "homicide" then
                 if type(winner) == "number" then
                     if winner == 1 and ply.isTraitor then
                         isWinner = true
                     elseif winner == 0 and not ply.isTraitor then
                         isWinner = true
                     end
                 end
             elseif type(winner) == "Player" then
                 if ply == winner then isWinner = true end
             elseif type(winner) == "number" then
                 if winner == 3 then
                     -- Draw / Everyone died
                     isWinner = false
                 elseif ply:Team() == winner then
                     isWinner = true
                 end
             end
             
             if isWinner then
                 giveBytes(ply, 5, "Round Won!")
             else
                 local lossReward = 1
                 if modeName == "brawl" then lossReward = 10 end
                 
                 giveBytes(ply, lossReward, modeName == "brawl" and "Participation" or "Round Lost")
             end
        end
    end)
    
    print("[Bytes] MBattle Integration Loaded.")
end)
