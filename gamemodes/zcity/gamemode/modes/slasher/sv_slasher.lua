MODE.name = "slasher"
MODE.PrintName = "Slasher"

MODE.ForBigMaps = false
MODE.ROUND_TIME = 600

MODE.LootSpawn = true
MODE.Chance = 0.04

-- Until the slasher walks in this is Homicide Regular for everyone else: its intro, its loot, a
-- traitor with their loadout and somebody with a gun.
function MODE:GetLootTable()
    local hmcd = zb and zb.modes and zb.modes["hmcd"]
    return hmcd and (hmcd.LootTableStandard or hmcd.LootTable)
end

-- the slasher: shrugs most of it off and does not get tired
local SLASHER = { hurt = 0.38, stamina = 460, pain = 40, shock = 18 }

local function Harden(ply)
    local org = ply.organism
    if not org then return end
    org.hgTough = SLASHER.hurt
    if istable(org.stamina) then
        org.stamina.max, org.stamina.range, org.stamina[1] = SLASHER.stamina, SLASHER.stamina, SLASHER.stamina
        org.stamina.regen = 1.6
    end
    ply:SetMaxHealth(250)
    ply:SetHealth(250)
end
hook.Add("Org Clear", "slasher_tough", function(org) org.hgTough = nil end)
hook.Add("Org Think", "slasher_tough", function(ply, org)
    if not org.hgTough or not ply:IsPlayer() or not ply:Alive() then return end
    if isnumber(org.pain) then org.pain = math.min(org.pain, SLASHER.pain) end
    if isnumber(org.shock) then org.shock = math.min(org.shock, SLASHER.shock) end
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
    local traitorPicked = false
    self.Traitor, self.Gunner = nil, nil
    for i = 2, numPlayers do
        local ply = players[i]
        if not IsValid(ply) then continue end
        ply:SetTeam(1)
        if not traitorPicked then
            self.Traitor = ply
            traitorPicked = true
        elseif not self.Gunner then
            self.Gunner = ply
        end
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
        ply.isTraitor = ply == self.Traitor
        ply.isGunner = ply == self.Gunner
        ply.MainTraitor = ply.isTraitor
        net.Start("slasher_start")
            net.WriteUInt(ply:Team() == 2 and 3 or ply.isTraitor and 2 or ply.isGunner and 1 or 0, 2)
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

    local inv = ply:GetNetVar("Inventory") or {}
    inv["Weapons"] = inv["Weapons"] or {}
    inv["Weapons"]["hg_sling"] = true
    inv["Weapons"]["hg_melee_belt"] = true
    ply:SetNetVar("Inventory", inv)

    local derr = ply:Give("weapon_makarov")
    if not IsValid(derr) then
    end
    local buck = ply:Give("weapon_buck200knife")
    if not IsValid(buck) then
        ply:Give("weapon_sogknife")
    end
    ply:Give("weapon_hg_fireaxe")
    ply:Give("weapon_hg_briefcase")
    ply:Give("weapon_adrenaline")
    ply:Give("weapon_bandage_sh")

    ply:Give("weapon_hands_sh")

    timer.Simple(0.2, function()
        if IsValid(ply) then
            ply:SelectWeapon("weapon_hg_fireaxe")
        end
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

                local hmcd = zb.modes and zb.modes["hmcd"]
                if self.Traitor == ply then
                    zb.GiveRole(ply, "Traitor", Color(190,0,0))
                    if hmcd then
                        local info = hmcd.SubRoles and hmcd.SubRoles["traitor_custom"]
                        ply.SubRole = "traitor_custom"
                        local ok, err = pcall(info and info.SpawnFunction or hmcd.ApplyTraitorLoadout or function() end, ply)
                        if not ok then ErrorNoHalt("[slasher] traitor loadout: " .. tostring(err) .. "\n") end
                    end
                else
                    zb.GiveRole(ply, "Bystander", Color(255,255,255))
                    if self.Gunner == ply and hmcd and hmcd.ApplyHeroLoadout then
                        local ok, err = pcall(hmcd.ApplyHeroLoadout, ply)
                        if not ok then ErrorNoHalt("[slasher] hero loadout: " .. tostring(err) .. "\n") end
                    end
                end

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
