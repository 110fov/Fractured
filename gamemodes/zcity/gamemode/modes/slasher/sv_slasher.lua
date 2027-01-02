MODE.name = "slasher"
MODE.PrintName = "Slasher"

MODE.ForBigMaps = false
MODE.ROUND_TIME = 600

MODE.LootSpawn = true
MODE.Chance = 0.04

-- Until the slasher walks in this is Homicide Regular for everyone else: its intro.
-- Nobody else has a part in it: no traitor, no hero.
-- Nothing to fight him with lies around: no blade, no club, no gun, no glass bottle, no lighter.
MODE.NoWeaponLoot = true -- (libraries/sv_lootspawn.lua: no nails either)
local LOOT = {
    {15,"weapon_smallconsumable"}, {12,"weapon_bigconsumable"}, {3,"weapon_hg_bottlewater"}, {2.5,"weapon_hg_milkbig"},
    {8,"weapon_bandage_sh"}, {1.5,"weapon_bigbandage_sh"}, {8,"weapon_tourniquet"}, {6,"weapon_painkillers"}, {5,"weapon_bloodbag"},
    {1,"weapon_medkit_sh"}, {0.5,"weapon_needle"}, {0.5,"weapon_thiamine"}, {0.6,"weapon_betablock"},
    {7,"weapon_ducttape"}, {5,"hg_flashlight"}, {2,"weapon_walkie_talkie"}, {3,"weapon_hg_cigs"}, {2,"weapon_tzp"},
    {0.8,"weapon_morphine"}, {0.6,"weapon_fentanyl"}, {0.5,"weapon_heroin"}, {0.7,"weapon_ketamine"}, {0.5,"weapon_thebaine"}, {0.5,"weapon_oxymorphone"}, {0.7,"weapon_adrenaline"}, {0.6,"weapon_naloxone"},
}
function MODE:GetLootTable() return LOOT end

-- the slasher: shrugs most of it off and does not get tired
-- blood, close: what comes back and what closes up by itself in a second; limb: how broken anything of him can get
local SLASHER = { hurt = 0.22, health = 400, stamina = 900, regen = 3, pain = 12, shock = 4, blood = 12, close = 3, limb = 0.4 }

local function Harden(ply)
    local org = ply.organism
    if not org then return end
    org.hgTough = SLASHER.hurt
    -- nothing takes him off his feet (sv_util.lua: hg.StaysUp)
    org.hgSteady = true
    ply:SetNWBool("hgSteady", true)
    if istable(org.stamina) then
        org.stamina.max, org.stamina.range, org.stamina[1] = SLASHER.stamina, SLASHER.stamina, SLASHER.stamina
        org.stamina.regen = SLASHER.regen
    end
    ply:SetMaxHealth(SLASHER.health)
    ply:SetHealth(SLASHER.health)
end
hook.Add("Org Clear", "slasher_tough", function(org)
    if org.hgSteady and IsValid(org.owner) and org.owner:IsPlayer() then org.owner:SetNWBool("hgSteady", false) end
    org.hgTough, org.hgSteady = nil, nil
end)

local function Cap(org, key, most)
    if isnumber(org[key]) and org[key] > most then org[key] = most end
end
local function Close(list, much)
    for _, wound in pairs(list or {}) do
        if isnumber(wound[1]) then wound[1] = math.max(wound[1] - much, 0) end
    end
