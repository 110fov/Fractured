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
    ARTERY_CHANCE_CHARGED = 1,  -- a charged slash across the throat always opens it
    ARTERY_CHANCE     = 5,      -- melee neck slash: 1-in-5 severs the carotid
    ARTERY_CHANCE_BULLET = 3,   -- shot through the neck: 1-in-3, always for sniper rounds
    NECK_HIT_DIST     = 16,         -- (unused: hits are checked with hg.IsNeckHit)
    CAL_LIGHT_DMG     = 26,         -- bullet damage at/below this = light (.22, 9mm...)
    CAL_HEAVY_DMG     = 45,         -- at/above this = heavy (7.62, .50AE, rifles...)
    HEAVY_POSTURE_DEATH = 0.45, 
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
    DROP_MAX          = 1.0,
    LET_GO_MIN        = 0.35,   -- ragdoll holding a ledge/prop releases shortly after the cut
    LET_GO_MAX        = 0.9,

    STUMBLE_SMALL_MIN  = 1.0,
    STUMBLE_SMALL_MAX  = 5.0,
    STUMBLE_NORMAL_MIN = 0.3,
    STUMBLE_NORMAL_MAX = 3.0,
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
    POCKET_ARTERY_MIN = 2.5,
    POCKET_ARTERY_MAX = 5,
    POCKET_ARTERY_DRAIN = 0.35, -- bleeding is slowed while they are still running

    SUPPRESS_SOUND_PATHS = {
        "zcitysnd/real_sonar",      -- cough / wheeze spam
        "snds_jack_hmcd_breathing", -- laboured breathing
        "vomit/",
    },

    DROWN_TIME       = 7,
    WATER_CLOUD_EVERY = 0.5,

    MUSIC_FOLDER     = "neckslash/victimmusic",
    MUSIC_FILE       = "neckslash/victimmusic/fixedgoodnight.mp3", -- fallback if folder empty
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
    SMALL_CLASSES = { "weapon_pocketknife", "weapon_hg_scissors", "weapon_hammer", "weapon_hg_bottlebroken",
        "weapon_hg_bottlebroken2", "weapon_hg_bottlebroken3", "weapon_hg_bottlebroken4", "weapon_hg_beer_broken", "weapon_hg_wine_broken", "weapon_hg_whiskey_broken", "weapon_hg_boxcutter", "weapon_hg_swissknife", "weapon_hg_pushdagger" },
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
-- more: units of slack around it (a knife in slash mode)
function hg.IsNeckHit(ent, pos, more)
    more = more or 0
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
    if along < -1.0 - more or along > len + 1.0 + more then return false end
    return (rel - axis * along):LengthSqr() <= (6 + more) ^ 2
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
    for i = 1, 16 do
        local m = Material(string.format("particle/smokesprites_%04d", i))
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
    NX.MIST_HOLD = 0.8         -- seconds the mist stays with the limb
    NX.MIST_ALPHA = 0.62       -- everything about it is thin: you see through it
    NX.MIST_SIZE = 0.82
    NX.MIST_COAST = 60         -- fastest it may still be gliding when it lets go

    -- How a cloud looks depends on what made it (hg.BloodMist picks one):
    -- r = red range, keep = how much of the colour is left at the end, rust =
    -- turns brownish, the rest are multipliers
    NX.MIST_STYLES = {
        [0] = { r = { 126, 152 }, keep = 0.72, rust = 4, alpha = 0.80, size = 0.80, life = 0.75, speed = 1.1, wind = 1.25, drops = 0.7 }, -- a light cut
        [1] = { r = { 158, 190 }, keep = 0.82, rust = 0, alpha = 1.25, size = 1.05, life = 1.10, speed = 1.1, wind = 1.00, drops = 1.5 }, -- slit neck: vibrant red
        [2] = { r = { 108, 134 }, keep = 0.66, rust = 5, alpha = 1.05, size = 1.10, life = 1.20, speed = 0.9, wind = 0.75, drops = 1.6 }, -- a heavy blow
        [3] = { r = { 136, 166 }, keep = 0.70, rust = 2, alpha = 0.85, size = 1.05, life = 0.75, speed = 2.1, wind = 1.30, drops = 1.9 }, -- a bullet: fast and fine
        [4] = { r = { 94, 120 }, keep = 0.60, rust = 5, alpha = 1.20, size = 1.25, life = 1.40, speed = 0.8, wind = 0.55, drops = 2.3 }, -- a crushed head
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
        local move = (c.anchor - c.smooth) * (1 - math.exp(-20 * dt))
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
        -- drawn out along the way it was thrown, until the air has stopped it
        if d.long then
            local far = sz * (1 + d.long * (1 - Smooth(life / 0.45)))
            p:SetStartLength(far) p:SetEndLength(far)
        end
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
        local r = math.min(math.random(st.r[1], st.r[2]) * (bright or 1), 255) * cloud.lit
        vel, die, alpha, s1 = vel * st.speed, die * st.life, math.min(alpha * st.alpha * NX.MIST_ALPHA, 255), s1 * st.size * NX.MIST_SIZE
        s0 = s0 * NX.MIST_SIZE
        -- (never starts to fade before the cloud has let go of the limb)
        local d = { a = alpha, s0 = s0, s1 = s1, hold = math.min(math.max(hold, NX.MIST_HOLD / die), 0.9),
            r = r, g = r * math.Rand(0.03, 0.07), b = r * math.Rand(0.03, 0.06), long = cloud.long,
            cloud = cloud, seen = cloud.smooth, last = CurTime(),
            windMul = math.Rand(0.55, 1.35), phase = math.Rand(0, 6.28),
            out = VectorRand():GetNormalized() * math.Rand(1.5, 5) }
        p:SetVelocity(vel)
        p:SetDieTime(die)
        p:SetStartAlpha(0) p:SetEndAlpha(0)
        p:SetStartSize(s0) p:SetEndSize(s0)
        p:SetRoll(math.Rand(0, 360))
        p:SetRollDelta(rollDelta)
        p:SetColor(r, d.g, d.b)
        p:SetGravity(grav)
        p:SetAirResistance(drag)
        -- (the engine's own light turns dark red into black: cloud.lit does it)
        p:SetLighting(false)
        if d.long then p:SetStartLength(s0 * d.long) p:SetEndLength(s0 * d.long) end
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
        local lit = render.ComputeLighting(pos, vector_up) + render.GetLightColor(pos)
        cloud.lit = math.Clamp(math.max(lit.x, lit.y, lit.z) * 0.6 + 0.22, 0.28, 1)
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
        -- the blow itself: a fan of very fine spray that is there and gone, and a thin
        -- ring of it off the skin
        if (kind or 0) >= 2 or size >= 9 then
            cloud.long = 2.6
            for _ = 1, math.ceil(n * 1.5) do
                local far = math.Rand(0.2, 1)
                MistParticle(em, cloud, pos + dir * (far * 2), (dir * (70 + 150 * far) + VectorRand() * (26 + 30 * (1 - far))) * sc,
                    math.Rand(0.45, 0.85), math.random(70, 120), math.Rand(0.35, 0.8) * sc, math.Rand(2, 4.4) * sc, 0.05, Vector(0, 0, -60), 260, math.Rand(-1, 1), 1.18)
            end
            cloud.long = 1.4
            local a, b = dir:Angle():Right(), dir:Angle():Up()
            for i = 1, 9 do
                local w = i / 9 * 6.28 + math.Rand(-0.3, 0.3)
                MistParticle(em, cloud, pos, ((a * math.cos(w) + b * math.sin(w)) * math.Rand(34, 60) + dir * 14) * sc,
                    math.Rand(0.5, 0.9), math.random(45, 75), math.Rand(0.4, 0.8) * sc, math.Rand(3, 5.5) * sc, 0.05, Vector(0, 0, -14), 170, math.Rand(-0.8, 0.8), 1.1)
            end
            cloud.long = nil
        end
        -- burst: dense, small, shot along the spray and braked hard by the air.
        -- The puffs leave at different speeds, so it reads as a cone, not a ball
        n = math.ceil(n * 1.35)
        cloud.long = 0.8
        for i = 1, n do
            local far = i / n
            MistParticle(em, cloud, pos + (dir * far * 2 + VectorRand() * 0.6) * sc,
                (dir * (14 + 46 * far) + VectorRand() * (4 + 8 * far)) * sc,
                math.Rand(1.7, 2.3), math.random(100, 140) * (1 - 0.3 * far),
                math.Rand(0.6, 1.5) * sc, math.Rand(3, 7.5) * sc, 0.22,
                Vector(0, 0, -10), 140, math.Rand(-1.2, 1.2), 1.12)
        end
        cloud.long = nil
        -- body: follows the spray more slowly and swells
        for _ = 1, math.ceil(n * 0.8) do
            MistParticle(em, cloud, pos + (dir * math.Rand(1, 5) + VectorRand() * 1.6) * sc,
                (dir * math.Rand(6, 34) + VectorRand() * 9 + Vector(0, 0, math.Rand(0, 3))) * sc,
                math.Rand(2.2, 3.6), math.random(45, 72),
                math.Rand(1.6, 3) * sc, math.Rand(7, 15) * sc, 0.12,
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
        -- blood detail at maximum: no cloud from a slit neck, the blood runs instead
        if kind == 1 and hg.MaxBlood and hg.MaxBlood() then return end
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

        -- (adrenaline: homigrad/cl_adrenaline.lua)

        local newpain = pain - 10
        if newpain > 0 then
            local blur = math.max(newpain / 30 + brain * 10, 0) / 30
            if blur > 0 then DrawMaterialOverlay("sprites/mat_jack_hmcd_scope_aberration", blur) end
        end

        local k2 = (30 - o2) / 30 + (1 - (consciousnessLerp or 1)) * 1
        local k3 = ((5000 / math.max(blood, 1000)) - 1) * 1.5
        local potato = hgPotato and hgPotato:GetBool() or false
        if (adrenaline > 0) or (k2 > 0) or (k3 > 0) or brain > 0 then
            local tall = (k3 * 3 + k2 * 1 + brain * 10) * ScrH() / 2
            if not potato and tall >= 1 then
                DrawToyTown(2, tall)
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

    -- recordings with silence (or something else) before the part that counts
    local VOICE_FROM = { ["neckslash/male/guy throat.mp3"] = 4 }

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
        local from = VOICE_FROM[string.lower(path)]
        sound.PlayFile("sound/" .. path, from and "3d noplay noblock" or "3d noplay", function(ch)
            if not IsValid(ch) then return end
            if voices[ply] ~= entry then ch:Stop() return end
            entry.ch = ch
            ch:SetPos(VoicePos(ply) or pos)
            ch:SetPlaybackRate((pitch > 0 and pitch or 100) / 100)
            -- roughly the falloff of an EmitSound at this sound level
            local far = math.Clamp((level - 50) * 60, 400, 3000)
            ch:Set3DFadeDistance(far * 0.12, far)
            ch:SetVolume(1)
            if from and ch:GetLength() > from + 0.5 then ch:SetTime(from, true) end
            ch:Play()
            if from and ch:GetTime() < from - 0.5 and ch:GetLength() > from + 0.5 then ch:SetTime(from, true) end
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
            -- (not with blood detail at maximum: there it runs down by itself)
            if hits > 0 and not (hg.MaxBlood and hg.MaxBlood()) then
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
        sprayMult = blend(0.5, 1.6, 2.6),
        spurt     = blend(0.3, 1, 1.7),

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
        -- R + LMB on the knives switches between stabbing and slashing
        slash = wep.DamagePrimary ~= nil and wep.GetNetVar ~= nil and wep:GetNetVar("mode") == true,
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
        woundMult = 1.5, drainMult = 1.3, pulseDuty = 0.5, sprayMult = 2.4, spurt = 1.3,
        painBurst = 0.9, painPeak = 1.0, painRamp = 0.6,
        kickRate = 1.3, kickSize = 1.4, holdGrip = 1, rollRate = 1.3, plantDamp = 0.8,
        swim = false, flailTime = 3, tense = 0, rollEvery = 1.4,
        hedgehogChance = 0.2, catchChance = 0.3, reachChance = 0.3,
        name = "bullet", caliber = caliber or "medium",
    }
    if caliber == "light" then
        p.woundMult, p.drainMult, p.sprayMult, p.spurt = 0.9, 0.85, 1.4, 0.7
        p.painBurst, p.painRamp = 0.6, 1.5
        p.kickRate, p.kickSize, p.rollRate, p.rollEvery = 1.0, 1.0, 0.9, 2.2
        p.flailTime = 0
        p.bicycleGentle = true
    elseif caliber == "heavy" then
        p.woundMult, p.drainMult, p.sprayMult, p.spurt = 2.0, 1.6, 2.8, 1.9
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
    if air then return end -- a falling body is left to the engine
    local hcap = stumbling and 210 or 250
    local upcap = stumbling and 60 or 95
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

local function Pull(p, target, blend, gain, maxSpeed)
    local want = (target - p:GetPos()) * gain
    if want:LengthSqr() > maxSpeed * maxSpeed then want = want:GetNormalized() * maxSpeed end
    p:Wake()
    p:SetVelocity(LerpVector(Blend(blend), p:GetVelocity(), curBase + want))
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

    -- it slides out of the fingers: from the hand, turned the way it was held,
    -- with the hand's own speed, tipping over once instead of popping out
    local handPos, handAng, handVel
    local hand = st.hands and st.hands[1]
    if hand and IsValid(hand) then
        handPos, handAng, handVel = hand:GetPos(), hand:GetAngles(), hand:GetVelocity()
        handPos = handPos + handAng:Forward() * 4
    end

    ply:DropWeapon(wep, nil, Vector(0, 0, 0))
    timer.Simple(0, function()
        if not IsValid(wep) or IsValid(wep:GetOwner()) then return end
        if handPos then
            wep:SetPos(handPos)
            wep:SetAngles(handAng)
        end
        local phys = wep:GetPhysicsObject()
        if IsValid(phys) then
            phys:Wake()
            phys:SetVelocity((handVel or Vector(0, 0, 0)) * 0.6 + Vector(0, 0, 12))
            phys:SetAngleVelocityInstantaneous(Vector(math.Rand(-60, 60), math.Rand(-40, 40), math.Rand(-140, 140)))
        end
    end)
end

local function HoldsWeapon(ply)
    local wep = ply:GetActiveWeapon()
    if not IsValid(wep) then return false end
    local cls = wep:GetClass()
    return not (string.find(cls, "hands", 1, true) or string.find(cls, "fists", 1, true))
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
        hg.BloodMist(ply, at, base, bullet and 20 or 6 + 15 * (sev or 0.5), true)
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
        if profile and profile.name == "small" then return "balance" end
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
        -- (when it is heard coming up: sv_blood.lua)
        timer.Simple(hg and hg.organism and hg.organism.VOMIT_LEAD or 0, function()
            if IsValid(ply) and ply:Alive() then MouthBloodSpray(ply, IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply) end
        end)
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
    -- already in the air: the fall is not touched at all, no slowing, no floating
    local root = rag:GetPhysicsObject()
    if IsValid(root) and not GroundBelow(rag, ply, root:GetPos(), 62) then return end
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

        -- Only what this very cut did. Somebody who lay there unconscious before
        -- it was woken up and put on their feet here, throat open and all.
        local fresh = CurTime() - (ply.hgOutAt or -10) < 0.6 and not (st and st.wasOut)
        if org.otrub and (org.uncon_timer or 0) < 2 and fresh then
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
            if IsValid(ply.FakeRagdoll) and hg.FakeUp and CurTime() - (ply.hgFakedAt or -10) < 0.6 then
                pcall(hg.FakeUp, ply, true, true)
            end
        end
    end

    -- Drop anything already running before the cut so the neck theatre starts
    -- from a clean, limp body instead of inheriting a half-finished pose.
    if hg.StopSeizure then hg.StopSeizure(org) else org.seizure = 0 end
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
    ClearPanic(ply, st)
    -- how long the knees take to give: a small cut sinks down, a big one drops
    local cal = st.profile.caliber
    st.fallLen = bullet and (cal == "light" and 0.8 or cal == "heavy" and 0.2 or 0.45)
        or st.profile.name == "small" and 1.25 or st.profile.name == "large" and 0.45 or 0.8

    -- hg.Fake copies the player's current velocity onto every ragdoll bone.
    -- Every cut profile must fall where the victim was, so strip the run and
    -- forced-stagger speed first; in mid-air keep only the natural downward
    -- part of the fall. The profile's own tense/kick/roll forces then provide
    -- the violence without launching the body across the map.
    local v = ply:GetVelocity()
    -- the legs do not know yet: the stumble goes on from the run they were in
    st.runVel = st.cutVel or Vector(v.x, v.y, 0)
    if st.wasOnGround then
        SetPlyVel(ply, Vector(0, 0, math.min(v.z, 0)))
    end
    if not IsValid(ply.FakeRagdoll) then
        ply.hg_no_fake_until = nil -- someone who just stood up still goes down
        hg.Fake(ply)
    end
    StopLaunch(ply, ply.FakeRagdoll)
    timer.Simple(0, function()
        if not IsValid(ply) or ply.ZC_Neck ~= st then return end
        StopLaunch(ply, ply.FakeRagdoll)
    end)
    timer.Simple(0, function()
        if IsValid(ply) and ply.organism then
            ply:SetNetVar("arterialwounds", ply.organism.arterialwounds)
        end
    end)
end

NX.Fall = DoFall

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

    st.air = false

    -- the collapse starts now
    if not st.fallTime then st.fallTime = CurTime() end

    st.sayHelp = function() Think(ply, "help", profile) end
    st.findHelper = FindHelper
    if hg.NeckAnim and hg.NeckAnim.Setup then hg.NeckAnim.Setup(st, ply, rag) end
    st.ready = true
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

-- A hard blow to the head, or being knocked out by anything else than the blood
-- loss, ends the fight for air: the hands come off, the body drops and is limp.
-- The claim on the body is given up, so posturing or a seizure may follow. Someone
-- who comes round again goes back to holding their neck.
function NX.Knock(ply, secs)
    local st = IsValid(ply) and ply.ZC_Neck
    if not st then return end
    st.knockUntil = math.max(st.knockUntil or 0, CurTime() + secs)
end

function NX.Knocked(ply, st, org, now)
    local is = now < (st.knockUntil or 0) or (org.otrub and not st.out and org.blood > CFG.PASS_OUT_BLOOD and not st.postureDeathStarted) or false
    if is == (st.knocked or false) then return is end
    st.knocked = is
    ply:SetNWBool("ZC_NeckActive", not is)
    ply:SetNWBool("ZC_NeckBoth", not is and st.dropped == true)
    if is then
        st.standUntil = nil
        ResetStandingArm(ply)
        if hg.NeckAnim then hg.NeckAnim.Fingers(ply, 0, 0, 0) end
        org.hgNeckSlashActive, org.hgNeckSlashAt = nil, nil
        local rag = ply.FakeRagdoll
        if IsValid(rag) then
            if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "hit in the head") end
            rag.hgStiffenSuppressedUntil = nil
            st.fallen, st.goneDown = true, true
            ply:SetNWBool("ZC_NeckDown", true)
        elseif not st.fallen then
            st.goneDown = true
            NX.Fall(ply, st.isBullet, st.sev or 0.5)
            if IsValid(ply.FakeRagdoll) and hg.StopRagdollStumble then hg.StopRagdollStumble(ply.FakeRagdoll, "hit in the head") end
        end
        if st.dropDelay and not st.dropped then st.dropDelay = 0 end
    else
        if hg.StopSeizure then hg.StopSeizure(org) end
        if hg.ClearPosture then hg.ClearPosture(org) end
        st.rag = nil -- set up again from the pose it lies in
    end
    return is
end

-- down with an open throat: nothing puts them back on their feet (hg.FakeUp)
function hg.NeckKeepsDown(ply)
    local st = ply.ZC_Neck
    if ply.hgNeckDoom and not st and ply:Alive() then return true end
    return st ~= nil and st.fallen == true and ply:Alive() and CFG.LOCK_GET_UP and true or false
end

hook.Add("HG_OnOtrub", "ZC_NeckOutAt", function(ply)
    if IsValid(ply) then ply.hgOutAt = CurTime() end
end)

-- hit or kicked over from the side a moment ago: which way that sends them
function NX.FromSide(ply, st, rag)
    local h = st.sideHit
    if h and CurTime() - h.at < 1 then return h.dir end
    local phys = IsValid(rag) and rag:GetPhysicsObjectNum(0)
    if not IsValid(phys) or st.isBullet then return end
    local v = phys:GetVelocity() - (st.runVel or vector_origin)
    v.z = 0
    if v:Length() < 110 then return end
    v:Normalize()
    local right = Angle(0, ply:EyeAngles().y, 0):Right()
    if math.abs(v:Dot(right)) > 0.7 then return v end
end

local SIDE_HIT = 10
hook.Add("HomigradDamage", "ZC_NeckSideHit", function(victim, dmgInfo, hitgroup)
    if not IsValid(victim) then return end
    local ply = victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim)
    local st = IsValid(ply) and ply:IsPlayer() and ply.ZC_Neck
    if not st or st.knocked or CurTime() - st.start < 0.3 then return end
    if not dmgInfo:IsDamageType(bit.bor(DMG_CLUB, DMG_CRUSH)) then return end
    local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
    local att = dmgInfo:GetAttacker()
    if dmg < SIDE_HIT or not IsValid(att) or att == ply or not att:IsPlayer() then return end
    -- a kick (or anything that hard) breaks it off: the hands come away, the body goes where it is
    -- sent, and only when it has come to rest do they find the throat again
    if CurTime() - (st.brokeAt or 0) > 0.35 and (dmg >= 16 or att:GetNWFloat("InLegKick", 0) > CurTime() or att.hgChargedHit) then
        st.brokeAt = CurTime()
        NX.Knock(ply, math.Rand(0.55, 0.9) + math.min(dmg, 45) * 0.02)
        local push = att:GetAimVector()
        push.z = 0
        push:Normalize()
        timer.Simple(0.05, function()
            local rag = IsValid(ply) and ply:Alive() and ply.ZC_Neck == st and ply.FakeRagdoll
            if not IsValid(rag) then return end
            if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "kicked with an open throat") end
            local hit, roll = dmgInfo and st.brokePos, math.Rand(-1, 1)
            for i = 0, rag:GetPhysicsObjectCount() - 1 do
                local p = rag:GetPhysicsObjectNum(i)
                local near = hit and math.Clamp(1.4 - p:GetPos():Distance(hit) / 40, 0.45, 1.4) or 1
                p:Wake()
                p:SetVelocity(p:GetVelocity() * 0.4 + push * (70 + math.min(dmg, 45) * 3.2) * near + vector_up * 25 * near)
                p:AddAngleVelocity(VectorRand(-60, 60) + push:Cross(vector_up) * -90 * roll)
            end
        end)
        st.brokePos = dmgInfo:GetDamagePosition()
        return
    end
    local anim, rag = hg.NeckAnim, ply.FakeRagdoll
    local lying = st.fallen and st.anim and (st.anim.act or st.anim.lock)
    if lying then
        if anim and anim.Hurt then anim.Hurt(st, dmg >= 25) end
        return
    end
    local d = (IsValid(rag) and rag or ply):GetPos() - att:GetPos()
    d.z = 0
    if d:LengthSqr() < 1 then return end
    d:Normalize()
    if math.abs(d:Dot(Angle(0, ply:EyeAngles().y, 0):Right())) < 0.6 then return end
    st.sideHit = { dir = d, at = CurTime() }
    -- not from inside the damage
    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() or ply.ZC_Neck ~= st then return end
        if not st.fallen then NX.Fall(ply, st.isBullet, st.sev or 0.5) return end
        -- still reeling on their feet: that is the end of it, two times in three
        rag = ply.FakeRagdoll
        if st.sideWay or not st.goneDown or not st.anim or not anim or not IsValid(rag) or math.random(3) == 1 then return end
        st.sideWay = math.random(2) == 1 and "topple" or "fold"
        if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "knocked over from the side") end
        anim.SideFall(st, d, st.sideWay)
    end)
