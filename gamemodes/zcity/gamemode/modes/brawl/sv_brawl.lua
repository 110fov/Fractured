local MODE = MODE or {}
MODE.name = "brawl"
MODE.PrintName = "Brawl"
MODE.start_time = 0
MODE.ROUND_TIME = 1260
MODE.end_time = 10
MODE.grace_time = 8
MODE.GuiltDisabled = true
MODE._active = false

util.AddNetworkString("brawl_start")
util.AddNetworkString("brawl_progress")
util.AddNetworkString("brawl_final")
util.AddNetworkString("brawl_end")
util.AddNetworkString("brawl_grace")
util.AddNetworkString("brawl_music")
util.AddNetworkString("brawl_laststage_start")
util.AddNetworkString("brawl_laststage_stop")
util.AddNetworkString("brawl_round_end")

local respawnDelay = CreateConVar("zb_brawl_respawn_delay", "3", FCVAR_LUA_SERVER, "Brawl respawn delay")
local roundDuration = CreateConVar("zb_brawl_round_time", "600", FCVAR_LUA_SERVER, "Brawl round duration")
local debugCV = CreateConVar("zb_brawl_debug", "1", FCVAR_LUA_SERVER, "Print brawl debug to console")

MODE.PlayerProgress = {}
MODE.DamageLog = {}
MODE._winner = nil
MODE._leaderboard = nil
MODE._announceTimer = nil
MODE._roundStartWeapon = nil
MODE._respawnDue = {}
MODE._startGiven = false
MODE._granting = {}

local function Debug(msg, ...)
    if debugCV:GetBool() then
        print("[BRAWL] " .. string.format(msg, ...))
    end
end

local function SafeGiveRole(ply, roleName, color)
    if zb and zb.GiveRole then zb.GiveRole(ply, roleName, color) end
end
local function GetCurrentRoundSafe()
    if CurrentRound then return CurrentRound() end
    return nil
end
local function IsBrawlActive()
    local rnd = GetCurrentRoundSafe()
    if rnd and rnd.name then return rnd.name == "brawl" end
    return MODE._active == true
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

local function InitPlayer(ply, pool, final)
    local startWeapon = MODE._roundStartWeapon or pool[1] or "weapon_hg_crowbar"
    MODE.PlayerProgress[ply] = {
        stage = 1, kills = 0,
        unlocked = { startWeapon },
        finalWeapon = final,
        stagesTotal = 16
    }
end

