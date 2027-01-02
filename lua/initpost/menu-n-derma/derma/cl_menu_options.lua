hg.settings = hg.settings or {}
hg.settings.tbl = hg.settings.tbl or {}

function hg.settings:AddOpt( strCategory, strConVar, strTitle, bDecimals, bString, category )
    self.tbl[strCategory] = self.tbl[strCategory] or {}
    self.tbl[strCategory][strConVar] = { strCategory, strConVar, strTitle, bDecimals or false, bString or false, category }
end

-- Table form for new options (used by the full-screen menu in cl_settings_menu.lua):
-- hg.settings:Add({ category = "Gameplay", convar = "hg_x", title = "X", desc = "Does X",
--                   type = "bool"|"int"|"float"|"string", min = 0, max = 10, decimals = 2, order = 1 })
-- Everything except category and convar is optional.
function hg.settings:Add( t )
    local typ = t.type
    local data = {
        t.category, t.convar, t.title or t.convar,
        typ == "float" or (t.decimals or 0) > 0,
        typ == "string",
        (typ == "float" or typ == "choice" or typ == "volume") and "int" or typ, -- old panel has no "float"/"choice"
    }
    data.choices = t.choices
    data.title = t.title
    data.desc = t.desc
    data.type = typ
    data.min = t.min
    data.max = t.max
    data.decimals = t.decimals
    data.order = t.order
    data.group = t.group
    data.mute = t.mute

    self.tbl[t.category] = self.tbl[t.category] or {}
    self.tbl[t.category][t.convar] = data
end
local hg_firstperson_death = CreateClientConVar("hg_firstperson_death", "0", true, false, "Toggle first-person death camera view", 0, 1)
local hg_font = CreateClientConVar("hg_font", "Bahnschrift", true, false, "change every text font to selected because ui customization is cool")
local hg_attachment_draw_distance = CreateClientConVar("hg_attachment_draw_distance", 0, true, nil, "distance to draw attachments", 0, 4096)

xbars = 17
ybars = 30

gradient_l = hg.GradMat("vgui/gradient-l")

local blur = Material("pp/blurscreen")
local blur2 = Material("effects/shaders/zb_blur" )
local sw, sh = ScrW(), ScrH()

local font = function() -- hg_coolvetica:GetBool() and "Coolvetica" or "Bahnschrift"
    local usefont = "Bahnschrift"

    if hg_font:GetString() != "" then
        usefont = hg_font:GetString()
    end

    return usefont
end

surface.CreateFont("ZCity_setiings_tiny", {
	font = font(),
	size = ScreenScale(7),
	weight = 100
})

surface.CreateFont("ZCity_setiings_fine", {
	font = font(),
	size = ScreenScale(10),
	weight = 100
})

surface.CreateFont("ZCity_setiings_category", {
	font = font(),
	size = ScreenScale(15),
	weight = 100
})


hg.settings:AddOpt("Gameplay","hg_old_notificate", "Old Notifications")
hg.settings:AddOpt("Gameplay","hg_cheats", "Enable Cheats")
hg.settings:AddOpt("Gameplay","hg_showthoughts", "Show thoughts")
hg.settings:AddOpt("Gameplay","hg_newthoughts", "New thoughts")
-- tips and prompts, each kind on its own (autorun/client/aa_frac_tips.lua)
if hg.settings.tbl["Gameplay"] then hg.settings.tbl["Gameplay"]["hg_hints"] = nil end
hg.settings:Add({ category = "Tips", convar = "hg_hints", title = "Show tips", type = "bool", order = 1, desc = "Off: no tips and no key prompts at all, whatever is set below. Every key still works." })
for i, o in ipairs(hg.TipGroups or {}) do
	hg.settings:Add({ category = "Tips", convar = "hg_tip_" .. o[1], title = o[2], type = "bool", order = 1 + i, desc = o[3] })
