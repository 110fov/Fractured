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

    -- (the same place every time, also for two with the same number)
    table.sort(WeaponsGet, function(a, b)
        local p, q = a.SlotPos or 0, b.SlotPos or 0
        if p ~= q then return p > q end
        return a:EntIndex() < b:EntIndex()
    end)

    for k,wep in ipairs(WeaponsGet) do
        -- one after the other from 0. (By their own number, 0 came to lie before the first place,
        -- where nothing is drawn: those items were in the wheel but nobody could see them)
        local tTbl = FormatedTable[math.Clamp(wep.Slot or 0, 0, 5)]
        tTbl[ tTbl[0] and #tTbl + 1 or 0 ] = wep
    end
    return FormatedTable
end

local scrW, scrH = ScrW(), ScrH()


function WS.DrawWeaponIcon(wep, x, y, w, h, alpha)
	local icon = wep.WepSelectIcon2
	if not icon and wep.WepSelectIcon then icon = wep.WepSelectIcon end
	if not icon then return end

	-- Some SWEPs use surface.GetTextureID (a number) instead of a material or
	-- a path. Those are drawn with surface.SetTexture and measured with
	-- surface.GetTextureSize; calling IMaterial methods on them errored.
	local numeric = isnumber(icon)
	local mat
	if numeric then
		if icon == 0 then return end
	elseif isstring(icon) then
		if icon == "" then return end
		mat = Material(icon)
	else
		mat = icon
	end

	local mw, mh
	if numeric then
		mw, mh = surface.GetTextureSize(icon)
	else
		if type(mat) ~= "IMaterial" then return end
		mw, mh = mat:Width(), mat:Height()
	end
	if not mw or mw <= 0 or not mh or mh <= 0 then mw, mh = 1, 1 end
	local scale = math.min(w / mw, h / mh)
	local dw, dh = mw * scale, mh * scale

	render.PushFilterMag(TEXFILTER.ANISOTROPIC)
	render.PushFilterMin(TEXFILTER.ANISOTROPIC)
	if numeric then
		surface.SetTexture(icon)
	else
		surface.SetMaterial(mat)
	end
	surface.SetDrawColor(255, 255, 255, alpha)
	surface.DrawTexturedRect(x + (w - dw) / 2, y + (h - dh) / 2, dw, dh)
	render.PopFilterMin()
	render.PopFilterMag()
end

hook.Add("OnScreenSizeChanged", "FracWS_Fonts", function() scrW, scrH = ScrW(), ScrH() end)

local K = hg.Kit

---------------------------------------------------------------------------
-- Every slot is a drum seen from the front. What you scroll to is rolled round
-- to face you with some weight behind it: it speeds up, runs a touch too far and
-- settles. The rest curves away above and below, flatter and darker.
---------------------------------------------------------------------------
WS.Drums = WS.Drums or {}
local STEP = math.rad(33) -- from one weapon to the next around the drum
local STIFF, DAMP = 210, 19

local function DrumOf(i)
	local dr = WS.Drums[i]
	if not dr then
		dr = { roll = 0, vel = 0, k = 0 }
		WS.Drums[i] = dr
	end
	return dr
end

local function Turn(dr, target)
	local left = math.min(RealFrameTime(), 0.1)
	-- small steps: a long frame must not throw the spring off
	while left > 0 do
		local dt = math.min(left, 1 / 90)
		dr.vel = dr.vel + ((target - dr.roll) * STIFF - dr.vel * DAMP) * dt
		dr.roll = dr.roll + dr.vel * dt
		left = left - dt
	end
end

local function CategoryOf(wep)
	if hg.IsDiscovered and not hg.IsDiscovered(wep) then return "" end
	-- spawn-menu categories look like "ZCity Other" / "Weapons - Pistols":
	-- keep only the useful last part, and skip the catch-all ones
	local cat = isstring(wep.Category) and wep.Category or ""
	cat = string.gsub(cat, "^.*%s%-%s", "")
	cat = string.gsub(cat, "^[Zz][Cc]ity%s*", "")
	local low = string.lower(cat)
	return (low == "other" or low == "zcity") and "" or cat
end

-- one weapon on the drum, drawn flat around 0, 0 (the matrix bends it)
local function Face(ply, wep, w, h, front, alpha)
	K.Glow(0, 0, w * 0.62, h * 0.62, 0, 0, 0, 150 * alpha)
	if front > 0.01 then K.Glow(0, -h * 0.08, w * 0.5, h * 0.46, 255, 250, 238, 46 * front * alpha) end
	WS.DrawWeaponIcon(wep, -w * 0.46, -h * 0.47, w * 0.92, h * 0.62, 255 * alpha)

	local name = K.Fit(WS.DisplayName(wep, true), "FracK_Text", w * 0.94)
	local tw = K.TextW(name, "FracK_Text")
	local ny = h * 0.29
	local th = h * 0.24
	K.Stroke(-tw / 2 - K.U(20), ny - th / 2, tw * 1.14 + K.U(58), th, K.Out(front), 226, 221, 210, 255 * alpha)
	local v = front > 0.5 and 20 or 214
	if v > 100 then draw.SimpleText(name, "FracK_Text", 1, ny + 2, Color(0, 0, 0, 200 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER) end
	draw.SimpleText(name, "FracK_Text", 0, ny, Color(v, v, v, 255 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
function WS.WeaponSelectorDraw( ply )
	if not IsValid( ply ) or not ply:Alive() or GetGlobalBool("RadialInventory", false) then return end
	if WS.Show < CurTime() then
		WS.SelectedSlot = WS.LastSelectedSlot
		WS.SelectedSlotPos = -1
		WS.Transparent = 0
		WS.OpenedAt = nil
		return
	end
	local Weapons = WS.GetWeaponTable( ply )
	local SelectedWep = WS.GetSelectedWeapon()
	if not IsValid(SelectedWep) then return end
	WS.OpenedAt = WS.OpenedAt or RealTime()
	WS.Transparent = LerpFT( 0.2, WS.Transparent, math.min( WS.Show - CurTime(), 1 ) )
	local fade = WS.Transparent

	local slots = {}
	for i = 0, #Weapons do
		if table.Count(Weapons[i]) > 0 then slots[#slots + 1] = i end
	end

	local age = RealTime() - WS.OpenedAt
	local baseW = scrW * 0.118
	local faceH = scrH * 0.125
	local clipOld = DisableClipping(true)

	-- how wide each column is right now: the one you are on takes more room
	local total = 0
	for _, i in ipairs(slots) do
		local dr = DrumOf(i)
		local mine = false
		for _, w in pairs(Weapons[i]) do if w == SelectedWep then mine = true end end
		dr.k = K.To(dr.k, mine and 1 or 0, 11)
		dr.w = baseW * Lerp(K.InOut(dr.k), 0.72, 1.12)
		total = total + dr.w
	end

	local left = scrW / 2 - total / 2
	for n, i in ipairs(slots) do
		local dr = DrumOf(i)
		local k = K.InOut(dr.k)
		local x = left + dr.w / 2
		left = left + dr.w

		-- the weapons of this slot in order, and the one that should face us
		local list, want = {}, 1
		for id = 0, #Weapons[i] do
			local wep = Weapons[i][id]
			if IsValid(wep) then
				list[#list + 1] = wep
				if wep == SelectedWep then want = #list end
			end
		end
		-- opening: the drum spins up from a little further back
		if dr.opened ~= WS.OpenedAt then
			dr.opened = WS.OpenedAt
			dr.roll, dr.vel = want - 1.6, 0
		end
		Turn(dr, want)

		local drop = K.Out((age - n * 0.03) / 0.3)
		local a = fade * drop * Lerp(k, 0.62, 1)
		local size = Lerp(k, 0.62, 1)
		local h = faceH * size
		local R = h * 1.68
		-- right under the slot number
		local cy = scrH * Lerp(k, 0.094, 0.122) - (1 - drop) * scrH * 0.04

		-- the drum itself: dark, lost towards its edges
		K.Glow(x, cy, dr.w * 0.66, R * 1.25, 0, 0, 0, 150 * a)

		-- far ones first, so the one facing us lies on top
		local order = {}
		for id = 1, #list do
			local ang = (id - dr.roll) * STEP
			if math.abs(ang) < math.pi * 0.47 then order[#order + 1] = { id, ang } end
		end
		table.sort(order, function(p, q) return math.abs(p[2]) > math.abs(q[2]) end)
		for _, o in ipairs(order) do
			local wep, ang = list[o[1]], o[2]
			local c = math.cos(ang)
			local near = math.Clamp(1 - math.abs(ang) / STEP, 0, 1)
			local m = Matrix()
			m:Translate(Vector(x, cy + math.sin(ang) * R, 0))
			m:Scale(Vector(size * (0.86 + 0.14 * c), size * c, 1))
			cam.PushModelMatrix(m, true)
			-- gone before it reaches the slot number at the top of the screen
			local clear = math.Clamp((cy + math.sin(ang) * R - h * 0.42 - scrH * 0.02) / (scrH * 0.035), 0, 1)
			Face(ply, wep, baseW * 1.08, faceH, wep == SelectedWep and near or 0, a * c ^ 1.4 * clear)
			cam.PopModelMatrix()
		end

		-- which key, and how far round the drum is
		local ny = scrH * 0.022
		local nv = Lerp(k, 150, 236)
		K.Text(tostring(i + 1), "FracK_Sub", x, ny, Color(nv, nv, nv * 0.97, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		if #list > 1 then
			for id = 1, #list do
				local off = (id - (#list + 1) / 2) * K.U(11)
				local lit = math.Clamp(1 - math.abs(id - dr.roll), 0, 1)
				K.Disc(x + off, ny + K.U(24), K.U(2 + 1.4 * lit), 232, 229, 221, (70 + 185 * lit) * a)
			end
		end

		-- the one in front also says what kind it is and what is in it
		if k > 0.5 then
			local wep = SelectedWep
			local ka = a * (k - 0.5) * 2 * math.Clamp(1 - math.abs(want - dr.roll) * 2.5, 0, 1)
			local iy = cy + h * 0.5
			local text = CategoryOf(wep)
			local clip, maxClip = wep:Clip1(), wep:GetMaxClip1()
			if maxClip and maxClip > 0 and clip >= 0 then
				text = clip .. " loaded, " .. ply:GetAmmoCount(wep:GetPrimaryAmmoType()) .. " spare"
				local low = clip / maxClip <= 0.25
				K.Text(text, "FracK_Small", x, iy, low and Color(236, 96, 86, 255 * ka) or Color(206, 202, 194, 255 * ka), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			elseif text ~= "" then
				K.Text(text, "FracK_Small", x, iy, Color(176, 172, 165, 255 * ka), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end
	DisableClipping(clipOld)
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

function WS.ChangeSelectionWep( ply, key, down )
    -- winding up a blow, the wheel takes it to another side (melee_combat/sh_heavy_swing.lua)
    if hg.HeavySwing and hg.HeavySwing.Wheel and hg.HeavySwing.Wheel( ply, key, down ) then return true end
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