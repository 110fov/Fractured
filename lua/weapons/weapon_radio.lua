if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bigconsumable"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.PrintName = "Radio"
SWEP.Instructions = "Oh boy..."
SWEP.Author = "Deka"
SWEP.Category = "ZCity Other"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/props/cs_office/radio.mdl"
SWEP.IconOverride = "vgui/wep_jack_hmcd_walkietalkie"
SWEP.HoldType = "slam"
SWEP.WorkWithFake = true
SWEP.UseCustomWorldModel = true
SWEP.offsetVec = Vector(3.5, -8, 1)
SWEP.offsetAng = Angle(180, 0, 0)
SWEP.holsteredBone = "ValveBiped.Bip01_Spine2"
SWEP.holsteredPos = Vector(-6, -3, 0)
SWEP.holsteredAng = Angle(0, 90, 90)
SWEP.shouldntDrawHolstered = false

playingents = playingents or {}

function SWEP:Initialize() self:SetHoldType(self.HoldType) end

function SWEP:SetupDataTables()
    self:NetworkVar("String", 1, "TextureURL")
    if SERVER then self:SetTextureURL("") end
end

if SERVER then
    util.AddNetworkString("RadioURLInput")
    util.AddNetworkString("PlayRadioSound")
    util.AddNetworkString("RadioChangeValue")
    util.AddNetworkString("RadioChangeVolume")
    util.AddNetworkString("RadioPause")
    util.AddNetworkString("RadioStop")
    util.AddNetworkString("RadioLooping")
    util.AddNetworkString("paint_radio")
end

function SWEP:PrimaryAttack()
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) then return end
    net.Start("RadioURLInput")
    net.WriteEntity(self)
    net.Send(ply)
end

function SWEP:SecondaryAttack()
    if CLIENT then return end
    local ply = self:GetOwner()
    if not IsValid(ply) then return end
    net.Start("RadioStop")
    net.WriteEntity(self)
    net.Send(ply)
end

hook.Add("NetworkEntityCreated", "RadioWeaponRestore", function(ent)
    if playingents[ent:EntIndex()] then
        local tbl = playingents[ent:EntIndex()]
        timer.Simple(0.2,function()
            if ent.PlayURL then ent:PlayURL(tbl[2],CurTime()-tbl[1]) end
        end)
    end
end)

if SERVER then
    net.Receive("RadioURLInput", function(_, ply)
        local ent = net.ReadEntity()
        local url = net.ReadString()
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("PlayRadioSound")
        net.WriteString(url)
        net.WriteInt(ent:EntIndex(),32)
        net.Broadcast()
    end)

    net.Receive("paint_radio", function(_, ply)
        local ent = net.ReadEntity()
        local url = net.ReadString()
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        ent:SetTextureURL(url)
        net.Start("paint_radio")
        net.WriteString(url)
        net.WriteEntity(ent)
        net.Broadcast()
    end)

    net.Receive("RadioChangeValue", function(_, ply)
        local val = net.ReadFloat()
        local index = net.ReadInt(32)
        local ent = Entity(index)
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("RadioChangeValue")
        net.WriteFloat(val)
        net.WriteInt(index,32)
        net.Broadcast()
    end)

    net.Receive("RadioChangeVolume", function(_, ply)
        local val = net.ReadFloat()
        local index = net.ReadInt(32)
        local ent = Entity(index)
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("RadioChangeVolume")
        net.WriteFloat(val)
        net.WriteInt(index,32)
        net.Broadcast()
    end)

    net.Receive("RadioPause", function(_, ply)
        local bool = net.ReadBool()
        local ent = net.ReadEntity()
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("RadioPause")
        net.WriteBool(bool)
        net.WriteInt(ent:EntIndex(),32)
        net.Broadcast()
    end)

    net.Receive("RadioLooping", function(_, ply)
        local bool = net.ReadBool()
        local ent = net.ReadEntity()
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("RadioLooping")
        net.WriteBool(bool)
        net.WriteInt(ent:EntIndex(),32)
        net.Broadcast()
    end)

    net.Receive("RadioStop", function(_, ply)
        local ent = net.ReadEntity()
        if not IsValid(ent) or ent:GetClass() ~= "weapon_radio" then return end
        if ent:GetOwner() ~= ply then return end
        net.Start("RadioStop")
        net.WriteInt(ent:EntIndex(),32)
        net.Broadcast()
    end)
