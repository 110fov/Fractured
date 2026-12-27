local MODE = MODE
local vgui_color_main = Color(150, 80, 0, 255)
local vgui_color_warning = Color(150, 0, 0, 255)
local vgui_color_bg = Color(50, 50, 50, 255)
local vgui_color_ready = Color(0, 150, 50, 255)
local vgui_color_notready = Color(0, 50, 0, 255)
local vgui_color_text_main = Color(150, 50, 0, 255)
local vgui_color_text_shadow = Color(0, 0, 0, 255)

local mat_gradientdown = hg.GradMat("vgui/gradient_down")

local function draw_shadow_text(text, cx, cy)
	draw.DrawText(text, "HomigradFontMedium", cx + 1, cy + 1, vgui_color_text_shadow, TEXT_ALIGN_CENTER)
	draw.DrawText(text, "HomigradFontMedium", cx, cy, vgui_color_text_main, TEXT_ALIGN_CENTER)
end

local vector_one = Vector(1, 1, 1)

local function draw_RotatedText(text, font, x, y, color, ang, scale)
	render.PushFilterMag(TEXFILTER.ANISOTROPIC)
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)

	local m = Matrix()
	
	m:Translate(Vector(x, y, 0))
	m:Rotate(Angle(0, ang, 0))
	m:Scale(vector_one * (scale or 1))

	surface.SetFont(font)
	
	local w, h = surface.GetTextSize(text)

	m:Translate(Vector(-w / 2, -h / 2, 0))

	cam.PushModelMatrix(m, true)
		draw.DrawText(text, font, 0, 0, color)
	cam.PopModelMatrix()

	render.PopFilterMag()
	render.PopFilterMin()
end