end
hg.settings:Add({ category = "Tips", convar = "hg_weapon_callout", title = "Weapon info box", type = "bool", order = 30, desc = "The box with name, calibre and damage next to a weapon on the floor." })
hg.settings:Add({ category = "Tips", convar = "hg_pickup_feedback", title = "Picked up and dropped", type = "bool", order = 31, desc = "The lines on the right side of the screen when you take or drop something." })
hg.settings:AddOpt("Gameplay","hg_bandage_minigame", "Bandage and tourniquet minigame (do it by hand yourself)")
hg.settings:AddOpt("UI","zchat_gifs", "Show GIFs that people link in the chat")
hg.settings:AddOpt("Gameplay","hg_gary", "Center weapon in fake")
hg.settings:AddOpt("Gameplay","hg_deathfadeout", "Death fade out")
-- hg_impactframes_reduced is created in homigrad/cl_impact_frames.lua
hg.settings:Add({ category = "UI", convar = "hg_impactframes_reduced", title = "Reduce impact frames", type = "bool",
    desc = "For people who are sensitive to light. A hit to your head no longer flashes: the picture only dims for a moment, and the bright flare is much fainter. To turn impact frames off completely, go to View." })
-- hg_death_style is created in homigrad/hud/cl_death_shatter.lua
hg.settings:Add({ category = "UI", convar = "hg_death_style", title = "Death screen",
    desc = "Cracked glass: your vision shatters and floods with light. Text: fade to black, your name gets crossed out. Death report: your round stats, killer and wounds are shown on a report screen in every mode, then fade out when you press space. Off: no death screen at all, it just goes black and fades to spectating.",
    type = "choice", min = 0, max = 3, choices = { { 0, "Cracked glass" }, { 1, "Text" }, { 2, "Death report" }, { 3, "Off" } } })
-- hg_death_report_detail is created in homigrad/hud/cl_death_report.lua
hg.settings:Add({ category = "UI", convar = "hg_death_report_detail", title = "Death screen detail",
    desc = "For the death report. Detailed: full medical wound descriptions. Simplified: shorter, plain-English descriptions that are easier to understand.",
    type = "choice", min = 0, max = 1, choices = { { 0, "Detailed" }, { 1, "Simplified" } } })
--hg_gary
--hg_deathfadeout
if not game.IsDedicated() then
	hg.settings:AddOpt("Server-side settings","hg_toughnpcs", "Tough npcs")
	if game.SinglePlayer() then -- (never on a server: cl_camera.lua)
		hg.settings:AddOpt("Server-side settings","hg_thirdperson", "Thirdperson (WIP)")
		hg.settings:AddOpt("Server-side settings","hg_legacycam", "Legacy camera")
	end
	hg.settings:AddOpt("Server-side settings","hg_ragdollcombat", "Ragdoll combat mode")
	hg.settings:AddOpt("Server-side settings","hg_movement_stamina_debuff", "Movement stamina debuff")
	hg.settings:AddOpt("Server-side settings","hg_furcity", "Furcity for everyone (players can also turn it on for themselves under UI)")
	hg.settings:AddOpt("Server-side settings","hg_appearance_access_for_all", "Appearance full access for all", nil, nil, "bool")
	hg.settings:AddOpt("Server-side settings","hg_healanims", "Heal & food animations")
	hg.settings:AddOpt("Server-side settings","hg_aimtoshoot", "Toggle DarkRP-like shooting system (aim to shoot): 0 - disabled; 1 - hipfire only; 2 - aiming only", nil, nil, "int")
	hg.settings:AddOpt("Server-side settings","hg_slings", "Sling system")
	hg.settings:AddOpt("Server-side settings","hg_allow_gopro", "Allow GoPro-like first-person camera")
	hg.settings:AddOpt("Server-side settings","hg_allow_gopro_pos", "Allow editing GoPro camera position")
	hg.settings:AddOpt("Server-side settings","hg_giveammomul", "Multiply given ammo for weapon spawned from spawnmenu")
	hg.settings:AddOpt("Server-side settings","hg_ixanims", "Toggle Helix-like animations on NPC models for players. Experimental")
	hg.settings:AddOpt("Server-side settings","hg_coolhands", "Give cool hands instead of default hands on spawn")
	hg.settings:AddOpt("Server-side settings","hg_loadcontent", "Toggle loading content to clients using 'resource.AddWorkshop' (need server restart to apply)")
    hg.settings:AddOpt("Server-side settings","homicide_traitoramount", "Homicide: Traitor Amount", nil, nil, "int")