end

if CLIENT then
    net.Receive("RadioChangeValue", function()
        local val = net.ReadFloat()
        local index = net.ReadInt(32)
        if playingents[index] then
            if IsValid(playingents[index][3]) and not playingents[index][3]:IsBlockStreamed() then
                playingents[index][3]:SetTime(val)
            end
        end
    end)

    net.Receive("RadioChangeVolume", function()
        local val = net.ReadFloat()
        local index = net.ReadInt(32)
        if playingents[index] then
            if IsValid(playingents[index][3]) then
                playingents[index][5] = val
            end
        end
    end)

    net.Receive("RadioPause", function()
        local val = net.ReadBool()
        local index = net.ReadInt(32)
        if playingents[index] and IsValid(playingents[index][3]) then
            if val then playingents[index][3]:Pause() else playingents[index][3]:Play() end
        end
    end)

    net.Receive("RadioStop", function()
        local index = net.ReadInt(32)
        if playingents[index] and IsValid(playingents[index][3]) then
            playingents[index][3]:Stop()
            playingents[index][3] = nil
        end
    end)

    net.Receive("RadioLooping", function()
        local val = net.ReadBool()
        local index = net.ReadInt(32)
        if playingents[index] and IsValid(playingents[index][3]) then
            playingents[index][3]:EnableLooping(val)
        end
    end)
end

function SWEP:PlayURL(url,timespend)
    timespend = timespend or 0
    if IsValid(self.sound) then self.sound:Stop() end
    sound.PlayURL(url, "3d noblock", function(station)
        if IsValid(station) then
            self.sound = station
            self.sound:SetPos(self:GetOwner():GetPos())
            self.sound:Play()
            if not station:IsBlockStreamed() then self.sound:SetTime(timespend) end
            playingents[self:EntIndex()] = playingents[self:EntIndex()] or {}
            playingents[self:EntIndex()][3] = station
        end
    end)
end

