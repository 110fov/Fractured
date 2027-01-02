local MODE = MODE or {}
MODE.name = "gungame"
MODE.PrintName = "Gun Game"
MODE.start_time = 0
MODE.ROUND_TIME = 1260
MODE.end_time = 10
MODE.grace_time = 8
MODE.GuiltDisabled = true
MODE._active = false

-- Safety net: if the shared (sh_) file didn't load into this MODE table
if not MODE.GetWeaponList then
    print("[GUNGAME] WARNING: shared file not loaded into MODE, using fallback config.")
    MODE.WeaponList = MODE.WeaponList or {
        "weapon_glock17", "weapon_mp5", "weapon_m4a1", "weapon_ak74",
        "weapon_remington870", "weapon_deagle",
    }
    if MODE.ShuffleWeapons == nil then MODE.ShuffleWeapons = true end
    MODE.KillsPerStage = MODE.KillsPerStage or 1
    MODE.ReserveMags = MODE.ReserveMags or 4
    MODE.ClaimWindow = MODE.ClaimWindow or 20
    if MODE.SuicidePenalty == nil then MODE.SuicidePenalty = true end
    if MODE.DemoteFinalOnDeath == nil then MODE.DemoteFinalOnDeath = true end
    if MODE.RequireFinalWeaponKill == nil then MODE.RequireFinalWeaponKill = true end
    MODE.Sounds = MODE.Sounds or {
        start = "brawlstart.mp3", lastStage = "laststage.mp3",
        win = "brawlwin.mp3", lastMinute = "lastminute.mp3",
    }

    function MODE:GetWeaponList()
        local list = {}
        for _, cls in ipairs(self.WeaponList or {}) do
            if weapons.GetStored(cls) ~= nil then
                list[#list + 1] = cls
            else
                print("[GUNGAME] Weapon class not found, skipping: " .. tostring(cls))
            end
        end
        if #list == 0 then list = { "weapon_glock17" } end
        return list
    end

    function MODE:GetFinalWeapon()
        local list = self:GetWeaponList()
        return list[#list]
    end
end

util.AddNetworkString("gungame_start")
util.AddNetworkString("gungame_progress")
util.AddNetworkString("gungame_final")
util.AddNetworkString("gungame_end")
util.AddNetworkString("gungame_grace")
util.AddNetworkString("gungame_music")
util.AddNetworkString("gungame_laststage_start")
util.AddNetworkString("gungame_laststage_stop")
util.AddNetworkString("gungame_round_end")

-- Make sure clients download the sound files with correct paths
for _, snd in pairs(MODE.Sounds or {}) do
    if isstring(snd) and snd ~= "" then
        local path = string.StartWith(snd, "sound/") and snd or ("sound/" .. snd)
        resource.AddFile(path)
    end
end

local respawnDelay = CreateConVar("zb_gungame_respawn_delay", "3", FCVAR_LUA_SERVER, "Gun Game respawn delay")
local roundDuration = CreateConVar("zb_gungame_round_time", "600", FCVAR_LUA_SERVER, "Gun Game round duration")
local debugCV = CreateConVar("zb_gungame_debug", "1", FCVAR_LUA_SERVER, "Print gun game debug to console")

MODE.PlayerProgress = {}
MODE.DamageLog = {}
MODE._winner = nil
MODE._winFrozen = false
MODE._leaderboard = nil
MODE._announceTimer = nil
MODE._respawnDue = {}
MODE._startGiven = false
MODE._granting = {}

local function Debug(msg, ...)
    if debugCV:GetBool() then
        print("[GUNGAME] " .. string.format(msg, ...))
    end
end

local function SafeGiveRole(ply, roleName, color)
    if zb and zb.GiveRole then zb.GiveRole(ply, roleName, color) end
end

local function GetCurrentRoundSafe()
    if CurrentRound then return CurrentRound() end
    return nil
end

local function IsGunGameActive()
    local rnd = GetCurrentRoundSafe()
    if rnd and rnd.name then return rnd.name == "gungame" end
    return MODE._active == true
end

-- freeze every player (used when someone wins the round, until the next round starts)
local function FreezeAllPlayers()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply:Team() ~= TEAM_SPECTATOR then
            ply:Freeze(true)
        end
    end
end

local function GetRealPlayer(ent)
    if not IsValid(ent) then return nil end
    if ent:IsPlayer() then return ent end
    if ent.player and IsValid(ent.player) and ent.player:IsPlayer() then return ent.player end
    if ent.GetOwner and IsValid(ent:GetOwner()) and ent:GetOwner():IsPlayer() then
        return ent:GetOwner()
    end
    return nil
end

local function GetHandsClass()
    for _, c in ipairs({"weapon_hands_sh", "weapon_hands", "weapon_fists", "weapon_hg_hands"}) do
        if weapons.GetStored(c) then return c end
    end
    return nil
end

local function EnsureHolsterable(class)
    local stored = weapons.GetStored(class)
    if stored and stored.NoHolster == true then stored.NoHolster = false end
end

local function ResetProgress()
    MODE.PlayerProgress = {}
    MODE.DamageLog = {}
    MODE._winner = nil
    MODE._leaderboard = nil
    if MODE._announceTimer then timer.Remove(MODE._announceTimer) MODE._announceTimer = nil end
end

local function InitPlayer(ply, list)
    list = table.Copy(list)

    if MODE.ShuffleWeapons then
        for i = #list - 1, 2, -1 do
            local j = math.random(i)
            list[i], list[j] = list[j], list[i]
        end
    end

    MODE.PlayerProgress[ply] = {
        stage = 1,
        kills = 0,
        stageKills = 0,
        list = list,
        finalWeapon = list[#list],
        stagesTotal = #list,
    }
end

local function SyncHUD(ply)
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    net.Start("gungame_progress")
        net.WriteUInt(pr.stage, 12)
        net.WriteUInt(pr.stagesTotal or 1, 12)
        net.WriteUInt(pr.kills, 16)
        net.WriteString(pr.list[pr.stage] or "")
        net.WriteString(pr.list[pr.stage + 1] or "")
        net.WriteBool(pr.stage >= (pr.stagesTotal or 1))
    net.Send(ply)
    if hg.RoundKills then hg.RoundKills.Show(ply, pr.stage, pr.kills) end
end

-- Somebody who was not there when the round began (joined late, or came back from the
-- spectators): a list of their own, the role, and what the others were told at the start
local function Enter(ply)
    if MODE.PlayerProgress[ply] then return end
    InitPlayer(ply, MODE:GetWeaponList())
    if zb.ROUND_STATE ~= 1 then return end
    SafeGiveRole(ply, "Gunner", Color(190, 60, 60))
    net.Start("gungame_start") net.WriteUInt(MODE.ROUND_TIME, 16) net.Send(ply)
    if (MODE._graceEnd or 0) > CurTime() then
        net.Start("gungame_grace") net.WriteFloat(MODE._graceEnd) net.Send(ply)
    end
    for other, pr in pairs(MODE.PlayerProgress) do
        if IsValid(other) and pr.stage >= pr.stagesTotal then
            net.Start("gungame_laststage_start") net.WriteEntity(other) net.Send(ply)
            break
        end
    end
    Debug("%s joined the round", ply:Nick())
end
local function FillAmmo(ply, wep)
    if not IsValid(ply) or not IsValid(wep) then return end
    local ok, err = pcall(function()
        local clip = wep:GetMaxClip1()
        if clip and clip > 0 then
            wep:SetClip1(clip)
            local ammoType = wep:GetPrimaryAmmoType()
            if ammoType and ammoType >= 0 then
                ply:SetAmmo(clip * (MODE.ReserveMags or 4), ammoType)
            end
        end
    end)
    if not ok then Debug("FillAmmo failed for %s: %s", wep:GetClass(), tostring(err)) end
end

local function GiveStageWeapon(ply, class)
    if not IsValid(ply) or not ply:Alive() then return end
    MODE._granting[ply] = true
    ply:StripWeapons()
    local hands = GetHandsClass()
    if hands then ply:Give(hands) end
    local wep = nil
    if class and class ~= hands then
        wep = ply:Give(class)
        if IsValid(wep) then
            if wep.NoHolster == true then wep.NoHolster = false end
            wep.NoDrop = true
            FillAmmo(ply, wep)
        end
    end
    if IsValid(wep) then ply:SelectWeapon(class)
    elseif hands then ply:SelectWeapon(hands) end
    MODE._granting[ply] = nil
end

local function EnsureWeapon(ply, class)
    if not IsValid(ply) or not class then return end
    if ply:HasWeapon(class) then return end
    local hands = GetHandsClass()
    if hands and not ply:HasWeapon(hands) then ply:Give(hands) end
    local wep = ply:Give(class)
    if IsValid(wep) then
        if wep.NoHolster == true then wep.NoHolster = false end
        wep.NoDrop = true
        FillAmmo(ply, wep)
        ply:SelectWeapon(class)
    end
end

local function AnnounceFinal(ply, pr)
    net.Start("gungame_final") net.WriteEntity(ply) net.WriteString(pr.finalWeapon or "") net.Broadcast()
    net.Start("gungame_laststage_start") net.WriteEntity(ply) net.Broadcast()
    Debug("%s reached FINAL stage", ply:Nick())
end

local function AdvanceStage(ply)
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    pr.stageKills = 0
    pr.stage = math.min(pr.stage + 1, pr.stagesTotal)
    GiveStageWeapon(ply, pr.list[pr.stage])
    if ply:Alive() then
        ply:SetHealth(math.min(ply:GetMaxHealth() or 100, ply:Health() + 25))
    end
    SyncHUD(ply)
    if pr.stage >= pr.stagesTotal then
        AnnounceFinal(ply, pr)
    else
        Debug("%s advanced to stage %d (%s)", ply:Nick(), pr.stage, tostring(pr.list[pr.stage]))
    end
end

-- ============================================================
-- RESPAWN POSITION FIX
-- Z-City's respawn leaves the player where they died, so after
-- every respawn we teleport them to a spawn point that is far
-- from other living players and from their death position.
-- ============================================================
local SPAWN_CLASSES = {
    "info_player_deathmatch", "info_player_start", "info_player_terrorist",
    "info_player_counterterrorist", "info_player_teamspawn",
    "info_player_combine", "info_player_rebel", "gmod_player_start",
}

local function CollectSpawns()
    local pts = {}
    for _, cls in ipairs(SPAWN_CLASSES) do
        for _, e in ipairs(ents.FindByClass(cls)) do
            pts[#pts + 1] = { pos = e:GetPos(), ang = e:GetAngles() }
        end
    end
    return pts
end

local function MoveToFreshSpawn(ply, deathPos)
    if not IsValid(ply) or not ply:Alive() then return end

    local pts = CollectSpawns()
    if #pts == 0 then
        -- fallback to the gamemode's own spawn picker
        local ent = GAMEMODE and GAMEMODE.PlayerSelectSpawn and GAMEMODE:PlayerSelectSpawn(ply)
        if IsValid(ent) then pts[1] = { pos = ent:GetPos(), ang = ent:GetAngles() } end
    end
    if #pts == 0 then return end

    local others = {}
    for _, p in ipairs(player.GetAll()) do
        if p ~= ply and p:Alive() and p:Team() ~= TEAM_SPECTATOR then
            others[#others + 1] = p:GetPos()
        end
    end

    -- score = distance to the nearest living player (bigger = safer)
    for _, pt in ipairs(pts) do
        local nearest = 99999
        for _, pos in ipairs(others) do
            nearest = math.min(nearest, pt.pos:Distance(pos))
        end
        if deathPos and pt.pos:DistToSqr(deathPos) < 500 * 500 then
            nearest = nearest - 2000 -- avoid the spot they just died at
        end
        pt.score = nearest
    end
    table.sort(pts, function(a, b) return a.score > b.score end)

    -- pick randomly among the best few so it isn't predictable
    local pick = pts[math.random(math.min(3, #pts))]

    ply:SetPos(pick.pos + Vector(0, 0, 4))
    ply:SetEyeAngles(Angle(0, pick.ang.y, 0))
    ply:SetLocalVelocity(vector_origin)
end

local function TryRespawn(ply, deathPos)
    if not IsValid(ply) then return false end
    if ply.organism then
        if ply.organism.health ~= nil then ply.organism.health = 100 end
        ply.organism.dead = false
        if ply.organism.stamina and ply.organism.stamina[1] and ply.organism.stamina.max then
            ply.organism.stamina[1] = ply.organism.stamina.max
        end
        if ply.organism.bleed then ply.organism.bleed = 0 end
        if ply.organism.internalBleed then ply.organism.internalBleed = 0 end
        if IsValid(ply.organism.fakePlayer) then
            ply.organism.fakePlayer:Remove()
            ply.organism.fakePlayer = nil
        end
    end

    if ply:Team() == TEAM_SPECTATOR then
        if ply.UnSpectate then ply:UnSpectate() end
        ply:SetTeam(1)
    end

    if zcity and zcity.Respawn then
        pcall(zcity.Respawn, ply)
    elseif zb and zb.RespawnPlayer then
        pcall(zb.RespawnPlayer, ply)
    end

    if ply.Alive and not ply:Alive() then
        pcall(function() ply:Spawn() end)
    elseif not ply:Alive() then
        ply:Spawn()
    end

    if GAMEMODE and GAMEMODE.PlayerSpawn then
        pcall(GAMEMODE.PlayerSpawn, GAMEMODE, ply)
    end

    if MODE._winFrozen then
        if ply.Freeze then ply:Freeze(true) end -- round is over (someone won), stay frozen
    elseif ply.UnFreeze then
        ply:UnFreeze()
    end
    if ply:Alive() then MoveToFreshSpawn(ply, deathPos) end
    return ply:Alive()
end

local function GiveCurrentStageWeapon(ply)
    local pr = MODE.PlayerProgress[ply]
    if pr then
        GiveStageWeapon(ply, pr.list[pr.stage])
        SyncHUD(ply)
    end
end

local function ScheduleRespawn(ply)
    if not IsValid(ply) then return end
    local deathPos = ply:GetPos()
    local delay = math.max(0.5, respawnDelay:GetFloat())
    timer.Simple(delay, function()
        if not IsValid(ply) or not IsGunGameActive() then return end
        local success = TryRespawn(ply, deathPos)
        if success then
            timer.Simple(0.3, function()
                if not IsValid(ply) or not ply:Alive() then return end
                -- something (e.g. the PlayerSpawn hook) put them back at the corpse
                if ply:GetPos():DistToSqr(deathPos) < 150 * 150 then
                    MoveToFreshSpawn(ply, deathPos)
                end
                GiveCurrentStageWeapon(ply)
                MODE._respawnDue[ply] = nil
            end)
        else
            timer.Simple(1.5, function()
                if not IsValid(ply) or not IsGunGameActive() then return end
                local ok2 = TryRespawn(ply, deathPos)
                if ok2 then
                    GiveCurrentStageWeapon(ply)
                end
                MODE._respawnDue[ply] = nil
            end)
        end
    end)
end

function MODE:CanLaunch() return true end

function MODE:Intermission()
    game.CleanUpMap()
    ResetProgress()
    if hg.RoundKills then hg.RoundKills.Reset() end
    self._active = true
    self.ROUND_TIME = roundDuration:GetInt()
    if hg and hg.UpdateRoundTime then hg.UpdateRoundTime(self.ROUND_TIME) end
    local list = self:GetWeaponList()
    for _, cls in ipairs(list) do EnsureHolsterable(cls) end
    for _, ply in ipairs(player.GetAll()) do
        if ply:Team() == TEAM_SPECTATOR then continue end
        ply:SetupTeam(0)
        InitPlayer(ply, list)
        SafeGiveRole(ply, "Gunner", Color(190, 60, 60))
    end
    net.Start("gungame_start") net.WriteUInt(self.ROUND_TIME, 16) net.Broadcast()
    MODE._startGiven = false
end

function MODE:RoundStart()
    self._active = true
    for _, ply in player.Iterator() do ply:Freeze(false) end
    MODE._winFrozen = false
    for _, ply in player.Iterator() do
        if ply:Team() ~= TEAM_SPECTATOR then
            SafeGiveRole(ply, "Gunner", Color(190, 60, 60))
        end
    end
    net.Start("gungame_music") net.WriteString((self.Sounds and self.Sounds.start) or "") net.Broadcast()

    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
        if not self.PlayerProgress[ply] then
            InitPlayer(ply, self:GetWeaponList())
        end
        GiveCurrentStageWeapon(ply)
    end

    MODE._graceEnd = CurTime() + MODE.grace_time
    net.Start("gungame_grace") net.WriteFloat(MODE._graceEnd) net.Broadcast()

    timer.Create("gungame_grace_give", MODE.grace_time, 1, function()
        if not IsGunGameActive() then return end
        for _, ply in ipairs(player.GetAll()) do
            if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
            GiveCurrentStageWeapon(ply)
        end
        MODE._startGiven = true
    end)
end

function MODE:GiveEquipment()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
        local pr = MODE.PlayerProgress[ply]
        if pr then GiveStageWeapon(ply, pr.list[pr.stage]) end
    end
end

function MODE:RoundThink() end

function MODE:ShouldRoundEnd()
    if self._winner ~= nil then return true end
    return nil
end

function MODE:EndRound()
    self._active = false
    MODE._winFrozen = true
    FreezeAllPlayers() -- round over (win or time out), freeze everyone until the next round starts
    Debug("Round ended - everyone frozen until next round")
    local ranks = {}
    for ply, pr in pairs(MODE.PlayerProgress) do
        if IsValid(ply) then
            ranks[#ranks + 1] = { ply = ply, stage = pr.stage, kills = pr.kills }
        end
    end
    table.sort(ranks, function(a, b)
        if (a.stage or 0) ~= (b.stage or 0) then return (a.stage or 0) > (b.stage or 0) end
        return (a.kills or 0) > (b.kills or 0)
    end)
    MODE._leaderboard = ranks
    local fallbackWinner = (#ranks > 0) and ranks[1].ply or nil
    local winnerEnt = IsValid(self._winner) and self._winner or (IsValid(fallbackWinner) and fallbackWinner or NULL)

    if XP and XP.OnRoundPay and IsValid(winnerEnt) and winnerEnt:IsPlayer() then XP.OnRoundPay(winnerEnt) end
    if IsValid(winnerEnt) and winnerEnt:IsPlayer() and self.WinAchievement then
        if hg and hg.achievements and hg.achievements.SetPlayerAchievement then
            hg.achievements.SetPlayerAchievement(winnerEnt, self.WinAchievement, 1)
        end
    end

    local top = {}
    for i = 1, #ranks do
        top[i] = {
            name = IsValid(ranks[i].ply) and ranks[i].ply:Nick() or "",
            kills = ranks[i].kills or 0,
            ply = ranks[i].ply,
        }
    end

    timer.Simple(2, function()
        net.Start("gungame_end")
            net.WriteEntity(winnerEnt)
            net.WriteUInt(#top, 7)
            for i = 1, #top do
                net.WriteString(top[i].name)
                net.WriteUInt(top[i].kills, 16)
                net.WriteEntity(IsValid(top[i].ply) and top[i].ply or NULL)
            end
            -- extra for the round-end leaderboard (old readers just ignore it)
            for i = 1, #top do
                net.WriteUInt(math.Clamp(ranks[i].stage or 0, 0, 4095), 12)
            end
        net.Broadcast()
        net.Start("gungame_round_end") net.Broadcast()
    end)
    ResetProgress()
end

function MODE:PlayerCanDropWeapon(_, ply, wep) return false end

function MODE:FullDeath(_, victim, inflictor, attacker)
    if not IsGunGameActive() then return end
    if self._winner then return end
    local pr = self.PlayerProgress[victim]
    if not pr then return end
    MODE._respawnDue[victim] = true
    if self.DemoteFinalOnDeath and pr.stage >= pr.stagesTotal then
        pr.stage = math.max(pr.stagesTotal - 1, 1)
        pr.stageKills = 0
        SyncHUD(victim)
        net.Start("gungame_laststage_stop") net.WriteEntity(victim) net.Broadcast()
    end
end

local lastHit = {}

local function GetDamageWeaponClass(attacker, dmginfo)
    local inf = dmginfo and dmginfo:GetInflictor()
    if IsValid(inf) and inf:IsWeapon() then return inf:GetClass() end
    local wep = attacker:GetActiveWeapon()
    return IsValid(wep) and wep:GetClass() or ""
end

local function RecordHit(victim, attacker, dmg, dmginfo, hitgroup)
    local now = CurTime()
    local cls = GetDamageWeaponClass(attacker, dmginfo)
    local bullet = dmginfo and bit.band(dmginfo:GetDamageType(), DMG_BULLET) ~= 0 or false

    local prev = lastHit[victim]
    local headshot = hitgroup == HITGROUP_HEAD
    if not headshot and prev and prev.attacker == attacker and (now - prev.time) < 0.1 then
        headshot = prev.headshot
    end

    lastHit[victim] = {
        attacker = attacker,
        class = cls,
        time = now,
        bullet = bullet,
        headshot = headshot,
    }

    MODE.DamageLog[victim] = MODE.DamageLog[victim] or {}
    local log = MODE.DamageLog[victim][attacker] or { dmg = 0 }
    log.dmg = log.dmg + dmg
    log.weapon = cls
    log.time = now
    MODE.DamageLog[victim][attacker] = log
end

hook.Add("EntityTakeDamage", "gungame_track_dmg", function(target, dmginfo)
    if not IsGunGameActive() then return end
    local victim = GetRealPlayer(target)
    if not victim then return end
    local attacker = GetRealPlayer(dmginfo:GetAttacker())
    if not attacker or attacker == victim then return end
    if dmginfo:GetDamage() <= 0 then return end
    RecordHit(victim, attacker, dmginfo:GetDamage(), dmginfo, nil)
end)

hook.Add("HomigradDamage", "gungame_track_hg", function(ply, dmgInfo, hitgroup, ent, harm)
    if not IsGunGameActive() then return end
    if (harm or 0) <= 0 then return end
    local victim = GetRealPlayer(ply)
    if not victim then return end
    local attacker = dmgInfo and GetRealPlayer(dmgInfo:GetAttacker())
    if not attacker or attacker == victim then return end
    RecordHit(victim, attacker, harm, dmgInfo, hitgroup)
end)

local function ResolveKiller(victim, hint, inflictor)
    local now = CurTime()
    local window = MODE.ClaimWindow or 20
    local rec = lastHit[victim]
    local recValid = rec and IsValid(rec.attacker) and rec.attacker ~= victim and (now - (rec.time or 0)) <= window

    local hinted = GetRealPlayer(hint)
    if hinted and hinted ~= victim then
        if recValid and rec.attacker == hinted then
            return hinted, rec
        end
        local cls = ""
        if IsValid(inflictor) and inflictor:IsWeapon() then
            cls = inflictor:GetClass()
        else
            local wep = hinted:GetActiveWeapon()
            cls = IsValid(wep) and wep:GetClass() or ""
        end
        return hinted, { class = cls, bullet = false, headshot = false }
    end

    if recValid then
        return rec.attacker, rec
    end

    return nil
end

local function BroadcastKill(attacker, victim, rec)
    if hg.RoundKills then hg.RoundKills.Kill(attacker, victim, rec and rec.class, rec and rec.bullet, rec and rec.headshot) end
end

local function GunGame_OnKill(victim, hint, inflictor)
    if not IsGunGameActive() then return end
    -- (there are two folders of this mode; only the one that is really in use counts)
    if zb and zb.modes and zb.modes.gungame and zb.modes.gungame ~= MODE then return end
    if not IsValid(victim) then return end

    local attacker, rec = ResolveKiller(victim, hint, inflictor)

    lastHit[victim] = nil
    MODE.DamageLog[victim] = nil

    if not attacker then
        BroadcastKill(nil, victim, nil)
        local prV = MODE.PlayerProgress[victim]
        if prV and MODE.SuicidePenalty and prV.stage > 1 then
            local wasFinal = prV.stage >= prV.stagesTotal
            prV.stage = prV.stage - 1
            prV.stageKills = 0
            SyncHUD(victim)
            if wasFinal then
                net.Start("gungame_laststage_stop") net.WriteEntity(victim) net.Broadcast()
            end
        end
        return
    end

    BroadcastKill(attacker, victim, rec)

    local pr = MODE.PlayerProgress[attacker]
    if not pr then return end

    pr.kills = pr.kills + 1
    pr.stageKills = (pr.stageKills or 0) + 1

    if attacker:Alive() then
        if attacker.organism then
            local org = attacker.organism
            if org.stamina and org.stamina[1] and org.stamina.max then org.stamina[1] = org.stamina.max end
            if org.bleed then org.bleed = math.max(org.bleed - 10, 0) end
            if org.internalBleed then org.internalBleed = math.max(org.internalBleed - 5, 0) end
        end
        attacker:SetHealth(math.min(attacker:GetMaxHealth() or 100, attacker:Health() + 10))
    end

    if pr.stage >= pr.stagesTotal then
        local usedFinal = rec.class == pr.finalWeapon
        if not MODE.RequireFinalWeaponKill or usedFinal then
            MODE._winner = attacker
            MODE._winFrozen = true
            FreezeAllPlayers()
            Debug("%s WON — everyone frozen until next round", attacker:Nick())
        end
    elseif pr.stageKills >= math.max(MODE.KillsPerStage or 1, 1) then
        AdvanceStage(attacker)
    else
        local wep = attacker:GetWeapon(pr.list[pr.stage])
        FillAmmo(attacker, wep)
    end

    SyncHUD(attacker)
end

local lastAliveState = {}

local function IsConsideredDead(ply)
    if not IsValid(ply) then return true end
    if not ply:Alive() then return true end
    local org = ply.organism
    if org then
        if org.health and org.health <= 0 then return true end
        if org.dead == true then return true end
        if org.fakePlayer and IsValid(org.fakePlayer) and org.fakePlayer:Health() <= 0 then return true end
    end
    return false
end

hook.Add("Think", "gungame_death_detect", function()
    if not IsGunGameActive() then return end
    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or ply.initialspawn then continue end -- (still being let in)
        if ply:Team() == TEAM_SPECTATOR then
            lastAliveState[ply] = nil
            continue
        end
        local isAlive = not IsConsideredDead(ply)
        local wasAlive = lastAliveState[ply]
        if wasAlive == true and not isAlive and not MODE._respawnDue[ply] then
            GunGame_OnKill(ply, nil, nil)
            MODE:FullDeath("Think", ply, nil, nil)
            ScheduleRespawn(ply)
        elseif wasAlive == nil and not isAlive and not MODE._respawnDue[ply] and zb.ROUND_STATE == 1 then
            -- just arrived: brought in like after a death, but it is nobody's kill
            MODE._respawnDue[ply] = true
            ScheduleRespawn(ply)
        end
        if MODE._respawnDue[ply] and isAlive then
            MODE._respawnDue[ply] = nil
        end
        lastAliveState[ply] = isAlive
    end
end)

hook.Add("PlayerDeath", "gungame_count_backup", function(victim, inflictor, attacker)
    if not IsGunGameActive() then return end
    if MODE._respawnDue[victim] then return end
    GunGame_OnKill(victim, attacker, inflictor)
    MODE:FullDeath("PlayerDeath", victim, inflictor, attacker)
    ScheduleRespawn(victim)
end)

local lastCheck = {}
hook.Add("PlayerPostThink", "gungame_ensure_gear", function(ply)
    if not IsGunGameActive() then return end
    if not ply:Alive() or ply:Team() == TEAM_SPECTATOR then return end
    local org = ply.organism
    if org and org.otrub then return end
    if IsValid(ply.FakeRagdoll) then return end
    local now = CurTime()
    if (lastCheck[ply] or 0) > now - 1.0 then return end
    lastCheck[ply] = now
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    local expected = pr.list[pr.stage]
    if not expected then return end
    local hands = GetHandsClass()
    local hasReal = false
    for _, w in ipairs(ply:GetWeapons()) do
        if w:GetClass() ~= hands then hasReal = true break end
    end
    if not hasReal then EnsureWeapon(ply, expected) end
end)

hook.Add("StartCommand", "gungame_grace_block", function(ply, mv)
    if not IsGunGameActive() then return end
    if CurTime() < (MODE._graceEnd or 0) then
        mv:RemoveKey(IN_ATTACK); mv:RemoveKey(IN_ATTACK2); mv:RemoveKey(IN_RELOAD)
        mv:RemoveKey(IN_FORWARD); mv:RemoveKey(IN_BACK)
        mv:RemoveKey(IN_MOVELEFT); mv:RemoveKey(IN_MOVERIGHT)
        mv:RemoveKey(IN_JUMP); mv:RemoveKey(IN_DUCK)
        mv:SetButtons(0)
    end
end)

hook.Add("PlayerSpawn", "gungame_clear_claim", function(ply)
    if not IsGunGameActive() then return end
    -- (the gamemode puts everybody who joins among the dead first: that is not a life)
    if ply.initialspawn then lastAliveState[ply] = nil return end
    if MODE._winFrozen and ply.Freeze then ply:Freeze(true) end -- round is over (someone won), stay frozen
    lastHit[ply] = nil
    if MODE.DamageLog then MODE.DamageLog[ply] = nil end
    lastAliveState[ply] = true
    Enter(ply)
    timer.Simple(0.3, function()
        if not IsValid(ply) or not ply:Alive() then return end
        GiveCurrentStageWeapon(ply)
    end)
end)

if MODES then MODES.gungame = MODE end

local function MakeDissolver(ent, position, dissolveType)
    local Dissolver = ents.Create("env_entity_dissolver")
    timer.Simple(5, function()
        if IsValid(Dissolver) then Dissolver:Remove() end
    end)
    if !IsValid(Dissolver) then return end
    Dissolver.Target = "dissolve" .. ent:EntIndex()
    Dissolver:SetKeyValue("dissolvetype", dissolveType or 0)
    Dissolver:SetKeyValue("magnitude", 0)
    Dissolver:SetPos(position or ent:GetPos())
    Dissolver:Spawn()
    ent:SetName(Dissolver.Target)
    Dissolver:Fire("Dissolve", Dissolver.Target, 0)
    Dissolver:Fire("Kill", "", 0.1)
    return Dissolver
end

hook.Add("RagdollDeath", "gungame_dissolve_dead", function(ply, rag)
    if not IsGunGameActive() then return end
    if not IsValid(rag) then return end
    timer.Simple(0.5, function()
        if IsValid(rag) then
            MakeDissolver(rag, rag:GetPos(), 0)
            SafeRemoveEntityDelayed(rag, 6) -- (one that was cut up does not always dissolve)
        end
    end)
end)

timer.Create("gungame_dissolve_dropped_weapons", 1, 0, function()
    if not IsGunGameActive() then return end
    for _, wep in ipairs(ents.FindByClass("weapon_*")) do
        if not IsValid(wep) then continue end
        if wep:IsWeapon() == false then continue end
        if IsValid(wep:GetOwner()) then continue end
        if wep:GetMoveType() == MOVETYPE_NONE then continue end
        wep._groundTime = wep._groundTime or CurTime()
        if CurTime() - wep._groundTime >= 5 then
            MakeDissolver(wep, wep:GetPos(), 0)
            wep._groundTime = nil
        end
    end
    for _, wep in ipairs(ents.FindByClass("weapon_*")) do
        if IsValid(wep) and IsValid(wep:GetOwner()) then
            wep._groundTime = nil
        end
    end
end)

-- Gun Game freezes everyone when a round is won. Make sure that freeze cannot
-- leak into whatever mode starts next.
hook.Add("ZB_StartRound", "gungame_unfreeze_after_round", function()
    local rnd = GetCurrentRoundSafe()
    if rnd and rnd.name == "gungame" then return end
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) and ply.Freeze then ply:Freeze(false) end
    end
end)

print("[gungame] server v1 loaded")