end
--hg_appearance_access_for_all
--hg_furcity
--hg_legacycam
--hg_toughnpcs

hg.settings:AddOpt("Debug","hg_show_hitposmuzzle", "Show weapon hitpos")
hg.settings:AddOpt("Debug","hg_setzoompos", "Edit weapon zoompos, check console for results")
hg.settings:AddOpt("Debug","hg_show_hitbox", "Show hitboxes")

hg.settings:AddOpt("Performance","hg_potatopc", "Potato PC Mode")
hg.settings:AddOpt("Performance","hg_anims_draw_distance", "Animations Draw Distance", true, nil, "int")
hg.settings:AddOpt("Performance","hg_anim_fps", "Animations FPS", nil, nil, "int")
hg.settings:AddOpt("Performance","hg_attachment_draw_distance", "Attachment Draw Distance", true, nil, "int")
hg.settings:AddOpt("Performance","hg_maxsmoketrails", "Maximum Smoke Trails", nil, nil, "int")
hg.settings:AddOpt("Performance","hg_tpik_distance", "TPIK Render Distance", true, nil, "int")

-- (everything about blood is under Performance: cl_menu_performance.lua)

hg.settings:AddOpt("UI","hg_font", "Set Custom Font", false, true)
-- hg_roundend_cardstyle is read by homigrad/roundend/cl_roundend.lua
CreateClientConVar("hg_roundend_cardstyle", "0", true, false, "Round-end card look: 0 = polaroid, 1 = classic, 2 = card", 0, 2)
hg.settings:Add({ category = "UI", convar = "hg_roundend_cardstyle", title = "Round end cards",
    desc = "Polaroid: instant photos with the name written in marker. Classic: the paper cards with a form of stats. Card: a black playing card with your numbers.",
    type = "choice", min = 0, max = 2, choices = { { 0, "Polaroid" }, { 1, "Classic" }, { 2, "Card" } } })

hg.settings:AddOpt("Weapons","hg_weaponshotblur_enable", "Shooting Blur")
hg.settings:AddOpt("Weapons","hg_dynamic_mags", "Dynamic Ammo Inspect")
hg.settings:AddOpt("Weapons","hg_zoomsensitivity", "Scope sensitivity")
hg.settings:AddOpt("Weapons","hg_highpitchgunfire", "Toggle high pitched gunfire sounds inside buildings")

hg.settings:AddOpt("View","hg_firstperson_death", "First-Person Death")
hg.settings:AddOpt("View","hg_fov", "Field Of View")
hg.settings:AddOpt("View","hg_newspectate", "Smooth Spectator Camera")
hg.settings:AddOpt("View","hg_vanilla_death_hud", "Vanilla Death HUD")
hg.settings:AddOpt("View","hg_cshs_fake", "C'sHS Ragdoll Camera")
hg.settings:AddOpt("View","hg_gun_cam", "Gun Camera (ADMIN ONLY)")
hg.settings:AddOpt("View","hg_nofovzoom", "Disable/Enable FOV Zoom")
hg.settings:AddOpt("View","hg_realismcam", "Realism camera (shitty)")
hg.settings:AddOpt("View","hg_gopro", "GoPro camera")
-- hg_bodycam is created in homigrad/cl_gopro.lua
hg.settings:Add({ category = "View", convar = "hg_bodycam", title = "Police body cam", type = "bool",
    desc = "On: as police you see through the camera on your chest. Off: you see through your own eyes as usual." })
hg.settings:AddOpt("View","hg_gopro_lens", "GoPro: curved wide lens")
hg.settings:AddOpt("View","hg_gopro_overlay", "GoPro: recording text")
hg.settings:AddOpt("View","hg_impactframes", "Impact frames when your head is hit")
hg.settings:AddOpt("View","hg_newfakecam", "New fake camera")
hg.settings:AddOpt("View","hg_leancam_mul", "Lean camera mul", true, nil, "int")
hg.settings:AddOpt("View","hg_gun_cam", "Gun camera (WIP Admin only)")
--hg_hints
--hg_leancam_mul
  --hg_newfakecam