hook.Add("HUDPaint", "HMCD_SubRoles_Abilities", function()
	local ply = LocalPlayer()
	local aim_ent, other_ply, trace = MODE.GetPlayerTraceToOther(ply)
	local after_text_offset = 5
	local y_offset = 30
	y_offset = y_offset + ScreenScale(15)
	
	surface.SetFont("HomigradFontMedium")
	
	if(ply:Alive())then
		if(ply.isTraitor)then
			if(ply.SubRole == "traitor_infiltrator")then
				local text = "(HOLD)[ALT + E] Break Neck"
				local tw, th = surface.GetTextSize(text)
				local cx, cy = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
				cy = cy + y_offset
				
				if((IsValid(aim_ent) and other_ply and MODE.CanPlayerBreakOtherNeck(ply, aim_ent)) or ply.Ability_NeckBreak)then
					draw_shadow_text(text, cx, cy)
					
					if(ply.Ability_NeckBreak)then
						local frac = ply.Ability_NeckBreak.Progress / 100
						
						surface.SetDrawColor(vgui_color_text_main)
						surface.DrawRect(cx - tw / 2, cy, tw * frac, th)
					end
				
					y_offset = y_offset + th + after_text_offset
				end
				
				if(IsValid(aim_ent))then
					if(aim_ent:IsRagdoll())then
						local text = "[ALT + R] Exchange Appearances"
						local tw, th = surface.GetTextSize(text)
						local cx, cy = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
						
						draw_shadow_text(text, cx, cy + y_offset)
						
						y_offset = y_offset + th + after_text_offset
					end
				end
			end
			
			if(ply.SubRole == "traitor_assasin" or ply.PlayerClassName == "sc_infiltrator")then
				local aim_ent, other_ply, trace = MODE.GetPlayerTraceToOther(ply, nil, MODE.DisarmReach)
				local text = "(HOLD)[ALT + E] Disarm"
				local tw, th = surface.GetTextSize(text)
				local cx, cy = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
				cy = cy + y_offset
				
				if((IsValid(aim_ent) and other_ply and MODE.CanPlayerDisarmOtherPly(ply, other_ply, MODE.DisarmReach) and MODE.CanPlayerDisarmOther(ply, aim_ent, MODE.DisarmReach)) or ply.Ability_Disarm)then
					draw_shadow_text(text, cx, cy)
					
					if(ply.Ability_Disarm)then
						local frac = ply.Ability_Disarm.Progress / 100
						
						surface.SetDrawColor(vgui_color_text_main)
						surface.DrawRect(cx - tw / 2, cy, tw * frac, th)
					end
					
					y_offset = y_offset + th + after_text_offset
				end
			end
			
			if(ply.SubRole == "traitor_chemist")then
				local after_side_bar_offset = 5
				local bar_border = 5
				local bar_width = ScreenScale(20)
				local bar_height = ScreenScale(80)
				local bar_y = (ScrH() - bar_height) / 2
				local bar_x = ScrW() - after_side_bar_offset
				ply.PassiveAbility_ChemicalAccumulation = ply.PassiveAbility_ChemicalAccumulation or {}
				ply.PassiveAbility_VGUI_ChemicalAccumulation = ply.PassiveAbility_VGUI_ChemicalAccumulation or {}
				
				for chemical_name, amt in pairs(ply.PassiveAbility_ChemicalAccumulation) do
					ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name] = ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name] or 0
					ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name] = Lerp(FrameTime() * 3, ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name], amt)
					if(ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name] > 0.1)then
						surface.SetDrawColor(vgui_color_bg)
						surface.DrawRect(bar_x - bar_width, bar_y, bar_width, bar_height)
						
						local frac = math.min(ply.PassiveAbility_VGUI_ChemicalAccumulation[chemical_name] / 100, 1)
						local y_end = bar_y + bar_border + bar_height - bar_border * 2
						local y_start = y_end - ((bar_height - bar_border * 2) * frac)
						local height = y_end - y_start
						
						surface.SetDrawColor(vgui_color_main)
						surface.DrawRect(bar_x - bar_width + bar_border, y_start, bar_width - bar_border * 2, height)
						
						render.SetScissorRect(bar_x - bar_width + bar_border, y_start, bar_x - bar_border, y_start + height, true)
							surface.SetDrawColor(vgui_color_warning)
							surface.SetMaterial(mat_gradientdown)
							surface.DrawTexturedRect(bar_x - bar_width + bar_border, bar_y + bar_border, bar_width - bar_border * 2, bar_height - bar_border * 2)
						render.SetScissorRect(0, 0, 0, 0, false)
						
						local tcx, tcy = bar_x - bar_width / 2, bar_y + bar_height / 2
						
						draw_RotatedText(chemical_name, "HomigradFontMedium", tcx, tcy, vgui_color_text_shadow, 90, 1)
						
						bar_x = bar_x - bar_width - after_side_bar_offset
					end
				end
			end
		end
		
		-- Disguised mode: everyone can swap appearances (WALK + R on a ragdoll,
		-- sv_disguised.lua), so everyone gets the infiltrator's exchange prompt -
		-- the exact same one subrole infiltrators see above.
		if(MODE.Type == "disguised" and not (ply.isTraitor and (ply.SubRole == "traitor_infiltrator")))then
			if(IsValid(aim_ent) and aim_ent:IsRagdoll())then
				local text = "[ALT + R] Exchange Appearances"
				local tw, th = surface.GetTextSize(text)
				local cx, cy = trace.HitPos:ToScreen().x, trace.HitPos:ToScreen().y
				
				draw_shadow_text(text, cx, cy + y_offset)
				
				y_offset = y_offset + th + after_text_offset
			end
		end
		
		--\\Professions
		
		--//
	end
end)


--// Я ебал это делать

surface.CreateFont("TraitorPanelTitle", {
	font = "coolvetica",
	size = 22,
	weight = 500,
	antialias = true
})

surface.CreateFont("TraitorPanelText", {
	font = "coolvetica",
	size = 19,
	weight = 500,
	antialias = true
})

surface.CreateFont("TraitorPanelWords", {
	font = "coolvetica",
	size = 24,
	weight = 700,
	antialias = true,
	italic = false
})



-- Fractured look for the traitor panel: serif type, black glass, thin rules
local function TU(n) return math.floor(n * ScrH() / 1080) end
local function TPFonts()
    local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local function mk(n, s, w, it)
        surface.CreateFont(n, { font = face, size = math.max(10, TU(s)), weight = w or 400, italic = it, antialias = true, extended = true })
    end
    mk("FracTP_Cap", 13, 600)
    mk("FracTP_Title", 30, 600, true)
    mk("FracTP_Word", 30, 500)
    mk("FracTP_Name", 20, 400)
end
TPFonts()
hook.Add("OnScreenSizeChanged", "FracTP_Fonts", TPFonts)