end)

local HARD_HEAD_HIT = 20
hook.Add("HomigradDamage", "ZC_NeckHeadHit", function(victim, dmgInfo, hitgroup)
    if hitgroup ~= HITGROUP_HEAD or not IsValid(victim) then return end
    local ply = victim:IsPlayer() and victim or hg.RagdollOwner and hg.RagdollOwner(victim)
    local st = IsValid(ply) and ply:IsPlayer() and ply.ZC_Neck
    if not st or CurTime() - st.start < 0.3 then return end
    if dmgInfo:IsDamageType(DMG_SLASH) and not dmgInfo:IsBulletDamage() then return end
    local dmg = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
    if dmg >= HARD_HEAD_HIT then NX.Knock(ply, math.Clamp(1.6 + dmg * 0.03, 2, 5)) end
end)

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
    if not st.knocked then
        org.hgNeckSlashActive = true
        org.hgNeckSlashAt = now
    end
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
    local knocked = NX.Knocked(ply, st, org, now)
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
    -- (knocked out of it the normal bleeding of the artery does this, sv_blood)
    if knocked then mult = 0 end
    org.blood = math.max(org.blood - CFG.DRAIN_PER_SEC * pressure * mult * (0.5 + 0.5 * wave) * dt, 1)
    if grace then org.blood = math.max(org.blood, CFG.DEATH_BLOOD + 120) end
    PulseGate(org, now, bpm, ph, profile.pulseDuty)

    -- on every heartbeat the artery squirts: hard at first, sinking until the
    -- next one. How much depends on the cut, how far on the pressure left.
    local beatN = math.floor(st.beat)
    if beatN ~= (st.lastBeatN or beatN) then
        st.lastBeatN = beatN
        st.spurtBeat = beatN
        st.spurtSide = VectorRand() * 9
        st.spurtOwed = 0
    end
    if st.spurtBeat == beatN and ph < 0.42 and not out and org.blood > CFG.DEATH_BLOOD then
        local w = FindArtery(org)
        if w then
            local env = (1 - ph / 0.42) ^ 1.4
            local power = math.Clamp(bpm / 90, 0.55, 1.6) * math.Clamp(org.blood / 5000, 0.3, 1)
            st.spurtOwed = (st.spurtOwed or 0) + (profile.spurt or 1) * power * env * 62 * dt
            local n = math.min(math.floor(st.spurtOwed), 12)
            if n > 0 then
                st.spurtOwed = st.spurtOwed - n
                local entB = Ent(ply)
                local jet = NeckSprayDir(entB, w) * (0.45 + 1.0 * power * env) + st.spurtSide
                local carry = entB:GetVelocity()
                for i = 1, n do
                    Droplet(ply, org, w, carry + jet * math.Rand(0.85, 1.1) + VectorRand() * (4 + 7 * env))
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

    -- ===== the weapon slips out of the hand shortly after the fall =====
    if not st.dropped and st.dropDelay and st.fallTime
        and now >= st.fallTime + st.dropDelay then
        st.dropped = true
        GentleDrop(ply, st)
        ply:SetNWBool("ZC_NeckBoth", true) -- that hand goes to the throat too
    end

    -- ===== screen state =====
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
        PanicStand(ply, st, now, dt)
        return
    end

    local rag = ply.FakeRagdoll
    if not IsValid(rag) then
        return
    end
    -- the stand-up animation moves the body itself
    if IsValid(ply.GetupAnim) or IsValid(rag.AnimModule) then return end
    -- still held up by the wire that did it, or in the hands of an execution
    if rag.StrangleLocked or ply.MH_HoldUntil then
        st.rag, st.ready = nil, nil -- set up afresh once they are let go
        return
    end
    if knocked then
        -- nothing of this moves the body: it is limp, or the brain has it
        if not st.fallTime then st.fallTime = now end
        SetTorsoMass(st, 1)
        return
    end
    if st.rag ~= rag then SetupBody(st, ply, rag, profile) end
    if not (st.ready and st.head and st.spine and st.pelvis and st.hands[1] and st.hands[2]) then return end

    -- someone picked the body up: default weight, hands off, no force
    if rag:IsPlayerHolding() then
        SetTorsoMass(st, 1)
        return
    end

    -- no part of the body may ever reach launch speed, whatever force
    -- pushed it (feedback between limbs, a kick against the floor...)
    if not (hg.IsStumbling and hg.IsStumbling(ply)) then NX.Govern(st, rag, false) end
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

    local pelvisPos, up, fwd = GetFrame(st, rag)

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

    -- ===== everything else the body does: homigrad/fake/sv_neck_anim.lua =====
    local anim = hg.NeckAnim
    if not anim or not st.anim then return end
    -- a hurt brain has the body: posture or fit (fake/sv_posture_motor.lua)
    if hg.BrainOverNeck and hg.BrainOverNeck(ply.organism) then
        if not st.brainHas then
            st.brainHas = true
            SetTorsoMass(st, 1)
            anim.Fingers(ply, 0, 0, 0)
            if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "passed out") end
        end
        return
    end
    st.brainHas = nil
    SetTorsoMass(st, 1)
    if out then
        if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "passed out") end
        anim.Run(ply, st, rag, true)
    else
        -- from their feet: they reel with their hands on the throat, or a bullet
        -- locks them up, and only then the floor (hg_stumble.lua / sv_neck_anim.lua)
        if not st.goneDown then
            st.goneDown = true
            if st.wasOnGround and not st.wasDowned and not st.air then
                local cal = st.isBullet and profile.caliber or nil
                local dir = st.stumbleDir or -ply:GetForward()
                local side = NX.FromSide(ply, st, rag)
                if side then
                    local way = math.random(3)
                    st.sideWay = way == 1 and "topple" or way == 2 and "fold" or "reel"
                    if way == 3 and hg.RagdollStumble then
                        hg.RagdollStumble(ply, rag, side, math.Rand(90, 150), true, math.Rand(0.8, 2),
                            { neck = true, noRecover = true, kind = "sharp", vel = side * math.Rand(70, 120), skill = 0.45 })
                    else
                        anim.SideFall(st, side, st.sideWay)
                    end
                elseif cal and cal ~= "light" and math.random() < (cal == "heavy" and 0.7 or 0.55) then
                    anim.Lock(st, dir)
                elseif hg.RagdollStumble then
                    local small, big = profile.name == "small", profile.name == "large" or cal == "heavy"
                    -- how long the legs carry them is different every time
                    local secs = cal and math.Rand(1.2, 3) or small and math.Rand(4.5, 9) or big and math.Rand(2.4, 5) or math.Rand(3.4, 7)
                    hg.RagdollStumble(ply, rag, dir, math.Rand(30, 75), true, secs,
                        { neck = true, noRecover = true, kind = "sharp", vel = st.runVel, skill = small and 0.95 or big and 0.7 or 0.85 })
                end
            end
        end
        anim.Run(ply, st, rag, false)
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