if CLIENT then
    local frame
    local red = Color(150,0,0)
    net.Receive("RadioURLInput", function()
        if IsValid(frame) then return end
        local ent = net.ReadEntity()
        frame = vgui.Create("ZFrame")
        frame:SetSize(400, 350)
        frame:SetPos(ScrW() / 2 - frame:GetWide() / 2,ScrH() + 500)
        frame:SetTitle(playingents[ent:EntIndex()] and ("Radio: In playing...") or "Radio")
        frame:MakePopup()
        frame:SetAlpha(0)
        frame.OnClose = function() frame = nil end
        frame:MoveTo(ScrW() / 2 - frame:GetWide() / 2, ScrH() / 2 - frame:GetTall() / 2, 0.5, 0, 0.3)
        frame:AlphaTo(255, 0.2, 0.1)

        local urlEntryBG = vgui.Create("DPanel", frame)
        urlEntryBG:Dock(TOP)
        urlEntryBG:DockMargin(5,5,5,2.5)
        urlEntryBG:SetSize(50,45)
        function urlEntryBG:Paint(w,h) self.a = Lerp(0.1,self.a or 100,self:IsHovered() and 255 or 150) draw.RoundedBox(0,0,0,w,h,Color(red.r,red.g,red.b,self.a)) surface.SetDrawColor(color_black) surface.DrawOutlinedRect(0,0,w,h,2.5) end

        local urlEntry = vgui.Create("DTextEntry", urlEntryBG)
        urlEntry:Dock(FILL)
        urlEntry:SetTextColor(Color(255,255,255))
        urlEntry:SetPlaceholderText("Enter URL here")
        urlEntry:SetPaintBackground(false)
        urlEntry.OnEnter = function()
            net.Start("RadioURLInput")
            net.WriteEntity(ent)
            net.WriteString(urlEntry:GetValue())
            net.SendToServer()
            frame:Close()
        end

        local controlsPanel = vgui.Create("DPanel", frame)
        controlsPanel:Dock(TOP)
        controlsPanel:DockMargin(5,5,5,2.5)
        controlsPanel:SetSize(50,45)

        local playButton = vgui.Create("DButton", controlsPanel)
        playButton:SetText("Play")
        playButton:Dock(LEFT)
        playButton:DockMargin(1,2,1,2)
        playButton:SetSize(370/4,45)
        playButton:SetTextColor(Color(255,255,255))
        playButton.DoClick = function()
            net.Start("RadioURLInput")
            net.WriteEntity(ent)
            net.WriteString(urlEntry:GetValue())
            net.SendToServer()
            frame:Close()
        end
        function playButton:Paint(w,h) self.a = Lerp(0.1,self.a or 100,self:IsHovered() and 255 or 150) draw.RoundedBox(0,0,0,w,h,Color(red.r,red.g,red.b,self.a)) surface.SetDrawColor(color_black) surface.DrawOutlinedRect(0,0,w,h,2.5) end

        local stopButton = vgui.Create("DButton", controlsPanel)
        stopButton:SetText("Stop")
        stopButton:Dock(RIGHT)
        stopButton:DockMargin(1,2,1,2)
        stopButton:SetSize(370/4,45)
        stopButton:SetTextColor(Color(255,255,255))
        stopButton.DoClick = function()
            net.Start("RadioStop")
            net.WriteEntity(ent)
            net.SendToServer()
            frame:Close()
        end
        function stopButton:Paint(w,h) self.a = Lerp(0.1,self.a or 100,self:IsHovered() and 255 or 150) draw.RoundedBox(0,0,0,w,h,Color(red.r,red.g,red.b,self.a)) surface.SetDrawColor(color_black) surface.DrawOutlinedRect(0,0,w,h,2.5) end

        local loopButton = vgui.Create("DButton", controlsPanel)
        loopButton:SetText("Looping")
        loopButton:Dock(RIGHT)
        loopButton:DockMargin(1,2,1,2)
        loopButton:SetSize(370/4,45)
        loopButton:SetTextColor(Color(255,255,255))
        loopButton.DoClick = function()
            local snd = playingents[ent:EntIndex()] and playingents[ent:EntIndex()][3]
            net.Start("RadioLooping")
            net.WriteBool(IsValid(snd) and not snd:IsLooping() or false)
            net.WriteEntity(ent)
            net.SendToServer()
            frame:Close()
        end
        function loopButton:Paint(w,h) self.a = Lerp(0.1,self.a or 100,self:IsHovered() and 255 or 150) draw.RoundedBox(0,0,0,w,h,Color(red.r,red.g,red.b,self.a)) surface.SetDrawColor(color_black) surface.DrawOutlinedRect(0,0,w,h,2.5) end

        local pauseButton = vgui.Create("DButton", controlsPanel)
        pauseButton:SetText("Pause")
        pauseButton:Dock(FILL)
        pauseButton:DockMargin(1,2,1,2)
        pauseButton:SetSize(370/4,45)
        pauseButton:SetTextColor(Color(255,255,255))
        pauseButton.DoClick = function()
            local snd = playingents[ent:EntIndex()] and playingents[ent:EntIndex()][3]
            net.Start("RadioPause")
            net.WriteBool(IsValid(snd) and snd:GetState() ~= GMOD_CHANNEL_PAUSED or false)
            net.WriteEntity(ent)
            net.SendToServer()
            frame:Close()
        end
        function pauseButton:Paint(w,h) self.a = Lerp(0.1,self.a or 100,self:IsHovered() and 255 or 150) draw.RoundedBox(0,0,0,w,h,Color(red.r,red.g,red.b,self.a)) surface.SetDrawColor(color_black) surface.DrawOutlinedRect(0,0,w,h,2.5) end

        if playingents[ent:EntIndex()] and IsValid(playingents[ent:EntIndex()][3]) then
            local timeSlider = vgui.Create("DNumSlider", frame)
            timeSlider:Dock(TOP)
            timeSlider:DockMargin(10,0,5,0)
            timeSlider:SetSize(50,45)
            timeSlider:SetText("Time slider")
            timeSlider:SetMin(0)
            timeSlider:SetMax(playingents[ent:EntIndex()][3]:GetLength())
            timeSlider:SetDecimals(2)
            timeSlider:SizeToContents()
            timeSlider.isedited = false
            timeSlider.OnValueChanged = function(self,val)
                if playingents[ent:EntIndex()][3]:IsBlockStreamed() then return end
                if self:IsEditing() then
                    timeSlider.isedited = true
                    playingents[ent:EntIndex()][3]:SetTime(val)
                else
                    if timeSlider.isedited then
                        net.Start("RadioChangeValue")
                        net.WriteFloat(val)
                        net.WriteInt(ent:EntIndex(),32)
                        net.SendToServer()
                        timeSlider.isedited = false
                    end
                end
            end
            playingents[ent:EntIndex()][4] = timeSlider
            timeSlider:SetValue(playingents[ent:EntIndex()][3]:GetTime())
        end

        if playingents[ent:EntIndex()] and IsValid(playingents[ent:EntIndex()][3]) then
            local volSlider = vgui.Create("DNumSlider", frame)
            volSlider:Dock(TOP)
            volSlider:DockMargin(10,0,5,0)
            volSlider:SetSize(50,45)
            volSlider:SetText("Volume slider")
            volSlider:SetMin(0)
            volSlider:SetMax(200)
            volSlider:SetDecimals(0)
            volSlider:SizeToContents()
            volSlider.isedited = false
            volSlider.OnValueChanged = function(self,val)
                if self:IsEditing() then
                    volSlider.isedited = true
                    playingents[ent:EntIndex()][3]:SetVolume(val/100)
                    playingents[ent:EntIndex()][5] = val/100
                else
                    if volSlider.isedited then
                        net.Start("RadioChangeVolume")
                        net.WriteFloat(val/100)
                        net.WriteInt(ent:EntIndex(),32)
                        net.SendToServer()
                        volSlider.isedited = false
                    end
                end
            end
            volSlider:SetValue(playingents[ent:EntIndex()][3]:GetVolume()*100)
        end
    end)
