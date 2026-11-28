if engine.ActiveGamemode() == "sandbox" then -- Now this check is real as Zelensky snort coke. 
    if CLIENT then
        local commands = {
            ["/qa"] = function(msg, ply)
                return "¿ " .. msg .. " ? - "..ply:GetPlayerName() , Color(255, 160, 255) -- 
            end,
            ["/me"] = function(msg, ply)
                return ply:GetPlayerName().." " .. msg, Color(255, 255, 175) 
            end,
            ["/it"] = function(msg, ply)
                return msg .. " - " .. ply:GetPlayerName(), Color(140, 140, 200) 
            end,
            ["/try"] = function(msg, ply)
                return ply:GetPlayerName().. " Пытается " .. msg, Color(120, 200, 255) 
            end,
            ["/fix"] = function(msg, ply)
                local part = string.Trim(msg or "")
                local limbMap = {
                    ["leg"] = 1,
                    ["arm"] = 2,
                    ["jaw"] = 3
                }
                local limbType = limbMap[string.lower(part or "")]
                if not limbType then
                    return "Usage: /fix leg|arm|jaw", Color(255, 120, 120)
                end
                RunConsoleCommand("hg_fixdislocation", tostring(limbType))
                return ply:GetPlayerName().." attempts to fix their dislocated "..string.lower(part), Color(200, 255, 200)
            end,
            ["/helpfix"] = function(msg, ply)
                local args = string.Explode(" ", msg or "")
                local targetKey = args[1]
                local part = args[2]
                if not targetKey or not part then
                    return "Usage: /helpfix <player> <leg|arm|jaw>", Color(255, 120, 120)
                end
                local target
                local keyLower = string.lower(targetKey)
                for _, p in ipairs(player.GetAll()) do
                    local nameLower = string.lower(p:GetPlayerName())
                    if string.find(nameLower, keyLower, 1, true) then
                        target = p
                        break
                    end
                end
                if not IsValid(target) then
                    return "Player not found: "..targetKey, Color(255, 120, 120)
                end
                local limbMap = {
                    ["leg"] = 1,
                    ["arm"] = 2,
                    ["jaw"] = 3
                }
                local limbType = limbMap[string.lower(part or "")]
                if not limbType then
                    return "Usage: /helpfix <player> <leg|arm|jaw>", Color(255, 120, 120)
                end
                RunConsoleCommand("hg_help_fixdislocation", tostring(target:UserID()), tostring(limbType))
                return ply:GetPlayerName().." attempts to fix "..target:GetPlayerName().."'s dislocated "..string.lower(part), Color(200, 255, 200)
            end
        }

        hook.Add("HG_OnPlayerCommand", "RPChatcmd", function(ply, texta)
            local text = texta[1]
            local cmd = string.lower(string.Explode(" ", text)[1])
            local txt = string.Explode(" ", text)
            table.remove(txt,1)
            --print(cmd)
            if commands[cmd] then
                local message, color = commands[cmd](table.concat( txt, " " ), ply)
                chat.AddText( color, " "..message )
                return true
            end
        end)

    end
end