NX.cvBullets = CreateConVar("hg_neckslash_bullets", "1", FCVAR_ARCHIVE,
    "Shots through the neck can open the artery (1 in 3, always for sniper rounds)")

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
    -- (the open throat is painted when the artery really goes, ZC_NeckSlash: with it painted
    -- for every scratch people got up and walked on with their throat cut)
    local has = ArteryCut(org)

    -- suicide: small weapons may miss the vital point (25% hit chance)
    if suicide then
        SuicideRoll(ply, hit, org)
        DebugPrint(ply, string.format("[neckslash] suicide dice: %s (ZCity wound: %s)",
            ply.ZC_SuicideRollOK and "SEVERED" or "missed", has and "yes" or "no"))
        return
    end

    -- a charged slash opens the throat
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
    if ply.MH_HoldUntil then return false end -- the execution starts it when it is done (manhunt_kills.lua)
    if hg.StaysUp and hg.StaysUp(ply) then return false end -- a cut like any other

    local org = ply.organism
    if not org or not org.arterialwounds then
        DebugPrint(ply, "[neckslash] no organism - is the ZCity gamemode running?")
        return false
    end
    -- halfway up when the blade came: that is over
    if hg.InGetup and hg.InGetup(ply) then hg.CancelGetup(ply) end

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
        and (classLower == "weapon_pocketknife" or classLower == "weapon_hg_boxcutter" or classLower == "weapon_hg_swissknife"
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
        dropDelay = math.Rand(CFG.DROP_MIN, CFG.DROP_MAX),
        pocketArtery = pocketArtery and true or false,
        graceUntil = pocketStand and (now + pocketStand) or nil,
        stumbleWanted = pocketStand or largeStand
            or ((bullet or profile.instantFallChance >= 1) and 0
                or (math.random() < (profile.instantFallChance or 0) and 0
                    or math.Rand(profile.stumbleMin, profile.stumbleMax))),
        nextThought = now + math.Rand(1.5, 2.5),
        out = org.otrub and true or false, -- slashed already out: no sounds
        wasOut = org.otrub and CurTime() - (ply.hgOutAt or -10) > 0.6 or nil,
        suicide = suicide and true or false,
        hammer = hammer and true or false,
        pain = profile.painBurst,
        press = {},
        fallen = false,
        wasDowned = IsValid(ply.FakeRagdoll),
        letGoAt = (IsValid(ply.FakeRagdoll) and IsValid(ply.FakeRagdoll.ConsLH))
            and (now + math.Rand(CFG.LET_GO_MIN, CFG.LET_GO_MAX)) or nil,
        music = #VICTIM_MUSIC > 0 and VICTIM_MUSIC[math.random(#VICTIM_MUSIC)] or CFG.MUSIC_FILE,
    }
    local st = ply.ZC_Neck
    if (ply:GetNWFloat("ZC_NeckSlitAt", 0)) <= 0 then ply:SetNWFloat("ZC_NeckSlitAt", now) end
    -- The cut takes the body over immediately: no brain posture or seizure may
    -- start (or keep running) between this line and the first tick.
    ClaimNeckPriority(ply, st)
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

    -- One hand goes to the throat. The other follows as soon as it is empty: the
    -- weapon is lost shortly after they go down (see Tick).
    ply:SetNWBool("ZC_NeckActive", true)
    if HoldsWeapon(ply) then
        -- sometimes it falls at once, sometimes it hangs in one hand for most of the way
        if not st.suicide then st.dropDelay = math.random() < 0.3 and math.Rand(0.05, 0.3) or math.Rand(1.2, 4.5) end
    else
        st.dropDelay = nil
        st.dropped = true
        ply:SetNWBool("ZC_NeckBoth", true)
    end

    if bullet and caliber == "heavy" then
        -- the posturing death: a heavy round through the neck often
        -- ends in the brain-injury posture and death within seconds
        st.postureDeath = math.random() < CFG.HEAVY_POSTURE_DEATH
        st.oneHand = math.random(2) == 1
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
    -- straight into the stumble, whatever cut them: the reeling about happens there
    -- (without stumbling_enabled they still stagger as a player first)
    local cvStumble = GetConVar("stumbling_enabled")
    if hg.RagdollStumble and cvStumble and cvStumble:GetBool() then
        st.stumbleWanted = 0
        st.cutVel = Vector(ply:GetVelocity().x, ply:GetVelocity().y, 0)
    elseif standing and not pocketStand then
        if bullet then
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

    -- One bad tick must not end it: the timer would die and leave the victim on
    -- their feet with an open throat.
    local lastError
    timer.Create("ZC_Neck_" .. ply:EntIndex(), CFG.TICK, 0, function()
        local ok, err = pcall(Tick, ply)
        if not ok and err ~= lastError then
            lastError = err
            ErrorNoHalt("[neckslash] " .. tostring(err) .. "\n")
        end
        if IsValid(ply) and ply.ZC_Neck == st and st.fallen
            and ply:Alive() and not IsValid(ply.FakeRagdoll) and not IsValid(ply.OldRagdoll)
            and not ply:InVehicle() and CurTime() >= (st.nextRefall or 0) then
            st.nextRefall = CurTime() + 0.5
            st.rag, st.anim = nil, nil
            hg.Fake(ply, nil, nil, true)
        end
    end)
    DebugPrint(ply, string.format("[neckslash] weapon=%s -> %s (severity %.2f) | %s | bullet=%s suicide=%s keepWeapon=%s",
        tostring(weaponClass or "unknown"), profile.name, st.sev,
        (st.stumbleWanted or 0) > 0 and string.format("stands %.1fs, then falls", st.stumbleWanted) or "falls instantly",
        tostring(bullet == true), tostring(suicide), tostring(st.dropDelay == nil)))
    -- (bots never bandage it and nobody carries them to a doctor: it is the end of them)
    if ply:IsBot() and not ply.hgNeckDoom and ply.organism and not ply.organism.godmode then ply.hgNeckDoom = CurTime() + math.Rand(35, 70) end
    return true