local traitor_panel = {
    assistants = {},
    dead_anim = {}, 
    width = 300,
    height = 280,
    assist_height = 200,
    spacing = 26,
    padding = 15,
    left_padding = 90, 
    avatar_size = 24, 
    fade_speed = 3,
    instance = nil,
    visible = true,
    target_x = 0,
    smooth_toggle = 0,
    alpha = 255,
    last_toggle_time = 0,
    toggle_cooldown = 0.3,
    assistant_status_cache = {},
    assistant_avatars = {}, 
    avatar_materials = {}, 
    colors = {
        bg = Color(30, 0, 0, 230),
        border = Color(180, 0, 0, 255),
        border_inner = Color(90, 0, 0, 150),
        title = Color(255, 255, 255, 255),
        words = Color(255, 80, 80, 255),
        assistant = Color(200, 70, 70, 255)
    }
}


-- avatars are painted by hand inside the panel, so they sit in its draw order
-- (over the weapon wheel's blur too) instead of floating as their own panels
local function CreateAvatarPanel(steamid)
    if not steamid or steamid == "" then return nil end
    local av = traitor_panel.assistant_avatars[steamid]
    if IsValid(av) then return av end
    av = vgui.Create("AvatarImage")
    av:SetSize(traitor_panel.avatar_size, traitor_panel.avatar_size)
    av:SetPaintedManually(true)
    av:SetMouseInputEnabled(false)
    local ply = player.GetBySteamID(steamid)
    if IsValid(ply) then av:SetPlayer(ply, 64) end
    traitor_panel.assistant_avatars[steamid] = av
    return av
end

-- F4 pins the traitor panels open; otherwise they show while the wheel is open.
-- Shared with other modes' traitor panels (Framed's targets).
hg.FracTraitorPinned = hg.FracTraitorPinned or false
hg.FracTraitorPanelOwners = hg.FracTraitorPanelOwners or {}

-- more than one traitor: you either help someone or have someone helping you
local function TraitorPanelApplies(ply)
    if not IsValid(ply) or not ply.isTraitor or not ply:Alive() then return false end
    if MODE.Type == "confusion" or MODE.Type == "rivals" then return false end
    if not ply.MainTraitor then return true end
    for _, info in ipairs(MODE.TraitorsLocal or {}) do
        if info and info[2] and not (ply.CurAppearance and info[2] == ply.CurAppearance.AName) then return true end
    end
    return false
end
hg.FracTraitorPanelOwners.homicide = function() return TraitorPanelApplies(LocalPlayer()) end

local function AnyTraitorPanel()
    for _, fn in pairs(hg.FracTraitorPanelOwners) do
        local ok, yes = pcall(fn)
        if ok and yes then return true end
    end
    return false
end

hook.Add("PlayerButtonDown", "TraitorPanelToggle", function(ply, btn)
    if ply ~= LocalPlayer() or btn ~= KEY_F4 then return end
    if not AnyTraitorPanel() then return end
    local now = CurTime()
    if now - traitor_panel.last_toggle_time < traitor_panel.toggle_cooldown then return end
    traitor_panel.last_toggle_time = now
    hg.FracTraitorPinned = not hg.FracTraitorPinned
    surface.PlaySound(hg.FracTraitorPinned and "buttons/button14.wav" or "buttons/lightswitch2.wav")
end)

-- pinned or the wheel is open
function hg.FracTraitorPanelShown()
    return hg.FracTraitorPinned or (hg.FracWheelOpen and hg.FracWheelOpen()) or false
end
net.Receive("HMCD_UpdateTraitorAssistants", function()
    local count = net.ReadUInt(8)
    MODE.TraitorsLocal = {}
    
    for i = 1, count do
        local color = net.ReadColor()
        local name = net.ReadString()
        local steamID = net.ReadString()
        
        table.insert(MODE.TraitorsLocal, {color, name, steamID})
    end
end)


-- the whole traitor team, sent to every traitor (sv_homicide HMCD_TraitorTeam)
net.Receive("HMCD_TraitorTeam", function()
    local team = {}
    for i = 1, net.ReadUInt(8) do
        local color = net.ReadColor(false)
        local name = net.ReadString()
        local steamID = net.ReadString()
        local main = net.ReadBool()
        team[i] = { color, name, steamID, main }
    end
    MODE.TraitorTeam = team
    MODE.TraitorTeamAt = CurTime()
end)

net.Receive("HMCD_TraitorDeathState", function()
    local traitor_name = net.ReadString()
    local is_alive = net.ReadBool()
    
    if traitor_name and traitor_name ~= "" then
        traitor_panel.assistant_status_cache[traitor_name] = is_alive
    end
end)

