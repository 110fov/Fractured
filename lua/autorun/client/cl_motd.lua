-- mcity/lua/autorun/client/cl_motd.lua ported to meleecity fractured

if SERVER then return end

-- MOTD Configuration
local MOTD_CONFIG = {
    Title = "MOTD",
    Text = [[
Welcome to MeleeCity Fractured!

INFORMATION:
This server is a recreation of meleecityv1 
We are expanding on what meleecity was and will be
All credits for meleecity v1 go to Kazoo and Crow

NEW BINDS: 
Kick = bind "key" "mightyfootengaged"  (the kick bind is different to regular zcity)
Alt+e on a ragdolled player to choke them

Join the discord!
https://discord.gg/XT4A8RMyJN

RULES:
1 Free speech 
 UNLESS you are making sexual remarks about / towards children,
if you make references to real life events. For example, naming yourself after a shooter,
pedophile, perpetrator of any other tragedy / act of terrorism other than this,
you can say whatever you want.
Ban length will depend on the severity of what has been said

2 Sprays
Just be careful what you spray
I feel like i dont need to explain this as it should be commons sense
ban length will depend on severity of the image

3 Targetting
Just dont target people in general
if you are clipped targetting the same person 4 times and its evident that you
are targetting you will be banned for just a day

4 Cheating
you will get banned. simple

5 Rdm
do whatever you want, karma deals with this 

]],
    TypeSpeed = 0.004,
    AnimSpeed = 2,
    CloseDelay = 10,
}

-- Ensure fonts exist
surface.CreateFont("HomigradFontBig", {
    font = "Roboto",
    size = ScreenScale(12),
    weight = 600,
    outline = false,
    shadow = true

})

surface.CreateFont("HomigradFontMedium", {
    font = "Roboto",
    size = ScreenScale(8),
    weight = 600,
    outline = false,
})

-- Blur Helper Function
local blur = Material("pp/blurscreen")
local function DrawBlur(panel, amount)
    if hg and hg.DrawBlur then
        hg.DrawBlur(panel, amount)
        return
    end
    local x, y = panel:LocalToScreen(0, 0)
    local scrW, scrH = ScrW(), ScrH()
    surface.SetDrawColor(255, 255, 255)
    surface.SetMaterial(blur)
    for i = 1, 3 do
        blur:SetFloat("$blur", (i / 3) * (amount or 6))
        blur:Recompute()
        render.UpdateScreenEffectTexture()
        surface.DrawTexturedRect(x * -1, y * -1, scrW, scrH)
    end
end

local PANEL = {}

function PANEL:Init()
    self:SetSize(10, 0)
    self:Center()
    self:MakePopup()
    self:SetTitle("")
    self:ShowCloseButton(false)
    self:SetDraggable(false)
    self:SetMouseInputEnabled(true)
    self:SetKeyboardInputEnabled(true)
    
    self.StartTime = RealTime()
    self.AnimState = 0
    
    self.TargetWidth = ScrW() * 0.6
    self.TargetHeight = ScrH() * 0.7
    
    self.DisplayedText = ""
    self.TextIndex = 0
    self.LastCharTime = 0
    self.ScrollOffset = 0
    self.MaxScroll = 0
    self.LastMouseWheel = 0
    
    -- Close button
    self.btnClose = vgui.Create("DButton", self)
    self.btnClose:SetText("")
    self.btnClose:SetFont("HomigradFontBig")
    self.btnClose:SetTextColor(Color(255,255,255))
    self.btnClose.Paint = function(s, w, h)
        local isActive = self.CanClose
        local col
        if not isActive then
            col = Color(50, 50, 50, 200)
        elseif s:IsHovered() then
            col = Color(200, 50, 50, 200)
        else
            col = Color(155, 0, 0, 200)
        end
        draw.RoundedBox(0, 0, 0, w, h, col)
        surface.SetDrawColor(0,0,0,255)
        surface.DrawOutlinedRect(0,0,w,h)
    end
    self.btnClose.DoClick = function()
        if self.CanClose then
            self:Close()
        end
    end
    self.btnClose:SetVisible(false)