hg.settings:AddOpt("Sound","hg_dmusic", "Dynamic Music")
hg.settings:AddOpt("Sound","hg_quietshots", "Enable/Disable Quietshoot Sounds")

-- Shown in the settings tab only to players who unlocked the achievement; the
-- draw pass hides this category until hg.HasVGolovu() is true.
local who = { { 0, "Nobody" }, { 1, "Only me" }, { 2, "Everybody near" } }
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_effect", title = "Headshot effect", type = "bool", order = 1,
    desc = "All of it on or off." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_sound", title = "Who hears it", type = "choice", order = 2, choices = who,
    desc = "The sound of your headshots. Everybody near: it plays where it happened, for people close enough to hear it." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_look", title = "Who sees it", type = "choice", order = 3, choices = who,
    desc = "The icon over the head. Set it to nobody to keep only the sound." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_volume", title = "Volume", type = "float", min = 0, max = 1, order = 4,
    desc = "How loud it is for you, yours and everybody else's." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_others", title = "Headshots of other people", type = "bool", order = 5,
    desc = "Hear and see it when somebody else gets one." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_size", title = "Size of the icon", type = "float", min = 0.4, max = 3, decimals = 1, order = 6,
    desc = "1 is the normal size." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_time", title = "How long the icon stays", type = "float", min = 0.5, max = 4, decimals = 1, order = 7,
    desc = "In seconds." })
hg.settings:Add({ category = "v golovu", convar = "hg_vgolovu_far", title = "Same size from far away", type = "bool", order = 8,
    desc = "The icon does not shrink with the distance, so you can read it on a long shot." })