end

-- ===== shot through the neck =====
-- Rounds that take the whole side of a neck with them, and rifles made for them.
local SNIPER_AMMO = { "7.62x54", "7.62x51", ".338", "12.7x", "14.5x", ".50 bmg", "20mm", ".300", ".308" }
function NX.IsSniper(ammo, wep)
    for _, name in ipairs(SNIPER_AMMO) do
        if string.find(ammo, name, 1, true) then return true end
    end
    return false
end

-- One roll for a shot: a bullet reaches the damage hooks several times, and a
-- shotgun sends a whole cloud of them.
function NX.BulletRoll(ply, sniper)
    if not NX.cvBullets:GetBool() then return end
    local now = CurTime()
    if not sniper and now - (ply.hgNeckShotAt or -1) < 0.08 then return end
    ply.hgNeckShotAt = now
    if not sniper and math.random(CFG.ARTERY_CHANCE_BULLET) ~= 1 then
        DebugPrint(ply, "[neckslash] shot in the neck, the artery held")
        return
    end
    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() or not ply.organism or ply.ZC_Neck then return end
        ply:SetNWFloat("ZC_NeckSlitAt", CurTime())
        if SeverNeckArtery(ply, ply.organism) then ZC_NeckSlash(ply, nil, true) end
    end)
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
        local body = Ent(victim)
        local slash = melee and snap.slash
        neck = hg.IsNeckHit(body, pos, slash and 0.8 or 0)
        -- a cut across the chest or the shoulders is not one across the throat, however close
        local throat0 = NeckPos(body)
        local low = throat0 and pos.z < throat0.z - 2 and not IsValid(victim.FakeRagdoll)
        if low then neck = false end
        -- a slash is drawn across: aimed at the throat it counts, even when the
        -- blade met the jaw or the collar first
        if not neck and not low and slash and IsValid(attacker) and attacker:IsPlayer() and attacker ~= victim then
            local throat = throat0
            if throat and pos:DistToSqr(throat) < 9 * 9 then
                local eye, aim = attacker:EyePos(), attacker:GetAimVector()
                local near = eye + aim * math.max((throat - eye):Dot(aim), 0)
                neck = near:DistToSqr(throat) < 5 * 5
            end
        end
        -- the bullet went through the artery itself (sv_organs.lua)
        if bullet and CurTime() - (victim.hgCarotidShotAt or -1) < 0.05 then neck = true end
        -- the bullet was stopped by the neck (hg.NeckTrace, homigrad/sh_luabullets.lua)
        local shot = bullet and IsValid(body) and body.hgNeckShot
        if shot and CurTime() - shot[1] < 0.05 and pos:DistToSqr(shot[2]) < 36 then neck = true end
    end
    -- the same hit arrives through two hooks: keep a neck verdict from the first
    if not neck and old and old.neck and CurTime() - (old.time or 0) < 0.05 then
        neck = true
    end

    -- calibre, for bullet neck hits: the biggest damage number seen for this
    -- hit (EntityTakeDamage and HomigradDamage both report it) plus the ammo
    local amount = dmg:GetDamage()
    local caliber, sniper
    if bullet then
        if old and old.bullet and CurTime() - (old.time or 0) < 0.05 then
            amount = math.max(amount, old.amount or 0)
        end
        local ammo = string.lower(tostring(game.GetAmmoName(dmg:GetAmmoType() or -1) or ""))
        sniper = NX.IsSniper(ammo, wep)
        if sniper then
            caliber = "heavy"
        elseif string.find(ammo, "22", 1, true) and not string.find(ammo, "223", 1, true) then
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
    elseif bullet and neck and not suicide then
        NX.BulletRoll(victim, sniper)
    end