end

function PANEL:Think()
    if not self.StartTime then self.StartTime = RealTime() end
    local dt = FrameTime() * MOTD_CONFIG.AnimSpeed * 500
    
    if self.AnimState == 0 then
        local w, h = self:GetSize()
        h = math.Approach(h, self.TargetHeight, dt)
        self:SetSize(w, h)
        self:Center()
        if h >= self.TargetHeight then
            self.AnimState = 1
        end
    elseif self.AnimState == 1 then
        local w, h = self:GetSize()
        w = math.Approach(w, self.TargetWidth, dt)
        self:SetSize(w, h)
        self:Center()
        if w >= self.TargetWidth then
            self.AnimState = 2
            self.FullyOpenedTime = RealTime()
            self.btnClose:SetVisible(true)
            self.btnClose:SetSize(80, 80)
            self.btnClose:SetPos(self:GetWide() - 90, self:GetTall() - 90)
        end
    elseif self.AnimState == 2 then
        local elapsed = RealTime() - self.FullyOpenedTime
        local remaining = math.ceil(MOTD_CONFIG.CloseDelay - elapsed)
        
        if remaining > 0 then
            self.btnClose:SetText(tostring(remaining))
            self.CanClose = false
        else
            self.btnClose:SetText("X")
            self.CanClose = true
        end
        
        if self.TextIndex < #MOTD_CONFIG.Text then
            if RealTime() - self.LastCharTime > MOTD_CONFIG.TypeSpeed then
                self.TextIndex = self.TextIndex + 1
                self.DisplayedText = string.sub(MOTD_CONFIG.Text, 1, self.TextIndex)
                self.LastCharTime = RealTime()
            end
        end
        
        -- Scroll wheel handling
        -- (handled in PANEL:OnMouseWheeled)
    end
end

function PANEL:Close()
    if self.Closing then return end
    self.Closing = true
    
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    
    self:AlphaTo(0, 0.5, 0, function()
        if IsValid(self) then
            self:Remove()
        end
    end)
end

