
-- Define new network message for client-side notifications
if SERVER then util.AddNetworkString("hg_BytesNotification") end

-- Server-side helper function to send notification
function hg.SendBytesNotification(ply, message, amount)
    net.Start("hg_BytesNotification")
    net.WriteString(message)
    net.WriteInt(amount, 32)
    net.Send(ply)
end

if CLIENT then
    -- Client-side logic for rendering notification
    local themePanelCol = (hg.theme and hg.theme.c.panel) or Color(28,28,32,235)
    local themeAccent = (hg.theme and hg.theme.c.accent) or Color(200,110,0)

    -- Table to store active notifications
    -- Structure: { time = float, text = string, amount = int, Lerp = float }
    hg.BytesNotifications = hg.BytesNotifications or {}
    local NotifTable = hg.BytesNotifications

    net.Receive("hg_BytesNotification", function()
        local message = net.ReadString()
        local amount = net.ReadInt(32)
        
        -- Insert new notification at the beginning
        local notif = {
            time = CurTime() + 5.0, -- Reduced duration from 7.5 to 5.0
            text = message,
            amount = amount,
            Lerp = 0
        }
        table.insert(NotifTable, 1, notif)
        
        -- Play sound
        surface.PlaySound("snd_jack_uisuccess.wav")
    end)

    hook.Add("HUDPaint", "hg_BytesNotificationRender", function()
        local frametime = FrameTime() * 10
        
        for i = 1, #NotifTable do
            local notif = NotifTable[i]
            if not notif then continue end
            
            local txt = notif.text .. " (+" .. notif.amount .. " Bytes)"
            
            -- Use same font as achievements
            surface.SetFont("HomigradFontMedium") 
            local wt, ht = surface.GetTextSize(txt)
            
            -- Animation Logic (copied/adapted from cl_achievement.lua)
            notif.Lerp = Lerp(frametime, notif.Lerp or 0, math.min(notif.time - CurTime(), 1) * 1) -- Multiplier 1 for smooth single/stack
            
            -- Dimensions (Same as achievement)
            local WSize, HSize = ScrW() * 0.2, ScrH() * 0.05
            
            -- Position: Bottom Right
            -- Achievement is typically bottom center or bottom left depending on code.
            -- User requested: "right bottom side of the screen"
            
            -- Keep it fully on screen. 
            -- ScrW() - WSize is the left edge of the box. 
            -- We want a margin of 20px from the right edge.
            local XPos = ScrW() - WSize - 20 
            
            -- Stack upwards from bottom.
            -- We want a margin of 20px from the bottom edge.
            local YBase = ScrH() - 20 
            
            -- Calculate offset based on index (1 is bottom-most)
            -- Each notification takes HSize height + 10px padding
            local YOffset = (HSize + 10) * (i - 1) 
            
            -- Slide up animation
            -- We can slide from YPos + 50 to YPos using Lerp or just fade in.
            -- The existing logic used a "Lerp" value that goes from 0 to 1 over time (or based on time left?)
            -- notif.Lerp in HUDPaint loop is: Lerp(frametime, notif.Lerp or 0, math.min(notif.time - CurTime(), 1) * 1)
            -- This makes Lerp go towards 1 if time left > 1s, and towards 0 if time left < 0s? 
            -- Wait, math.min(diff, 1) means if more than 1 sec left, target is 1. If 0.5 sec left, target is 0.5.
            -- So it stays at 1 most of the time, then fades to 0 at the end.
            
            -- Let's refine animation for smoother entry/exit.
            -- Entry: Slide up + Fade In
            -- Exit: Fade Out
            
            local alpha = 255
            local slideOffset = 0
            
            -- Time alive
            local timeAlive = 5 - (notif.time - CurTime()) -- Assuming 5s duration
            -- Time remaining
            local timeLeft = notif.time - CurTime()
            
            -- Entry animation (first 0.5s)
            if timeAlive < 0.5 then
                local progress = timeAlive / 0.5
                -- Ease out cubic
                progress = 1 - math.pow(1 - progress, 3)
                
                alpha = 255 * progress
                slideOffset = (1 - progress) * 50 -- Slide up 50px
            -- Exit animation (last 0.5s)
            elseif timeLeft < 0.5 then
                local progress = timeLeft / 0.5
                alpha = 255 * progress
            end
            
            local YPos = YBase - YOffset + slideOffset - HSize -- Subtract HSize because Y is top-left corner
            
            -- Ensure alpha is valid
            alpha = math.Clamp(alpha, 0, 255)
            
            -- Draw Background
            -- Accent border
            surface.SetDrawColor(themeAccent.r, themeAccent.g, themeAccent.b, alpha)
            draw.RoundedBox(0, XPos, YPos, WSize, HSize, Color(themeAccent.r, themeAccent.g, themeAccent.b, alpha))
            
            -- Main panel
            surface.SetDrawColor(themePanelCol.r, themePanelCol.g, themePanelCol.b, alpha)
            draw.RoundedBox(0, XPos + 2, YPos + 2, WSize - 4, HSize - 4, Color(themePanelCol.r, themePanelCol.g, themePanelCol.b, alpha))
            
            -- Draw Text
            surface.SetTextColor(255, 255, 255, alpha)
            surface.SetTextPos(XPos + (WSize / 2) - (wt / 2), YPos + (HSize / 2) - (ht / 2))
            surface.DrawText(txt)
            
            -- Draw Icon (Optional: Byte icon? Using star for now or none)
            -- surface.SetDrawColor(255, 255, 255)
            -- surface.SetMaterial(Material("homigrad/vgui/models/star.png")) -- Assuming this exists from cl_achievement
            -- surface.DrawTexturedRect(XPos + 5, YPos + 5, HSize - 10, HSize - 10)

            -- Remove expired
            if notif.time < CurTime() then
                table.remove(NotifTable, i)
            end
        end
    end)
end