-- slide in / out; updated once a frame, drawn from HUDPaint or over the wheel
hook.Add("Think", "FracTraitorPanelSlide", function()
    local ply = LocalPlayer()
    local W = TU(330)
    traitor_panel.width = W
    local off = W + TU(60)
    if not TraitorPanelApplies(ply) then
        traitor_panel.smooth_toggle = off
        return
    end
    local target = hg.FracTraitorPanelShown() and 0 or off
    traitor_panel.smooth_toggle = Lerp(math.min(1, FrameTime() * 12), traitor_panel.smooth_toggle or off, target)
end)

local function DrawTraitorPanel()
    local ply = LocalPlayer()
    if not TraitorPanelApplies(ply) then return end
    local W = traitor_panel.width
    if (traitor_panel.smooth_toggle or W) > W + TU(50) then return end

    local is_main = ply.MainTraitor

    -- the rest of the team (dead ones fade out). Every traitor gets the whole
    -- team from HMCD_TraitorTeam; the old main-only list is the fallback.
    local rows = {}
    local source = MODE.TraitorTeam
    if not source and is_main then source = MODE.TraitorsLocal end
    local myName = ply.CurAppearance and ply.CurAppearance.AName
    local mySID = ply:SteamID()
    for _, info in ipairs(source or {}) do
        if not info or #info < 2 then continue end
        local sid = info[3] or ""
        if sid == "BOT" or sid == "NULL" then sid = "" end -- bots share one id
        if (sid ~= "" and sid == mySID) or (myName and info[2] == myName) then continue end
        local name = info[2]
        local found = sid ~= "" and player.GetBySteamID(sid) or nil
        if not IsValid(found) then
            found = nil
            for _, v in player.Iterator() do
                if v.isTraitor and v.CurAppearance and v.CurAppearance.AName == name then found = v break end
            end
        end
        local alive = traitor_panel.assistant_status_cache[name] ~= false
        if found then
            alive = found:Alive() and (not found.organism or not found.organism.incapacitated)
            traitor_panel.assistant_status_cache[name] = alive
        end
        if not alive then
            traitor_panel.dead_anim[name] = math.max((traitor_panel.dead_anim[name] or 255) - FrameTime() * 100 * traitor_panel.fade_speed, 0)
            if traitor_panel.dead_anim[name] <= 0 then continue end
        else
            traitor_panel.dead_anim[name] = nil
        end
        rows[#rows + 1] = { name = name, color = info[1], steamID = sid, alive = alive, main = info[4] == true, alpha = traitor_panel.dead_anim[name] or 255 }
    end
    -- the main traitor first
    table.sort(rows, function(a, b) if a.main ~= b.main then return a.main end return a.name < b.name end)

    -- sizes
    local pad = TU(20)
    surface.SetFont("FracTP_Cap") local _, capH = surface.GetTextSize("A")
    surface.SetFont("FracTP_Title") local _, titleH = surface.GetTextSize("A")
    local rowH, as = TU(34), TU(26)
    local H = pad + capH + TU(2) + titleH + TU(14) + TU(14)
    H = H + capH + TU(10) + math.max(1, #rows) * rowH
    H = H + pad
    local x = math.floor(ScrW() - W - TU(24) + traitor_panel.smooth_toggle)
    local y = math.floor(ScrH() / 2 - H / 2)

    -- black glass, a red edge, hairlines
    for i = 3, 1, -1 do
        surface.SetDrawColor(0, 0, 0, 35)
        surface.DrawRect(x - i * 2, y + i * 3, W + i * 4, H)
    end
    surface.SetDrawColor(8, 8, 9, 228)
    surface.DrawRect(x, y, W, H)
    surface.SetDrawColor(255, 255, 255, 22)
    surface.DrawOutlinedRect(x, y, W, H, 1)
    surface.SetDrawColor(255, 255, 255, 170)
    surface.DrawRect(x, y, W, 1)
    surface.SetDrawColor(150, 22, 22, 255)
    surface.DrawRect(x, y, TU(3), H)

    local tx = x + pad
    local cy = y + pad
    -- heading
    draw.SimpleText(is_main and "THE ONE WHO PLANS IT" or "THE ONE WHO HELPS", "FracTP_Cap", tx, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(hg.FracTraitorPinned and "F4 TO HIDE" or "F4 TO PIN", "FracTP_Cap", x + W - pad, cy, Color(110, 110, 110), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    cy = cy + capH + TU(2)
    draw.SimpleText(is_main and "Main Traitor" or "Traitor's Assistant", "FracTP_Title", tx, cy, Color(245, 245, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    cy = cy + titleH + TU(14)
    surface.SetDrawColor(255, 255, 255, 40)
    surface.DrawRect(tx, cy, W - pad * 2, 1)
    cy = cy + TU(14)

    -- the team (fractured has no secret words)
    do
        draw.SimpleText(is_main and "YOUR ASSISTANTS" or "YOUR TEAM", "FracTP_Cap", tx, cy, Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        cy = cy + capH + TU(10)
        if #rows == 0 then
            local none = (is_main or MODE.TraitorTeam) and "nobody else is left" or "..."
            draw.SimpleText(none, "FracTP_Name", tx, cy + rowH / 2, Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        for _, r in ipairs(rows) do
            local a = r.alpha
            local ay = math.floor(cy + (rowH - as) / 2)
            surface.SetDrawColor(30, 30, 32, a)
            surface.DrawRect(tx, ay, as, as)
            local avPly = r.steamID ~= "" and player.GetBySteamID(r.steamID)
            if IsValid(avPly) then
                local avatar = CreateAvatarPanel(r.steamID)
                if IsValid(avatar) then
                    avatar:SetPos(tx, ay)
                    avatar:SetSize(as, as)
                    local oldMul = surface.GetAlphaMultiplier()
                    surface.SetAlphaMultiplier(oldMul * a / 255)
                    avatar:PaintManual()
                    surface.SetAlphaMultiplier(oldMul)
                end
            end
            surface.SetDrawColor(255, 255, 255, 50 * a / 255)
            surface.DrawOutlinedRect(tx - 1, ay - 1, as + 2, as + 2, 1)
            -- their colour, so you can spot them
            local c = r.alive and (r.color or color_white) or Color(120, 120, 120)
            surface.SetDrawColor(c.r, c.g, c.b, a)
            surface.DrawRect(tx + as + TU(10), ay + TU(4), TU(3), as - TU(8))
            local nx = tx + as + TU(22)
            local name = r.name
            if #name > 20 then name = string.sub(name, 1, 18) .. ".." end
            local v = r.alive and 235 or 130
            draw.SimpleText(name, "FracTP_Name", nx, cy + rowH / 2, Color(v, v, v, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if not r.alive then
                surface.SetFont("FracTP_Name")
                local nw = surface.GetTextSize(name)
                surface.SetDrawColor(170, 30, 30, a)
                surface.DrawRect(nx - TU(2), math.floor(cy + rowH / 2), nw + TU(4), 1)
                draw.SimpleText("DEAD", "FracTP_Cap", x + W - pad, cy + rowH / 2, Color(170, 40, 40, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            elseif r.main then
                draw.SimpleText("MAIN", "FracTP_Cap", x + W - pad, cy + rowH / 2, Color(150, 150, 150, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
            cy = cy + rowH
        end
    end
end

-- on the HUD while pinned; over the wheel while it is open (the wheel blurs
-- everything drawn before it, HUD included)
hook.Add("HUDPaint", "DrawTraitorPanel", function()
    if hg.FracWheelOpen and hg.FracWheelOpen() then return end
    DrawTraitorPanel()
end)
hook.Add("FracRadialOverlay", "DrawTraitorPanel", function()
    DrawTraitorPanel()
end)
hook.Add("PostPlayerDeath", "ClearTraitorPanel", function(ply)
    if ply == LocalPlayer() then
        traitor_panel.dead_anim = {}
        traitor_panel.smooth_toggle = traitor_panel.width + TU(60)
        hg.FracTraitorPinned = false
    end
end)


hook.Add("Think", "UpdateTraitorAssistants", function()
	if not LocalPlayer().isTraitor or not LocalPlayer().MainTraitor then return end

	if not traitor_panel.next_assistant_check or traitor_panel.next_assistant_check < CurTime() then
		traitor_panel.next_assistant_check = CurTime() + 0.5
		
		for name, alpha in pairs(traitor_panel.dead_anim) do
			local is_alive = false
			for _, v in player.Iterator() do
				if v.isTraitor and v.CurAppearance and v.CurAppearance.AName == name then
					is_alive = v:Alive() and (not v.organism or not v.organism.incapacitated)
					break
				end
			end
			
			if is_alive then
				traitor_panel.dead_anim[name] = nil
			end
		end
	end
end)


hook.Add("Think", "RequestTraitorStatus", function()
	if not LocalPlayer().isTraitor or not LocalPlayer().MainTraitor then return end
	
	if not traitor_panel.next_status_request or traitor_panel.next_status_request < CurTime() then
		traitor_panel.next_status_request = CurTime() + 2
		
		net.Start("HMCD_RequestTraitorStatuses")
		net.SendToServer()
	end
end)
