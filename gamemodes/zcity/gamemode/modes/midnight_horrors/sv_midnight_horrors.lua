local MODE = MODE

MODE.name = "midnight_horrors"
MODE.PrintName = "Midnight Horrors"
MODE.randomSpawns = true
MODE.LootSpawn = false
MODE.GuiltDisabled = true
MODE.PrepareTime = MODE.PrepareTime or 20
MODE.ROUND_TIME = MODE.ROUND_TIME or 300
MODE.Chance = 0 -- excluded from the automatic mode queue

util.AddNetworkString("mh_start")
util.AddNetworkString("mh_killer_ann")
util.AddNetworkString("mh_round_end")
util.AddNetworkString("mh_blackout")
util.AddNetworkString("mh_variant")
util.AddNetworkString("mh_taze_warn")

local mh_variant = ConVarExists("mh_variant") and GetConVar("mh_variant") or CreateConVar("mh_variant", "random", FCVAR_SERVER_CAN_EXECUTE, "Midnight Horrors variant: random|standard|double_trouble|bloodbath|blackout")

local function mh_is_killer_class(cls)
    if not cls or cls == "" then return false end
    for _, info in ipairs(MODE.Killers or {}) do
        if info.class == cls then return true end
    end
    return false
end

hook.Add("EntityTakeDamage", "mh_oneshot_all_killers", function(target, dmg)
    local mode = CurrentRound and CurrentRound()
    if not mode or mode.name ~= "midnight_horrors" then return end
    if not IsValid(target) or not target:IsPlayer() then return end
    local att = dmg:GetAttacker()
    if IsValid(att) and mh_is_killer_class(att:GetClass()) then
        dmg:SetDamage(1000)
        return
    end
    local inf = dmg:GetInflictor()
    if IsValid(inf) and mh_is_killer_class(inf:GetClass()) then
        dmg:SetDamage(1000)
        return
    end
end)

function MODE:CanLaunch()
    -- Excluded from the automatic mode queue (admin can still force it).
    return false
end

function MODE:Intermission()
    game.CleanUpMap()

    self.KillerEntity = nil
    self.KillerInfo = nil
    self.KillerEntities = nil
    self.KillerInfos = nil
    self.KillerSpawned = false
    self.KillerSpawnTime = CurTime() + MODE.PrepareTime
    self.Variant = nil

    for _, ply in ipairs(player.GetAll()) do
        if ply:Team() == TEAM_SPECTATOR then continue end
        ApplyAppearance(ply)
        ply:SetupTeam(0)
        ply:KillSilent()
    end
end