function hg.CreateCategory(ctgName, ParentPanel, yPos)
    local pppanel = vgui.Create('DPanel', ParentPanel)
    pppanel:SetSize(ParentPanel:GetWide() / 1.05, ParentPanel:GetTall() * 0.07)
    pppanel:SetPos(ParentPanel:GetWide() / 2 -pppanel:GetWide() / 2, yPos)
    --pppanel:SetText(ctgName)
    pppanel.Paint = function(self,w,h)
        surface.SetDrawColor(60,60,60,145)
        surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(42, 42, 42, 184)
		surface.DrawRect(0, h-5, w, 5)
    
        draw.SimpleText(ctgName, 'ZCity_setiings_category', w / 2, h / 2, color3, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    
    return pppanel
end

function hg.GetConVarType(convar)
    local stringv = convar:GetString()
    local floatVal = convar:GetFloat()
    local intVal = convar:GetInt()
    local boolVal = convar:GetBool()

    if (stringv == '0' and not boolVal) or (stringv == '1' and boolVal) then
        return 'bool'
    end

    if tonumber(stringv) and math.floor(stringv) == floatVal then
        if intVal == floatVal then
            return "int"
        end
    end

    return "string"
end

local function SetConVarValue(convar, value)
    if not convar then
        return
    end

    local name = convar.GetName and convar:GetName()
    if not name or name == "" then
        return
    end

    if isbool(value) then
        RunConsoleCommand(name, value and "1" or "0")
        return
    end

    RunConsoleCommand(name, tostring(value))
end

local clr_1 = Color(255,255,255,104)
local clr_2 = Color(122,122,122,104)
local clr_3 = Color(28,28,28)
local clr_4 = Color(0, 0, 0, 30)
local clr_5 = Color(30, 29, 29, 30)
local clr_6 = Color(255, 255, 255, 100)
local clr_7 = Color(255, 255, 255, 200)
local clr_8 = Color(70, 130, 180)
function hg.CreateButton(buttonData, convarName, ParentPanel, yPos)
    local convar = GetConVar(convarName)

    if not convar then 
        return 
    end
    local pppanel = vgui.Create('DPanel', ParentPanel)
    pppanel:SetSize(ParentPanel:GetWide()/1.05, ParentPanel:GetTall()/15)
    pppanel:SetPos(ParentPanel:GetWide()/2-pppanel:GetWide()/2, yPos)
    
    surface.SetFont('ZCity_setiings_fine')
    local width2, height2 = surface.GetTextSize(buttonData[3])
    
    convarType = buttonData[6] or hg.GetConVarType(convar)
    pppanel.Paint = function(self,w,h)
        surface.SetDrawColor(43, 43, 43,145)
        surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(47, 47, 47,145)
		surface.DrawRect(0, h-3, w, 3)
        
        draw.SimpleText(buttonData[3], 'ZCity_setiings_fine', 30, h / 2 -height2/2.5, clr_1, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(convar:GetHelpText(), 'ZCity_setiings_tiny', 30, h / 2+height2/2, clr_2, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if convarType == 'bool' then
        local toggle = vgui.Create('DButton', pppanel)
        toggle:SetSize(pppanel:GetWide() / 18, pppanel:GetTall() / 2)

        
        toggle:SetPos(pppanel:GetWide() - toggle:GetWide()*1.4 - pppanel:GetWide() / 20, pppanel:GetTall() / 2 - toggle:GetTall() / 2)
        toggle:SetText('')
        
        local animProgress = convar:GetBool() and 1 or 0
        local targetProgress = animProgress
        
        function toggle:Paint(w, h)
            if animProgress ~= targetProgress then
                animProgress = Lerp(FrameTime() * 8, animProgress, targetProgress)
            end
            
            local bgColor = Color(
                Lerp(animProgress, 180, 80),  
                Lerp(animProgress, 30, 120),  
                Lerp(animProgress, 30, 50)   
            )
            
            local shadowColor = Color(0, 0, 0, Lerp(animProgress, 150, 40))
            surface.SetDrawColor(clr_3)
            draw.RoundedBox(0, 0, 0, w, h, clr_3)
            
            surface.SetDrawColor(clr_5)
            draw.RoundedBox(0, 2, 2, w - 4, h - 4, clr_4)
            
            local slsize = h - 12
            local slPos = Lerp(animProgress, 6, w - slsize - 6)
            surface.SetDrawColor(bgColor)
            draw.RoundedBox(0, slPos, 6, slsize, slsize, bgColor)
            surface.SetDrawColor(shadowColor)
            surface.DrawRect(slPos, slsize+4, slsize, 3)
    
            surface.SetDrawColor(clr_6)
        end
        
        function toggle:DoClick()
            if convar then
                local newValue = not convar:GetBool()
                SetConVarValue(convar, newValue)

                surface.PlaySound('glide/headlights_on.wav')
                targetProgress = newValue and 1 or 0
            end
        end
        
    elseif convarType == 'int' then
        local slider = vgui.Create('DNumSlider', pppanel)
        slider:SetSize(280, 30)
        slider:SetPos(pppanel:GetWide() - 300, pppanel:GetTall() / 2 - 15)
        slider:SetText('')
        
        local min = convar:GetMin() or 0
        local max = convar:GetMax() or 100
        local decimals = buttonData[4] and 2 or 0
        
        slider:SetMin(min)
        slider:SetMax(max)
        slider:SetDecimals(decimals)
        slider:SetValue(decimals > 0 and convar:GetFloat() or convar:GetInt())
        
        function slider:OnValueChanged(val)
            if convar then
                SetConVarValue(convar, decimals > 0 and math.Round(val, decimals) or math.Round(val))
            end
        end
        
        local valueLabel = vgui.Create('DLabel', pppanel)
        valueLabel:SetPos(pppanel:GetWide() - 350, pppanel:GetTall() / 2 - 8)
        valueLabel:SetSize(50, 20)
        valueLabel:SetText(convar:GetInt())
        valueLabel:SetTextColor(clr_7)
        valueLabel:SetFont('ZCity_setiings_tiny')
        
        slider.Think = function()
            if convar then
                valueLabel:SetText(convar:GetInt())
            end
        end
        
    elseif convarType == 'string' then
        local textEntry = vgui.Create('DTextEntry', pppanel)
        textEntry:SetSize(pppanel:GetWide()/8, pppanel:GetTall()/2)
        textEntry:SetPos(pppanel:GetWide()-pppanel:GetWide()/8-20, pppanel:GetTall()/2-textEntry:GetTall()/2)
        textEntry:SetText(convar:GetString())
        textEntry:SetUpdateOnType(true) 
        textEntry:SetFont('ZCity_Tiny')
        
    
        textEntry.Paint = function(self, w, h)
            surface.SetDrawColor(30, 30, 30, 255)
            surface.DrawRect(0, 0, w, h)
            surface.SetDrawColor(60, 60, 60, 255)
            surface.DrawOutlinedRect(0, 0, w, h)
            
            self:DrawTextEntryText(color_white, clr_8, color_white)
        end
        
        function textEntry:OnValueChange(val)
            if convar then
                SetConVarValue(convar, val)
            end
        end
    end
    
    return pppanel
end

function hg.DrawSettings(ParentPanel)
    ParentPanel:SetAlpha(0)
    ParentPanel.Paint = function(self,w,h)

        surface.SetDrawColor(28,28,28,255)
        surface.DrawRect(0, 0, w, h)

        surface.SetDrawColor(107, 107, 107,20)

        for i = 1, (ybars + 1) do
            surface.DrawRect((sw / ybars) * i - (CurTime() * 30 % (sw / ybars)), 0, ScreenScale(1), sh)
        end

        for i = 1, (xbars + 1) do
            surface.DrawRect(0, (sh / xbars) * (i - 1) + (CurTime() * 30 % (sh / xbars)), sw, ScreenScale(1))
        end

        local border_size = ScreenScale(2)

        surface.SetDrawColor(0, 0, 0)
        surface.SetMaterial(gradient_l)
        surface.DrawTexturedRect(0, 0, border_size, sh)
		surface.SetMaterial(blur)
        surface.SetDrawColor(28,28,28,208)
        surface.DrawRect(0, 0, w, h)
    end
    hg.DrawBlur(ParentPanel, 5)
    ParentPanel:AlphaTo(255,0.15,0)
    local pppanel3 = vgui.Create('DScrollPanel', ParentPanel)
    pppanel3:SetSize(ParentPanel:GetWide(), ParentPanel:GetTall())
    pppanel3:SetPos(0,0)
    --pppanel3:SetAlpha(0)
    pppanel3.Paint = function()end
    -- 🥴 <- лучший смайлик

    local yOffset = pppanel3:GetTall()/100

    for categoryName, categoryTable in pairs(hg.settings.tbl) do
        if categoryName == "v golovu" and not (hg.HasVGolovu and hg.HasVGolovu()) then
            continue
        end
        local category = hg.CreateCategory(categoryName, pppanel3, yOffset)
        yOffset = yOffset + category:GetTall() + 12
        for convarName, settingData in pairs(categoryTable) do
            local vbv = hg.CreateButton(settingData,convarName,pppanel3,yOffset)
            if not vbv then continue end
            yOffset = yOffset + (vbv:GetTall()) + 12
        end
    end
    local pppanel23 = vgui.Create('DPanel', pppanel3)
    pppanel23:SetSize(0, 0)
    pppanel23:SetPos(0,yOffset+12)
end
hg.settings:Add({ category = "View", convar = "mh_static", title = "Execution static", desc = "Video static while an execution plays. It flickers: turn it down or off if that bothers you.", type = "float", min = 0, max = 1, decimals = 2 })
hg.settings:Add({ category = "View", convar = "mh_camera", title = "Executions in third person", desc = "Filmed from outside, another angle with every blow. Off, you see them through your own eyes.", type = "bool" })
hg.settings:Add({ category = "View", convar = "mh_static_sound", title = "Execution static noise", desc = "The hiss that comes with it.", type = "bool" })
hg.settings:Add({ category = "View", convar = "hg_fall_effects", title = "Deadly fall effects", desc = "What you see while you fall to your death. 0 turns it off.", type = "float", min = 0, max = 1, decimals = 2 })
