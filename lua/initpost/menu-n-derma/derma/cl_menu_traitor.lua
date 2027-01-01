if not hg then return end

local function MenuUnit(num)
    return math.floor(num * math.min(ScrW(), ScrH()) / 1000)
end

local TRAITOR_MENU_FONT = "ZCity_Traitor_Loadout"
local TRAITOR_POINTS_FONT = "ZCity_Traitor_Points"
local TRAITOR_PRESET_BUTTON_HEIGHT = 34
local TRAITOR_LIST_BUTTON_HEIGHT = 44
local TRAITOR_ADDON_BUTTON_HEIGHT = 36
local TRAITOR_BUTTON_SPACING = 4
local TRAITOR_LIST_WIDTH = 0.6
local TRAITOR_HEADER_HEIGHT = 70
local TRAITOR_LIST_SLIDE_SPEED = 10
local TRAITOR_PREVIEW_SLIDE_SPEED = 10
local TRAITOR_CONTENT_FADE_SPEED = 12
local TRAITOR_LIST_START_OFFSET = 80
local TRAITOR_PREVIEW_START_OFFSET = 80

local function CreateTraitorMenuFonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    surface.CreateFont(TRAITOR_MENU_FONT, {
        font = face,
        size = math.max(12, math.floor(22 * ScrH() / 1080)),
        weight = 400,
        antialias = true,
        extended = true
    })

    surface.CreateFont(TRAITOR_POINTS_FONT, {
        font = face,
        size = math.max(12, math.floor(26 * ScrH() / 1080)),
        weight = 400,
        antialias = true,
        extended = true
    })

    -- small print: pill labels, fact labels, preset costs
    surface.CreateFont("ZCity_Traitor_Small", {
        font = face,
        size = math.max(11, math.floor(16 * ScrH() / 1080)),
        weight = 500,
        antialias = true,
        extended = true
    })
end

local RANDOM_BLUE = Color(70, 130, 220)
local PRESET_RED = Color(175, 30, 30)
-- fractured: true while the loadout is exactly a preset the player picked;
-- equipped rows and that preset's button are drawn red then
local presetRedActive = false