end
local LIMBS = { "lleg", "rleg", "larm", "rarm", "chest", "pelvis", "spine1", "spine2", "spine3", "pneumothorax" }
hook.Add("Org Think", "slasher_tough", function(ply, org, dt)
    if not org.hgTough or not ply:IsPlayer() or not ply:Alive() then return end
    Cap(org, "pain", SLASHER.pain)
    Cap(org, "avgpain", SLASHER.pain)
    Cap(org, "painadd", SLASHER.pain)
    Cap(org, "shock", SLASHER.shock)
    Cap(org, "disorientation", 0.3)
    Cap(org, "immobilization", 2)
    Cap(org, "seizure", 0)
    Cap(org, "tranquilizer", 0)
    org.stun, org.lightstun, org.unconUntil = 0, 0, nil
    for _, key in ipairs(LIMBS) do Cap(org, key, SLASHER.limb) end
    dt = dt or 0
    Close(org.wounds, SLASHER.close * dt)
    Close(org.arterialwounds, SLASHER.close * dt)
    if isnumber(org.internalBleed) then org.internalBleed = math.max(org.internalBleed - SLASHER.close * dt, 0) end
    if isnumber(org.blood) and org.blood > 0 and org.blood < 5000 then org.blood = math.min(org.blood + SLASHER.blood * dt, 5000) end
    if hg.SteadyAwake(org) and isnumber(org.consciousness) then org.consciousness = math.max(org.consciousness, 0.9) end
end)
local function shuffle(tbl)
    local len = #tbl
    for i = len, 2, -1 do
      local j = math.random(i)
      tbl[i], tbl[j] = tbl[j], tbl[i]
    end
end

function MODE:AssignTeams()
    local players = player.GetAll()
    local numPlayers = #players
    shuffle(players)
    if numPlayers == 0 then return end
    if IsValid(players[1]) then players[1]:SetTeam(2) end
    for i = 2, numPlayers do
        if IsValid(players[i]) then players[i]:SetTeam(1) end
    end
end

util.AddNetworkString("slasher_start")
function MODE:Intermission()
    game.CleanUpMap()

    self:AssignTeams()
    hg.UpdateRoundTime(self.ROUND_TIME)

    for _, ply in ipairs(player.GetAll()) do
        if ply:Team() == TEAM_SPECTATOR or ply:Team() == 0 or ply:Team() == 2 then ply:KillSilent() continue end
        ply:SetupTeam(ply:Team())
    end

    -- when he comes, and when the police do; only he knows that he is coming
    self.KillerAt = math.random(80, 110)
    self.DawnAt = self.KillerAt + 250
    self.KillerIn = nil
    for _, ply in player.Iterator() do
        ply.isTraitor, ply.isGunner, ply.MainTraitor, ply.SubRole = false, false, false, nil
        net.Start("slasher_start")
            net.WriteUInt(ply:Team() == 2 and 3 or 0, 2)
            net.WriteUInt(self.KillerAt, 10)
            net.WriteUInt(self.DawnAt, 10)
        net.Send(ply)
    end
end

function MODE:CheckAlivePlayers()
    local swatPlayers = {}
    local bystanders = {}
    local killers = {}

    for _, ply in ipairs(team.GetPlayers(0)) do
        if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
            table.insert(swatPlayers, ply)
        end
    end

    for _, ply in ipairs(team.GetPlayers(1)) do
        if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
            table.insert(bystanders, ply)
        end
    end

    for _, ply in ipairs(team.GetPlayers(2)) do
        if ply:Alive() and not ply:GetNetVar("handcuffed", false) then
            table.insert(killers, ply)
        end
    end

    return {swatPlayers, bystanders, killers}
end

function MODE:ShouldRoundEnd()
    if not self.KillerIn or self.KillerIn + 2 > CurTime() then return false end
    local alive = self:CheckAlivePlayers()
    if CurTime() >= (zb.ROUND_START + (self.DawnAt or 340)) and table.Count(alive[3]) == 0 then
        return true
    end
    if table.Count(alive[2]) == 0 and table.Count(alive[3]) > 0 then
        return true
    end
    local endround = zb:CheckWinner(alive)
    return endround
end

function MODE:RoundStart()
end

local function giveWithReserve(ply, class)
    local wep = ply:Give(class)
    if IsValid(wep) and wep.GetMaxClip1 and wep.GetPrimaryAmmoType and wep:GetMaxClip1() > 0 then
        ply:GiveAmmo(wep:GetMaxClip1() * 2, wep:GetPrimaryAmmoType(), true)
    end
    return wep
end
-- SWAT equipment tables (copied from Crisis Response)
local tblweps = {
    [0] = {
        {"weapon_m4a1", {"holo15","grip3","laser4"}},
        {"weapon_hk416", {"holo15","grip3","laser4"}},
        {"weapon_p90", {}},
        {"weapon_mp7", {"holo14"}},
        {"weapon_m4a1", {"optic2","grip3","supressor7"}}
    }
}

