--[[    TO-DO
    -- Добавить менюшку с прощением! |
    -- Добавить нетворкинг |
    -- Ну и все | 
--]]

hook.Add("OnNetVarSet", "Guilt",function(index, key, var)
    if key == "Karma" then
        Entity(index).Karma = var
    end
end)

hook.Add("Player Spawn", "GuiltKnown",function(ply)
    --if (ply == LocalPlayer()) and ply.Karma then
    --    ply:ChatPrint("Your current karma is "..tostring(math.Round(ply.Karma)).."")
    --end
end)

concommand.Add("hg_getkarma",function(ply)
    if not ply:IsAdmin() then return end

    net.Start("get_karma")
    net.SendToServer()
end)

net.Receive("get_karma",function(len)
    local tbl = net.ReadTable()
    local printTbl = "\nPlayers karma: \n"

    for id,karma in pairs(tbl) do
        printTbl = printTbl.."\t"..(Player(id):Name().."'s karma is "..math.Round(karma,2)).."\n"
    end

    LocalPlayer():PrintMessage(HUD_PRINTCONSOLE,printTbl)
end)

concommand.Add("hg_guilt_menu",function(ply, cmd, args)
    net.Start("open_guilt_menu")
    net.SendToServer()
end)

local OpenMenu

net.Receive("open_guilt_menu", function()
    local tbl = net.ReadTable()
    
    OpenMenu(tbl)
end)

local colGray = Color(122,122,122,255)
local BlurBackground = hg.BlurBackground

local function harmdone(harm)
    if harm >= 9 then
        return "killed you."
    elseif harm >= 5 then
        return "basically killed you."
    elseif harm >= 2 then
        return "seriously injured you."
    elseif harm >= 1 then
        return "mildly injured you."
    else
        return "damaged you a bit."
    end
end

local K = hg.Kit
local function U(n) return K.U(n) end

local showstuff = CurTime() + 5
hook.Add("Player_Death","karmacheck",function(ply)
    if ply != LocalPlayer() then return end

    showstuff = CurTime() + 6
end)