local function SyncHUD(ply)
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    net.Start("brawl_progress")
        net.WriteUInt(pr.stage, 12)
        net.WriteUInt(pr.stagesTotal or 1, 12)
        net.WriteUInt(pr.kills, 16)
        local cw = pr.unlocked and pr.unlocked[pr.stage] or nil
        if not cw then
            if pr.stage >= (pr.stagesTotal or 1) then cw = pr.finalWeapon
            else cw = pr.unlocked and pr.unlocked[#pr.unlocked] or pr.finalWeapon or "" end
        end
        net.WriteString(cw or "")
        net.WriteBool(pr.stage >= (pr.stagesTotal or 1))
    net.Send(ply)
    if hg.RoundKills then hg.RoundKills.Show(ply, pr.stage, pr.kills) end
end

-- Somebody who was not there when the round began (joined late, or came back from the
-- spectators): the first weapon, the role, and what the others were told at the start
local function Enter(ply)
    if MODE.PlayerProgress[ply] or zb.ROUND_STATE ~= 1 then return end
    InitPlayer(ply, MODE:GetWeaponPool(), MODE:GetFinalWeapon())
    SafeGiveRole(ply, "Brawler", Color(190, 60, 60))
    net.Start("brawl_start") net.WriteUInt(MODE.ROUND_TIME, 16) net.Send(ply)
    if (MODE._graceEnd or 0) > CurTime() then
        net.Start("brawl_grace") net.WriteFloat(MODE._graceEnd) net.Send(ply)
    end
    for other, pr in pairs(MODE.PlayerProgress) do
        if IsValid(other) and pr.stage >= pr.stagesTotal then
            net.Start("brawl_laststage_start") net.WriteEntity(other) net.Send(ply)
            break
        end
    end
    Debug("%s joined the round", ply:Nick())
end
-- the last weapon is a gun: loaded, and enough powder for a few more tries
local function LoadGun(ply, wep)
    if not IsValid(wep) or not wep.GetMaxClip1 then return end
    local clip, ammo = wep:GetMaxClip1(), wep:GetPrimaryAmmoType()
    if not clip or clip <= 0 or not ammo or ammo < 0 then return end
    wep:SetClip1(clip)
    ply:SetAmmo(math.max(clip * 4, 8), ammo)
end

local function GiveMeleeOnly(ply, class)
    if not IsValid(ply) then return end
    MODE._granting[ply] = true
    ply:StripWeapons()
    local hands = GetHandsClass()
    if hands then ply:Give(hands) end
    local wep = nil
    if class and class ~= hands then
        wep = ply:Give(class)
        if IsValid(wep) then
            if wep.NoHolster == true then wep.NoHolster = false end
            -- Prevent ragdoll/death dropping, which caused duplicate weapons
            wep.NoDrop = true
            LoadGun(ply, wep)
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
        LoadGun(ply, wep)
        ply:SelectWeapon(class)
    end
end

local function AddRandomUnlock(ply, pool)
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    if pr.stage >= (pr.stagesTotal - 1) then
        pr.stage = pr.stagesTotal
        if not table.HasValue(pr.unlocked, pr.finalWeapon) then
            pr.unlocked[#pr.unlocked + 1] = pr.finalWeapon
        end
        GiveMeleeOnly(ply, pr.finalWeapon)
        SyncHUD(ply)
        net.Start("brawl_final") net.WriteEntity(ply) net.WriteString(pr.finalWeapon) net.Broadcast()
        net.Start("brawl_laststage_start") net.WriteEntity(ply) net.Broadcast()
        Debug("%s reached FINAL stage", ply:Nick())
        return nil
    end
    local owned = {}
    for _, c in ipairs(pr.unlocked) do owned[c] = true end
    local candidates = {}
    for _, c in ipairs(pool) do
        if not owned[c] and c ~= pr.finalWeapon then candidates[#candidates + 1] = c end
    end
    if #candidates > 0 then
        local new = candidates[math.random(#candidates)]
        pr.unlocked[#pr.unlocked + 1] = new
        pr.stage = #pr.unlocked
        GiveMeleeOnly(ply, new)
        ply:SetHealth(math.min(100, ply:Health() + 25))
        SyncHUD(ply)
        Debug("%s unlocked %s (stage %d)", ply:Nick(), new, pr.stage)
        return new
    else
        pr.stage = pr.stagesTotal
        if not table.HasValue(pr.unlocked, pr.finalWeapon) then
            pr.unlocked[#pr.unlocked + 1] = pr.finalWeapon
        end
        GiveMeleeOnly(ply, pr.finalWeapon)
        SyncHUD(ply)
        net.Start("brawl_final") net.WriteEntity(ply) net.WriteString(pr.finalWeapon) net.Broadcast()
        net.Start("brawl_laststage_start") net.WriteEntity(ply) net.Broadcast()
        return nil
    end
end

-- ============================================================
-- RESPAWN — tries every known Homigrad method
-- ============================================================

local function TryRespawn(ply)
    if not IsValid(ply) then return false end
    Debug("TryRespawn: %s | team=%s alive=%s", ply:Nick(), tostring(ply:Team()), tostring(ply:Alive()))

    -- 1. Clear Homigrad organism death state
    if ply.organism then
        if ply.organism.health ~= nil then ply.organism.health = 100 end
        ply.organism.dead = false
        if ply.organism.stamina and ply.organism.stamina[1] and ply.organism.stamina.max then
            ply.organism.stamina[1] = ply.organism.stamina.max
        end
        if ply.organism.bleed then ply.organism.bleed = 0 end
        if ply.organism.internalBleed then ply.organism.internalBleed = 0 end
        -- Remove fake ragdoll if present
        if IsValid(ply.organism.fakePlayer) then
            ply.organism.fakePlayer:Remove()
            ply.organism.fakePlayer = nil
        end
    end

    -- 2. Leave spectator / set to a playable team
    if ply:Team() == TEAM_SPECTATOR then
        if ply.UnSpectate then ply:UnSpectate() end
        ply:SetTeam(1) -- 1 = first playable team; adjust if Z-City uses a different spawn team
    end

    -- 3. Z-City / Homigrad helper if present
    if zcity and zcity.Respawn then
        Debug("Using zcity.Respawn")
        local ok, err = pcall(zcity.Respawn, ply)
        if not ok then Debug("zcity.Respawn failed: %s", tostring(err)) end
    elseif zb and zb.RespawnPlayer then
        Debug("Using zb.RespawnPlayer")
        local ok, err = pcall(zb.RespawnPlayer, ply)
        if not ok then Debug("zb.RespawnPlayer failed: %s", tostring(err)) end
    end

    -- 4. Standard GMod spawn
    if ply.Alive and not ply:Alive() then
        local ok, err = pcall(function() ply:Spawn() end)
        if not ok then Debug("ply:Spawn() failed: %s", tostring(err)) end
    elseif not ply:Alive() then
        ply:Spawn()
    end

    -- 5. GAMEMODE:PlayerSpawn hook
    if GAMEMODE and GAMEMODE.PlayerSpawn then
        local ok, err = pcall(GAMEMODE.PlayerSpawn, GAMEMODE, ply)
        if not ok then Debug("GAMEMODE:PlayerSpawn failed: %s", tostring(err)) end
    end

    -- 6. Force position to a random spawn point
    if ply.GetRandomSpawn then
        local ok = pcall(function() ply:GetRandomSpawn() end)
        if not ok then Debug("GetRandomSpawn failed") end
    end

    if ply.UnFreeze then ply:UnFreeze() end
    Debug("TryRespawn done: %s alive=%s", ply:Nick(), tostring(ply:Alive()))
    return ply:Alive()
end

local function ScheduleRespawn(ply)
    if not IsValid(ply) then return end
    local delay = math.max(0.5, respawnDelay:GetFloat())
    Debug("Scheduling respawn for %s in %.1fs", ply:Nick(), delay)
    timer.Simple(delay, function()
        if not IsValid(ply) then return end
        if not IsBrawlActive() then return end
        local success = TryRespawn(ply)
        if success then
            timer.Simple(0.3, function()
                if not IsValid(ply) or not ply:Alive() then return end
                local pr = MODE.PlayerProgress[ply]
                if pr then
                    GiveMeleeOnly(ply, pr.unlocked[pr.stage])
                    SyncHUD(ply)
                end
                MODE._respawnDue[ply] = nil
                Debug("Respawn confirmed for %s", ply:Nick())
            end)
        else
            -- Retry once after another delay
            Debug("Respawn failed for %s — retrying", ply:Nick())
            timer.Simple(1.5, function()
                if not IsValid(ply) or not IsBrawlActive() then return end
                local ok2 = TryRespawn(ply)
                if ok2 then
                    local pr = MODE.PlayerProgress[ply]
                    if pr then GiveMeleeOnly(ply, pr.unlocked[pr.stage]) SyncHUD(ply) end
                    MODE._respawnDue[ply] = nil
                    Debug("Respawn retry succeeded for %s", ply:Nick())
                else
                    Debug("Respawn retry ALSO failed for %s — clearing flag so Think can retry", ply:Nick())
                    MODE._respawnDue[ply] = nil
                end
            end)
        end
    end)
end

-- ============================================================
-- MODE METHODS
-- ============================================================

function MODE:CanLaunch() return true end

function MODE:Intermission()
    game.CleanUpMap()
    ResetProgress()
    if hg.RoundKills then hg.RoundKills.Reset() end
    self._active = true
    self.ROUND_TIME = roundDuration:GetInt()
    if hg and hg.UpdateRoundTime then hg.UpdateRoundTime(self.ROUND_TIME) end
    local pool = self:GetWeaponPool()
    local final = self:GetFinalWeapon()
    for _, cls in ipairs(pool) do EnsureHolsterable(cls) end
    EnsureHolsterable(final)
    self._roundStartWeapon = pool[math.random(#pool)] or "weapon_hg_crowbar"
    if self._roundStartWeapon == final and #pool > 1 then
        self._roundStartWeapon = pool[1] ~= final and pool[1] or pool[2]
    end
    for _, ply in ipairs(player.GetAll()) do
        if ply:Team() == TEAM_SPECTATOR then continue end
        ply:SetupTeam(0)
        InitPlayer(ply, pool, final)
        SafeGiveRole(ply, "Brawler", Color(190, 60, 60))
    end
    net.Start("brawl_start") net.WriteUInt(self.ROUND_TIME, 16) net.Broadcast()
    MODE._startGiven = false
    Debug("Intermission done, start weapon: %s", tostring(self._roundStartWeapon))
end

function MODE:RoundStart()
    self._active = true
    for _, ply in player.Iterator() do ply:Freeze(false) end
    -- The recurring "TOP 1/2/3 ... Kills" chat announcer was removed. It
    -- leaked into other modes when a brawl round ended without the normal
    -- cleanup, and the end-round panel already provides the leaderboard.
    if self._announceTimer then
        timer.Remove(self._announceTimer)
        self._announceTimer = nil
    end
    for _, ply in player.Iterator() do
        if ply:Team() ~= TEAM_SPECTATOR then
            SafeGiveRole(ply, "Brawler", Color(190, 60, 60))
        end
    end
    net.Start("brawl_music") net.WriteString("brawlstart.mp3") net.Broadcast()

    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
        local pr = self.PlayerProgress[ply]
        if not pr then
            InitPlayer(ply, self:GetWeaponPool(), self:GetFinalWeapon())
            pr = self.PlayerProgress[ply]
        end
        GiveMeleeOnly(ply, pr.unlocked[pr.stage])
        SyncHUD(ply)
    end

    MODE._graceEnd = CurTime() + MODE.grace_time
    net.Start("brawl_grace") net.WriteFloat(MODE._graceEnd) net.Broadcast()

    timer.Create("brawl_grace_give", MODE.grace_time, 1, function()
        if not IsBrawlActive() then return end
        for _, ply in ipairs(player.GetAll()) do
            if not IsValid(ply) or not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
            local pr = MODE.PlayerProgress[ply]
            if pr then GiveMeleeOnly(ply, pr.unlocked[pr.stage]) SyncHUD(ply) end
        end
        MODE._startGiven = true
    end)
    Debug("RoundStart")
end

function MODE:GiveEquipment()
    for _, ply in ipairs(player.GetAll()) do
        if not ply:Alive() or ply:Team() == TEAM_SPECTATOR then continue end
        local pr = MODE.PlayerProgress[ply]
        if pr then GiveMeleeOnly(ply, pr.unlocked[pr.stage]) end
    end
end

function MODE:RoundThink() end

function MODE:ShouldRoundEnd()
    if self._winner ~= nil then return true end
    -- End the round when the round timer expires (handled by zb:ShouldRoundEnd)
    return nil
end

function MODE:EndRound()
    self._active = false
    -- Stop the recurring chat leaderboard before anything else can error.
    if self._announceTimer then
        timer.Remove(self._announceTimer)
        self._announceTimer = nil
    end
    if timer.Exists("brawl_top3_announce") then timer.Remove("brawl_top3_announce") end
    local ranks = {}
    for ply, pr in pairs(MODE.PlayerProgress) do
        ranks[#ranks + 1] = { ply = ply, kills = pr.kills, stage = pr.stage }
    end
    table.sort(ranks, function(a, b) return (a.kills or 0) > (b.kills or 0) end)
    MODE._leaderboard = ranks
    local fallbackWinner = (#ranks > 0) and ranks[1].ply or nil
    local winnerEnt = IsValid(self._winner) and self._winner or (IsValid(fallbackWinner) and fallbackWinner or NULL)
    if XP and XP.OnRoundPay and IsValid(winnerEnt) and winnerEnt:IsPlayer() then XP.OnRoundPay(winnerEnt) end
    if IsValid(winnerEnt) and winnerEnt:IsPlayer() then
        if hg and hg.achievements and hg.achievements.SetPlayerAchievement then
            hg.achievements.SetPlayerAchievement(winnerEnt, "brawler", 1)
        end
    end
    local top = {}
    for i = 1, #ranks do top[i] = { name = IsValid(ranks[i].ply) and ranks[i].ply:Nick() or "", kills = ranks[i].kills or 0 } end
    timer.Simple(2, function()
        net.Start("brawl_end")
            net.WriteEntity(winnerEnt)
            net.WriteUInt(#top, 7)
            for i = 1, #top do
                net.WriteString(top[i].name)
                net.WriteUInt(top[i].kills, 16)
            end
            -- extra for the round-end leaderboard (old readers just ignore it)
            for i = 1, #top do
                net.WriteEntity(IsValid(ranks[i].ply) and ranks[i].ply or NULL)
                net.WriteUInt(math.Clamp(ranks[i].stage or 0, 0, 4095), 12)
            end
        net.Broadcast()
        net.Start("brawl_round_end") net.Broadcast()
    end)
    ResetProgress()
end

function MODE:PlayerCanDropWeapon(_, ply, wep) return false end

function MODE:FullDeath(_, victim, inflictor, attacker)
    if not IsBrawlActive() then return end
    if self._winner then return end
    local prVictim = self.PlayerProgress[victim]
    if not prVictim then return end
    MODE._respawnDue[victim] = true
    if prVictim.stage >= prVictim.stagesTotal then
        prVictim.stage = math.max(math.min(prVictim.stagesTotal - 1, #prVictim.unlocked), 1)
        local give = prVictim.unlocked[prVictim.stage]
        if give then GiveMeleeOnly(victim, give) end
        SyncHUD(victim)
        net.Start("brawl_laststage_stop") net.WriteEntity(victim) net.Broadcast()
    end
end

-- ============================================================
-- DAMAGE TRACKING
-- ============================================================

local lastHit = {}

hook.Add("EntityTakeDamage", "brawl_track_dmg", function(target, dmginfo)
    if not IsBrawlActive() then return end
    local victim = GetRealPlayer(target)
    if not victim then return end
    local attacker = GetRealPlayer(dmginfo:GetAttacker())
    if not attacker or attacker == victim then return end
    if dmginfo:GetDamage() <= 0 then return end
    local wep = dmginfo:GetInflictor()
    if not (IsValid(wep) and wep:IsWeapon()) then wep = attacker:GetActiveWeapon() end
    local cls = IsValid(wep) and wep:GetClass() or ""
    -- (the same hit may have been told apart just before: see below)
    local was = lastHit[victim]
    local same = was and was.attacker == attacker and CurTime() - was.time < 0.1
    lastHit[victim] = { attacker = attacker, class = cls, time = CurTime(), bullet = dmginfo:IsBulletDamage(), head = same and was.head }
    MODE.DamageLog[victim] = MODE.DamageLog[victim] or {}
    local log = MODE.DamageLog[victim][attacker] or { dmg = 0, weapon = "" }
    log.dmg = log.dmg + dmginfo:GetDamage()
    log.weapon = cls
    MODE.DamageLog[victim][attacker] = log
end)

hook.Add("HomigradDamage", "brawl_track_hg", function(ply, dmgInfo, hitgroup, ent, harm)
    if not IsBrawlActive() then return end
    if (harm or 0) <= 0 then return end
    local victim = GetRealPlayer(ply)
    if not victim then return end
    local attacker = dmgInfo and GetRealPlayer(dmgInfo:GetAttacker())
    if not attacker or attacker == victim then return end
    local wep = dmgInfo:GetInflictor()
    if not (IsValid(wep) and wep:IsWeapon()) then wep = attacker:GetActiveWeapon() end
    local cls = IsValid(wep) and wep:GetClass() or ""
    lastHit[victim] = { attacker = attacker, class = cls, time = CurTime(), bullet = dmgInfo:IsBulletDamage(), head = hitgroup == HITGROUP_HEAD }
    MODE.DamageLog[victim] = MODE.DamageLog[victim] or {}
    local log = MODE.DamageLog[victim][attacker] or { dmg = 0, weapon = "" }
    log.dmg = log.dmg + harm
    log.weapon = cls
    MODE.DamageLog[victim][attacker] = log
end)

local CLAIM_WINDOW = 20

local function Brawl_OnKill(victim, attacker)
    if not IsBrawlActive() then return end
    if not IsValid(attacker) or not attacker:IsPlayer() then
        local dmgLog = MODE.DamageLog[victim]
        local bestAttacker, maxDmg = nil, 0
        if dmgLog then
            for atk, data in pairs(dmgLog) do
                if IsValid(atk) and atk:IsPlayer() and atk ~= victim and data.dmg > maxDmg then
                    maxDmg = data.dmg
                    bestAttacker = atk
                end
            end
        end
        if not bestAttacker then
            local rec = lastHit[victim]
            if rec and (CurTime() - (rec.time or 0)) <= CLAIM_WINDOW then bestAttacker = rec.attacker end
        end
        attacker = bestAttacker
    end
    if not IsValid(attacker) or not attacker:IsPlayer() then
        Debug("Death detected but no attacker for %s", IsValid(victim) and victim:Nick() or "?")
        if hg.RoundKills then hg.RoundKills.Kill(nil, victim) end
        return
    end
    if attacker == victim then
        if hg.RoundKills then hg.RoundKills.Kill(nil, victim) end
        return
    end
    -- what they were hit with, not what is in the hand by now
    local with, rec = "", lastHit[victim]
    local dmgLog = MODE.DamageLog[victim]
    if rec and rec.attacker == attacker then with = rec.class
    elseif dmgLog and dmgLog[attacker] then with = dmgLog[attacker].weapon or "" end
    if with == "" and IsValid(attacker:GetActiveWeapon()) then with = attacker:GetActiveWeapon():GetClass() end
    if hg.RoundKills then
        local near = rec and rec.attacker == attacker
        hg.RoundKills.Kill(attacker, victim, with, near and rec.bullet, near and rec.head)
    end
    lastHit[victim] = nil
    MODE.DamageLog[victim] = nil
    local pr = MODE.PlayerProgress[attacker]
    if not pr then Debug("%s got kill but no progress entry", attacker:Nick()) return end
    pr.kills = pr.kills + 1
    Debug("%s killed %s (kills=%d)", attacker:Nick(), victim:Nick(), pr.kills)
    if attacker.organism then
        local org = attacker.organism
        if org.stamina and org.stamina[1] and org.stamina.max then org.stamina[1] = org.stamina.max end
        if org.bleed then org.bleed = math.max(org.bleed - 10, 0) end
        if org.internalBleed then org.internalBleed = math.max(org.internalBleed - 5, 0) end
    end
    attacker:SetHealth(math.min(attacker:GetMaxHealth() or 100, attacker:Health() + 10))
    if pr.stage >= pr.stagesTotal then
        if with == pr.finalWeapon then
            MODE._winner = attacker
            Debug("%s WINS with final weapon!", attacker:Nick())
        end
    else
        AddRandomUnlock(attacker, MODE:GetWeaponPool())
    end
    SyncHUD(attacker)
end

-- ============================================================
-- DEATH DETECTION (Think) — primary
-- ============================================================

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

hook.Add("Think", "brawl_death_detect", function()
    if not IsBrawlActive() then return end
    for _, ply in ipairs(player.GetAll()) do
        if not IsValid(ply) or ply.initialspawn then continue end -- (still being let in)
        if ply:Team() == TEAM_SPECTATOR then
            lastAliveState[ply] = nil
            continue
        end
        local isAlive = not IsConsideredDead(ply)
        local wasAlive = lastAliveState[ply]
        if wasAlive == true and not isAlive and not MODE._respawnDue[ply] then
            Debug("Think detected death: %s", ply:Nick())
            Brawl_OnKill(ply, nil)
            MODE:FullDeath("Think", ply, nil, nil)
            ScheduleRespawn(ply)
        elseif wasAlive == nil and not isAlive and not MODE._respawnDue[ply] and zb.ROUND_STATE == 1 then
            -- just arrived: brought in like after a death, but it is nobody's kill
            MODE._respawnDue[ply] = true
            ScheduleRespawn(ply)
        end
        -- If respawn due is set but player is now alive, clear it
        if MODE._respawnDue[ply] and isAlive then
            MODE._respawnDue[ply] = nil
        end
        -- If respawn due but player has been dead a while and no timer is pending, reschedule
        lastAliveState[ply] = isAlive
    end
end)

-- Backup: the death itself. It comes before the Think above sees it, and marks the victim
-- so that the same death is not counted there again.
hook.Add("PlayerDeath", "brawl_count_backup", function(victim, inflictor, attacker)
    if not IsBrawlActive() then return end
    if MODE._respawnDue[victim] or victim:Team() == TEAM_SPECTATOR then return end
    lastAliveState[victim] = false
    -- nearly every death here is a ply:Kill() by the organism, which names the victim as the
    -- killer: then it goes to whoever hurt them, like in the Think
    if not IsValid(attacker) or not attacker:IsPlayer() or attacker == victim then attacker = nil end
    Debug("PlayerDeath backup: victim=%s attacker=%s", 
        IsValid(victim) and victim:Nick() or "?", 
        IsValid(attacker) and attacker:Nick() or "nil")
    Brawl_OnKill(victim, attacker)
    MODE:FullDeath("PlayerDeath", victim, inflictor, attacker)
    ScheduleRespawn(victim)
end)

-- ============================================================
-- SAFETY NET
-- ============================================================

local lastCheck = {}
hook.Add("PlayerPostThink", "brawl_ensure_gear", function(ply)
    if not IsBrawlActive() then return end
    if not ply:Alive() or ply:Team() == TEAM_SPECTATOR then return end
    -- Don't re-grant weapons while ragdolled/unconscious (caused duplicates)
    local org = ply.organism
    if org and org.otrub then return end
    if IsValid(ply.FakeRagdoll) then return end
    local now = CurTime()
    if (lastCheck[ply] or 0) > now - 1.0 then return end
    lastCheck[ply] = now
    local pr = MODE.PlayerProgress[ply]
    if not pr then return end
    local expected = pr.unlocked[pr.stage]
    if not expected then return end
    local hands = GetHandsClass()
    local hasReal = false
    for _, w in ipairs(ply:GetWeapons()) do
        if w:GetClass() ~= hands then hasReal = true break end
    end
    -- thrown away: it has to be picked up again (or 30 s after it is gone)
    if not hasReal and ply.hgThrewAt then
        if IsValid(ply.hgThrownEnt) or CurTime() - ply.hgThrewAt < 30 then return end
    end
    ply.hgThrewAt, ply.hgThrownEnt = nil, nil
    if not hasReal then EnsureWeapon(ply, expected) end
end)

hook.Add("StartCommand", "brawl_grace_block", function(ply, mv)
    if not IsBrawlActive() then return end
    if CurTime() < (MODE._graceEnd or 0) then
        mv:RemoveKey(IN_ATTACK); mv:RemoveKey(IN_ATTACK2); mv:RemoveKey(IN_RELOAD)
        mv:RemoveKey(IN_FORWARD); mv:RemoveKey(IN_BACK)
        mv:RemoveKey(IN_MOVELEFT); mv:RemoveKey(IN_MOVERIGHT)
        mv:RemoveKey(IN_JUMP); mv:RemoveKey(IN_DUCK)
        mv:SetButtons(0)
    end
end)

hook.Add("PlayerSpawn", "brawl_clear_claim", function(ply)
    if not OverrideSpawn then ply.hgThrewAt, ply.hgThrownEnt = nil, nil end
    if not IsBrawlActive() then return end
    -- (the gamemode puts everybody who joins among the dead first: that is not a life)
    if ply.initialspawn then lastAliveState[ply] = nil return end
    lastHit[ply] = nil
    if MODE.DamageLog then MODE.DamageLog[ply] = nil end
    lastAliveState[ply] = true
    Enter(ply)
    timer.Simple(0.3, function()
        if not IsValid(ply) or not ply:Alive() then return end
        local pr = MODE.PlayerProgress[ply]
        if pr then
            GiveMeleeOnly(ply, pr.unlocked[pr.stage])
            SyncHUD(ply)
        end
    end)
end)

if MODES then MODES.brawl = MODE end
-- Kill any old recurring TOP-chat timer left behind by a previous file load
-- even when timer.GetTable is unavailable. Names were brawl_top3_<os.time>.
if SERVER then
    local now = os.time()
    for i = 0, 86400 do
        timer.Remove("brawl_top3_" .. (now - i))
    end
end

print("[brawl] recurring TOP chat announcer removed v4 loaded")

concommand.Add("brawl_debug_gear", function(ply)
    print("=== BRAWL DEBUG ===")
    local rnd = GetCurrentRoundSafe()
    print("CurrentRound:", rnd and (rnd.name or "table") or "nil")
    print("MODE._active:", MODE._active)
    print("IsBrawlActive():", IsBrawlActive())
    print("_roundStartWeapon:", tostring(MODE._roundStartWeapon))
    print("weapon_hands_sh:", weapons.GetStored("weapon_hands_sh") ~= nil)
    print("weapon_hg_crowbar:", weapons.GetStored("weapon_hg_crowbar") ~= nil)
    print("Pool size:", #MODE:GetWeaponPool())
    if IsValid(ply) then
        local pr = MODE.PlayerProgress[ply]
        print("Your progress:", pr and (pr.stage .. "/" .. pr.stagesTotal .. " kills=" .. pr.kills) or "nil")
        print("ply:Alive():", ply:Alive())
        print("ply:Team():", ply:Team(), "(SPEC=", TEAM_SPECTATOR, ")")
        print("_respawnDue:", tostring(MODE._respawnDue[ply]))
        if ply.organism then
            print("organism.health:", tostring(ply.organism.health))
            print("organism.dead:", tostring(ply.organism.dead))
            print("organism.fakePlayer:", IsValid(ply.organism.fakePlayer) and "valid" or "nil/invalid")
        else
            print("organism: nil")
        end
        print("Your weapons:")
        for _, w in ipairs(ply:GetWeapons()) do print("  -", w:GetClass()) end
    end
end)

concommand.Add("brawl_debug_respawn", function(ply)
    if not IsValid(ply) then return end
    Debug("Manual respawn triggered for %s", ply:Nick())
    local ok = TryRespawn(ply)
    print("Respawn result:", ok)
end)
local function MakeDissolver(ent, position, dissolveType)
    local Dissolver = ents.Create("env_entity_dissolver")
    timer.Simple(5, function()
        if IsValid(Dissolver) then Dissolver:Remove() end
    end)
    if !IsValid(Dissolver) then return end
    Dissolver.Target = "dissolve"..ent:EntIndex()
    Dissolver:SetKeyValue("dissolvetype", dissolveType or 0)
    Dissolver:SetKeyValue("magnitude", 0)
    Dissolver:SetPos(position or ent:GetPos())
    Dissolver:Spawn()
    ent:SetName(Dissolver.Target)
    Dissolver:Fire("Dissolve", Dissolver.Target, 0)
    Dissolver:Fire("Kill", "", 0.1)
    return Dissolver
end

-- knocked out is dead here, two seconds later. Nothing says so
local outSince = {}
timer.Create("brawl_knocked_out", 0.25, 0, function()
    if not IsBrawlActive() then
        if next(outSince) then outSince = {} end
        return
    end
    for _, ply in player.Iterator() do
        local org = ply.organism
        if ply:Alive() and ply:Team() ~= TEAM_SPECTATOR and org and org.otrub and not org.godmode then
            outSince[ply] = outSince[ply] or CurTime()
            if CurTime() - outSince[ply] >= 2 then
                outSince[ply] = nil
                ply:Kill()
            end
        else
            outSince[ply] = nil
        end
    end
end)

hook.Add("RagdollDeath", "brawl_dissolve_dead", function(ply, rag)
    if not IsBrawlActive() then return end
    if not IsValid(rag) then return end
    timer.Simple(0.5, function()
        if IsValid(rag) then
            MakeDissolver(rag, rag:GetPos(), 0)
            SafeRemoveEntityDelayed(rag, 6) -- (one that was cut up does not always dissolve)
        end
    end)
end)

-- Safety net: whenever any new round starts, kill every brawl leaderboard
-- timer if the new mode is not brawl. Older builds named these timers
-- "brawl_top3_<timestamp>", so match the prefix as well.
hook.Add("ZB_StartRound", "brawl_clear_stale_announce", function()
    local rnd = GetCurrentRoundSafe()
    if rnd and rnd.name == "brawl" then return end
    local names = {}
    if timer.GetTable then
        local ok, tbl = pcall(timer.GetTable)
        if ok and istable(tbl) then
            for name in pairs(tbl) do
                if isstring(name) and string.StartWith(name, "brawl_top3") then
                    names[#names + 1] = name
                end
            end
        end
    end
    if MODE._announceTimer then names[#names + 1] = MODE._announceTimer end
    for _, name in ipairs(names) do
        if timer.Exists(name) then timer.Remove(name) end
    end
    MODE._announceTimer = nil
end)
-- Dissolve dropped weapons that sit on the ground for more than 5 seconds
timer.Create("brawl_dissolve_dropped_weapons", 1, 0, function()
    if not IsBrawlActive() then return end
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
    -- Reset ground timer for weapons that get picked up
    for _, wep in ipairs(ents.FindByClass("weapon_*")) do
        if IsValid(wep) and IsValid(wep:GetOwner()) then
            wep._groundTime = nil
        end
    end
end)