function MODE:RoundStart()
    local startAt = CurTime()
    self.KillerSpawnTime = startAt + MODE.PrepareTime
    self.RoundEndTime = self.KillerSpawnTime + MODE.ROUND_TIME
    self.KillerEntity = nil
    self.KillerInfo = nil
    self.KillerEntities = nil
    self.KillerInfos = nil
    self.KillerSpawned = false
    self.KillerSpawnPos = zb:GetRandomSpawn()
    local v = mh_variant:GetString()
    if not v or v == "" or v == "random" then
        local variants = {"standard","double_trouble","bloodbath","blackout"}
        self.Variant = variants[math.random(#variants)]
    else
        self.Variant = v
    end

    net.Start("mh_start")
        net.WriteFloat(self.KillerSpawnTime)
        net.WriteFloat(MODE.PrepareTime)
        net.WriteVector(self.KillerSpawnPos)
        net.WriteFloat(self.RoundEndTime)
    net.Broadcast()

    net.Start("mh_variant")
        net.WriteString(self.Variant or "standard")
    net.Broadcast()
    if self.Variant == "blackout" then
        net.Start("mh_blackout")
            net.WriteBool(true)
        net.Broadcast()
    end

    for _, ply in ipairs(player.GetAll()) do
        if ply:Team() == TEAM_SPECTATOR then continue end
        ply:Spawn()
        ply:GetRandomSpawn()
        local hands = ply:Give("weapon_hands_sh")
        ply:SetActiveWeapon(hands)
        ply:SetSuppressPickupNotices(true)
        ply.noSound = true
        timer.Simple(0.1, function()
            if IsValid(ply) then
                ply.noSound = false
                ply:SetSuppressPickupNotices(false)
            end
        end)
        zb.GiveRole(ply, "Survivor", Color(0,120,190))
        ply:SetNetVar("CurPluv", "pluvboss")
    end

    timer.Simple(MODE.PrepareTime, function()
        if zb.ROUND_STATE ~= 1 then return end
        self:SpawnKillers()
    end)
end

function MODE:SpawnKillers()
    if self.KillerSpawned then return end
    local pool = MODE.Killers or {
        {class = "ent_mh_scott", name = "Scott The Woz"},
        {class = "ent_mh_wheelchair", name = "Wheelchair Man"},
    }
    local variant = self.Variant or "standard"
    self.KillerSpawned = true

    if variant == "bloodbath" then
        self.KillerEntities = {}
        self.KillerInfos = {}
        for _, info in ipairs(pool) do
            local pos = zb:GetRandomSpawn()
            local ent = ents.Create(info.class)
            if IsValid(ent) then
                ent:SetPos(pos)
                ent:SetAngles(Angle(0, math.random(0, 360), 0))
                ent:Spawn()
                table.insert(self.KillerEntities, ent)
                table.insert(self.KillerInfos, info)
                net.Start("mh_killer_ann")
                    net.WriteString(info.name or info.class)
                    net.WriteString(info.class)
                net.Broadcast()
            end
        end
    elseif variant == "double_trouble" then
        self.KillerEntities = {}
        self.KillerInfos = {}
        local idx1 = math.random(#pool)
        local idx2 = idx1
        if #pool > 1 then
            while idx2 == idx1 do idx2 = math.random(#pool) end
        end
        local picks = {pool[idx1], pool[idx2]}
        for i = 1, 2 do
            local info = picks[i]
            local pos = zb:GetRandomSpawn()
            local ent = ents.Create(info.class)
            if IsValid(ent) then
                ent:SetPos(pos)
                ent:SetAngles(Angle(0, math.random(0, 360), 0))
                ent:Spawn()
                table.insert(self.KillerEntities, ent)
                table.insert(self.KillerInfos, info)
                net.Start("mh_killer_ann")
                    net.WriteString(info.name or info.class)
                    net.WriteString(info.class)
                net.Broadcast()
            end
        end
    else
        local choice = pool[math.random(#pool)]
        local pos = self.KillerSpawnPos or zb:GetRandomSpawn()
        local ent = ents.Create(choice.class)
        if not IsValid(ent) then return end
        ent:SetPos(pos)
        ent:SetAngles(Angle(0, math.random(0, 360), 0))
        ent:Spawn()
        self.KillerEntity = ent
        self.KillerInfo = choice
        net.Start("mh_killer_ann")
            net.WriteString(choice.name or choice.class)
            net.WriteString(choice.class)
        net.Broadcast()
    end
end

function MODE:CheckAlivePlayers()
    local Alive = {}
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() then continue end
        if ply.organism and (ply.organism.incapacitated or ply.organism.dying) then continue end
        if ply:Team() == TEAM_SPECTATOR then continue end
        Alive[#Alive + 1] = ply
    end
    return Alive
end

function MODE:ShouldRoundEnd()
    if self.RoundEndTime and CurTime() >= self.RoundEndTime then
        return true
    end
    local alive = self:CheckAlivePlayers()
    if #alive <= 0 then
        return true
    end
    if self.KillerSpawned then
        if self.KillerEntities and istable(self.KillerEntities) then
            local aliveKillers = 0
            for _, ent in ipairs(self.KillerEntities) do
                if IsValid(ent) then aliveKillers = aliveKillers + 1 end
            end
            if aliveKillers <= 0 then
                return true
            end
        else
            if not IsValid(self.KillerEntity) then
                return true
            end
        end
    end
    return false
end

function MODE:EndRound()
    local survivorsAlive = #self:CheckAlivePlayers()
    local killerDown = false
    if self.KillerSpawned then
        if self.KillerEntities and istable(self.KillerEntities) then
            local aliveKillers = 0
            for _, ent in ipairs(self.KillerEntities) do
                if IsValid(ent) then aliveKillers = aliveKillers + 1 end
            end
            killerDown = (aliveKillers <= 0)
        else
            killerDown = not IsValid(self.KillerEntity)
        end
    end
    local winMsg = killerDown and "Survivors neutralized the killer." or (survivorsAlive <= 0 and "All survivors were eliminated." or "Time up.")

    timer.Simple(0.5, function()
        if self.Variant == "blackout" then
            net.Start("mh_blackout")
                net.WriteBool(false)
            net.Broadcast()
        end
        net.Start("mh_round_end")
            net.WriteBool(killerDown)
            net.WriteUInt(survivorsAlive, 16)
            local kname = ""
            if self.KillerEntities and self.KillerInfos and #self.KillerInfos > 0 then
                local names = {}
                for _, info in ipairs(self.KillerInfos) do
                    table.insert(names, info.name or info.class)
                end
                kname = table.concat(names, ", ")
            else
                kname = self.KillerInfo and (self.KillerInfo.name or self.KillerInfo.class) or ""
            end
            net.WriteString(kname)
        net.Broadcast()
    end)
end
