-- Leg-shot knockdown
-- When a player is shot in a leg there is a chance (25% by default) that the
-- leg buckles and they fall into their ragdoll for a few seconds.
-- After the fall a few contextual thoughts play - each one only once.

local NET_NONE = nil -- (no networking needed, thoughts use the built-in system)

local LEG_HITGROUPS = {
    [HITGROUP_LEFTLEG] = true,
    [HITGROUP_RIGHTLEG] = true,
}

if SERVER then
    util.AddNetworkString("ZC_LegShotFall") -- reserved for future client fx

    local cv = {}

    local function MakeCVar(name, default, description)
        cv[name] = CreateConVar(name, tostring(default), FCVAR_ARCHIVE, description)
    end

    MakeCVar("hg_legshotfall_enabled", 1,
        "Enable the leg-shot knockdown chance.")

    MakeCVar("hg_legshotfall_chance", 25,
        "Percent chance a leg bullet wound drops the player.")

    MakeCVar("hg_legshotfall_mindmg", 3,
        "Minimum bullet damage to the leg for the knockdown roll.")

    MakeCVar("hg_legshotfall_getup_min", 1.2,
        "Minimum seconds spent down after a leg-shot fall.")

    MakeCVar("hg_legshotfall_getup_max", 2.8,
        "Maximum seconds spent down after a leg-shot fall.")

    MakeCVar("hg_legshotfall_cooldown", 5,
        "Seconds between leg-shot falls.")

    local function Enabled() return cv["hg_legshotfall_enabled"]:GetBool() end

    local function Num(name, fallback)
        local c = cv[name]
        if not c then return fallback end
        local v = c:GetFloat()
        if v ~= v then return fallback end
        return v
    end

    local function Clamp(v, lo, hi)
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    --[[------------------------------------------------------------
        Thoughts
    ------------------------------------------------------------]]--

    local THOUGHTS = {
        -- picked right as the player goes down
        immediate = {
            "My leg—!",
            "I'm hit! My leg!",
            "Ah—my leg gave out!",
            "I can't stand—!",
            "Down, I'm going down—",
            "My leg won't hold me!",
        },
        -- they were sprinting when it happened
        sprint = {
            "I was running too fast to catch myself...",
            "One step and my leg just folded.",
            "I shouldn't have been moving that fast...",
            "My own momentum put me down...",
        },
        -- already low on blood
        bloodloss = {
            "Everything's getting dark...",
            "So dizzy... I can't get up yet...",
            "I've lost too much blood...",
            "My head is spinning...",
        },
        -- the other leg is already wrecked
        bothlegs = {
            "Both legs are shot to hell...",
            "I can't feel either leg...",
            "I'm not walking away from this...",
            "Neither leg will answer me...",
        },
        -- while lying down, a couple seconds later
        down = {
            "Just breathe... wait for the pain to pass.",
            "I need to get up. Move. Move!",
            "Someone will see me down here...",
            "My hands are shaking too much...",
            "Keep pressure on it... keep pressure...",
            "The ground is so cold...",
            "Get up. Come on. Get up.",
        },
        -- once per life, when they get back up
        up = {
            "Okay. Up. Don't stop moving.",
            "It holds. It holds. Keep going.",
            "One more step. Just one more.",
            "Don't think about it. Just walk.",
            "I'm not dying on my knees.",
        },
    }

    local function PickThought(ply, pool)
        if type(pool) ~= "table" or #pool == 0 then return nil end
        local last = ply.ZC_LegShotLastThought
        local line
        for _ = 1, 6 do
            line = pool[math.random(#pool)]
            if line ~= last then break end
        end
        ply.ZC_LegShotLastThought = line
        return line
    end

    -- Each thought plays just once: we track what this life has already said.
    local function SayOnce(ply, text, key, delay)
        if not IsValid(ply) or not text then return end
        if not ply.Thought then return end

        -- A leg-shot fall is already a busy moment. Do not read the player
        -- four different thoughts for one knockdown; keep the lines spaced.
        if key == "legshot_up_life" then
            if ply.ZC_LegShotSaidUp then return end
            ply.ZC_LegShotSaidUp = true
        elseif (ply.ZC_LegShotThoughtCD or 0) > CurTime() then
            return
        else
            ply.ZC_LegShotThoughtCD = CurTime() + math.Rand(15, 25)
        end

        ply.ZC_LegShotSaid = ply.ZC_LegShotSaid or {}
        if ply.ZC_LegShotSaid[text] then return end
        ply.ZC_LegShotSaid[text] = true

        pcall(ply.Thought, ply, text, delay or 0, key, 0, Color(255, 70, 70, 255))
    end

    --[[------------------------------------------------------------
        Knockdown
    ------------------------------------------------------------]]--

    local function ShouldFall(ply)
        if not IsValid(ply) or not ply:Alive() then return false end
        if IsValid(ply.FakeRagdoll) then return false end
        if ply:InVehicle() then return false end
        if not hg or not hg.Fake then return false end

        local now = CurTime()
        if now < (ply.ZC_LegShotCooldownUntil or 0) then return false end

        return true
    end

    local function FallDown(ply, hitgroup)
        if not ShouldFall(ply) then return end

        local now = CurTime()
        ply.ZC_LegShotCooldownUntil = now + math.max(1, Num("hg_legshotfall_cooldown", 5))

        -- context for the thoughts, gathered before we go down
        local speed = ply:GetVelocity():Length2D()
        local org = type(ply.organism) == "table" and ply.organism or nil
        local lowBlood = org and org.blood and org.blood < 3000
        local otherLeg = org and ((hitgroup == HITGROUP_LEFTLEG and (org.rleg or 0) > 0)
            or (hitgroup == HITGROUP_RIGHTLEG and (org.lleg or 0) > 0))

        local vel = ply:GetVelocity()
        ply:SetVelocity(Vector(0, 0, math.min(vel.z or 0, 0)))

        local ok = pcall(hg.Fake, ply)
        if not ok or not IsValid(ply.FakeRagdoll) then return end

        local fallDur = 0
        if hg.PlayFallAnim then
            fallDur = hg.PlayFallAnim(ply, "forward") or 0
        end

        local minDelay = math.max(0.4, Num("hg_legshotfall_getup_min", 1.2))
        local maxDelay = math.max(minDelay, Num("hg_legshotfall_getup_max", 2.8))
        local delay = math.Rand(minDelay, maxDelay)
        if fallDur > 0 then delay = math.max(delay, fallDur + 0.15) end

        ply.ZC_LegShotLockUntil = now + delay
        ply.ZC_LegShotToken = (ply.ZC_LegShotToken or 0) + 1
        local token = ply.ZC_LegShotToken

        -- immediate reaction, once
        SayOnce(ply, PickThought(ply, THOUGHTS.immediate), "legshot_fall_" .. token, 0.4)

        -- contextual reaction, once, chosen by what was happening
        local pool
        if otherLeg then
            pool = THOUGHTS.bothlegs
        elseif lowBlood then
            pool = THOUGHTS.bloodloss
        elseif speed > 150 then
            pool = THOUGHTS.sprint
        end
        if pool then
            SayOnce(ply, PickThought(ply, pool), "legshot_ctx_" .. token, 1.2)
        end

        -- a thought while they are still on the ground, once
        timer.Simple(math.Rand(2, 3.5), function()
            if not IsValid(ply) or not ply:Alive() then return end
            if ply.ZC_LegShotToken ~= token then return end
            if not IsValid(ply.FakeRagdoll) then return end
            SayOnce(ply, PickThought(ply, THOUGHTS.down), "legshot_down_" .. token, 0)
        end)

        -- help them back up once the lock expires
        timer.Simple(delay, function()
            if not IsValid(ply) or not ply:Alive() then return end
            if ply.ZC_LegShotToken ~= token then return end
            ply.ZC_LegShotLockUntil = 0
            if IsValid(ply.FakeRagdoll) and hg and hg.FakeUp then
                pcall(hg.FakeUp, ply)
                -- one-time thought on getting back up
                SayOnce(ply, PickThought(ply, THOUGHTS.up), "legshot_up_life", 0.8)
            end
        end)
    end

    --[[------------------------------------------------------------
        Hooks
    ------------------------------------------------------------]]--

    hook.Add("HomigradDamage", "ZC_LegShotFall",
        function(ent, dmgInfo, hitgroup)
            if not Enabled() then return end
            if not LEG_HITGROUPS[hitgroup] then return end
            if not IsValid(ent) or not dmgInfo then return end

            local ply = ent
            if ent:IsRagdoll() then
                local owner = hg and hg.RagdollOwner and hg.RagdollOwner(ent)
                if IsValid(owner) and owner:IsPlayer() then ply = owner end
            end
            if not ply:IsPlayer() or not ply:Alive() then return end

            -- bullets only
            if not (dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)) then return end
            if dmgInfo:GetDamage() < Num("hg_legshotfall_mindmg", 3) then return end

            if math.Rand(0, 100) > Num("hg_legshotfall_chance", 25) then return end

            timer.Simple(0, function()
                if not IsValid(ply) or not ply:Alive() then return end
                FallDown(ply, hitgroup)
            end)
        end)

    -- keep them pinned while the lock is active
    hook.Add("Should Fake Up", "ZC_LegShotFallLock", function(ply)
        if (ply.ZC_LegShotLockUntil or 0) > CurTime() then
            return false
        end
    end)

    -- clear the lock when they get up on their own
    hook.Add("Player Getup", "ZC_LegShotFallGetup", function(ply)
        ply.ZC_LegShotLockUntil = 0
    end)

    -- fresh life, fresh thoughts
    local function ResetLife(ply)
        ply.ZC_LegShotSaid = nil
        ply.ZC_LegShotSaidUp = nil
        ply.ZC_LegShotLastThought = nil
        ply.ZC_LegShotThoughtCD = 0
        ply.ZC_LegShotLockUntil = 0
        ply.ZC_LegShotCooldownUntil = 0
    end

    hook.Add("PlayerSpawn", "ZC_LegShotFallSpawn", ResetLife)
    hook.Add("Player Spawn", "ZC_LegShotFallSpawnZC", ResetLife)
    hook.Add("PlayerInitialSpawn", "ZC_LegShotFallInitial", ResetLife)
end