function PANEL:Paint(w, h)
    local colBg = (hg and hg.theme and hg.theme.c.bg) or Color(25, 25, 30, 220)
    local colBorder = (hg and hg.theme and hg.theme.c.accent) or Color(155, 0, 0, 240)
    
    DrawBlur(self, 4)
    draw.RoundedBox(0, 0, 0, w, h, colBg)
    
    surface.SetDrawColor(colBorder)
    surface.DrawOutlinedRect(0, 0, w, h, 2)
    
    if hg and hg.theme and hg.theme.DrawGrid then
        hg.theme.DrawGrid(self, 8)
    end
    
    if self.AnimState == 2 then
        local headerH = 60
        local padding = 10
        
        surface.SetDrawColor(colBorder)
        draw.RoundedBox(0, padding, padding, w - padding*2, headerH, Color(0, 0, 0, 100))
        surface.SetDrawColor(colBorder)
        surface.DrawOutlinedRect(padding, padding, w - padding*2, headerH, 2)
        
        draw.SimpleText(MOTD_CONFIG.Title, "HomigradFontBig", w/2, padding + headerH/2, Color(255,255,255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        
        local contentY = padding + headerH + padding
        local contentH = h - contentY - 60
        
        self.ContentY = contentY
        self.ContentH = contentH
        
        local scrollbarW = 12
        local contentW = w - padding * 2 - scrollbarW - 5
        
        draw.RoundedBox(0, padding, contentY, w - padding*2, contentH, Color(0, 0, 0, 50))
        surface.DrawOutlinedRect(padding, contentY, w - padding*2, contentH, 1)
        
        local textX = padding + 10
        local textY = contentY + 10
        
        -- Measure text height
        surface.SetFont("HomigradFontMedium")
        local _, textH = surface.GetTextSize(self.DisplayedText)
        self.MaxScroll = math.max(0, textH - contentH + 20)
        
        -- Clip and draw text
        local sx, sy = self:LocalToScreen(padding, contentY)
        render.SetScissorRect(sx, sy, sx + contentW, sy + contentH, true)
            draw.DrawText(self.DisplayedText, "HomigradFontMedium", textX, textY - self.ScrollOffset, Color(255, 255, 255), TEXT_ALIGN_LEFT)
        render.SetScissorRect(0, 0, 0, 0, false)
        
        -- Draw scrollbar on the right side
        local scrollTrackX = padding + contentW + 5
        local scrollTrackY = contentY
        local scrollTrackW = scrollbarW
        local scrollTrackH = contentH
        
        -- Track background
        draw.RoundedBox(4, scrollTrackX, scrollTrackY, scrollTrackW, scrollTrackH, Color(0, 0, 0, 100))
        surface.SetDrawColor(100, 100, 100, 100)
        surface.DrawOutlinedRect(scrollTrackX, scrollTrackY, scrollTrackW, scrollTrackH, 1)
        
        -- Scroll handle
        if self.MaxScroll > 0 then
            local handleH = math.max(20, scrollTrackH * (contentH / textH))
            local scrollRatio = self.ScrollOffset / self.MaxScroll
            local handleY = scrollTrackY + scrollRatio * (scrollTrackH - handleH)
            
            -- Handle color based on hover
            local mx, my = gui.MousePos()
            local localX, localY = self:ScreenToLocal(mx, my)
            local isHovered = localX >= scrollTrackX and localX <= scrollTrackX + scrollTrackW and localY >= handleY and localY <= handleY + handleH
            
            local handleCol = isHovered and Color(200, 50, 50, 255) or Color(155, 0, 0, 200)
            draw.RoundedBox(4, scrollTrackX, handleY, scrollTrackW, handleH, handleCol)
            surface.SetDrawColor(0, 0, 0, 255)
            surface.DrawOutlinedRect(scrollTrackX, handleY, scrollTrackW, handleH, 1)
            
            -- Store scrollbar bounds for click/drag handling
            self.ScrollBarBounds = {
                x = scrollTrackX,
                y = scrollTrackY,
                w = scrollTrackW,
                h = scrollTrackH,
                handleY = handleY,
                handleH = handleH
            }
        else
            self.ScrollBarBounds = nil
        end
        
        -- Scroll hint
        if self.MaxScroll > 0 and self.ScrollOffset < self.MaxScroll then
            draw.SimpleText("Scroll to read more", "HomigradFontMedium", w / 2, contentY + contentH - 8, Color(180, 180, 180, 180), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
        end
    end
end

function PANEL:OnMousePressed(mouseCode)
    if mouseCode == MOUSE_LEFT and self.ScrollBarBounds then
        local mx, my = gui.MousePos()
        local localX, localY = self:ScreenToLocal(mx, my)
        local sb = self.ScrollBarBounds
        
        -- Check if clicking on the handle
        if localX >= sb.x and localX <= sb.x + sb.w and localY >= sb.handleY and localY <= sb.handleY + sb.handleH then
            self.ScrollDragging = true
            self.ScrollDragOffset = localY - sb.handleY
        end
    end
end

function PANEL:OnMouseReleased(mouseCode)
    if mouseCode == MOUSE_LEFT then
        self.ScrollDragging = false
    end
end

-- Mouse wheel scrolling: the panel receives this callback while the cursor
-- is over it (mouse input is enabled), no input.GetMouseWheel polling needed
function PANEL:OnMouseWheeled(delta)
    if not self.MaxScroll or self.MaxScroll <= 0 then return end

    self.ScrollOffset = math.Clamp(self.ScrollOffset - delta * 30, 0, self.MaxScroll)
    return true
end

function PANEL:Think()
    if not self.StartTime then self.StartTime = RealTime() end
    local dt = FrameTime() * MOTD_CONFIG.AnimSpeed * 500
    
    if self.AnimState == 0 then
        local w, h = self:GetSize()
        h = math.Approach(h, self.TargetHeight, dt)
        self:SetSize(w, h)
        self:Center()
        if h >= self.TargetHeight then
            self.AnimState = 1
        end
    elseif self.AnimState == 1 then
        local w, h = self:GetSize()
        w = math.Approach(w, self.TargetWidth, dt)
        self:SetSize(w, h)
        self:Center()
        if w >= self.TargetWidth then
            self.AnimState = 2
            self.FullyOpenedTime = RealTime()
            self.btnClose:SetVisible(true)
            self.btnClose:SetSize(80, 80)
            self.btnClose:SetPos(self:GetWide() - 90, self:GetTall() - 90)
        end
    elseif self.AnimState == 2 then
        local elapsed = RealTime() - self.FullyOpenedTime
        local remaining = math.ceil(MOTD_CONFIG.CloseDelay - elapsed)
        
        if remaining > 0 then
            self.btnClose:SetText(tostring(remaining))
            self.CanClose = false
        else
            self.btnClose:SetText("X")
            self.CanClose = true
        end
        
        if self.TextIndex < #MOTD_CONFIG.Text then
            if RealTime() - self.LastCharTime > MOTD_CONFIG.TypeSpeed then
                self.TextIndex = self.TextIndex + 1
                self.DisplayedText = string.sub(MOTD_CONFIG.Text, 1, self.TextIndex)
                self.LastCharTime = RealTime()
            end
        end
        
        -- Scroll wheel handling
        -- (handled in PANEL:OnMouseWheeled)

        -- Handle scrollbar dragging
        if self.ScrollDragging and self.ScrollBarBounds then
            local mx, my = gui.MousePos()
            local _, localY = self:ScreenToLocal(mx, my)
            local sb = self.ScrollBarBounds
            local handleH = sb.handleH
            local newHandleY = math.Clamp(localY - self.ScrollDragOffset, sb.y, sb.y + sb.h - handleH)
            local ratio = (newHandleY - sb.y) / (sb.h - handleH)
            self.ScrollOffset = math.Clamp(ratio * self.MaxScroll, 0, self.MaxScroll)
        end
    end
end

vgui.Register("MCityMOTD", PANEL, "DFrame")

-- Open MOTD when player joins (initial spawn)
hook.Add("InitPostEntity", "OpenMCityMOTD", function()
    if not file.Exists("mcity/appearance.json", "DATA") then
        timer.Create("MCityMOTD_WaitForAppearance", 1, 0, function()
            if file.Exists("mcity/appearance.json", "DATA") then
                timer.Remove("MCityMOTD_WaitForAppearance")
                if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
                MCityMOTDFrame = vgui.Create("MCityMOTD")
            end
        end)
    else
        if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
        MCityMOTDFrame = vgui.Create("MCityMOTD")
    end
end)

-- Console command for testing
concommand.Add("mcity_motd_test", function()
    if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
    MCityMOTDFrame = vgui.Create("MCityMOTD")
end)

-- Chat command to reopen MOTD
local function OpenMOTDCommand(ply, text)
    if ply ~= LocalPlayer() then return end
    
    if string.lower(string.Trim(text)) == "!motd" then
        if IsValid(MCityMOTDFrame) then MCityMOTDFrame:Remove() end
        MCityMOTDFrame = vgui.Create("MCityMOTD")
        return true
    end
end

hook.Add("OnPlayerChat", "MCityMOTDChatCommand", function(ply, text)
    return OpenMOTDCommand(ply, text)
end)

-- Hook into Homigrad's custom chat system if available
hook.Add("HG_OnPlayerCommand", "MCityMOTDHGCommand", function(ply, textTable)
    if not textTable or not textTable[1] then return end
    return OpenMOTDCommand(ply, textTable[1])
end)