local tblotheritems = {
    [0] = {
        "weapon_medkit_sh",
        "weapon_tourniquet",
        "weapon_walkie_talkie",
        "weapon_melee",
        "weapon_handcuffs",
        "weapon_hg_flashbang_tpik"
    }
}

local tblarmors = {
    [0] = {
        {"ent_armor_vest8","ent_armor_helmet6"}
    }
}

function MODE:CanLaunch()
    return true
end

-- everything he comes with, what he already has is left alone
local KIT = { "weapon_makarov", "weapon_buck200knife", "weapon_hg_fireaxe", "weapon_hg_briefcase", "weapon_adrenaline", "weapon_bandage_sh", "weapon_hands_sh" }
local function GiveKit(ply)
    local inv = ply:GetNetVar("Inventory") or {}
    inv["Weapons"] = inv["Weapons"] or {}
    -- (without the belt the axe falls out of his hands when he takes something else)
    inv["Weapons"]["hg_sling"] = true
    inv["Weapons"]["hg_melee_belt"] = true
    ply:SetNetVar("Inventory", inv)
    for _, class in ipairs(KIT) do
        if ply:HasWeapon(class) then continue end
        local wep = giveWithReserve(ply, class)
        -- (each new one would be pulled out by itself: only the axe is)
        if IsValid(wep) then wep.DontEquipInstantly = true end
    end
end

util.AddNetworkString("slasher_in")
function MODE:LetKillerIn(ply)
    ply:Spawn()
    -- (spawning can put a late one on no team at all)
    ply:SetTeam(2)
    ply:SetSuppressPickupNotices(true)
    ply.noSound = true

    ply:SetupTeam(ply:Team())

    local identity = {
        Gender = 1,
        Name = "Ghostface",
        Model = "models/distac/player/ghostface.mdl",
        Color = Color(255,0,0),
        ClothesStyle = false,
        Attachmets = {}
    }

    -- ForceApplyAppearance expects the appearance.json format
    -- (AModel/AName/AColor/...), not the legacy identity table.
    local ghost = {
        AModel = identity.Model,
        AName = identity.Name,
        AColor = Color(255, 0, 0),
        AClothes = {},
        AFacemap = "none",
        AAttachments = {},
        ABodygroups = {},
    }

    ply:SetPlayerClass()

    ply.PlayerClassName = nil
    if hg and hg.Appearance and hg.Appearance.ForceApplyAppearance then
        local attempts = 6
        for i = 0, attempts - 1 do
            timer.Simple(0.2 * i, function()
                if not IsValid(ply) or not ply:Alive() then return end
                hg.Appearance.ForceApplyAppearance(ply, ghost)
                ply.Appearance = table.Copy(ghost)
            end)
        end
    end

    zb.GiveRole(ply, "Slasher", Color(190,0,0))
    Harden(ply)
    timer.Simple(0.6, function() if IsValid(ply) and ply:Alive() and ply:Team() == 2 then Harden(ply) end end)

    GiveKit(ply)
    timer.Simple(0.3, function()
        if IsValid(ply) and ply:Alive() and ply:Team() == 2 then ply:SelectWeapon("weapon_hg_fireaxe") end
    end)
    -- whatever the rest of the spawn took off him again he gets back
    timer.Simple(1, function()
        if not IsValid(ply) or not ply:Alive() or ply:Team() ~= 2 then return end
        local had = ply:HasWeapon("weapon_hg_fireaxe")
        GiveKit(ply)
        if not had then ply:SelectWeapon("weapon_hg_fireaxe") end
    end)

    ply:SetSuppressPickupNotices(false)
    ply.noSound = false

    if self.KillerSound and self.KillerSound.Stop then
        self.KillerSound:Stop()
        self.KillerSound = nil
    end
    -- nobody is told that he is here: that comes with the first one he kills
    self.SlasherShown = nil
end