-- order-independent fingerprint of a loadout (weapons + skillset + random)
local function LoadoutSig(lo)
    if not lo then return "" end
    local w = {}
    for _, id in ipairs(lo.weapons or {}) do w[#w + 1] = tostring(id) end
    table.sort(w)
    return table.concat(w, ",") .. "|" .. tostring(lo.skillset or "") .. "|" .. tostring(lo.random and 1 or 0)
end

local ROW_GRAD = hg.GradMat("vgui/gradient-l") -- opaque on the left

local function Tint(r, g, b, a)
    if hg.FracThemeTint then return hg.FracThemeTint(r, g, b, a) end
    return r, g, b, a
end

-- the local player's level: level, progress 0..1 into the next one, xp into
-- it, xp it needs (0 at max level), rank name
local function LevelInfo()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply.GetXPLevel then return 1, 0, 0, 0 end
    local lvl = ply:GetXPLevel() or 1
    local rem, need = 0, 0
    if XP and XP.LevelForXP and ply.GetXP then
        local _, r, n = XP.LevelForXP(ply:GetXP())
        rem, need = r or 0, n or 0
    end
    local frac = need > 0 and math.Clamp(rem / need, 0, 1) or 1
    local rank = XP and XP.GetRank and XP.GetRank(lvl) or nil
    return lvl, frac, rem, need, rank
end

-- Selection animation. The lists are rebuilt on every change, so each row's
-- state is kept here by item id: only rows whose state really changed play
-- the animation, and when many change at once (a preset, randomise) they
-- cascade down the list one after another.
local PICK_DUR = 0.5      -- seconds the equip sweep lasts
local CASCADE_STEP = 0.035 -- delay between rows changing together
local rowFx = {}
local cascade = { t = 0, n = 0 }
local fxArmedAt = 0 -- rows appearing before this (the editor opening) don't animate

local function ResetRowFx()
    rowFx = {}
    cascade.t, cascade.n = 0, 0
    fxArmedAt = RealTime() + 0.6
end

-- state: the value the row shows now (true/false); returns the fx entry,
-- with fx.shown = the state to draw (held back until its cascade slot).
-- initial: what a row seen for the first time is assumed to have been
-- (once the editor is open), so e.g. switching randomise on animates
local function RowFxStep(id, state, initial)
    local now = RealTime()
    local fx = rowFx[id]
    if not fx then
        local was = state
        if initial ~= nil and now > fxArmedAt then was = initial end
        fx = { cur = was, shown = was, t = -10, on = was }
        rowFx[id] = fx
    end
    if fx.cur ~= state then
        -- rows changing in the same moment take the next slot in the cascade
        if now - cascade.t > 0.08 then cascade.n = 0 else cascade.n = cascade.n + 1 end
        cascade.t = now
        fx.cur, fx.on = state, state
        fx.t = now + math.min(cascade.n, 14) * CASCADE_STEP
    end
    if fx.shown ~= fx.cur and now >= fx.t then fx.shown = fx.cur end
    return fx
end

-- a preset was picked: every row it equips starts unlit again and sweeps in
-- down the list, exactly like switching randomise on (even rows that were
-- already equipped)
local function ReplayRowFx(loadout)
    local function Reset(id) rowFx[id] = { cur = false, shown = false, t = -10, on = false } end
    for _, id in ipairs(loadout.weapons or {}) do Reset(id) end
    if loadout.skillset then Reset("skill:" .. loadout.skillset) end
end

-- 0..1 through the sweep, or nil when it isn't playing
local function RowFxP(fx)
    local p = (RealTime() - fx.t) / PICK_DUR
    if p < 0 or p >= 1 then return nil end
    return p
end

local function EaseOut(x) return 1 - (1 - x) ^ 3 end

-- one row in the loadout lists. An equipped row gets a stroke of paint pulled
-- across it (preset red while a preset is in use, blue for "might roll").
-- Returns the text colour (and false: rows never go dark now).
-- fxId: the item's id, for the selection animation (RowFxStep)
local function RowBrush(w, h, k, r, g, b, a)
    if k > 0.01 then hg.Kit.Stroke(-MenuUnit(10), h * 0.05, w * 0.66, h * 0.9, k, r, g, b, a) end
end
local function PaintLoadoutRow(s, w, h, isSelected, isDisabled, isRandom, fxId)
    local hot = s:IsHovered() and not (isRandom == nil and isDisabled)
    s.hovK = LerpFT(0.2, s.hovK or 0, hot and 1 or 0)
    surface.SetDrawColor(0, 0, 0, 125)
    surface.DrawRect(0, 0, w, h)
    if s.hovK > 0.005 then hg.Kit.Grad("l", 0, 0, w, h, 255, 255, 255, 20 * s.hovK) end

    if isRandom ~= nil then
        -- randomised loadout: every owned item is a blue "might roll" row
        local fx = fxId and RowFxStep("r:" .. fxId, isRandom and true or false, false)
        local on = isRandom
        if fx then on = fx.shown end
        s.rndK = LerpFT(0.16, s.rndK or (on and 1 or 0), on and 1 or 0)
        RowBrush(w, h, s.rndK, 34, 72, 138, 225)
        s.pickP, s.pickOn = fx and RowFxP(fx), fx and fx.on
        local v = Lerp(s.rndK, 110, 244)
        return Color(v, v, v), false
    end

    local fx = fxId and RowFxStep(fxId, isSelected and true or false)
    -- randomise is off for this row now: next time it's switched on, the
    -- blue rows sweep in again
    if fxId and rowFx["r:" .. fxId] then rowFx["r:" .. fxId] = nil end
    local shownSel = isSelected
    if fx then shownSel = fx.shown end
    -- a fresh row starts where its item already was, so a rebuild doesn't replay it
    s.selK = LerpFT(0.16, s.selK or (shownSel and 1 or 0), shownSel and 1 or 0)
    local red = presetRedActive and shownSel
    s.redK = LerpFT(0.2, s.redK or (red and 1 or 0), red and 1 or 0)
    s.pickP, s.pickOn = fx and RowFxP(fx), fx and fx.on
    local r, g, b = Lerp(s.redK, 104, 150), Lerp(s.redK, 101, 24), Lerp(s.redK, 96, 20)
    if s.redK < 0.5 then r, g, b = Tint(r, g, b) end
    RowBrush(w, h, s.selK, r, g, b, 235)
    local v = isDisabled and 95 or Lerp(math.max(s.selK, s.hovK * 0.5), 205, 252)
    return Color(v, v, v), false
end

-- Hold-to-buy: purchases need the button held down until the bar fills.
local HOLD_TIME = 0.9

-- canBuy(): true if a press should start a hold; onDone(): runs when it fills
local function MakeHoldToBuy(btn, canBuy, onDone)
    -- the button's normal handlers (inherited from DLabel), for clicks that aren't buys
    local basePressed, baseReleased = btn.OnMousePressed, btn.OnMouseReleased
    btn.OnMousePressed = function(s, code)
        if code == MOUSE_LEFT and canBuy() then
            s.holdStart = RealTime()
            s:MouseCapture(true)
            surface.PlaySound("shitty/tap-resonant.wav")
            return
        end
        if basePressed then return basePressed(s, code) end
    end
    btn.OnMouseReleased = function(s, code)
        if s.holdStart then
            s.holdStart = nil
            s:MouseCapture(false)
            return
        end
        if baseReleased then return baseReleased(s, code) end
    end
    local oldThink = btn.Think
    btn.Think = function(s)
        if oldThink then oldThink(s) end
        s.holdK = LerpFT(0.35, s.holdK or 0, 0)
        if not s.holdStart then return end
        local p = (RealTime() - s.holdStart) / HOLD_TIME
        s.holdK = math.Clamp(p, 0, 1)
        if not s:IsHovered() then
            s.holdStart = nil
            s:MouseCapture(false)
        elseif p >= 1 then
            s.holdStart = nil
            s:MouseCapture(false)
            s.holdFlash = RealTime()
            surface.PlaySound("shitty/tap_release.wav")
            onDone()
        end
    end
    local oldPaint = btn.Paint
    btn.Paint = function(s, w, h)
        local r = oldPaint and oldPaint(s, w, h)
        local k = s.holdK or 0
        if k > 0.005 then
            -- paint pulled across it while you hold
            hg.Kit.Stroke(-MenuUnit(10), 0, w * 1.12, h, k, 232, 228, 219, 245)
            draw.SimpleText("Hold", TRAITOR_MENU_FONT, w * k - MenuUnit(8), h / 2, Color(15, 15, 15, 255 * math.Clamp(k * 3, 0, 1)), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        end
        if s.holdFlash then
            local f = 1 - (RealTime() - s.holdFlash) / 0.4
            if f > 0 then
                surface.SetDrawColor(255, 255, 255, 200 * f)
                surface.DrawRect(0, 0, w, h)
            else
                s.holdFlash = nil
            end
        end
        return r
    end
end

hook.Add("OnScreenSizeChanged", "ZCity_TraitorLoadout_Fonts", CreateTraitorMenuFonts)
CreateTraitorMenuFonts()

local color_whitey = Color(245, 245, 245, 255)

local SOUND_SETTINGS_CLICK = "shitty/tap_release.wav"
local SOUND_MENU_SELECT = "shitty/tap-resonant.wav"

local function SetupAnimatedLabel(lbl, text)
    lbl:SetText(text)
    lbl:SetMouseInputEnabled(true)
    lbl:SizeToContents()
    lbl.LabelText = text
end

local function ThinkAnimatedLabel(self)
    self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, self:IsHovered() and 1 or 0)
    if self:GetText() ~= self.LabelText then self:SetText(self.LabelText) self:SizeToContents() end
end

-- a plain word; the brush runs over it while the mouse is on it
local function PaintAnimatedLabel(self, w, h)
    local K, k = hg.Kit, self.HoverLerp or 0
    local text, font = self.LabelText or "", self:GetFont()
    local tw = K.TextW(text, font)
    if k > 0.01 then K.Stroke(-MenuUnit(8), h * 0.08, tw * 1.14 + MenuUnit(34), h * 0.84, k, 150, 24, 20, 235) end
    local v = Lerp(k, 205, 250)
    K.Text(text, font, k * MenuUnit(4), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    return true
end

CreateClientConVar("hmcd_traitor_loadout", "", true, true, "Saved traitor loadout")
CreateClientConVar("hmcd_hero_loadout", "", true, true, "Saved hero loadout")

local RoleConfigs = {
    traitor = {
        title = "TRAITOR",
        buttonTitle = "Traitor",
        maxPoints = 36,
        convar = "hmcd_traitor_loadout",
        saveFile = "zcity_traitor_loadout.txt",
        presetFile = "zcity_traitor_presets.txt",
        defaultLoadout = {
            skillset = "none",
            weapons = {"weapon_mp-80", "weapon_buck200knife"}
        },
        skillsets = {
            -- details: the preview lists these under the description. Keep them
            -- in step with the real numbers (sh_homicide.lua ApplyTraitorLoadout,
            -- sv_subrole_abilities.lua, sv_brawler_traitor.lua, sv_chemist_traitor.lua)
            ["none"] = {cost = 0, name = "None", desc = "You spent time collecting supplies and weapons instead of building a real specialty.", details = {
                "No special abilities",
                "Costs nothing, so every point goes into your gear",
                "Normal traitor stamina",
            }},
            ["infiltrator"] = {cost = 15, name = "Infiltrator", desc = "Break necks and disguise as victims. Quiet, patient, one at a time.", details = {
                "Neck break: from behind someone, hold Walk (Alt) and hold Use (E)",
                "Disguise: hold Walk (Alt) and press Reload (R) on a body to swap looks with it",
                "Whoever's body you took ends up looking like you",
                "Normal traitor stamina",
            }},
            ["assassin"] = {cost = 15, name = "Assassin", desc = "Better gun control and more endurance. Takes guns off people and turns them on everyone else.", details = {
                "Disarm: hold Walk (Alt) and hold Use (E) on someone holding a gun",
                "Disarms faster from behind, or from the front if they're on the ground",
                "20% less recoil, steadier aim while sprinting",
                "Much more stamina (300, other traitors 220)",
                "Can quick take loot with right click on bodies and containers",
            }},
            ["brawler"] = {cost = 20, name = "Brawler", desc = "A street fighter. A bit more endurance, and everything physical hits harder.", details = {
                "More stamina (260, other traitors 220)",
                "Alt + E right behind someone standing: chokehold",
                "Throws props and bodies 25% harder",
                "Shoves 50% harder and kicks 20% harder",
                "15% more damage with fists and blunt melee",
            }},
            ["damned"] = {cost = 36, name = "Damned", desc = "You start with nothing.", details = {
                "The only skillset that can perform executions",
                "Alt + E behind someone standing, with a melee weapon out. Find one first",
                "Takes your whole point budget: no gear",
                "Normal traitor stamina",
            }},
            ["chemist"] = {cost = 10, name = "Chemist", desc = "Detect chemicals in the air. Immune to poisons and cyanide.", details = {
                "Immune to every poison and to cyanide",
                "Senses chemical agents in the air and how strong they are",
                "Normal traitor stamina",
            }}
        },
        items = {
            ["weapon_mp-80"] = {cost = 2, name = "MP-80-13T", desc = "Non-lethal .45 Rubber pistol. Free starter weapon."},
            ["weapon_tranquilizer"] = {cost = 5, price = 4000, requiredLevel = 5, name = "Tranquilizer Gun", desc = "Non-lethal dart gun that puts targets to sleep."},
            ["weapon_hardballer"] = {cost = 8, price = 10000, requiredLevel = 5, name = "ICA19 Silverballer"},
            ["weapon_p22"] = {cost = 6, name = "Walther P22"},
            ["weapon_taser"] = {cost = 6, name = "Taser"},
            ["weapon_buck200knife"] = {cost = 2, name = "Buck 200 Knife"},
            ["weapon_sogknife"] = {cost = 2, name = "SOG Knife"},
            ["weapon_drill"] = {cost = 2, price = 1000, requiredLevel = 1, name = "Drill"},
            ["weapon_hg_rgd_tpik"] = {cost = 4, name = "RGD-5 Grenade"},
            ["weapon_adrenaline"] = {cost = 3, name = "Epipen"},
            ["weapon_hg_shuriken"] = {cost = 1, name = "Shuriken"},
            ["weapon_hg_smokenade_tpik"] = {cost = 2, name = "Smoke Grenade"},
            ["weapon_hg_briefcase"] = {cost = 3, price = 4500, requiredLevel = 4, name = "Briefcase", desc = "Mark a head with right click and throw: the case finds it and puts them on the floor. Then you have to fetch it."},
            ["weapon_hg_beartrap"] = {cost = 5, name = "Beartrap", desc = "Deployable steel trap that clamps down on anyone who steps on it, immobilizing them."},
            ["weapon_hg_landmine"] = {cost = 6, price = 7500, requiredLevel = 8, name = "Landmine", desc = "Bury it. Whoever steps on it hears a click and is safe for as long as they don't move. Scissors cut the fuse. Off it, and the leg is gone."},
            ["weapon_hg_pfm1"] = {cost = 4, price = 5000, requiredLevel = 6, name = "PFM-1 Mine", desc = "Little green wings. Lay it in the grass. It takes what touches it and leaves the rest: a foot, a hand, an arm, a head."},
            ["weapon_hg_chain"] = {cost = 2, price = 1500, requiredLevel = 2, name = "Chain", desc = "A short steel chain for the neck. Cheaper than the wire, louder and slower, and it never cuts."},
            ["weapon_hg_faultywiring"] = {cost = 4, price = 4500, requiredLevel = 6, name = "Faulty Wiring", desc = "Rig a metal melee weapon lying on the ground. Whoever picks it up is electrocuted, and if it kills them it stays live in their hand."},
            ["weapon_fiberwire"] = {cost = 4, price = 5000, requiredLevel = 5, name = "Fiber Wire", desc = "Strangle somebody from behind. While they choke, press E again and again to saw through the neck."},
            ["weapon_hg_grenade_impact"] = {cost = 7, price = 7000, requiredLevel = 10, name = "Impact Grenade", desc = "Explodes on contact."},
            ["weapon_hg_throwingknife"] = {cost = 2, price = 350, name = "Throwing Knife", desc = "Silent throwable blade."},
            ["weapon_hg_acidjar"] = {cost = 6, price = 6000, requiredLevel = 6, name = "Sulfuric Acid Jar", desc = "Twist the cap off and throw. Whoever has it in the face is blind for the rest of the round and passes out from the pain. It splashes. Chemists are immune."},
            ["weapon_bombvest"] = {cost = 7, price = 10000, requiredLevel = 5, name = "Explosive Belt", desc = "Wearable bomb vest."},
            ["weapon_medkit_sh"] = {cost = 5, price = 5000, requiredLevel = 5, name = "Medkit", desc = "Field medical kit."},
            ["weapon_hg_razor"] = {cost = 2, free = true, price = 0, name = "Razor", desc = "Concealable straight razor."},
            ["weapon_hg_pushdagger"] = {cost = 2, price = 900, requiredLevel = 2, name = "Push Dagger", desc = "The handle is in your fist, the blade comes out between your knuckles. Makes no sound when you draw it."},
            ["weapon_hg_boxcutter"] = {cost = 1, free = true, price = 1000, name = "Box Cutter", desc = "A cheap plastic box cutter. Small, and just as good for throats."},
            ["weapon_osapb"] = {cost = 3, free = true, price = 0, name = "PB-4 Osa", desc = "Compact Soviet pistol."},
            ["weapon_traitor_ied"] = {cost = 5, name = "IED"},
            ["weapon_traitor_ied_shitty"] = {cost = 2, name = "Shitty IED"},
            ["weapon_traitor_poison1"] = {cost = 2, name = "Tetrodotoxin Syringe"},
            ["weapon_traitor_poison2"] = {cost = 2, name = "VX vial"},
            ["weapon_traitor_poison3"] = {cost = 4, name = "Cyanide Canister"},
            ["weapon_traitor_poison4"] = {cost = 2, name = "Curare vial"},
            ["weapon_traitor_poison_consumable"] = {cost = 3, name = "Potassium Cyanide Powder"},
            ["weapon_traitor_suit"] = {cost = 1, name = "Traitor Suit"},
            ["weapon_hg_jam"] = {cost = 1, name = "Door Jam"},
            ["weapon_walkie_talkie"] = {cost = 0, name = "Walkie-Talkie"}
        },
        addons = {
            ["weapon_p22_silencer"] = {cost = 2, name = "P22 Silencer", parent = "weapon_p22"},
            ["weapon_p22_ammo"] = {cost = 2, name = "P22 Extra Ammo", parent = "weapon_p22", desc = "Start with an extra magazine."},
            ["weapon_hardballer_ammo"] = {cost = 2, name = "Hardballer Extra Ammo", parent = "weapon_hardballer", desc = "Start with an extra magazine."}
        },
        addonOrder = {
            ["weapon_p22"] = {"weapon_p22_silencer", "weapon_p22_ammo"},
            ["weapon_hardballer"] = {"weapon_hardballer_ammo"}
        },
        exclusions = {
            ["weapon_buck200knife"] = {["weapon_sogknife"] = true},
            ["weapon_sogknife"] = {["weapon_buck200knife"] = true}
        },
        -- free to play as they are, unlocked or not (homigrad/xp/sh_xp.lua)
        defaultPresets = XP and XP.Presets and XP.Presets.traitor or {}
    },
    hero = {
        title = "HERO",
        buttonTitle = "Hero",
        maxPoints = 16,
        convar = "hmcd_hero_loadout",
        saveFile = "zcity_hero_loadout.txt",
        presetFile = "zcity_hero_presets.txt",
        defaultLoadout = {
            weapons = {"weapon_px4beretta"}
        },
        items = {
            ["weapon_px4beretta"] = {cost = 4, name = "Beretta PX4", desc = "Reliable sidearm with room for ammo or a suppressor."},
            ["weapon_glock17"] = {cost = 5, name = "Glock 17", desc = "Flexible pistol with strong attachment options."},
            ["weapon_hk_usp"] = {cost = 5, name = "HK USP", desc = "Steady .45 pistol with suppressor support."},
            ["weapon_remington870"] = {cost = 8, name = "Remington 870", desc = "Close range stopper with extra shell support."},
            ["weapon_kar98"] = {cost = 8, name = "Karabiner 98k", desc = "Heavy marksman pick that can take a scope and extra rounds."},
            -- note: shown under the weapon's own description in the preview
            ["weapon_hg_bow"] = {cost = 6, price = 6500, requiredLevel = 5, name = "\"Deer Hunter\" Bow", desc = "Silent compound bow.", note = "Comes with 6 arrows."},
            ["weapon_toz106"] = {cost = 8, price = 8000, requiredLevel = 6, name = "TOZ-106", desc = "Bolt-action shotgun chambered in 20/70."},
            ["ent_armor_vest7"] = {cost = 2, price = 1500, requiredLevel = 2, name = "MF-UNTAR Body Armor", icon = "entities/ent_jack_gmod_ezarmor_untar.png", desc = "Light body armor that soaks torso hits."},
            ["ent_armor_helmet4"] = {cost = 1, free = true, price = 0, name = "Pot", icon = "entities/ent_jack_gmod_ezarmor_bomber.png", desc = "A cooking pot. Better than nothing on your head."},
            ["ent_armor_vest3"] = {cost = 4, name = "Kevlar IIIA Vest", icon = "vgui/icons/armor01.png", desc = "Body armor that soaks torso hits."},
            ["ent_armor_helmet1"] = {cost = 2, name = "ACH Helmet III", icon = "vgui/icons/helmet.png", desc = "Ballistic helmet that protects the head."},
            ["ent_armor_helmet7"] = {cost = 2, name = "SSh-68 Helmet", icon = "entities/ent_jack_gmod_ezarmor_ssh68.png", desc = "Steel helmet that protects the head."},
            ["ent_armor_mask1"] = {cost = 2, name = "Ballistic Mask", icon = "vgui/icons/ballisticmask", desc = "Face armor that shields against hits."},
            ["ent_armor_mask2"] = {cost = 2, name = "M40 Gas Mask", icon = "vgui/icons/gasmask", desc = "Face mask offering light protection."},
            ["ent_armor_mask3"] = {cost = 2, name = "Welding Mask", icon = "entities/ent_jack_gmod_ezarmor_weldingkill.png", desc = "Face mask that soaks some hits."},
            ["weapon_vpo209"] = {cost = 12, name = "VPO-209", desc = "Semi-auto carbine chambered in .366 TKM."},
            ["weapon_vpo136"] = {cost = 12, name = "VPO-136", desc = "Semi-auto carbine chambered in 7.62x39mm."},
            ["weapon_mosin"] = {cost = 8, name = "Mosin-Nagant M38", desc = "Bolt-action rifle chambered in 7.62x54mm."},
            ["weapon_radio"] = {cost = 0, price = 25000, requiredLevel = 5, name = "Radio", desc = "Oh boy..."}
        },
        addons = {
            ["hero_px4_silencer"] = {cost = 2, name = "PX4 Suppressor", parent = "weapon_px4beretta", attachment = "supressor4", desc = "Keep the PX4 quieter."},
            ["hero_px4_ammo"] = {cost = 2, name = "PX4 Extra Ammo", parent = "weapon_px4beretta", desc = "Start with extra magazine."},
            ["hero_glock_silencer"] = {cost = 2, name = "Glock Suppressor", parent = "weapon_glock17", attachment = "supressor4", desc = "Suppress the Glock 17."},
            ["hero_glock_rmr"] = {cost = 2, name = "Glock RMR", parent = "weapon_glock17", attachment = "holo16", desc = "Adds a compact red dot."},
            ["hero_glock_laser"] = {cost = 1, name = "Glock Laser", parent = "weapon_glock17", attachment = "laser3", desc = "Adds a visible aiming laser."},
            ["hero_glock_ammo"] = {cost = 2, name = "Glock Extra Ammo", parent = "weapon_glock17", desc = "Start with extra magazine."},
            ["hero_usp_silencer"] = {cost = 2, name = "USP Suppressor", parent = "weapon_hk_usp", attachment = "supressor4", desc = "Suppress the USP."},
            ["hero_usp_ammo"] = {cost = 2, name = "USP Extra Ammo", parent = "weapon_hk_usp", desc = "Start with extra magazine."},
            ["hero_remington_ammo"] = {cost = 2, name = "870 Extra Shells", parent = "weapon_remington870", desc = "Start with extra shells."},
            ["hero_kar98_scope"] = {cost = 2, name = "Kar98 Scope", parent = "weapon_kar98", attachment = "optic12", desc = "Adds the Kar98 scope."},
            ["hero_kar98_ammo"] = {cost = 2, name = "Kar98 Extra Ammo", parent = "weapon_kar98", desc = "Start with extra rifle rounds."},
            ["hero_remington_sight"] = {cost = 2, name = "870 Sight", parent = "weapon_remington870", attachment = "holo16", desc = "Adds a sight to the Remington 870."},
            ["hero_vpo209_silencer"] = {cost = 2, name = "VPO-209 Suppressor", parent = "weapon_vpo209", attachment = "supressor1", desc = "Suppress the VPO-209."},
            ["hero_vpo209_optic"] = {cost = 2, name = "VPO-209 Red Dot", parent = "weapon_vpo209", attachment = "holo16", desc = "Adds a red dot sight to the VPO-209."},
            ["hero_vpo209_ammo"] = {cost = 2, name = "VPO-209 Extra Ammo", parent = "weapon_vpo209", desc = "Start with extra magazine."},
            ["hero_vpo136_silencer"] = {cost = 2, name = "VPO-136 Suppressor", parent = "weapon_vpo136", attachment = "supressor1", desc = "Suppress the VPO-136."},
            ["hero_vpo136_optic"] = {cost = 2, name = "VPO-136 Red Dot", parent = "weapon_vpo136", attachment = "holo16", desc = "Adds a red dot sight to the VPO-136."},
            ["hero_vpo136_ammo"] = {cost = 2, name = "VPO-136 Extra Ammo", parent = "weapon_vpo136", desc = "Start with extra magazine."},
            ["hero_mosin_silencer"] = {cost = 2, name = "Mosin Suppressor", parent = "weapon_mosin", attachment = "supressor1", desc = "Suppress the Mosin."},
            ["hero_mosin_scope"] = {cost = 2, name = "Mosin Scope", parent = "weapon_mosin", attachment = "optic12", desc = "Adds a scope to the Mosin."},
            ["hero_mosin_ammo"] = {cost = 2, name = "Mosin Extra Ammo", parent = "weapon_mosin", desc = "Start with extra rounds."},
            ["hero_bow_arrows"] = {cost = 2, price = 2000, name = "Bow Extra Arrows", parent = "weapon_hg_bow", desc = "Start with 4 more arrows."},
            ["hero_toz106_ammo"] = {cost = 2, price = 2000, name = "TOZ-106 Extra Ammo", parent = "weapon_toz106", desc = "Start with an extra magazine."}
        },
        addonOrder = {
            ["weapon_px4beretta"] = {"hero_px4_silencer", "hero_px4_ammo"},
            ["weapon_glock17"] = {"hero_glock_silencer", "hero_glock_rmr", "hero_glock_laser", "hero_glock_ammo"},
            ["weapon_hk_usp"] = {"hero_usp_silencer", "hero_usp_ammo"},
            ["weapon_remington870"] = {"hero_remington_sight", "hero_remington_ammo"},
            ["weapon_kar98"] = {"hero_kar98_scope", "hero_kar98_ammo"},
            ["weapon_vpo209"] = {"hero_vpo209_silencer", "hero_vpo209_optic", "hero_vpo209_ammo"},
            ["weapon_vpo136"] = {"hero_vpo136_silencer", "hero_vpo136_optic", "hero_vpo136_ammo"},
            ["weapon_mosin"] = {"hero_mosin_silencer", "hero_mosin_scope", "hero_mosin_ammo"},
            ["weapon_hg_bow"] = {"hero_bow_arrows"},
            ["weapon_toz106"] = {"hero_toz106_ammo"}
        },
        exclusions = {},
        defaultPresets = XP and XP.Presets and XP.Presets.hero or {}
    }
}

RoleConfigs.hero.items["weapon_walkie_talkie"] = {cost = 1, name = "Walkie-Talkie", desc = "Coordinate with the rest of the round."}

do
    local heroWeaponIds = {
        "weapon_px4beretta",
        "weapon_glock17",
        "weapon_hk_usp",
        "weapon_remington870",
        "weapon_kar98",
        "weapon_vpo209",
        "weapon_vpo136",
        "weapon_mosin",
        "weapon_hg_bow",
        "weapon_toz106"
    }

    for _, weaponId in ipairs(heroWeaponIds) do
        RoleConfigs.hero.exclusions[weaponId] = RoleConfigs.hero.exclusions[weaponId] or {}
        for _, otherId in ipairs(heroWeaponIds) do
            if otherId ~= weaponId then
                RoleConfigs.hero.exclusions[weaponId][otherId] = true
            end
        end
    end

    -- Armor pieces sharing a body placement can't be worn together, so make them mutually exclusive.
    local armorSlots = {
        {"ent_armor_helmet1", "ent_armor_helmet7", "ent_armor_helmet4"},
        {"ent_armor_vest3", "ent_armor_vest7"},
        {"ent_armor_mask1", "ent_armor_mask2", "ent_armor_mask3"}
    }

    for _, slot in ipairs(armorSlots) do
        for _, armorId in ipairs(slot) do
            RoleConfigs.hero.exclusions[armorId] = RoleConfigs.hero.exclusions[armorId] or {}
            for _, otherId in ipairs(slot) do
                if otherId ~= armorId then
                    RoleConfigs.hero.exclusions[armorId][otherId] = true
                end
            end
        end
    end
end

-- Money purchase: the XP catalog (Fracture$ + levels) overrides the
-- points-only config when the experience library is loaded. Points costs map
-- from the catalog, every entry gets its Fracture$ price / free flag /
-- required level, and max points + exclusions come from the catalog too.
if XP and XP.Loadouts then
    for roleId, roleConfig in pairs(RoleConfigs) do
        local catalog = XP.Loadouts[roleId]
        if catalog then
            roleConfig.maxPoints = catalog.maxPoints or roleConfig.maxPoints
            roleConfig.exclusions = catalog.exclusions or roleConfig.exclusions

            for _, group in ipairs({"items", "addons", "skillsets"}) do
                for id, entry in pairs(catalog[group] or {}) do
                    local info = roleConfig[group] and roleConfig[group][id]
                    if info then
                        info.cost = entry.points
                        info.price = entry.price
                        info.free = entry.free
                        info.requiredLevel = entry.requiredLevel or 1
                    end
                end
            end
        end
    end
end

local function IsArmorItem(id)
    return isstring(id) and string.StartWith(id, "ent_armor_")
end

local function GetSortedIdsByCost(sourceTable)
    local ids = {}
    for id in pairs(sourceTable or {}) do
        table.insert(ids, id)
    end
    table.sort(ids, function(a, b)
        local aInfo = sourceTable[a]
        local bInfo = sourceTable[b]
        if aInfo.cost == bInfo.cost then
            return aInfo.name < bInfo.name
        end
        return aInfo.cost > bInfo.cost
    end)
    return ids
end

for _, config in pairs(RoleConfigs) do
    config.itemOrder = GetSortedIdsByCost(config.items)
    config.skillsetOrder = GetSortedIdsByCost(config.skillsets)
end

local function HasWeaponConflict(config, selectedWeapons, weaponId)
    local exclusions = config.exclusions and config.exclusions[weaponId]
    if exclusions then
        for _, selectedId in ipairs(selectedWeapons) do
            if selectedId ~= weaponId and exclusions[selectedId] then
                return true
            end
        end
    end

    for _, selectedId in ipairs(selectedWeapons) do
        if selectedId ~= weaponId then
            local selectedExclusions = config.exclusions and config.exclusions[selectedId]
            if selectedExclusions and selectedExclusions[weaponId] then
                return true
            end
        end
    end

    return false
end

local function ReadSavedLoadout(config)
    if config.saveFile then
        local data = file.Read(config.saveFile, "DATA")
        if data and data ~= "" then
            local ok, parsed = pcall(util.JSONToTable, data)
            if ok and istable(parsed) then
                return parsed
            end
        end
    end
    local savedData = GetConVar(config.convar):GetString()
    if savedData and savedData ~= "" then
        local ok, parsed = pcall(util.JSONToTable, savedData)
        if ok and istable(parsed) then
            return parsed
        end
    end
    if config.defaultLoadout then return table.Copy(config.defaultLoadout) end
    return {}
end

local function IsUnlockedItem(id, info)
    if info and info.free then
        -- Free items are not purchased, but they can still be level-gated.
        local requiredLevel = tonumber(info.requiredLevel) or 1
        if requiredLevel <= 1 then return true end
        local ply = LocalPlayer()
        local level = IsValid(ply) and ply:GetXPLevel() or 1
        return level >= requiredLevel
    end
    return XP and XP.IsUnlocked and XP.IsUnlocked(id) or false
end

local function GetItemPrice(info)
    if info.free then return 0 end
    return math.floor(tonumber(info.price) or (tonumber(info.cost) or 0) * 1000)
end

local function FormatMoney(amount)
    amount = math.floor(tonumber(amount) or 0)
    return "$" .. (string.Comma and string.Comma(amount) or tostring(amount))
end

local function SanitizeLoadout(config, rawLoadout, enforceOwnership)
    local normalizedLoadout = {weapons = {}}
    -- what a ready-made preset lends out (the server checks the same: XP.PresetLoan)
    local loan = enforceOwnership and XP and XP.PresetLoan and XP.PresetLoan(config == RoleConfigs.hero and "hero" or "traitor", rawLoadout, IsUnlockedItem) or {}
    local function Usable(id, info) return not enforceOwnership or loan[id] or IsUnlockedItem(id, info) end
    if config.skillsets then
        normalizedLoadout.skillset = "none"
    end

    if type(rawLoadout) ~= "table" then
        rawLoadout = {}
    end

    -- "random": the server rolls a fresh loadout from owned items every round;
    -- the hand-picked one is kept underneath for when it's switched off
    if rawLoadout.random == true then
        normalizedLoadout.random = true
    end

    if config.skillsets and type(rawLoadout.skillset) == "string" and config.skillsets[rawLoadout.skillset] then
        local skillset = config.skillsets[rawLoadout.skillset]
        if Usable(rawLoadout.skillset, skillset) then
            normalizedLoadout.skillset = rawLoadout.skillset
        end
    end

    local totalPoints = 0
    if config.skillsets and config.skillsets[normalizedLoadout.skillset] then
        totalPoints = config.skillsets[normalizedLoadout.skillset].cost
    end

    local usedWeapons = {}
    local rawWeaponIds = {}
    if type(rawLoadout.weapons) == "table" then
        for k, v in pairs(rawLoadout.weapons) do
            local weaponId
            if type(v) == "string" then
                weaponId = v
            elseif type(k) == "string" and v == true then
                weaponId = k
            end

            if weaponId and not usedWeapons[weaponId] and (config.items[weaponId] or config.addons[weaponId]) then
                usedWeapons[weaponId] = true
                table.insert(rawWeaponIds, weaponId)
            end
        end
    end

    usedWeapons = {}
    for _, weaponId in ipairs(rawWeaponIds) do
        local baseInfo = config.items[weaponId]
        if baseInfo and Usable(weaponId, baseInfo) and not usedWeapons[weaponId] and not HasWeaponConflict(config, normalizedLoadout.weapons, weaponId) then
            local weaponCost = baseInfo.cost
            if totalPoints + weaponCost <= config.maxPoints then
                usedWeapons[weaponId] = true
                table.insert(normalizedLoadout.weapons, weaponId)
                totalPoints = totalPoints + weaponCost
            end
        end
    end

    for _, weaponId in ipairs(rawWeaponIds) do
        local addonInfo = config.addons[weaponId]
        if addonInfo and Usable(weaponId, addonInfo) and not usedWeapons[weaponId] and usedWeapons[addonInfo.parent] then
            local weaponCost = addonInfo.cost
            if totalPoints + weaponCost <= config.maxPoints then
                usedWeapons[weaponId] = true
                table.insert(normalizedLoadout.weapons, weaponId)
                totalPoints = totalPoints + weaponCost
            end
        end
    end

    -- nothing on purpose stays nothing (the server knows it by this too)
    if config.skillsets and type(rawLoadout.weapons) == "table" and next(rawLoadout.weapons) == nil and normalizedLoadout.skillset == "none" then
        normalizedLoadout.empty = true
        return normalizedLoadout
    end

    if #normalizedLoadout.weapons == 0 and normalizedLoadout.skillset == "none" and config.defaultLoadout then
        for _, weaponId in ipairs(config.defaultLoadout.weapons or {}) do
            local baseInfo = config.items[weaponId]
            if baseInfo and Usable(weaponId, baseInfo) and not usedWeapons[weaponId] and not HasWeaponConflict(config, normalizedLoadout.weapons, weaponId) then
                local weaponCost = baseInfo.cost
                if totalPoints + weaponCost <= config.maxPoints then
                    usedWeapons[weaponId] = true
                    table.insert(normalizedLoadout.weapons, weaponId)
                    totalPoints = totalPoints + weaponCost
                end
            end
        end
    end

    return normalizedLoadout
end

local function GetLoadoutPoints(config, loadout)
    local currentPoints = 0

    for _, wep in pairs(loadout.weapons or {}) do
        if config.items[wep] then
            currentPoints = currentPoints + config.items[wep].cost
        elseif config.addons[wep] then
            currentPoints = currentPoints + config.addons[wep].cost
        end
    end

    if config.skillsets and config.skillsets[loadout.skillset] then
        currentPoints = currentPoints + config.skillsets[loadout.skillset].cost
    end

    return currentPoints
end

local RoleState = {}

for roleId, config in pairs(RoleConfigs) do
    RoleState[roleId] = {
        loadout = SanitizeLoadout(config, ReadSavedLoadout(config))
    }
end

local function SaveLoadout(roleId)
    local config = RoleConfigs[roleId]
    local state = RoleState[roleId]
    state.loadout = SanitizeLoadout(config, state.loadout)
    local dataStr = util.TableToJSON(state.loadout)
    if not isstring(dataStr) or dataStr == "" then
        dataStr = "{\"weapons\":[]}"
        if config.skillsets then
            dataStr = "{\"weapons\":[],\"skillset\":\"none\"}"
        end
    end

    if config.saveFile then
        file.Write(config.saveFile, dataStr)
    end

    local cv = GetConVar(config.convar)
    if cv then
        cv:SetString(dataStr)
    end

    --; userinfo convars get truncated by the engine, so push the full string to the server as well
    net.Start("HG_LoadoutSync")
        net.WriteString(roleId)
        net.WriteString(dataStr)
    net.SendToServer()
end

for roleId in pairs(RoleConfigs) do
    SaveLoadout(roleId)
end

local function CloseToMainMenu(panel)
    if not IsValid(panel) then return end

    local luaMenu = panel:GetParent()
    panel:AlphaTo(0, 0.2, 0, function()
        if IsValid(panel) then
            panel:Remove()
        end
    end)

    if not IsValid(luaMenu) then
        return
    end

    for _, child in ipairs(luaMenu:GetChildren()) do
        if child ~= panel then
            child:SetVisible(true)
            child:AlphaTo(255, 0.2, 0)
        end
    end

    if luaMenu.panelparrent then
        luaMenu.panelparrent = vgui.Create("DPanel", luaMenu)
        luaMenu.panelparrent:SetPos(0, 0)
        luaMenu.panelparrent:SetSize(ScrW(), ScrH())
        luaMenu.panelparrent:MoveToFront()
        luaMenu.panelparrent:SetMouseInputEnabled(false)
        luaMenu.panelparrent.Paint = function() end
    end

    if luaMenu.ResetCurrentPanel then
        luaMenu:ResetCurrentPanel()
    end
end

local function OpenRoleEditor(parentPanel, roleId, returnPanel)
    ResetRowFx() -- a fresh editor: nothing animates until you change something
    local host = IsValid(parentPanel:GetParent()) and parentPanel:GetParent() or parentPanel
    local editorPanel = vgui.Create("DPanel", host)
    editorPanel:SetPos(0, 0)
    editorPanel:SetSize(ScrW(), ScrH())
    editorPanel:MoveToFront()
    editorPanel.ReturnToPanel = returnPanel
    returnPanel:SetVisible(false)
    returnPanel:SetAlpha(0)
    editorPanel:SetMouseInputEnabled(true)

    local config = RoleConfigs[roleId]
    local state = RoleState[roleId]
    local earlyUnlockFrame

    editorPanel:SetAlpha(0)
    editorPanel.Paint = function(self, w, h)
        if host.FracBackground then
            -- the loadout menu's moving background shows through, slightly darkened
            surface.SetDrawColor(0, 0, 0, 120)
            surface.DrawRect(0, 0, w, h)
            return
        end
        if hg.DrawBlur then
            hg.DrawBlur(self, 4)
        end

        hg.Kit.Ground(w, h, w * 0.6, h * 0.35, 252)
    end
    editorPanel:AlphaTo(255, 0.15, 0)

    local sw, sh = ScrW(), ScrH()
    local sidebarWidth = math.floor(sw / 3.6)
    local sidebar = vgui.Create("DPanel", editorPanel)
    sidebar:SetSize(sidebarWidth, sh)
    sidebar:SetPos(-sidebarWidth, 0)
    sidebar.TargetX = 0
    sidebar.Think = function(self)
        local curX, curY = self:GetPos()
        if math.abs(curX - self.TargetX) > 0.5 then
            self:SetPos(Lerp(FrameTime() * 8, curX, self.TargetX), curY)
        else
            self:SetPos(self.TargetX, curY)
        end
    end
    sidebar.Paint = function(self, w, h)
        -- smoke that thins out to the right
        surface.SetDrawColor(0, 0, 0, 90)
        surface.DrawRect(0, 0, w, h)
        hg.Kit.Grad("l", 0, 0, w, h, 0, 0, 0, 170)
    end

    local sidebarHeader = vgui.Create("DPanel", sidebar)
    sidebarHeader:Dock(TOP)
    sidebarHeader:SetTall(MenuUnit(TRAITOR_HEADER_HEIGHT + 30))
    sidebarHeader.openT = RealTime()
    sidebarHeader.Paint = function(self, w, h)
        draw.SimpleText("Loadout", TRAITOR_MENU_FONT, MenuUnit(16), MenuUnit(12), Color(140, 137, 131), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

        -- your level on the right: "LVL 12", the rank, the xp to the next one
        local lvl, frac, rem, need, rank = LevelInfo()
        local rx = w - MenuUnit(16)
        draw.SimpleText("Level " .. lvl, TRAITOR_POINTS_FONT, rx, MenuUnit(14), Color(240, 240, 240), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        if rank then
            draw.SimpleText(rank, "ZCity_Traitor_Small", rx, MenuUnit(46), Color(150, 150, 150), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        end
        draw.SimpleText(need > 0 and (rem .. " of " .. need .. " xp") or "Top level", "ZCity_Traitor_Small", rx, MenuUnit(66), Color(105, 105, 105), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

        -- the line under the header is your progress to the next level; it
        -- fills in when the editor opens
        local x0, lw = MenuUnit(15), w - MenuUnit(30)
        local k = math.ease.OutCubic(math.Clamp((RealTime() - self.openT - 0.2) / 0.8, 0, 1))
        surface.SetDrawColor(235, 235, 235, 30)
        surface.DrawRect(x0, h - MenuUnit(4), lw, 1)
        hg.Kit.Stroke(x0, h - MenuUnit(9), lw, MenuUnit(9), frac * k, 226, 222, 214, 235)
    end

    local sidebarHeaderTitle = vgui.Create("DLabel", sidebarHeader)
    sidebarHeaderTitle:SetPos(MenuUnit(15), MenuUnit(38))
    sidebarHeaderTitle:SetFont("FracLO_Head")
    sidebarHeaderTitle:SetTextColor(color_whitey)
    sidebarHeaderTitle:SetText(config.title)
    sidebarHeaderTitle:SizeToContents()

    local backBtn = vgui.Create("DLabel", sidebar)
    backBtn:Dock(BOTTOM)
    backBtn:DockMargin(MenuUnit(15), MenuUnit(2), 0, MenuUnit(20))
    backBtn:SetFont("FracLO_Button")
    backBtn:SetTextColor(color_whitey)
    backBtn:SetTall(MenuUnit(42))
    SetupAnimatedLabel(backBtn, "Return")
    function backBtn:DoClick()
        surface.PlaySound(SOUND_SETTINGS_CLICK)
        if IsValid(editorPanel.ReturnToPanel) then
            local returnPanel = editorPanel.ReturnToPanel
            editorPanel:AlphaTo(0, 0.2, 0, function()
                if IsValid(editorPanel) then
                    editorPanel:Remove()
                end
            end)
            returnPanel:SetVisible(true)
            returnPanel:AlphaTo(255, 0.2, 0)
            return
        end
        CloseToMainMenu(editorPanel)
    end
    backBtn.Think = ThinkAnimatedLabel
    backBtn.Paint = PaintAnimatedLabel

    local clearBtn = vgui.Create("DLabel", sidebar)
    clearBtn:Dock(BOTTOM)
    clearBtn:DockMargin(MenuUnit(15), MenuUnit(2), 0, MenuUnit(4))
    clearBtn:SetFont("FracLO_Button")
    clearBtn:SetTextColor(color_whitey)
    clearBtn:SetTall(MenuUnit(42))
    SetupAnimatedLabel(clearBtn, "Clear all")

    local UpdateUI

    function clearBtn:DoClick()
        surface.PlaySound(SOUND_SETTINGS_CLICK)
        local emptyLoadout = {weapons = {}, random = state.loadout.random}
        if config.skillsets then
            emptyLoadout.skillset = "none"
        end
        state.loadout = SanitizeLoadout(config, emptyLoadout)
        SaveLoadout(roleId)
        if UpdateUI then
            UpdateUI()
        end
    end
    clearBtn.Think = ThinkAnimatedLabel
    clearBtn.Paint = PaintAnimatedLabel

    -- Randomise: each round you spawn with random owned items within the points
    local randomBtn = vgui.Create("DLabel", sidebar)
    randomBtn:Dock(BOTTOM)
    randomBtn:DockMargin(MenuUnit(15), MenuUnit(2), 0, MenuUnit(4))
    randomBtn:SetFont("FracLO_Button")
    randomBtn:SetTextColor(color_whitey)
    randomBtn:SetTall(MenuUnit(42))
    local function RandomLabel() return state.loadout.random and "Randomise is on" or "Randomise is off" end
    SetupAnimatedLabel(randomBtn, RandomLabel())
    function randomBtn:DoClick()
        surface.PlaySound(SOUND_SETTINGS_CLICK)
        state.loadout.random = (not state.loadout.random) or nil
        SaveLoadout(roleId)
        self.LabelText = RandomLabel()
        if UpdateUI then UpdateUI() end
    end
    randomBtn.Think = function(self)
        -- presets replace the loadout (and switch random off); follow them
        self.LabelText = RandomLabel()
        ThinkAnimatedLabel(self)
    end
    randomBtn.Paint = function(self, w, h)
        -- blue paint behind it while it is on
        self.onK = LerpFT(0.14, self.onK or (state.loadout.random and 1 or 0), state.loadout.random and 1 or 0)
        local tw = hg.Kit.TextW(self.LabelText or "", self:GetFont())
        if self.onK > 0.01 then hg.Kit.Stroke(-MenuUnit(8), h * 0.08, tw * 1.14 + MenuUnit(34), h * 0.84, self.onK, 34, 72, 138, 235) end
        PaintAnimatedLabel(self, w, h)
        return true
    end

    if config.presetFile then
        local presetsScroll = vgui.Create("DScrollPanel", sidebar)
        presetsScroll:Dock(FILL)
        hg.Kit.Bar(presetsScroll)

        -- fractured: which preset (if any) the loadout still matches
        local function ApplyPreset(presetData)
            state.loadout = SanitizeLoadout(config, table.Copy(presetData.loadout or {}), XP and XP.UnlocksReady)
            state.presetSig = LoadoutSig(state.loadout)
            state.presetRef = presetData
            state.presetFlashT = RealTime() -- the preset row lights up (PaintPresetRow)
            presetRedActive = true -- red from the first frame, not from the next Think
            ReplayRowFx(state.loadout)
            SaveLoadout(roleId)
            UpdateUI()
            surface.PlaySound(SOUND_MENU_SELECT)
        end
        local function PresetInUse(presetData)
            return presetRedActive and state.presetRef == presetData
        end
        presetsScroll.Think = function(s)
            if (s.sigAt or 0) > RealTime() then return end -- sorting a list every frame adds up
            s.sigAt = RealTime() + 0.1
            presetRedActive = state.presetSig ~= nil and LoadoutSig(state.loadout) == state.presetSig
        end
        presetsScroll.OnRemove = function() presetRedActive = false end

        local function LoadUserPresets()
            local data = file.Read(config.presetFile, "DATA")
            if data then
                return util.JSONToTable(data) or {}
            end
            return {}
        end

        local function SaveUserPresets(presets)
            file.Write(config.presetFile, util.TableToJSON(presets))
        end

        -- section title: small caps on the left with a hairline running out
        local function SideHeader(text)
            local p = vgui.Create("DPanel", presetsScroll)
            p:Dock(TOP)
            p:SetTall(MenuUnit(34))
            p:DockMargin(MenuUnit(15), MenuUnit(12), MenuUnit(15), MenuUnit(4))
            p.Paint = function(s, w, h)
                draw.SimpleText(text, "FracLO_Small", 0, h / 2, Color(168, 164, 157), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end

        -- a preset row: name on the left, its points (and how many of its
        -- items you still need to buy) on the right
        local function PaintPresetRow(s, w, h, presetData, label)
            local inUse = PresetInUse(presetData)
            s.hk = LerpFT(0.2, s.hk or 0, s:IsHovered() and 1 or 0)
            s.uk = LerpFT(0.25, s.uk or 0, inUse and 1 or 0)
            surface.SetDrawColor(0, 0, 0, 125)
            surface.DrawRect(0, 0, w, h)
            if s.hk > 0.005 then hg.Kit.Grad("l", 0, 0, w, h, 255, 255, 255, 20 * s.hk) end
            RowBrush(w * 1.2, h, s.uk, 150, 24, 20, 240)
            local v = Lerp(math.max(s.hk * 0.5, s.uk), 210, 252)
            draw.SimpleText(label or presetData.name, TRAITOR_MENU_FONT, MenuUnit(14), h / 2, Color(v, v, v), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if s.noCost then return end
            local lo = presetData.loadout or {}
            -- a set of your own can hold things you no longer have; a ready-made one is free
            local locked = 0
            if not s.lockT or s.lockT < RealTime() then
                s.lockT = RealTime() + 1
                s.locked = 0
                s.pts = GetLoadoutPoints(config, lo)
                local keep = SanitizeLoadout(config, lo, XP and XP.UnlocksReady)
                for _, wid in ipairs(lo.weapons or {}) do
                    if not table.HasValue(keep.weapons, wid) then s.locked = s.locked + 1 end
                end
                if lo.skillset and lo.skillset ~= keep.skillset then s.locked = s.locked + 1 end
            end
            locked = s.locked
            local pts = s.pts
            local rx = w - (s.rightPad or MenuUnit(12))
            local over = pts > (config.maxPoints or 0)
            draw.SimpleText(pts .. " points", "ZCity_Traitor_Small", rx, h / 2, over and Color(170, 100, 100) or Color(140, 140, 140), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            if locked > 0 then
                surface.SetFont("ZCity_Traitor_Small")
                local pw = surface.GetTextSize(pts .. " points")
                draw.SimpleText(locked .. " locked,", "ZCity_Traitor_Small", rx - pw - MenuUnit(8), h / 2, Color(95, 95, 95), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end

        local function RefreshPresetsUI()
            presetsScroll:Clear()

            SideHeader("Ready-made")

            for _, preset in ipairs(config.defaultPresets or {}) do
                local presetData = preset
                local btn = vgui.Create("DButton", presetsScroll)
                btn:Dock(TOP)
                btn:SetTall(MenuUnit(TRAITOR_PRESET_BUTTON_HEIGHT + 4))
                btn:DockMargin(MenuUnit(15), 0, MenuUnit(15), MenuUnit(3))
                btn:SetText("")
                btn.Paint = function(s, w, h) PaintPresetRow(s, w, h, presetData) end
                btn.DoClick = function() ApplyPreset(presetData) end
            end

            SideHeader("Your own")

            local userPresets = LoadUserPresets()
            local btnCreate = vgui.Create("DButton", presetsScroll)
            btnCreate:Dock(TOP)
            btnCreate:SetTall(MenuUnit(TRAITOR_PRESET_BUTTON_HEIGHT + 4))
            btnCreate:DockMargin(MenuUnit(15), 0, MenuUnit(15), MenuUnit(6))
            btnCreate:SetText("")
            btnCreate.Paint = function(s, w, h)
                s.hk = LerpFT(0.2, s.hk or 0, s:IsHovered() and 1 or 0)
                hg.Kit.Painted("Save this one as a preset", TRAITOR_MENU_FONT, MenuUnit(14), h / 2, 0, s.hk, 1, 175)
            end
            btnCreate.DoClick = function()
                Derma_StringRequest("New Preset", "Enter a name for the new preset:", "Custom Preset " .. (#userPresets + 1), function(text)
                    table.insert(userPresets, {name = text, loadout = table.Copy(state.loadout)})
                    SaveUserPresets(userPresets)
                    RefreshPresetsUI()
                    surface.PlaySound(SOUND_MENU_SELECT)
                end)
            end

            for i, preset in ipairs(userPresets) do
                local presetData, presetIndex = preset, i
                -- the whole row loads it; the x on the right deletes it
                local row = vgui.Create("DButton", presetsScroll)
                row:Dock(TOP)
                row:SetTall(MenuUnit(TRAITOR_PRESET_BUTTON_HEIGHT + 4))
                row:DockMargin(MenuUnit(15), 0, MenuUnit(15), MenuUnit(3))
                row:SetText("")
                row.rightPad = MenuUnit(42)
                row.Paint = function(s, w, h) PaintPresetRow(s, w, h, presetData, tostring(presetData.name or "?")) end
                row.DoClick = function() ApplyPreset(presetData) end

                local btnDelete = vgui.Create("DButton", row)
                btnDelete:Dock(RIGHT)
                btnDelete:SetWide(MenuUnit(32))
                btnDelete:SetText("")
                btnDelete.Paint = function(s, w, h)
                    local hot = s:IsHovered()
                    local cx, cy, r = w / 2, h / 2, MenuUnit(6)
                    local v = hot and 255 or 140
                    hg.Kit.Line(cx - r, cy - r, cx + r, cy + r, 2, v, v, v, 255)
                    hg.Kit.Line(cx - r, cy + r, cx + r, cy - r, 2, v, v, v, 255)
                end
                btnDelete.DoClick = function()
                    table.remove(userPresets, presetIndex)
                    SaveUserPresets(userPresets)
                    RefreshPresetsUI()
                    surface.PlaySound(SOUND_MENU_SELECT)
                end
            end
        end

        RefreshPresetsUI()
    else
        local unlockInfo = vgui.Create("DPanel", sidebar)
        unlockInfo:Dock(FILL)
        unlockInfo:DockMargin(MenuUnit(15), MenuUnit(10), MenuUnit(15), MenuUnit(10))
        unlockInfo.Paint = function() end

        local unlockTitle = vgui.Create("DLabel", unlockInfo)
        unlockTitle:Dock(TOP)
        unlockTitle:SetFont(TRAITOR_MENU_FONT)
        unlockTitle:SetTextColor(Color(255, 255, 255, 180))
        unlockTitle:SetText("Yours for good")
        unlockTitle:SizeToContentsY()

        local unlockHint = vgui.Create("DLabel", unlockInfo)
        unlockHint:Dock(TOP)
        unlockHint:DockMargin(0, MenuUnit(8), 0, 0)
        unlockHint:SetFont(TRAITOR_MENU_FONT)
        unlockHint:SetTextColor(Color(190, 190, 190))
        unlockHint:SetWrap(true)
        unlockHint:SetText("Buy an item once with Fracture$ to unlock it forever. Points still limit what you can equip each round.")
        unlockHint:SizeToContentsY()

        -- fractured polish: the rest of this column used to be empty
        local stats = vgui.Create("DPanel", unlockInfo)
        stats:Dock(TOP)
        stats:DockMargin(0, MenuUnit(24), 0, 0)
        stats:SetTall(MenuUnit(190))
        stats.Paint = function(s, w, h)
            local ply = LocalPlayer()
            local lvl = IsValid(ply) and ply.GetXPLevel and ply:GetXPLevel() or 1
            local bal = IsValid(ply) and ply.GetFracture and ply:GetFracture() or 0
            if (s.countAt or 0) < RealTime() then
                s.countAt = RealTime() + 0.5
                s.owned, s.total = 0, 0
                for id, info in pairs(config.items or {}) do
                    s.total = s.total + 1
                    if IsUnlockedItem(id, info) then s.owned = s.owned + 1 end
                end
            end
            local owned, total = s.owned, s.total
            local rows = {
                { "Level", tostring(lvl) },
                { "Money", FormatMoney(bal) },
                { "Unlocked", owned .. " of " .. total },
                { "Points used", GetLoadoutPoints(config, state.loadout) .. " of " .. (config.maxPoints or 0) },
            }
            local rh = MenuUnit(44)
            for i, r in ipairs(rows) do
                local y = (i - 1) * rh
                draw.SimpleText(r[1], TRAITOR_MENU_FONT, 0, y + rh / 2, Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                draw.SimpleText(r[2], TRAITOR_MENU_FONT, w, y + rh / 2, Color(225, 225, 225), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
            -- unlock progress
            local frac = total > 0 and owned / total or 0
            surface.SetDrawColor(255, 255, 255, 28)
            surface.DrawRect(0, h - MenuUnit(5), w, 1)
            hg.Kit.Stroke(0, h - MenuUnit(10), w, MenuUnit(9), frac, 226, 222, 214, 235)
        end
    end

    local contentPanel = vgui.Create("DPanel", editorPanel)
    contentPanel:SetPos(sidebarWidth, 0)
    contentPanel:SetSize(sw - sidebarWidth, sh)
    contentPanel.Paint = function() end

    -- fractured revamp: header over the lists - role title, live counters,
    -- search and filter chips (all / owned / equipped / affordable)
    local filter = { mode = "all", text = "" }
    local FILTERS = { { "all", "Everything" }, { "owned", "Owned" }, { "equipped", "Equipped" }, { "afford", "Can afford" } }

    local header = vgui.Create("DPanel", contentPanel)
    header:Dock(TOP)
    header:DockMargin(MenuUnit(20), MenuUnit(22), MenuUnit(20), MenuUnit(6))
    header:SetTall(MenuUnit(96))
    header.Paint = function(s, w, h)
        draw.SimpleText("What the " .. string.lower(config.title or roleId) .. " carries", TRAITOR_POINTS_FONT, 0, MenuUnit(4), Color(235, 232, 225), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        -- counters on the right
        if (s.countAt or 0) < RealTime() then
            s.countAt = RealTime() + 0.1
            local owned, total = 0, 0
            for _, id in ipairs(config.itemOrder or {}) do
                local info = config.items[id]
                if info then
                    total = total + 1
                    if IsUnlockedItem(id, info) then owned = owned + 1 end
                end
            end
            s.countText = string.format("%d of %d owned     %d equipped     %d of %d points", owned, total, #(state.loadout.weapons or {}),
                GetLoadoutPoints(config, state.loadout), config.maxPoints or 0)
        end
        draw.SimpleText(s.countText, TRAITOR_MENU_FONT, w, MenuUnit(8), Color(150, 150, 150), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end

    local search = vgui.Create("DTextEntry", header)
    search:SetFont(TRAITOR_MENU_FONT)
    search:SetPlaceholderText("Search")
    search:SetUpdateOnType(true)
    search:SetDrawLanguageID(false)
    search.Paint = function(s, w, h)
        s.fk = LerpFT(0.2, s.fk or 0, s:HasFocus() and 1 or 0)
        -- underline, brightening from the middle out while typing
        surface.SetDrawColor(255, 255, 255, 40)
        surface.DrawRect(0, h - 1, w, 1)
        if s.fk > 0.005 then
            surface.SetDrawColor(240, 240, 240, 230)
            surface.DrawRect(w / 2 - w * s.fk / 2, h - 2, w * s.fk, 2)
        end
        if s:GetText() == "" and not s:HasFocus() then
            draw.SimpleText("Search", TRAITOR_MENU_FONT, MenuUnit(4), h / 2, Color(100, 100, 100), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end
        s:DrawTextEntryText(Color(230, 230, 230), Color(235, 235, 235, 80), Color(235, 235, 235))
    end
    search.OnValueChange = function(s, val)
        filter.text = string.lower(string.Trim(val or ""))
        if UpdateUI then UpdateUI() end
    end
    -- typing must not leak into game binds; click away to release
    -- (keyboard input belongs to the top-level popup, so toggle that one)
    local function TopPanel()
        local p, world = search, vgui.GetWorldPanel()
        while IsValid(p:GetParent()) and p:GetParent() ~= world do p = p:GetParent() end
        return p
    end
    search.OnGetFocus = function()
        local top = TopPanel()
        search.kbWas = top:IsKeyboardInputEnabled()
        top:SetKeyboardInputEnabled(true)
    end
    search.OnLoseFocus = function()
        local top = TopPanel()
        if IsValid(top) and search.kbWas == false then top:SetKeyboardInputEnabled(false) end
    end
    search.OnEnter = function(s) s:KillFocus() end

    local chips = {}
    for i, f in ipairs(FILTERS) do
        local b = vgui.Create("DButton", header)
        b:SetText("")
        b.mode, b.label = f[1], f[2]
        -- the active one has the brush pulled over it
        b.Paint = function(s, w, h)
            local on = filter.mode == s.mode
            s.hk = LerpFT(0.2, s.hk or 0, s:IsHovered() and 1 or 0)
            s.ok = LerpFT(0.16, s.ok or 0, on and 1 or 0)
            hg.Kit.Painted(s.label, TRAITOR_MENU_FONT, w / 2, h / 2, 1, s.ok, 1, Lerp(s.hk, 135, 235))
        end
        b.DoClick = function(s)
            if filter.mode == s.mode then return end
            filter.mode = s.mode
            surface.PlaySound("ui/buttonclickrelease.wav")
            if UpdateUI then UpdateUI() end
        end
        chips[i] = b
    end
    header.PerformLayout = function(s, w, h)
        local y, ch = MenuUnit(56), MenuUnit(30)
        local x = 0
        surface.SetFont(TRAITOR_MENU_FONT)
        for _, b in ipairs(chips) do
            local bw = surface.GetTextSize(b.label) * 1.14 + MenuUnit(62)
            b:SetPos(x, y)
            b:SetSize(bw, ch)
            x = x + bw + MenuUnit(2)
        end
        local sw2 = math.min(MenuUnit(260), math.max(w - x - MenuUnit(12), MenuUnit(80)))
        search:SetPos(w - sw2, y)
        search:SetSize(sw2, ch)
    end

    local listsContainer = vgui.Create("DPanel", contentPanel)
    listsContainer:Dock(FILL)
    listsContainer:DockMargin(MenuUnit(20), 0, MenuUnit(20), MenuUnit(20))
    listsContainer.Paint = function() end
    listsContainer.AnimInit = false

    local loadoutScroll = vgui.Create("DScrollPanel", listsContainer)
    hg.Kit.Bar(loadoutScroll)

    local previewPanel = vgui.Create("DPanel", listsContainer)
    previewPanel.Paint = function(s, w, h)
        surface.SetDrawColor(0, 0, 0, 110)
        surface.DrawRect(0, 0, w, h)
        hg.Kit.Glow(w / 2, h * 0.32, w * 0.6, h * 0.36, 120, 116, 110, 46)
        hg.Kit.Grad("d", 0, h * 0.5, w, h * 0.5, 0, 0, 0, 130)
    end

    local lblPoints = vgui.Create("DLabel", previewPanel)
    lblPoints:Dock(BOTTOM)
    lblPoints:SetFont(TRAITOR_POINTS_FONT)
    lblPoints:SetTextColor(Color(255, 255, 255))
    lblPoints:SetContentAlignment(9)
    lblPoints:SizeToContentsY()
    lblPoints:DockMargin(0, 0, MenuUnit(14), MenuUnit(12))
    lblPoints:SetAlpha(0)

    loadoutScroll:SetAlpha(0)
    previewPanel:SetAlpha(0)

    listsContainer.Think = function(self)
        local w, h = self:GetSize()
        if w <= 0 or h <= 0 then return end

        local gap = MenuUnit(20)
        local minPanelW = MenuUnit(180)
        local maxListW = w - gap - minPanelW
        if maxListW < minPanelW then
            maxListW = minPanelW
        end

        local listW = math.Clamp(math.floor(w * TRAITOR_LIST_WIDTH), minPanelW, maxListW)
        local previewW = math.max(0, w - listW - gap)

        loadoutScroll:SetSize(listW, h)
        previewPanel:SetSize(previewW, h)

        local baseListX, baseListY = 0, 0
        local basePrevX, basePrevY = listW + gap, 0

        if not self.AnimInit then
            loadoutScroll:SetPos(baseListX, h + MenuUnit(TRAITOR_LIST_START_OFFSET))
            previewPanel:SetPos(basePrevX + previewW + MenuUnit(TRAITOR_PREVIEW_START_OFFSET), basePrevY)
            self.AnimInit = true
        end

        local _, listY = loadoutScroll:GetPos()
        loadoutScroll:SetPos(baseListX, Lerp(FrameTime() * TRAITOR_LIST_SLIDE_SPEED, listY, baseListY))

        local prevX = previewPanel:GetPos()
        previewPanel:SetPos(Lerp(FrameTime() * TRAITOR_PREVIEW_SLIDE_SPEED, prevX, basePrevX), basePrevY)

        loadoutScroll:SetAlpha(math.Clamp(Lerp(FrameTime() * TRAITOR_CONTENT_FADE_SPEED, loadoutScroll:GetAlpha(), 255), 0, 255))
        previewPanel:SetAlpha(math.Clamp(Lerp(FrameTime() * TRAITOR_CONTENT_FADE_SPEED, previewPanel:GetAlpha(), 255), 0, 255))
        lblPoints:SetAlpha(previewPanel:GetAlpha())
    end

    -- fractured polish: the preview used to be a name, a model and a lot of
    -- empty space. It now also shows a meta line (cost, price, level, status),
    -- a segmented points bar and the equipped items as chips.
    local hover = { id = nil, info = nil, skill = false }
    local AccessStateFn -- set once GetAccessState exists (defined further down)

    local function EquippedList()
        local out = {}
        local lo = state.loadout or {}
        if config.skillsets and lo.skillset and config.skillsets[lo.skillset] then
            local si = config.skillsets[lo.skillset]
            if (si.cost or 0) > 0 then out[#out + 1] = { name = si.name, cost = si.cost } end
        end
        for _, wid in ipairs(lo.weapons or {}) do
            local wi = config.items[wid] or config.addons[wid]
            if wi then out[#out + 1] = { name = wi.name or wid, cost = wi.cost or 0 } end
        end
        return out
    end

    local summary = vgui.Create("DPanel", previewPanel)
    summary:Dock(BOTTOM)
    summary:DockMargin(MenuUnit(14), 0, MenuUnit(14), MenuUnit(6))
    summary:SetTall(MenuUnit(132))
    summary.Paint = function(s, w, h)
        local maxP = config.maxPoints or 0
        if state.loadout.random then
            draw.SimpleText("Points", TRAITOR_MENU_FONT, 0, MenuUnit(10), Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText("Random, up to " .. maxP, TRAITOR_MENU_FONT, w, MenuUnit(10), RANDOM_BLUE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
            hg.Kit.Stroke(0, MenuUnit(33), w, MenuUnit(14), 1, 34, 72, 138, 235)
            draw.SimpleText("Rolled from your owned items every round.", TRAITOR_MENU_FONT, 0, MenuUnit(56), Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            return
        end
        local used = GetLoadoutPoints(config, state.loadout)
        -- what the hovered item would add (or free up, if already equipped)
        local add = 0
        if hover.info and not hover.skill then
            local equipped = table.HasValue(state.loadout.weapons or {}, hover.id)
            add = equipped and -(hover.info.cost or 0) or (hover.info.cost or 0)
        end
        draw.SimpleText("Points", TRAITOR_MENU_FONT, 0, MenuUnit(10), Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        local over = add > 0 and used + add > maxP
        draw.SimpleText(used .. (add ~= 0 and ((add > 0 and " + " or " - ") .. math.abs(add)) or "") .. " of " .. maxP, TRAITOR_MENU_FONT,
            w, MenuUnit(10), over and Color(150, 90, 90) or Color(200, 200, 200), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
        -- the points as one stroke of paint; what the item under the mouse would
        -- add (or free) shows as the paler part of it
        if maxP > 0 then
            local by, bh = MenuUnit(33), MenuUnit(14)
            s.useK = LerpFT(0.14, s.useK or 0, math.Clamp(used / maxP, 0, 1))
            s.addK = LerpFT(0.18, s.addK or s.useK, math.Clamp((used + add) / maxP, 0, 1))
            surface.SetDrawColor(255, 255, 255, 28)
            surface.DrawRect(0, by + bh / 2, w, 1)
            local lo, hi = math.min(s.useK, s.addK), math.max(s.useK, s.addK)
            if over then hg.Kit.Stroke(0, by, w, bh, hi, 170, 40, 34, 170)
            else hg.Kit.Stroke(0, by, w, bh, hi, 226, 222, 214, 95) end
            hg.Kit.Stroke(0, by, w, bh, lo, 226, 222, 214, 240)
        end
        -- what is packed, as a sentence that wraps
        local list = EquippedList()
        draw.SimpleText("Packed", TRAITOR_MENU_FONT, 0, MenuUnit(56), Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        if #list == 0 then
            draw.SimpleText("Nothing yet", TRAITOR_MENU_FONT, 0, MenuUnit(82), Color(90, 90, 90), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            return
        end
        surface.SetFont(TRAITOR_MENU_FONT)
        local x, y = 0, MenuUnit(80)
        local padX, chipH = 0, MenuUnit(22)
        for i, it in ipairs(list) do
            local label = it.name .. (i < #list and "," or "")
            local tw = surface.GetTextSize(label)
            local cw = tw + padX * 2
            if x + cw > w then
                x = 0
                y = y + chipH + MenuUnit(4)
                if y + chipH > h then break end
            end
            draw.SimpleText(label, TRAITOR_MENU_FONT, x + padX, y + chipH / 2, Color(215, 215, 215), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            x = x + cw + MenuUnit(8)
        end
    end

    local lblPreviewName = vgui.Create("DLabel", previewPanel)
    lblPreviewName:Dock(TOP)
    lblPreviewName:DockMargin(0, MenuUnit(10), 0, 0)
    lblPreviewName:SetFont("FracLO_Item")
    lblPreviewName:SetTextColor(Color(255, 255, 255))
    lblPreviewName:SetContentAlignment(5)
    lblPreviewName:SetText("Nothing picked")
    lblPreviewName:SizeToContentsY()
    -- the name types itself out whenever something else is looked at
    lblPreviewName.Paint = function(s, w, h)
        local text = hg.Kit.Fit(s:GetText(), "FracLO_Item", w - MenuUnit(16))
        hg.Kit.Text(hg.Kit.Say("loadout preview", text, 0, 0.3), "FracLO_Item", w / 2, h / 2, Color(236, 232, 224), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        return true
    end

    -- cost / price / level / status under the name
    local meta = vgui.Create("DPanel", previewPanel)
    meta:Dock(TOP)
    meta:SetTall(MenuUnit(30))
    meta:DockMargin(MenuUnit(14), MenuUnit(4), MenuUnit(14), 0)
    meta.Paint = function(s, w, h)
        local info = hover.info
        if not info then
            draw.SimpleText("Click to pack it, hold to buy it", TRAITOR_MENU_FONT, w / 2, h / 2, Color(100, 100, 100), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end
        local parts = { (info.cost or 0) .. " points", info.free and "Free" or FormatMoney(GetItemPrice(info)) }
        local lvl = tonumber(info.requiredLevel)
        if lvl and lvl > 1 then parts[#parts + 1] = "Level " .. lvl end
        local status, scol
        if AccessStateFn then
            local sel = hover.skill and (state.loadout.skillset == hover.id) or table.HasValue(state.loadout.weapons or {}, hover.id)
            status, scol = AccessStateFn(hover.id, info, sel)
        end
        surface.SetFont(TRAITOR_MENU_FONT)
        local left = table.concat(parts, "     ")
        local lw = surface.GetTextSize(left)
        local sw2 = status and (surface.GetTextSize(status) + MenuUnit(16)) or 0
        local total = lw + (status and (MenuUnit(14) + sw2) or 0)
        local x = w / 2 - total / 2
        draw.SimpleText(left, TRAITOR_MENU_FONT, x, h / 2, Color(170, 170, 170), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        if status then
            local cx = x + lw + MenuUnit(14)
            local c = scol or Color(200, 200, 200)
            draw.SimpleText(status, TRAITOR_MENU_FONT, cx + sw2 / 2, h / 2, c, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    local lblPreviewDesc = vgui.Create("DLabel", previewPanel)
    lblPreviewDesc:Dock(FILL)
    lblPreviewDesc:DockMargin(MenuUnit(10), MenuUnit(10), MenuUnit(10), MenuUnit(10))
    lblPreviewDesc:SetFont(TRAITOR_MENU_FONT)
    lblPreviewDesc:SetTextColor(Color(200, 200, 200))
    lblPreviewDesc:SetContentAlignment(7)
    lblPreviewDesc:SetWrap(true)
    lblPreviewDesc:SetText("")

    local previewIconMat = nil
    local iconPanel = vgui.Create("DPanel", previewPanel)
    iconPanel:Dock(TOP)
    iconPanel:SetTall(MenuUnit(260))
    iconPanel:DockMargin(MenuUnit(10), MenuUnit(10), MenuUnit(10), 0)

    -- the hovered item's numbers (calibre, capacity, protection, weight...)
    -- as a row of cells under the model; hidden when there are none
    local factsPanel = vgui.Create("DPanel", previewPanel)
    factsPanel:Dock(TOP)
    factsPanel:DockMargin(MenuUnit(14), MenuUnit(8), MenuUnit(14), 0)
    factsPanel:SetTall(0)
    factsPanel.Paint = function(s, w, h)
        local facts = hover.facts
        if not facts or #facts == 0 or h < 4 then return end
        local n = math.min(#facts, 4)
        local gap = MenuUnit(6)
        local cw = (w - gap * (n - 1)) / n
        local born = s.bornAt and math.Clamp((RealTime() - s.bornAt) / 0.3, 0, 1) or 1
        for i = 1, n do
            local f = facts[i]
            local k = math.Clamp(born * n - (i - 1) * 0.6, 0, 1)
            local x = (i - 1) * (cw + gap)
            draw.SimpleText(tostring(f[1] or ""), "ZCity_Traitor_Small", x + MenuUnit(8), MenuUnit(6), Color(140, 137, 131, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
            draw.SimpleText(tostring(f[2] or ""), TRAITOR_MENU_FONT, x + MenuUnit(8), h - MenuUnit(6), Color(230, 230, 230, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
        end
    end

    local function ArmorFacts(id)
        local key = string.sub(id, #"ent_armor_" + 1)
        for _, group in pairs(hg.armor or {}) do
            local data = istable(group) and group[key]
            if istable(data) then
                local out = {}
                local prot = tonumber(data.protection)
                if prot and prot > 0 then
                    local rating = prot >= 22 and "IV" or prot >= 16 and "III+" or prot >= 12 and "III" or prot >= 8 and "IIIA" or prot >= 4 and "II" or nil
                    out[#out + 1] = { "Protection", rating and (rating .. " (" .. prot .. ")") or tostring(prot) }
                end
                local mass = tonumber(data.mass)
                if mass and mass > 0 then out[#out + 1] = { "Weight", mass .. " kg" } end
                return out
            end
        end
    end

    local function SetFacts(facts)
        hover.facts = facts
        local has = facts and #facts > 0
        factsPanel:SetTall(has and MenuUnit(54) or 0)
        factsPanel.bornAt = has and RealTime() or nil
    end

    -- turning 3D model of the weapon; the flat icon is only a fallback for
    -- things with no model (attachments etc.)
    local previewModel = vgui.Create("DModelPanel", iconPanel)
    previewModel:Dock(FILL)
    previewModel:SetFOV(30)
    previewModel:SetAmbientLight(Color(60, 60, 60))
    previewModel:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
    previewModel:SetDirectionalLight(BOX_FRONT, Color(160, 160, 160))
    previewModel:SetDirectionalLight(BOX_RIGHT, Color(90, 90, 90))
    previewModel:SetVisible(false)
    previewModel.yaw, previewModel.pitch, previewModel.yawV = 30, 12, 20
    previewModel.dist, previewModel.center, previewModel.zoom = 60, Vector(), 1
    function previewModel:LayoutEntity(ent)
        if self.dragging then
            local mx, my = gui.MousePos()
            local dx, dy = mx - self.lastX, my - self.lastY
            self.lastX, self.lastY = mx, my
            self.yaw = self.yaw - dx * 0.45
            self.pitch = math.Clamp(self.pitch + dy * 0.3, -60, 60)
            self.yawV = -dx * 0.45 / math.max(FrameTime(), 0.001)
        else
            self.yawV = Lerp(FrameTime() * 2, self.yawV, 20)
            self.yaw = self.yaw + self.yawV * FrameTime()
        end
        self.zoomL = LerpFT(0.15, self.zoomL or self.zoom, self.zoom)
        local dir = Angle(self.pitch, self.yaw, 0):Forward()
        self:SetLookAt(self.center)
        self:SetCamPos(self.center + dir * self.dist * self.zoomL)
        ent:SetAngles(angle_zero)
    end
    function previewModel:PreDrawModel(ent)
        if hg.WeaponPreviewPreDraw then return hg.WeaponPreviewPreDraw(self, ent) end
        return true
    end
    function previewModel:OnMousePressed(code)
        if code ~= MOUSE_LEFT then return end
        self.dragging = true
        self.lastX, self.lastY = gui.MousePos()
        self:MouseCapture(true)
    end
    function previewModel:OnMouseReleased()
        self.dragging = false
        self:MouseCapture(false)
    end
    function previewModel:OnMouseWheeled(delta)
        self.zoom = math.Clamp(self.zoom - delta * 0.12, 0.45, 2)
        return true
    end

    -- mdl, plus the held weapon's bodygroups / arm hiding (hg.WeaponHandModel)
    -- same framing as the discoveries menu
    previewModel.fitMul = 1.75

    local function SetPreviewModel(mdl, bodygroups, hideArms)
        -- the same validity check discoveries uses: util.IsValidModel alone
        -- says no to models that exist but haven't been loaded yet, which
        -- left most previews blank
        local valid = hg.WeaponPreviewValidModel or util.IsValidModel
        if not isstring(mdl) or mdl == "" or not valid(mdl) then
            previewModel:SetVisible(false)
            return false
        end
        local key = mdl .. "|" .. tostring(bodygroups) .. "|" .. tostring(hideArms)
        if previewModel.key ~= key or not IsValid(previewModel.Entity) then
            previewModel.key = key
            previewModel:SetModel(mdl) -- fresh entity, so no leftover bone scales
            local ent = previewModel.Entity
            if IsValid(ent) then
                if hg.SetupWeaponPreview then
                    hg.SetupWeaponPreview(previewModel, mdl, bodygroups, hideArms)
                else
                    local mins, maxs = ent:GetRenderBounds()
                    previewModel.center = (mins + maxs) * 0.5
                    previewModel.dist = math.max((maxs - mins):Length(), 8) * 1.6
                end
                previewModel.yawV = 200 -- quick spin in on change
                previewModel.zoom = 1
            end
        end
        previewModel:SetVisible(true)
        return true
    end

    -- fractured: skillsets have no item model; they show you, dressed as you are
    -- (hat, face and all), head to toe and looking back at the viewer
    local you = { look = true, span = 82, z = 37 }
    local function SetPreviewPlayer()
        previewModel:SetVisible(false)
        if not iconPanel.showYou then iconPanel.showYou = RealTime() end
        iconPanel:SetTall(MenuUnit(370)) -- a person needs the height
        return true
    end

    iconPanel.Paint = function(pnl, w, h)
        if pnl.showYou then
            local K = hg.Kit
            local sx, sy = pnl:LocalToScreen(0, 0)
            K.Glow(w / 2, h * 0.45, w * 0.34, h * 0.6, 150, 143, 132, 70)
            local mx = math.Clamp((gui.MouseX() - sx - w / 2) / ScrW(), -0.5, 0.5)
            pnl.turn = K.To(pnl.turn or 0, mx, 4)
            you.yaw, you.light = 32 + pnl.turn * 40, previewPanel:GetAlpha() / 255 * 1.1
            K.Glow(w / 2, h * 0.95, w * 0.3, h * 0.045, 210, 204, 194, 70)
            K.PersonIn(0.35 + RealTime() - pnl.showYou, sx, sy, w, h, you)
            return
        end
        -- soft light pooled under the model
        if previewModel:IsVisible() then
            hg.Kit.Glow(w / 2, h * 0.82, w * 0.36, h * 0.13, 210, 204, 194, 60)
            return
        end
        if not previewIconMat then
            -- nothing hovered: a quiet placeholder instead of an empty box
            draw.SimpleText("Point at something to look at it", TRAITOR_MENU_FONT, w / 2, h / 2, Color(118, 115, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return
        end
        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetMaterial(previewIconMat)
        local matW = math.max(previewIconMat:Width(), 1)
        local matH = math.max(previewIconMat:Height(), 1)
        local iconScale = math.min(w / matW, h / matH)
        local iconW = matW * iconScale
        local iconH = matH * iconScale
        local iconX = (w - iconW) * 0.5
        local iconY = (h - iconH) * 0.5
        surface.DrawTexturedRect(iconX, iconY, iconW, iconH)
    end

    local function UpdatePreview(id, isSkill)
        previewIconMat = nil
        previewModel:SetVisible(false)
        if not isSkill and iconPanel.showYou then
            iconPanel.showYou = nil
            iconPanel:SetTall(MenuUnit(260))
        end

        if isSkill then
            local info = config.skillsets[id]
            SetFacts(nil)
            if info then
                hover.id, hover.info, hover.skill = id, info, true
                lblPreviewName:SetText(info.name or id)
                local text = info.desc or ""
                if istable(info.details) and #info.details > 0 then
                    local lines = {}
                    for i, d in ipairs(info.details) do lines[i] = "-  " .. d end
                    text = text .. "\n\n" .. table.concat(lines, "\n")
                end
                lblPreviewDesc:SetText(text)
                SetPreviewPlayer()
            end
            return
        end

        local info = config.items[id] or config.addons[id]
        if not info then return end

        -- cost / price / level / status now live on the meta line under the name
        hover.id, hover.info, hover.skill = id, info, false
        lblPreviewName:SetText(info.name or id)

        local desc = info.desc or "No description available."
        local swep = weapons.GetStored(id)

        -- facts: weapon numbers (shared with the floor callout), or armour stats
        local facts
        if swep and hg.WeaponFacts then
            local ok, res = pcall(hg.WeaponFacts, id)
            if ok and istable(res) then facts = res end
        elseif IsArmorItem(id) then
            facts = ArmorFacts(id)
        end
        SetFacts(facts)
        if swep then
            if isstring(swep.Instructions) and swep.Instructions ~= "" then
                desc = swep.Instructions
            end
            if swep.WepSelectIcon then
                if isstring(swep.WepSelectIcon) and swep.WepSelectIcon ~= "" then
                    previewIconMat = Material(swep.WepSelectIcon)
                elseif type(swep.WepSelectIcon) == "IMaterial" then
                    previewIconMat = swep.WepSelectIcon
                end
            end
            if not previewIconMat and isstring(swep.IconOverride) and swep.IconOverride ~= "" then
                previewIconMat = Material(swep.IconOverride)
            end
            -- exactly the model the discoveries menu shows
            if hg.WeaponPreviewModel then
                SetPreviewModel(hg.WeaponPreviewModel(id))
            else
                SetPreviewModel(swep.WorldModel)
            end
        elseif info.attachment and hg.attachmentsIcons and hg.attachmentsIcons[info.attachment] then
            previewIconMat = Material(hg.attachmentsIcons[info.attachment])
        end

        if not previewModel:IsVisible() and not swep and hg.WeaponPreviewModel then
            SetPreviewModel(hg.WeaponPreviewModel(id)) -- armour
        end
        if not previewModel:IsVisible() and isstring(info.model) then
            SetPreviewModel(info.model)
        end

        if not previewIconMat and isstring(info.icon) and info.icon ~= "" then
            previewIconMat = Material(info.icon)
        end

        -- extra line about what the loadout gives with it
        if isstring(info.note) then desc = desc .. "\n\n" .. info.note end
        lblPreviewDesc:SetText(desc)
    end

    local function GetAccessState(id, info, isSelected)
        if isSelected then return (IsUnlockedItem(id, info) or GetItemPrice(info) <= 0) and "Packed" or "Lent by the preset", Color(255, 255, 255) end
        if IsUnlockedItem(id, info) then return "Owned", Color(190, 190, 190) end

        local price = GetItemPrice(info)
        local ply = LocalPlayer()
        local level = IsValid(ply) and ply:GetXPLevel() or 1
        local requiredLevel = tonumber(info.requiredLevel) or 1
        if level < requiredLevel then return "Needs level " .. requiredLevel, Color(120, 120, 120) end

        local balance = IsValid(ply) and ply:GetFracture() or 0
        if balance >= price then return "Hold to buy for " .. FormatMoney(price), Color(235, 235, 235) end
        return "You need " .. FormatMoney(price), Color(110, 110, 110)
    end
    AccessStateFn = GetAccessState

    -- row icons: the weapon's select icon (or the armour / attachment icon),
    -- looked up once per id
    local iconCache = {}
    local function ItemIcon(id)
        local c = iconCache[id]
        if c ~= nil then return c or nil end
        local mat
        local swep = weapons.GetStored(id)
        if swep then
            local ic = swep.WepSelectIcon2 or swep.WepSelectIcon
            if isstring(ic) and ic ~= "" then mat = Material(ic)
            elseif type(ic) == "IMaterial" then mat = ic end
            if not mat and isstring(swep.IconOverride) and swep.IconOverride ~= "" then mat = Material(swep.IconOverride) end
        else
            local stored = scripted_ents.GetStored(id)
            local t = stored and stored.t
            if t and isstring(t.IconOverride) and t.IconOverride ~= "" then mat = Material(t.IconOverride) end
            local info = config.items[id] or config.addons[id]
            if not mat and info then
                if info.attachment and hg.attachmentsIcons and hg.attachmentsIcons[info.attachment] then
                    mat = Material(hg.attachmentsIcons[info.attachment])
                elseif isstring(info.icon) and info.icon ~= "" then
                    mat = Material(info.icon)
                end
            end
        end
        if mat and mat:IsError() then mat = nil end
        iconCache[id] = mat or false
        return mat
    end

    -- what the pill on the right of a row says, and how it looks
    local function RowStatus(id, info, isSelected, isDisabled)
        if isSelected then return (IsUnlockedItem(id, info) or GetItemPrice(info) <= 0) and "Packed" or "Lent", "eq" end
        if IsUnlockedItem(id, info) then
            if isDisabled then return "Clashes", "off" end
            return "Owned", "own"
        end
        local ply = LocalPlayer()
        local req = tonumber(info.requiredLevel) or 1
        if (IsValid(ply) and ply:GetXPLevel() or 1) < req then return "Level " .. req, "lvl" end
        local price = GetItemPrice(info)
        if (IsValid(ply) and ply:GetFracture() or 0) >= price then return FormatMoney(price), "buy" end
        return FormatMoney(price), "need"
    end

    local SMALL = "ZCity_Traitor_Small"
    -- status colours of the rows
    local ST = {
        eq = Color(250, 248, 243), own = Color(170, 166, 159), buy = Color(245, 243, 238),
        lvl = Color(115, 113, 108), need = Color(176, 92, 88), off = Color(110, 108, 104),
    }
    local PTS_SOME, PTS_NONE = Color(200, 200, 200), Color(120, 120, 120)
    -- owned, blocked by another item: asked a few times a second, not once a frame for
    -- every row. A click rebuilds the rows, so those are never late
    local function RowState(s, id, info)
        if (s.stateAt or 0) > RealTime() then return s.isSel, s.isOwn, s.isOff end
        s.stateAt = RealTime() + 0.2
        s.statusAt = nil
        s.isSel = table.HasValue(state.loadout.weapons, id)
        s.isOwn = IsUnlockedItem(id, info)
        s.isOff = s.isOwn and not s.isSel and HasWeaponConflict(config, state.loadout.weapons, id)
        return s.isSel, s.isOwn, s.isOff
    end

    -- the inside of a row: tick box, icon, name; points badge and status
    -- pill on the right. opt: indent, noIcon, prefix
    local function DrawRowItem(s, w, h, fg, name, id, info, isSelected, isDisabled, opt)
        opt = opt or {}
        local x = MenuUnit(14) + (opt.indent or 0)
        local cy = math.floor(h / 2)

        -- a tick, drawn as it is packed; an empty dot before that
        local bs = MenuUnit(15)
        local fill = s.selK or (isSelected and 1 or 0)
        if fill < 0.95 then hg.Kit.Disc(x + bs / 2, cy, MenuUnit(2), 200, 196, 188, (isDisabled and 60 or 130) * (1 - fill)) end
        if fill > 0.02 then hg.Kit.Tick(x, cy, bs, 250, 248, 243, 255, fill) end
        x = x + bs + MenuUnit(12)

        -- icon (space kept even without one, so names line up)
        if not opt.noIcon then
            local iw, ih = MenuUnit(58), h - MenuUnit(10)
            local mat = ItemIcon(id)
            if mat then
                local mw, mh = math.max(mat:Width(), 1), math.max(mat:Height(), 1)
                local sc = math.min(iw / mw, ih / mh)
                local dw, dh = mw * sc, mh * sc
                surface.SetMaterial(mat)
                surface.SetDrawColor(255, 255, 255, isDisabled and 70 or (isSelected and 255 or 200))
                surface.DrawTexturedRect(x + (iw - dw) / 2, cy - dh / 2, dw, dh)
            end
            x = x + iw + MenuUnit(12)
        end

        draw.SimpleText((opt.prefix or "") .. name, TRAITOR_MENU_FONT, x, cy, fg, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- points badge, fixed width so the column lines up
        local rx = w - MenuUnit(10)
        local bw, bh = MenuUnit(62), MenuUnit(24)
        local cost = tonumber(info.cost) or 0
        draw.SimpleText(cost .. (cost == 1 and " point" or " points"), SMALL, rx, cy, cost > 0 and PTS_SOME or PTS_NONE, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        rx = rx - bw - MenuUnit(8)

        -- status pill
        if not s.statusAt or s.statusAt < RealTime() or s.statusSel ~= isSelected or s.statusOff ~= isDisabled then
            s.statusAt, s.statusSel, s.statusOff = RealTime() + 0.25, isSelected, isDisabled
            s.stText, s.stKind = RowStatus(id, info, isSelected, isDisabled)
            surface.SetFont(SMALL)
            s.stW = surface.GetTextSize(s.stText)
        end
        local text, kind, tw = s.stText, s.stKind, s.stW
        local pw = tw + MenuUnit(18)
        local px, py = rx - pw, cy - bh / 2
        if kind == "eq" then
            draw.SimpleText(text, SMALL, px + pw / 2, cy, ST.eq, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        else
            local tc = ST[kind] or ST.own
            if kind == "lvl" then
                -- tiny padlock before the level
                local lx, ly = px - MenuUnit(14), cy - MenuUnit(2)
                surface.SetDrawColor(120, 120, 120, 255)
                surface.DrawRect(lx, ly, MenuUnit(9), MenuUnit(7))
                surface.DrawOutlinedRect(lx + MenuUnit(2), ly - MenuUnit(5), MenuUnit(5), MenuUnit(6), 1)
            end
            draw.SimpleText(text, SMALL, px + pw / 2, cy, tc, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            -- buyable: say how, on hover
            if kind == "buy" and (s.hovK or 0) > 0.05 and not s.holdStart then
                draw.SimpleText("Hold to buy", SMALL, px - MenuUnit(10), cy, Color(160, 160, 160, 255 * s.hovK), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
            end
        end
    end

    -- rows fade in one after another the first time the list is built
    local listBuilt = false
    local function Born(btn, idx)
        if listBuilt then return end
        btn:SetAlpha(0)
        btn.bornAt = RealTime() + 0.2 + idx * 0.025
        btn.Think = function(s)
            if not s.bornAt then return end
            local k = math.Clamp((RealTime() - s.bornAt) / 0.25, 0, 1)
            s:SetAlpha(255 * k)
            if k >= 1 then s.bornAt = nil end
        end
    end

    local function CloseEarlyUnlock()
        if IsValid(earlyUnlockFrame) then
            earlyUnlockFrame:Remove()
        end
        earlyUnlockFrame = nil
    end

    local function OpenEarlyUnlock(id, info)
        CloseEarlyUnlock()

        local requiredLevel = tonumber(info.requiredLevel) or 1
        local earlyPrice = math.floor(GetItemPrice(info) * 4)

        local frame = vgui.Create("DFrame")
        earlyUnlockFrame = frame
        frame:SetSize(MenuUnit(430), MenuUnit(260))
        frame:Center()
        frame:SetTitle("")
        frame:ShowCloseButton(false)
        frame:SetDraggable(false)
        frame:MakePopup()
        frame:SetDeleteOnClose(true)
        frame.Paint = function(panel, w, h)
            hg.Kit.Paper(MenuUnit(4), MenuUnit(4), w - MenuUnit(10), h - MenuUnit(10), 19, 18, 18, 252, 7)
        end
        frame.OnRemove = function()
            if earlyUnlockFrame == frame then earlyUnlockFrame = nil end
        end

        local body = vgui.Create("DPanel", frame)
        body:Dock(FILL)
        body:DockPadding(MenuUnit(18), MenuUnit(18), MenuUnit(18), MenuUnit(18))
        body.Paint = function() end

        local title = vgui.Create("DLabel", body)
        title:Dock(TOP)
        title:SetFont(TRAITOR_POINTS_FONT)
        title:SetTextColor(Color(255, 255, 255))
        title:SetContentAlignment(5)
        title:SetText("Unlock it early?")
        title:SizeToContentsY()

        local name = vgui.Create("DLabel", body)
        name:Dock(TOP)
        name:DockMargin(0, MenuUnit(12), 0, 0)
        name:SetFont(TRAITOR_MENU_FONT)
        name:SetTextColor(Color(220, 220, 220))
        name:SetContentAlignment(5)
        name:SetText(info.name or id)
        name:SizeToContentsY()

        local req = vgui.Create("DLabel", body)
        req:Dock(TOP)
        req:DockMargin(0, MenuUnit(12), 0, 0)
        req:SetFont(TRAITOR_MENU_FONT)
        req:SetTextColor(Color(120, 120, 120))
        req:SetContentAlignment(5)
        req:SetText("It normally needs level " .. requiredLevel)
        req:SizeToContentsY()

        local price = vgui.Create("DLabel", body)
        price:Dock(TOP)
        price:DockMargin(0, MenuUnit(8), 0, 0)
        price:SetFont(TRAITOR_POINTS_FONT)
        price:SetTextColor(Color(235, 235, 235))
        price:SetContentAlignment(5)
        price:SetText(FormatMoney(earlyPrice))
        price:SizeToContentsY()

        local buttons = vgui.Create("DPanel", body)
        buttons:Dock(BOTTOM)
        buttons:SetTall(MenuUnit(TRAITOR_LIST_BUTTON_HEIGHT))
        buttons.Paint = function() end

        local no = vgui.Create("DButton", buttons)
        no:Dock(RIGHT)
        no:SetWide(MenuUnit(110))
        no:SetText("")
        no:SetFont(TRAITOR_MENU_FONT)
        no:SetTextColor(Color(255, 255, 255))
        no.Paint = function(panel, w, h)
            panel.k = LerpFT(0.2, panel.k or 0, panel:IsHovered() and 1 or 0)
            hg.Kit.Painted("No", TRAITOR_MENU_FONT, w / 2, h / 2, 1, panel.k)
            return true
        end
        no.DoClick = function()
            surface.PlaySound(SOUND_SETTINGS_CLICK)
            CloseEarlyUnlock()
        end

        local yes = vgui.Create("DButton", buttons)
        yes:Dock(RIGHT)
        yes:DockMargin(0, 0, MenuUnit(8), 0)
        yes:SetWide(MenuUnit(110))
        yes:SetFont(TRAITOR_MENU_FONT)
        yes:SetTextColor(Color(235, 235, 235))
        yes.Paint = function(panel, w, h)
            panel.k = LerpFT(0.2, panel.k or 0, panel:IsHovered() and 1 or 0)
            hg.Kit.Painted("Yes", TRAITOR_MENU_FONT, w / 2, h / 2, 1, panel.k)
        end
        yes:SetText("")
        -- early unlocks are bought by holding YES too
        MakeHoldToBuy(yes, function() return IsValid(LocalPlayer()) end, function()
            XP.RequestPurchase(id, true)
            CloseEarlyUnlock()
        end)
    end

    -- in the loadout already, lent by a preset: a click takes it out, it doesn't buy it
    local function InLoadout(id)
        return state.loadout.skillset == id or table.HasValue(state.loadout.weapons or {}, id)
    end

    local function TryBuy(id, info)
        if IsUnlockedItem(id, info) or InLoadout(id) then return false end

        local ply = LocalPlayer()
        local level = IsValid(ply) and ply:GetXPLevel() or 1
        local requiredLevel = tonumber(info.requiredLevel) or 1
        if level < requiredLevel then
            if info.free then
                -- Free level-gated items cannot be bought early; just block
                -- selection until the player reaches the required level.
                surface.PlaySound("buttons/button10.wav")
                return true
            end
            OpenEarlyUnlock(id, info)
            surface.PlaySound(SOUND_SETTINGS_CLICK)
            return true
        end

        if XP and XP.RequestPurchase then
            XP.RequestPurchase(id)
            surface.PlaySound(SOUND_SETTINGS_CLICK)
        end
        return true
    end

    -- an item a press should start a hold-to-buy on: not owned, level reached, affordable
    local function CanHoldBuy(id, info)
        if not info or info.free or IsUnlockedItem(id, info) or InLoadout(id) then return false end
        local ply = LocalPlayer()
        if not IsValid(ply) then return false end
        if (ply:GetXPLevel() or 1) < (tonumber(info.requiredLevel) or 1) then return false end
        return (ply:GetFracture() or 0) >= GetItemPrice(info)
    end

    local function HoldBuy(btn, id, info)
        MakeHoldToBuy(btn, function() return CanHoldBuy(id, info) end, function()
            if XP and XP.RequestPurchase then XP.RequestPurchase(id) end
        end)
    end

    UpdateUI = function()
        loadoutScroll:Clear()
        state.loadout = SanitizeLoadout(config, state.loadout, XP and XP.UnlocksReady)

        local currentPoints = GetLoadoutPoints(config, state.loadout)
        local balance = IsValid(LocalPlayer()) and LocalPlayer():GetFracture() or 0
        -- points now have their own bar above; this line keeps the balance
        lblPoints:SetText("You have " .. FormatMoney(balance))
        lblPoints:SetTextColor(Color(255, 255, 255))

        -- header search / filter chips
        local function PassesFilter(id, info, selected)
            if filter.text ~= "" then
                local name = string.lower((info and info.name) or id)
                if not string.find(name, filter.text, 1, true) and not string.find(string.lower(id), filter.text, 1, true) then
                    return false
                end
            end
            local m = filter.mode
            if m == "equipped" then return selected end
            if m == "owned" then return IsUnlockedItem(id, info) end
            if m == "afford" then
                return not IsUnlockedItem(id, info) and (info.free or GetItemPrice(info) <= balance)
            end
            return true
        end
        local shownRows = 0

        local function AddCategory(title, sub)
            local cat = vgui.Create("DPanel", loadoutScroll)
            cat:Dock(TOP)
            cat:SetTall(MenuUnit(44))
            cat:DockMargin(0, MenuUnit(14), 0, MenuUnit(4))
            cat.Paint = function(s, w, h)
                draw.SimpleText(hg.Kit.Say("loadout " .. title, title, 0.25), "FracLO_Item", 0, h / 2, Color(235, 235, 235), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                if sub then draw.SimpleText(sub, TRAITOR_MENU_FONT, w, h / 2, Color(140, 137, 131), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER) end
            end
        end
        local function CountOwned(armor)
            local o, t = 0, 0
            for _, id in ipairs(config.itemOrder) do
                local info = config.items[id]
                if info and IsArmorItem(id) == armor then
                    t = t + 1
                    if IsUnlockedItem(id, info) then o = o + 1 end
                end
            end
            return o .. " of " .. t .. " owned"
        end

        if config.skillsets and next(config.skillsets) then
            local skillIds = {}
            for _, id in ipairs(config.skillsetOrder) do
                if PassesFilter(id, config.skillsets[id], state.loadout.skillset == id) then skillIds[#skillIds + 1] = id end
            end
            if #skillIds > 0 then AddCategory("Skillsets") end
            for _, id in ipairs(skillIds) do
                shownRows = shownRows + 1
                local skillId, skillInfo = id, config.skillsets[id]
                local btn = vgui.Create("DButton", loadoutScroll)
                btn:Dock(TOP)
                btn:SetTall(MenuUnit(TRAITOR_LIST_BUTTON_HEIGHT))
                btn:DockMargin(0, 0, 0, MenuUnit(TRAITOR_BUTTON_SPACING))
                btn:SetText("")
                btn.Paint = function(s, w, h)
                    local isSelected = state.loadout.skillset == skillId
                    local rnd = state.loadout.random and IsUnlockedItem(skillId, skillInfo) or nil
                    if state.loadout.random then rnd = rnd or false isSelected = false end
                    local fg = PaintLoadoutRow(s, w, h, isSelected, false, rnd, "skill:" .. skillId)
                    DrawRowItem(s, w, h, fg, skillInfo.name, skillId, skillInfo, isSelected, false, { noIcon = true })
                end
                Born(btn, shownRows)
                HoldBuy(btn, skillId, skillInfo)
                btn.OnCursorEntered = function()
                    UpdatePreview(skillId, true)
                end
                btn.DoClick = function()
                    if TryBuy(skillId, skillInfo) then return end
                    if state.loadout.random then surface.PlaySound("buttons/button10.wav") return end

                    local oldSkillset = state.loadout.skillset
                    local oldCost = config.skillsets[oldSkillset] and config.skillsets[oldSkillset].cost or 0
                    local costDiff = skillInfo.cost - oldCost
                    if skillId == "damned" and oldSkillset ~= "damned" then
                        -- the Damned start with nothing: everything else goes
                        state.loadout.weapons = {}
                    elseif currentPoints + costDiff > config.maxPoints then
                        surface.PlaySound("buttons/button10.wav")
                        return
                    end
                    state.loadout.skillset = skillId
                    SaveLoadout(roleId)
                    UpdateUI()
                    surface.PlaySound(SOUND_MENU_SELECT)
                end
            end
        end

        local function AddItemButton(id)
            local info = config.items[id]
            local btn = vgui.Create("DButton", loadoutScroll)
            btn:Dock(TOP)
            btn:SetTall(MenuUnit(TRAITOR_LIST_BUTTON_HEIGHT))
            btn:DockMargin(0, 0, 0, MenuUnit(TRAITOR_BUTTON_SPACING))
            btn:SetText("")
            btn.Paint = function(s, w, h)
                local isSelected, isUnlocked, isDisabled = RowState(s, id, info)
                local rnd
                if state.loadout.random then rnd, isSelected, isDisabled = isUnlocked, false, false end
                local fg = PaintLoadoutRow(s, w, h, isSelected, isDisabled, rnd, id)
                DrawRowItem(s, w, h, fg, info.name, id, info, isSelected, isDisabled)
            end
            Born(btn, shownRows)
            HoldBuy(btn, id, info)
            btn.OnCursorEntered = function()
                UpdatePreview(id, false)
            end
            btn.DoClick = function()
                if TryBuy(id, info) then return end
                if state.loadout.random then surface.PlaySound("buttons/button10.wav") return end

                local isDisabled = not table.HasValue(state.loadout.weapons, id) and HasWeaponConflict(config, state.loadout.weapons, id)
                if isDisabled then
                    surface.PlaySound("buttons/button10.wav")
                    return
                end
                if table.HasValue(state.loadout.weapons, id) then
                    table.RemoveByValue(state.loadout.weapons, id)
                    local addonOrder = config.addonOrder[id]
                    if addonOrder then
                        for _, addonId in ipairs(addonOrder) do
                            table.RemoveByValue(state.loadout.weapons, addonId)
                        end
                    end
                else
                    -- packing something is the end of being Damned
                    if state.loadout.skillset == "damned" then
                        state.loadout.skillset = "none"
                    elseif currentPoints + info.cost > config.maxPoints then
                        surface.PlaySound("buttons/button10.wav")
                        return
                    end
                    table.insert(state.loadout.weapons, id)
                end
                SaveLoadout(roleId)
                UpdateUI()
                surface.PlaySound(SOUND_MENU_SELECT)
            end

            local addonOrder = config.addonOrder[id]
            -- random mode: show the attachments of owned guns, so they can be bought / seen as blue
            local showAddons = table.HasValue(state.loadout.weapons, id) or (state.loadout.random and IsUnlockedItem(id, info))
            if addonOrder and showAddons then
                for _, addonId in ipairs(addonOrder) do
                    local addonKey, addonInfo = addonId, config.addons[addonId]
                    if addonInfo then
                        local addonBtn = vgui.Create("DButton", loadoutScroll)
                        addonBtn:Dock(TOP)
                        addonBtn:SetTall(MenuUnit(TRAITOR_ADDON_BUTTON_HEIGHT))
                        addonBtn:DockMargin(MenuUnit(20), 0, 0, MenuUnit(TRAITOR_BUTTON_SPACING))
                        addonBtn:SetText("")
                        addonBtn.Paint = function(s, w, h)
                            local isSelected = table.HasValue(state.loadout.weapons, addonKey)
                            local rnd
                            if state.loadout.random then rnd, isSelected = IsUnlockedItem(addonKey, addonInfo), false end
                            local fg = PaintLoadoutRow(s, w, h, isSelected, false, rnd, addonKey)
                            -- attachments hang off their gun: a short elbow line on the left
                            surface.SetDrawColor(255, 255, 255, 45)
                            surface.DrawRect(MenuUnit(10), 0, 1, math.floor(h / 2))
                            surface.DrawRect(MenuUnit(10), math.floor(h / 2), MenuUnit(8), 1)
                            DrawRowItem(s, w, h, fg, addonInfo.name, addonKey, addonInfo, isSelected, false, { indent = MenuUnit(10) })
                        end
                        Born(addonBtn, shownRows)
                        HoldBuy(addonBtn, addonKey, addonInfo)
                        addonBtn.OnCursorEntered = function()
                            UpdatePreview(addonKey, false)
                        end
                        addonBtn.DoClick = function()
                            if state.loadout.random then
                                if not TryBuy(addonKey, addonInfo) then surface.PlaySound("buttons/button10.wav") end
                                return
                            end
                            if not table.HasValue(state.loadout.weapons, id) then
                                surface.PlaySound("buttons/button10.wav")
                                return
                            end
                            if TryBuy(addonKey, addonInfo) then return end
                            if table.HasValue(state.loadout.weapons, addonKey) then
                                table.RemoveByValue(state.loadout.weapons, addonKey)
                            else
                                if currentPoints + addonInfo.cost > config.maxPoints then
                                    surface.PlaySound("buttons/button10.wav")
                                    return
                                end
                                table.insert(state.loadout.weapons, addonKey)
                            end
                            SaveLoadout(roleId)
                            UpdateUI()
                            surface.PlaySound(SOUND_MENU_SELECT)
                        end
                    end
                end
            end
        end

        local function ItemPasses(id)
            local info = config.items[id]
            return info and PassesFilter(id, info, table.HasValue(state.loadout.weapons or {}, id))
        end
        for _, armor in ipairs({ false, true }) do
            local ids = {}
            for _, id in ipairs(config.itemOrder) do
                if IsArmorItem(id) == armor and ItemPasses(id) then ids[#ids + 1] = id end
            end
            if #ids > 0 then
                AddCategory(armor and "Armor" or "Weapons and items", CountOwned(armor))
                for _, id in ipairs(ids) do
                    shownRows = shownRows + 1
                    AddItemButton(id)
                end
            end
        end

        if shownRows == 0 then
            local empty = vgui.Create("DPanel", loadoutScroll)
            empty:Dock(TOP)
            empty:DockMargin(0, MenuUnit(40), 0, 0)
            empty:SetTall(MenuUnit(60))
            empty.Paint = function(s, w, h)
                draw.SimpleText("Nothing matches.", TRAITOR_POINTS_FONT, w / 2, h / 2 - MenuUnit(10), Color(150, 150, 150), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                draw.SimpleText("Try another filter or clear the search.", TRAITOR_MENU_FONT, w / 2, h / 2 + MenuUnit(18), Color(100, 100, 100), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
        end
    end

    UpdateUI()
    listBuilt = true -- later rebuilds (equip, filter, purchase) appear at once

    local unlockHook = "ZCity_TraitorLoadout_" .. roleId
    hook.Add("HG_XPUnlocksUpdated", unlockHook, function()
        if not IsValid(editorPanel) then
            hook.Remove("HG_XPUnlocksUpdated", unlockHook)
            return
        end

        -- after a purchase the owned set changed: re-sanitize with ownership
        -- enforced so anything no longer affordable is dropped and saved
        state.loadout = SanitizeLoadout(config, state.loadout, true)
        SaveLoadout(roleId)
        if UpdateUI then UpdateUI() end
    end)

    editorPanel.OnRemove = function()
        hook.Remove("HG_XPUnlocksUpdated", unlockHook)
        if IsValid(earlyUnlockFrame) then earlyUnlockFrame:Remove() end
    end
end

-- name, model and so on of anything the loadout sells, and which list it is in
function hg.LoadoutItem(id)
    for _, config in pairs(RoleConfigs) do
        for _, group in ipairs({ "items", "addons", "skillsets" }) do
            local found = config[group] and config[group][id]
            if found then return found, group end
        end
    end
end

-- fonts for the role select screen (same serif as the settings menu)
local function LoadoutFonts()
    local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
    local K = hg.Kit
    local function mk(name, size, weight, head)
        surface.CreateFont(name, { font = head and K.HEAD or face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, antialias = true, extended = true })
    end
    mk("FracLO_Title", 84, 400, true)
    mk("FracLO_Head", 54, 400, true)
    mk("FracLO_Item", 34, 400, true)
    mk("FracLO_Body", 30, 400)
    mk("FracLO_Small", 21, 400)
    mk("FracLO_Button", 32, 400)
    mk("FracLO_Huge", 168, 400, true)
end
LoadoutFonts()
hook.Add("OnScreenSizeChanged", "FracLoadout_Fonts", LoadoutFonts)

local function LUnit(n) return math.floor(n * ScrH() / 1080) end

function hg.DrawLoadoutMenu(parentPanel)
    local K = hg.Kit
    local onBackground = IsValid(parentPanel:GetParent()) and parentPanel:GetParent().FracBackground
    local openT = RealTime()
    local w, h = parentPanel:GetSize()

    -- layout: the screen splits into two tall halves, one per role, divided by a
    -- crack down the middle; small heading on top, Return at the bottom centre
    local topY = LUnit(200)
    local botY = h - LUnit(150)

    -- jagged crack between the halves (fixed shape per open)
    local crack = {}
    do
        local y, x = topY - LUnit(12), w / 2 -- starts under the level line
        crack[1] = { x, y }
        while y < botY + LUnit(40) do
            y = y + LUnit(math.random(26, 60))
            x = w / 2 + LUnit(math.random(-9, 9))
            crack[#crack + 1] = { x, math.min(y, botY + LUnit(40)) }
        end
    end

    local halves = {}

    parentPanel:SetAlpha(0)
    parentPanel.Paint = function(self, pw, ph)
        if not onBackground then
            if hg.DrawBlur then hg.DrawBlur(self, 4) end
            surface.SetDrawColor(6, 6, 6, 245)
            surface.DrawRect(0, 0, pw, ph)
        end
        local now = RealTime()
        local a = math.Clamp((now - openT) / 0.4, 0, 1)

        draw.SimpleText(K.Say("loadout title", "Loadout", 0.05), "FracLO_Title", pw / 2, LUnit(72), Color(236, 232, 224, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText("Each role keeps its own", "FracLO_Small", pw / 2, LUnit(120), Color(150, 147, 141, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        -- your level, rank and progress to the next level
        do
            local lvl, frac, rem, need, rank = LevelInfo()
            local k = math.ease.OutCubic(math.Clamp((now - openT - 0.3) / 0.8, 0, 1))
            local line = "Level " .. lvl .. (rank and (", " .. rank) or "")
            draw.SimpleText(line, "FracLO_Small", pw / 2, LUnit(148), Color(215, 215, 215, 255 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            local bw, by = LUnit(280), LUnit(170)
            surface.SetDrawColor(255, 255, 255, 30 * a)
            surface.DrawRect(pw / 2 - bw / 2, by, bw, 1)
            K.Stroke(pw / 2 - bw / 2, by - LUnit(5), bw, LUnit(10), frac * k, 226, 222, 214, 235 * a)
            if need > 0 then
                draw.SimpleText(rem .. " of " .. need .. " xp", "ZCity_Traitor_Small", pw / 2 + bw / 2 + LUnit(10), by + 1, Color(110, 110, 110, 255 * a * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            else
                draw.SimpleText("Top level", "ZCity_Traitor_Small", pw / 2 + bw / 2 + LUnit(10), by + 1, Color(110, 110, 110, 255 * a * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end

        -- crack draws itself downwards on open
        local prog = math.Clamp((now - openT - 0.1) / 0.6, 0, 1)
        local upto = prog * (#crack - 1)
        for i = 1, #crack - 1 do
            if upto <= i - 1 then break end
            local f = math.min(1, upto - (i - 1))
            local p, q = crack[i], crack[i + 1]
            local ex, ey = p[1] + (q[1] - p[1]) * f, p[2] + (q[2] - p[2]) * f
            K.Line(p[1] + 2, p[2], ex + 2, ey, 3, 0, 0, 0, 170)
            K.Line(p[1], p[2], ex, ey, 1.6, 225, 222, 214, 150)
        end
    end
    parentPanel:AlphaTo(255, 0.15, 0)

    local cards = {
        {
            roleId = "hero",
            title = "Hero",
            desc = "Protect the innocent.",
            points = tostring(RoleConfigs.hero.maxPoints) .. " points to spend",
            features = "Weapons, armor and attachments"
        },
        {
            roleId = "traitor",
            title = "Traitor",
            desc = "Kill them all, unseen.",
            points = tostring(RoleConfigs.traitor.maxPoints) .. " points to spend",
            features = "Weapons, tools and poisons"
        }
    }

    for i, info in ipairs(cards) do
        local cardInfo = info
        local delay = 0.2 + (i - 1) * 0.15

        local hx = (i - 1) * (w / 2)
        local half = vgui.Create("DButton", parentPanel)
        half:SetPos(hx, topY)
        half:SetSize(w / 2, botY - topY)
        half:SetText("")
        half:SetAlpha(0)
        half:AlphaTo(255, 0.4, delay)
        half.hov, half.dim = 0, 0
        halves[i] = half
        half.Think = function(self)
            local hot = self:IsHovered()
            local other = halves[3 - i]
            self.hov = LerpFT(0.15, self.hov, hot and 1 or 0)
            self.dim = LerpFT(0.15, self.dim, (IsValid(other) and other:IsHovered()) and 1 or 0)
            if hot and not self.wasHot then surface.PlaySound("ui/buttonrollover.wav") end
            self.wasHot = hot
        end
        half.Paint = function(self, cw, ch)
            local k, d = self.hov, self.dim
            local rise = (1 - math.Clamp((RealTime() - openT - delay) / 0.6, 0, 1)) ^ 3 * LUnit(40)
            local cx, cy = cw / 2, ch * 0.46 + rise - k * LUnit(14)

            local v = Lerp(d, 238, 90)
            local sub = Lerp(d, 140, 60)
            local tw = K.TextW(info.title, "FracLO_Huge")
            local r, g, b = 150, 24, 20
            if info.roleId == "hero" then r, g, b = 38, 66, 118 end
            -- the role's colour is brushed behind its name while you look at it
            K.Stroke(cx - tw * 0.62, cy - LUnit(86), tw * 1.34, LUnit(172), k, r, g, b, 235)
            K.Text(K.Say("loadout role" .. i, info.title, 0.2 + i * 0.12, 0.6), "FracLO_Huge", cx, cy, Color(v, v * 0.985, v * 0.955), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(info.desc, "FracLO_Body", cx, cy + LUnit(120), Color(sub + 30, sub + 28, sub + 23), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(info.features, "FracLO_Small", cx, cy + LUnit(164), Color(sub, sub, sub), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            draw.SimpleText(info.points, "FracLO_Small", cx, cy + LUnit(194), Color(sub, sub, sub), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            return true
        end
        half.DoClick = function()
            surface.PlaySound(SOUND_MENU_SELECT)
            OpenRoleEditor(parentPanel, cardInfo.roleId, parentPanel)
        end
    end

    local backBtn = vgui.Create("DButton", parentPanel)
    backBtn:SetSize(LUnit(240), LUnit(56))
    backBtn:SetPos(w / 2 - LUnit(120), h - LUnit(100))
    backBtn:SetText("")
    backBtn.hov = 0
    backBtn.Think = function(self)
        local hot = self:IsHovered()
        self.hov = LerpFT(0.2, self.hov, hot and 1 or 0)
    end
    backBtn.Paint = function(self, bw, bh)
        K.Painted("Return", "FracLO_Item", bw / 2, bh / 2, 1, self.hov)
        return true
    end
    backBtn.DoClick = function()
        surface.PlaySound(SOUND_SETTINGS_CLICK)
        CloseToMainMenu(parentPanel)
    end
end

hg.DrawTraitorLoadout = hg.DrawLoadoutMenu

-- The loadout as its own menu (like the settings menu): the pause menu closes
-- while it's open and comes back when you leave it.
--   hg.OpenLoadoutMenu({ fromPause = true })
local LoadoutScreen
function hg.OpenLoadoutMenu(opts)
    opts = opts or {}
    if IsValid(LoadoutScreen) then LoadoutScreen:Remove() end

    local host = vgui.Create("EditablePanel")
    host:SetPos(0, 0)
    host:SetSize(ScrW(), ScrH())
    host.FromPause = opts.fromPause and true or false
    host.FracBackground = true
    hg.Kit.CoverWorld(host)
    host.Paint = function(self, w, h)
        hg.Kit.Ground(w, h, 0.5, 0.42, 1)
        -- festive colours, when a theme is on
        if hg.FracThemeTint then
            local r, g, b = hg.FracThemeTint(40, 40, 40, 255)
            if r ~= 40 or g ~= 40 or b ~= 40 then hg.Kit.Grad("d", 0, h * 0.4, w, h * 0.6, r, g, b, 150) end
        end
    end

    -- leaving the card screen (its RETURN button) lands here via CloseToMainMenu
    function host:ResetCurrentPanel()
        self:Return()
    end

    function host:Return()
        if self.Closing then return end
        self.Closing = true
        hg.Kit.GoBack(self, self.FromPause)
    end

    local pp = vgui.Create("DPanel", host)
    pp:SetPos(0, 0)
    pp:SetSize(ScrW(), ScrH())
    hg.DrawLoadoutMenu(pp)


    host:MakePopup() -- fades in by itself (cl_frac_menu_transitions)
    LoadoutScreen = host
    local UI = hg.settingsUI
    if UI and UI.Music and UI.Music.Play then UI.Music.Play("loadout") end
    return host
end

concommand.Add("hg_loadout", function()
    hg.OpenLoadoutMenu()
end)

-- Escape while the loadout is open goes back instead of opening the pause menu on top
hook.Add("OnShowZCityPause", "FracLoadoutMenu", function()
    if IsValid(LoadoutScreen) then
        LoadoutScreen:Return()
        return false
    end
end)