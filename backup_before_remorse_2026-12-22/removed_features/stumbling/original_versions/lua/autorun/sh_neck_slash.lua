-- ============================================================================
-- NECK SLASH for ZCity — single self-contained file (server + client logic)
-- Put at:  garrysmod/addons/neckslash/lua/autorun/sh_neck_slash.lua
--
-- WHAT THIS MOD DOES
--   A melee neck slash (or bullet hit) has a 1-in-14 chance to sever the
--   carotid artery. When that happens:
--     * a violent burst of ZCity's own arterial blood droplets erupts from the
--       neck (floor blood uses ZCity's real decals)
--     * the victim hears ONE custom sound (male/female folders + a song only
--       they can hear; the song dies the moment they go unconscious)
--     * the victim's screen fills with textured blood creeping in from every
--       edge - hidden while unconscious and after death
--     * smaller cut: stay on your feet for a while, then collapse
--     * bigger cut: instant collapse, then guaranteed frantic pedalling legs,
--       simulated "A"/"D" key turning, reflex kicks,
--       finger clenching, occasional rolls
--     * bullets: instant violent fall, tensing, rolls around while legs kick
--     * random coughing/choking spam from ZCity is silenced for that victim
--     * voice chat is mute for them but they still hear everyone
--     * weapon drops only after collapsing (30% chance to never drop)
--     * drowning kills faster if the head goes under
--
-- TEST COMMANDS (server owner only):
--   neckslash_test [name|0..1|bullet] | neckslash_suicide | neckslash_reset
--   neckslash_axes
-- ============================================================================

if SERVER then
    AddCSLuaFile()
    util.AddNetworkString("ZC_NeckCloud")
    util.AddNetworkString("ZC_NeckSpurt")
    util.AddNetworkString("ZC_NeckState")
    util.AddNetworkString("ZC_NeckMusic")
    util.AddNetworkString("ZC_NeckMusicStop")
    util.AddNetworkString("ZC_NeckVoicePress")
    util.AddNetworkString("ZC_NeckRetryAnim")
    util.AddNetworkString("ZC_NeckTest")
    util.AddNetworkString("ZC_NeckVoice")
end

-- ===== tuning =====
local CFG = {
    ARTERY_CHANCE_CHARGED = 2,  -- the same for a charged slash: 1-in-2
    ARTERY_CHANCE     = 14,     -- melee neck slash: 1-in-14 severs the carotid
    NECK_HIT_DIST     = 16,         -- (unused: hits are checked with hg.IsNeckHit)
    CAL_LIGHT_DMG     = 26,         -- bullet damage at/below this = light (.22, 9mm...)
    CAL_HEAVY_DMG     = 45,         -- at/above this = heavy (7.62, .50AE, rifles...)
    HEAVY_POSTURE_DEATH = 0.45,     -- heavy neck shot: chance of a posturing death
    -- RAGDOLL stumble once the legs go (stumble controller, seconds). The
    -- STUMBLE_* values further down are the time spent standing before that.
    RSTUMBLE_SMALL_MIN = 3.0,
    RSTUMBLE_SMALL_MAX = 4.5,
    RSTUMBLE_NORMAL_MIN = 1.6,
    RSTUMBLE_NORMAL_MAX = 2.4,
    RSTUMBLE_LARGE_MIN = 0.9,
    RSTUMBLE_LARGE_MAX = 1.4,
    RSTUMBLE_LIGHTCAL_MIN = 2.2,
    RSTUMBLE_LIGHTCAL_MAX = 3.2,
    RSTUMBLE_MEDCAL_MIN = 1.0,
    RSTUMBLE_MEDCAL_MAX = 1.5,

    NECK_BONE         = "ValveBiped.Bip01_Neck1",
    BURST_BASE        = 16,     -- droplets at first cut (base severity)
    BURST_PER_SEV     = 38,     -- extra at max severity (x1.3 bullets)
    -- fractured: was 450, then 260 (which, with ZCity's own carotid bleed and
    -- oxygen drain also running, put people under in ~6 s). Those two are now
    -- skipped during a neck cut (sv_blood), and 150 gives a normal cut about
    -- 20-25 s of conscious suffering before PASS_OUT_BLOOD.
    DRAIN_PER_SEC     = 150,    -- bleed rate pressure at full pulse
    UNCON_DRAIN_MULT  = 0.3,
    DEATH_BLOOD       = 600,
    DEATH_AFTER_UNCON = 32,
    PASS_OUT_BLOOD    = 2400,

    PAIN_CAP          = 10,     -- writes into ZCity's org.avgpain
    PAIN_FALL         = 0.08,
    HOLD_SHOCK        = true,
    SHOCK_CEIL        = 28,
    BURST_TIME        = 1.0,

    DROP_MIN          = 0.3,    -- after collapse only
    DROP_MAX          = 1.6,
    KEEP_WEAPON_CHANCE = 0.3,
    LET_GO_MIN        = 0.35,   -- ragdoll holding a ledge/prop releases shortly after the cut
    LET_GO_MAX        = 0.9,

    STUMBLE_SMALL_MIN  = 1.0,
    STUMBLE_SMALL_MAX  = 10.0,
    STUMBLE_NORMAL_MIN = 0.3,
    STUMBLE_NORMAL_MAX = 5.0,
    INSTANT_NORMAL    = 0.25,
    LARGE_STAND_DELAY = 0,      -- (superseded by STUMBLE_LARGE_* for standing victims)
    -- anyone cut while standing staggers on their feet before the collapse
    STUMBLE_MIN_STANDING = 1.2, -- small/normal cuts never stagger shorter than this
    STUMBLE_LARGE_MIN  = 0.9,   -- large melee: a short, heavy stagger
    STUMBLE_LARGE_MAX  = 1.8,
    STUMBLE_BULLET_MIN = 0.7,   -- shot through the neck: a few steps, then down
    STUMBLE_BULLET_MAX = 1.4,

    -- small cuts: a short attempt to stay upright, then gravity takes over
    FALL_SMALL_TIME   = 2.8,
    SMALL_BALANCE_MIN = 0.9,    -- seconds the body can hold its feet
    SMALL_BALANCE_MAX = 1.7,
    SMALL_BALANCE_TILT = 50,    -- degrees of tilt before the balance fails
    SLOW_PEDAL_RATE   = 0.5,    -- small cuts: slow bicycle cycles per second
    SLOW_PEDAL_AMP    = 0.34,
    SLOW_PEDAL_BURST_MIN = 1.2,
    SLOW_PEDAL_BURST_MAX = 2.0,
    SLOW_PEDAL_PAUSE_MIN = 1.5, -- rest between slow leg strokes
    SLOW_PEDAL_PAUSE_MAX = 7.5,
    PANIC_STAND_SPEED = 55,     -- forced stumble while still on their feet (not a slide)
    PANIC_GESTURE_MIN = 0.7,
    PANIC_GESTURE_MAX = 1.4,

    GROUND_DIST      = 90,
    AIR_ENTER        = 64,      -- (a standing body is held ~40 up, so this must be higher)
    AIR_EXIT         = 36,
    AIR_KICK_RATE    = 2.6,
    BUCK_SPEED       = 95,
    BUCK_RATE        = 2.0,
    CATCH_DIST       = 30,

    PEDAL_SMALL_MAX  = 0.3,     -- at or below: never pedals
    PEDAL_MID_MAX    = 0.6,     -- up to this: ...
    -- Floor leg motion toned down: the old rates (3.6 cycles/s, chasing at
    -- up to 700 u/s) read as cartoon bicycle pedalling rather than a dying
    -- body kicking. Slower, weaker and less often.
    PEDAL_MID        = 0.20,    -- ...20% chance
    PEDAL_BIG        = 0.40,    -- above: 40% chance
    PEDAL_BULLET     = 0.45,    -- bullet: 45%
    PEDAL_LARGE_MIN  = 0.7,     -- at/above: cycling (large cuts)
    PEDAL_RATE       = 1.3,
    PEDAL_GAIN       = 7,
    PEDAL_MAX        = 240,
    BICYCLE_RATE     = 1.7,     -- LARGE cuts: cycles per second
    BICYCLE_GAIN     = 9,       -- ...and how hard the legs chase their target
    BICYCLE_MAX      = 330,
    PEDAL_DOWN_CHANCE = 0.35,   -- large cuts: sometimes the legs pump down toward the floor
    LEG_L1           = 18,
    LEG_L2           = 18,
    LEG_EXTEND       = 10,
    LEG_TUCK         = 130,
    KNEE_BEND        = 140,
    FLIP_FWD         = "auto",

    PRESS_FORCE      = 75,       -- simulated A/D key nudging
    PRESS_TORQUE     = 9,
    KICK_DECAY_TIME  = 14,      -- seconds until the leg fight is nearly spent
    WIGGLE_TIME      = 2.5,     -- tiny wiggle after knock-out
    WIGGLE_FORCE     = 0.25,
    TURN_KICK_RATE   = 55,      -- deg/s body turn = reflex leg kick
    TURN_KICK_TIME   = 0.9,
    TURN_KICK_CD     = 0.6,

    SWIM_ARM_R       = 30,
    SWIM_ARM_RATE    = 1,
    SWIM_HAND_FREE   = 1.5,

    REACH_DELAY_MIN  = 0.8, REACH_DELAY_MAX = 2.0,
    REACH_TIME_MIN   = 2.5, REACH_TIME_MAX = 4.5,
    REACH_DIST       = 34,
    HELP_DIST        = 1200, HELP_REACH_CHANCE = 1.0,

    FINGER_CURL      = { R = Angle(0, -72, 0), L = Angle(0, -72, 0) }, -- fingers
    THUMB_CURL       = { R = Angle(-38, 35, 0), L = Angle(-38, 35, 0) }, -- thumbs need their own turn
    THUMB_SCALE      = 0.62,

    TORSO_MASS_KICK  = 6,
    MAX_UP_SPEED     = 70,
    HALT_TIME        = 1.0,
    RELEASE_TIME     = 2.0,
    ROLL_FORCE       = 70,
    CURL_START       = 0.55,
    CURL_GAIN        = 8,
    CURL_MAX         = 220,

    LOCK_GET_UP      = true,
    DEBUG_WEAPON     = false,
    HIT_WINDOW       = 1.5,
    AUTO_TRIGGER     = true,
    TICK             = 0.03,

    DISABLE_VOICE    = true,    -- victim can't TALK, still hears everyone
    VOMIT_ON_VOICE   = true,
    VOMIT_COOLDOWN   = 6,       -- seconds between voice-press vomits

    -- pocket knife artery cut: more time on their feet before the collapse
    POCKET_ARTERY_MIN = 9,
    POCKET_ARTERY_MAX = 15,
    POCKET_ARTERY_DRAIN = 0.35, -- bleeding is slowed while they are still running

    SUPPRESS_SOUND_PATHS = {
        "zcitysnd/real_sonar",      -- cough / wheeze spam
        "snds_jack_hmcd_breathing", -- laboured breathing
        "vomit/",
    },

    DROWN_TIME       = 7,
    WATER_CLOUD_EVERY = 0.5,

    MUSIC_FOLDER     = "neckslash/victimmusic",
    MUSIC_FILE       = "neckslash/entering_zero_g.mp3", -- fallback if folder empty
    MUSIC_VOLUME     = 0.8,
    MUSIC_DELAY      = 0.6,
    MUSIC_FADE_IN    = 7,
    MUSIC_FADE_OUT   = 7,

    OVERLAY            = true,
    OVERLAY_RAMP_SMALL = 26,
    OVERLAY_RAMP_LARGE = 7,
    OVERLAY_BLOOD_SPEED = 0.55,

    THOUGHT_MIN     = 3.5,
    THOUGHT_MAX     = 6.0,

    -- exact zcity melee classes (category lists win over the stat estimate)
    SMALL_CLASSES = { "weapon_pocketknife", "weapon_hammer", "weapon_hg_bottlebroken" },
    NORMAL_CLASSES = { "weapon_buck200knife", "weapon_sogknife", "weapon_hg_glassshard",
        "weapon_hg_glassshard_taped", "weapon_melee" },
    LARGE_CLASSES = { "weapon_crowbar", "weapon_hg_crowbar", "weapon_hg_crowbar_gordon", "weapon_tomahawk", "weapon_hg_machete",
        "weapon_hg_axe", "weapon_hatchet" },
}

-- Front of the throat. The neck bone's origin sits at the back of the neck
-- (next to the spine), so the carotid spray used to come out of the nape.
-- The face direction is taken from the eyes attachment (falls back to the
-- entity facing), flattened against the neck axis.
-- returns: position on the throat, outward (forward) direction
local function NeckFront(ent)
    if not IsValid(ent) then return nil end
    local nb = ent:LookupBone(CFG.NECK_BONE)
    local neck = nb and ent:GetBonePosition(nb)
    if not neck then return nil end

    local hb = ent:LookupBone("ValveBiped.Bip01_Head1")
    local head = hb and ent:GetBonePosition(hb)
    local axis = (head and head:DistToSqr(neck) > 0.25) and (head - neck):GetNormalized() or Vector(0, 0, 1)

    local face
    local att = ent.LookupAttachment and ent:LookupAttachment("eyes")
    if att and att > 0 then
        local a = ent:GetAttachment(att)
        if a and a.Pos then face = a.Pos - neck end
    end
    if not face then face = ent:GetForward() end
    face = face - axis * face:Dot(axis)
    if face:LengthSqr() < 0.01 then face = ent:GetForward() end
    face:Normalize()

    return neck + face * 3.5 + axis * 1.5, face
end

-- how to add your own sounds -----------------------------------------------
--   addons/neckslash/sound/neckslash/male/       <-- .wav/.mp3 male slash sounds
--   addons/neckslash/sound/neckslash/female/     <-- .wav/.mp3 female slash sounds
--   addons/neckslash/sound/neckslash/victimmusic/ <-- dying songs (victim only)
-- Auto-scanned at load, auto-added to downloads, one random file picked. If a
-- male/female folder is empty it falls back to FALLBACK below.
-- NOTE: repeated coughs/wheeze and breathing are silenced for the victim while
-- the effect is on, so ONLY your own files are heard. Keep them short (<1.5s).
local FALLBACK_SOUNDS = {
    male = {
        "zcitysnd/real_sonar/male_cough1.mp3",
        "ambient/voices/cough1.wav",
        "player/pl_pain5.wav",
        "physics/flesh/flesh_impact_hard1.wav",
    },
    female = {
        "zcitysnd/real_sonar/female_cough1.mp3",
        "ambient/voices/cough2.wav",
        "player/pl_pain6.wav",
        "physics/flesh/flesh_impact_hard1.wav",
    },
}

-- Explicit backups in case file.Find() misses the addon folder on a server.
local KNOWN_SLASH_FILES = {
    male = {
        "neckslash/male/guy throat.mp3",
        "neckslash/male/male 1  for mod.mp3",
        "neckslash/male/male 2 for mod.mp3",
        "neckslash/male/peak.mp3",
        "neckslash/male/universal for mod 1.mp3",
        "neckslash/male/yeah.mp3",
    },
    female = {
        "neckslash/female/choki.mp3",
        "neckslash/female/female 1 for mod.mp3",
        "neckslash/female/female 2  for mod.mp3",
        "neckslash/female/female 3.mp3",
        "neckslash/female/universal for mod 1.mp3",
        "neckslash/female/yeah.mp3",
    },
}
local DEATH_SOUND = "physics/flesh/flesh_impact_hard3.wav"

local function Smooth(x)
    x = math.Clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

-- Did a hit land on the actual neck (between the collar and the jaw)?
-- Neck1 sits at the base of the neck; the throat runs from there up to the
-- Head1 bone. Upper-chest and face hits are rejected, which is what stops a
-- torso stab from opening the carotid. Shared, used by the organism code too.
hg = hg or {}
function hg.IsNeckHit(ent, pos)
    if not IsValid(ent) or not isvector(pos) or pos:IsZero() then return false end
    local nb = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Neck1")
    if not nb then return false end
    local base = ent:GetBonePosition(nb)
    if not base then return false end
    local hb = ent:LookupBone("ValveBiped.Bip01_Head1")
    local head = hb and ent:GetBonePosition(hb)
    if not head or head:DistToSqr(base) < 1 then
        local m = ent:GetBoneMatrix(nb)
        if not m then return false end
        head = base + m:GetAngles():Forward() * 5
    end
    local axis = head - base
    local len = axis:Length()
    axis:Normalize()
    local rel = pos - base
    local along = rel:Dot(axis)
    if along < -1.0 or along > len + 1.0 then return false end
    return (rel - axis * along):LengthSqr() <= 6 * 6
end

-- A non-bullet hit that lands on the neck (a cut, stab or blow) must not be
-- counted as a brain/skull hit just because the head hitbox reaches down
-- over the throat. That brain damage also drained consciousness and dropped
-- the victim unconscious at once. Used by sv_organs (brain) / sv_bone (skull).
function hg.IsNeckSlashHit(org, dmgInfo, hit)
    if not org or not dmgInfo then return false end
    if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST) then return false end
    local owner = org.owner
    if not IsValid(owner) then return false end
    local body = (hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner)) or owner
    if not IsValid(body) then return false end
    return (isvector(hit) and hg.IsNeckHit(body, hit))
        or hg.IsNeckHit(body, dmgInfo:GetDamagePosition()) or false
end

-- New helpers live in one table: the main chunk is close to Lua's 200-local cap.
local NX = {}

-- Shared (server + client prediction): a standing victim moves under their
-- own control, scaled down by ZC_NeckSpeedMul as the legs go.
function NX.ScaleStandingMove(ply, cmd)
    local mul = math.Clamp(ply:GetNWFloat("ZC_NeckSpeedMul", 1), 0.2, 1)
    cmd:SetForwardMove(cmd:GetForwardMove() * mul * 0.7)
    cmd:SetSideMove(cmd:GetSideMove() * mul * 0.7)
    cmd:RemoveKey(IN_SPEED)
    cmd:RemoveKey(IN_JUMP)
end

-- Console/debug output belongs to the person who owns the server, not to
-- every admin or player who happens to be connected. On a listen server the
-- host is the owner; on a dedicated server a superadmin is the closest thing
-- GMod exposes to one. A nil player is the dedicated server console itself.
local function IsServerOwner(ply)
    if not IsValid(ply) then return false end
    if game.SinglePlayer() then return true end
    if ply.IsListenServerHost then
        local ok, host = pcall(ply.IsListenServerHost, ply)
        if ok and host then return true end
    end
    if IsListenServerHost then
        local ok, host = pcall(IsListenServerHost)
        if ok and host == ply then return true end
    end
    if ply.IsSuperAdmin and ply:IsSuperAdmin() then return true end
    if ply.IsAdmin and ply:IsAdmin() then return true end
    return false
end

local function IsLocalOwner()
    local lp = LocalPlayer and LocalPlayer() or nil
    if not IsValid(lp) then return false end
    if game.SinglePlayer() then return true end
    if IsListenServerHost then
        local ok, host = pcall(IsListenServerHost)
        if ok and host == lp then return true end
    end
    return (lp.IsSuperAdmin and lp:IsSuperAdmin())
        or (lp.IsAdmin and lp:IsAdmin()) or false
end

local function DebugPrint(ply, ...)
    if not CFG.DEBUG_WEAPON then return end
    if IsValid(ply) and not IsServerOwner(ply) then return end
    print(...)
end