local pressed
local hint = 0
hook.Add("HUDPaint","shownotification",function()
    if LocalPlayer():Alive() then hint = 0 return end
    -- nobody is guilty of anything in a mode with this switched off
    local round = CurrentRound and CurrentRound()
    if round and round.GuiltDisabled and round.NoDeathScreen then return end

    hint = math.Approach(hint, (showstuff > CurTime() and not IsValid(guiltMenu)) and 1 or 0, FrameTime() * 4)
    if hint > 0 then
        local a = 255 * K.InOut(hint)
        local text = "Forgive who hurt you"
        local tw = K.TextW(text, "FracK_Text")
        local kw = K.TextW("F", "FracK_Text") + U(20)
        local x, y = ScrW() / 2 - (tw + kw + U(12)) / 2, ScrH() * 0.94 + U(12) * (1 - hint)
        local w = K.Key(x, y - U(13), "F", a, false)
        K.Text(text, "FracK_Text", x + (isnumber(w) and w or kw) + U(12), y, Color(226, 222, 214, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if input.IsKeyDown(KEY_F) and not gui.IsGameUIVisible() and not IsValid(vgui.GetKeyboardFocus()) then
        if not pressed then
            showstuff = 0
            if IsValid(guiltMenu) then guiltMenu:Leave() else RunConsoleCommand("hg_guilt_menu") end
            pressed = true
        end
    else
        pressed = nil
    end
end)

-- a sheet of paper with everybody on it who hurt you: a line each, and forgiving somebody
-- crosses them out in red and stamps it
OpenMenu = function(tbl)
    if IsValid(guiltMenu) then guiltMenu:Remove() end

    local rows = {}
    for ply, harm in pairs(tbl) do
        if IsValid(ply) and harm > 0.01 then rows[#rows + 1] = { ply = ply, name = ply:Name(), harm = harm } end
    end
    table.sort(rows, function(a, b) return a.harm > b.harm end)

    local INK, SOFT, RED = Color(34, 30, 26), Color(112, 102, 88), Color(150, 26, 22)
    local W, rowH = U(640), U(84)
    local H = U(196) + math.Clamp(#rows, 1, 5) * rowH + U(92)
    local born, gone = RealTime(), nil

    guiltMenu = vgui.Create("EditablePanel")
    local fr = guiltMenu
    fr:SetSize(ScrW(), ScrH())
    fr:MakePopup()
    fr:SetKeyboardInputEnabled(false)
    function fr:Leave() gone = gone or RealTime() self:SetMouseInputEnabled(false) end
    fr.Think = function(self)
        if gone and RealTime() - gone > 0.24 then self:Remove() end
        if LocalPlayer():Alive() then self:Leave() end
    end
    fr.OnMousePressed = function(self) self:Leave() end
    fr.Paint = function(_, w, h)
        local k = K.Out((RealTime() - born) / 0.3) * (gone and 1 - math.Clamp((RealTime() - gone) / 0.22, 0, 1) or 1)
        surface.SetDrawColor(0, 0, 0, 150 * k)
        surface.DrawRect(0, 0, w, h)
    end

    local paper = vgui.Create("EditablePanel", fr)
    paper:SetSize(W, H)
    paper.Think = function(self)
        local k = K.Out((RealTime() - born) / 0.38)
        if gone then k = 1 - math.Clamp((RealTime() - gone) / 0.22, 0, 1) ^ 2 end
        self:SetPos(ScrW() / 2 - W / 2, ScrH() / 2 - H / 2 + (1 - k) * ScrH() * 0.7)
    end
    paper.Paint = function(_, w, h)
        K.Shadow(0, 0, w, h, U(26), 200)
        K.Sheet(0, 0, w, h, 222, 213, 194, 255, 4)
        draw.SimpleText(K.Say("forgive_t", "Forgiveness", 0.15, 0.5), "FracK_Head", U(38), U(30), INK, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        local line = #rows > 0 and "They hurt you, and it cost them karma. You can give it back." or "Nobody owes you anything this time."
        draw.SimpleText(line, "FracK_Small", U(40), U(104), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        surface.SetDrawColor(INK.r, INK.g, INK.b, 120)
        surface.DrawRect(U(38), U(142), w - U(76), 1)
    end

    local scroll = vgui.Create("DScrollPanel", paper)
    scroll:SetPos(U(26), U(154))
    scroll:SetSize(W - U(52), math.max(#rows > 0 and math.min(#rows, 5) * rowH or 0, 1) + U(4))
    local bar = scroll:GetVBar()
    bar:SetWide(U(6))
    bar.Paint = function() end
    bar.btnUp.Paint, bar.btnDown.Paint = function() end, function() end
    bar.btnGrip.Paint = function(_, w, h) surface.SetDrawColor(INK.r, INK.g, INK.b, 110) surface.DrawRect(0, 0, w, h) end

    local function Forgive(row, late)
        if row.at then return end
        row.at = RealTime() + (late or 0)
        net.Start("forgive_player")
        net.WriteEntity(row.ply)
        net.SendToServer()
        tbl[row.ply] = nil
        timer.Simple(late or 0, function() surface.PlaySound("physics/cardboard/cardboard_box_impact_hard1.wav") end)
        local left = 0
        for _, r in ipairs(rows) do if not r.at then left = left + 1 end end
        if left == 0 then timer.Simple((late or 0) + 1.4, function() if IsValid(fr) then fr:Leave() end end) end
    end

    for i, row in ipairs(rows) do
        local b = vgui.Create("DButton", scroll)
        b:SetText("")
        b:Dock(TOP)
        b:SetTall(rowH)
        b.k = 0
        b.DoClick = function() Forgive(row) end
        b.OnCursorEntered = function() if not row.at then surface.PlaySound("ui/buttonrollover.wav") end end
        b.Paint = function(self, w, h)
            local in_ = K.Out((RealTime() - born - 0.18 - i * 0.05) / 0.3)
            self.k = K.To(self.k, self:IsHovered() and not row.at and 1 or 0, 13)
            local x = U(14) + U(10) * self.k - (1 - in_) * U(30)
            if self.k > 0.01 then K.Stroke(0, U(8), w * 0.98, h - U(16), self.k, 178, 160, 128, 120) end
            local a = 255 * in_
            local done = row.at and math.Clamp((RealTime() - row.at) / 0.28, 0, 1) or 0
            local ink = Lerp(done, 255, 120) / 255 * a
            local tw = draw.SimpleText(K.Fit(row.name, "FracK_Sub", w * 0.6), "FracK_Sub", x, h * 0.36, Color(INK.r, INK.g, INK.b, ink), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(string.upper(string.sub(harmdone(row.harm), 1, 1)) .. string.sub(harmdone(row.harm), 2), "FracK_Small", x, h * 0.72, Color(SOFT.r, SOFT.g, SOFT.b, ink), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if done > 0 then
                K.Line(x - U(6), h * 0.38, x - U(6) + (tw + U(14)) * done, h * 0.34, U(3), RED.r, RED.g, RED.b, 225)
                local st = 1 + (1 - K.Out(done)) * 1.2
                local m = Matrix()
                local sx, sy = self:LocalToScreen(w - U(96), h / 2)
                m:Translate(Vector(sx, sy, 0)) m:Rotate(Angle(0, -7 + (i % 3) * 4, 0)) m:Scale(Vector(st, st, 1)) m:Translate(Vector(-sx, -sy, 0))
                cam.PushModelMatrix(m)
                    draw.SimpleText("Forgiven", "FracK_Sub", w - U(96), h / 2, Color(RED.r, RED.g, RED.b, 230 * done), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                cam.PopModelMatrix()
            else
                draw.SimpleText("+" .. math.Round(row.harm, 1) .. " karma", "FracK_Text", w - U(20), h / 2, Color(RED.r, RED.g, RED.b, a * (0.75 + 0.25 * self.k)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
            surface.SetDrawColor(INK.r, INK.g, INK.b, 38 * in_)
            surface.DrawRect(U(12), h - 1, w - U(24), 1)
            return true
        end
    end

    local function Foot(text, right, fn)
        local b = vgui.Create("DButton", paper)
        b:SetText("")
        surface.SetFont("FracK_Sub")
        local tw, th = surface.GetTextSize(text)
        b:SetSize(tw + U(40), th + U(18))
        b:SetPos(right and W - U(26) - b:GetWide() or U(20), H - U(26) - b:GetTall())
        b.k = 0
        b.DoClick = fn
        b.Paint = function(self, w, h)
            self.k = K.To(self.k, self:IsHovered() and 1 or 0, 14)
            K.Stroke(U(4), h / 2 - th * 0.54, tw + U(34), th * 1.08, self.k, INK.r, INK.g, INK.b, 235)
            local v = self.k
            draw.SimpleText(text, "FracK_Sub", U(20), h / 2, Color(Lerp(v, INK.r, 232), Lerp(v, INK.g, 226), Lerp(v, INK.b, 212)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            return true
        end
    end
    if #rows > 1 then Foot("Forgive everyone", false, function() local n = 0 for _, r in ipairs(rows) do if not r.at then Forgive(r, n * 0.14) n = n + 1 end end end) end
    Foot("Close", true, function() fr:Leave() end)
end
concommand.Add("forgive_test", function()
    local tbl, n = {}, 0
    for _, p in player.Iterator() do if p ~= LocalPlayer() and n < 4 then n = n + 1 tbl[p] = ({ 12.4, 6, 2.2, 0.6 })[n] end end
    OpenMenu(tbl)
end)