end

function SWEP:DrawWorldModel() end
function SWEP:DrawWorldModel2()
    self.model = IsValid(self.model) and self.model or ClientsideModel(self.WorldModel)
    local WorldModel = self.model
    local owner = hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(self:GetOwner()) or self:GetOwner()
    WorldModel:SetNoDraw(true)
    WorldModel:SetModelScale(self.ModelScale or 1)
    if IsValid(owner) then
        local active = IsValid(self:GetOwner()) and self:GetOwner():GetActiveWeapon() == self
        local offsetVec = active and self.offsetVec or self.holsteredPos
        local offsetAng = active and self.offsetAng or self.holsteredAng
        local bone = active and "ValveBiped.Bip01_R_Hand" or self.holsteredBone
        local boneid = owner:LookupBone(bone)
        if not boneid then return end
        local matrix = owner:GetBoneMatrix(boneid)
        if not matrix then return end
        local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
        WorldModel:SetPos(newPos)
        WorldModel:SetAngles(newAng)
        WorldModel:SetupBones()
    else
        WorldModel:SetPos(self:GetPos())
        WorldModel:SetAngles(self:GetAngles())
    end
    WorldModel:DrawModel()
end

function SWEP:Think()
    if CLIENT then
        local view = render.GetViewSetup()
        if playingents[self:EntIndex()] and IsValid(playingents[self:EntIndex()][3]) then
            playingents[self:EntIndex()][3]:SetPos(self:GetOwner():GetPos())
            if self:GetOwner():GetPos():Distance(view.origin) > 1000 then
                playingents[self:EntIndex()][3]:SetVolume(0)
            else
                playingents[self:EntIndex()][3]:SetVolume(playingents[self:EntIndex()][5] or 1)
            end
        end
    end
end

local lang1, lang2 = Angle(0, -10, 0), Angle(0, 10, 0)
function SWEP:Animation()
    local hold = self.GetHolding and self:GetHolding() or 0
    self:BoneSet("r_upperarm", vector_origin, Angle(-10, -6 - hold / 2, 55))
    self:BoneSet("r_forearm", vector_origin, Angle(-20, -8 - hold / 2.5, -12 - hold / 1.5))
    self:BoneSet("l_upperarm", vector_origin, lang1)
    self:BoneSet("l_forearm", vector_origin, lang2)
end

function SWEP:OnRemove()
    if CLIENT then playingents[self:EntIndex()] = nil end
    if self.sound and IsValid(self.sound) then self.sound:Stop() self.sound = nil end
end
SWEP.HoldPos = Vector(1,0,2)
SWEP.HoldAng = Angle(0,0,0)
SWEP.HoldClampMax = 50
SWEP.HoldClampMin = -50
SWEP.setlh = false
SWEP.setrh = true
