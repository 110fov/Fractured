--
hg = hg or {}
hg.WeaponSelector = hg.WeaponSelector or {}
local WS = hg.WeaponSelector

function WS.GetPrintName( self )
	local class = self:GetClass()
	local phrase = language.GetPhrase(class)
	return phrase ~= class and phrase or self:GetPrintName()
end

hg.InspectedWeapons = hg.InspectedWeapons or {}

function WS.IsMelee(wep)
	return wep.ismelee or wep.ismelee2 or wep.Base == "weapon_melee"
end

-- names always show; unknown (undiscovered) weapons show gibberish instead
function WS.ShouldShowName(wep)
	return true
end

function WS.DisplayName(wep, animate)
	if hg.DiscoveryDisplayName then return hg.DiscoveryDisplayName(wep, animate) end
	return WS.GetPrintName(wep)
end

local function FitText(text, font, maxWidth)
	surface.SetFont(font)
	if surface.GetTextSize(text) <= maxWidth then return text end

	local cut = text
	while #cut > 1 and surface.GetTextSize(cut .. "...") > maxWidth do
		cut = string.sub(cut, 1, #cut - 1)
	end
	return cut .. "..."
end

local function ResetInspectedWeapons()
	hg.InspectedWeapons = {}
end

hook.Add("Think", "hg_inspected_weapon_names_round", function()
	-- Outside an active round the inspected-name memory is wiped. It is
	-- intentionally never written to disk or carried into the next round.
	local state = (zb and zb.ROUND_STATE) or 0
	if state ~= 1 and next(hg.InspectedWeapons) then
		ResetInspectedWeapons()
	end
end)

hook.Add("InitPostEntity", "hg_inspected_weapon_names_reset", ResetInspectedWeapons)

local function ResetOnLocalDeath(ply)
	if ply == LocalPlayer() then ResetInspectedWeapons() end
end

hook.Add("PlayerDeath", "hg_inspected_weapon_names_death", ResetOnLocalDeath)
hook.Add("Player_Death", "hg_inspected_weapon_names_death", ResetOnLocalDeath)

WS.Show = 0
WS.Transparent = 0
WS.LastSelectedSlot = 0
WS.LastSelectedSlotPos = 0

WS.SelectedSlot = 0
WS.SelectedSlotPos = 0

function WS.DrawText(text, font, posX, posY, color, textAlign)
    draw.DrawText( text, font, posX + 2, posY + 2, ColorAlpha(color_black,WS.Transparent*255) ,textAlign )
    draw.DrawText( text, font, posX, posY, ColorAlpha(color,WS.Transparent*255) ,textAlign )
end

function WS.GetSelectedWeapon()
    if not IsValid( LocalPlayer() ) or not LocalPlayer():Alive() then return end
    local Weapons = WS.GetWeaponTable( LocalPlayer() )
    return Weapons[WS.SelectedSlot] and Weapons[WS.SelectedSlot][WS.SelectedSlotPos] or Weapons[WS.LastSelectedSlot][WS.LastSelectedSlotPos] or Weapons[0][0]
end

function WS.GetWeaponTable( ply )
    if not IsValid( ply ) or not ply:Alive() then return end
    local WeaponsGet = ply:GetWeapons()
    local FormatedTable = {
        [0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {}, [5] = {},
    }

    table.sort(WeaponsGet, function(a, b) return (a.SlotPos or 0) > (b.SlotPos or 0) end)

    for k,wep in ipairs(WeaponsGet) do
        local tTbl = FormatedTable[wep.Slot or 0]
        local iMinPos = math.min( (wep.SlotPos and wep.SlotPos) or 1, ((#tTbl or 0) + 1)) - 1
        local iPos = tTbl[ iMinPos ] and #tTbl + 1 or iMinPos
        tTbl[ iPos ] = wep
    end
    return FormatedTable
end

local scrW, scrH = ScrW(), ScrH()

local gradient_u = Material("vgui/gradient-d")

function WS.DrawWeaponIcon(wep, x, y, w, h, alpha)
	local mat = wep.WepSelectIcon2
	if not mat and wep.WepSelectIcon then
		mat = isstring(wep.WepSelectIcon) and Material(wep.WepSelectIcon) or wep.WepSelectIcon
	end
	if not mat then return end

	local mw, mh = mat:Width(), mat:Height()
	if not mw or mw <= 0 or not mh or mh <= 0 then mw, mh = 1, 1 end
	local scale = math.min(w / mw, h / mh)
	local dw, dh = mw * scale, mh * scale

	render.PushFilterMag(TEXFILTER.ANISOTROPIC)
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	surface.SetMaterial(mat)
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawTexturedRect(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh)
	render.PopFilterMin()
	render.PopFilterMag()
end

local function WSFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracWS_Num", 26, 500)
	mk("FracWS_Name", 22, 400)
	mk("FracWS_NameSmall", 17, 400)
end
WSFonts()
hook.Add("OnScreenSizeChanged", "FracWS_Fonts", function() scrW, scrH = ScrW(), ScrH() WSFonts() end)

-- per-weapon animation state (row height, slide, name decode)
WS.Anim = WS.Anim or setmetatable({}, { __mode = "k" })

local function AnimOf(wep)
	local a = WS.Anim[wep]
	if not a then
		a = { h = 0, slide = 1, sel = 0 }
		WS.Anim[wep] = a
	end
	return a
end

local function NameOf(wep, a, selected)
	local known = not hg.IsDiscovered or hg.IsDiscovered(wep)
	if not known then return WS.DisplayName(wep, true) end
	local real = WS.GetPrintName(wep)
	-- decode from gibberish whenever it becomes selected (or its name changes)
	if hg.FracScramble and (a.scText ~= real or (selected and not a.wasSel)) then
		a.sc = hg.FracScramble(real)
		a.scText = real
		hg.FracScrambleStart(a.sc, 0, 0.35)
	end
	a.wasSel = selected
	return a.sc and hg.FracScrambleText(a.sc) or real
end

function WS.WeaponSelectorDraw( ply )
	if not IsValid( ply ) or not ply:Alive() or GetGlobalBool("RadialInventory", false) then return end
	if WS.Show < CurTime() then
		WS.SelectedSlot = WS.LastSelectedSlot
		WS.SelectedSlotPos = -1
		WS.Transparent = 0
		WS.OpenedAt = nil
		for _, a in pairs(WS.Anim) do a.slide = 1 a.h = 0 end
		return
	end
	local Weapons = WS.GetWeaponTable( ply )
	local SelectedWep = WS.GetSelectedWeapon()
	if not IsValid(SelectedWep) then return end
	WS.OpenedAt = WS.OpenedAt or RealTime()
	WS.Transparent = LerpFT( 0.2, WS.Transparent, math.min( WS.Show - CurTime(), 1 ) )
	local fade = WS.Transparent

	local slots = 0
	for i = 0, #Weapons do
		if table.Count(Weapons[i]) > 0 then slots = slots + 1 end
	end

	local sizeX = scrW * 0.1
	local gapX = math.floor(scrH * 0.006)
	local rowH, selH = scrH * 0.05, scrH * 0.12
	local top = scrH * 0.055
	local col = 0

	for i = 0, #Weapons do
		local slotTbl = Weapons[i]
		if table.Count(slotTbl) < 1 then continue end
		local x = scrW / 2 + (col - slots / 2) * (sizeX + gapX)
		local slotHasSel = false
		for _, w in pairs(slotTbl) do if w == SelectedWep then slotHasSel = true end end

		-- slot number, with a small line under it on the active column
		local nv = slotHasSel and 245 or 150
		draw.SimpleText(i + 1, "FracWS_Num", x + 2, scrH * 0.02, Color(nv, nv, nv, 255 * fade), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		surface.SetDrawColor(255, 255, 255, (slotHasSel and 140 or 30) * fade)
		surface.DrawRect(x, top - 4, sizeX, 1)

		local y = top
		local n = 0
		for Id = 0, #slotTbl do
			local wep = slotTbl[Id]
			if not wep then continue end
			local selected = SelectedWep == wep
			local a = AnimOf(wep)

			-- rows drop in one after another when the wheel opens
			local delay = (col * 0.03 + n * 0.035)
			local open = math.Clamp((RealTime() - WS.OpenedAt - delay) / 0.22, 0, 1)
			a.slide = 1 - (1 - (1 - open) ^ 3)
			a.h = a.h <= 0 and rowH or LerpFT(0.25, a.h, selected and selH or rowH)
			a.sel = LerpFT(0.22, a.sel, selected and 1 or 0)

			local h = a.h
			local alpha = fade * (1 - a.slide)
			local rx = x
			local ry = y - a.slide * scrH * 0.02

			-- smoked row; the selected one fills with a white wash from below
			surface.SetDrawColor(0, 0, 0, 185 * alpha)
			surface.DrawRect(rx, ry, sizeX, h)
			surface.SetMaterial(gradient_u)
			surface.SetDrawColor(255, 255, 255, (18 + 70 * a.sel) * alpha)
			surface.DrawTexturedRect(rx, ry, sizeX, h)
			if a.sel > 0.01 then
				surface.SetDrawColor(245, 245, 245, 230 * a.sel * alpha)
				surface.DrawRect(rx, ry, math.max(2, 3 * a.sel), h)
				surface.DrawRect(rx, ry + h - 1, sizeX * a.sel, 1)
			end

			local iconH = h * 0.6
			WS.DrawWeaponIcon(wep, rx + 6, ry + 3, sizeX - 12, iconH - 3, 255 * alpha)

			local font = selected and "FracWS_Name" or "FracWS_NameSmall"
			local name = FitText(NameOf(wep, a, selected), font, sizeX - 12)
			local v = Lerp(a.sel, 175, 250)
			draw.SimpleText(name, font, rx + sizeX / 2 + 1, ry + iconH + 1, Color(0, 0, 0, 200 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
			draw.SimpleText(name, font, rx + sizeX / 2, ry + iconH, Color(v, v, v, 255 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

			y = y + h + 3
			n = n + 1
		end
		col = col + 1
	end
end

-- Changer
local tAcceptKeys = {
    ["slot1"] = 1,
    ["slot2"] = 2,
    ["slot3"] = 3,
    ["slot4"] = 4,
    ["slot5"] = 5,
    ["slot6"] = 6,
}

--[[
    Table:
        [1]	=	Weapon [52][weapon_hands_sh]
        [2]	=	Weapon [117][weapon_bigconsumable]
        [3]	=	Weapon [121][weapon_handcuffs_key]
        [4]	=	Weapon [122][weapon_handcuffs]
        [5]	=	Weapon [123][weapon_traitor_poison1]
        [6]	=	Weapon [124][weapon_traitor_suit]
        [7]	=	Weapon [125][weapon_matches]

    TableFormated:
    [0]:
		[0]	=	Weapon [126][weapon_physgun]
		[1]	=	Weapon [52][weapon_hands_sh]
    [1]:
    [2]:
    [3]:
		[1]	=	Weapon [117][weapon_bigconsumable]
		[2]	=	Weapon [121][weapon_handcuffs_key]
		[3]	=	Weapon [122][weapon_handcuffs]
		[4]	=	Weapon [123][weapon_traitor_poison1]
		[5]	=	Weapon [125][weapon_matches]
    [4]:
    [5]:
		[1]	=	Weapon [124][weapon_traitor_suit]
--]]

local function GetUpper(Weapons)
    if #LocalPlayer():GetWeapons() < 1 then return end
    WS.SelectedSlot = WS.SelectedSlot < 0 and #Weapons or WS.SelectedSlot - 1
    WS.SelectedSlotPos = Weapons[WS.SelectedSlot] and #Weapons[WS.SelectedSlot] or 0

    --print(WS.SelectedSlot, WS.SelectedSlotPos)

    if Weapons[WS.SelectedSlot] == nil or Weapons[WS.SelectedSlot][WS.SelectedSlotPos] == nil then
        GetUpper(Weapons)
    end
end

local function GetDown(Weapons)
    if #LocalPlayer():GetWeapons() < 1 then return end
    WS.SelectedSlot = WS.SelectedSlot > #Weapons and 0 or WS.SelectedSlot + 1
    WS.SelectedSlotPos = 0

    --print(WS.SelectedSlot, WS.SelectedSlotPos)

    if Weapons[WS.SelectedSlot] == nil or Weapons[WS.SelectedSlot][WS.SelectedSlotPos] == nil then
        GetDown(Weapons)
    end
end

local LastSelected = 0

local function get_active_tool(ply, tool)
    local activeWep = ply:GetActiveWeapon()
    if not IsValid(activeWep) or activeWep:GetClass() ~= "gmod_tool" or activeWep.Mode ~= tool then return end
    return activeWep:GetToolObject(tool)
end

local function canUseSelector(ply)
    local wep = ply:GetActiveWeapon()
    local tool = get_active_tool(ply, "submaterial")
    if tool and IsValid(ply:GetEyeTraceNoCursor().Entity) then
        return true
    end

    return IsAiming(ply) or (IsValid(wep) and wep:GetClass() == "weapon_physgun" and ply:KeyDown(IN_ATTACK)) or (lply.organism and lply.organism.pain and lply.organism.pain > 100) or GetGlobalBool("RadialInventory", false)
end

function WS.ChangeSelectionWep( ply, key )
    if not IsValid( ply ) or not ply:Alive() or GetGlobalBool("RadialInventory", false) then return end
    if ply.organism and ply.organism.otrub then return end
    if canUseSelector( ply ) then return end
    --print(canUseSelector( ply ))
    --print("Table")
    --PrintTable( WS.GetWeaponTable( ply ) )
    local iPos = tAcceptKeys[ key ]
    if iPos or key == "invnext" or key == "invprev" or key == "lastinv" then

        local Weapons = WS.GetWeaponTable( ply )

        WS.Show = CurTime() + 4
        --print(key)
        surface.PlaySound("arc9_eft_shared/weapon_generic_rifle_spin"..math.random(10)..".ogg")
        if iPos then
            iPos = iPos - 1
            if LastSelected ~= iPos then 
                WS.SelectedSlotPos = -1
            end
            WS.SelectedSlotPos = (Weapons[iPos] and LastSelected == iPos and WS.SelectedSlotPos + 1 > #Weapons[iPos] and 0 or math.min( WS.SelectedSlotPos + 1, #Weapons[iPos] )) or 0
            WS.SelectedSlot = iPos
            LastSelected = iPos
            --print(WS.SelectedSlotPos)
            --print(iPos)
            --print( Weapons[WS.SelectedSlot][WS.SelectedSlotPos] )
        elseif key == "invprev" then
            WS.SelectedSlotPos = WS.SelectedSlotPos - 1
            --print(WS.SelectedSlotPos)
            if Weapons[WS.SelectedSlot] and WS.SelectedSlotPos < 0  then
                GetUpper(Weapons)
            end
            --WS.SelectedSlot = Weapons[WS.SelectedSlot] and #Weapons[WS.SelectedSlot] > (WS.SelectedSlotPos + 1) and WS.SelectedSlot + 1 or WS.SelectedSlot + 1 > #Weapons - 1 and 0 or 0
        elseif key == "invnext" then
            WS.SelectedSlotPos = WS.SelectedSlotPos + 1
            --print(WS.SelectedSlotPos)
            if Weapons[WS.SelectedSlot] and WS.SelectedSlotPos > #Weapons[WS.SelectedSlot] then
                GetDown(Weapons)
            end
        elseif key == "lastinv" and IsValid(WS.LastInv) then
            WS.Show = 0
            WS.LastInv = WS.LastInv or "weapon_hands_sh"
            local oldwep = ply:GetActiveWeapon()
            input.SelectWeapon( WS.LastInv )
            WS.LastInv = oldwep
        end

    end
end

function WS.SetActuallyWeapon( ply, cmd )
    if not IsValid( ply ) or not ply:Alive() or GetGlobalBool("RadialInventory", false) then return end
    if (cmd:KeyDown( IN_ATTACK ) or cmd:KeyDown( IN_ATTACK2 )) and WS.Show > CurTime() then

        if WS.Selected and WS.Selected > CurTime() then 
            cmd:RemoveKey(IN_ATTACK) 
            cmd:RemoveKey(IN_ATTACK2) 
        else
            cmd:RemoveKey(IN_ATTACK)
            cmd:RemoveKey(IN_ATTACK2) 
            --print(WS.GetSelectedWeapon())
            
            if IsValid(WS.GetSelectedWeapon()) then
                WS.LastInv = WS.LastInv ~= ply:GetActiveWeapon() and WS.LastInv or ply:GetActiveWeapon()
                input.SelectWeapon( WS.GetSelectedWeapon() )
            end
            cmd:RemoveKey(IN_ATTACK)
            cmd:RemoveKey(IN_ATTACK2) 

            WS.LastSelectedSlot = WS.SelectedSlot
            WS.LastSelectedSlotPos = WS.SelectedSlotPos
            WS.Selected = CurTime() + 0.2
            WS.Show = CurTime() + 0.2
            surface.PlaySound("arc9_eft_shared/weapon_generic_spin"..math.random(1,10)..".ogg")
        end
    end
end

hook.Add( "PlayerBindPress", "WeaponSelector_PlayerBindPress", WS.ChangeSelectionWep )

hook.Add( "HUDPaint", "WeaponSelector_Draw", function()
    WS.WeaponSelectorDraw( LocalPlayer() )
end)

hook.Add( "StartCommand", "WeaponSelector_StartCommand", WS.SetActuallyWeapon )

local tHideElements = {
    ["CHudWeaponSelection"] = true
}

hook.Add("HUDShouldDraw", "WeaponSelector_HUDShouldDraw", function(sElementName)
    if tHideElements[sElementName] then return false end
end)

-- Я ТАК ЗАДОЛБАЛСЯ ПРОСТО УБЕЙТЕ МЕНЯ ХАХАХАХАХАХАХАХАХАХААХАХАХАХАХАХА
-- ПОЛЧАСА Я ПЫТАЛСЯ СДЕЛАТЬ НОРМЛАЬНОЕ ПЕРЕКЛЮЧЕНИЕ ГОВНА!!!
-- ЗАТО ПОЛУЧИЛОСЬ!!!!
-- УЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭЭ
--[[
    /\_/\
    |_ _|
    |   |__
   /_|_____\ -- IT'S SO OVER
--]]