end

-- the floor animation lives in its own file; load it here if it is not there yet
if not hg.NeckAnim and file.Exists("homigrad/fake/sv_neck_anim.lua", "LUA") then
    include("homigrad/fake/sv_neck_anim.lua")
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
    local st = ply.ZC_Neck
    if not CFG.LOCK_GET_UP or not st then return end
    return false
end)

local function ControlLost(ply)
    local st = ply.ZC_Neck
    if not st or not st.fallen then return false end
    -- a small cut leaves them some control of their own body
    if hg.NeckAnim and hg.NeckAnim.HasControl(ply, st) then return false end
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
    if hg.RoundOver and hg.RoundOver() then return end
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
    if st and hg.NeckAnim then hg.NeckAnim.Fingers(ply, 0, 0, 0) end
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
        if ply.hgNeckDoom then
            if not ply:Alive() then ply.hgNeckDoom = nil
            elseif CurTime() > ply.hgNeckDoom then ply.hgNeckDoom = nil ply:Kill() end
        end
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

-- An old saved 0 (from when bullets were switched off) is raised to 1 once; what
-- the owner sets after that stays.
hook.Add("InitPostEntity", "ZC_NeckBulletsOn", function()
    if cookie.GetNumber("hg_neck_bullets_build", 0) < 1 then
        cookie.Set("hg_neck_bullets_build", "1")
        NX.cvBullets:SetBool(true)
    end
end)

if CFG.AUTO_TRIGGER then
    timer.Create("ZC_NeckWatch", 0.1, 0, function()
        for _, ply in ipairs(player.GetAll()) do
            if ply:Alive() and not ply.ZC_Neck and ply.organism and ArteryCut(ply.organism) then
                -- only a sharp weapon, a bullet, or the player's own CanSuicide
                -- weapon may turn that wound into our effect; blunt hits are left alone
                local hit = ply.ZC_LastHit
                if CanSliceNeck(ply, hit, hit and hit.class, hit and hit.bullet) then
                    local bullet = hit and hit.bullet
                    if not bullet or NX.cvBullets:GetBool() then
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
                ply:SetNWFloat("ZC_HesitateAt", now) -- the blade comes away (weapon_melee.lua)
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