local function Show(mode, ply)
    if mode.SlasherShown then return end
    mode.SlasherShown = true
    if IsValid(ply) and ply:Alive() then
        mode.KillerSound = CreateSound(ply, "mindmaze.mp3")
        if mode.KillerSound then mode.KillerSound:PlayEx(0.9, 100) end
    end
    net.Start("slasher_in")
    net.Broadcast()
end

hook.Add("EntityTakeDamage", "slasher_marks", function(ent, dmg)
    local by = dmg:GetAttacker()
    if zb.CROUND ~= "slasher" or not IsValid(by) or not by:IsPlayer() or by:Team() ~= 2 then return end
    local ply = ent:IsPlayer() and ent or hg.RagdollOwner(ent)
    if IsValid(ply) and ply ~= by then ply.hgSlashedBy, ply.hgSlashedAt = by, CurTime() end
end)
function MODE:GiveEquipment()
    timer.Simple(0.5,function()
        self.SWATQueue = {}
        self.SWATQueueSet = {}

        for _, ply in ipairs(player.GetAll()) do
            if ply:Team() == TEAM_SPECTATOR then continue end

            if ply:Team() ~= 2 then
                ply:SetSuppressPickupNotices(true)
                ply.noSound = true

                ply:SetPlayerClass()

                zb.GiveRole(ply, "Bystander", Color(255,255,255))

                ply:Give("weapon_hands_sh")

                ply:SetSuppressPickupNotices(false)
                ply.noSound = false
            end

            timer.Simple(0.5,function()
                if IsValid(ply) then ply.noSound = false end
            end)

            ply:SetSuppressPickupNotices(false)
        end

        timer.Create("SWATArrival", math.max((zb.ROUND_START or CurTime()) + (self.DawnAt or 340) - CurTime(), 60), 1, function()
            for _, bry in ipairs(self.SWATQueue or {}) do
                if IsValid(bry) then
                    self:SpawnSWAT(bry)
                end
            end
            self.SWATQueue = {}
            self.SWATQueueSet = {}
            timer.Create("SWATSpawn", 91, 1, function()
                local swats = team.GetPlayers(0)
                if #swats > 0 then
                    local ramPlayer = swats[math.random(#swats)]
                    if IsValid(ramPlayer) then
                        ramPlayer:Give("weapon_ram")
                    end
                end
            end)
        end)
    end)
end

function MODE:SpawnSWAT(ply)
    if not IsValid(ply) then return end
    ply:SetTeam(0)
    ply:Spawn()
    ply:SetSuppressPickupNotices(true)
    ply.noSound = true

    ply:SetupTeam(ply:Team())
    ply:SetPlayerClass("swat")

    local inv = ply:GetNetVar("Inventory") or {}
    inv["Weapons"] = inv["Weapons"] or {}
    inv["Weapons"]["hg_sling"] = true
    ply:SetNetVar("Inventory",inv)

    hg.AddArmor(ply, tblarmors[0][math.random(#tblarmors[0])])
    zb.GiveRole(ply, "SWAT", Color(0,0,190))

    local wep = tblweps[0][math.random(#tblweps[0])]
    local gun = ply:Give(wep[1])
    if IsValid(gun) and gun.GetMaxClip1 then
        if hg.AddAttachmentForce then hg.AddAttachmentForce(ply,gun,wep[2]) end
        ply:GiveAmmo(gun:GetMaxClip1() * 3,gun:GetPrimaryAmmoType(),true)
    end

    local pistol = ply:Give("weapon_glock17")
    if IsValid(pistol) and pistol.GetMaxClip1 then
        ply:GiveAmmo(pistol:GetMaxClip1() * 3,pistol:GetPrimaryAmmoType(),true)
    end

    for _, item in ipairs(tblotheritems[0]) do
        ply:Give(item)
    end

    ply:Give("weapon_hands_sh")
    ply:SetSuppressPickupNotices(false)
    ply.noSound = false
end

function MODE:RoundThink()
    if not self.KillerIn and CurTime() > (zb.ROUND_START or 0) + (self.KillerAt or 90) then
        self.KillerIn = CurTime()
        for _, ply in ipairs(team.GetPlayers(2)) do self:LetKillerIn(ply) end
    end
    self._adrenalineCount = self._adrenalineCount or {}
    self._adrenalineNext = self._adrenalineNext or {}
    local killers = team.GetPlayers(2)
    local killer = killers[1]
    if IsValid(killer) and killer:Alive() then
        for _, ply in ipairs(team.GetPlayers(1)) do
            if not IsValid(ply) or not ply:Alive() then continue end
            local org = ply.organism
            if not org then continue end
            local nxt = self._adrenalineNext[ply] or 0
            local cnt = self._adrenalineCount[ply] or 0
            if cnt >= 2 or nxt > CurTime() then continue end
            local tr = util.TraceLine({ start = ply:EyePos(), endpos = killer:EyePos(), filter = { ply, killer }, mask = MASK_VISIBLE_AND_NPCS })
            if not tr.Hit then
                org.adrenalineAdd = math.min((org.adrenalineAdd or 0) + 1, 2)
                self._adrenalineCount[ply] = cnt + 1
                self._adrenalineNext[ply] = CurTime() + 35
            end
        end
    end
end

function MODE:GetTeamSpawn()
    return {zb:GetRandomSpawn()}, {zb:GetRandomSpawn()}
end

function MODE:CanSpawn()
end

util.AddNetworkString("slasher_roundend")
util.AddNetworkString("slasher_killer_dead")
function MODE:EndRound()
    for _, ply in player.Iterator() do
        if timer.Exists("SWATSpawn"..ply:EntIndex()) then
            timer.Remove("SWATSpawn"..ply:EntIndex())
        end
        if timer.Exists("KillerSpawn"..ply:EntIndex()) then
            timer.Remove("KillerSpawn"..ply:EntIndex())
        end
    end
    if timer.Exists("SWATSpawn") then
        timer.Remove("SWATSpawn")
    end
    if timer.Exists("SWATArrival") then
        timer.Remove("SWATArrival")
    end
    self.SWATQueue = {}
    self.SWATQueueSet = {}
    for _, ply in player.Iterator() do ply.isTraitor, ply.isGunner, ply.MainTraitor = false, false, false end

    if self.KillerSound and self.KillerSound.Stop then
        self.KillerSound:Stop()
        self.KillerSound = nil
    end

    local aliveTeams = self:CheckAlivePlayers()
    local endround, winner = zb:CheckWinner(aliveTeams)
    if CurTime() >= (zb.ROUND_START + (self.DawnAt or 340)) and table.Count(aliveTeams[3]) == 0 then
        endround = true
        winner = 0
    end
    if table.Count(aliveTeams[2]) == 0 and table.Count(aliveTeams[3]) > 0 then
        endround = true
        winner = 2
    end

    timer.Simple(2,function()
        net.Start("slasher_roundend")
            net.WriteBool(winner)
        net.Broadcast()
    end)

    for _, ply in player.Iterator() do
        if ply:Team() == winner then
            ply:GiveExp(math.random(15,30))
            ply:GiveSkill(math.Rand(0.1,0.15))
        else
            ply:GiveSkill(-math.Rand(0.05,0.1))
        end
    end
end

function MODE:PlayerDeath(_, ply)
    if not IsValid(ply) then return end
    if ply:Team() == 2 then
        if self.KillerSound and self.KillerSound.Stop then
            self.KillerSound:Stop()
            self.KillerSound = nil
        end
        net.Start("slasher_killer_dead")
        net.Broadcast()
        return
    end
    if IsValid(ply.hgSlashedBy) and CurTime() - (ply.hgSlashedAt or 0) < 180 then Show(self, ply.hgSlashedBy) end
    ply.hgSlashedBy = nil
    if ply:Team() ~= 1 then return end
    if CurTime() > (zb.ROUND_START + (self.DawnAt or 340)) then return end
    if self.SWATQueueSet and self.SWATQueueSet[ply] then return end
    self.SWATQueue = self.SWATQueue or {}
    self.SWATQueueSet = self.SWATQueueSet or {}
    table.insert(self.SWATQueue, ply)
    self.SWATQueueSet[ply] = true
    ply:SetTeam(0)
end