-- ============================================================
-- CLIENT
-- ============================================================
if CLIENT then

    -- ---------- in-water red bloom (falls back small, neck cut handled by
    -- ZCity's own arterial droplet chain instead of a custom cloud) ----------
    local waterMat = Material("effects/blood_core")
    local function SpawnWaterCloud(pos, size)
        local em = ParticleEmitter(pos, false)
        if not em then return end
        for i = 1, math.Clamp(size, 6, 60) do
            local p = em:Add(waterMat, pos + VectorRand() * 2)
            if p then
                p:SetVelocity(VectorRand(-12, 12) + Vector(0, 0, math.Rand(15, 45)))
                p:SetDieTime(math.Rand(2.5, 5))
                p:SetStartAlpha(150) p:SetEndAlpha(0)
                p:SetStartSize(math.Rand(2, 5)) p:SetEndSize(math.Rand(20, 46))
                p:SetRoll(math.Rand(0, 360)) p:SetRollDelta(math.Rand(-2, 2))
                p:SetColor(130, 0, 0)
                p:SetGravity(Vector(0, 0, 6)) p:SetAirResistance(160) p:SetCollide(false)
            end
        end
        em:Finish()
    end

    -- a very small, fine mist of blood the moment the carotid opens. Soft
    -- puffs that drift with the spray, swell a little and thin out into the
    -- air instead of popping out of existence.
    local mistMats = {}
    for i = 1, 4 do
        local m = Material("particle/smokesprites_000" .. i)
        if m and not m:IsError() then mistMats[#mistMats + 1] = m end
    end
    if #mistMats == 0 then mistMats[1] = Material("effects/blood_core") end
    -- The mist belongs to the limb it came from. Every cloud tracks one point on
    -- the head / neck bone (player, fake ragdoll, death ragdoll), and that point
    -- is followed with a lag, so the mist trails the limb instead of being glued
    -- to it. After MIST_HOLD seconds the whole cloud lets go at once and stays
    -- where it is: only from then on may it thin out and drift with the wind.
    -- The tracking runs from the particles' own think, once per frame per cloud:
    -- no hook, no list, nothing left over when the last particle is gone.
    local MIST_BREAK_DIST = 96 -- a bigger jump than this is a teleport, not motion
    NX.MIST_HOLD = 0.5         -- seconds the mist stays with the limb
    NX.MIST_COAST = 60         -- fastest it may still be gliding when it lets go

    -- How a cloud looks depends on what made it (hg.BloodMist picks one):
    -- r = red range, keep = how much of the colour is left at the end, rust =
    -- turns brownish, the rest are multipliers
    NX.MIST_STYLES = {
        [0] = { r = { 115, 145 }, keep = 0.60, rust = 4, alpha = 0.75, size = 0.80, life = 0.75, speed = 1.1, wind = 1.25, drops = 0.7 }, -- a light cut
        [1] = { r = { 200, 240 }, keep = 0.82, rust = 0, alpha = 1.25, size = 1.05, life = 1.10, speed = 1.1, wind = 1.00, drops = 1.5 }, -- slit neck: vibrant red
        [2] = { r = { 90, 118 },  keep = 0.50, rust = 5, alpha = 1.30, size = 1.25, life = 1.20, speed = 0.9, wind = 0.75, drops = 1.6 }, -- a heavy blow
        [3] = { r = { 150, 185 }, keep = 0.65, rust = 2, alpha = 0.80, size = 1.15, life = 0.75, speed = 2.1, wind = 1.30, drops = 1.9 }, -- a bullet: fast and fine
        [4] = { r = { 72, 98 },   keep = 0.45, rust = 5, alpha = 1.55, size = 1.45, life = 1.40, speed = 0.8, wind = 0.55, drops = 2.3 }, -- a crushed head
    }

    -- let go of the limb for good, keeping a little of its motion for a moment
    function NX.MistRelease(c, now)
        c.free, c.freeAt, c.owner, c.body = true, now, nil, nil
        local speed = c.vel:Length()
        if speed > NX.MIST_COAST then c.vel = c.vel * (NX.MIST_COAST / speed) end
    end

    -- the body that shows this owner's limb right now, nil while there is none
    function NX.MistBody(owner)
        if not IsValid(owner) then return nil end
        if not owner:IsPlayer() then return owner end
        if not owner:Alive() then
            local rag = owner:GetNWEntity("RagdollDeath")
            if not IsValid(rag) then rag = owner:GetNWEntity("FakeRagdoll") end
            return IsValid(rag) and rag or nil
        end
        local rag = owner:GetNWEntity("FakeRagdoll")
        return IsValid(rag) and rag or owner
    end

    -- world position / angle of the bone, nil when the body is not set up here
    function NX.MistBone(body, boneName)
        if not IsValid(body) or body:IsDormant() then return nil end
        local b = body:LookupBone(boneName)
        if not b then return nil end
        local m = body:GetBoneMatrix(b)
        local pos, ang
        if m then pos, ang = m:GetTranslation(), m:GetAngles() else pos, ang = body:GetBonePosition(b) end
        if not pos or pos:IsEqualTol(body:GetPos(), 0.01) then return nil end
        return pos, ang
    end

    -- c.smooth is the lagging copy of the tracked point; particles move by how
    -- much it moved since they last looked
    function NX.MistTrack(c)
        local now = CurTime()
        local dt = math.min(now - c.last, 0.1)
        if dt <= 0 then return end
        c.last = now
        if c.free then return end
        if now >= c.release then NX.MistRelease(c, now) return end
        if not c.owner then return end

        -- a corpse stays the anchor after its owner respawns; a body that is
        -- gone (got up, turned into the death ragdoll) is looked up again
        if not IsValid(c.body) or c.body:IsPlayer() then c.body = NX.MistBody(c.owner) end
        local pos, ang = NX.MistBone(c.body, c.bone)
        if pos then
            local at = LocalToWorld(c.lpos, angle_zero, pos, ang)
            if at:DistToSqr(c.anchor) > MIST_BREAK_DIST * MIST_BREAK_DIST then
                NX.MistRelease(c, now)
                return
            end
            c.anchor = at
        elseif not IsValid(c.owner) and not IsValid(c.body) then
            NX.MistRelease(c, now)
            return
        end
        local move = (c.anchor - c.smooth) * (1 - math.exp(-14 * dt))
        c.smooth = c.smooth + move
        c.vel = move / dt
    end

    -- Four layers: fine droplets that streak out and fall, a quick dense burst
    -- along the spray, a body that swells, and a faint haze that lingers. Each
    -- puff runs its own curve: it blooms in, holds while the cloud is attached,
    -- then spreads, gets torn apart by the air and thins out smoothly, instead
    -- of the engine's straight-line alpha fade.
    local function MistThink(p, d)
        local age = p:GetLifeTime()
        local life = age / math.max(p:GetDieTime(), 0.01)
        if life >= 1 then return end

        local c, now = d.cloud, CurTime()
        NX.MistTrack(c)
        local dt = math.min(now - d.last, 0.1)
        d.last = now
        local step
        if c.free then
            -- on its own: a breath of leftover motion, then the wind picks it up
            local since = now - c.freeAt
            local wind = Smooth(since / 1.3)
            local gust = 1 + 0.3 * math.sin(now * 1.7 + c.phase)
            step = c.vel * (math.exp(-8 * since) * dt)
                + c.wind * (wind * d.windMul * gust * dt)
                -- each puff wanders its own way, so the cloud tears into wisps
                + d.out * (wind * dt)
                + c.side * (math.sin(now * 2.2 + d.phase) * 6 * wind * dt)
            step.z = step.z + math.sin(now * 1.6 + d.phase * 2) * 2.5 * wind * dt
        else
            step = c.smooth - d.seen
        end
        d.seen = c.smooth
        p:SetPos(p:GetPos() + step)

        -- size: fast swell early, slow spread later (ease-out cubic)
        local s = 1 - (1 - life) ^ 3
        local sz = d.s0 + (d.s1 - d.s0) * s
        p:SetStartSize(sz)
        p:SetEndSize(sz)
        -- alpha: blooms in over a few frames, holds, then eases out
        local f = Smooth((life - d.hold) / (1 - d.hold))
        local a = d.a * (1 - f) * math.min(age / 0.06, 1)
        p:SetStartAlpha(a)
        p:SetEndAlpha(a)
        -- thins from blood red towards a dark rust as it spreads
        local st = c.style
        local k = 1 - (1 - st.keep) * f
        p:SetColor(d.r * k, d.g * k + st.rust * f, d.b * k + st.rust * 0.75 * f)
        p:SetNextThink(now)
    end

    local function MistParticle(em, cloud, pos, vel, die, alpha, s0, s1, hold, grav, drag, rollDelta, bright)
        local p = em:Add(mistMats[math.random(#mistMats)], pos)
        if not p then return end
        -- fresh and dense is brighter, the thin outer haze darker
        local st = cloud.style
        local r = math.min(math.random(st.r[1], st.r[2]) * (bright or 1), 255)
        vel, die, alpha, s1 = vel * st.speed, die * st.life, math.min(alpha * st.alpha, 255), s1 * st.size
        -- (never starts to fade before the cloud has let go of the limb)
        local d = { a = alpha, s0 = s0, s1 = s1, hold = math.min(math.max(hold, NX.MIST_HOLD / die), 0.9),
            r = r, g = math.random(0, 6), b = math.random(0, 6),
            cloud = cloud, seen = cloud.smooth, last = CurTime(),
            windMul = math.Rand(0.55, 1.35), phase = math.Rand(0, 6.28),
            out = VectorRand():GetNormalized() * math.Rand(1.5, 5) }
        p:SetVelocity(vel)
        p:SetDieTime(die)
        p:SetStartAlpha(0) p:SetEndAlpha(0)
        p:SetStartSize(s0) p:SetEndSize(s0)
        p:SetRoll(math.Rand(0, 360))
        p:SetRollDelta(rollDelta)
        p:SetColor(r, 0, 0)
        p:SetGravity(grav)
        p:SetAirResistance(drag)
        p:SetLighting(true)
        p:SetCollide(false)
        p:SetThinkFunction(function(pp) MistThink(pp, d) end)
        p:SetNextThink(CurTime())
    end

    -- one breeze per cloud, picked so it does not blow straight into a wall
    function NX.MistWind(pos)
        local dir
        for _ = 1, 4 do
            local yaw = math.Rand(0, 6.28)
            dir = Vector(math.cos(yaw), math.sin(yaw), 0)
            if not util.TraceLine({ start = pos, endpos = pos + dir * 60, mask = MASK_SOLID_BRUSHONLY }).Hit then break end
        end
        return dir * math.Rand(20, 32) + Vector(0, 0, math.Rand(3, 8)), Vector(-dir.y, dir.x, 0)
    end

    -- scale: optional, overrides the overall size of the cloud
    -- kind: optional, one of NX.MIST_STYLES
    local function SpawnNeckMist(pos, dir, size, owner, boneName, scale, kind)
        local em = ParticleEmitter(pos, false)
        if not em then return end
        em:SetNearClip(8, 32) -- thins out right in front of the camera
        dir = (isvector(dir) and dir:LengthSqr() > 0.01) and dir:GetNormalized() or Vector(0, 0, 1)
        local n = math.Clamp(math.floor(size), 3, 18)
        -- the small clouds are smaller, not just thinner
        local sc = scale or math.Clamp(size / 10, 0.45, 1)

        local wind, side = NX.MistWind(pos)
        local style = NX.MIST_STYLES[kind or 0] or NX.MIST_STYLES[0]
        local cloud = { style = style, wind = wind * math.max(sc, 0.5) * style.wind, side = side, anchor = pos, smooth = pos, last = CurTime(),
            release = CurTime() + NX.MIST_HOLD, vel = Vector(0, 0, 0), phase = math.Rand(0, 6.28) }
        local body = NX.MistBody(owner)
        local bpos, bang = NX.MistBone(body, boneName)
        if bpos and bpos:DistToSqr(pos) < MIST_BREAK_DIST * MIST_BREAK_DIST then
            cloud.owner, cloud.body, cloud.bone = owner, body, boneName
            cloud.lpos = WorldToLocal(pos, angle_zero, bpos, bang)
        end

        -- droplets: a few fine specks that streak out of the cloud and fall
        if NX.mistDrop == nil then
            local m = Material("effects/blood_drop")
            NX.mistDrop = m and not m:IsError() and m or false
        end
        if NX.mistDrop then
            for _ = 1, math.ceil(n * 0.6 * style.drops) do
                local p = em:Add(NX.mistDrop, pos + VectorRand() * 0.5)
                if p then
                    p:SetVelocity((dir * math.Rand(40, 120) + VectorRand() * 28) * math.max(sc, 0.5) * style.speed)
                    p:SetDieTime(math.Rand(0.35, 0.7))
                    p:SetStartAlpha(210) p:SetEndAlpha(0)
                    local sz = math.Rand(0.25, 0.6) * math.max(sc, 0.6)
                    p:SetStartSize(sz) p:SetEndSize(sz * 0.5)
                    p:SetStartLength(sz * math.Rand(3, 6)) p:SetEndLength(sz)
                    p:SetColor(math.random(style.r[1], style.r[2]) * 0.92, 0, 0)
                    p:SetGravity(Vector(0, 0, -320)) p:SetAirResistance(60)
                    p:SetLighting(true) p:SetCollide(false)
                end
            end
        end
        -- burst: dense, small, shot along the spray and braked hard by the air.
        -- The puffs leave at different speeds, so it reads as a cone, not a ball
        for i = 1, n do
            local far = i / n
            MistParticle(em, cloud, pos + (dir * far * 2 + VectorRand() * 0.6) * sc,
                (dir * (14 + 46 * far) + VectorRand() * (4 + 8 * far)) * sc,
                math.Rand(0.9, 1.35), math.random(100, 140) * (1 - 0.3 * far),
                math.Rand(0.7, 1.6) * sc, math.Rand(4, 8) * sc, 0.4,
                Vector(0, 0, -10), 140, math.Rand(-1.2, 1.2), 1.12)
        end
        -- body: follows the spray more slowly and swells
        for _ = 1, math.ceil(n * 0.8) do
            MistParticle(em, cloud, pos + (dir * math.Rand(1, 5) + VectorRand() * 1.6) * sc,
                (dir * math.Rand(8, 22) + VectorRand() * 5 + Vector(0, 0, math.Rand(0, 3))) * sc,
                math.Rand(2.2, 3.6), math.random(45, 72),
                math.Rand(2, 3.5) * sc, math.Rand(9, 18) * sc, 0.25,
                Vector(0, 0, -3), 70, math.Rand(-0.5, 0.5))
        end
        -- haze: very faint, large, rises a little and lingers before it's gone
        for _ = 1, math.max(sc < 1 and 1 or 2, math.ceil(n / 3)) do
            MistParticle(em, cloud, pos + (dir * math.Rand(3, 7) + VectorRand() * 2) * sc,
                (dir * math.Rand(3, 8) + Vector(0, 0, math.Rand(2, 5))) * sc,
                math.Rand(3.5, 5.0), math.random(20, 32),
                math.Rand(5, 8) * sc, math.Rand(22, 32) * sc, 0.2,
                Vector(0, 0, 1.5), 40, math.Rand(-0.25, 0.25), 0.85)
        end
        em:Finish()
    end
    -- also used for the small cloud at the mouth (client/cl_teeth_bloodcloud.lua)
    ZC_SpawnBloodMist = SpawnNeckMist

    -- sent by hg.BloodMist (server part of this file)
    net.Receive("ZC_NeckCloud", function()
        local owner = net.ReadEntity()
        local neck = net.ReadBool()
        local pos = net.ReadVector()
        local dir = net.ReadNormal()
        local size = net.ReadUInt(5)
        local water = net.ReadBool()
        local kind = net.ReadUInt(3)
        if water then SpawnWaterCloud(pos, size) return end
        local bone = neck and CFG.NECK_BONE or "ValveBiped.Bip01_Head1"
        if not neck then
            -- a hit on the body: the cloud stays with the chest, not the head
            local head = NX.MistBone(NX.MistBody(owner), bone)
            if head and head:DistToSqr(pos) > 14 * 14 then bone = "ValveBiped.Bip01_Spine2" end
        end
        SpawnNeckMist(pos, dir, size, owner, bone, nil, kind)
    end)
    -- blood on your own screen while your own neck is pumping: the hands are
    -- right there at the throat, so every hard beat throws some at the face
    local nextSelfSplat = 0
    local function SelfSplat(sev)
        if not (hg and hg.ScreenBlood) then return end
        local now = CurTime()
        if now < nextSelfSplat then return end
        nextSelfSplat = now + math.Rand(1.1, 2.0)
        hg.ScreenBlood(sev)
    end

    -- arterial spurts from a slit neck: the server sends one batch per tick
    net.Receive("ZC_NeckSpurt", function()
        local ent = net.ReadEntity()
        local boneName = net.ReadString()
        local pos = net.ReadVector()
        local n = net.ReadUInt(6)
        local vels = {}
        for i = 1, n do vels[i] = net.ReadVector() end
        if not hg or not hg.addBloodPart then return end

        -- follow the body on this client when we can see it
        if IsValid(ent) then
            local bp = NeckFront(ent)
            if bp and bp:DistToSqr(pos) < 64 * 64 then pos = bp end
        end
        local owner = IsValid(ent) and ent or nil

        -- the victim's own screen catches some of the spray
        local lp = LocalPlayer()
        if IsValid(ent) and IsValid(lp) and lp:Alive()
            and (ent == lp or (hg.RagdollOwner and hg.RagdollOwner(ent) == lp)) then
            SelfSplat(math.Clamp(0.1 + n / 60, 0.12, 0.35))
        end

        if bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER then
            SpawnWaterCloud(pos, n * 2)
            return
        end
        for i = 1, n do
            local size = math.Rand(1, 2.2)
            hg.addBloodPart(pos + VectorRand() * 0.6, vels[i], nil, size, size, true, nil, owner)
        end
    end)

    -- ---------- bleeding screen overlay ----------
    -- Layered textured splats grow out of every border (deterministic per
    -- sector+index). Nothing drawn while the victim is out cold or dead, and
    -- hard wiped on respawn. The full-screen red wash was removed entirely.
    local overlayCvar = CreateClientConVar("neckslash_overlay", "1", true, false,
        "draw the bleeding screen overlay (0 = completely off)")
    local ov = { active = false, start = 0, blood = 1, bpm = 70, out = false, sev = 0.5,
        cover = 0, flashAt = 0, lastMsg = 0, wasAlive = true }

    -- hard wipe: after this NOTHING of the overlay is drawn until a fresh slash
    local function WipeOverlay()
        ov.active, ov.out, ov.cover = false, false, 0
        ov.lastMsg = 0
    end

    net.Receive("ZC_NeckState", function()
        local active = net.ReadBool()
        local blood = net.ReadUInt(8) / 255
        local bpm = math.max(net.ReadUInt(10), 30)
        local outNow = net.ReadBool()
        local sev = net.ReadUInt(8) / 255

        -- the server says the effect is over (death, respawn, reset): wipe it NOW.
        -- EXCEPTION: a "clear" while the victim is still alive is a ZCity
        -- ragdoll/transition hiccup. Ignoring it for a moment means a
        -- re-trigger cannot restart the blood screen from zero; real ends are
        -- death/respawn (their hooks wipe) or the 0.9 s silence wipe below.
        if not active then
            local lp = LocalPlayer()
            if ov.active and not ov.out and IsValid(lp) and lp:Alive()
                and CurTime() - (ov.lastMsg or 0) < 1.0 then
                return
            end
            WipeOverlay()
            return
        end

        ov.blood, ov.bpm, ov.out, ov.sev = blood, bpm, outNow, sev
        ov.lastMsg = CurTime()
        if not ov.active then
            ov.start = CurTime()
            ov.flashAt = CurTime()
        end
        local ply = LocalPlayer()
        ov.active = IsValid(ply) and ply:Alive()
        if not ov.active or ov.out then ov.cover = 0 end
    end)

    -- ---------- voice bind / Q radial while down ----------
    local function NeckDown()
        local lp = LocalPlayer()
        return IsValid(lp) and lp:GetNWBool("ZC_NeckDown", false)
    end

    -- Voice chat is the ONLY thing that makes a slit-throat victim vomit
    -- blood: pressing the voice key (whatever it is bound to) or the engine
    -- starting to transmit. Menus (spawn, context, Q radial, F-keys) all keep
    -- working - only the voice bind is taken away.
    local function NeckVictim()
        local lp = LocalPlayer()
        return IsValid(lp) and lp:Alive()
            and (lp:GetNWBool("ZC_NeckActive", false) or NeckDown() or (ov and ov.active))
    end
    local nextVoicePress = 0
    local function SendVoicePress()
        local now = CurTime()
        if now < nextVoicePress then return end
        nextVoicePress = now + 0.5
        net.Start("ZC_NeckVoicePress")
        net.SendToServer()
    end

    hook.Add("PlayerBindPress", "ZC_NeckBindBlock", function(ply, bind, pressed)
        if not IsValid(ply) or ply ~= LocalPlayer() then return end
        if not pressed or not isstring(bind) then return end
        if string.find(string.lower(bind), "voicerecord", 1, true) and NeckVictim() then
            SendVoicePress()
            return true -- they vomit instead of talking
        end
    end)

    -- push-to-talk set up some other way (or open mic) still reaches the
    -- engine: catch the transmission itself and cut it
    hook.Add("PlayerStartVoice", "ZC_NeckVoiceStart", function(ply)
        if ply ~= LocalPlayer() or not NeckVictim() then return end
        SendVoicePress()
        RunConsoleCommand("-voicerecord")
    end)

    -- mirror of the server's standing-move scaling, so prediction agrees
    hook.Add("StartCommand", "ZC_NeckStandMoveCL", function(ply, cmd)
        if ply ~= LocalPlayer() or not ply:Alive() then return end
        if not ply:GetNWBool("ZC_NeckStagger", false) then return end
        if ply:GetNWBool("ZC_NeckDown", false) then return end
        NX.ScaleStandingMove(ply, cmd)
    end)

    local voiceWasDown = false
    hook.Add("Think", "ZC_NeckVoiceCut", function()
        local down = NeckVictim()
        if down and not voiceWasDown then
            -- kill voice that was already transmitting when the throat opened
            RunConsoleCommand("-voicerecord")
        end
        voiceWasDown = down
    end)

    -- Breathing, wheezing and coughing are emitted client-side by the
    -- organism code; a slit throat is silent apart from its own sounds.
    local CL_SUPPRESS = { "snds_jack_hmcd_breathing", "zcitysnd/real_sonar", "breathing/", "vomit/" }
    hook.Add("EntityEmitSound", "ZC_NeckClientMute", function(data)
        local ent = data.Entity
        if not IsValid(ent) or not isstring(data.SoundName) then return end
        local owner = ent:IsPlayer() and ent or (ent:IsRagdoll() and hg.RagdollOwner and hg.RagdollOwner(ent)) or nil
        if not (IsValid(owner) and owner:IsPlayer() and owner:GetNWBool("ZC_NeckActive", false)) then return end
        local name = string.lower(data.SoundName)
        if string.find(name, "neckslash/", 1, true) then return end
        for _, part in ipairs(CL_SUPPRESS) do
            if string.find(name, part, 1, true) then return false end
        end
    end)

    -- the server re-arms a failed throat cut; play the weapon's own pose again
    net.Receive("ZC_NeckRetryAnim", function()
        local lp = LocalPlayer()
        if not IsValid(lp) then return end
        lp.suiciding = true
        timer.Simple(0.7, function()
            if IsValid(lp) then lp.suiciding = false end
        end)
    end)

    local splats = {}
    local function GetSplats()
        if #splats > 0 then return splats end
        for _, n in ipairs({ "effects/blood_core", "effects/blood" }) do
            local m = Material(n)
            if m and not m:IsError() then table.insert(splats, m) end
        end
        if #splats == 0 then splats = { Material("effects/blood_core") } end
        return splats
    end

    local function Hash(n)
        n = (n * 73856093) % 2147483647
        return (n % 100000) / 100000
    end

    hook.Add("PlayerSpawn", "ZC_NeckOverlayWipe", function(ply)
        if ply == LocalPlayer() then
            ov.active, ov.out, ov.cover = false, false, 0
        end
    end)

    -- also wipe at the MOMENT of death so nothing lingers through the death screen
    hook.Add("PlayerDeath", "ZC_NeckOverlayWipe2", function(ply)
        if ply == LocalPlayer() then
            ov.active, ov.out, ov.cover = false, false, 0
        end
    end)
    hook.Add("PlayerInitialSpawn", "ZC_NeckOverlayWipe3", function(ply)
        if ply == LocalPlayer() then
            ov.active, ov.out, ov.cover = false, false, 0
        end
    end)

    -- lists every hook that could be drawing a screen overlay - run this if
    -- blood is STILL on screen after a full restart: paste me the output
    concommand.Add("neck_overlay_debug", function()
        if not IsLocalOwner() then return end
        print(string.format("[neckslash] overlay: active=%s out=%s cover=%.2f blood=%.2f sev=%.2f lastMsg=%.1fs alive=%s",
            tostring(ov.active), tostring(ov.out), ov.cover, ov.blood, ov.sev,
            ov.lastMsg > 0 and (CurTime() - ov.lastMsg) or -1,
            tostring(IsValid(LocalPlayer()) and LocalPlayer():Alive())))
        for _, ev in ipairs({ "HUDPaint", "RenderScreenspaceEffects", "Post Post Pre Post Processing" }) do
            local hooks = hook.GetTable()[ev]
            if hooks then
                print("[neckslash] hooks on '" .. ev .. "':")
                for name in pairs(hooks) do print("   - " .. tostring(name)) end
            end
        end
    end)

    -- The local victim owns the overlay, even when lply follows a spectator.
    -- ZCity can register its competing tint after this autorun file loads.
    hook.Add("Think", "ZC_NeckDeadStrip", function()
        hook.Remove("Post Post Pre Post Processing", "organism-effects")
        local lp = LocalPlayer()
        if not IsValid(lp) then return end

        -- every death and every respawn starts from a clean screen
        local alive = lp:Alive()
        if alive ~= ov.wasAlive then
            ov.wasAlive = alive
            WipeOverlay()
        end

        -- the server pings every 0.25 s while the effect runs. Silence = it is over
        -- (this is what was missing: a stale "active" survived death and came back on respawn)
        if (ov.active or ov.out) and CurTime() - ov.lastMsg > 0.9 then
            WipeOverlay()
        end

        if not alive or ov.out then
            ov.active, ov.cover = false, 0
        end
    end)

    hook.Add("HUDPaint", "ZC_NeckOverlay", function()
        if not CFG.OVERLAY or not overlayCvar:GetBool() then return end
        local now, ft = CurTime(), FrameTime()

        -- dead / not spawned: screen is CLEAN
        local lp = LocalPlayer()
        if not IsValid(lp) or not lp:Alive() then
            ov.active, ov.out, ov.cover = false, false, 0
            return
        end

        local target = 0
        if ov.active and not ov.out then
            local bloodK = math.Clamp((1 - ov.blood) / CFG.OVERLAY_BLOOD_SPEED, 0, 1)
            local rampTime = Lerp(ov.sev, CFG.OVERLAY_RAMP_SMALL, CFG.OVERLAY_RAMP_LARGE)
            target = math.max(bloodK, Smooth((now - ov.start) / rampTime))
        end
        local speed = ov.out and 4 or (ov.active and 0.7 or 2.0)
        if ov.out then target = 0 end
        ov.cover = Lerp(math.min(ft * speed, 1), ov.cover, target)
        local c = ov.cover
        if c < 0.02 then return end

        local sw, sh = ScrW(), ScrH()
        local cx, cy = sw * 0.5, sh * 0.5
        local maxR = math.sqrt(cx * cx + cy * cy)

        local ph = (now * ov.bpm / 60) % 1
        local beat = 0.72 + 0.28 * math.exp(-ph * 6)
        local sevK = 0.35 + 0.65 * ov.sev

        -- NOTE: the old flat red film + dark red flash lived here. They were
        -- the whole-screen red wash that could survive on the client; only the
        -- textured blood creeping in from the borders is drawn now.

        -- blood creeping in from every side
        local mats = GetSplats()
        for s = 1, 16 do
            local baseAng = (s - 1) / 16 * math.pi * 2
            local wobble = math.sin(now * 0.7 + s * 1.7) * 0.10
            local count = math.floor(c * 8 + 0.5)
            for i = 1, count do
                local h1 = Hash(s * 97 + i * 31)
                local h2 = Hash(s * 57 + i * 7)
                local h3 = Hash(s * 11 + i * 89)
                local ang = baseAng + (h1 - 0.5) * (math.pi * 2 / 16) + wobble + baseAng
                local depth = (Smooth(((i - 1) + h2) / 8) * 0.82 + 0.05) * c
                local size = (h3 * 0.6 + 0.55) * (0.30 + 0.75 * c) * maxR * (0.35 + 0.4 * sevK)
                local dist = maxR * (1 - depth * 0.85) + size * 0.15
                local alpha = math.Clamp((0.45 + 0.55 * h2) * 190 * math.min(c * 1.4, 1) * beat, 0, 255)
                if alpha >= 4 then
                    surface.SetMaterial(mats[math.floor(h3 * #mats) + 1] or mats[1])
                    surface.SetDrawColor(55 + 45 * h1, 2, 2, alpha)
                    surface.DrawTexturedRectRotated(cx + math.cos(ang) * dist, cy + math.sin(ang) * dist,
                        size, size * (0.75 + 0.35 * h2), math.deg(ang) + h2 * 180)
                end
            end
        end
    end)

    hook.Add("RenderScreenspaceEffects", "ZC_NeckPostProcess", function()
        if not CFG.OVERLAY or not overlayCvar:GetBool() then return end
        local lp = LocalPlayer()
        if ov.out or not IsValid(lp) or not lp:Alive() then
            ov.cover = 0
            return
        end
        local c = ov.cover
        if c < 0.02 then return end
        -- No red additive tint any more: $pp_colour_addr was the layer that
        -- painted the WHOLE screen red and could linger. Only colour drains.
        DrawColorModify({
            ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0,
            ["$pp_colour_brightness"] = -0.06 * c, ["$pp_colour_contrast"] = 1 + 0.04 * c,
            ["$pp_colour_colour"] = 1 - 0.55 * c,
        })
        if c > 0.45 then DrawMotionBlur(0.15, 0.35 * c, 0.012) end
    end)

    -- ---------- replacing ZCity's competing blood SCREEN tint ----------
    -- cl_main.lua's "organism-effects" hook draws a flat tabblood tint; it is
    -- removed and the non-blood parts are ported below so nothing is lost.
    hook.Remove("Post Post Pre Post Processing", "organism-effects")
    hook.Add("InitPostEntity", "ZC_NeckKillOldPP", function()
        hook.Remove("Post Post Pre Post Processing", "organism-effects")
    end)

    local adrenalineSharpen = 0
    local hgPotato = (hg and hg.ConVars and hg.ConVars.potatopc) or nil
    hook.Add("Post Post Pre Post Processing", "ZC_NeckOrganismPP", function()
        local ply = IsValid(lply) and lply or LocalPlayer()
        if not IsValid(ply) then return end
        local spec = IsValid(ply:GetNWEntity("spect")) and ply:GetNWEntity("spect")
        local org = (ply:Alive() and ply.organism) or (viewmode == 1 and IsValid(spec) and spec.organism) or nil
        if not org or not org.brain then return end
        if not ply:Alive() then return end

        local adrenaline = org.adrenaline or 0
        local pain, brain = org.pain or 0, org.brain or 0
        local blood = org.blood or 5000
        local o2 = org.o2 and org.o2[1] or 30
        local analgesia = org.analgesia or 0
        local disorientation = (org.disorientation or 0) + (amtflashed or 0) * 5

        adrenalineSharpen = Lerp(math.min(FrameTime() * 15, 1), adrenalineSharpen,
            math.min(math.min(adrenaline, 2), 1.5))
        DrawSharpen(adrenalineSharpen * 2, adrenalineSharpen * 1)

        local newpain = pain - 10
        if newpain > 0 then
            local blur = math.max(newpain / 30 + brain * 10, 0) / 30
            if blur > 0 then DrawMaterialOverlay("sprites/mat_jack_hmcd_scope_aberration", blur) end
        end

        local k2 = (30 - o2) / 30 + (1 - (consciousnessLerp or 1)) * 1
        local k3 = ((5000 / math.max(blood, 1000)) - 1) * 1.5
        local potato = hgPotato and hgPotato:GetBool() or false
        if (adrenalineSharpen > 0) or (k2 > 0) or (k3 > 0) or brain > 0 then
            if not potato then
                DrawToyTown(2, (k3 * 3 + k2 * 1 + brain * 10) * ScrH() / 2)
            end
        end

        if analgesia > 1 then
            DrawMaterialOverlay("particle/warp4_warp_noz", -(analgesia - 0.5) * math.sin(CurTime()) * 5 / 150)
        end

        if (disorientation > 4 or brain > 0) then
            local add2 = math.max(math.min(disorientation / 5, 1), 0)
            if disorientation > 4 then
                DrawMotionBlur(0.15 - math.Clamp(add2 * 0.1, 0, 0.1), add2 * 1.5, 0.001)
            end
            if disorientation > 8 then
                local mul = math.Clamp((disorientation - 8) / 50, 0, 0.2)
                local time = CurTime() * 3
                local ang1 = Angle(
                    math.cos(time) + math.sin(time * 0.5) + math.sin((time - 5) * 1.1),
                    math.sin(time) + math.cos(time * 0.5) + math.sin((time + 1) * 1.1), 0)
                ViewPunch(ang1 * mul * 0.125)
            end
        end

        -- flashbang blink-out
        local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
        if IsValid(ent) and ent.Blinking and ply:Alive() then
            if amtflashed and amtflashed > 0.1 and amtflashed < 0.8 and ent.Blinking > 0.1 then
                surface.SetDrawColor(0, 0, 0, 255)
                surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
            end
        end
    end)

    -- ---------- DSP / tinnitus (was owned by the removed hook) ----------
    local tinnitusFactor
    local hgGopro = GetConVar("hg_gopro")
    local lastCmd = 0
    hook.Add("Think", "ZC_NeckDSP", function()
        local ply = IsValid(lply) and lply or LocalPlayer()
        if not IsValid(ply) or not ply:Alive() then return end
        local org = ply.organism
        if not org then return end

        tinnitusFactor = Lerp(FrameTime() * 2.5, tinnitusFactor or 0,
            math.min(math.max(math.max((ply.tinnitus or 0) - CurTime(), 0) * 7.5, 0), 120))
        local t2 = math.floor((tinnitusFactor or 0) + (hook.Run("ModifyTinnitusFactor", tinnitusFactor) or 0))

        local time = CurTime()
        if time < lastCmd then return end
        lastCmd = time + 0.1

        local normaldsp = hgGopro and hgGopro:GetBool() and 55 or 0
        if org.otrub then
            if isnumber(zb and zb.ROUND_STATE) and zb.ROUND_STATE ~= 1 then
                ply:SetDSP(0)
                ply:ConCommand("soundfade " .. t2 .. " 25")
            else
                ply:SetDSP(17)
                ply:ConCommand("soundfade 100 25")
            end
        else
            ply:ConCommand("soundfade " .. t2 .. " 25")
            local dis = (org.disorientation or 0) + (amtflashed or 0) * 5
            if (dis > 3) or (org.brain or 0) > 0.2 or ply.PlayerClassName == "headcrabzombie" then
                ply:SetDSP(130)
            else
                ply:SetDSP(ply.suiciding and 130 or normaldsp)
            end
        end
    end)

    -- ---------- victim music (only THEY hear it; stops on unconscious) ----------
    local music = { ch = nil, want = false, t0 = 0, vol = 0, path = nil }
    local function StopMusicNow()
        music.want = false
        if IsValid(music.ch) then music.ch:Stop() end
        music.ch = nil
    end

    -- death mid-slice: kill the song on the same frame, no fade-out
    net.Receive("ZC_NeckMusicStop", function()
        StopMusicNow()
    end)

    net.Receive("ZC_NeckMusic", function()
        local on = net.ReadBool()
        local path = net.ReadString()
        if on then
            -- the same song must never restart while it is already playing
            if music.want and music.path == path then return end
            StopMusicNow()
            music.want = true
            music.path = path
            music.t0 = CurTime()
            music.vol = 0
            sound.PlayFile("sound/" .. path, "noplay", function(ch, errId, errName)
                if not IsValid(ch) then
                    if IsLocalOwner() then
                        print("[neckslash] could not play music: " .. tostring(errId) .. " " .. tostring(errName))
                    end
                    return
                end
                if not music.want then ch:Stop() return end
                music.ch = ch
                ch:SetVolume(0)
                ch:Play()
            end)
        else
            music.want = false -- fades out over MUSIC_FADE_OUT
        end
    end)

    hook.Add("Think", "ZC_NeckMusicFade", function()
        local ch = music.ch
        if not IsValid(ch) then return end
        if music.want then
            music.vol = math.min(1, (CurTime() - music.t0) / CFG.MUSIC_FADE_IN)
        else
            music.vol = music.vol - FrameTime() * CFG.MUSIC_FADE_OUT * 0.1
            if music.vol <= 0 then StopMusicNow() return end
        end
        ch:SetVolume(math.max(music.vol, 0) * CFG.MUSIC_VOLUME)
    end)

    -- screen wipe also silences the music on spawn
    hook.Add("Player Spawn", "ZC_NeckMusicWipe", function(ply)
        if ply == LocalPlayer() then music.want = false end
    end)

    -- ---------- victim voice that follows the body ----------
    -- The slash scream / vomit used to be EmitSound on whatever entity was
    -- the body at that moment; when the victim then went ragdoll (or died
    -- into a death ragdoll) the sound stayed behind. Here the sound is a 3D
    -- channel that is moved onto the victim's current body every frame.
    local voices = {} -- [ply] = {ch, path}
    local function VictimBody(ply)
        if not IsValid(ply) then return nil end
        if IsValid(ply.FakeRagdoll) then return ply.FakeRagdoll end
        local fr = ply:GetNWEntity("FakeRagdoll")
        if IsValid(fr) then return fr end
        if not ply:Alive() then
            local rd = ply:GetNWEntity("RagdollDeath")
            if IsValid(rd) then return rd end
        end
        return ply
    end
    local function VoicePos(ply)
        local body = VictimBody(ply)
        if not IsValid(body) then return nil end
        local b = body:LookupBone("ValveBiped.Bip01_Head1") or body:LookupBone(CFG.NECK_BONE)
        local p = b and body:GetBonePosition(b)
        return p or body:WorldSpaceCenter()
    end
    local function StopVoice(ply)
        local v = voices[ply]
        if v and IsValid(v.ch) then v.ch:Stop() end
        voices[ply] = nil
    end

    net.Receive("ZC_NeckVoice", function()
        local ply = net.ReadEntity()
        local path = net.ReadString()
        local pitch = net.ReadUInt(8)
        local level = net.ReadUInt(8)
        local stop = net.ReadBool()
        if not IsValid(ply) then return end
        if stop then StopVoice(ply) return end
        local pos = VoicePos(ply)
        if not pos then return end
        -- one voice per victim at a time
        StopVoice(ply)
        local entry = { path = path, t = CurTime() }
        voices[ply] = entry
        sound.PlayFile("sound/" .. path, "3d noplay", function(ch)
            if not IsValid(ch) then return end
            if voices[ply] ~= entry then ch:Stop() return end
            entry.ch = ch
            ch:SetPos(VoicePos(ply) or pos)
            ch:SetPlaybackRate((pitch > 0 and pitch or 100) / 100)
            -- roughly the falloff of an EmitSound at this sound level
            local far = math.Clamp((level - 50) * 60, 400, 3000)
            ch:Set3DFadeDistance(far * 0.12, far)
            ch:SetVolume(1)
            ch:Play()
            -- the victim's face follows the real loudness of this voice
            if hg and hg.Face and hg.Face.AttachChannel then
                local lp = string.lower(path)
                local cough = lp:find("vomit", 1, true) or lp:find("cough", 1, true)
                hg.Face.AttachChannel(ply, ch, cough and hg.Face.KIND_COUGH or hg.Face.KIND_CHOKE)
            end
        end)
    end)

    hook.Add("Think", "ZC_NeckVoiceFollow", function()
        for ply, v in pairs(voices) do
            local ch = v.ch
            if v.ch == nil and CurTime() - (v.t or 0) > 5 then
                voices[ply] = nil -- the file never loaded
            elseif v.ch ~= nil and (not IsValid(ch) or ch:GetState() == GMOD_CHANNEL_STOPPED) then
                voices[ply] = nil
            elseif not IsValid(ply) or (not ply:Alive() and CurTime() - (v.t or 0) > 0.7) then
                -- safety net if the server's stop never arrives: dead = silent
                StopVoice(ply)
            elseif IsValid(ch) then
                local p = VoicePos(ply)
                if p then ch:SetPos(p) end
            end
        end
    end)

    -- Client-side wrappers: server concommands are not visible in the client
    -- console, so forward them to the server explicitly.
    local function ForwardNeck(cmd, args)
        net.Start("ZC_NeckTest")
        net.WriteString(cmd)
        net.WriteTable(args or {})
        net.SendToServer()
    end
    concommand.Add("neckslash_test", function(_, _, args) ForwardNeck("test", args) end)
    concommand.Add("neckslash_suicide", function() ForwardNeck("suicide", {}) end)
    concommand.Add("neckslash_reset", function() ForwardNeck("reset", {}) end)
    concommand.Add("neckslash_axes", function() ForwardNeck("axes", {}) end)

    -- ---------- standing neck hold ----------
    -- While the victim staggers on their feet (ZC_NeckStagger) the left hand is
    -- held over the throat. The server version of this (HoldNeckStanding) was
    -- never called: the server cannot read a player's animated arm (no
    -- SetupBones there), so the hold is posed here, once per frame, on the
    -- animated model. Kept in one table so the file stays under Lua's local limit.
    do
        local NH = {
            start = setmetatable({}, { __mode = "k" }),
            frame = setmetatable({}, { __mode = "k" }),
            names = { "UpperArm", "Forearm", "Hand" },
        }
        function NH.Bones(ply, side)
            local b = {}
            for i, name in ipairs(NH.names) do
                b[i] = ply:LookupBone("ValveBiped.Bip01_" .. (side or "L") .. "_" .. name)
                if not b[i] then return end
            end
            return b
        end
        -- fingers of a hand pressed onto the throat: curled around it, with a
        -- faint tremble so the grip reads as straining, not frozen
        NH.fingerParts = { "Finger1", "Finger11", "Finger2", "Finger21", "Finger3", "Finger31", "Finger4", "Finger41" }
        function NH.Fingers(ply, side, w, now)
            for i, part in ipairs(NH.fingerParts) do
                local fb = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. part)
                if fb then
                    local tremble = 1 + 0.06 * math.sin(now * 9.1 + i * 1.7)
                    local k = ((i % 2 == 1) and 0.45 or 0.6) * w * tremble
                    ply:ManipulateBoneAngles(fb, w > 0 and (CFG.FINGER_CURL[side] or Angle(0, -72, 0)) * k or angle_zero)
                end
            end
        end
        function NH.Zero(ply, b)
            for i = 1, 3 do ply:ManipulateBoneAngles(b[i], angle_zero) end
        end
        function NH.Aim(angCur, dir)
            local f = angCur:Forward()
            local axis = f:Cross(dir)
            if axis:LengthSqr() < 1e-6 then return angCur end
            axis:Normalize()
            local a = math.acos(math.Clamp(f:Dot(dir), -1, 1))
            local u = angCur:Up()
            local c, s = math.cos(a), math.sin(a)
            u = u * c + axis:Cross(u) * s + axis * (axis:Dot(u) * (1 - c))
            return dir:AngleEx(u)
        end
        function NH.Delta(cur, des)
            local _, d = WorldToLocal(vector_origin, des, vector_origin, cur)
            return d
        end
        function NH.Rot(ang)
            local m = Matrix()
            m:SetAngles(ang)
            return m
        end
        -- side "L" or "R": both hands go to the spot the blood is pumping
        -- out of (the front of the throat), the second hand on top of the first
        function NH.Pose(ply, now, side)
            side = side or "L"
            local b = NH.Bones(ply, side)
            if not b then return end
            NH.Zero(ply, b)
            ply:InvalidateBoneCache()
            ply:SetupBones()
            local m1, m2, m3 = ply:GetBoneMatrix(b[1]), ply:GetBoneMatrix(b[2]), ply:GetBoneMatrix(b[3])
            local nb = ply:LookupBone(CFG.NECK_BONE)
            local mn = nb and ply:GetBoneMatrix(nb)
            if not (m1 and m2 and m3 and mn) then return end

            local delay = side == "R" and 0.22 or 0.1 -- the second hand arrives a beat later
            local w = Smooth(((now - (NH.start[ply] or now)) - delay) / 0.35)
            if w <= 0 then return end

            local neck = mn:GetTranslation()
            local ang = ply:GetAngles()
            local fwd = Vector(ang:Forward().x, ang:Forward().y, 0)
            if fwd:LengthSqr() < 0.01 then fwd = Vector(1, 0, 0) end
            fwd:Normalize()
            local right = Vector(ang:Right().x, ang:Right().y, 0)
            if right:LengthSqr() < 0.01 then right = Vector(0, 1, 0) end
            right:Normalize()
            local tremble = Vector(math.sin(now * 8.3 + (side == "R" and 2 or 0)),
                math.cos(now * 7.1), math.sin(now * 9.7)) * 0.25
            local front = NeckFront(ply) or (neck + fwd * 3.5)
            local target
            if side == "R" then
                target = front + fwd * 1.6 + right * 1.0 - Vector(0, 0, 0.8) + tremble
            else
                target = front + fwd * 0.8 - right * 1.2 + Vector(0, 0, 0.6) + tremble
            end

            -- two-bone IK, elbow down and out to the left
            local S, E0, W0 = m1:GetTranslation(), m2:GetTranslation(), m3:GetTranslation()
            local L1, L2 = (E0 - S):Length(), (W0 - E0):Length()
            if L1 < 1 or L2 < 1 then return end
            local T = LerpVector(w, W0, target)
            local to = T - S
            local d = to:Length()
            local maxReach = (L1 + L2) * 0.98
            if d > maxReach then to = to:GetNormalized() * maxReach d = maxReach T = S + to end
            if d < 1 then return end
            local dir = to / d
            local pole = right * (side == "R" and 0.8 or -0.8) + Vector(0, 0, -1)
            local pp = pole - dir * pole:Dot(dir)
            if pp:LengthSqr() < 0.0001 then pp = Vector(0, 0, -1) end
            pp:Normalize()
            local a = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
            local h = math.sqrt(math.max(L1 * L1 - a * a, 0))
            local E = LerpVector(w, E0, S + dir * a + pp * h)

            local Ru = m1:GetAngles()
            local Ud = NH.Aim(Ru, (E - S):GetNormalized())
            ply:ManipulateBoneAngles(b[1], NH.Delta(Ru, Ud))
            local Pu = NH.Rot(Ud) * NH.Rot(Ru):GetInverse()
            local Rf = (Pu * NH.Rot(m2:GetAngles())):GetAngles()
            local Fd = NH.Aim(Rf, (T - E):GetNormalized())
            ply:ManipulateBoneAngles(b[2], NH.Delta(Rf, Fd))
            local Pf = NH.Rot(Fd) * NH.Rot(Rf):GetInverse()
            local Rh = (Pf * Pu * NH.Rot(m3:GetAngles())):GetAngles()
            local hd = LerpVector(w, Rh:Forward(), (neck - target):GetNormalized()):GetNormalized()
            ply:ManipulateBoneAngles(b[3], NH.Delta(Rh, NH.Aim(Rh, hd)))
            NH.Fingers(ply, side, w, now)
            ply:InvalidateBoneCache()
        end
        function NH.Release(ply)
            for _, side in ipairs({ "L", "R" }) do
                local b = NH.Bones(ply, side)
                if b then NH.Zero(ply, b) end
                NH.Fingers(ply, side, 0, 0)
            end
            ply:InvalidateBoneCache()
        end
        -- ZC_NeckStagger = still on their feet with an open throat (they keep
        -- full control of movement). ZC_NeckBoth = the weapon fell, so both
        -- hands clamp the wound; otherwise only the left hand does.
        hook.Add("PrePlayerDraw", "ZC_NeckHoldStanding", function(ply)
            local on = ply:GetNWBool("ZC_NeckStagger", false) and ply:Alive()
                and not IsValid(ply:GetNWEntity("FakeRagdoll"))
                -- drawn with the arm IK whenever that is running (hg.NeckHands in
                -- homigrad/cl_frac_hands.lua); this pose is for players too far off for it
                and not (hg.NeckUsesIK and hg.NeckUsesIK(ply))
            if not on then
                if NH.start[ply] then
                    NH.start[ply] = nil
                    pcall(NH.Release, ply)
                end
                return
            end
            local f = FrameNumber()
            if NH.frame[ply] == f then return end -- once per frame (shadows, mirrors)
            NH.frame[ply] = f
            local now = CurTime()
            NH.start[ply] = NH.start[ply] or now
            pcall(NH.Pose, ply, now, "L")
            if ply:GetNWBool("ZC_NeckBoth", false) then
                pcall(NH.Pose, ply, now, "R")
            end
        end)

        -- fractured: ZCity's third-person arm IK (cl_tpik) pulls each hand back
        -- onto the weapon grip after this pose is applied, so the holding arm
        -- bent and twisted between the two, and with both hands on the throat
        -- the gun hung in the air where the view puts it. A hand that is on
        -- the throat is now off limits to the weapon IK, and the weapon is not
        -- drawn while the gun hand is up there.
        function NH.Holding(ply, side)
            if not IsValid(ply) or not ply:GetNWBool("ZC_NeckStagger", false) or not ply:Alive() then return false end
            if IsValid(ply:GetNWEntity("FakeRagdoll")) then return false end
            if side == "R" then return ply:GetNWBool("ZC_NeckBoth", false) end
            return true
        end
        hg.NeckHandBusy = NH.Holding
        function NH.WrapIK()
            if not hg.CanUseLeftHand or hg.NeckIKWrapped then return end
            hg.NeckIKWrapped = true
            local oldL, oldR = hg.CanUseLeftHand, hg.CanUseRightHand
            hg.CanUseLeftHand = function(ply, ...)
                if NH.Holding(ply, "L") and not (hg.NeckUsesIK and hg.NeckUsesIK(ply)) then return false end
                return oldL(ply, ...)
            end
            if oldR then
                hg.CanUseRightHand = function(ply, ...)
                    if NH.Holding(ply, "R") and not (hg.NeckUsesIK and hg.NeckUsesIK(ply)) then return false end
                    return oldR(ply, ...)
                end
            end
        end
        NH.WrapIK()
        hook.Add("InitPostEntity", "ZC_NeckWrapIK", NH.WrapIK)

        NH.hidden = setmetatable({}, { __mode = "k" }) -- ply -> hidden weapon
        local function SetWepHidden(wep, hide)
            if not IsValid(wep) then return end
            wep:SetNoDraw(hide)
            local wm = wep.GetWM and wep:GetWM()
            if IsValid(wm) then wm:SetNoDraw(hide) end
        end
        -- fractured: with only the left hand on the throat a long gun has no
        -- support hand and hung in the air in third person. Pistols (one hand,
        -- light) stay; anything heavier is hidden too.
        local function NeedsHide(ply)
            if NH.Holding(ply, "R") then return true end
            if not NH.Holding(ply, "L") then return false end
            local wep = ply:GetActiveWeapon()
            if not IsValid(wep) or not wep.ishgweapon then return false end
            local cat = string.lower(wep.Category or "")
            return not ((wep.weight or 1) <= 1.5 or string.find(cat, "pistol", 1, true))
        end
        hook.Add("Think", "ZC_NeckHideWeapon", function()
            for ply, wep in pairs(NH.hidden) do
                if not IsValid(ply) or not NeedsHide(ply) or ply:GetActiveWeapon() ~= wep then
                    SetWepHidden(wep, false)
                    NH.hidden[ply] = nil
                end
            end
            for _, ply in player.Iterator() do
                if NeedsHide(ply) then
                    local wep = ply:GetActiveWeapon()
                    if IsValid(wep) and NH.hidden[ply] ~= wep and wep:GetClass() ~= "weapon_hands_sh" then
                        SetWepHidden(wep, true)
                        NH.hidden[ply] = wep
                    end
                end
            end
        end)
    end

    -- ---------- the cut on the throat ----------
    -- A slit throat (ZC_NeckSlitAt, set by the server on any sharp neck cut)
    -- gets a wound painted across the front of the neck: a short line of
    -- blood decals with a run below it. Model decals stay on the body they are
    -- painted on, so the player, their fake ragdoll and their corpse each get
    -- their own once. z_blood has a VertexLitGeneric $modelmaterial, so it is
    -- safe on the model decal path (like the burn decals); the decal guard
    -- blocks blood DecalEx on bodies, so the saved engine function is used.
    do
        local ND = {
            done = setmetatable({}, { __mode = "k" }), -- body -> slit time painted
            mats = {},
        }
        function ND.Mat()
            local path = "decals/z_blood" .. math.random(1, 10)
            local m = ND.mats[path]
            if m == nil then
                m = Material(path)
                if not m or m:IsError() then m = false end
                ND.mats[path] = m
            end
            return m or nil
        end
        function ND.Stamp(body, at, d, size)
            local decalEx = util.HG_RawDecalEx or util.DecalEx
            local mat = ND.Mat()
            if not (decalEx and mat) then return false end
            local tr = util.TraceLine({
                start = at + d * 10,
                endpos = at - d * 6,
                mask = MASK_SHOT,
                ignoreworld = true,
                filter = function(e) return e == body end,
            })
            if tr.Hit and tr.Entity == body then
                decalEx(mat, body, tr.HitPos + tr.HitNormal, tr.HitNormal, Color(150, 20, 20, 255), size, size * 0.6)
                return true
            end
            -- The trace can miss the throat (hitboxes not built yet on this
            -- client, collar in the way): stamp the model directly instead of
            -- leaving the cut unpainted.
            decalEx(mat, body, at + d * 0.6, d, Color(150, 20, 20, 255), size, size * 0.6)
            return true
        end
        function ND.Paint(body)
            local pos, face = NeckFront(body)
            if not pos then return false end
            local nb = body:LookupBone(CFG.NECK_BONE)
            local hb = body:LookupBone("ValveBiped.Bip01_Head1")
            local neck = nb and body:GetBonePosition(nb)
            local head = hb and body:GetBonePosition(hb)
            local axis = (neck and head and head:DistToSqr(neck) > 0.25) and (head - neck):GetNormalized() or Vector(0, 0, 1)
            local side = axis:Cross(face)
            if side:LengthSqr() < 0.01 then return false end
            side:Normalize()
            -- the cut: three overlapping marks across the throat
            local hits = 0
            for _, o in ipairs({ -2.4, 0, 2.4 }) do
                if ND.Stamp(body, pos - axis * 1.5 + side * o, face, math.Rand(0.55, 0.75)) then hits = hits + 1 end
            end
            -- blood run down from it (these lower marks land on the collar /
            -- shirt, which reads as the blood soaking down from the cut)
            if hits > 0 then
                ND.Stamp(body, pos - axis * 4.5 + side * math.Rand(-1, 1), face, math.Rand(0.5, 0.65))
                ND.Stamp(body, pos - axis * 8 + side * math.Rand(-1.5, 1.5), face, math.Rand(0.45, 0.6))
            end
            -- the cut itself, on the skin of the throat: Neck1 sits at the base
            -- of the neck, so the throat is a few units further up the neck
            -- axis. Smaller marks, traced from just in front of the throat so
            -- the chin does not catch them.
            for _, o in ipairs({ -1.8, 0, 1.8 }) do
                local at = pos + axis * 2.2 + side * o
                local decalEx = util.HG_RawDecalEx or util.DecalEx
                local mat = ND.Mat()
                if decalEx and mat then
                    local tr = util.TraceLine({
                        start = at + face * 5 - axis * 1.5,
                        endpos = at - face * 5 + axis * 0.5,
                        mask = MASK_SHOT,
                        ignoreworld = true,
                        filter = function(e) return e == body end,
                    })
                    local s = math.Rand(0.34, 0.44)
                    if tr.Hit and tr.Entity == body then
                        decalEx(mat, body, tr.HitPos + tr.HitNormal, tr.HitNormal, Color(140, 15, 15, 255), s, s * 0.5)
                    else
                        decalEx(mat, body, at + face * 0.6, face, Color(140, 15, 15, 255), s, s * 0.5)
                    end
                    hits = hits + 1
                end
            end
            return hits > 0 -- nothing landed (body not set up yet): try again next check
        end
        function ND.Bodies(ply)
            local list = {}
            local fake = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
            if IsValid(fake) then list[#list + 1] = fake
            elseif ply:Alive() then list[#list + 1] = ply end
            local corpse = ply:GetNWEntity("RagdollDeath")
            if IsValid(corpse) and corpse ~= fake then list[#list + 1] = corpse end
            return list
        end
        timer.Create("ZC_NeckSlitDecal", 0.25, 0, function()
            for _, ply in player.Iterator() do
                local at = ply:GetNWFloat("ZC_NeckSlitAt", 0)
                if at <= 0 then
                    -- respawned: wash the old cut off the player model
                    if ND.done[ply] then
                        ND.done[ply] = nil
                        ply:RemoveAllDecals()
                    end
                else
                    for _, body in ipairs(ND.Bodies(ply)) do
                        if ND.done[body] ~= at and not body:IsDormant() then
                            local ok, painted = pcall(ND.Paint, body)
                            if ok and painted then ND.done[body] = at end
                        end
                    end
                end
            end
        end)
    end

    -- ---------- blood running down the neck ----------
    -- Slow drops leave the throat of every visible victim, roll down over the
    -- collar and chest (the blood physics slide them along the body and paint
    -- small marks where they go), then drip off onto the floor.
    timer.Create("ZC_NeckDrip", 0.3, 0, function()
        if not (hg and hg.addBloodPart) then return end
        local eye = EyePos()
        for _, ply in player.Iterator() do
            if ply:GetNWBool("ZC_NeckActive", false) and ply:Alive() and not ply:IsDormant() then
                local fake = ply:GetNWEntity("FakeRagdoll")
                local body = IsValid(fake) and fake or ply
                if body:GetPos():DistToSqr(eye) < 1400 * 1400 then
                    local pos, face = NeckFront(body)
                    if pos then
                        for _ = 1, math.random(1, 2) do
                            local vel = face * math.Rand(2, 9) + Vector(0, 0, -math.Rand(4, 16)) + VectorRand() * 1.5
                            hg.addBloodPart(pos + face * 0.4 + VectorRand() * 0.5, vel, nil,
                                math.Rand(0.9, 1.3), math.Rand(0.9, 1.3), true, nil, body)
                        end
                    end
                end
            end
        end
    end)

    return
end

-- ============================================================
-- SERVER
-- ============================================================

print("[neckslash] server module loaded")

-- auto-add every audio file in the sound folders
local AUDIO_EXT = { wav = true, mp3 = true, ogg = true, flac = true }
local function AddRes(path)
    if file.Exists(path, "GAME") then resource.AddSingleFile(path) end
end
AddRes("sound/" .. CFG.MUSIC_FILE)

local SLASH_FILES = { male = {}, female = {} }
local VICTIM_MUSIC = {}
do
    for _, sub in ipairs({ "male", "female", "victimmusic" }) do
        local files = {}
        local base = "sound/neckslash/" .. sub
        -- scan the subfolder
        files = file.Find(base .. "/*", "GAME") or {}
        for _, f in ipairs(files) do
            local ext = string.lower(string.GetExtensionFromFilename(f) or "")
            if AUDIO_EXT[ext] then
                local path = "neckslash/" .. sub .. "/" .. f
                -- GMod can report double-spaced filenames as missing even when
                -- they are present in the folder; skip those broken entries.
                if not string.find(f, "  ", 1, true)
                    and file.Exists("sound/" .. path, "GAME") then
                    AddRes("sound/" .. path)
                    if sub == "male" or sub == "female" then
                        table.insert(SLASH_FILES[sub], path)
                    else
                        table.insert(VICTIM_MUSIC, path)
                    end
                end
            end
        end
    end
    if CFG.DEBUG_WEAPON and game.SinglePlayer() then
        print(string.format("[neckslash] sounds: %d male, %d female, %d victim music%s",
            #SLASH_FILES.male, #SLASH_FILES.female, #VICTIM_MUSIC,
            (#SLASH_FILES.male + #SLASH_FILES.female + #VICTIM_MUSIC) == 0 and " - using fallbacks" or " (from folders)"))
    end
end

-- ----- silence ZCity's coughing/choking while the neck is open -----
local SUPPRESS = CFG.SUPPRESS_SOUND_PATHS
local function ShouldSuppress(name)
    if not name then return false end
    local lower = string.lower(name)
    for _, part in ipairs(SUPPRESS) do
        if string.find(lower, part, 1, true) then return true end
    end
    return false
end

local META = FindMetaTable("Entity")
local ENTITY_EMITSOUND = META.EmitSound
function META:EmitSound(name, ...)
    local owner = IsValid(self.ply) and self.ply:IsPlayer() and self.ply or nil
    if not owner and self:IsRagdoll() then
        local p = self:GetNWEntity("ply")
        if IsValid(p) and p:IsPlayer() then owner = p end
    end
    local st = self.ZC_Neck or (owner and owner.ZC_Neck)
    if (self.ZC_NeckMute or 0) > CurTime() then return end
    if IsValid(owner) and (owner.ZC_NeckMute or 0) > CurTime() then return end
    if st and not st.bypass and ShouldSuppress(name) then return end
    return ENTITY_EMITSOUND(self, name, ...)
end

-- play one of our own sounds without the suppression
local function EmitBypass(ent, name, ...)
    if not IsValid(ent) then return end
    local st = ent.ZC_Neck
    local owner = IsValid(ent.ply) and ent.ply:IsPlayer() and ent.ply or nil
    if not owner and ent:IsRagdoll() then
        local p = ent:GetNWEntity("ply")
        if IsValid(p) and p:IsPlayer() then owner = p end
    end
    local ownerSt = owner and owner.ZC_Neck
    local prev, ownerPrev
    if st then prev = st.bypass; st.bypass = true end
    if ownerSt and ownerSt ~= st then ownerPrev = ownerSt.bypass; ownerSt.bypass = true end
    ENTITY_EMITSOUND(ent, name, ...)
    if st then st.bypass = prev end
    if ownerSt and ownerSt ~= st then ownerSt.bypass = ownerPrev end
end

-- ----- thoughts (one voice per moment, not one random bucket per wound) -----
local THOUGHTS = {
    slash = {
        small = {
            "Is that... my blood?",
            "That's not... that can't be mine.",
            "It's warm. Why is it warm?",
            "No. No, no, no.",
            "It's just a nick. It's just a nick.",
            "Don't look down. Don't look down.",
            "My hand are red...",
            "Oh god... oh god...",
        },
        normal = {
            "Is that... my blood?",
            "Oh fuck...",
            "It's coming out too fast...",
            "My neck. My neck. My neck.",
            "Somebody help me!",
            "I can feel it running down my chest...",
            "No, not like this...",
            "Keep your hand on it. Keep your hand on it.",
            "Why is it so loud?",
            "i can't stop it..",
        },
        large = {
            "THERE'S BLOOD EVERYWHERE",
            "MY NECK... IT'S OPEN",
            "FUCK... FUCK... MY NECK",
            "It won't stop. It won't stop.",
            "I can hear it hitting the floor...",
            "Somebody... anybody...",
            "I'm going to die here.",
            "Don't let go. Don't let go.",
            "This isn't happening. This isn't happening.",
        },
    },
    balance = {
        "Don't look down.",
        "Keep your feet under you.",
        "Not yet. Not yet.",
        "Breathe. Breathe.",
        "The room's tilting...",
        "Hold the wound. Just hold it.",
    },
    stumble = {
        "Keep standing... don't fall...",
        "I can't breathe right...",
        "Press down. Press down hard.",
        "It's all over my hands...",
        "Hold it together...",
        "Just a little longer...",
        "Don't pass out. Not here.",
        "Somebody's coming... right?",
        "I can still walk. I can still walk.",
        "Not on my knees. Not yet.",
    },
    fall = {
        "The floor's coming up...",
        "Catch yourself...",
        "Grab something...",
        "No... no... no...",
        "This is it...",
        "Not the floor. Not the floor.",
        "Someone catch me...",
        "I can't stop it...",
        "Don't hit my head...",
        "Keep your hand on your neck...",
    },
    air = {
        "I'm falling...",
        "Nothing to grab...",
        "Someone... please...",
        "Not from this height...",
        "Brace... brace...",
        "The ground's too far...",
        "Keep your neck... keep your hand there...",
        "This is going to hurt...",
    },
    floor = {
        "Keep pressing... don't let go...",
        "It's so warm...",
        "Somebody... anybody...",
        "Why is it so loud in my head...",
        "I can't get up...",
        "My legs won't listen...",
        "Is that all of it? Is that all of it?",
        "Stay awake... stay awake...",
        "Call someone. Please call someone.",
        "Don't leave me here.",
    },
    floorSmall = {
        "Just a cut. It's just a cut.",
        "When did it get so cold?",
        "Help me up... I can still walk...",
        "My legs... why won't they move?",
        "It's not that bad. It's not that bad.",
        "Don't look at the blood.",
        "Somebody... I need a hand...",
        "Get up. Get up. Get up.",
        "The room won't stop spinning...",
        "At least it doesn't hurt...",
    },
    floorSevere = {
        "THERE'S BLOOD EVERYWHERE",
        "MY NECK... IT'S OPEN",
        "Keep pressing... don't let go...",
        "FUCK... FUCK... MY NECK",
        "It's in my mouth...",
        "I can taste it...",
        "Don't let me die here.",
        "Somebody help me. Please.",
        "Stay with me. Stay with me.",
        "I can't... hold it...",
    },
    help = {
        "Help me... please...",
        "Over here... help me...",
        "Don't just stand there...",
        "Please... I don't want to die...",
        "Call an ambulance...",
        "Press here... press hard...",
        "I can pay you... anything...",
        "Don't leave... please don't leave...",
        "Look at me. Look at me.",
        "Tell me I'm going to be okay.",
    },
    fade = {
        "Everything is getting quiet...",
        "So tired...",
        "I can't feel my hands...",
        "It doesn't hurt as much now...",
        "The light's going out...",
        "Is this... what dying feels like?",
        "Tell them... tell them I'm sorry...",
        "I can't keep my eyes open...",
        "Just... a little sleep...",
        "It's warm... why is it warm...",
        "Fuck.. everything is going dark..",
        "I can't see..",
        "I am sorry..",
        "Please forgive me..",
    },
    water = {
        "The water... it's turning red...",
        "I can't swim like this...",
        "Can't... breathe...",
        "It's in my mouth...",
        "The current's pulling me...",
        "Don't swallow. Don't swallow.",
        "Not the water. Not like this.",
        "Kick... kick...",
    },
    vomit = {
        "I'm choking on it...",
        "I can't even call out...",
        "It's coming up...",
        "Not enough air...",
        "Keep your mouth clear...",
    },
    adrenaline = {
        "Why am I not shaking?",
        "My hands are steady...",
        "I can still move...",
        "The pain's gone quiet...",
        "Something's wrong. I shouldn't be this calm.",
        "Keep going. Keep going.",
        "Not yet. I'm not done.",
    },
    -- suicide keeps its own voice, but still follows the body's stage
    suicideStand = {
        "So this is how it ends...",
        "It won't even hurt for much longer.",
        "I'm sorry... to everyone...",
        "I regret nothing.",
        "Is this really how it ends?",
        "I never thought I would go out like this..",
        "Fuck.. I should have used a gun..",
        "One cut. It's already done.",
        "Don't think. Don't think.",
        "Finally.",
        "I'm ready... I'm ready.",
        "There is no turning back now...",
        "FUCK.. I REGRET IT ALREADY..",
    },
    suicideFall = {
        "I'm sorry...",
        "Just let go...",
    },
    suicideFloor = {
        "It's so quiet...",
        "Don't call anyone...",
        "Just let it happen...",
        "I can't feel my hands...",
        "This is what I wanted... right?",
        "Nobody has to see this.",
        "Let me go...",
        "It's okay... it's okay...",
        "I'm tired...",
        "Stay with me... no... let me go...",
    },
    suicideFade = {
        "I'm sorry... to everyone...",
        "Tell them... it wasn't their fault...",
        "It's getting cold...",
        "It doesn't hurt anymore...",
        "I can finally sleep...",
        "Don't cry... please don't cry...",
        "I hope they understand...",
        "I'm not afraid anymore...",
        "Everything's so quiet...",
        "Goodbye...",
        "Fuck.. everything is going dark..",
        "I can't see..",
        "I am sorry..",
        "Please forgive me..",
    },
    suicideWater = {
        "The river can have me.",
        "Cold... so cold...",
        "Don't pull me out...",
        "Just let me go...",
        "It's quiet under here...",
        "I'm sorry...",
    },
    suicideVomit = {
        "I can't even die cleanly...",
        "It's all coming back up...",
        "Not like this... not like this...",
        "I just want it to stop...",
        "Let me choke... let me choke...",
    },
    suicideAdrenaline = {
        "Why am I still awake?",
        "My heart won't slow down...",
        "Everything's so sharp...",
        "I can still move... why can I still move?",
        "No... not yet...",
        "I don't want to feel this...",
        "Let me go...",
        "I was ready... I was ready...",
    },
    -- a small blade missed the artery: survivable, and they know it
    suicideFail = {
        "Not quite..",
        "Fuck...",
        "Again..",
        "Just one more..",
        "My hands won't stop shaking...",
        "That wasn't deep enough...",
        "Why is it so hard to do anything right...",
        "Not deep enough.",
        "That should have been it.",
        "Don't stop now.",
        "Just a little harder.",
        "Please... just work.",
        "One more try. One more.",
        "I can still feel it...",
        "I can't even do this right.",
    },
    -- melee held against the throat, before the cut
    hesitate = {
        "No...",
        "I shouldn't do this..",
        "I miss them..",
        "I should just hurry up..",
        "Just do it...",
        "One cut. That's all.",
        "It's not too late to stop...",
        "What if it doesn't work?",
        "Who would find me?",
        "It will hurt?",
        "I don't want to die... I just want it to stop.",
        "My hand won't stop shaking.",
        "Just one more second.",
        "Not yet.",
        "Please forgive me.",
        "I am worthless...",
        "I need to do this.",
        "I don't think i should really do this anymore...",
        "Someone.. please...",
        "I need help..",
    },
    -- said only in the first moments after the blade actually opens the neck
    suicideCut = {
        "Oh god...",
        "There is no turning back now...",
        "FUCK.. I REGRET IT ALREADY..",
        "What did I just do...",
        "Please forgive me."
    },
}

-- finger bones: {bone name part, curl share, thumb?}
local FINGERS = {
    { "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
    { "Finger1", 0.8 }, { "Finger11", 1.0 }, { "Finger12", 0.7 },
    { "Finger2", 0.8 }, { "Finger21", 1.0 }, { "Finger22", 0.7 },
    { "Finger3", 0.8 }, { "Finger31", 1.0 }, { "Finger32", 0.7 },
    { "Finger4", 0.8 }, { "Finger41", 1.0 }, { "Finger42", 0.7 },
}

-- ===== profiles =====
-- one severity-fraction, three anchor buckets: SMALL (sev 0) -> NORMAL (0.5) -> LARGE (1)
local function MeleeProfile(sev)
    local function blend(small, normal, large)
        if sev < 0.5 then return Lerp(sev / 0.5, small, normal) end
        return Lerp((sev - 0.5) / 0.5, normal, large)
    end
    local pick = (sev < 0.35 and 1) or (sev > 0.7 and 3) or 2

    local p = {
        -- balance fight: how long they stagger before the collapse
        stumbleMin = (pick == 1 and CFG.STUMBLE_SMALL_MIN) or (pick == 2 and CFG.STUMBLE_NORMAL_MIN) or 0,
        stumbleMax = (pick == 1 and CFG.STUMBLE_SMALL_MAX) or (pick == 2 and CFG.STUMBLE_NORMAL_MAX) or 0,
        instantFallChance = (pick == 1 and 0)
            or (pick == 2 and CFG.INSTANT_NORMAL or 1), -- large: always instant
        fallDuration = (pick == 3 and 0.2) or (pick == 1 and CFG.FALL_SMALL_TIME) or 0.5,

        -- wound / bleeding scale
        woundMult = blend(0.5, 1, 2.3),
        drainMult = blend(0.4, 1, 1.3),
        deathMult = blend(1.6, 1, 0.8),
        pulseDuty = blend(0.22, 0.4, 0.55),
        sprayMult = blend(0.5, 3, 1.5),

        -- pain: instant burst on the cut -> peak over painRamp seconds
        painBurst = blend(0.15, 0.35, 0.55),
        painPeak  = blend(0.55, 0.9, 1.0),
        painRamp  = blend(4.0, 3.0, 2.0),

        -- floor violence
        kickRate  = blend(0.7, 1.0, 1.6),
        kickSize  = (pick == 3 and 1.6) or 1,
        holdGrip  = blend(0.9, 0.8, 0.7),
        rollRate  = blend(0.5, 1, 1.5),
        plantDamp = blend(0.6, 0.7, 0.8),

        -- Melee keeps struggling until unconscious; bullets calm separately.
        flailTime = 0,
        tense     = 0,

        -- Large melee keeps the bicycle motion at every severity.
        swim = false,
        bicycle = pick == 3,

        hedgehogChance = (pick == 3 and 0.15) or 0.1,
        catchChance    = (pick == 3 and 0.3) or 0.4,
        reachChance    = (pick == 3 and 0.2) or 0.5,
        name = (pick == 1 and "small") or (pick == 3 and "large") or "normal",
    }
    return p, sev
end

local GRAVITY = GetConVar("sv_gravity")

local function Blend(b) return 1 - (1 - b) ^ (CFG.TICK / 0.05) end
local function Damp(f) return f ^ (CFG.TICK / 0.05) end

-- A deliberate self-throat-cut always opens the neck, whatever the weapon is.
-- ZCity weapons opt in with SWEP.CanSuicide = true (hammer, crowbar, hatchet...):
-- the weapon's own suicide animation performs the cut, so the sharp test must
-- not veto it. (Some addons also expose this as SWEP.suicide.)
local function WeaponCanSuicide(wep)
    if not IsValid(wep) then return false end
    -- (SuicideCutVec alone is NOT an opt-in: the melee base defines it for
    -- every melee weapon, including ones with CanSuicide = false)
    return wep.CanSuicide == true or wep.suicide == true
end

-- weapon class from the last hit, falling back to the currently held weapon
local function HitClass(ply, hit)
    if hit and hit.class then return hit.class end
    local wep = IsValid(ply) and ply.GetActiveWeapon and ply:GetActiveWeapon()
    return IsValid(wep) and wep:GetClass() or nil
end

local function IsHammerClass(class)
    if not class then return false end
    return string.find(string.lower(class), "hammer", 1, true) ~= nil
end

-- ===== weapon profiling =====
local function Snapshot(wep)
    if not IsValid(wep) then return nil end
    return {
        class = wep:GetClass(),
        weight = tonumber(wep.weight) or nil,
        dmg = tonumber(wep.DamagePrimary) or nil,
        melee = wep.DamagePrimary ~= nil,
        canSuicide = WeaponCanSuicide(wep),
    }
end

local function MatchesAny(class, list)
    for _, part in ipairs(list) do
        if class == part then return true end
    end
    return false
end

-- Only actual blades / broken glass can open a neck. Fists, brass knuckles,
-- hammers, crowbars and rifle butts hit the same hitbox but must never slash.
local BLUNT_HINTS = {
    "hammer", "brass", "knuckle", "hands", "fist", "crowbar", "sling",
    "bat", "pipe", "wrench", "sledge", "shovel", "flashlight", "tool",
}
local SHARP_HINTS = {
    "knife", "machete", "blade", "shard", "glass", "axe", "hatchet", "tomahawk",
}
local function IsSharpClass(class)
    if not class then return false end
    class = string.lower(class)
    for _, blunt in ipairs(BLUNT_HINTS) do
        if string.find(class, blunt, 1, true) then return false end
    end
    if MatchesAny(class, CFG.SMALL_CLASSES) or MatchesAny(class, CFG.NORMAL_CLASSES)
        or MatchesAny(class, CFG.LARGE_CLASSES) then
        return true
    end
    for _, hint in ipairs(SHARP_HINTS) do
        if string.find(class, hint, 1, true) then return true end
    end
    return false
end

local function IsSuicideCut(ply, hit)
    -- a fresh recorded hit decides (it knows who the attacker was); the raw
    -- toggle only matters when there is no recent hit (test commands)
    local fresh = hit and CurTime() - (hit.time or 0) <= CFG.HIT_WINDOW
    local suicide
    if fresh then
        suicide = hit.suicide
    else
        suicide = IsValid(ply) and ply.suiciding and true or false
    end
    if not suicide then return false end
    if hit and hit.snap and hit.snap.canSuicide then return true end
    return WeaponCanSuicide(IsValid(ply) and ply.GetActiveWeapon and ply:GetActiveWeapon() or nil)
end

local function CanSliceNeck(ply, hit, class, bullet)
    if bullet or (hit and hit.bullet) then return true end
    if IsSuicideCut(ply, hit) then return true end
    return IsSharpClass(class or (hit and hit.class))
end

local function WeaponSeverity(snap)
    if not snap then return 0.5 end
    local sev
    if snap.weight then
        sev = math.Clamp((snap.weight - 0.5) / 1.8, 0.05, 0.95)
    else
        sev = 0.5
    end
    if snap.dmg then
        sev = sev * 0.7 + math.Clamp((snap.dmg - 10) / 40, 0.05, 0.95) * 0.3
    end
    return sev
end

-- Bullet through the neck, by calibre:
--   light  (.22, small pistol rounds): stumbles straight away holding the
--          neck, then a slower, panicky fight on the floor
--   medium: a short stumble, then violent kicking with the neck held
--   heavy  (rifles, magnums): drops almost instantly, convulsing hard with
--          one or both hands on the neck, rolls a lot
local function BulletProfile(caliber)
    local p = {
        stumbleTime = 0, instantFallChance = 1,
        woundMult = 1.5, drainMult = 1.3, pulseDuty = 0.5, sprayMult = 3,
        painBurst = 0.9, painPeak = 1.0, painRamp = 0.6,
        kickRate = 1.3, kickSize = 1.4, holdGrip = 1, rollRate = 1.3, plantDamp = 0.8,
        swim = false, flailTime = 3, tense = 0, rollEvery = 1.4,
        hedgehogChance = 0.2, catchChance = 0.3, reachChance = 0.3,
        name = "bullet", caliber = caliber or "medium",
    }
    if caliber == "light" then
        p.woundMult, p.drainMult, p.sprayMult = 0.9, 0.85, 1.8
        p.painBurst, p.painRamp = 0.6, 1.5
        p.kickRate, p.kickSize, p.rollRate, p.rollEvery = 1.0, 1.0, 0.9, 2.2
        p.flailTime = 0
        p.bicycleGentle = true
    elseif caliber == "heavy" then
        p.woundMult, p.drainMult, p.sprayMult = 2.0, 1.6, 3.2
        p.kickRate, p.kickSize, p.rollRate, p.rollEvery = 1.7, 1.6, 1.8, 1.6
        p.flailTime = 4
        p.tense = 0.35 -- the hit drives the body down
        p.convulse = true
    end
    return p
end

local function GetProfile(class, bullet, snap, sevOverride, caliber)
    if bullet then
        return BulletProfile(caliber), 1
    end

    local sev = sevOverride or WeaponSeverity(snap)
    if class and not sevOverride then
        class = string.lower(class)
        if MatchesAny(class, CFG.LARGE_CLASSES) then      sev = 0.9
        elseif MatchesAny(class, CFG.SMALL_CLASSES) then  sev = 0.12
        elseif MatchesAny(class, CFG.NORMAL_CLASSES) then sev = 0.5
        elseif string.find(class, "knife", 1, true) then  sev = 0.5 -- e.g. the combat knife
        end
    end
    return MeleeProfile(sev), sev
end

-- ===== helpers =====
local function Ent(ply)
    return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
end

local function Phys(rag, boneName)
    local b = rag:LookupBone(boneName)
    if not b then return end
    local p = rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(b))
    if IsValid(p) then return p end
end

local function FindArtery(org)
    for _, w in ipairs(org.arterialwounds or {}) do
        if w[7] == "arteria" then return w end
    end
end

local function ArteryCut(org)
    return FindArtery(org) ~= nil
end

local function NeckPos(ent)
    local b = ent:LookupBone(CFG.NECK_BONE)
    if b then
        local p = ent:GetBonePosition(b)
        if p then return p end
    end
    return ent:GetPos() + Vector(0, 0, 55)
end

-- Open the carotid for a deliberate melee/self cut.
--
-- Newer ZCity builds gate the normal organ input (input_list.arteria) behind
-- "bullet damage only" + "skull already opened", so a knife slash could roll a
-- success and still create no wound at all. The fiberwire uses the trusted
-- ForceCarotid path for exactly this reason; use the same one, then fall back
-- to writing the wound record directly if that helper is unavailable.
local function SeverNeckArtery(ply, org)
    if not IsValid(ply) or not org then return false end
    if ArteryCut(org) then return true end

    org.arterialwounds = org.arterialwounds or {}

    local ent = Ent(ply)
    if not IsValid(ent) then ent = ply end
    local bone = ent.LookupBone and ent:LookupBone(CFG.NECK_BONE)
    -- wound on the front of the throat; the stored direction points INTO the
    -- neck, the spray goes the opposite way (out of the front)
    local hitPos, face = NeckFront(ent)
    hitPos = hitPos or NeckPos(ent)
    local dir = face and -face or -ent:GetForward()

    local dmg = DamageInfo()
    dmg:SetDamageType(DMG_SLASH)
    dmg:SetDamage(5)
    dmg:SetAttacker(ply)
    dmg:SetInflictor(ent)
    dmg:SetDamagePosition(hitPos)

    if hg and hg.organism and hg.organism.ForceCarotid then
        pcall(hg.organism.ForceCarotid, org, 5, dmg, dir, hitPos)
    end

    if not ArteryCut(org) then
        -- the wound record is bone-local (position and direction)
        local lpos, ldir = Vector(0, 0, 0), dir
        local bp, ba = nil, nil
        if bone then bp, ba = ent:GetBonePosition(bone) end
        if bp and ba then
            lpos = WorldToLocal(hitPos, Angle(0, 0, 0), bp, ba)
            local _, la = WorldToLocal(Vector(0, 0, 0), dir:Angle(), Vector(0, 0, 0), ba)
            ldir = la:Forward()
        end
        table.insert(org.arterialwounds, {
            14, lpos, Angle(0, 0, 0), CFG.NECK_BONE,
            CurTime(), ldir * 100, "arteria", CurTime(),
        })
        org.arteria = 1
        org.headArteryPopped = true
        if IsValid(org.owner) and org.owner:IsPlayer() then
            org.owner:SetNWBool("HG_HeadArteryPopped", true)
        end
    end

    if ply.SetNetVar then
        ply:SetNetVar("arterialwounds", org.arterialwounds)
    end
    return ArteryCut(org) ~= nil
end

-- ===== standing left-hand neck hold (a real player, not the ragdoll) =====
local function RotateVec(v, axis, ang)
    local c, s = math.cos(ang), math.sin(ang)
    return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
end

local function AimAng(angCur, dir)
    local f = angCur:Forward()
    local axis = f:Cross(dir)
    if axis:LengthSqr() < 1e-6 then return angCur end
    axis:Normalize()
    local a = math.acos(math.Clamp(f:Dot(dir), -1, 1))
    return dir:AngleEx(RotateVec(angCur:Up(), axis, a))
end

local function RotMatrix(ang)
    local m = Matrix()
    m:SetAngles(ang)
    return m
end

local function LocalDelta(cur, des)
    local _, d = WorldToLocal(Vector(0, 0, 0), des, Vector(0, 0, 0), cur)
    return d
end

local ARM_NAMES = { "UpperArm", "Forearm", "Hand" }
local function ArmBones(ply, side)
    local b = {}
    for i, name in ipairs(ARM_NAMES) do
        b[i] = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. name)
        if not b[i] then return end
    end
    return b
end

local function ZeroArm(ply, b)
    for i = 1, 3 do ply:ManipulateBoneAngles(b[i], Angle(0, 0, 0)) end
end

local function ReadArm(ply, b)
    local m = {}
    for i = 1, 3 do
        m[i] = ply:GetBoneMatrix(b[i])
        if not m[i] then return end
    end
    return m
end

local function PoseArm(ply, b, m, target, pole, handDir, w)
    local S = m[1]:GetTranslation()
    local E0 = m[2]:GetTranslation()
    local W0 = m[3]:GetTranslation()
    local L1, L2 = (E0 - S):Length(), (W0 - E0):Length()
    if L1 < 1 or L2 < 1 then return end

    local T = LerpVector(w, W0, target)
    local to = T - S
    local d = to:Length()
    local maxReach = (L1 + L2) * 0.98
    if d > maxReach then
        to = to:GetNormalized() * maxReach
        d = maxReach
        T = S + to
    end
    if d < 1 then return end
    local dir = to / d

    local pp = pole - dir * pole:Dot(dir)
    if pp:LengthSqr() < 0.0001 then pp = Vector(0, 0, -1) end
    pp:Normalize()
    local a = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
    local h = math.sqrt(math.max(L1 * L1 - a * a, 0))
    local E = LerpVector(w, E0, S + dir * a + pp * h)

    local Ru = m[1]:GetAngles()
    local Ud = AimAng(Ru, (E - S):GetNormalized())
    ply:ManipulateBoneAngles(b[1], LocalDelta(Ru, Ud))
    local Pu = RotMatrix(Ud) * RotMatrix(Ru):GetInverse()

    local Rf = (Pu * RotMatrix(m[2]:GetAngles())):GetAngles()
    local Fd = AimAng(Rf, (T - E):GetNormalized())
    ply:ManipulateBoneAngles(b[2], LocalDelta(Rf, Fd))
    local Pf = RotMatrix(Fd) * RotMatrix(Rf):GetInverse()

    if handDir then
        local Rh = (Pf * Pu * RotMatrix(m[3]:GetAngles())):GetAngles()
        local hd = LerpVector(w, Rh:Forward(), handDir):GetNormalized()
        ply:ManipulateBoneAngles(b[3], LocalDelta(Rh, AimAng(Rh, hd)))
    else
        ply:ManipulateBoneAngles(b[3], Angle(0, 0, 0))
    end
end

local function ResetStandingArm(ply)
    if not IsValid(ply) then return end
    local b = ArmBones(ply, "L")
    if b then ZeroArm(ply, b) end
end

-- Entity:SetupBones is CLIENT-only in GMod. Calling it on the server is a
-- hard error ("attempt to call method 'SetupBones' (a nil value)"), which is
-- what killed large-weapon neck cuts once they started standing for 0.5 s.
local function RefreshBones(ent)
    if isfunction(ent.SetupBones) then pcall(ent.SetupBones, ent) end
end

local function HoldNeckStanding(ply, st, now)
    if not IsValid(ply) or not ply:Alive() then return end
    local b = ArmBones(ply, "L")
    if not b then return end

    ZeroArm(ply, b)
    RefreshBones(ply)
    local m = ReadArm(ply, b)
    if not m then return end

    local ease = Smooth(math.Clamp(((now - (st.start or now)) - 0.20) / 0.75, 0, 1))
    if ease <= 0 then return end

    local neck = NeckPos(ply)
    local ang = ply:GetAngles()
    local fwd = Vector(ang:Forward().x, ang:Forward().y, 0)
    if fwd:LengthSqr() < 0.01 then fwd = Vector(1, 0, 0) end
    fwd:Normalize()
    local right = Vector(ang:Right().x, ang:Right().y, 0)
    if right:LengthSqr() < 0.01 then right = Vector(0, 1, 0) end
    right:Normalize()

    -- left hand held over the wound, slightly left of the throat
    local tremble = Vector(
        math.sin(now * 8.3), math.cos(now * 7.1), math.sin(now * 9.7)) * 0.12
    local target = neck + fwd * 5.0 - right * 2.0 + Vector(0, 0, 1.0) + tremble
    local pole = right * -0.8 + Vector(0, 0, -1)
    local handDir = (neck - target):GetNormalized()
    PoseArm(ply, b, m, target, pole, handDir, ease)
end

-- limb velocities get set relative to the pelvis, whatever the camera does
local curBase = Vector(0, 0, 0)

function NX.FlatRand()
    local a = math.Rand(0, math.pi * 2)
    return Vector(math.cos(a), math.sin(a), 0) * math.Rand(0.4, 1)
end

-- Velocity governor, run every tick on the whole ragdoll. A body on the floor
-- may thrash, but no part of it moves faster than a person can flail, and it
-- never gets lifted off the floor by its own kicks. Falling stays natural
-- (downward speed is never touched).
function NX.Govern(st, rag, stumbling)
    if not IsValid(rag) then return end
    local air = st.air and not stumbling
    local hcap = air and 420 or (stumbling and 210 or 250)
    local upcap = air and 260 or (stumbling and 60 or 95)
    local hcapSqr = hcap * hcap
    for i = 0, rag:GetPhysicsObjectCount() - 1 do
        local p = rag:GetPhysicsObjectNum(i)
        if IsValid(p) then
            local v = p:GetVelocity()
            local h2 = v.x * v.x + v.y * v.y
            local changed = false
            if h2 > hcapSqr then
                local k = hcap / math.sqrt(h2)
                v.x, v.y = v.x * k, v.y * k
                changed = true
            end
            if v.z > upcap then v.z = upcap changed = true end
            if changed then p:SetVelocity(v) end
            local av = p:GetAngleVelocity()
            if av:LengthSqr() > 1400 * 1400 then
                p:AddAngleVelocity(av:GetNormalized() * 1400 - av)
            end
        end
    end
end

-- The neck cut topples the body into a real stumble (hg_stumble controller):
-- the legs step under it, the player can steer a small cut a little, and the
-- floor animations wait until the body is actually down.
function NX.StartStumble(ply, st, rag, dur)
    if not (hg.StartRagdollStumble and IsValid(rag)) then return false end
    local dir = st.stumbleDir
    if not dir then
        local f = ply:GetAngles():Forward()
        dir = Vector(f.x, f.y, 0)
    end
    local steer
    if st.steerStumble then
        steer = function()
            if not IsValid(ply) or not ply:Alive() then return end
            local fw = (ply:KeyDown(IN_FORWARD) and 1 or 0) - (ply:KeyDown(IN_BACK) and 1 or 0)
            local sd = (ply:KeyDown(IN_MOVERIGHT) and 1 or 0) - (ply:KeyDown(IN_MOVELEFT) and 1 or 0)
            if fw == 0 and sd == 0 then return end
            local a = Angle(0, ply:EyeAngles().y, 0)
            return a:Forward() * fw + a:Right() * sd
        end
    end
    local ctrl = hg.StartRagdollStumble(rag, {
        time = dur,
        dir = dir,
        speed = st.stumbleSpeed or 95,
        steer = steer,
        onEnd = function()
            if IsValid(ply) and ply.ZC_Neck == st then NX.EndStumble(ply, st) end
        end,
    })
    if not IsValid(ctrl) then return false end
    st.stumblePending = true
    st.stumbleRag = rag
    st.stumbleRan = true
    st.stumbleStartAt = CurTime()
    return true
end

function NX.EndStumble(ply, st)
    if not st.stumblePending then return end
    st.stumblePending = nil
    st.fallTime = CurTime() -- the floor fight starts now
    -- the stumble already WAS the collapse: skip the slow-motion knee buckle
    if st.stumbleRan then st.smallPanic = false end
    if IsValid(st.stumbleRag) and hg.StopRagdollStumble then hg.StopRagdollStumble(st.stumbleRag) end
    st.stumbleRag = nil
    if st.postureDeath and not st.postureDeathStarted then st.postureDeathAt = CurTime() + 0.2 end
end

local function Pull(p, target, blend, gain, maxSpeed)
    local want = (target - p:GetPos()) * gain
    if want:LengthSqr() > maxSpeed * maxSpeed then want = want:GetNormalized() * maxSpeed end
    p:Wake()
    p:SetVelocity(LerpVector(Blend(blend), p:GetVelocity(), curBase + want))
end

local function HoldNeck(st, grip, weights)
    local neck = LerpVector(0.3, st.head:GetPos(), st.spine:GetPos())
    for i, hand in ipairs(st.hands) do
        local g = grip * (weights and weights[i] or 1)
        if g > 0 then
            local want = (neck - hand:GetPos()) * 18
            if want:LengthSqr() > 300 * 300 then want = want:GetNormalized() * 300 end
            hand:Wake()
            hand:SetVelocity(LerpVector(Blend(0.45 * g), hand:GetVelocity(), curBase + want))
        end
    end
end

local function ReachArm(st, i, now, strength, ease, dir, dist)
    local hand, fore, upper = st.hands[i], st.fore[i], st.upper[i]
    local shoulder = upper and upper:GetPos() or hand:GetPos()
    local weak = 0.4 + 0.6 * strength
    local tremble = Vector(
        math.sin(now * 11 + i * 2.1), math.sin(now * 9.3 + i), math.sin(now * 13.7 + i * 0.7)) * 3
    local target = shoulder + dir * dist + tremble
    if fore then Pull(fore, LerpVector(0.5, shoulder, target), 0.25 * ease * weak, 10, 220) end
    Pull(hand, target, 0.35 * ease * weak, 10, 220)
end

local function SwimArm(st, i, phase, amp, up, fwd)
    local hand, fore, upper = st.hands[i], st.fore[i], st.upper[i]
    if not (hand and upper) then return end
    local ang = phase * CFG.SWIM_ARM_RATE + (i == 2 and math.pi or 0)
    local ring = up * math.cos(ang) + fwd * math.sin(ang)
    local target = upper:GetPos() + up * 10 + ring * (CFG.SWIM_ARM_R * amp)
    if fore then Pull(fore, LerpVector(0.5, upper:GetPos(), target), 0.3, 10, 380) end
    Pull(hand, target, 0.4, 10, 380)
end

-- ===== fingers =====
local function SetupFingers(st, ent)
    st.fingers, st.fingerCur = {}, 0
    for _, side in ipairs({ "R", "L" }) do
        for _, f in ipairs(FINGERS) do
            local bone = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
            if bone then
                table.insert(st.fingers, {
                    bone = bone, side = side, scale = f[2],
                    thumb = f[3] or false, ph = math.Rand(0, 6.28),
                })
            end
        end
    end
end

local function UpdateFingers(st, ent, amount, now, dt)
    if not st.fingers then return end
    dt = math.Clamp(dt or 0.03, 0.001, 0.2)

    local age = math.max(0, now - (st.start or now))
    -- Fast at first (the hand snaps onto the throat), then it slows down
    -- quickly into slow, tired squeezes. No per-finger random noise.
    local rate = 1.1 + 4.8 * math.exp(-age / 2.2)
    local strength = math.Clamp(1 - age / 16, 0.20, 1) *
        math.Clamp(amount, 0, 1.2)
    st.gripPhase = (st.gripPhase or 0) + dt * rate * math.pi * 2

    local clenchWave = 0.5 + 0.5 * math.sin(st.gripPhase)
    local slowSqueeze = 0.5 + 0.5 * math.sin(st.gripPhase * 0.5 + 0.8)
    local clench = math.Clamp((0.22 + 0.78 * clenchWave) *
        (0.85 + 0.15 * slowSqueeze) * strength, 0, 1.15)
    local slack = math.Clamp(1 - strength, 0, 1)

    local sideCount = { R = 0, L = 0 }
    for i, f in ipairs(st.fingers) do
        -- the fingers wrap one after another, a tiny lag each, so it reads
        -- as a hand closing around the throat instead of ten separate twitches.
        -- Both hands use the same order so they clench together.
        sideCount[f.side] = (sideCount[f.side] or 0) + 1
        local lag = (sideCount[f.side] - 1) * 0.04
        local wave = 0.5 + 0.5 * math.sin(st.gripPhase - lag)
        local target = (0.30 + 0.70 * wave) * clench
        target = target * (1 - 0.55 * slack)
        if f.thumb then target = target * 0.72 end

        f.cur = Lerp(1 - math.exp(-dt * 12), f.cur or 0,
            math.Clamp(target, 0, 1.2))
        local cfgAngle = f.thumb and CFG.THUMB_CURL[f.side]
            or CFG.FINGER_CURL[f.side]
        local scale = f.thumb and CFG.THUMB_SCALE or f.scale
        -- barely-there human tremor, not a spasm
        local tremor = 1 + 0.025 * math.sin(now * 7.5 + i * 1.3)
        local curl = math.Clamp(f.cur * scale * 1.15 * tremor, 0, 1.3)
        ent:ManipulateBoneAngles(f.bone, cfgAngle * curl)
    end
end

-- ===== torso mass =====
local function SetTorsoMass(st, mult)
    if not (st.spine and st.pelvis and st.baseSpine) then return end
    if not (IsValid(st.spine) and IsValid(st.pelvis)) then return end
    if st.massMult and math.abs(st.massMult - mult) < 0.25 then return end
    st.massMult = mult
    st.spine:SetMass(st.baseSpine * mult)
    st.pelvis:SetMass(st.basePelvis * mult)
end

local function RestoreMass(st)
    if not st then return end
    if st.spine and IsValid(st.spine) and st.baseSpine then st.spine:SetMass(st.baseSpine) end
    if st.pelvis and IsValid(st.pelvis) and st.basePelvis then st.pelvis:SetMass(st.basePelvis) end
    st.massMult = 1
end

local function GroundBelow(rag, ply, pos, dist)
    local tr = util.TraceLine({
        start = pos,
        endpos = pos - Vector(0, 0, dist),
        filter = { rag, ply },
    })
    return tr.Hit
end

-- height of the water surface above a point (nil when there is none)
local function WaterSurface(pos)
    local tr = util.TraceLine({
        start = pos + Vector(0, 0, 96),
        endpos = pos - Vector(0, 0, 96),
        mask = MASK_WATER,
    })
    if tr.Hit then return tr.HitPos.z end
end

-- ===== body frame =====
local function RawFrame(st, rag)
    local pelvisPos = st.pelvis:GetPos()
    local up, fwd
    local m = st.spineBone and rag:GetBoneMatrix(st.spineBone)
    if m then
        local a = m:GetAngles()
        up = a:Forward()
        fwd = -a:Right()
    else
        up = st.spine:GetPos() - pelvisPos
        fwd = Vector(1, 0, 0)
    end
    if up:LengthSqr() < 0.01 then up = Vector(0, 0, 1) end
    up:Normalize()
    fwd = fwd - up * fwd:Dot(up)
    if fwd:LengthSqr() < 0.01 then fwd = Vector(1, 0, 0) end
    fwd:Normalize()
    return pelvisPos, up, fwd
end

local function GetFrame(st, rag)
    local pelvisPos, up, fwd = RawFrame(st, rag)
    if st.flip then fwd = -fwd end
    return pelvisPos, up, fwd
end

local function LegPose(hip, up, fwd, t)
    local down = -up
    local a = math.rad(Lerp(t, CFG.LEG_EXTEND, CFG.LEG_TUCK))
    local g = a - math.rad(Lerp(t, 5, CFG.KNEE_BEND))
    local knee = hip + (down * math.cos(a) + fwd * math.sin(a)) * CFG.LEG_L1
    local foot = knee + (down * math.cos(g) + fwd * math.sin(g)) * CFG.LEG_L2
    return knee, foot
end

-- one leg riding the bike: knee comes into the chest, then extends
local function Cycle(f, phase, amp, curl, pelvisPos, up, fwd, chest, swim, bicycle, floorZ, down)
    local hip = pelvisPos
    if f.thigh then
        local lat = f.thigh:GetPos() - pelvisPos
        lat = lat - up * lat:Dot(up) - fwd * lat:Dot(fwd)
        hip = pelvisPos + lat
    end

    local ang = phase + f.phase
    local t = 0.5 - 0.5 * math.cos(ang)
    if swim then t = 0.05 + 0.25 * t end
    t = math.Clamp(t * amp, 0, 1)

    local knee, foot = LegPose(hip, up, fwd, t)
    if bicycle then
        -- Feet trace opposite circles in the body's forward/up plane.
        -- The sine component separates extension from recovery on each turn.
        local size = math.Clamp(amp, 0, 1)
        -- Occasionally the same bicycle stroke is aimed lower, toward the
        -- floor: keep the shape, just drop the circle and shorten the reach.
        local fwdMul = down and 0.7 or 1
        local downShift = down and 9 or 0
        foot = hip + up * (-12 + 12 * math.cos(ang) - downShift) * size
            + fwd * (18 + 13 * math.sin(ang)) * fwdMul * size - up * 32 * (1 - size)
        -- Two equal leg segments; choose the knee on the forward side.
        local delta = foot - hip
        local distance = math.Clamp(delta:Length(), 0.1, CFG.LEG_L1 + CFG.LEG_L2 - 0.1)
        local axis = delta:GetNormalized()
        foot = hip + axis * distance
        local bend = fwd - axis * fwd:Dot(axis)
        if bend:LengthSqr() < 0.01 then bend = up - axis * up:Dot(axis) end
        bend:Normalize()
        local along = (CFG.LEG_L1 ^ 2 - CFG.LEG_L2 ^ 2 + distance ^ 2) / (2 * distance)
        knee = hip + axis * along + bend * math.sqrt(math.max(CFG.LEG_L1 ^ 2 - along ^ 2, 0))
    end
    -- on the floor: drive the foot DOWN into the ground on the power half of
    -- the stroke instead of waving it in the air above the body
    if floorZ then
        local down = math.max(0, math.sin(ang)) * math.Clamp(amp, 0, 1)
        if down > 0 and foot.z > floorZ + 2 then
            foot = Vector(foot.x, foot.y, Lerp(down * 0.8, foot.z, floorZ + 2))
        end
        -- never let the stroke push the leg through the floor: the foot
        -- scrapes along it instead
        if foot.z < floorZ + 3 then foot.z = floorZ + 3 end
    end

    local thigh = LerpVector(0.5, hip, knee)
    local calf = LerpVector(0.5, knee, foot)

    if curl > 0 then
        local toChest = chest - pelvisPos
        foot = LerpVector(curl, foot, pelvisPos + toChest * 0.2) + fwd * math.sin(ang) * 3 * curl
        calf = LerpVector(curl, calf, pelvisPos + toChest * 0.5)
        thigh = LerpVector(curl, thigh, chest)
    end

    local gain = bicycle and CFG.BICYCLE_GAIN or CFG.PEDAL_GAIN
    local vmax = bicycle and CFG.BICYCLE_MAX or CFG.PEDAL_MAX
    if f.foot then Pull(f.foot, foot, 0.5, gain, vmax) end
    if f.calf and f.calf ~= f.foot then Pull(f.calf, calf, 0.35, gain, vmax) end
    if f.thigh then Pull(f.thigh, thigh, 0.25, gain, vmax) end
end

-- a roll is a deliberate, stronger A/D hold: the body turns smoothly to one
-- side, and the next roll goes the other way (like holding A, then D)
local function RollOver(st, up, fwd, violence, sign)
    local press = st.press
    local s = (sign or 1) < 0 and -1 or 1
    press.side = s
    press.hold = math.Rand(1.3, 2.0)
    press.holdFrom = CurTime()
    press.keyL, press.keyR = s < 0, s > 0
    press.switchAt = CurTime() + press.hold
    st.rollBoost = CurTime() + press.hold
end

-- feet buck up while the body crashes down
local function Buck(st, now, amount)
    -- Only while the body is really still going down. Once it is resting on
    -- the floor this upward kick would vault the whole ragdoll off the ground.
    local since = now - (st.fallTime or now)
    if not st.air and since > 0.45 then return end

    for _, f in ipairs(st.feet) do
        local a = since * CFG.BUCK_RATE * math.pi * 2 + f.phase
        local k = math.max(0, math.sin(a)) * amount
        if k > 0 and f.foot then
            f.foot:Wake()
            local v = f.foot:GetVelocity()
            local up = CFG.BUCK_SPEED * k
            if not st.air then up = math.min(up, CFG.MAX_UP_SPEED) end
            f.foot:SetVelocity(Vector(v.x, v.y, curBase.z + up))
        end
    end
end

-- ===== simulated "A"/"D" =====
-- Slow, back-to-back holds: LEFT for a moment, then RIGHT, then LEFT again.
-- (The old code flipped the keys at random every 0.15-0.8 s, which read as
-- twitching instead of a body fighting to turn over.)
local function PressSim(st, up, fwd, now, forceMul, slideMul)
    local press = st.press
    if now >= (press.switchAt or 0) then
        if press.side == nil then
            press.side = math.random() < 0.5 and -1 or 1
        else
            press.side = -press.side
        end
        press.hold = math.Rand(1.1, 2.0)
        press.holdFrom = now
        press.keyL, press.keyR = press.side < 0, press.side > 0
        press.switchAt = now + press.hold
    end

    -- ease the push in and out so the turn looks animated, not stepped
    local hold = press.hold or 1
    local phase = math.Clamp((now - (press.holdFrom or now)) / hold, 0, 1)
    local env = Smooth(math.min(phase / 0.28, (1 - phase) / 0.28))
    press.env = Lerp(Blend(0.15), press.env or 0, env)

    -- slideMul: how much sideways PUSH the "keys" are allowed while the body is
    -- already lying on the floor. On the floor the point is TURNING, not
    -- translating across the map, so callers pass a small value here.
    slideMul = slideMul or 1

    local boost = (st.rollBoost and now < st.rollBoost) and 1.8 or 1
    local scale = CFG.PRESS_FORCE * forceMul * boost * (CFG.TICK / 0.05) * slideMul * press.env
    local side = up:Cross(fwd)
    side:Normalize()
    local torque = CFG.PRESS_TORQUE * forceMul * boost * (CFG.TICK / 0.05) * press.env

    local pressing = false
    local spinCap = 60 -- degrees/sec: one slow, visible turn - never a spin
    if press.keyL and not press.keyR then
        if IsValid(st.pelvis) then st.pelvis:AddVelocity(side * -scale) end
        if IsValid(st.spine) then st.spine:AddVelocity(side * -scale * 0.6) end
        if IsValid(st.spine) and st.spine:GetAngleVelocity():Dot(up) > -spinCap then
            st.spine:AddAngleVelocity(up * -torque)
        end
        pressing = true
    elseif press.keyR and not press.keyL then
        if IsValid(st.pelvis) then st.pelvis:AddVelocity(side * scale) end
        if IsValid(st.spine) then st.spine:AddVelocity(side * scale * 0.6) end
        if IsValid(st.spine) and st.spine:GetAngleVelocity():Dot(up) < spinCap then
            st.spine:AddAngleVelocity(up * torque)
        end
        pressing = true
    elseif press.keyL and press.keyR then
        if IsValid(st.pelvis) then st.pelvis:AddVelocity(VectorRand() * scale * 0.25) end
    end
    return pressing
end

-- ===== the drop: only once collapsed, and nicer than vanilla =====
local function GentleDrop(ply, st)
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return end
    -- bare hands are not a droppable item
    local cls = wep:GetClass()
    if cls == "weapon_hands_sh" or string.find(cls, "hands", 1, true) or string.find(cls, "fists", 1, true) then
        return
    end
    if wep.RemoveFake then pcall(wep.RemoveFake, wep) end

    local handPos, handVel
    local hand = st.hands and st.hands[1]
    if hand and IsValid(hand) then
        handPos, handVel = hand:GetPos(), hand:GetVelocity()
    end

    ply:DropWeapon(wep, nil, Vector(0, 0, 0))
    timer.Simple(0, function()
        if not IsValid(wep) then return end
        if handPos then wep:SetPos(handPos) end
        local phys = wep:GetPhysicsObject()
        if IsValid(phys) then
            phys:SetVelocity((handVel or Vector(0, 0, 0)) * 0.2)
            phys:SetAngleVelocityInstantaneous(VectorRand() * 30)
        end
    end)
end

-- ===== blood =====
local function NeckSprayDir(ent, wound)
    local bone = ent:LookupBone(wound[4])
    if not bone then return VectorRand() * 20 end
    local _, ang = ent:GetBonePosition(bone)
    local len = wound[6]:Length()
    local _, a = LocalToWorld(Vector(0, 0, 0), wound[6]:Angle(), Vector(0, 0, 0), ang)
    return -a:Forward() * len
end

-- hg.organism.BloodDroplet2 only fires a server hook (abnormalty tracking);
-- it draws nothing. Every spurt is also queued here and sent to clients once
-- per tick as visible arterial droplets leaving the neck (ZC_NeckSpurt).
local spurtQueue = {}

local function FlushSpurts()
    for ply, q in pairs(spurtQueue) do
        spurtQueue[ply] = nil
        if IsValid(ply) and IsValid(q.ent) and #q.vels > 0 then
            local n = math.min(#q.vels, 63)
            net.Start("ZC_NeckSpurt")
            net.WriteEntity(q.ent)
            net.WriteString(q.bone or CFG.NECK_BONE)
            net.WriteVector(q.pos)
            net.WriteUInt(n, 6)
            for i = 1, n do net.WriteVector(q.vels[i]) end
            net.Broadcast()
        end
    end
end

local function Droplet(ply, org, wound, vel)
    if hg and hg.organism and hg.organism.BloodDroplet2 then
        pcall(hg.organism.BloodDroplet2, ply, org, wound, vel, true)
    end
    if not IsValid(ply) or not isvector(vel) then return end

    local q = spurtQueue[ply]
    if not q then
        local ent = Ent(ply)
        if not IsValid(ent) then ent = ply end
        q = { ent = ent, bone = wound and wound[4] or CFG.NECK_BONE, pos = NeckFront(ent) or NeckPos(ent), vels = {} }
        spurtQueue[ply] = q
        timer.Simple(0, FlushSpurts)
    end
    q.vels[#q.vels + 1] = vel
end

-- A cloud of blood mist that follows the owner's head (or neck) and then drifts
-- off with the wind. The only sender of ZC_NeckCloud: the skull crack
-- (sv_bone), the cracked-skull hits (sv_input) and the curb stomp use it too.
-- owner: the organism's owner (player, NPC or ragdoll), not the current body,
-- so the client can follow it into a fake or death ragdoll.
-- kind (NX.MIST_STYLES): 0 light, 1 neck, 2 heavy blow, 3 bullet, 4 crushed;
-- left out it follows from the size.
function hg.BloodMist(owner, pos, dir, size, neck, kind)
    if not isvector(pos) then return end
    dir = isvector(dir) and dir:GetNormalized() or vector_up
    if dir:IsZero() then dir = vector_up end
    net.Start("ZC_NeckCloud")
    net.WriteEntity(IsValid(owner) and owner or NULL)
    net.WriteBool(neck and true or false)
    net.WriteVector(pos)
    net.WriteNormal(dir)
    net.WriteUInt(math.Clamp(math.floor(size), 1, 31), 5)
    net.WriteBool(bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER)
    net.WriteUInt(kind or (neck and 1) or (size >= 18 and 4) or (size >= 12 and 2) or 0, 3)
    net.SendPVS(pos)
end

-- first cut: violent burst of ZCity arterial droplets straight from the neck
local function NeckFountain(ply, st, sev, bullet)
    local ent = Ent(ply)
    local org = ply.organism
    local w = FindArtery(org)
    if not w then return end

    local base = NeckSprayDir(ent, w)
    if base:LengthSqr() < 0.01 then base = Vector(0, 0, 25) end
    local carry = ent:GetVelocity()

    local n = (CFG.BURST_BASE + CFG.BURST_PER_SEV * sev) * (bullet and 1.3 or 1)
    for i = 1, math.floor(n) do
        Droplet(ply, org, w, carry + base * math.Rand(0.7, 1.5) + VectorRand() * base:Length() * 0.35)
    end
    -- a small cloud of blood mist where the artery opens
    local at = NeckPos(ent)
    if at then
        hg.BloodMist(ply, at, base, 8 + 8 * (sev or 0.5), true)
    end
end

-- heavy spurting during the first second, fading out
local function BloodBurst(ply, st, org, now, dt)
    local t = now - st.start
    if t >= CFG.BURST_TIME then return end

    local profile = st.profile
    local k = 1 - t / CFG.BURST_TIME
    -- bursts: quick pulses, matching the heartbeat rhythm
    k = k * (0.25 + 0.75 * math.abs(math.sin(t * 13)))

    st.burstAcc = (st.burstAcc or 0) + profile.sprayMult * 60 * k * dt
    local n = math.floor(st.burstAcc)
    if n <= 0 then return end
    st.burstAcc = st.burstAcc - n

    local w = FindArtery(org)
    if not w then return end
    local ent = Ent(ply)
    local base = NeckSprayDir(ent, w)
    local carry = ent:GetVelocity()
    for i = 1, n do
        Droplet(ply, org, w, carry + base * math.Rand(0.6, 1.4) + VectorRand() * base:Length() * 0.4)
    end
end

-- blood only pumps during the first part of each heartbeat
local function PulseGate(org, now, bpm, ph, duty)
    if ph < duty then return end
    local untilBeat = (1 - ph) * 60 / bpm
    for _, w in ipairs(org.arterialwounds) do
        if w[7] == "arteria" then
            w[5] = math.max(w[5], now + untilBeat)
        end
    end
end

-- ===== sound / thought / voice =====
local function Female(ply)
    if ThatPlyIsFemale then
        local ok, res = pcall(ThatPlyIsFemale, ply)
        if ok then return res and true or false end
    end
    return false
end

local function PickSlashSound(gender)
    local list = SLASH_FILES[gender]
    if list and #list > 0 then return list[math.random(#list)] end

    -- file.Find can be unreliable for addon sound folders on some servers;
    -- fall back to the known names before using generic sounds.
    for _, snd in ipairs(KNOWN_SLASH_FILES[gender] or {}) do
        if not string.find(snd, "  ", 1, true)
            and file.Exists("sound/" .. snd, "GAME") then
            return snd
        end
    end

    local fallbacks = FALLBACK_SOUNDS[gender] or FALLBACK_SOUNDS.male
    for _, snd in ipairs(fallbacks) do
        if file.Exists("sound/" .. snd, "GAME") then return snd end
    end
    return fallbacks[1]
end

-- victim voice: played on the clients as a 3D sound that follows the body
-- (standing player -> fake ragdoll -> death ragdoll), see ZC_NeckVoice
local function SendVoice(ply, path, level, pitch)
    if not IsValid(ply) then return end
    -- an unconscious or dead victim makes no neck-slash sounds at all
    if path and (not ply:Alive() or (ply.organism and ply.organism.otrub)) then return end
    net.Start("ZC_NeckVoice")
    net.WriteEntity(ply)
    net.WriteString(path or "")
    net.WriteUInt(math.Clamp(pitch or 100, 1, 255), 8)
    net.WriteUInt(math.Clamp(level or 75, 1, 255), 8)
    net.WriteBool(path == nil)
    net.Broadcast()
end

local function PlaySlashSound(ply, outAtSlash)
    if outAtSlash then return end -- slashed while already out: SILENT
    local snd = PickSlashSound(Female(ply) and "female" or "male")
    if not snd then return end
    local ent = Ent(ply)
    if not IsValid(ent) then return end
    local pitch = math.random(94, 106)
    SendVoice(ply, snd, 75, pitch)

    -- remember it, so a death mid-scream can cut it off instantly
    local st = IsValid(ply) and ply.ZC_Neck
    if st then
        st.slashSoundEnt = ent
        st.slashSoundPath = snd
    end
end

local function Say(ply, text)
    if not text or not IsValid(ply) then return end
    if ply.Notify then
        -- delay 0: ZCity locks the key for `delay` seconds, so 6 made every
        -- thought after the first one vanish; showTime 1 makes the line appear
        -- right away instead of 6 s later. msgKey nil = the text itself.
        pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(255, 70, 70, 255))
    else
        ply:PrintMessage(HUD_PRINTCENTER, text)
    end
end

local function PickThought(ply, list)
    if not list or #list == 0 then return end
    local st = IsValid(ply) and ply.ZC_Neck
    local last = st and st.lastThought or (IsValid(ply) and ply.ZC_LastThought) or nil
    local text
    for _ = 1, 5 do
        text = list[math.random(#list)]
        if text ~= last then break end
    end
    if st then
        st.lastThought = text
    elseif IsValid(ply) then
        ply.ZC_LastThought = text
    end
    Say(ply, text)
end

local function Think(ply, stage, profile)
    local st = IsValid(ply) and ply.ZC_Neck
    -- A suicide keeps its own voice, but follows the body: standing, falling,
    -- down, fading, drowning, or briefly wired on adrenaline.
    if st and st.suicide then
        if stage == "water" then stage = "suicideWater"
        elseif stage == "vomit" then stage = "suicideVomit"
        elseif stage == "fade" then stage = "suicideFade"
        elseif stage == "air" or stage == "fall" then stage = "suicideFall"
        elseif stage == "floor" or stage == "floorSmall" or stage == "floorSevere"
            or stage == "help" then stage = "suicideFloor"
        elseif stage == "adrenaline" then stage = "suicideAdrenaline"
        elseif stage ~= "suicideStand" and stage ~= "suicideFall"
            and stage ~= "suicideFloor" and stage ~= "suicideFade"
            and stage ~= "suicideWater" and stage ~= "suicideVomit"
            and stage ~= "suicideAdrenaline" then
            stage = "suicideStand"
        end
    end
    local list
    if stage == "slash" and profile then
        list = (profile.name == "small" and THOUGHTS.slash.small)
            or (profile.name == "large" and THOUGHTS.slash.large)
            or THOUGHTS.slash.normal
    elseif stage == "suicideStand" and st and st.suicide and not st.suicideCutSaid then
        -- the old ZCity artery line must not be the first thing they hear about
        -- their own cut: replace it with what they are actually thinking
        st.suicideCutSaid = true
        list = THOUGHTS.suicideCut
    elseif stage == "floor" and profile and profile.name ~= "small" then
        list = THOUGHTS.floorSevere
    else
        list = THOUGHTS[stage]
    end
    if not list then
        list = (st and st.suicide and THOUGHTS.suicideStand) or THOUGHTS.stumble
    end
    PickThought(ply, list)
end

-- Pick the exact thought set from the body's current situation. A suicide is
-- allowed to interrupt the normal severity buckets, but only with the suicide
-- sub-stage that matches what is happening.
local function ThoughtStage(st, profile, org, now)
    if st.drowning then return "water" end
    local adrenaline = (org and org.adrenaline) or 0
    local fallWindow = (profile and profile.fallDuration) or 2
    -- Once the small-cut balance is lost, the body drops fast; do not keep
    -- narrating a slow fall after it has already hit the floor.
    if st.smallCalm and st.balanceBroken then fallWindow = math.min(fallWindow, 0.8) end
    if st.suicide then
        if st.air then return "suicideFall" end
        if not st.fallen then
            if adrenaline >= 1.5 and not st.adrenalineSaid then return "suicideAdrenaline" end
            return "suicideStand"
        end
        if not st.fallTime then return "suicideFall" end
        if st.reach and st.reach.helper and st.reach.began then return "suicideFloor" end
        if org and org.blood < 3200 then return "suicideFade" end
        if st.fallTime and (now - st.fallTime) < fallWindow then
            return "suicideFall"
        end
        if adrenaline >= 1.5 and not st.adrenalineSaid then return "suicideAdrenaline" end
        return "suicideFloor"
    end
    if st.air then return "air" end
    if not st.fallen then
        if adrenaline >= 1.5 and not st.adrenalineSaid then return "adrenaline" end
        if st.smallCalm or (profile and profile.name == "small") then return "balance" end
        return "stumble"
    end
    if not st.fallTime then return "fall" end
    if st.reach and st.reach.helper and st.reach.began then return "help" end
    if org and org.blood < 3200 then return "fade" end
    if adrenaline >= 1.5 and not st.adrenalineSaid then return "adrenaline" end
    if profile and profile.name == "small" then return "floorSmall" end
    return "floorSevere"
end

-- Force a blood spray out of the head/mouth. ZCity's own Vomit skips the
-- particles when the body is face-down or wearing a face covering, which is
-- exactly when a neck-slash victim is lying on the floor.
local function MouthBloodSpray(ply, ent)
    if not IsValid(ply) or not IsValid(ent) then return false end

    local bon = "ValveBiped.Bip01_Head1"
    local bone = ent:LookupBone(bon)
    local mat = bone and ent:GetBoneMatrix(bone)
    if not mat then return false end

    local org = ply.organism
    local ang = mat:GetAngles()
    local pulse = tonumber(org and org.pulse) or 70
    local power = math.Clamp(pulse / 70, 0.7, 1.5)

    -- same convention as ZCity (head Right points out of the mouth)
    local pos = mat:GetTranslation() + ang:Right() * 6 + ang:Forward() * 1
    local dir = ang:Right() * (2.2 * power) + ang:Forward() * 0.6 + Vector(0, 0, 0.35)

    pcall(util.AddNetworkString, "bloodsquirt2")
    net.Start("bloodsquirt2")
    net.WriteEntity(ent)
    net.WriteString(bon)
    net.WriteMatrix(mat)
    net.WriteVector(pos)
    net.WriteVector(dir)
    net.Broadcast()
    return true
end

local VOMIT_SOUNDS = {
    "vomit/vomit5.mp3",
    "zcitysnd/real_sonar/male_cough1.mp3",
    "zcitysnd/real_sonar/female_cough1.mp3",
    "ambient/voices/cough1.wav",
    "ambient/voices/cough2.wav",
    "ambient/voices/cough3.wav",
    "ambient/voices/cough4.wav",
}
local vomitSoundPath

local function PlayVomitSound(ent)
    if not IsValid(ent) then return end
    if not vomitSoundPath then
        for _, snd in ipairs(VOMIT_SOUNDS) do
            if file.Exists("sound/" .. snd, "GAME") then
                vomitSoundPath = snd
                break
            end
        end
    end
    local path = vomitSoundPath or "ambient/voices/cough1.wav"
    local owner = ent:IsPlayer() and ent or nil
    if not owner and IsValid(ent.ply) and ent.ply:IsPlayer() then owner = ent.ply end
    if not owner and ent:IsRagdoll() then
        local p = ent:GetNWEntity("ply")
        if IsValid(p) and p:IsPlayer() then owner = p end
    end
    if owner then
        SendVoice(owner, path, 75, math.random(96, 104))
    else
        EmitBypass(ent, path, 75, math.random(96, 104))
    end
end

-- ===== chat =====
-- A slit neck turns typed chat into wet choking instead of words.
local CHOKE_PARTS = {
    "gh", "kh", "hk", "hrk", "kuh", "guh", "hck", "khh",
    "ckh", "ghk", "hurk", "kgh", "ugh", "hh", "kk", "gkh", "khr",
}

local function ChokeChat()
    local n = math.random(3, 6)
    local out = {}
    for i = 1, n do
        out[#out + 1] = CHOKE_PARTS[math.random(#CHOKE_PARTS)]
        if i < n then
            out[#out + 1] = (math.random() < 0.6) and "..." or " "
        end
    end
    local text = table.concat(out)
    if math.random() < 0.5 then text = text .. "..." end
    return text
end

hook.Add("HG_PlayerSay", "ZC_NeckChokeChat", function(ply, txtTbl, text)
    if not IsValid(ply) or not ply:Alive() then return end
    if not ply.ZC_Neck then return end
    if type(text) ~= "string" or text == "" then return end

    -- let console/chat commands through; only actual speech is choked
    local first = string.sub(text, 1, 1)
    if first == "/" or first == "!" then return end

    if type(txtTbl) == "table" then
        -- Other ZCity chat filters (oxygen, furrify, etc.) may run before or
        -- after this hook, so pin the choking line: reads return it and later
        -- writes are ignored.
        local choke = ChokeChat()
        txtTbl[1] = nil
        setmetatable(txtTbl, {
            __index = function() return choke end,
            __newindex = function() end,
        })
    end
end)

local function DoVomit(ply)
    if not IsValid(ply) then return end
    local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
    -- always play the vomit sound (bypass the neck-slash sound suppression,
    -- which otherwise filters out every "vomit/" path)
    PlayVomitSound(ent)
    -- reduce blood
    if ply.organism then
        ply.organism.blood = math.max((ply.organism.blood or 0) - 200, 0)
    end

    local bone = ent.LookupBone and ent:LookupBone("ValveBiped.Bip01_Head1")
    local mat = bone and ent.GetBoneMatrix and ent:GetBoneMatrix(bone)
    local onSpine = mat and mat:GetAngles():Right()[3] > 0.25
    local faceMask = false
    if ply.armors and ply.armors.face and hg and hg.armor and hg.armor.face then
        local armor = hg.armor.face[ply.armors.face]
        faceMask = armor and armor.voice_change and true or false
    end

    -- also call ZCity's Vomit if available
    local zcityVomit = false
    if hg and hg.organism and hg.organism.Vomit then
        local ok = pcall(hg.organism.Vomit, ply)
        zcityVomit = ok
    end

    -- ZCity skips its mouth spray when face-down or masked, so cover those
    -- cases ourselves (and the case where its Vomit errored/missing)
    if mat and (not zcityVomit or onSpine or faceMask) then
        MouthBloodSpray(ply, ent)
    end
end

-- voice bind while down: no talking, one bloody vomit per cooldown + thought
net.Receive("ZC_NeckVoicePress", function(_, ply)
    if not IsValid(ply) then return end
    local st = ply.ZC_Neck
    if not st or not ply:Alive() then return end
    -- out cold: no sound, no vomit
    if st.out or (ply.organism and ply.organism.otrub) then return end

    local now = CurTime()
    if now < (st.nextVomit or 0) then return end
    st.nextVomit = now + CFG.VOMIT_COOLDOWN

    DoVomit(ply)
    Think(ply, "vomit", st.profile)
    st.thoughtStage = "vomit"
    st.lastStageThought = now
    st.nextThought = now + math.Rand(CFG.THOUGHT_MIN, CFG.THOUGHT_MAX)
    ply:ViewPunch(Angle(math.Rand(-3, 3), math.Rand(-3, 3), 0))
end)

-- (PlayerStartVoice only exists on the client: the client side catches a
-- transmission that slipped past the bind and sends ZC_NeckVoicePress.)

-- ===== net =====
local function SendState(ply, active, blood, bpm, out, sev)
    net.Start("ZC_NeckState")
    net.WriteBool(active)
    net.WriteUInt(math.Round(math.Clamp(blood / 5000, 0, 1) * 255), 8)
    net.WriteUInt(math.Clamp(math.floor(bpm), 0, 1023), 10)
    net.WriteBool(out)
    net.WriteUInt(math.Round(math.Clamp(sev or 0.5, 0, 1) * 255), 8)
    net.Send(ply)
end

local function SendMusic(ply, on, path)
    net.Start("ZC_NeckMusic")
    net.WriteBool(on)
    net.WriteString(path or "")
    net.Send(ply)
end

-- hard stop (death mid-slice): no fade, no tail
local function SendMusicStopNow(ply)
    if not IsValid(ply) then return end
    net.Start("ZC_NeckMusicStop")
    net.Send(ply)
end

-- cut the one-shot scream too, on whatever entity it was played from
local function StopSlashSound(ply, st, delay)
    if not st or not st.slashSoundPath then return end
    local ent, path = st.slashSoundEnt, st.slashSoundPath
    st.slashSoundEnt = nil
    st.slashSoundPath = nil

    local function stopNow()
        if IsValid(ent) then pcall(ent.StopSound, ent, path) end
        if IsValid(ply) then pcall(ply.StopSound, ply, path) end
        -- the client-side following voice
        if IsValid(ply) then SendVoice(ply, nil) end
    end

    if delay and delay > 0 then
        timer.Simple(delay, stopNow)
    else
        stopNow()
    end
end

-- tells the victim's client that everything is over (screen).
-- Safe to call any time, even twice, even if the effect was never running.
-- NOTE: the song is deliberately NOT stopped here: only death or going
-- unconscious may stop it, so a state cleanup while alive can't restart it.
local function ClearClient(ply)
    if not IsValid(ply) then return end
    SendState(ply, false, 5000, 70, false, 0)
end

local function Cosmetics(ply, st, now, painFrac, out)
    local ent = Ent(ply)
    if st.bodyEnt ~= ent then
        st.bodyEnt = ent
        SetupFingers(st, ent)
    end

    -- fingers only clench on the floor (ragdolled) -- never while standing
    local onFloor = IsValid(ply.FakeRagdoll) or st.fallen
    if not onFloor then return end
    if st.fingersDone then return end
    st.fingersDone = true
    -- one clench, then they stay put (no continuous pulsing)
    UpdateFingers(st, ent, out and 0.08 or (0.78 + 0.42 * painFrac), now, 0.2)
end

local function FindHelper(ply)
    local best, bestD
    local from = Ent(ply):GetPos()
    for _, other in ipairs(player.GetAll()) do
        if other ~= ply and other:Alive() then
            local d = Ent(other):GetPos():Distance(from)
            if d <= CFG.HELP_DIST and (not bestD or d < bestD) then best, bestD = other, d end
        end
    end
    return best
end

-- ===== small-cut panic =====
-- Upper-body gestures for the standing phase. Nil acts are filtered out so an
-- older GMod build without one of them does not break the table.
local PANIC_GESTURES = {}
local function AddPanicGesture(act)
    if act then table.insert(PANIC_GESTURES, act) end
end
-- clutching the throat / flinching only: the old wave, point and "disagree"
-- gestures looked like the victim was waving at people
AddPanicGesture(ACT_GMOD_GESTURE_COVER_MOUTH)
AddPanicGesture(ACT_GMOD_GESTURE_COVER_MOUTH)
AddPanicGesture(ACT_GMOD_GESTURE_FLINCH)

-- Player:SetVelocity ADDS to the current velocity (it is a push), so setting
-- an absolute velocity means pushing by the difference.
local function SetPlyVel(ply, want)
    if not IsValid(ply) then return end
    ply:SetVelocity(want - ply:GetVelocity())
end

local function ClearPanic(ply, st)
    if IsValid(ply) and ply.SetViewPunchAngles then
        pcall(ply.SetViewPunchAngles, ply, angle_zero)
    end
    -- the stagger stops owning the player's movement (StartCommand below)
    if SERVER and IsValid(ply) then
        ply:SetNWBool("ZC_NeckStagger", false)
        ply:SetNWVector("ZC_NeckStaggerVel", vector_origin)
        ply:SetNWFloat("ZC_NeckSpeedMul", 1)
    end
    if st then st.panic = nil end
end

-- A survivable hammer throat-cut should leave the victim wired rather than
-- helpless. This fills ZCity's adrenaline target directly, so it still works
-- when the natural adrenaline storage is empty.
local function AdrenalineBoost(ply, amount)
    local org = IsValid(ply) and ply.organism
    if not org then return end
    amount = amount or 2
    org.adrenaline = math.max(org.adrenaline or 0, math.min(amount, 2))
    org.adrenalineAdd = math.max(org.adrenalineAdd or 0, amount)
    org.fear = math.max(org.fear or 0, 1)
end

-- ZCity's ragdoll can hold a ledge/prop with its left hand (ragdoll.ConsLH).
-- A neck cut makes that grip fail shortly after the wound.
local function LetGoLeftHand(ply)
    local rag = IsValid(ply) and ply.FakeRagdoll
    if not IsValid(rag) then return false end
    local cons = rag.ConsLH
    if not IsValid(cons) then return false end
    cons:Remove()
    rag.ConsLH = nil
    rag.cooldownLH = CurTime() + 8.0 -- don't let the victim instantly re-grab
    for i = 1, 4 do
        local bone = rag:LookupBone("ValveBiped.Bip01_L_Finger" .. i .. "1")
        if bone then rag:ManipulateBoneAngles(bone, Angle(0, 0, 0)) end
    end
    return true
end

-- The victim is still a REAL player during the standing phase, so the legs are
-- driven by forced staggering and the arms by upper-body gestures. Every motion
-- here is scripted (sine waves and fixed beats), never random twitching.
-- Stagger before the collapse, for every victim still on their feet.
-- A lurching walk: uneven steps that drift and slowly turn, the body pulled
-- off balance one way and caught the other. It starts as a panicked lurch and
-- runs down as the legs go, until the knees buckle and the body topples in
-- the direction it was stumbling (st.stumbleDir, used by DoFall).
local function PanicStand(ply, st, now, dt)
    local t = now - (st.start or now)
    local p = st.panic
    if not p then
        local yaw = ply:GetAngles().y + math.Rand(-35, 35)
        p = {
            nextGesture = now + 0.15,
            nextView = 0,
            nextStep = now + 0.2,
            heading = yaw,            -- where the stagger is drifting
            turnRate = math.Rand(-40, 40),
            side = (math.random(2) == 1) and 1 or -1,
        }
        st.panic = p
    end

    -- how far through the standing phase (0 = just cut, 1 = legs gone)
    local len = (st.standUntil and st.standStart) and math.max(st.standUntil - st.standStart, 0.3) or 6
    local u = math.Clamp((now - (st.standStart or st.start or now)) / len, 0, 1)
    -- strength of the lurch: strong at first, legs failing at the end
    local k = (1 - u) ^ 0.7
    -- knees buckling during the last stretch
    local buckle = math.Clamp((u - 0.75) / 0.25, 0, 1)

    -- the drift slowly turns and changes its mind
    p.turnRate = math.Clamp(p.turnRate + math.Rand(-90, 90) * dt, -60, 60)
    p.heading = p.heading + p.turnRate * dt
    local hd = Angle(0, p.heading, 0)
    local fwd, right = hd:Forward(), hd:Right()

    -- The player keeps FULL control of their movement while standing (the
    -- old forced lurch walked them around the map). Only the head sways and
    -- the step rhythm is kept for that sway. The fall direction follows the
    -- way they are actually moving, or the way they face when still.
    if now >= (p.nextStep or 0) then
        p.side = -p.side
        local stepLen = math.Rand(0.38, 0.62) * (1 + buckle * 0.6)
        p.nextStep = now + stepLen
        p.stepStart = now
        p.stepLen = stepLen
    end
    local mv = ply:GetVelocity()
    mv.z = 0
    if mv:LengthSqr() > 400 then
        st.stumbleDir = mv:GetNormalized()
    else
        local f = ply:GetAngles():Forward()
        f.z = 0
        st.stumbleDir = f:LengthSqr() > 0.01 and f:GetNormalized() or fwd
    end
    -- legs going: they walk slower and slower (scaled, never driven)
    local slow = math.Clamp(1 - 0.55 * u - 0.25 * buckle, 0.25, 1)
    if p.lastSlow ~= slow and math.abs((p.lastSlow or 0) - slow) > 0.04 then
        p.lastSlow = slow
        ply:SetNWFloat("ZC_NeckSpeedMul", slow)
    end
    local _ = right -- (kept for the sway maths below)

    -- head: rolls with each step, sinks as the strength goes
    if now >= (p.nextView or 0) then
        p.nextView = now + 0.03
        local s = math.Clamp((now - (p.stepStart or now)) / (p.stepLen or 0.5), 0, 1)
        local sway = math.sin(s * math.pi) * (p.side or 1)
        local a = Angle(
            3 + math.sin(t * 2.4) * 1.5 * k + buckle * 14,  -- look down, then slump
            sway * 3.5 * k + math.sin(t * 0.9) * 2,
            sway * 6 * k + buckle * 8 * (p.side or 1))
        if ply.SetViewPunchAngles then
            pcall(ply.SetViewPunchAngles, ply, a)
        else
            ply:ViewPunch(Angle(a.p * 0.08, a.y * 0.08, 0))
        end
    end

    -- arms: keep clutching the throat, with the odd flinch
    if now >= (p.nextGesture or 0) then
        p.nextGesture = now + math.Rand(CFG.PANIC_GESTURE_MIN, CFG.PANIC_GESTURE_MAX)
        if #PANIC_GESTURES > 0 then
            local slot = GESTURE_SLOT_ATTACK_AND_RELOAD or 0
            local act = PANIC_GESTURES[math.random(#PANIC_GESTURES)]
            pcall(ply.AnimRestartGesture, ply, slot, act, true)
        end
    end
end

-- ZCity copies the player's velocity onto every ragdoll bone. For a small
-- slash that turns a stumble into a launch, so this strips horizontal and
-- upward motion while preserving a natural downward fall.
local function StopLaunch(ply, rag)
    if not IsValid(ply) then return end
    rag = rag or ply.FakeRagdoll or ply.RagdollDeath or ply:GetNWEntity("RagdollDeath")
    if not IsValid(rag) then return end
    for i = 0, rag:GetPhysicsObjectCount() - 1 do
        local p = rag:GetPhysicsObjectNum(i)
        if IsValid(p) then
            local v = p:GetVelocity()
            p:Wake()
            p:SetVelocity(Vector(v.x * 0.03, v.y * 0.03, math.min(v.z, 0)))
            p:SetAngleVelocity(p:GetAngleVelocity() * 0.22)
        end
    end
end

-- ===== random postures for ordinary neck cuts =====
-- Large cuts keep exactly the old bicycle/leg behaviour. Small cuts get the
-- dedicated slow pedal. Everything in between picks one of these and commits
-- to it, so the body has a readable "kind" of dying instead of a blur.
-- Every one of these holds the neck and kicks. "swim" (no floor damping, a
-- hand dragging the floor) slid the body across the map, "seizure" threw it
-- around with no damping at all, and "arch"/"curl" lay still: they are no
-- longer picked for an ordinary cut (the code for them stays).
local POSTURES = {
    "pedal", "pedal", "pedal", "backclutch", "clutch",
}

local function ApplyPosture(st, name)
    st.posture = name
    st.hedgehog = (name == "curl")
    st.swimPosture = (name == "swim")
    st.backPosture = (name == "backclutch")
    st.archPosture = (name == "arch")
    st.clutchPosture = (name == "clutch")
    st.seizurePosture = (name == "seizure")
    st.legsActive = (name == "pedal" or name == "swim" or name == "seizure"
        or name == "backclutch" or name == "clutch")
    st.postureStart = CurTime()
    if st.swimPosture then
        st.swimClutch = math.random(2)   -- one hand stays on the neck
        st.swimLegNext = 0
        st.swimLegTuck = 0.5
    end
end

-- ===== priority over brain-driven posturing =====
-- A neck cut owns the body while it runs. Brain-damage postures, seizures and
-- their stiffening all drive the same fake ragdoll, so they must be claimed
-- away from the other systems instead of fighting the procedural neck pose.
-- The timestamp is kept after the effect ends: ZCity may clear the state just
-- before it builds the final ragdoll, and that corpse must not posture either.
local PRIORITY_GRACE = 3

local function NeckCutOwns(org)
    if not org then return false end
    if org.hgNeckSlashActive then return true end
    local at = org.hgNeckSlashAt
    return at ~= nil and (CurTime() - at) < PRIORITY_GRACE
end

-- Shared so the posture/seizure/stiffening systems can ask who owns the body.
hg = hg or {}
hg.NeckCutOwns = hg.NeckCutOwns or NeckCutOwns

local function ClaimNeckPriority(ply, st)
    local org = IsValid(ply) and ply.organism
    if not org then return end

    org.hgNeckSlashActive = true
    org.hgNeckSlashAt = CurTime()

    -- A fresh carotid cut forces ZCity's brain damage up to 0.62 and can dump
    -- shock into the body. Both would otherwise trip the organism's knockout
    -- flags on the next tick, skipping the whole standing/panic sequence.
    -- Keep only this cut's immediate spike suppressed: the normal bleed-out
    -- still knocks the victim out at PASS_OUT_BLOOD (and low blood still wins).
    if org.headArteryPopped and (org.blood or 5000) > CFG.PASS_OUT_BLOOD then
        if type(org.shock) == "number" then
            org.shock = math.min(org.shock, CFG.SHOCK_CEIL)
        end

        if org.otrub and (org.uncon_timer or 0) < 2 then
            org.otrub = false
            org.needotrub = false
            org.unconUntil = nil
            org.needfake = false
            if st then
                st.out = false
                st.otrubSince = nil
                st.wasDowned = false
            end

            -- If the spike already faked the body during the trigger delay,
            -- stand it back up. The neck cut will drop it on its own timing.
            if IsValid(ply.FakeRagdoll) and hg.FakeUp then
                pcall(hg.FakeUp, ply, true, true)
            end
        end
    end

    -- Drop anything already running before the cut so the neck theatre starts
    -- from a clean, limp body instead of inheriting a half-finished pose.
    if hg.StopSeizure then hg.StopSeizure(org) else org.seizure = nil end
    if hg.ClearPosture then hg.ClearPosture(org) end
    org.hgDecerebrateRigidity = nil
    org.hgHeadHitAt = nil
    org.hgHeadHitDmg = nil

    local rag = ply.FakeRagdoll or ply:GetNWEntity("RagdollDeath")
    if IsValid(rag) then
        rag.hgDecerebrateRigidity = nil
        if hg.Euphoria and hg.Euphoria.Unstiffen then hg.Euphoria.Unstiffen(rag) end
        rag.hgStiffenSuppressedUntil = CurTime() + PRIORITY_GRACE
    end
end

local function ReleaseNeckPriority(ply)
    local org = IsValid(ply) and ply.organism
    if not org then return end
    org.hgNeckSlashActive = nil
    org.hgNeckSlashAt = CurTime()
end

-- ===== state changes =====
local function Die(ply, st, id)
    timer.Remove(id)
    if IsValid(ply) then
        ply:SetNWBool("ZC_NeckDown", false)
        ResetStandingArm(ply)
    end
    RestoreMass(st) -- dead body goes back to default ZCity weight
    ClearPanic(ply, st)
    LetGoLeftHand(ply)

    -- death mid-slice: let the actual slice sound finish, then cut the song
    -- and mute any further sounds coming from the corpse
    StopSlashSound(ply, st, 0.6)
    SendMusicStopNow(ply)
    if IsValid(ply) then ply.ZC_NeckMute = CurTime() + 2 end
    local deadEnt = Ent(ply)
    if IsValid(deadEnt) then deadEnt.ZC_NeckMute = CurTime() + 2 end
    ClearClient(ply) -- screen goes clean BEFORE the death happens
    -- Never launch the death ragdoll off the player's last run speed. This
    -- applies to every cut profile, not only small cuts: a running victim
    -- whose neck is opened must fall where they were, not skate across the map.
    local v = ply:GetVelocity()
    SetPlyVel(ply, Vector(0, 0, math.min(v.z, 0)))
    StopLaunch(ply, ply.FakeRagdoll or ply:GetNWEntity("RagdollDeath"))
    ply:Kill()
end

local function DoFall(ply, bullet, sev)
    local st = ply.ZC_Neck
    if not st or st.fallen then return end
    st.fallen = true
    if IsValid(ply) then
        ply:SetNWBool("ZC_NeckDown", true)
        ResetStandingArm(ply)
    end
    st.fallTime = nil -- set when the collapse finally starts
    st.wasOnGround = ply:OnGround()
    -- direction for the stumble, before the panic state is cleared
    if not st.stumbleDir then
        local mv = ply:GetVelocity()
        mv.z = 0
        if mv:LengthSqr() > 400 then
            st.stumbleDir = mv:GetNormalized()
        else
            local f = ply:GetAngles():Forward()
            st.stumbleDir = Vector(f.x, f.y, 0):GetNormalized()
        end
    end
    ClearPanic(ply, st)
    -- the legs still carry the body a few steps once it goes limp (only from
    -- standing on the ground; someone already down just keeps fighting)
    st.stumblePending = ((st.rstumble or 0) > 0 and st.wasOnGround and not st.wasDowned
        and ply:WaterLevel() < 2) or nil
    if st.stumblePending then st.stumbleStartAt = CurTime() end
    -- already on the floor when cut: no standing panic and no slow collapse lift.
    -- The slow floor motion / rolls still apply, just without the fall.
    st.downedSmall = (not bullet and st.profile and st.profile.name == "small"
        and st.wasDowned)
    st.smallPanic = (not bullet and st.profile and st.profile.name == "small"
        and not st.downedSmall)
    if st.smallPanic then
        local a = math.Rand(0, math.pi * 2)
        st.fallLean = Vector(math.cos(a), math.sin(a), 0):GetNormalized()
        st.panicPhase = 0
        st.panicClutch = 1
    end

    -- Large melee always pedals; smaller cuts and bullets use their own dice.
    if st.profile.bicycle then
        st.legsActive = true
    elseif st.profile.swim then
        st.legsActive = false
    else
        local r = math.random()
        -- A melee throat cut always ends in the same fight on the floor: both
        -- hands clamped on the neck while the legs kick. (The old dice left
        -- most cuts lying with still legs.) Small cuts kick weaker and slower
        -- (their profile's kickRate) and keep their slow side-to-side rolls.
        if bullet then
            st.legsActive = r < CFG.PEDAL_BULLET
        elseif sev <= CFG.PEDAL_SMALL_MAX then
            st.legsActive = true
            st.gentle = true          -- small cut: slow rolls, gentle kicking
        else
            st.legsActive = true
        end
    end

    st.hedgehog = math.random() < st.profile.hedgehogChance
    -- a melee cut never lies curled and still: it holds the neck and kicks
    if not bullet then st.hedgehog = false end
    if st.hedgehog then st.legsActive = false end
    -- variation: some large-cut victims pump their legs down toward the floor
    st.pedalDown = st.profile.bicycle and math.random() < CFG.PEDAL_DOWN_CHANCE

    -- Small cuts follow the old behaviour: a stumble on their feet with the
    -- hands at the throat, then the balance gives out. No floor cycling for a
    -- small cut - the legs stay still / roll slowly.
    st.smallCalm = false
    st.crawl = false
    -- (smallPedal hands the ragdoll to the player and lets go of the neck:
    -- not used. Small cuts and light-calibre wounds get the gentle path:
    -- weaker, slower bicycle kicking with the neck held, plus slow rolls.)
    st.smallPedal = false
    if st.profile and st.profile.bicycleGentle then
        st.legsActive = true
        st.gentle = true
    end
    -- heavy calibre: convulsing on the floor, holding the neck
    if bullet and st.profile and st.profile.convulse and not st.postureDeath then
        ApplyPosture(st, "seizure")
        st.seizureRolls = true
    end

    -- ordinary cuts pick one committed posture for the whole floor sequence.
    -- Large cuts keep their existing behaviour and small cuts keep the slow
    -- pedal above, so neither is touched.
    if not bullet and st.profile and st.profile.name == "normal" then
        local name = POSTURES[math.random(#POSTURES)]
        ApplyPosture(st, name)
        -- never leave a normal cut lying almost still: if the chosen posture
        -- has no procedural animation, switch to one that does (seizure/swim)
        if not st.legsActive and not st.seizurePosture and not st.swimPosture then
            ApplyPosture(st, (math.random(2) == 1) and "seizure" or "swim")
        end
    end

    if not st.smallCalm and not st.crawl and not st.hedgehog
        and math.random() < st.profile.catchChance then
        st.catch = math.random(2)
        local h = math.Rand(0, math.pi * 2)
        st.catchDir = Vector(math.cos(h) * 0.25, math.sin(h) * 0.25, -1):GetNormalized()
    end

    -- hg.Fake copies the player's current velocity onto every ragdoll bone.
    -- Every cut profile must fall where the victim was, so strip the run and
    -- forced-stagger speed first; in mid-air keep only the natural downward
    -- part of the fall. The profile's own tense/kick/roll forces then provide
    -- the violence without launching the body across the map.
    local v = ply:GetVelocity()
    if st.wasOnGround then
        SetPlyVel(ply, Vector(0, 0, math.min(v.z, 0)))
    else
        SetPlyVel(ply, Vector(v.x * 0.12, v.y * 0.12, math.min(v.z, 0)))
    end
    if not IsValid(ply.FakeRagdoll) then hg.Fake(ply) end
    StopLaunch(ply, ply.FakeRagdoll)
    -- (no topple shove any more: the stumble walks the body over, or it
    -- simply drops where it stands)
    timer.Simple(0, function()
        if not IsValid(ply) or ply.ZC_Neck ~= st then return end
        StopLaunch(ply, ply.FakeRagdoll)
        if st.stumblePending then
            local rag = ply.FakeRagdoll
            if not (IsValid(rag) and NX.StartStumble(ply, st, rag, st.rstumble)) then
                NX.EndStumble(ply, st) -- could not stumble: straight to the floor
            end
        end
    end)
    timer.Simple(0, function()
        if IsValid(ply) and ply.organism then
            ply:SetNetVar("arterialwounds", ply.organism.arterialwounds)
        end
    end)
end

local function SetupBody(st, ply, rag, profile)
    st.rag = rag
    st.ply = ply
    st.head   = Phys(rag, "ValveBiped.Bip01_Head1")
    st.spine  = Phys(rag, "ValveBiped.Bip01_Spine2")
    st.pelvis = Phys(rag, "ValveBiped.Bip01_Pelvis")
    st.spineBone = rag:LookupBone("ValveBiped.Bip01_Spine2")
    st.hands  = { Phys(rag, "ValveBiped.Bip01_R_Hand"), Phys(rag, "ValveBiped.Bip01_L_Hand") }
    st.fore   = { Phys(rag, "ValveBiped.Bip01_R_Forearm"), Phys(rag, "ValveBiped.Bip01_L_Forearm") }
    st.upper  = { Phys(rag, "ValveBiped.Bip01_R_UpperArm"), Phys(rag, "ValveBiped.Bip01_L_UpperArm") }
    local rc, lc = Phys(rag, "ValveBiped.Bip01_R_Calf"), Phys(rag, "ValveBiped.Bip01_L_Calf")
    st.feet = {
        { thigh = Phys(rag, "ValveBiped.Bip01_R_Thigh"), calf = rc, foot = Phys(rag, "ValveBiped.Bip01_R_Foot") or rc, phase = 0 },
        { thigh = Phys(rag, "ValveBiped.Bip01_L_Thigh"), calf = lc, foot = Phys(rag, "ValveBiped.Bip01_L_Foot") or lc, phase = math.pi },
    }
    if not (st.spine and st.pelvis) then return end

    st.baseSpine = st.spine:GetMass()
    st.basePelvis = st.pelvis:GetMass()
    st.massMult = 1
    st.press = st.press or {}

    st.flip = false
    if CFG.FLIP_FWD == "auto" then
        local _, up, fwd = RawFrame(st, rag)
        local face = Angle(0, ply:GetAngles().y, 0):Forward()
        local flat = Vector(fwd.x, fwd.y, 0)
        if up.z > 0.6 and flat:LengthSqr() > 0.15 then
            st.flip = flat:GetNormalized():Dot(face) < 0
        end
    else
        st.flip = CFG.FLIP_FWD and true or false
    end

    st.noSupport = not (st.wasOnGround and GroundBelow(rag, ply, st.pelvis:GetPos(), CFG.GROUND_DIST))
    if st.smallCalm and st.wasOnGround then st.noSupport = false end -- the collapse is a ground collapse
    st.air = false

    -- the collapse starts now (a stumble sets it when the legs give out)
    if not st.fallTime and not st.stumblePending then st.fallTime = CurTime() end

    -- bullets: shove the whole body down hard
    if profile.tense > 0 and st.wasOnGround then
        for i = 0, rag:GetPhysicsObjectCount() - 1 do
            local p = rag:GetPhysicsObjectNum(i)
            if IsValid(p) then
                p:AddVelocity(Vector(
                    math.Rand(-1, 1) * 40, math.Rand(-1, 1) * 40, -45))
            end
        end
    end
    st.ready = true
end

-- ===== small cut: roll onto the stomach and crawl =====
-- The mode cycle is deliberately uneven: a couple of pulls forward, a short
-- burst of kicking, then both hands back on the throat while they rest.
local function CrawlMode(st, now)
    if st.crawlMode == "turn" then
        -- start the roll only when the tick actually begins the crawl phase,
        -- not back when the cut happened
        if not st.crawlTurnStart then
            st.crawlTurnStart = now
            st.crawlModeUntil = now + 1.6
            return st.crawlMode
        end
        if now >= (st.crawlModeUntil or 0) then
            st.crawlMode = "crawl"
            st.crawlModeUntil = now + math.Rand(2.8, 4.6)
            st.crawlPhase = 0
        end
        return st.crawlMode
    end
    if now < (st.crawlModeUntil or 0) then return st.crawlMode end

    if st.crawlMode == "crawl" then
        st.crawlMode = "kick"
        st.crawlModeUntil = now + math.Rand(1.1, 1.9)
        st.crawlKickArm = nil
    elseif st.crawlMode == "kick" then
        st.crawlMode = "neck"
        st.crawlModeUntil = now + math.Rand(2.0, 3.4)
        st.crawlKickArm = nil
    else
        st.crawlMode = "crawl"
        st.crawlModeUntil = now + math.Rand(2.8, 4.6)
        st.crawlPhase = 0
    end
    return st.crawlMode
end

local function SmallCrawl(st, ply, now, dt, fallT, pelvisPos, up, fwd, grip, floorZ, bloodRate)
    if not st.crawl or not st.spine or not st.pelvis then return end
    local mode = st.crawlMode or "turn"

    local bodyFwd = Vector(up.x, up.y, 0)
    if bodyFwd:LengthSqr() < 0.01 then bodyFwd = Vector(fwd.x, fwd.y, 0) end
    if bodyFwd:LengthSqr() < 0.01 then bodyFwd = Vector(1, 0, 0) end
    bodyFwd:Normalize()
    local worldDown = Vector(0, 0, -1)

    if mode == "turn" then
        -- a short, one-way roll around the body's long axis. Stop as soon as
        -- the chest faces the floor; do not let it turn into a spin.
        local turned = math.abs(fwd.z) > 0.55 and fwd.z < 0
        local turnT = now - (st.crawlTurnStart or now)
        if not turned and turnT < 1.5 then
            local sign = st.crawlTurnSign or 1
            local fade = 1 - math.Clamp(turnT / 1.5, 0, 1)
            local function roll(p, force)
                if not IsValid(p) then return end
                local av = p:GetAngleVelocity()
                if math.abs(av:Dot(up)) < 130 then
                    p:AddAngleVelocity(up * force * sign * fade)
                end
            end
            roll(st.spine, 7.5)
            roll(st.pelvis, 5.0)
            roll(st.head, 3.0)
        end
        -- arms come in while the body rolls, elbows protecting the neck
        for i = 1, 2 do
            local shoulder = st.upper[i] and st.upper[i]:GetPos() or pelvisPos
            local target = shoulder + bodyFwd * 8 + worldDown * 6
            if st.hands[i] then Pull(st.hands[i], target, 0.18, 6, 130) end
        end
        return
    end

    local chest = LerpVector(0.7, pelvisPos, st.spine:GetPos())

    if mode == "neck" then
        -- both hands clamp down; the legs give one last weak shift
        HoldNeck(st, grip, { 1, 1 })
        local slow = (st.crawlPhase or 0) + math.min(dt * 1.1 * math.pi * 2, 0.4)
        st.crawlPhase = slow
        for _, f in ipairs(st.feet) do
            Cycle(f, slow, 0.12, 0, pelvisPos, up, fwd, chest, false, false, floorZ)
        end
        return
    end

    if mode == "kick" then
        -- brief, messy flailing: legs beat the floor and one arm slaps at it
        st.crawlPhase = (st.crawlPhase or 0) + math.min(dt * 4.2 * bloodRate * math.pi * 2, 0.9)
        st.crawlKickArm = st.crawlKickArm or (math.random() < 0.5 and 1 or 2)
        for _, f in ipairs(st.feet) do
            Cycle(f, st.crawlPhase, 0.58, 0, pelvisPos, up, fwd, chest, false, true, floorZ, false)
        end
        SwimArm(st, st.crawlKickArm, st.crawlPhase * 0.8, 0.52, up, fwd)
        return
    end

    -- crawl: one hand pulls forward while the other keeps the neck; knees and
    -- feet push in alternating strokes. The free hand changes every half-cycle.
    st.crawlPhase = (st.crawlPhase or 0) + math.min(dt * 2.6 * math.pi * 2, 1.2)
    local freeHand = (math.sin(st.crawlPhase) >= 0) and 1 or 2
    st.crawlGrip = 3 - freeHand
    local shoulder = st.upper[freeHand] and st.upper[freeHand]:GetPos() or pelvisPos
    local reach = bodyFwd * (17 + 8 * math.sin(st.crawlPhase)) + worldDown * 7
    if st.fore[freeHand] then
        Pull(st.fore[freeHand], LerpVector(0.45, shoulder, shoulder + reach), 0.28, 8, 220)
    end
    if st.hands[freeHand] then
        Pull(st.hands[freeHand], shoulder + reach, 0.38, 8, 220)
    end

    local legPhase = st.crawlPhase + math.pi
    for i, f in ipairs(st.feet) do
        Cycle(f, legPhase + (i == 1 and 0 or math.pi), 0.30, 0,
            pelvisPos, up, fwd, chest, false, false, floorZ)
    end

    -- a weak pull forward, capped so it reads as crawling rather than sliding
    if IsValid(st.pelvis) then
        local along = st.pelvis:GetVelocity():Dot(bodyFwd)
        if along < 9 then st.pelvis:AddVelocity(bodyFwd * 1.6) end
    end
end

-- Small cuts on the floor: the player keeps the ragdoll for one second after
-- landing. If the slow pedal was selected they keep torso/arm control, with
-- the procedural legs still pedalling. If not, control is handed back to the
-- animation after that first second.
local function SmallFloorControl(ply, st)
    if not (st and st.profile and st.profile.name == "small") then return false end
    if not st.fallen or st.air ~= false then return false end
    local rag = IsValid(ply) and ply.FakeRagdoll or nil
    if not IsValid(rag) or not st.pelvis then return false end
    -- st.air uses a wide 36-unit probe so the animation can anticipate the
    -- floor. Player control must only start on actual contact.
    if not GroundBelow(rag, ply, st.pelvis:GetPos(), 12) then return false end
    if st.smallPedal then return true end
    local landed = st.floorTime or st.fallTime or 0
    return CurTime() < landed + 1.0
end

-- ===== tick: the whole body theatre =====
-- Heavy-calibre neck shot that ends in the brain-injury posture: a moment
-- after the body lands the limbs lock into decorticate/decerebrate posturing
-- (the posture maker's own drive), the hands leave the neck, and death
-- follows a few seconds later. Returns true while it owns the body.
function NX.PostureDeathTick(ply, st, rag, now, id)
    if not st.postureDeathStarted then
        if now < (st.postureDeathAt or (st.fallTime + 0.35)) then return false end
        st.postureDeathStarted = true
        st.postureDieAt = now + math.Rand(2.5, 4.5)
        local variant = math.random(2) == 1 and 2 or 3
        local ok = hg.LockBrainPosture and hg.LockBrainPosture(rag, variant, 8)
        if not ok then
            -- posture system missing: just die quickly
            st.postureDieAt = now + math.Rand(1.0, 2.0)
        end
        SetTorsoMass(st, 1)
    end
    if now >= st.postureDieAt then
        Die(ply, st, id)
    end
    return true
end

local function Tick(ply)
    local id = "ZC_Neck_" .. (IsValid(ply) and ply:EntIndex() or 0)
    local st = IsValid(ply) and ply.ZC_Neck
    if not st or not ply:Alive() or not ply.organism then
        timer.Remove(id)
        RestoreMass(st)
        if IsValid(ply) then
            ClearClient(ply) -- the screen must never outlive the effect (the song has its own rules)
            if st and not ply:Alive() then ply.ZC_Neck = nil end
        end
        return
    end

    local org = ply.organism
    local profile = st.profile
    local now = CurTime()
    local dt = math.Clamp(now - (st.last or now), 0, 0.2)
    st.last = now

    -- Keep the claim fresh for the whole effect: brain posturing, seizures and
    -- stiffening check this flag and stay off the body.
    org.hgNeckSlashActive = true
    org.hgNeckSlashAt = now
    local elapsed = now - st.start
    local ent = Ent(ply)

    -- a ragdoll gripping a ledge/prop with its left hand lets go shortly after
    -- the cut: the grip fails as the neck wound takes hold
    if st.letGoAt and now >= st.letGoAt then
        st.letGoAt = nil
        LetGoLeftHand(ply)
    end

    -- NOTE: no early "no ragdoll -> end the effect" guard any more. ZCity
    -- removes/fakes the ragdoll for a moment during its own transitions, and
    -- clearing here made the watch trigger the whole slash again: the blood
    -- screen restarted from zero (and so did the song). The screen now keeps
    -- bleeding until the victim is actually unconscious or dead; the body
    -- theatre below simply skips itself while there is no ragdoll.

    local out = st.out or (org.otrub and org.blood <= CFG.PASS_OUT_BLOOD) or false
    if out then
        st.otrubSince = st.otrubSince or now
    else
        st.otrubSince = nil
    end
    -- passing out (or being knocked out by anything else) cuts every neck
    -- sound that is still playing, once per knockout
    if out or org.otrub then
        if not st.soundsCut then
            st.soundsCut = true
            StopSlashSound(ply, st)
            SendVoice(ply, nil)
        end
    else
        st.soundsCut = nil
    end

    -- ===== pain: instant burst on the cut, faster ramp for bigger cuts =====
    local ramp = Smooth(elapsed / profile.painRamp)
    local targetPain = profile.painBurst + (profile.painPeak - profile.painBurst) * ramp
    if out then targetPain = 0 end
    if targetPain >= (st.pain or 0) then
        st.pain = targetPain
    else
        st.pain = math.max(st.pain - CFG.PAIN_FALL * dt, targetPain)
    end
    local painFrac = st.pain or 0
    if type(org.avgpain) == "number" then
        org.avgpain = math.max(org.avgpain, painFrac * CFG.PAIN_CAP)
    end
    if CFG.HOLD_SHOCK and not out and org.blood > CFG.PASS_OUT_BLOOD + 300 and type(org.shock) == "number" then
        org.shock = math.min(org.shock, CFG.SHOCK_CEIL)
    end

    -- ===== blood drains in pulses matching the BPM =====
    local bpm = math.Clamp(org.pulse or 70, 20, 220)
    st.beat = (st.beat or 0) + dt * bpm / 60
    local ph = st.beat % 1
    local wave = math.exp(-ph * 5) * 5
    local pressure = math.Clamp(org.blood / 5000, 0.25, 1) * math.Clamp(bpm / 70, 0.4, 1.2)
    -- pocket-knife artery: they get a real head start on their feet
    local grace = st.pocketArtery and not st.fallen and now < (st.graceUntil or 0)
    local mult = (out and CFG.UNCON_DRAIN_MULT or 1) * profile.drainMult
    if grace then mult = mult * CFG.POCKET_ARTERY_DRAIN end
    org.blood = math.max(org.blood - CFG.DRAIN_PER_SEC * pressure * mult * (0.5 + 0.5 * wave) * dt, 1)
    if grace then org.blood = math.max(org.blood, CFG.DEATH_BLOOD + 120) end
    PulseGate(org, now, bpm, ph, profile.pulseDuty)

    -- per-beat spurt: on every heartbeat, one strong pulse of arterial blood
    -- out of the neck (velocity scales with BPM and remaining blood pressure)
    local beatN = math.floor(st.beat)
    if beatN ~= (st.lastBeatN or beatN) then
        st.lastBeatN = beatN
        if not out and org.blood > CFG.DEATH_BLOOD then
            local w = FindArtery(org)
            if w then
                local entB = Ent(ply)
                local base = NeckSprayDir(entB, w)
                local carry = entB:GetVelocity()
                local power = math.Clamp(bpm / 90, 0.5, 2)
                    * math.Clamp(org.blood / 5000, 0.3, 1)
                    * (profile.sprayMult or 1)
                -- base is already ~100 u/s long (the wound's spray vector)
                for i = 1, math.random(5, 9) do
                    Droplet(ply, org, w, carry + base * (0.8 + math.Rand(0.3, 1.0) * power) + VectorRand() * 12)
                end
            end
        end
    end

    local diedOut = out and (now - st.otrubSince) >= CFG.DEATH_AFTER_UNCON * (profile.deathMult or 1)
    if not grace and (org.blood <= CFG.DEATH_BLOOD or diedOut) then
        Die(ply, st, id)
        return
    end

    BloodBurst(ply, st, org, now, dt)

    -- ===== water: panic, swim-ups, then drown =====
    if ent:WaterLevel() >= 3 then
        st.waterT = (st.waterT or 0) + dt
        if not st.drowning and st.waterT > 0.5 then
            st.drowning = true
            Think(ply, "water", profile)
            st.thoughtStage = "water"
            st.lastStageThought = now
            st.nextThought = now + math.Rand(CFG.THOUGHT_MIN, CFG.THOUGHT_MAX)
        end
        if st.waterT >= CFG.DROWN_TIME then
            Die(ply, st, id)
            return
        end
    else
        st.waterT = math.max((st.waterT or 0) - dt * 2, 0)
        if st.waterT <= 0 then st.drowning = false end
    end

    -- ===== the song dies the second they do (well: go unconscious) =====
    if out and st.musicOn then
        st.musicOn = false
        SendMusic(ply, false)
    end
    -- fractured: going under also cuts the scream and every gasp / gurgle
    -- coming from the body (they used to play on while unconscious)
    if out and not st.outSilenced then
        st.outSilenced = true
        StopSlashSound(ply, st, 0)
        SendVoice(ply, nil)
        -- the carotid agonal gasp (sv_organs); vomit plays through SendVoice
        for _, e in ipairs({ ent, ply, ply.FakeRagdoll }) do
            if IsValid(e) then e:StopSound("agonal/agonal.mp3") end
        end
    end
    if not out then st.outSilenced = nil end

    -- (Vomiting happens ONLY when the victim tries to use voice chat: see
    -- net.Receive("ZC_NeckVoicePress"). There is no automatic vomit.)

    -- ===== weapon drop (self-inflicted cuts only: anyone else lost the
    -- weapon at the moment of the cut, see ZC_NeckSlash) =====
    if not st.dropped and st.dropDelay and st.fallTime and not out
        and now >= st.fallTime + st.dropDelay then
        st.dropped = true
        GentleDrop(ply, st)
    end

    -- ===== fingers, screen state =====
    Cosmetics(ply, st, now, painFrac, out)
    if now >= (st.nextState or 0) then
        st.nextState = now + 0.25
        SendState(ply, true, org.blood, bpm, out, st.sev)
    end

    -- ===== thoughts (nothing plays while out cold) =====
    if not out then
        local stage = ThoughtStage(st, profile, org, now)
        if stage ~= st.thoughtStage then
            local wasAdrenaline = st.thoughtStage == "adrenaline"
                or st.thoughtStage == "suicideAdrenaline"
            st.thoughtStage = stage
            -- Let the new situation speak promptly, but never machine-gun the
            -- player with a second line right after the adrenaline one.
            if not wasAdrenaline and now - (st.lastStageThought or -10) > 0.8 then
                st.thoughtDue = now + 0.45
                st.lastStageThought = now
            end
        end
        if now >= (st.thoughtDue or st.nextThought or 0) then
            st.thoughtDue = nil
            st.nextThought = now + math.Rand(CFG.THOUGHT_MIN, CFG.THOUGHT_MAX)
            if stage == "adrenaline" or stage == "suicideAdrenaline" then
                st.adrenalineSaid = true
            end
            Think(ply, stage, profile)
        end
    end

    -- ===== still on their feet (small / medium cuts): a REAL player, no ragdoll yet =====
    if st.standUntil and not st.fallen then
        if IsValid(ply.FakeRagdoll) or out or now >= st.standUntil then
            st.standUntil = nil
            DoFall(ply, st.isBullet, st.sev or 0.5) -- now they go down
            return
        end
        -- keep ZCity from ragdolling them early
        if type(org.needfake) == "boolean" and (org.consciousness or 1) > 0.15 then
            org.needfake = false
        end
        -- every standing victim staggers until the legs give out
        if not st.smallCalm then PanicStand(ply, st, now, dt) end
        return
    end

    local rag = ply.FakeRagdoll
    if not IsValid(rag) then return end
    if st.rag ~= rag then SetupBody(st, ply, rag, profile) end
    if not (st.ready and st.head and st.spine and st.pelvis and st.hands[1] and st.hands[2]) then return end

    -- someone picked the body up: default weight, hands off, no force
    if rag:IsPlayerHolding() then
        SetTorsoMass(st, 1)
        return
    end

    -- ===== stumble: the legs carry the body a few more steps (stumble
    -- controller), both hands clamped on the throat. The floor theatre only
    -- starts once the stumble has ended (st.fallTime is set then). =====
    if st.stumblePending then
        -- fractured: the stumble is hg_stumble.lua now (no hgStumble controller
        -- entity any more): checking the old entity ended every neck-cut
        -- stumble 0.2 s in and dropped the body straight to the floor
        local stumbling = hg.IsRagdollStumbling and hg.IsRagdollStumbling(rag)
        if not stumbling and now > (st.stumbleStartAt or now) + 0.2 then
            NX.EndStumble(ply, st)
        else
            curBase = st.pelvis:GetVelocity()
            local g = math.Clamp((org.blood - 2000) / 3000, 0.4, 1) * (profile.holdGrip or 1)
            HoldNeck(st, g, { 1, st.oneHand and 0 or 1 })
            NX.Govern(st, rag, true)
            return
        end
    end

    -- no part of the body may ever reach launch speed, whatever force
    -- pushed it (feedback between limbs, a kick against the floor...)
    NX.Govern(st, rag, false)
    if st.postureDeath and st.fallTime and NX.PostureDeathTick(ply, st, rag, now, id) then return end
    curBase = st.pelvis:GetVelocity()
    if curBase:LengthSqr() > 160 * 160 then curBase = curBase:GetNormalized() * 160 end
    if curBase.z > 40 then curBase.z = 40 end

    -- in the air? (hysteresis)
    st.air = not GroundBelow(rag, ply, st.pelvis:GetPos(), st.air and CFG.AIR_EXIT or CFG.AIR_ENTER)
    if st.air then
        st.floorTime = nil
    elseif not st.floorTime and GroundBelow(rag, ply, st.pelvis:GetPos(), 12) then
        st.floorTime = now
    end

    local strength = math.Clamp((org.blood - 2000) / 3000, 0.25, 1)
    local bloodRate = math.Clamp(org.blood / 5000, 0.3, 1) -- pedalling slows as they bleed
    local grip = (0.3 + 0.7 * strength) * profile.holdGrip

    local pelvisPos, up, fwd = GetFrame(st, rag)

    -- The small-cut collapse is a balance attempt, not levitation. It can hold
    -- the body up briefly, but once the torso tips past the threshold or the
    -- attempt times out, gravity takes over at full strength.
    if st.smallCalm and not st.balanceBroken then
        local sinceFall = now - st.fallTime
        local tilt = math.deg(math.acos(math.Clamp(up.z, -1, 1)))
        if (sinceFall > 0.12 and tilt > CFG.SMALL_BALANCE_TILT)
            or sinceFall > (st.balanceHold or CFG.SMALL_BALANCE_MAX) then
            st.balanceBroken = true
        end
    end

    -- ===== water: float at the surface, scull, then go under =====
    -- This has to run BEFORE the "in the air" branch: a body in deep water is
    -- not touching the ground either, so it used to panic-kick in mid air and
    -- never actually float. Buoyancy holds it at the surface, the arms stroke
    -- slowly, the legs paddle lazily and the hands stay off the neck.
    if ent:WaterLevel() >= 3 then
        local surf = WaterSurface(pelvisPos)
        local worldUp = Vector(0, 0, 1)
        local yawRate = 0
        if IsValid(st.spine) then yawRate = st.spine:GetAngleVelocity():Dot(worldUp) end
        if surf then
            -- keep the body bobbing at the surface instead of sinking and
            -- fighting the riverbed (the old code never floated at all)
            local lift = math.Clamp((surf - 6 - pelvisPos.z) * 5, -50, 60)
            for i = 0, rag:GetPhysicsObjectCount() - 1 do
                local p = rag:GetPhysicsObjectNum(i)
                if IsValid(p) then
                    local v = p:GetVelocity()
                    p:Wake()
                    p:SetVelocity(Vector(v.x * 0.988, v.y * 0.988,
                        math.Clamp(v.z + lift * 0.5, -120, 90)))

                    -- A cut body used to wind up spinning like a top, with the
                    -- head leading. Buoyancy alone does not damp that; strip
                    -- the angular energy, extra hard on the head and spine,
                    -- and cancel any leftover yaw so the body drifts instead.
                    local av = p:GetAngleVelocity()
                    if math.abs(yawRate) > 30 then
                        av = av - worldUp * yawRate * (p == st.head and 0.24 or 0.09)
                    end
                    if p == st.head then
                        p:SetAngleVelocity(av * 0.58)
                    elseif p == st.spine then
                        p:SetAngleVelocity(av * 0.74)
                    else
                        p:SetAngleVelocity(av * 0.88)
                    end
                end
            end
        end
        if not surf then
            -- deep/submerged: buoyancy has no surface to push against, but the
            -- cut body must not keep spinning under water either
            for i = 0, rag:GetPhysicsObjectCount() - 1 do
                local p = rag:GetPhysicsObjectNum(i)
                if IsValid(p) then
                    local av = p:GetAngleVelocity()
                    p:Wake()
                    p:SetAngleVelocity(av * (p == st.head and 0.62 or 0.78))
                end
            end
        end

        st.phase = (st.phase or 0) + math.min(dt * 2.4 * math.pi * 2, 0.9)
        for i = 1, 2 do SwimArm(st, i, st.phase, 0.5, up, fwd) end
        if st.feet then
            for _, f in ipairs(st.feet) do
                Cycle(f, st.phase * 0.65, 0.35, 0, pelvisPos, up, fwd, pelvisPos, true, false)
            end
        end
        -- no hands on the neck here: that grip pulled the head around in water
        return
    end

    -- ===== falling through the air: legs kick frantically, hold the neck =====
    if st.air and not out then
        SetTorsoMass(st, 1)
        st.phase = (st.phase or 0) + math.min(dt * CFG.AIR_KICK_RATE * bloodRate * math.pi * 2, 1.2)
        local chest = LerpVector(0.7, pelvisPos, st.spine:GetPos())
        for _, f in ipairs(st.feet) do
            Cycle(f, st.phase, 1, 0, pelvisPos, up, fwd, chest,
                profile.swim, profile.bicycle, nil, st.pedalDown)
        end
        if painFrac > 0.45 then
            for i = 1, 2 do SwimArm(st, i, st.phase * 0.8, 0.9, up, fwd) end
        else
            HoldNeck(st, grip, nil)
        end
        return
    end

    -- ===== UNCONSCIOUS: no holding, no sounds, tiny A/D wiggle then limp =====
    if out then
        SetTorsoMass(st, 1)
        local since = now - st.otrubSince

        if since < CFG.WIGGLE_TIME then
            -- turn a little, never push the body across the floor
            PressSim(st, up, fwd, now, CFG.WIGGLE_FORCE, 0.2)
        else
            -- limp: come to a halt and STAY down
            if since < CFG.WIGGLE_TIME + CFG.HALT_TIME then
                for i = 0, rag:GetPhysicsObjectCount() - 1 do
                    local p = rag:GetPhysicsObjectNum(i)
                    if IsValid(p) then
                        local v = p:GetVelocity()
                        p:SetVelocity(Vector(v.x * Damp(0.6), v.y * Damp(0.6), v.z))
                        p:AddAngleVelocity(-p:GetAngleVelocity() * Blend(0.3))
                    end
                end
            end
        end
        return
    end

    -- ===== conscious on the floor: FIGHT for life =====
    st.lastGrip = grip

    -- Small cuts on the floor hand the torso/arms back to the player. The
    -- procedural leg pedal can still run underneath, but only when the small
    -- pedal animation was selected.
    local smallFloor = SmallFloorControl(ply, st)

    local fallT = math.Clamp((now - st.fallTime) / (profile.fallDuration or 2), 0, 1)
    local takeover = Smooth((now - st.fallTime) / 0.4)

    -- slow collapse: cancel most of gravity at first, then let go.
    -- small cuts hold the body up while the knees buckle, then release it slowly
    if fallT < 1 and not st.noSupport and not st.air and not profile.bicycle and not st.downedSmall
        and not (st.smallCalm and st.balanceBroken) then
        local g = GRAVITY and GRAVITY:GetFloat() or 600
        local cancel, ramp
        if st.smallCalm then
            cancel = 0.97
            ramp = 0 -- released immediately when the balance breaks
        elseif st.smallPanic then
            cancel = 0.97
            ramp = Smooth(math.max(0, (fallT - 0.55) / 0.45))
        else
            cancel = 0.85
            ramp = Smooth(fallT)
        end
        local lift = g * cancel * (1 - ramp) * dt
        for i = 0, rag:GetPhysicsObjectCount() - 1 do
            local p = rag:GetPhysicsObjectNum(i)
            if IsValid(p) then p:AddVelocity(Vector(0, 0, lift)) end
        end
    end

    -- bullet kills: rigid tensing right after the hit
    if profile.tense > 0 and (now - st.fallTime) < profile.tense and not smallFloor then
        SetTorsoMass(st, 2)
        HoldNeck(st, 1, nil)
        st.head:AddVelocity(-fwd * 12)
        for i = 1, 2 do
            st.hands[i]:AddVelocity(VectorRand() * 20)
            st.fore[i]:AddVelocity(VectorRand() * 12)
        end
        return
    end

    -- struggle calms over life (bullets), runs full for melee
    local life = 1
    if profile.flailTime > 0 then
        life = 1 - Smooth((now - st.fallTime - profile.tense) / profile.flailTime)
    end

    -- violence: pain level with a slow wobble
    if now >= (st.nextWobble or 0) then
        st.wobbleTarget = math.Rand(0.75, 1.15)
        st.nextWobble = now + math.Rand(0.6, 1.2)
    end
    st.wobble = Lerp(Blend(0.1), st.wobble or 1, st.wobbleTarget or 1)
    local violence = math.Clamp(painFrac * st.wobble, 0, 1)

    -- curl up when the pain gets too much
    local curl
    if st.hedgehog then
        curl = Smooth((fallT - 0.4) / 0.6)
    else
        curl = Smooth((painFrac - CFG.CURL_START) / (1 - CFG.CURL_START)) * Smooth((fallT - 0.3) / 0.7)
    end
    if profile.swim or profile.bicycle or st.swimPosture then curl = 0 end
    if st.smallCalm or st.crawl or st.smallPedal then curl = 0 end
    if st.archPosture or st.backPosture or st.clutchPosture then curl = 0 end

    -- body TURN detects = legs reflex-kick
    local yawRate = 0
    if st.lastFwd then
        local cosd = math.Clamp(st.lastFwd:Dot(fwd), -1, 1)
        yawRate = math.deg(math.acos(cosd)) / math.max(dt, 0.001)
    end
    st.lastFwd = Vector(fwd.x, fwd.y, 0)
    if yawRate > CFG.TURN_KICK_RATE and violence > 0.15 and now >= (st.turnKickCd or 0) then
        st.turnKickCd = now + CFG.TURN_KICK_CD
        st.turnKickUntil = now + CFG.TURN_KICK_TIME
    end

    -- cycling is gated by the pedalling dice, but a turn-kick opens it briefly.
    -- Small cuts never use the reflexive kick; they get the slow pedal below.
    -- (lying on the back / clutching still kicks: hands on the neck, legs going)
    local legsGo = (st.legsActive or now < (st.turnKickUntil or 0))
        and not st.hedgehog and not st.smallCalm and not st.smallPedal
        and not st.crawl and not st.archPosture and not st.swimPosture

    -- hand catch (sometimes they catch themselves)
    local weights = { 1, 1 }
    if st.catch and not smallFloor and fallT > 0.05 and fallT < 0.65 then
        local ease = Smooth(math.min((fallT - 0.05) / 0.2, (0.65 - fallT) / 0.2))
        weights[st.catch] = math.min(weights[st.catch], 1 - ease)
        ReachArm(st, st.catch, now, strength, ease, st.catchDir, CFG.CATCH_DIST)
    end

    -- one hand reaches out for help (or into the dark if nobody is there)
    if st.reach == nil and not smallFloor then
        local right = math.random() < 0.5
        local reachBase = st.fallTime
            + ((st.smallPanic or st.smallCalm)
                and (profile.fallDuration or CFG.FALL_SMALL_TIME) or 0)
        st.reach = {
            startAt = reachBase + math.Rand(CFG.REACH_DELAY_MIN, CFG.REACH_DELAY_MAX),
            duration = math.Rand(CFG.REACH_TIME_MIN, CFG.REACH_TIME_MAX),
            hands = { right, not right },
        }
        local h = math.Rand(0, math.pi * 2)
        st.reachDir = Vector(math.cos(h) * 0.6, math.sin(h) * 0.6, 0.55):GetNormalized()
    end

    local reach = st.reach
    local reachLetGo = 0
    local reachLarge = st.profile and st.profile.name == "large"
    if reach and not smallFloor then
        local t0, t1 = reach.startAt, reach.startAt + reach.duration
        if now >= t0 and not reach.decided then
            reach.decided = true
            reach.helper = FindHelper(ply)
            if reachLarge then
                -- large cuts keep their original "might reach, might not" feel
                if not reach.helper and math.random() > st.profile.reachChance then
                    reach.skip = true
                end
                if reach.helper and math.random() < CFG.HELP_REACH_CHANCE then
                    reach.skip = false
                end
            end
            local shoulder = st.upper[1] and st.upper[1]:GetPos() or st.spine:GetPos()
            if IsValid(reach.helper) and reach.helper:Alive() then
                local helperEnt = Ent(reach.helper)
                local dir = (helperEnt:GetPos() + Vector(0, 0, 40) - shoulder):GetNormalized()
                st.reachDir = (dir + Vector(0, 0, 0.15)):GetNormalized()
            end
            if not reach.skip then Think(ply, "help", profile) end
        end
        if now >= t0 and now < t1 and not reach.skip then
            reach.began = true
            local ease = Smooth(math.min((now - t0) / 0.6, (t1 - now) / 0.6))
            reachLetGo = math.max(reachLetGo, ease)
            for i = 1, 2 do
                if reach.hands[i] then
                    ReachArm(st, i, now, strength, ease, st.reachDir, CFG.REACH_DIST)
                end
            end
        end
    end

    -- swimming (very large cuts, or the swim posture): arms stroke, hands off
    if profile.swim then
        local free = CFG.SWIM_HAND_FREE * Smooth(fallT / 0.6)
        weights[1] = math.min(weights[1], 1 - free)
        weights[2] = math.min(weights[2], 1 - free)
    elseif st.swimPosture then
        -- one random hand stays clamped on the neck, the other swims
        local clutch = st.swimClutch or 1
        weights[clutch] = 1
        weights[3 - clutch] = 0.05
    end
    -- small cuts: both hands stay clamped on the throat while the body goes
    -- down; after landing the crawl cycle decides which one can let go.
    local crawlStart = st.downedSmall and 0.3 or 0.9
    local bodyDown = st.downedSmall or (st.balanceBroken and math.abs(up.z) < 0.6)
        or (st.smallPedal and fallT >= 1)
    local crawlMode
    if st.crawl and not st.air and bodyDown and fallT >= crawlStart then
        crawlMode = CrawlMode(st, now)
        if crawlMode == "turn" then
            weights[1], weights[2] = 0.15, 0.15
        elseif crawlMode == "neck" then
            weights[1], weights[2] = 1, 1
        elseif crawlMode == "kick" then
            weights[1] = math.min(weights[1], 0.3)
            weights[2] = math.min(weights[2], 0.3)
        else
            local clutch = st.crawlGrip or 1
            weights[clutch] = 1
            weights[3 - clutch] = 0.05
        end
    elseif st.smallPedal and not smallFloor and not st.air and bodyDown and fallT >= 1 then
        -- one hand keeps the throat; the other moves slowly and weakly,
        -- alternating sides so it reads as a tired fight, not paralysis
        local free = (math.sin(now * 0.45) > 0) and 1 or 2
        st.smallFreeHand = free
        weights[free] = 0.15
        weights[3 - free] = 1

        local shoulder = st.upper[free] and st.upper[free]:GetPos() or pelvisPos
        local side = up:Cross(fwd)
        if side:LengthSqr() > 0.001 then side:Normalize() else side = Vector(0, 1, 0) end
        local target = shoulder + fwd * 9 + side * ((free == 1) and 6 or -6) - up * 5
        if st.fore[free] then
            Pull(st.fore[free], LerpVector(0.5, shoulder, target), 0.16, 4, 60)
        end
        if st.hands[free] then
            Pull(st.hands[free], target, 0.22, 4, 60)
        end
    elseif st.smallCalm then
        weights[1] = 1
        weights[2] = 1
    -- small cut panic: one hand keeps pressing the wound, the other flails
    elseif st.smallPanic and fallT < 1 and not st.hedgehog then
        local clutch = (math.sin((now - st.fallTime) * 1.6) > 0) and 1 or 2
        st.panicClutch = clutch
        weights[clutch] = math.max(weights[clutch], 0.9)
        weights[3 - clutch] = math.min(weights[3 - clutch], 0.1)
    elseif st.backPosture or st.archPosture or st.clutchPosture then
        weights[1], weights[2] = 1, 1
    end

    -- the rescue reach must survive the small-cut "both hands on the neck"
    -- rule above, otherwise the arm never visibly extends
    if reachLetGo > 0 and reach and reach.hands then
        for i = 1, 2 do
            if reach.hands[i] then
                weights[i] = math.min(weights[i], 1 - reachLetGo)
            end
        end
    end

    if not smallFloor then
        HoldNeck(st, grip, weights)
    elseif IsValid(ply) then
        -- fractured: small cuts on the floor used to drop the hold entirely
        -- ("no anim on the floor"). The hands stay on the throat; a hand
        -- only leaves while the player actively uses it (fake control:
        -- RMB = right hand, LMB = left hand; with duck those are kicks).
        local duck = ply:KeyDown(IN_DUCK)
        local useR = not duck and ply:KeyDown(IN_ATTACK2)
        local useL = not duck and ply:KeyDown(IN_ATTACK)
        HoldNeck(st, grip, { useR and 0 or (weights[1] or 1) * 0.75, useL and 0 or (weights[2] or 1) * 0.75 })
    end

    -- ===== seizure posture: fast, shallow convulsions through every limb =====
    if st.seizurePosture then
        SetTorsoMass(st, 1.05)
        -- high frequency, jittery timing
        st.seizurePhase = (st.seizurePhase or 0) +
            dt * (16 + 7 * math.sin(now * 2.5) + 4 * math.sin(now * 6.3)) * math.pi * 2
        local sk = math.Clamp(1 - fallT * 0.25, 0.45, 1) * strength
        local s1 = math.sin(st.seizurePhase)
        local s2 = math.sin(st.seizurePhase * 1.7 + 1.2)
        local s3 = math.sin(st.seizurePhase * 2.9 + 0.4)
        local s4 = math.sin(st.seizurePhase * 3.7 + 2.1)
        local worldUp = Vector(0, 0, 1)
        local side = up:Cross(fwd)
        if side:LengthSqr() < 0.001 then side = Vector(0, 1, 0) end
        side:Normalize()

        if IsValid(st.spine) then
            st.spine:AddVelocity((fwd * s1 * 15 + side * s4 * 9 + worldUp * s2 * 6) * sk)
            st.spine:AddAngleVelocity((worldUp * s1 * 26 + fwd * s3 * 12 + side * s4 * 10) * sk)
        end
        if IsValid(st.pelvis) then
            st.pelvis:AddVelocity((fwd * -s1 * 11 + side * -s3 * 7 + worldUp * -s2 * 5) * sk)
            st.pelvis:AddAngleVelocity((worldUp * s2 * 18 + fwd * s3 * 9) * sk)
        end
        if IsValid(st.head) then
            st.head:AddVelocity((fwd * s2 * 13 + side * s1 * 8 + worldUp * s1 * 6) * sk)
            st.head:AddAngleVelocity((worldUp * s2 * 24 + fwd * s1 * 11 + side * s3 * 9) * sk)
        end
        -- arms: fast little shakes, hands included
        for i = 1, 2 do
            if IsValid(st.upper[i]) then
                st.upper[i]:AddVelocity((side * s3 * 7 + fwd * s4 * 5) * sk)
            end
            if IsValid(st.fore[i]) then
                st.fore[i]:AddVelocity((side * -s4 * 8 + worldUp * s1 * 5) * sk)
                st.fore[i]:AddAngleVelocity((fwd * s2 * 10) * sk)
            end
            if IsValid(st.hands[i]) then
                st.hands[i]:AddVelocity((side * s2 * 10 + fwd * s1 * 8 + worldUp * s4 * 6) * sk)
                st.hands[i]:AddAngleVelocity((worldUp * s3 * 14) * sk)
            end
        end
        -- legs: fast small kicks
        for _, f in ipairs(st.feet) do
            if f.foot then
                f.foot:AddVelocity((fwd * s3 * 8 + side * s4 * 5 + Vector(0, 0,
                    math.sin(st.seizurePhase + f.phase) * 14)) * sk)
            end
            if f.calf then
                f.calf:AddVelocity((fwd * -s4 * 6 + side * s1 * 4) * sk)
            end
        end
        -- tiny erratic jolts everywhere
        if now >= (st.nextSeizureJolt or 0) then
            st.nextSeizureJolt = now + math.Rand(0.05, 0.14)
            local k = 14 * sk
            if IsValid(st.spine) then st.spine:AddVelocity(NX.FlatRand() * k) end
            if IsValid(st.pelvis) then st.pelvis:AddVelocity(NX.FlatRand() * k * 0.7) end
            if IsValid(st.head) then st.head:AddVelocity(NX.FlatRand() * k * 0.8) end
        end
        -- heavy neck shot: violent rolls between the convulsions
        local rolling = now < (st.rollFreeUntil or 0)
        if st.seizureRolls and profile.rollEvery and not st.air and now >= (st.nextRoll or 0) then
            st.nextRoll = now + math.Rand(profile.rollEvery * 0.7, profile.rollEvery * 1.3)
            st.rollSign = -(st.rollSign or 1)
            st.rollFreeUntil = now + 0.6
            RollOver(st, up, fwd, 0.7 * strength, st.rollSign)
            rolling = true
        end
        -- the convulsions shake the body in place: it must not skate away
        if not rolling and not st.air then
            for _, p in ipairs({ st.spine, st.pelvis }) do
                local v = p:GetVelocity()
                p:SetVelocity(Vector(v.x * Damp(0.75), v.y * Damp(0.75), math.min(v.z, CFG.MAX_UP_SPEED)))
            end
        end
        return
    end


    -- simulated "A"/"D" keys: sequenced strafe "holds" that turn the body.
    -- On the floor the pushes are tiny: the turning comes from the torque,
    -- so the body stays where it fell instead of sliding away.
    local turnKickBonus = now < (st.turnKickUntil or 0) and 1.3 or 1
    if not st.smallCalm and not st.crawl then
        PressSim(st, up, fwd, now,
            math.max(0.15, strength * (0.35 + 0.65 * violence) * 0.9) * turnKickBonus,
            0.2)
    end

    -- feet buck up while collapsing
    local pedalIn = profile.bicycle and Smooth((now - st.fallTime) / 0.2) or Smooth((fallT - 0.5) / 0.5)
    if legsGo and fallT < 1 then
        Buck(st, now, strength * (1 - pedalIn))
    end

    -- the struggle drains away: legs slow down and weaken over ~KICK_DECAY_TIME
    local kickDecay = math.Clamp(1 - (now - st.fallTime) / CFG.KICK_DECAY_TIME, 0.16, 1)
    if profile.bicycle then kickDecay = math.max(kickDecay, 0.45) end

    -- floor height under the body, so strokes can press down into it
    local floorZ
    if not st.air and fallT >= 0.3 then
        local tr = util.TraceLine({
            start = pelvisPos,
            endpos = pelvisPos - Vector(0, 0, 90),
            filter = { rag, ply },
        })
        if tr.Hit then floorZ = tr.HitPos.z end
    end

    -- after the quiet fall a small-cut victim rolls onto their stomach, then
    -- alternates crawling, short kicking bursts and both hands on the neck
    if st.crawl and not st.air and bodyDown and fallT >= crawlStart then
        SmallCrawl(st, ply, now, dt, fallT, pelvisPos, up, fwd, grip, floorZ, bloodRate)
    end

    -- the cycle: steady rotation, faster with violence
    local thrash = strength * (0.2 + 0.8 * violence)
    if st.hedgehog then thrash = 0 end
    local amp = 0
    if legsGo and profile.bicycle then
        -- LARGE cuts: always full-size strokes, no matter how the pain wobbles
        amp = math.Clamp((0.9 + 0.3 * violence) * pedalIn * takeover, 0, 1.3) * kickDecay
    elseif legsGo then
        amp = math.Clamp(thrash * pedalIn * profile.kickSize * life * takeover * turnKickBonus, 0, 1.3) * kickDecay
    end

    if legsGo then
        SetTorsoMass(st, Lerp(math.Clamp(amp * 1.5, 0, 1), 1, CFG.TORSO_MASS_KICK))
        local rate = profile.bicycle and CFG.BICYCLE_RATE or (CFG.PEDAL_RATE * profile.kickRate)
        -- bleeding out makes the pedalling progressively slower
        local rateK = (profile.bicycle and 1 or (0.5 + 0.5 * violence))
            * (0.35 + 0.65 * kickDecay) * bloodRate
        st.phase = (st.phase or 0) + math.min(dt * rate * rateK * math.pi * 2, math.pi * 0.5)

        -- violent jolts through the whole body while the legs pump
        if profile.bicycle and now >= (st.nextJolt or 0) then
            st.nextJolt = now + math.Rand(0.12, 0.3)
            -- flat jolts only (random vertical kicks lifted the whole body off
            -- the floor); the hands stay on the throat, the legs do the work
            local k = 12 + 14 * violence
            st.spine:AddVelocity(NX.FlatRand() * k)
            st.pelvis:AddVelocity(NX.FlatRand() * k * 0.6)
        end

        local chest = LerpVector(0.7, pelvisPos, st.spine:GetPos())

        -- the swim posture keeps the legs frantic (normal pedal geometry) and
        -- adds stroking arms; profile.swim (water) keeps its original style
        if profile.swim then
            for i = 1, 2 do SwimArm(st, i, st.phase, math.Clamp(amp, 0, 1), up, fwd) end
        end

        if fallT >= 0.3 then
            for _, f in ipairs(st.feet) do
                Cycle(f, st.phase, amp, curl, pelvisPos, up, fwd, chest,
                    profile.swim, profile.bicycle, floorZ, st.pedalDown)
            end
        end
    else
        SetTorsoMass(st, 1)
    end

    -- ===== swim posture: roll onto the stomach, one hand clamps the neck,
    -- the other hand rubs the floor, and the legs tuck in/out =====
    if st.swimPosture then
        SetTorsoMass(st, 1.15)

        -- roll face-down (opposite of the back posture bias)
        local worldUp = Vector(0, 0, 1)
        local _, _, rawFwd = RawFrame(st, rag)
        if rawFwd.z > -0.35 and IsValid(st.spine) then
            local axis = rawFwd:Cross(worldUp)
            if axis:LengthSqr() > 0.001 then
                axis:Normalize()
                local k = dt / 0.05
                st.spine:AddAngleVelocity(-axis * 24 * k)
                if IsValid(st.pelvis) then
                    st.pelvis:AddAngleVelocity(-axis * 13 * k)
                end
            end
        end

        -- tuck/extend the legs on a slow, readable cycle with random depth
        if now >= (st.swimLegNext or 0) then
            st.swimLegNext = now + math.Rand(0.5, 1.3)
            st.swimLegTuck = (math.random() < 0.5)
                and math.Rand(0.8, 1.0) or math.Rand(0.1, 0.35)
        end
        st.swimLegCur = Lerp(Blend(0.10), st.swimLegCur or 0.5, st.swimLegTuck or 0.5)
        st.swimPhase = (st.swimPhase or 0) + dt * 1.0 * math.pi * 2
        local chest = LerpVector(0.7, pelvisPos, st.spine:GetPos())
        for _, f in ipairs(st.feet) do
            Cycle(f, st.swimPhase, st.swimLegCur, 0, pelvisPos, up, fwd, chest,
                false, false, floorZ, false)
        end

        -- the free hand drags/rubs along the floor in front of the body
        local clutch = st.swimClutch or 1
        local free = 3 - clutch
        local hand, fore = st.hands[free], st.fore[free]
        local floorZ2 = floorZ or (pelvisPos.z - 25)
        local side = up:Cross(fwd)
        if side:LengthSqr() < 0.001 then side = Vector(0, 1, 0) end
        side:Normalize()

        -- upper torso rocks and shifts with the floor rubbing
        st.swimTorso = (st.swimTorso or 0) + dt * (2.0 + 1.0 * math.sin(now * 1.1))
        local trock = math.sin(st.swimTorso)
        local trock2 = math.sin(st.swimTorso * 1.7 + 0.6)
        if IsValid(st.spine) then
            st.spine:AddVelocity(side * trock * 9 + fwd * trock2 * 5)
            st.spine:AddAngleVelocity(up * trock * 15 + side * trock2 * 8)
        end
        if IsValid(st.pelvis) then
            st.pelvis:AddVelocity(side * -trock * 5)
            st.pelvis:AddAngleVelocity(up * trock2 * 6)
        end
        if IsValid(st.head) then
            st.head:AddVelocity(side * trock2 * 7 + up * trock * 4)
            st.head:AddAngleVelocity(up * trock * 11 + fwd * trock2 * 6)
        end

        st.swimRub = (st.swimRub or 0) + dt * (2.2 + 1.4 * math.sin(now * 0.9))
        local reach = fwd * (9 + 7 * math.sin(st.swimRub))
            + side * (11 * math.sin(st.swimRub * 0.63))
        local target = pelvisPos + reach
        target.z = floorZ2 + 2
        if IsValid(hand) then
            if IsValid(fore) then
                Pull(fore, LerpVector(0.45, hand:GetPos(), target), 0.5, 14, 360)
            end
            Pull(hand, target, 0.6, 18, 400)
        end

        -- small erratic jolts
        if now >= (st.nextSwimJolt or 0) then
            st.nextSwimJolt = now + math.Rand(0.4, 0.9)
            if IsValid(st.spine) then st.spine:AddVelocity(VectorRand() * 9) end
            if IsValid(st.pelvis) then st.pelvis:AddVelocity(VectorRand() * 6) end
        end
    end

    -- ===== back / arch posture biases =====
    if st.backPosture then
        local worldUp = Vector(0, 0, 1)
        local _, _, rawFwd = RawFrame(st, rag)
        -- tip the chest up until they are on their back (raw frame, not the
        -- pedalling flip, so "back" really means back)
        if rawFwd.z < 0.45 and IsValid(st.spine) then
            local axis = rawFwd:Cross(worldUp)
            if axis:LengthSqr() > 0.001 then
                axis:Normalize()
                st.spine:AddAngleVelocity(axis * 16 * (CFG.TICK / 0.05))
                if IsValid(st.pelvis) then
                    st.pelvis:AddAngleVelocity(axis * 9 * (CFG.TICK / 0.05))
                end
            end
        end
        -- log-roll side to side around the spine
        if now >= (st.nextBackRoll or 0) then
            st.nextBackRoll = now + math.Rand(1.4, 2.8)
            st.backRollSign = -(st.backRollSign or 1)
            st.backRollUntil = now + 0.5
        end
        if now < (st.backRollUntil or 0) and IsValid(st.spine) then
            local sign = st.backRollSign or 1
            local k = CFG.TICK / 0.05
            st.spine:AddAngleVelocity(up * 20 * sign * k)
            if IsValid(st.pelvis) then
                st.pelvis:AddAngleVelocity(up * 12 * sign * k)
            end
        end
    elseif st.archPosture then
        if IsValid(st.head) then
            st.head:AddVelocity(-fwd * 8 * (CFG.TICK / 0.05))
        end
        if IsValid(st.pelvis) then
            st.pelvis:AddVelocity(fwd * 4 * (CFG.TICK / 0.05))
        end
    end

    -- ===== small cuts: quiet knee buckle, both hands on the throat =====
    if st.smallCalm and not (st.crawl and st.crawlTurnStart)
        and not st.balanceBroken and fallT < 1 then
        local k = 1 - fallT
        local tipK = Smooth((fallT - 0.2) / 0.55)
        local lean = st.fallLean or fwd
        st.panicPhase = (st.panicPhase or 0) + math.min(dt * 1.6, 0.25)
        local chest2 = LerpVector(0.7, pelvisPos, st.spine:GetPos())
        local amp = 0.12 + 0.2 * fallT
        for _, f in ipairs(st.feet) do
            Cycle(f, st.panicPhase, amp, 0, pelvisPos, up, fwd, chest2, false, false, floorZ)
        end
        if tipK > 0 and IsValid(st.spine) then
            st.spine:AddVelocity(lean * 22 * tipK * k * dt)
            if IsValid(st.head) then st.head:AddVelocity(lean * 14 * tipK * k * dt) end
        end
    end

    -- ===== small cut: panic while the body buckles in slow motion =====
    if st.smallPanic and not st.smallCalm and fallT < 1 and not st.hedgehog then
        local k = 1 - fallT
        local tipK = Smooth((fallT - 0.2) / 0.55)
        local lean = st.fallLean or fwd

        -- knees give first, then the upper body slowly tips over
        st.panicPhase = (st.panicPhase or 0) + math.min(dt * 5.2, 0.5)
        local chest2 = LerpVector(0.7, pelvisPos, st.spine:GetPos())
        local amp = 0.22 + 0.38 * fallT
        for _, f in ipairs(st.feet) do
            Cycle(f, st.panicPhase, amp, 0, pelvisPos, up, fwd, chest2, false, false, floorZ)
        end

        if tipK > 0 and IsValid(st.spine) then
            st.spine:AddVelocity(lean * 30 * tipK * k * dt)
            if IsValid(st.head) then st.head:AddVelocity(lean * 22 * tipK * k * dt) end
        end

        -- scripted side wobble while the balance goes
        local side = up:Cross(fwd)
        if IsValid(st.spine) then
            st.spine:AddVelocity(side * math.sin((now - st.fallTime) * 3.4) * 12 * k * dt)
        end

        -- the free hand windmills; the other keeps pressing the neck
        local clutch = st.panicClutch or 1
        for i = 1, 2 do
            if i ~= clutch then
                SwimArm(st, i, st.panicPhase * 0.85, 0.6 * k, up, fwd)
            end
        end
    end

    -- small cuts: no reflexive kicking. Once they are down, the legs make an
    -- occasional slow bicycle stroke, with long rests between bursts.
    -- If the victim was already down when cut there is no fall to wait for.
    local gentleStart = st.downedSmall and 0.3 or 1
    if st.gentle and not st.hedgehog and not st.air and fallT >= gentleStart then
        if not st.gentleStarted then
            st.gentleStarted = true
            st.nextRoll = now + math.Rand(1.5, 3.0) -- let the body settle first
        end
    end
    if st.smallPedal and not st.hedgehog and not st.air and bodyDown
        and fallT >= gentleStart then
        if not st.smallPedalInit then
            st.smallPedalInit = true
            st.smallPedalNext = now + math.Rand(0.8, 1.8)
        end
        if not st.smallPedalOn and now >= (st.smallPedalNext or 0) then
            st.smallPedalOn = true
            st.smallPedalUntil = now + math.Rand(CFG.SLOW_PEDAL_BURST_MIN, CFG.SLOW_PEDAL_BURST_MAX)
        end
        if st.smallPedalOn then
            if now >= (st.smallPedalUntil or 0) then
                st.smallPedalOn = false
                st.smallPedalNext = now + math.Rand(CFG.SLOW_PEDAL_PAUSE_MIN, CFG.SLOW_PEDAL_PAUSE_MAX)
            else
                st.smallPedalPhase = (st.smallPedalPhase or 0)
                    + math.min(dt * CFG.SLOW_PEDAL_RATE * bloodRate * math.pi * 2, math.pi * 0.5)
                local chest = LerpVector(0.7, pelvisPos, st.spine:GetPos())
                local slowAmp = CFG.SLOW_PEDAL_AMP * kickDecay
                for _, f in ipairs(st.feet) do
                    Cycle(f, st.smallPedalPhase, slowAmp, 0, pelvisPos, up, fwd, chest,
                        false, true, floorZ, false)
                end
            end
        end
    end

    -- curl into a ball: head tips toward the knees
    if curl > 0 and st.feet[1].thigh and st.feet[2].thigh then
        local kneeMid = (st.feet[1].thigh:GetPos() + st.feet[2].thigh:GetPos()) * 0.5
        local pullBlend = st.hedgehog and 0.4 or 0.25
        Pull(st.head, kneeMid, pullBlend * curl, CFG.CURL_GAIN * (st.hedgehog and 0.6 or 0.4), st.hedgehog and 160 or 120)
    end

    -- keep the body from sliding forever after collapse
    -- (strong horizontal damping unless a roll burst just fired - the roll
    -- needs a moment of freedom, the rest of the time the body stays put)
    local rolling = now < (st.rollFreeUntil or 0)
    -- during the small-cut panic fall the body must be free to tip and flail;
    -- the stiff plant damping would otherwise cancel the slow topple
    if now - st.fallTime > 0.5 and not (st.smallPanic and fallT < 1)
        and not smallFloor and not st.swimPosture then
        local dampMul = rolling and 1 or 0.4 -- rolling: normal, otherwise stiff
        local planted = { st.spine, st.pelvis }
        if curl < 0.2 then table.insert(planted, st.head) end
        for _, p in ipairs(planted) do
            local v = p:GetVelocity()
            p:SetVelocity(Vector(v.x * Damp(profile.plantDamp * dampMul),
                v.y * Damp(profile.plantDamp * dampMul),
                math.min(v.z, CFG.MAX_UP_SPEED)))
        end
    end

    -- ROLL OVER (bullets: steady burst cycle; melee: occasional, only painful)
    if profile.rollEvery and not smallFloor then
        if now >= (st.nextRoll or 0) and not st.hedgehog then
            st.nextRoll = now + math.Rand(profile.rollEvery * 0.7, profile.rollEvery * 1.3)
            st.rollSign = -(st.rollSign or 1)
            st.rollFreeUntil = now + 0.6 -- let the shove actually move the body
            RollOver(st, up, fwd, violence, st.rollSign)
        end
    elseif not smallFloor and not st.smallCalm and not st.crawl and not st.smallPedal
        and not st.backPosture and not st.archPosture and not st.clutchPosture
        and (violence > 0.5 or (st.gentle and fallT >= gentleStart))
        and not st.hedgehog and now >= (st.nextRoll or 0) then
        if st.gentle then
            st.nextRoll = now + math.Rand(4.0, 6.5) -- slow side-to-side roll
        else
            st.nextRoll = now + math.Rand(2.5, 4.5) / (profile.rollRate * (0.5 + violence))
        end
        st.rollSign = -(st.rollSign or 1)
        st.rollFreeUntil = now + 0.5
        RollOver(st, up, fwd, math.max(violence, 0.3) * 0.5, st.rollSign)
    end
end

-- ===== artery dice (works for melee AND suicide AND bullet) =====
local function RemoveNeckArtery(org, ply)
    local removed = false
    for i = #org.arterialwounds, 1, -1 do
        local w = org.arterialwounds[i]
        if w[7] == "arteria" or w[4] == CFG.NECK_BONE then
            table.remove(org.arterialwounds, i)
            removed = true
        end
    end
    if removed then
        org.arteria = 0
        if IsValid(ply) then ply:SetNetVar("arterialwounds", org.arterialwounds) end
    end
    return removed
end

-- A missed suicide attempt still adds five skin wounds in ZCity's weapon
-- code (50 damage each). That is a lot of blood for a cut that missed the
-- artery, so collapse the neck wounds into at most two shallow scrapes.
local function ReduceNeckBleeding(ply, org)
    if not (org and org.wounds) then return end
    local kept = 0
    for i = #org.wounds, 1, -1 do
        local w = org.wounds[i]
        if w and w[4] == CFG.NECK_BONE then
            if kept >= 2 then
                table.remove(org.wounds, i)
            else
                w[1] = math.min((tonumber(w[1]) or 0) * 0.10, 1.0)
                kept = kept + 1
            end
        end
    end
    if IsValid(ply) then
        ply:SetNetVar("wounds", org.wounds)
        local rag = ply.FakeRagdoll or ply.RagdollDeath or ply:GetNWEntity("RagdollDeath")
        if IsValid(rag) then rag:SetNetVar("wounds", org.wounds) end
    end
end

-- A failed artery slash still has to be a nasty, bleeding cut: double the
-- size of the neck skin wounds that ZCity left behind (capped so repeats do
-- not snowball into an instant exsanguination).
local function DoubleNeckBleed(ply, org)
    if not (org and org.wounds) then return end
    local changed = false
    for _, w in ipairs(org.wounds) do
        if w and w[4] == CFG.NECK_BONE then
            local old = tonumber(w[1]) or 0
            local new = math.min(old * 2, 120)
            if new > old then
                w[1] = new
                changed = true
            end
        end
    end
    if changed and IsValid(ply) then
        ply:SetNetVar("wounds", org.wounds)
        local rag = ply.FakeRagdoll or ply.RagdollDeath or ply:GetNWEntity("RagdollDeath")
        if IsValid(rag) then rag:SetNetVar("wounds", org.wounds) end
    end
end

-- A self-inflicted cut with a SMALL weapon only finds the artery 1 time in 4:
-- the other three leave a survivable wound, and the victim keeps trying.
-- The result is cached per hit so ArteryRoll and the watch agree.
local function SuicideRoll(ply, hit, org)
    local stamp = (hit and hit.time) or math.floor(CurTime())
    if ply.ZC_SuicideRollAt == stamp then return ply.ZC_SuicideRollOK == true end
    ply.ZC_SuicideRollAt = stamp

    -- ZCity has already queued its generic "I can feel blood rushing..." line
    -- for the artery. Clear it so our own suicide thought can take that slot.
    if IsValid(ply) then
        ply.msgs = ply.msgs or {}
        ply.msgs["arteria"] = nil
    end

    local profile = GetProfile(hit and hit.class, false, hit and hit.snap)
    local smallCut = profile and profile.name == "small"
    local ok
    if not smallCut then
        ok = true
    else
        local cls = string.lower(tostring(hit and hit.class or ""))
        if string.find(cls, "pocketknife", 1, true)
            or string.find(cls, "pocket_knife", 1, true) then
            -- pocket knives: 70% chance to catch the artery
            ok = math.random(100) <= 70
        else
            -- hammer / other small weapons: keep the old 25%
            ok = math.random(4) == 1
        end
    end
    ply.ZC_SuicideRollOK = ok

    if not ok then
        RemoveNeckArtery(org, ply)
        ReduceNeckBleeding(ply, org)
        DoubleNeckBleed(ply, org)
        PickThought(ply, THOUGHTS.suicideFail)
        -- survivable hammer attempt: the body floods with adrenaline
        if IsHammerClass(HitClass(ply, hit)) then AdrenalineBoost(ply, 2) end
        -- left click again while the blade is still at the throat
        ply.ZC_NeckRetry = CurTime() + 0.35
        ply.ZC_NeckRetryUntil = CurTime() + 12
        ply.ZC_NeckRetryLatch = nil
        DebugPrint(ply, "[neckslash] suicide cut missed the artery (small weapon) - survivable, retry armed")
    else
        ply.ZC_NeckRetry = nil
        ply.ZC_NeckRetryUntil = nil
        ply.ZC_NeckRetryLatch = nil
        -- ZCity's own throat-cut input is bullet-gated in this build, so a
        -- successful roll must actually open the carotid itself.
        SeverNeckArtery(ply, org)
    end
    return ok
end

local function ArteryRoll(ply)
    if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
    if ply.ZC_NeckArteryRoll and CurTime() < ply.ZC_NeckArteryRoll then return end
    ply.ZC_NeckArteryRoll = CurTime() + 0.5

    local org = ply.organism
    local hit = ply.ZC_LastHit
    local suicide = (hit and hit.suicide) or (ply.suiciding and true or false)
    -- blunt weapons (fists, brass knuckles, crowbars...) can break a neck,
    -- they can never slice an artery open -- unless the cut is a deliberate
    -- suicide performed by a SWEP with CanSuicide = true
    if not CanSliceNeck(ply, hit, hit and hit.class, hit and hit.bullet) then
        DebugPrint(ply, "[neckslash] dice skipped: " .. tostring(hit and hit.class) .. " is not sharp")
        return
    end
    -- the throat is cut open whatever the artery dice say: clients paint the
    -- wound on the neck (and on every body the player becomes until respawn)
    ply:SetNWFloat("ZC_NeckSlitAt", CurTime())
    local has = ArteryCut(org)

    -- suicide: small weapons may miss the vital point (25% hit chance)
    if suicide then
        SuicideRoll(ply, hit, org)
        DebugPrint(ply, string.format("[neckslash] suicide dice: %s (ZCity wound: %s)",
            ply.ZC_SuicideRollOK and "SEVERED" or "missed", has and "yes" or "no"))
        return
    end

    -- a charged slash opens the throat every other time
    local suc = math.random(hit and hit.charged and CFG.ARTERY_CHANCE_CHARGED or CFG.ARTERY_CHANCE) == 1
    DebugPrint(ply, string.format("[neckslash] dice: %s (ZCity wound: %s)",
        suc and "SEVERED" or "missed", has and "yes" or "no"))

    if has and not suc then
        -- remove ZCity's neck artery wound(s): our dice says no
        RemoveNeckArtery(org, ply)
        -- a failed artery slash must still bleed twice as hard
        DoubleNeckBleed(ply, org)
    elseif not has and suc then
        -- cut the carotid ourselves. input_list.arteria now refuses melee cuts
        -- in this build, so use the trusted deliberate-cut path instead.
        SeverNeckArtery(ply, org)
    end
end

-- ===== the trigger =====
-- Normal hits already have a ZCity neck artery wound by the time AUTO_TRIGGER
-- calls us. Test commands and the context menu call ZC_NeckSlash directly, so
-- make sure a wound exists or the dead-watch will clear the effect immediately.
local function CreateNeckArtery(ply, org)
    if not IsValid(ply) or not org then return false end
    if type(org.arterialwounds) ~= "table" then org.arterialwounds = {} end
    return SeverNeckArtery(ply, org)
end

function ZC_NeckSlash(ply, weaponClass, bullet, sevOverride)
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() or ply.ZC_Neck then return false end

    local org = ply.organism
    if not org or not org.arterialwounds then
        DebugPrint(ply, "[neckslash] no organism - is the ZCity gamemode running?")
        return false
    end

    local now = CurTime()

    -- always consult the last real hit for weapon identity
    local hit = ply.ZC_LastHit
    if hit and now - (hit.time or 0) <= CFG.HIT_WINDOW then
        weaponClass = weaponClass or hit.class
        bullet = (bullet == nil) and hit.bullet or bullet
    elseif not weaponClass and hit and now - (hit.time or 0) <= 10 then
        weaponClass = hit.class -- keep it for the sharp check below
    end
    -- suicide is sticky: the watch can fire a moment after ZCity clears the
    -- flag, and the severity profile must never steal the suicide thought set
    local suicide = (hit and hit.suicide) or IsSuicideCut(ply, hit)
    local class = weaponClass or HitClass(ply, hit)
    local hammer = IsHammerClass(class)

    -- a small self-inflicted cut may have missed the artery: no effect at all,
    -- just a survivable wound and a disappointed line
    if suicide and not SuicideRoll(ply, hit, org) then return false end

    -- SHARP STEEL ONLY: brass knuckles, fists and blunt tools never slash a neck.
    -- Exception: a deliberate suicide cut with a SWEP that has CanSuicide = true
    -- (hammer, crowbar, ...) always opens the throat.
    if not bullet and not sevOverride and not CanSliceNeck(ply, hit, weaponClass, bullet) then
        DebugPrint(ply, "[neckslash] ignored " .. tostring(weaponClass) .. " (not a sharp weapon)")
        return false
    end

    local snap = hit and hit.snap
    local caliber = bullet and ((isstring(sevOverride) and sevOverride) or (hit and hit.caliber) or "medium") or nil
    if isstring(sevOverride) then sevOverride = nil end
    local profile, sev = GetProfile(weaponClass, bullet, snap, sevOverride, caliber)

    -- Direct test/context calls have no ZCity wound yet.
    if not ArteryCut(org) then
        CreateNeckArtery(ply, org)
    end

    -- a pocket knife that opens the carotid buys them a longer run before
    -- the collapse; the bleeding is slowed while they are still on their feet
    local classLower = string.lower(tostring(weaponClass or ""))
    local pocketArtery = profile.name == "small" and ArteryCut(org)
        and (classLower == "weapon_pocketknife"
            or string.find(classLower, "pocketknife", 1, true) ~= nil)
    local pocketStand = pocketArtery and
        math.Rand(CFG.POCKET_ARTERY_MIN, CFG.POCKET_ARTERY_MAX) or nil

    ply.ZC_NeckRetry = nil
    ply.ZC_NeckRetryUntil = nil
    ply.ZC_NeckRetryLatch = nil

    -- a large weapon no longer drops them on the same frame as the slash:
    -- they get half a second on their feet, then gravity takes over.
    local largeStand = (not bullet and profile.name == "large")
        and CFG.LARGE_STAND_DELAY or nil

    ply.ZC_Neck = {
        start = now,
        sev = sev or 0.5,
        profile = profile,
        dropped = false,
        dropDelay = (math.random() < CFG.KEEP_WEAPON_CHANCE) and nil or math.Rand(CFG.DROP_MIN, CFG.DROP_MAX),
        pocketArtery = pocketArtery and true or false,
        graceUntil = pocketStand and (now + pocketStand) or nil,
        stumbleWanted = pocketStand or largeStand
            or ((bullet or profile.instantFallChance >= 1) and 0
                or (math.random() < (profile.instantFallChance or 0) and 0
                    or math.Rand(profile.stumbleMin, profile.stumbleMax))),
        nextThought = now + math.Rand(1.5, 2.5),
        out = org.otrub and true or false, -- slashed already out: no sounds
        suicide = suicide and true or false,
        hammer = hammer and true or false,
        pain = profile.painBurst,
        press = {},
        fallen = false,
        wasDowned = IsValid(ply.FakeRagdoll),
        letGoAt = (IsValid(ply.FakeRagdoll) and IsValid(ply.FakeRagdoll.ConsLH))
            and (now + math.Rand(CFG.LET_GO_MIN, CFG.LET_GO_MAX)) or nil,
        smallPanic = (profile.name == "small" and not bullet),
        music = #VICTIM_MUSIC > 0 and VICTIM_MUSIC[math.random(#VICTIM_MUSIC)] or CFG.MUSIC_FILE,
    }
    local st = ply.ZC_Neck
    if (ply:GetNWFloat("ZC_NeckSlitAt", 0)) <= 0 then ply:SetNWFloat("ZC_NeckSlitAt", now) end
    -- The cut takes the body over immediately: no brain posture or seizure may
    -- start (or keep running) between this line and the first tick.
    ClaimNeckPriority(ply, st)
    -- A small cut stumbles on its feet before the collapse, as in the old
    -- behaviour. No scripted floor cycling for it.
    st.smallCalm = false
    st.smallPedal = false
    -- Persistent, because ZCity's PlayerDeath cleanup can clear the state table
    -- before its DoPlayerDeath/Ragdoll_Create code copies the old run speed.
    -- Every profile needs this: a running victim must not launch the body.
    ply.ZC_NoLaunch = true

    -- a successful hammer cut that the victim survives the first seconds of
    -- should leave them running on adrenaline, not just slowly bleeding out
    if st.suicide and st.hammer then AdrenalineBoost(ply, 2) end

    -- scale ZCity's existing artery wound by the weapon's severity
    if ArteryCut(org) and (profile.woundMult ~= 1 or profile.sprayMult ~= 1) then
        for _, w in ipairs(org.arterialwounds) do
            if w[7] == "arteria" then
                w[1] = w[1] * profile.woundMult
                w[6] = w[6] * profile.sprayMult
            end
        end
    end
    ply:SetNetVar("arterialwounds", org.arterialwounds)

    -- instant pain burst
    if type(org.avgpain) == "number" then
        org.avgpain = math.max(org.avgpain, profile.painBurst * CFG.PAIN_CAP)
    end

    NeckFountain(ply, st, st.sev, bullet == true)
    PlaySlashSound(ply, st.out)
    if st.suicide then
        -- The first thing after a self-inflicted cut must be a suicide note,
        -- not ZCity's generic artery line. st.suicideCutSaid also stops the
        -- regular thought tick from falling back to suicideStand immediately.
        st.suicideCutSaid = true
        PickThought(ply, THOUGHTS.suicideCut)
        st.thoughtStage = "suicideStand"
        st.lastStageThought = now
        st.nextThought = now + math.Rand(CFG.THOUGHT_MIN or 2.0, CFG.THOUGHT_MAX or 5.0)
    else
        Think(ply, "slash", profile)
        st.thoughtStage = (bullet == true and "air")
            or (profile.name == "small" and "balance" or "stumble")
        st.lastStageThought = now
    end
    SendState(ply, true, org.blood, org.pulse or 70, st.out, st.sev)
    timer.Simple(CFG.MUSIC_DELAY, function()
        -- exactly once per effect: a repeat send would restart the song
        if IsValid(ply) and ply.ZC_Neck == st and not st.out and not st.musicSent then
            st.musicSent = true
            st.musicOn = true
            SendMusic(ply, true, st.music)
        end
    end)

    st.isBullet = bullet == true
    st.caliber = caliber
    -- the neck cut's own stagger replaces a knockdown stagger in progress
    if hg.ClearKnockdownStagger then hg.ClearKnockdownStagger(ply) end

    -- Anyone cut by someone else lets go of their weapon at once: both hands
    -- go to the throat. (A self-cut keeps the weapon until after the fall.)
    ply:SetNWBool("ZC_NeckActive", true)
    if not st.suicide then
        st.dropDelay = nil
        st.dropped = true
        if not IsValid(ply.FakeRagdoll) then GentleDrop(ply, st) end
        ply:SetNWBool("ZC_NeckBoth", true)
    end

    -- Ragdoll stumble once the legs go (the stumble controller): its length
    -- by weapon size / calibre. Heavy calibre has none: the body drops.
    local name = profile.name
    if bullet then
        if caliber == "light" then
            st.rstumble = math.Rand(CFG.RSTUMBLE_LIGHTCAL_MIN, CFG.RSTUMBLE_LIGHTCAL_MAX)
            st.stumbleSpeed = 85
        elseif caliber == "medium" then
            st.rstumble = math.Rand(CFG.RSTUMBLE_MEDCAL_MIN, CFG.RSTUMBLE_MEDCAL_MAX)
            st.stumbleSpeed = 110
        else
            st.rstumble = 0
            -- the posturing death: a heavy round through the neck often
            -- ends in the brain-injury posture and death within seconds
            st.postureDeath = math.random() < CFG.HEAVY_POSTURE_DEATH
        end
        st.oneHand = caliber == "heavy" and math.random(2) == 1
    elseif name == "small" then
        st.rstumble = math.Rand(CFG.RSTUMBLE_SMALL_MIN, CFG.RSTUMBLE_SMALL_MAX)
        st.steerStumble = true
        st.stumbleSpeed = 80
    elseif name == "large" then
        st.rstumble = math.Rand(CFG.RSTUMBLE_LARGE_MIN, CFG.RSTUMBLE_LARGE_MAX)
        st.stumbleSpeed = 120
    else
        st.rstumble = math.Rand(CFG.RSTUMBLE_NORMAL_MIN, CFG.RSTUMBLE_NORMAL_MAX)
        st.stumbleSpeed = 100
    end
    -- a self-inflicted cut keeps the weapon in one hand: only one hand holds
    if st.suicide then st.oneHand = true end
    -- Everyone cut while on their feet staggers first (PanicStand): they stay
    -- a real, animated player whose steps lurch, drift and turn, a hand at
    -- the throat, until the legs go and the body topples the way it was
    -- stumbling (DoFall). Small cuts keep their long profile range; every
    -- other cut gets a guaranteed stagger instead of an instant drop.
    local standing = not IsValid(ply.FakeRagdoll)
        and (ply:OnGround() or GroundBelow(ply, ply, ply:GetPos() + Vector(0, 0, 4), 14))
        and ply:WaterLevel() < 2
    if standing and not pocketStand then
        if bullet then
            -- shot through the neck: straight into the stumble / collapse
            st.stumbleWanted = 0
        elseif profile.name == "large" then
            st.stumbleWanted = math.Rand(CFG.STUMBLE_LARGE_MIN, CFG.STUMBLE_LARGE_MAX)
        else
            st.stumbleWanted = math.max(st.stumbleWanted or 0, CFG.STUMBLE_MIN_STANDING)
        end
    end
    if standing and (st.stumbleWanted or 0) > 0 then
        st.standStart = now
        st.standUntil = now + st.stumbleWanted -- stays a normal standing player until then
        ply:SetNWVector("ZC_NeckStaggerVel", vector_origin)
        ply:SetNWBool("ZC_NeckStagger", true)
    else
        st.stumbleWanted = 0
        DoFall(ply, st.isBullet, sev or 0.5)
    end

    timer.Create("ZC_Neck_" .. ply:EntIndex(), CFG.TICK, 0, function() Tick(ply) end)
    DebugPrint(ply, string.format("[neckslash] weapon=%s -> %s (severity %.2f) | %s | bullet=%s suicide=%s keepWeapon=%s",
        tostring(weaponClass or "unknown"), profile.name, st.sev,
        (st.stumbleWanted or 0) > 0 and string.format("stands %.1fs, then falls", st.stumbleWanted) or "falls instantly",
        tostring(bullet == true), tostring(suicide), tostring(st.dropDelay == nil)))
    return true
end

-- ===== record what weapon last hurt each player =====
local function VictimOf(ent)
    if not IsValid(ent) then return end
    if ent:IsPlayer() then return ent end
    if ent:IsRagdoll() then
        local p = ent.ply
        if not IsValid(p) then p = ent:GetNWEntity("ply") end
        -- only the player's CURRENT body: an old corpse keeps .ply after
        -- respawn, and hits on it used to count as hits on the living player
        if IsValid(p) and p:IsPlayer() and (p.FakeRagdoll == ent
            or (not p:Alive() and p:GetNWEntity("RagdollDeath") == ent)) then
            return p
        end
    end
end

local function RecordHit(victim, dmg, headGroup)
    local inflictor, attacker = dmg:GetInflictor(), dmg:GetAttacker()
    local wep
    if IsValid(inflictor) and inflictor:IsWeapon() then
        wep = inflictor
    elseif IsValid(attacker) and attacker:IsPlayer() then
        wep = attacker:GetActiveWeapon()
    end
    local snap
    if not wep and IsValid(victim) and victim:IsPlayer() then
        -- bare dmginfo (the in-game throat-cut suicide): assume own weapon
        wep = victim.GetActiveWeapon and victim:GetActiveWeapon() or nil
        if IsValid(wep) and wep.IsWeapon and wep:IsWeapon() then
            snap = Snapshot(wep)
        end
    end
    if not snap then snap = Snapshot(wep) end

    local bullet = dmg:IsBulletDamage() or bit.band(dmg:GetDamageType(), bit.bor(DMG_BULLET, DMG_BUCKSHOT)) ~= 0
    -- ZCity's self-inflicted cut runs the HomigradDamage hook with no attacker
    -- set, so trust the victim's suiciding flag as well as a matching attacker.
    -- (someone ELSE cutting you while your weapon is at your throat is not
    -- a suicide; the suicide flag only counts for a hit with no other attacker,
    -- from a weapon that really allows a self-cut)
    local otherAttacker = IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim
    local ownWep = IsValid(victim) and victim.GetActiveWeapon and victim:GetActiveWeapon()
    local suicide = (IsValid(victim) and victim.suiciding and not otherAttacker
            and IsValid(ownWep) and WeaponCanSuicide(ownWep) and true)
        or (IsValid(attacker) and attacker == victim)
        or false

    local old = victim.ZC_LastHit
    -- fall / bleed damage must not overwrite the suicide cut that just happened
    if not suicide and old and old.suicide
        and CurTime() - (old.time or 0) < CFG.HIT_WINDOW
        and not (IsValid(attacker) and attacker:IsPlayer()) then
        suicide = true
    end
    if not snap and old and CurTime() - old.time < 3 then return end

    -- melee hit near the neck? the artery dice listens for this
    local melee = snap and snap.melee and not bullet
    -- The hit must land ON the neck (collar to jaw). HITGROUP_HEAD alone is
    -- not enough: ZCity reports torso/upper-chest slashes with it, which is
    -- what made chest stabs cut throats. A self-cut always counts.
    local neck = false
    local pos = dmg.GetDamagePosition and dmg:GetDamagePosition() or nil
    if suicide and melee then
        neck = true
    elseif pos then
        neck = hg.IsNeckHit(Ent(victim), pos)
    end
    -- the same hit arrives through two hooks: keep a neck verdict from the first
    if not neck and old and old.neck and CurTime() - (old.time or 0) < 0.05 then
        neck = true
    end

    -- calibre, for bullet neck hits: the biggest damage number seen for this
    -- hit (EntityTakeDamage and HomigradDamage both report it) plus the ammo
    local amount = dmg:GetDamage()
    local caliber
    if bullet then
        if old and old.bullet and CurTime() - (old.time or 0) < 0.05 then
            amount = math.max(amount, old.amount or 0)
        end
        local ammo = string.lower(tostring(game.GetAmmoName(dmg:GetAmmoType() or -1) or ""))
        if string.find(ammo, "22", 1, true) and not string.find(ammo, "223", 1, true) then
            caliber = "light"
        elseif amount <= CFG.CAL_LIGHT_DMG then
            caliber = "light"
        elseif amount >= CFG.CAL_HEAVY_DMG then
            caliber = "heavy"
        else
            caliber = "medium"
        end
    end

    victim.ZC_LastHit = {
        snap = snap,
        class = snap and snap.class or (IsValid(wep) and wep:GetClass() or nil),
        bullet = bullet and true or false,
        suicide = suicide and true or false,
        melee = melee and true or false,
        time = CurTime(),
        amount = amount,
        caliber = caliber,
        neck = neck and true or false,
        -- a charged swing (homigrad/melee_combat/sh_melee_charge.lua)
        charged = (melee and not suicide and IsValid(wep) and wep.hgSwing ~= nil) and true or false,
    }

    if melee and neck then
        timer.Simple(0, function() ArteryRoll(victim) end)
    end
end

hook.Add("EntityTakeDamage", "ZC_NeckRecordHit", function(target, dmg)
    local victim = VictimOf(target)
    if not victim or not victim:IsPlayer() or dmg:GetDamage() <= 0 then return end
    RecordHit(victim, dmg)
end)

hook.Add("HomigradDamage", "ZC_NeckRecordHit2", function(ply, dmgInfo, hitgroup, ent, harm)
    if IsValid(ply) and ply:IsPlayer() and dmgInfo and dmgInfo.GetInflictor then
        local neckGroup = (hitgroup == HITGROUP_HEAD) or nil
        RecordHit(ply, dmgInfo, neckGroup)
    end
end)

-- ===== control, voice, weapons =====
-- ZCity copies the player's velocity onto a new ragdoll. Ragdoll_Create fires
-- after that copy, so this catches every death/fake creation path that our
-- small-cut state might not reach (death can clear ply.ZC_Neck first).
hook.Add("Ragdoll_Create", "ZC_NeckNoLaunch", function(ply, rag)
    if IsValid(ply) and ply.ZC_NoLaunch then StopLaunch(ply, rag) end
end)

hook.Add("DoPlayerDeath", "ZC_NeckNoLaunchDeath", function(ply)
    if not IsValid(ply) or not ply.ZC_NoLaunch then return end
    local v = ply:GetVelocity()
    SetPlyVel(ply, Vector(0, 0, math.min(v.z, 0)))
    timer.Simple(0, function()
        if IsValid(ply) then
            StopLaunch(ply, ply.FakeRagdoll or ply.RagdollDeath or ply:GetNWEntity("RagdollDeath"))
        end
    end)
end)

-- dead: stop every neck sound at once (scream, gurgles, client voice)
hook.Add("PlayerDeath", "ZC_NeckSoundsOnDeath", function(ply)
    if not IsValid(ply) then return end
    if ply.ZC_Neck then StopSlashSound(ply, ply.ZC_Neck) end
    SendVoice(ply, nil)
end)

hook.Add("Should Fake Up", "ZC_NeckNoGetUp", function(ply)
    if CFG.LOCK_GET_UP and ply.ZC_Neck then return false end
end)

local function ControlLost(ply)
    local st = ply.ZC_Neck
    if not st or not st.fallen then return false end
    -- a small cut's stumble reads WASD to steer the stagger (the stumble
    -- controller itself keeps the ragdoll from being driven by the keys)
    if st.stumblePending and st.steerStumble then return false end
    -- Small neck cuts: one second of ragdoll control after landing. If the
    -- slow pedal was selected, torso/arm control stays.
    if SmallFloorControl(ply, st) then return false end
    return true
end

hook.Add("CanControlFake", "ZC_NeckNoControl", function(ply, rag)
    if ControlLost(ply) then return false end
end)

hook.Add("StartCommand", "ZC_NeckNoInput", function(ply, cmd)
    -- A missed throat cut does not cancel the attempt: a fresh left click
    -- re-arms the weapon's own suicide animation and rolls the cut again.
    local attackDown = cmd:KeyDown(IN_ATTACK)
    if not attackDown then ply.ZC_NeckRetryLatch = nil end
    if not ply.ZC_Neck and ply:Alive() and attackDown
        and not ply.ZC_NeckRetryLatch and ply.ZC_NeckRetry
        and CurTime() >= ply.ZC_NeckRetry
        and CurTime() <= (ply.ZC_NeckRetryUntil or 0) then
        local retryWep = ply:GetActiveWeapon()
        if IsValid(retryWep) and WeaponCanSuicide(retryWep) then
            ply.ZC_NeckRetryLatch = true
            ply.ZC_NeckRetry = nil
            ply.suiciding = true
            ply.startsuicide = CurTime()
            retryWep.SuicideStart = nil
            retryWep.cutthroat = nil
            net.Start("ZC_NeckRetryAnim")
            net.Send(ply)
        end
    end

    -- Pre-block ZCity's generic "I can feel blood rushing from my neck..."
    -- notification for a deliberate cut. ZCity fires it inside the weapon's
    -- attack think, after this hook, so setting the message key here makes
    -- Notify() refuse it before it is ever queued.
    if SERVER and ply.suiciding and cmd:KeyDown(IN_ATTACK) then
        local wep = ply:GetActiveWeapon()
        if WeaponCanSuicide(wep) then
            ply.msgs = ply.msgs or {}
            ply.msgs["arteria"] = true
        end
    elseif SERVER and ply.msgs and ply.msgs["arteria"] == true then
        -- they let go before the cut: do not leave the artery message blocked
        ply.msgs["arteria"] = nil
    end
    if ControlLost(ply) then
        cmd:ClearMovement()
        cmd:ClearButtons()
    elseif ply:GetNWBool("ZC_NeckStagger", false) and ply:Alive() then
        -- Standing with an open throat: the player walks wherever THEY want,
        -- only weaker as the blood goes (the same scaling runs on the client
        -- for prediction). No sprinting, no jumping.
        NX.ScaleStandingMove(ply, cmd)
    end
end)

-- victim can't TALK after the slice, but still hears everyone around them.
-- (This hook runs for every listener/talker pair whether anyone speaks or not,
-- so it must not be used to detect talking.)
hook.Add("PlayerCanHearPlayersVoice", "ZC_NeckVoice", function(listener, talker)
    local st = IsValid(talker) and talker.ZC_Neck
    if st and CFG.DISABLE_VOICE then
        return false, false
    end
end)

hook.Add("PlayerSwitchWeapon", "ZC_NeckBlock", function(ply)
    local st = ply.ZC_Neck
    if st and st.fallen then return true end
end)
hook.Add("PlayerCanPickupWeapon", "ZC_NeckBlock", function(ply)
    local st = ply.ZC_Neck
    if st and st.fallen then return false end
end)

local function Clear(ply)
    if not IsValid(ply) then return end
    local st = ply.ZC_Neck
    -- Only the cut itself releases the claim. A short timestamp grace remains
    -- so the death ragdoll created during cleanup still cannot posture.
    if st then ReleaseNeckPriority(ply) end
    -- if a hammer cut was survived (wound healed / effect ended while alive),
    -- leave them with the adrenaline surge
    if st and st.suicide and st.hammer and st.fallen and ply:Alive() then
        AdrenalineBoost(ply, 2)
    end
    ClearPanic(ply, st)
    RestoreMass(st)
    StopSlashSound(ply, st)
    if not ply:Alive() then
        SendMusicStopNow(ply)
        ply.ZC_NeckMute = CurTime() + 2
        local ent = Ent(ply)
        if IsValid(ent) then ent.ZC_NeckMute = CurTime() + 2 end
    end
    ClearClient(ply) -- ALWAYS tell the client, even if the server already forgot the effect
    if ply:Alive() then
        -- The small-cut launch guard must not survive into a later, unrelated
        -- ragdoll (trip, fall, another injury).
        ply.ZC_NoLaunch = nil
        ResetStandingArm(ply)
    end
    ply:SetNWBool("ZC_NeckDown", false)
    ply:SetNWBool("ZC_NeckActive", false)
    ply:SetNWBool("ZC_NeckBoth", false)
    if st and IsValid(st.stumbleRag) and hg.StopRagdollStumble then
        hg.StopRagdollStumble(st.stumbleRag)
    end
    ply.ZC_NeckRetry = nil
    ply.ZC_NeckRetryUntil = nil
    ply.ZC_NeckRetryLatch = nil
    ply.ZC_Neck = nil
    timer.Remove("ZC_Neck_" .. ply:EntIndex())
end
hook.Add("PlayerSpawn", "ZC_NeckReset", function(ply)
    -- Fake-up calls Spawn() to restore the entity; it must not tear down an
    -- active neck cut. Real respawn/death paths still clear the state.
    if OverrideSpawn or (IsValid(ply) and ply.hg_fake_exiting) then return end
    Clear(ply)
    -- a real respawn: the throat wound decal goes (Clear also runs on death,
    -- where the corpse must keep it, so it is reset only here)
    if IsValid(ply) then ply:SetNWFloat("ZC_NeckSlitAt", 0) end
end)
hook.Add("PostPlayerDeath", "ZC_NeckReset", Clear)
hook.Add("PlayerDeath", "ZC_NeckReset", Clear)        -- first argument is the victim
hook.Add("PlayerSilentDeath", "ZC_NeckReset", Clear)
-- ZCity's own events (underscore / space variants). Their gamemode fires these
-- instead of the standard ones, which is why cleanup was being missed.
hook.Add("Player_Death", "ZC_NeckReset", Clear)
hook.Add("Player Spawn", "ZC_NeckReset", Clear)

-- respawn is the only place the launch guard may be cleared; death cleanup
-- must keep it until ZCity has created the final ragdoll.
hook.Add("PlayerSpawn", "ZC_NeckNoLaunchReset", function(ply)
    if IsValid(ply) then ply.ZC_NoLaunch = nil end
end)

-- death stops the song; going unconscious stops it in Tick. Nothing else may.
local function StopNeckMusic(ply)
    if IsValid(ply) then SendMusicStopNow(ply) end
end
hook.Add("PostPlayerDeath", "ZC_NeckMusicStop", StopNeckMusic)
hook.Add("PlayerDeath", "ZC_NeckMusicStop", StopNeckMusic)
hook.Add("PlayerSilentDeath", "ZC_NeckMusicStop", StopNeckMusic)
hook.Add("Player_Death", "ZC_NeckMusicStop", StopNeckMusic)

-- safety net: if ZCity kills / respawns a player some other way and none of
-- those hooks fire, this still cleans up. It must NOT end the effect just
-- because the ragdoll is missing for a moment: the trigger would immediately
-- create a fresh effect and the blood screen would restart. While the victim
-- is alive with a cut artery, the effect runs until they go unconscious or die.
timer.Create("ZC_NeckDeadWatch", 0.5, 0, function()
    for _, ply in ipairs(player.GetAll()) do
        local st = ply.ZC_Neck
        if st then
            if not ply:Alive() then
                Clear(ply)
            elseif not (ply.organism and ArteryCut(ply.organism)) then
                -- the wound is gone (healed or removed): the effect is over
                Clear(ply)
            end
        end
    end
end)

-- Bullet-triggered ragdolls are off by default: a headshot already runs the
-- engine's head/gib damage path, and starting the full neck ragdoll on the
-- same victim could hard-crash the engine. Melee, the context menu and the
-- test commands still work; enable this if you want bullet auto-triggers.
local allowBulletNeck = CreateConVar("hg_neckslash_bullets", "1", FCVAR_ARCHIVE,
    "Allow the neck-slash ragdoll effect to auto-trigger from bullet hits")

if CFG.AUTO_TRIGGER then
    timer.Create("ZC_NeckWatch", 0.1, 0, function()
        for _, ply in ipairs(player.GetAll()) do
            if ply:Alive() and not ply.ZC_Neck and ply.organism and ArteryCut(ply.organism) then
                -- only a sharp weapon, a bullet, or the player's own CanSuicide
                -- weapon may turn that wound into our effect; blunt hits are left alone
                local hit = ply.ZC_LastHit
                if CanSliceNeck(ply, hit, hit and hit.class, hit and hit.bullet) then
                    local bullet = hit and hit.bullet
                    if not bullet or allowBulletNeck:GetBool() then
                        ZC_NeckSlash(ply)
                    end
                end
            end
        end
    end)
end

-- ===== melee held up against the throat: hesitation before the cut =====
timer.Create("ZC_NeckHesitate", 0.1, 0, function()
    local now = CurTime()
    for _, ply in ipairs(player.GetAll()) do
        -- Only while the weapon is actually held to the throat: the weapon
        -- must allow suicide (its own pose plays), not be reloading, and the
        -- suicide toggle must have stayed on for a moment (a press with a
        -- weapon that can't do it is reset by the weapon base straight away).
        local atThroat = false
        if ply:Alive() and not ply.ZC_Neck and ply.suiciding then
            local wep = ply:GetActiveWeapon()
            local melee = IsValid(wep) and (wep.ismelee or wep.ismelee2
                or wep.DamagePrimary ~= nil)
            atThroat = (melee and IsValid(wep) and wep.CanSuicide == true and not wep.reload) and true or false
        end
        if atThroat then
            ply.ZC_ThroatSince = ply.ZC_ThroatSince or now
            if now - ply.ZC_ThroatSince >= 0.35 and now >= (ply.ZC_NextHesitate or 0) then
                ply.ZC_NextHesitate = now + math.Rand(4, 7)
                PickThought(ply, THOUGHTS.hesitate)
            end
        else
            ply.ZC_ThroatSince = nil
        end
    end
end)

-- ===== test commands =====
--   neckslash_test                 melee, severity from your last weapon
--   neckslash_test small|medium|large   or a number 0..1 for a direct severity
--   neckslash_test bullet
--   neckslash_suicide              force the suicide thought set
--   neckslash_reset
--   neckslash_axes                 debug body axes
local function ResolveTestPly(ply)
    if IsValid(ply) then return ply end
    if IsListenServerHost then
        local ok, host = pcall(IsListenServerHost)
        if ok and IsValid(host) then return host end
    end
    return player.GetAll()[1]
end

local function RunNeckTest(ply, args)
    local caller = ply
    ply = ResolveTestPly(ply)
    if IsValid(caller) and not IsServerOwner(caller) then
        caller:ChatPrint("[neckslash] admin only")
        return
    end
    if not IsValid(ply) then
        return
    end
    local a = (args and args[1]) or nil
    local words = { small = 0.12, medium = 0.5, normal = 0.5, large = 0.9 }
    local sev = words[a] or tonumber(a)
    if a == "bullet" then
        -- neckslash_test bullet [light|medium|heavy] [death]
        local cal = args[2]
        if cal ~= "light" and cal ~= "heavy" then cal = "medium" end
        ply.ZC_LastHit = nil -- the test decides, not an old hit
        ZC_NeckSlash(ply, nil, true, cal)
        local st = ply.ZC_Neck
        if st and cal == "heavy" and args[3] ~= nil then
            st.postureDeath = (args[3] == "death")
        end
        return
    end
    ZC_NeckSlash(ply, (not sev) and a or nil, nil, sev)
end

local function RunNeckSuicide(ply)
    local caller = ply
    ply = ResolveTestPly(ply)
    if IsValid(caller) and not IsServerOwner(caller) then
        caller:ChatPrint("[neckslash] admin only")
        return
    end
    if not IsValid(ply) then return end
    ply.ZC_LastHit = {
        snap = Snapshot(ply:GetActiveWeapon()),
        class = "weapon_melee",
        bullet = false, suicide = true, melee = true,
        time = CurTime(), amount = 50,
    }
    ZC_NeckSlash(ply, nil, false, 0.5)
end

local function RunNeckReset(ply)
    local caller = ply
    ply = ResolveTestPly(ply)
    if IsValid(caller) and not IsServerOwner(caller) then
        caller:ChatPrint("[neckslash] admin only")
        return
    end
    if not IsValid(ply) then return end
    Clear(ply)
end

local function RunNeckAxes(ply)
    local caller = ply
    ply = ResolveTestPly(ply)
    if IsValid(caller) and not IsServerOwner(caller) then
        caller:ChatPrint("[neckslash] admin only")
        return
    end
    if not IsValid(ply) then return end
    local rag = ply.FakeRagdoll
    if not IsValid(rag) then DebugPrint(ply, "[neckslash] go ragdoll first") return end
    local pelvis, spine = Phys(rag, "ValveBiped.Bip01_Pelvis"), Phys(rag, "ValveBiped.Bip01_Spine2")
    if not (pelvis and spine) then return end
    local fr = { pelvis = pelvis, spine = spine, spineBone = rag:LookupBone("ValveBiped.Bip01_Spine2"), flip = false }
    local pos, up, fwd = RawFrame(fr, rag)
    debugoverlay.Line(pos, pos + up * 30, 8, Color(0, 255, 0), true)
    debugoverlay.Line(pos, pos + fwd * 30, 8, Color(0, 120, 255), true)
    DebugPrint(ply, "[neckslash] green = up, blue = pedalling front")
end

concommand.Add("neckslash_test", function(ply, cmd, args) RunNeckTest(ply, args) end)
concommand.Add("neckslash_suicide", function(ply) RunNeckSuicide(ply) end)
concommand.Add("neckslash_reset", function(ply) RunNeckReset(ply) end)
concommand.Add("neckslash_axes", function(ply) RunNeckAxes(ply) end)

net.Receive("ZC_NeckTest", function(_, ply)
    local which = net.ReadString()
    local args = net.ReadTable()
    if which == "test" then
        RunNeckTest(ply, args)
    elseif which == "suicide" then
        RunNeckSuicide(ply)
    elseif which == "reset" then
        RunNeckReset(ply)
    elseif which == "axes" then
        RunNeckAxes(ply)
    end
end)

concommand.Add("neckslash_status", function(ply)
    local who = IsValid(ply) and ply:Nick() or "server"
    print("[neckslash] status requested by " .. who)
    print("[neckslash] ZC_NeckSlash:", tostring(isfunction(ZC_NeckSlash)))
    print("[neckslash] auto trigger:", tostring(timer.Exists("ZC_NeckWatch")))
    print("[neckslash] hesitate timer:", tostring(timer.Exists("ZC_NeckHesitate")))
    print("[neckslash] players:", #player.GetAll())
end)

-- ZCity's "Reset organism" / respawn: fully clear the neck effect too.
hook.Add("Org Clear", "ZC_NeckOrgClear", function(org)
    if type(org) ~= "table" or not IsValid(org.owner) then return end
    local ply = org.owner
    if not ply:IsPlayer() and hg and hg.RagdollOwner then
        local owner = hg.RagdollOwner(ply)
        if IsValid(owner) then ply = owner end
    end
    if IsValid(ply) and ply:IsPlayer() then
        Clear(ply)
        ply.ZC_LastThought = nil
    end
end)
