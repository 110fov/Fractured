if SERVER then
    AddCSLuaFile()
    util.AddNetworkString("ZC_ArmMusic")
    util.AddNetworkString("ZC_ArmTest")
end

local CFG = {
    TICK              = 0.05,
    SCAN_INTERVAL     = 0.25,

    PAIN_RAMP         = 28,
    PAIN_ADD_MAX      = 130,
    PAIN_AVG_MAX      = 78,
    -- An open wrist already stacks wound/bleeding pain on top of this. The
    -- old 0.20 made the artery alone hold pain near a serious injury; keep it
    -- painful but stop it from overwhelming the screen/HUD.
    PAIN_SCALE        = 0.10,
    LIMB_MAX          = 0.95,

    ADRENALINE_START  = 1.6,
    ADRENALINE_ADD    = 2.0,

    HOLD_EASE         = 1.15,
    HOLD_RELEASE      = 0.7,
    FINGER_EASE       = 2.0,
    FIST_EASE         = 0.5,
    -- a grab at the wrist, then the arm comes down again: held for a whole
    -- round it only looked odd
    HOLD_ARM_SECONDS  = 6.0,
    HOLD_ARM_COOLDOWN = 30.0,

    THOUGHT_MIN       = 4.0,
    THOUGHT_MAX       = 7.0,
    SOUND_MIN         = 6.0,
    SOUND_MAX         = 12.0,
    SOUND_VOL         = 50,

    MUSIC_FOLDER      = "armartery/music",
    MUSIC_FALLBACK    = "armartery/music/wrist.mp3",
    MUSIC_DELAY       = 1.2,
    MUSIC_VOLUME      = 0.45,
    MUSIC_FADE_IN     = 8,
    MUSIC_FADE_OUT    = 4,

    FUMBLE_CHANCE     = 6,
    FUMBLE_RECOIL     = 320,
    FUMBLE_RECOIL_UP  = 150,
    MELEE_SLIP_DELAY  = 0.25,
    MELEE_SLIP_FORCE  = 35,
    MELEE_SLIP_UP     = 0,
    GRIP_THOUGHT_GAP  = 6.0,

    WRIGGLE_MIN       = 1.1,
    WRIGGLE_MAX       = 2.4,
    WRIGGLE_FORCE     = 8,
    CUT_ARM_DAMP      = 0.92,
    HOLD_ARM_DAMP     = 0.9,
    GRIP_SLIP_MIN     = 0.3,
    GRIP_SLIP_MAX     = 0.9,
    HOLD_BLEND        = 0.3,
    HOLD_GAIN         = 6,
    HOLD_SPEED        = 150,
}

local cvArmPainScale = CreateConVar("hg_armartery_pain_scale", tostring(CFG.PAIN_SCALE),
    FCVAR_ARCHIVE, "Pain multiplier for an open arm/wrist artery.", 0, 1)

local WRIST_MELEE_SLOW = 0.45

local LIMB_ARTERY_BLEED_CAP = 3.5
-- A wrist cut is a slow drip, not a femoral/brachial spray. The old shared
-- cap made one slit wrist empty a player almost as fast as a major limb artery,
-- which is why people went down before they had time to reach a tourniquet.
local WRIST_ARTERY_BLEED_CAP = 2.0

local function CapLimbArteryWounds(org)
    for _, w in ipairs((org and org.arterialwounds) or {}) do
        if w[7] == "larmartery" or w[7] == "rarmartery"
            or w[7] == "lwristartery" or w[7] == "rwristartery" then
            local value = tonumber(w[1]) or 0
            local cap = LIMB_ARTERY_BLEED_CAP
            if w[7] == "lwristartery" or w[7] == "rwristartery" then
                cap = WRIST_ARTERY_BLEED_CAP
            end
            if value > cap then
                w[1] = cap
            end
        end
    end
end

local function IsMeleeWeaponForSlow(wep)
    if not IsValid(wep) then return false end
    if wep.ismelee or wep.ismelee2 or wep.Base == "weapon_melee" then return true end
    local class = string.lower(wep:GetClass())
    return string.find(class, "hands", 1, true) ~= nil
        or string.find(class, "fist", 1, true) ~= nil
        or string.find(class, "knuckle", 1, true) ~= nil
end

local Female

if CLIENT then
    local music = { ch = nil, want = false, t0 = 0, vol = 0, path = nil }

    local function StopMusicNow()
        if IsValid(music.ch) then music.ch:Stop() end
        music.ch = nil
    end

    net.Receive("ZC_ArmMusic", function()
        local on = net.ReadBool()
        local path = net.ReadString()

        if on then
            if music.want and music.path == path then return end
            StopMusicNow()
            music.want = true
            music.path = path
            music.t0 = CurTime()
            music.vol = 0

            sound.PlayFile("sound/" .. path, "noplay", function(ch)
                if not IsValid(ch) then
                    return
                end
                if not music.want then ch:Stop() return end
                music.ch = ch
                ch:SetVolume(0)
                ch:Play()
            end)
        else
            music.want = false
        end
    end)

    hook.Add("Think", "ZC_ArmMusicFade", function()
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

    hook.Add("PlayerSpawn", "ZC_ArmMusicWipe", function(ply)
        if ply == LocalPlayer() then music.want = false end
    end)
    hook.Add("PlayerDeath", "ZC_ArmMusicWipe", function(ply)
        if ply == LocalPlayer() then music.want = false end
    end)

    -- A weapon is drawn where it is aimed and the arm IK brings the hands to it.
    -- Clutching the wrist used to switch that IK off with the weapon still out:
    -- the arms went to the wound and the weapon stayed hanging in the air.
    -- Now the wrist is only held with empty hands (hg.WristHands in
    -- homigrad/cl_frac_hands.lua) and the IK is never switched off.
    local function ArmedC(ply)
        local wep = ply:GetActiveWeapon()
        return IsValid(wep) and not (hg.FracHands and hg.FracHands.EMPTY[wep:GetClass()])
    end

    hook.Add("PreDrawViewModel", "ZC_ArmHideVM", function(vm, ply, wep)
        if IsValid(ply) and ply:GetNWBool("ZC_AA_Hold", false) and not ArmedC(ply) then
            return true
        end
    end)

    local function SmoothC(x)
        x = math.Clamp(x, 0, 1)
        return x * x * (3 - 2 * x)
    end

    local function RotateVecC(v, axis, ang)
        local c, s = math.cos(ang), math.sin(ang)
        return v * c + axis:Cross(v) * s + axis * (axis:Dot(v) * (1 - c))
    end

    local function AimC(angCur, dir)
        local f = angCur:Forward()
        local axis = f:Cross(dir)
        if axis:LengthSqr() < 1e-6 then return angCur end
        axis:Normalize()
        local a = math.acos(math.Clamp(f:Dot(dir), -1, 1))
        return dir:AngleEx(RotateVecC(angCur:Up(), axis, a))
    end

    local function RotMatrixC(ang)
        local m = Matrix()
        m:SetAngles(ang)
        return m
    end

    local function LocalDeltaC(cur, des)
        local _, d = WorldToLocal(Vector(0, 0, 0), des, Vector(0, 0, 0), cur)
        return d
    end

    local function RollAngleC(ang, deg)
        local f = ang:Forward()
        local up = ang:Up()
        local c, s = math.cos(math.rad(deg)), math.sin(math.rad(deg))
        local newUp = up * c + f:Cross(up) * s + f * (f:Dot(up) * (1 - c))
        if newUp:LengthSqr() < 1e-6 then return ang end
        newUp:Normalize()
        return f:AngleEx(newUp)
    end

    local ARM_NAMES = { "UpperArm", "Forearm", "Hand" }
    local function ArmBonesC(ply, side)
        local b = {}
        for i, name in ipairs(ARM_NAMES) do
            b[i] = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. name)
            if not b[i] then return end
        end
        return b
    end

    local function ZeroArmC(ply, b)
        for i = 1, 3 do ply:ManipulateBoneAngles(b[i], Angle(0, 0, 0)) end
    end

    local function ReadArmC(ply, b)
        local m = {}
        for i = 1, 3 do
            m[i] = ply:GetBoneMatrix(b[i])
            if not m[i] then return end
        end
        return m
    end

    local GRIP_ROLL_SIGN = {}
    local GRIP_ROLL_CUR = {}

    local function PoseArmC(ply, b, m, target, pole, w, roll, rollToward,
            signStore, rollStore)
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
        local Ud = AimC(Ru, (E - S):GetNormalized())
        ply:ManipulateBoneAngles(b[1], LocalDeltaC(Ru, Ud))
        local Pu = RotMatrixC(Ud) * RotMatrixC(Ru):GetInverse()

        local Rf = (Pu * RotMatrixC(m[2]:GetAngles())):GetAngles()
        local Fd = AimC(Rf, (T - E):GetNormalized())
        ply:ManipulateBoneAngles(b[2], LocalDeltaC(Rf, Fd))
        local Pf = RotMatrixC(Fd) * RotMatrixC(Rf):GetInverse()

        local Rh0 = (Pf * Pu * RotMatrixC(m[3]:GetAngles())):GetAngles()
        local Rh = Rh0
        if roll and roll ~= 0 then
            local deg = roll * w
            if rollToward then
                local f = Rh0:Forward()
                local up = Rh0:Up()
                local dot = f:Cross(up):Dot(rollToward)
                local stored = signStore and signStore[b[3]]
                if not stored then stored = (dot < 0) and -1 or 1 end
                if math.abs(dot) > 0.3 then
                    stored = (dot < 0) and -1 or 1
                    if signStore then signStore[b[3]] = stored end
                end
                if dot * stored < 0 then deg = -deg end
            end

            local key = b[3]
            local cur = rollStore and rollStore[key] or 0
            local blend = 1 - math.exp(-FrameTime() * 9)
            cur = cur + (deg - cur) * blend
            if math.abs(deg - cur) < 0.35 then cur = deg end
            if rollStore then rollStore[key] = cur end
            deg = cur
            Rh = RollAngleC(Rh0, deg)
        end
        ply:ManipulateBoneAngles(b[3], LocalDeltaC(Rh0, Rh))
    end

    local FINGERS = {
        { "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
        { "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
        { "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
        { "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
        { "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
    }

    local function ResetArmsC(ply)
        for k in pairs(GRIP_ROLL_SIGN) do GRIP_ROLL_SIGN[k] = nil end
        for k in pairs(GRIP_ROLL_CUR) do GRIP_ROLL_CUR[k] = nil end
        for _, side in ipairs({ "L", "R" }) do
            local b = ArmBonesC(ply, side)
            if b then ZeroArmC(ply, b) end
            for _, f in ipairs(FINGERS) do
                local bone = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
                if bone then ply:ManipulateBoneAngles(bone, Angle(0, 0, 0)) end
            end
        end
    end

    local FINGER_CURL = { R = Angle(0, -72, 0), L = Angle(0, -72, 0) }

    local THUMB_CURL_GRIP  = { R = Angle(-38, 35, 0), L = Angle(-38, 35, 0) }
    local THUMB_SCALE_GRIP = 0.62

    local THUMB_CURL_FIST  = { R = Angle(0, 0, 80), L = Angle(0, 0, -80) }
    local THUMB_SCALE_FIST = 1.0

    local function ClenchHandC(ply, side, amount, fist, skipThumb)
        if not ply then return end
        amount = math.Clamp(amount, 0, 1.2)
        local thumbCurl = fist and THUMB_CURL_FIST or THUMB_CURL_GRIP
        local thumbScale = fist and THUMB_SCALE_FIST or THUMB_SCALE_GRIP
        for _, f in ipairs(FINGERS) do
            local bone = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
            if bone then
                if f[3] and skipThumb then
                    ply:ManipulateBoneAngles(bone, Angle(0, 0, 0))
                elseif amount > 0.01 then
                    local curl = f[3] and thumbCurl[side] or FINGER_CURL[side]
                    local scale = f[2]
                    if f[3] then
                        scale = fist and thumbScale * f[2] or thumbScale
                    end
                    ply:ManipulateBoneAngles(bone, curl * (amount * scale))
                end
            end
        end
    end

    local WRIST_FWD   = 14
    local WRIST_UP    = 7
    local WRIST_SIDE  = 2
    local HOLD_DOWN   = 0.8
    local HOLD_FWD    = 3.5
    local HOLD_SIDE   = 1.5
    local GRIP_AMOUNT = 0.9
    local CUT_FIST    = 1.0

    -- Shared with the stuck-knife pull pose (homigrad/cl_tpik.lua). The pull
    -- needs the same arm solver and finger clench the artery hold uses so the
    -- grip reads as a real hand instead of a pinned bone.
    hg = hg or {}
    hg.PoseArmC        = PoseArmC
    hg.ClenchHandC     = ClenchHandC
    hg.ArmBonesC       = ArmBonesC
    hg.ReadArmC        = ReadArmC
    hg.ResetArteryArms = ResetArmsC

    local function HoldPoseC(ply, side, ease, gripEase, fistEase)
        gripEase = gripEase or ease
        fistEase = fistEase or ease
        local supportSide = side == "R" and "L" or "R"
        local bS, bO = ArmBonesC(ply, side), ArmBonesC(ply, supportSide)
        if not (bS and bO) then return end

        ZeroArmC(ply, bS)
        ZeroArmC(ply, bO)
        ply:SetupBones()
        local mS, mO = ReadArmC(ply, bS), ReadArmC(ply, bO)
        if not (mS and mO) then return end

        local ang = (ply.GetRenderAngles and ply:GetRenderAngles()) or ply:GetAngles()
        local yawAng = Angle(0, ang.y, 0)
        local fwd = yawAng:Forward()
        local right = yawAng:Right()
        local up = Vector(0, 0, 1)
        local sign = side == "R" and 1 or -1

        local headBone = ply:LookupBone("ValveBiped.Bip01_Head1")
        local headPos = headBone and ply:GetBonePosition(headBone)
        local origin = ply:GetPos()
        local crouching = ply:Crouching()
        local targetZ = isvector(headPos) and (headPos.z - 16)
            or (origin.z + (crouching and 36 or 48))
        if crouching then targetZ = math.max(targetZ, origin.z + 32) end
        local baseZ = targetZ
        local oldZ = ply.ZC_AA_BaseZ
        if oldZ and math.abs(oldZ - targetZ) < 100 then
            baseZ = Lerp(1 - math.exp(-FrameTime() * 16), oldZ, targetZ)
        end
        ply.ZC_AA_BaseZ = baseZ
        local base = Vector(origin.x, origin.y, baseZ)

        local clampHead
        if isvector(headPos) then
            local want = headPos.z
            local old = ply.ZC_AA_HeadZ
            if not old or math.abs(old - want) > 24 then
                clampHead = want
            else
                clampHead = Lerp(1 - math.exp(-FrameTime() * 12), old, want)
            end
            ply.ZC_AA_HeadZ = clampHead
        end

        local wrist = base + fwd * WRIST_FWD + up * WRIST_UP + right * (sign * WRIST_SIDE)
        if clampHead then
            wrist.z = math.min(wrist.z, clampHead - 4)
        end
        PoseArmC(ply, bS, mS, wrist, right * (sign * 0.8) - up * 1.2, ease)

        local holdPos = wrist - fwd * HOLD_FWD - up * HOLD_DOWN
            + right * (-sign * HOLD_SIDE)
        local model = string.lower((IsValid(ply) and ply:GetModel()) or "")
        if not string.find(model, "female", 1, true) then
            holdPos = holdPos + up * 0.7
        end
        if clampHead then
            holdPos.z = math.min(holdPos.z, clampHead - 6)
        end
        local gripRoll, gripRollToward = 0, nil
        if side == "R" or side == "L" then
            gripRoll = (side == "R") and 90 or -90
            gripRollToward = nil
        end

        if ply.ZC_AA_RollSide ~= side then
            ply.ZC_AA_RollSide = side
            for k in pairs(GRIP_ROLL_SIGN) do GRIP_ROLL_SIGN[k] = nil end
            for k in pairs(GRIP_ROLL_CUR) do GRIP_ROLL_CUR[k] = nil end
        end

        PoseArmC(ply, bO, mO, holdPos,
            right * (-sign * 0.8) - up * 1.2,
            ease, gripRoll, gripRollToward, GRIP_ROLL_SIGN, GRIP_ROLL_CUR)

        ClenchHandC(ply, supportSide, gripEase * GRIP_AMOUNT, false,
            side == "R")
        ClenchHandC(ply, side, fistEase * CUT_FIST, true, false)
    end

    local FUMBLE_ANIM_TIME = 0.90
    local FumblePoseC

    FumblePoseC = function(ply, t, melee)
        local b = ArmBonesC(ply, "R")
        if not b then return end
        ZeroArmC(ply, b)
        ply:SetupBones()
        local m = ReadArmC(ply, b)
        if not m then return end

        local wrist = m[3]:GetTranslation()
        local aim = ply:GetAimVector()
        local back = Vector(-aim.x, -aim.y, 0)
        if back:LengthSqr() < 0.01 then
            back = -ply:GetForward()
            back.z = 0
        end
        if back:LengthSqr() < 0.01 then back = Vector(0, 1, 0) end
        back:Normalize()

        local up = Vector(0, 0, 1)
        local k = math.sin(math.Clamp(t / FUMBLE_ANIM_TIME, 0, 1) * math.pi)
        local target
        local pole = ply:GetRight() * 0.8 - up * 1.2
        if melee then
            target = wrist + back * (10 * k) - up * (16 * k)
        else
            target = wrist + back * (18 * k) + up * (8 * k)
        end
        PoseArmC(ply, b, m, target, pole, 1)
    end

    hook.Add("Think", "ZC_ArmHoldPose", function()
        for _, ply in ipairs(player.GetAll()) do
            local alive = IsValid(ply) and ply:Alive()
            local fumble = false

            local at = ply:GetNWFloat("ZC_AA_FumbleAt", 0)
            if at ~= (ply.ZC_AA_FumbleSeen or 0) then
                ply.ZC_AA_FumbleSeen = at
                ply.ZC_AA_FumbleStart = at > 0 and CurTime() or nil
                if at > 0 then ply.ZC_AA_Ease = 0 end
            end

            local start = ply.ZC_AA_FumbleStart
            if start and not alive then
                ply.ZC_AA_FumbleStart = nil
                start = nil
            end
            if start then
                local t = CurTime() - start
                if t < FUMBLE_ANIM_TIME then
                    FumblePoseC(ply, t, ply:GetNWBool("ZC_AA_FumbleMelee", false))
                    ply.ZC_AA_FumblePosed = true
                    fumble = true
                else
                    ply.ZC_AA_FumbleStart = nil
                    if ply.ZC_AA_FumblePosed then
                        ply.ZC_AA_FumblePosed = false
                        if not ply:GetNWBool("ZC_AA_Hold", false) then
                            ResetArmsC(ply)
                        end
                    end
                end
            end

            -- fractured: an open throat owns the arms (sh_neck_slash poses
            -- them in PrePlayerDraw); both poses on one arm bent it
            local holding = alive and ply:GetNWBool("ZC_AA_Hold", false)
                and not fumble and not ply:GetNWBool("ZC_NeckStagger", false)
            local ease = ply.ZC_AA_Ease or 0
            local gripEase = ply.ZC_AA_GripEase or 0
            local fistEase = ply.ZC_AA_FistEase or 0
            if holding and not ply.ZC_AA_WasHolding then
                ease = 0
                gripEase = 0
                fistEase = 0
                ply.ZC_AA_BaseZ = nil
                ply.ZC_AA_HeadZ = nil
                for k in pairs(GRIP_ROLL_CUR) do GRIP_ROLL_CUR[k] = nil end
            end
            ply.ZC_AA_WasHolding = holding

            if holding then
                ease = math.min(1, ease + FrameTime() / CFG.HOLD_EASE)
                gripEase = math.min(1, gripEase + FrameTime() / CFG.FINGER_EASE)
                fistEase = math.min(1, fistEase + FrameTime() / CFG.FIST_EASE)
            else
                ease = math.max(0, ease - FrameTime() / CFG.HOLD_RELEASE)
                gripEase = math.max(0, gripEase - FrameTime() / CFG.HOLD_RELEASE)
                fistEase = math.max(0, fistEase - FrameTime() / CFG.HOLD_RELEASE)
            end
            local neckOwns = ply:GetNWBool("ZC_NeckStagger", false) or (alive and ArmedC(ply))
            if neckOwns then ease, gripEase, fistEase = 0, 0, 0 end -- let go at once, no fade fighting the neck pose
            ply.ZC_AA_Ease = ease
            ply.ZC_AA_GripEase = gripEase
            ply.ZC_AA_FistEase = fistEase

            if neckOwns then
                if ply.ZC_AA_Posed then
                    ply.ZC_AA_Posed = false
                    ResetArmsC(ply)
                end
            elseif ease > 0 and alive and not fumble and hg.WristUsesIK and hg.WristUsesIK(ply) then
                -- posed by the arm IK (hg.WristHands)
                if ply.ZC_AA_Posed then
                    ply.ZC_AA_Posed = false
                    ResetArmsC(ply)
                end
            elseif ease > 0 and alive and not fumble then
                local side = ply:GetNWBool("ZC_AA_SideR", false)
                    and "R" or "L"
                HoldPoseC(ply, side, SmoothC(ease), SmoothC(gripEase),
                    SmoothC(fistEase))
                ply.ZC_AA_Posed = true
            elseif ply.ZC_AA_Posed and not fumble and not ply:GetNWBool("ZC_AA_Hold", false) then
                ply.ZC_AA_Posed = false
                ResetArmsC(ply)
            end
        end
    end)
    concommand.Add("armartery_thumb", function(_, _, args)
        local lp = LocalPlayer and LocalPlayer() or nil
        if IsValid(lp) and not game.SinglePlayer()
            and not ((lp.IsAdmin and lp:IsAdmin()) or (lp.IsSuperAdmin and lp:IsSuperAdmin())) then
            return
        end
        local p = tonumber(args[1]) or 0
        local y = tonumber(args[2]) or 0
        local r = tonumber(args[3]) or 0
        THUMB_CURL_FIST.R = Angle(p, y, r)
        THUMB_CURL_FIST.L = Angle(p, y, r)
    end)

    local function ForwardArm(cmd, args)
        net.Start("ZC_ArmTest")
        net.WriteString(cmd)
        net.WriteString((args and args[1]) or "")
        net.SendToServer()
    end
    concommand.Add("armartery_test", function(_, _, args) ForwardArm("test", args) end)
    concommand.Add("armartery_reset", function() ForwardArm("reset", {}) end)

    local function WrapMeleeSlowC(wep)
        if not IsValid(wep) or wep.ZC_WristSlowC
            or not IsMeleeWeaponForSlow(wep) then return end
        if not isfunction(wep.PrimaryAttack) then return end

        wep.ZC_WristSlowC = true
        local original = wep.PrimaryAttack
        wep.PrimaryAttack = function(self, ...)
            local owner = self:GetOwner()
            if IsValid(owner) and owner:GetNWBool("ZC_AA_Active", false)
                and owner:GetNWBool("ZC_AA_SideR", false) then
                local now = CurTime()
                if now < (self.ZC_WristNextC or 0) then return end
                local wait = tonumber(self.WaitTime1)
                    or tonumber(self.AttackTime) or 0.4
                self.ZC_WristNextC = now + math.max(0.05, wait / WRIST_MELEE_SLOW)
            end
            return original(self, ...)
        end
    end

    hook.Add("Think", "ZC_AA_WristMeleeSlowC", function()
        local lp = LocalPlayer and LocalPlayer() or nil
        if not IsValid(lp) then return end
        WrapMeleeSlowC(lp:GetActiveWeapon())
    end)

    return
end


local AUDIO_EXT = { wav = true, mp3 = true, ogg = true, flac = true }
local function IsAudio(name)
    if not name then return false end
    local ext = string.lower(string.GetExtensionFromFilename(name) or "")
    return AUDIO_EXT[ext] == true
end

local function AddRes(path)
    if file.Exists(path, "GAME") then resource.AddSingleFile(path) end
end

local PAIN_SOUNDS = { male = {}, female = {} }
local VICTIM_MUSIC = {}

do
    for _, sub in ipairs({ "male", "female" }) do
        local base = "sound/armartery/" .. sub
        for _, f in ipairs(file.Find(base .. "/*", "GAME") or {}) do
            -- "woman" excluded: it is 48 kHz which EmitSound cannot play
            -- (*** Invalid sample rate (48000))
            if IsAudio(f) and not string.find(string.lower(f), "skibidi", 1, true)
                and not string.find(string.lower(f), "woman", 1, true) then
                local path = "armartery/" .. sub .. "/" .. f
                AddRes("sound/" .. path)
                table.insert(PAIN_SOUNDS[sub], path)
            end
        end
    end

    local musicBase = "sound/" .. CFG.MUSIC_FOLDER
    for _, f in ipairs(file.Find(musicBase .. "/*", "GAME") or {}) do
        if IsAudio(f) then
            local path = CFG.MUSIC_FOLDER .. "/" .. f
            AddRes("sound/" .. path)
            table.insert(VICTIM_MUSIC, path)
        end
    end
    AddRes("sound/" .. CFG.MUSIC_FALLBACK)
end

local function Smooth(x)
    x = math.Clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

Female = function(ply)
    if ThatPlyIsFemale then
        local ok, res = pcall(ThatPlyIsFemale, ply)
        if ok then return res and true or false end
    end
    local model = string.lower((IsValid(ply) and ply:GetModel()) or "")
    return string.find(model, "female", 1, true) ~= nil
end

local function PickFrom(list, last)
    if not list or #list == 0 then return nil end
    local text
    for _ = 1, 6 do
        text = list[math.random(#list)]
        if text ~= last then break end
    end
    return text
end

local function Say(ply, text)
    if not IsValid(ply) or not text then return end
    if ply.Notify then
        pcall(ply.Notify, ply, text, 0, nil, 1, nil, Color(255, 120, 120, 255))
    else
        ply:PrintMessage(HUD_PRINTCENTER, text)
    end
end

local function PickThought(ply, list)
    local st = IsValid(ply) and ply.ZC_ArmArtery
    if st and st.bluntInjury then return end
    if st and not st.arterial and (st.thoughtCount or 0) >= 2 then return end
    local text = PickFrom(list, st and st.lastThought or nil)
    if not text then return end
    if st then
        st.lastThought = text
        st.thoughtCount = (st.thoughtCount or 0) + 1
    end
    Say(ply, text)
end

-- The hold/music/thought system is wrist-only now. The upper-arm and forearm
-- arm arteries still bleed (default organ behaviour) but no longer start the
-- holding animation or the soundtrack.
local WRIST_KIND = { L = "lwristartery", R = "rwristartery" }

local function IsArmWound(w, ids)
    if not (w and w[4]) then return false end
    for _, id in ipairs(ids or {}) do
        if id and w[4] == id then return true end
    end
    return false
end

local function StrongestArmWound(org, side)
    if not org then return end
    local shotTime = org["ZC_ArmShot" .. side]
    if not shotTime or CurTime() - shotTime > 15 then return end

    local ent = org.owner
    if not IsValid(ent) then return end
    local prefix = "ValveBiped.Bip01_" .. side .. "_"
    local ids = {
        ent:LookupBone(prefix .. "Forearm"),
        ent:LookupBone(prefix .. "UpperArm"),
        ent:LookupBone(prefix .. "Hand"),
    }

    local best
    for _, w in ipairs((org and org.wounds) or {}) do
        if IsArmWound(w, ids) then
            local damage = tonumber(w[1]) or 0
            if damage > 0 and (not best or damage > (tonumber(best[1]) or 0)) then
                best = w
            end
        end
    end
    return best
end

-- the client's predicted organism does not carry the server's arterial list;
-- it is synced onto the player entity (and its ragdoll) as a netvar instead
local function WristWoundList(org)
    local list = org.arterialwounds
    local ent = org.owner
    if IsValid(ent) then
        -- Prefer the synchronized copy on the client. A predicted organism
        -- can keep the last wound list after the server has already bandaged
        -- it, which used to leave the wrist-thought state running on a healed
        -- player.
        local synced = ent.arterialwounds
        local net = ent.GetNetVar and ent:GetNetVar("arterialwounds")
        if net ~= nil then synced = net end
        if CLIENT or (not list or #list == 0) then
            list = synced or list
        end
    end
    return list or {}
end

local function HasArmArtery(org, side)
    if not org then return false end
    local kind = WRIST_KIND[side]
    if not kind then return false end
    for _, w in ipairs(WristWoundList(org)) do
        if w and w[7] == kind and (tonumber(w[1]) or 0) > 0 then return true end
    end
    return false
end

local function FindArmWound(org, side)
    if not org then return end
    local kind = WRIST_KIND[side]
    if not kind then return end
    for _, w in ipairs(WristWoundList(org)) do
        if w and w[7] == kind and (tonumber(w[1]) or 0) > 0 then return w end
    end
    return nil
end

local function FindArmSides(org)
    local sides = {}
    for _, side in ipairs({ "L", "R" }) do
        if not org[string.lower(side) .. "armamputated"] and HasArmArtery(org, side) then
            sides[side] = true
        end
    end
    return sides
end

local function ArmDamage(org, side)
    local key = WRIST_KIND[side]
    if not key then return 0 end
    local damage = 0
    for _, w in ipairs(WristWoundList(org)) do
        if w and w[7] == key and (tonumber(w[1]) or 0) > 0 then
            damage = math.max(damage, tonumber(w[1]) or 0)
        end
    end
    return damage
end

local function PreferredArm(org, sides)
    if not sides then return nil end
    local left = sides.L and ArmDamage(org, "L") or nil
    local right = sides.R and ArmDamage(org, "R") or nil
    if not left then return right and "R" or nil end
    if not right then return "L" end
    if left > right then return "L" end
    if right > left then return "R" end
    return nil
end

local function LeftWristWound(org, recent)
    local ent = org and org.owner
    if not IsValid(ent) then return end
    local id = ent:LookupBone("ValveBiped.Bip01_L_Forearm")
    for _, w in ipairs((org and org.wounds) or {}) do
        if id and w[4] == id then
            if not recent or (CurTime() - (w[5] or 0)) <= recent then
                return w
            end
        end
    end
end

local function SetHoldWound(ply, st, active)
    local org = ply.organism
    if not org then return end

    if active then
        local wound = st.wound
        if not wound then
            wound = FindArmWound(org, st.side)
        end

        if wound then
            local arterial = wound[7] == "lwristartery" or wound[7] == "rwristartery"
            org.manualHoldWound = true
            org.manualHoldWoundTarget = wound
            org.manualHoldWoundHands = 1
            org.manualHoldWoundUseRight = st.side == "R"
            org.manualHoldWoundArterial = arterial
            st.holdWoundTarget = wound
            return
        end
    end

    if st.holdWoundTarget and org.manualHoldWoundTarget == st.holdWoundTarget then
        org.manualHoldWound = false
        org.manualHoldWoundTarget = nil
        org.manualHoldWoundHands = 0
        org.manualHoldWoundUseRight = false
        org.manualHoldWoundArterial = false
    end
    st.holdWoundTarget = nil
end

local function SelfCutWrist(ply, org)
    local sc = ply.ZC_SelfCut
    if sc and sc.mode == "wrist" then return true end
    return LeftWristWound(org, 5) ~= nil
end

local function WoundPos(rag, wound)
    if not IsValid(rag) or not wound then return end
    local bone = wound[4]
    if not bone then return end

    -- wounds store either a bone index (number) or a bone name (string);
    -- GetBonePosition only accepts an index, so resolve names first
    -- (a string here used to error out of the artery tick timer entirely)
    if isstring(bone) then
        bone = rag:LookupBone(bone)
        if not bone then return end
    end

    local bpos, bang = rag:GetBonePosition(bone)
    if not bpos or not bang then return end
    return LocalToWorld(wound[2], wound[3], bpos, bang)
end

local function Phys(rag, boneName)
    local b = rag:LookupBone(boneName)
    if not b then return end
    local p = rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(b))
    if IsValid(p) then return p end
end

local function Ent(ply)
    return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
end

local function Pull(p, target, blend, gain, maxSpeed)
    if not IsValid(p) or not target then return end
    local want = (target - p:GetPos()) * gain
    if want:LengthSqr() > maxSpeed * maxSpeed then
        want = want:GetNormalized() * maxSpeed
    end
    p:Wake()
    p:SetVelocity(LerpVector(blend, p:GetVelocity(), want))
end

local function PickPainSound(ply)
    local gender = Female(ply) and "female" or "male"
    local list = PAIN_SOUNDS[gender]
    if list and #list > 0 then return list[math.random(#list)] end
    return nil
end

local function StopPainSound(st)
    if not st then return end
    local ent, path = st.painSoundEnt, st.painSoundPath
    if IsValid(ent) and path then
        pcall(ent.StopSound, ent, path)
    end
    st.painSoundEnt = nil
    st.painSoundPath = nil
end

local function PlayPainSound(ply, st)
    local path = PickPainSound(ply)
    if not path then return end
    local ent = Ent(ply)
    if IsValid(ent) then
        StopPainSound(st)
        pcall(ent.EmitSound, ent, path, CFG.SOUND_VOL, math.random(94, 108))
        if st then
            st.painSoundEnt = ent
            st.painSoundPath = path
        end
    end
end

local function SendMusic(ply, on, path)
    if not IsValid(ply) then return end
    net.Start("ZC_ArmMusic")
    net.WriteBool(on and true or false)
    net.WriteString(path or "")
    net.Send(ply)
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

local function ResetArms(ply)
    if not IsValid(ply) then return end
    for _, side in ipairs({ "L", "R" }) do
        local b = ArmBones(ply, side)
        if b then ZeroArm(ply, b) end
    end
end

local function IsHands(wep)
    if not IsValid(wep) then return true end
    local class = string.lower(wep:GetClass())
    if string.find(class, "hands", 1, true) then return true end
    if string.find(class, "fist", 1, true) then return true end
    if wep.GetFists then
        local ok, res = pcall(wep.GetFists, wep)
        if ok and res then return true end
    end
    return false
end

local function IsUnarmed(ply)
    local wep = ply:GetActiveWeapon()
    return IsHands(wep)
end

local function IsMelee(wep)
    if not IsValid(wep) then return false end
    return wep.ismelee2 == true or wep.Base == "weapon_melee" or wep.ismelee == true
end

local function OtherPoseActive(ply)
    local ns = ply.ZC_Neck
    if ns and not ns.fallen then return true end
    -- ZC_SelfCut is only the debug-test flag and used to stick on the player,
    -- permanently blocking the wrist hold. Ignore it.
    if ply.ZC_LegArtery then return true end
    return false
end

local function ShouldHoldPose(ply, st)
    if not IsValid(ply) or not ply:Alive() then return false end
    if IsValid(ply.FakeRagdoll) then return false end
    if not ply:OnGround() or ply:InVehicle() then return false end
    -- both hands are needed for this: whoever keeps a weapon out does not hold it
    if not IsUnarmed(ply) then return false end

    local speed = ply:GetVelocity():Length2D()
    local walk = ply:GetWalkSpeed() or 200
    local run = ply:GetRunSpeed() or 400
    local sprinting = (not ply:Crouching() and ply:KeyDown(IN_SPEED) and speed > walk * 0.5)
        or speed > math.max(walk * 1.35, run * 0.70)
    if sprinting then return false end

    local wep = ply:GetActiveWeapon()
    if IsValid(wep) and wep.GetCarrying then
        local ok, carrying = pcall(wep.GetCarrying, wep)
        if ok and IsValid(carrying) then return false end
    end
    -- Do not block on raised fists here: the hold code below lowers them.
    -- Blocking on GetFists made the pose unreachable whenever the hands SWEP
    -- still had its fists up, so an opened wrist was never clutched.
    if ply:KeyDown(IN_ATTACK) then return false end

    if OtherPoseActive(ply) then return false end
    if ply.fracLootEnt ~= nil then return false end -- both hands are searching something
    if not st.sides then return false end
    local cut = st.side
    local other = cut == "L" and "R" or "L"
    local org = ply.organism
    if org and org[string.lower(other) .. "armamputated"] then return false end
    if not st.sides[cut] then return false end
    return true
end

local function SetupRagdoll(st, rag)
    st.rag = rag
    st.head = Phys(rag, "ValveBiped.Bip01_Head1")
    st.spine = Phys(rag, "ValveBiped.Bip01_Spine2")
    st.pelvis = Phys(rag, "ValveBiped.Bip01_Pelvis")

    local cut = st.side
    local other = cut == "L" and "R" or "L"
    st.cutUpper = Phys(rag, "ValveBiped.Bip01_" .. cut .. "_UpperArm")
    st.cutFore = Phys(rag, "ValveBiped.Bip01_" .. cut .. "_Forearm")
    st.cutHand = Phys(rag, "ValveBiped.Bip01_" .. cut .. "_Hand")
    st.otherUpper = Phys(rag, "ValveBiped.Bip01_" .. other .. "_UpperArm")
    st.otherFore = Phys(rag, "ValveBiped.Bip01_" .. other .. "_Forearm")
    st.otherHand = Phys(rag, "ValveBiped.Bip01_" .. other .. "_Hand")
    st.feet = {
        Phys(rag, "ValveBiped.Bip01_R_Foot"),
        Phys(rag, "ValveBiped.Bip01_L_Foot"),
    }
    st.holdTarget = nil
end

local THOUGHTS

local function RagdollTick(ply, st, now, dt)
    local rag = ply.FakeRagdoll
    if not IsValid(rag) then
        st.rag = nil
        return
    end
    if IsValid(ply.GetupAnim) or (ply.WWE_HoldDownUntil or 0) > CurTime()
        or (hg.IsGettingUp and hg.IsGettingUp(ply)) then return end
    if st.rag ~= rag or (st.ragSide and st.ragSide ~= st.side) then
        st.ragSide = st.side
        SetupRagdoll(st, rag)
    end
    if rag:IsPlayerHolding() then return end

    -- While the stun/taser/strangle branch owns the ragdoll (CanControlFake)
    -- its joints are stretchy (m_ragdoll.allowStretch = true) and the head
    -- forces below ratchet the neck joint apart; a death during or right
    -- after that window would freeze the stretched head on the corpse.
    -- Pause the wriggle for those ticks.
    if rag.hgNoControl then return end

    local pain = st.painT or 0
    st.wigglePhase = (st.wigglePhase or 0) + dt *
        Lerp(CFG.WRIGGLE_MIN, CFG.WRIGGLE_MAX, pain) * math.pi * 2
    local s1 = math.sin(st.wigglePhase)
    local s2 = math.cos(st.wigglePhase * 0.73 + 1.1)
    local force = CFG.WRIGGLE_FORCE * (0.35 + 0.65 * pain)

    if IsValid(st.spine) then
        st.spine:AddVelocity(Vector(s1 * force, s2 * force * 0.7, 0))
        st.spine:AddAngleVelocity(Vector(0, 0, s2 * force * 0.6))
    end
    if IsValid(st.pelvis) then
        st.pelvis:AddVelocity(Vector(-s1 * force * 0.6, -s2 * force * 0.5, 0))
    end
    if IsValid(st.head) then
        st.head:AddVelocity(Vector(s2 * force * 0.8, s1 * force * 0.6, 0))
    end
    for _, f in ipairs(st.feet or {}) do
        if IsValid(f) then
            f:AddVelocity(Vector(0, 0, s1 * force * 0.35))
        end
    end

    for _, p in ipairs({ st.cutUpper, st.cutFore, st.cutHand }) do
        if IsValid(p) then
            p:SetVelocity(p:GetVelocity() * CFG.CUT_ARM_DAMP)
            p:SetAngleVelocity(p:GetAngleVelocity() * CFG.CUT_ARM_DAMP)
        end
    end

    local consName = st.side == "L" and "ConsLH" or "ConsRH"
    local cons = rag[consName]
    if IsValid(cons) then
        if st.gripCons ~= cons then
            st.gripCons = cons
            st.gripStart = now
            st.gripHold = math.Rand(CFG.GRIP_SLIP_MIN, CFG.GRIP_SLIP_MAX)
        end
        if now - st.gripStart >= st.gripHold then
            pcall(cons.Remove, cons)
            rag[consName] = nil
            st.gripCons = nil
            if now >= (st.nextGripThought or 0) then
                st.nextGripThought = now + CFG.GRIP_THOUGHT_GAP
                PickThought(ply, THOUGHTS.grip)
            end
        end
    else
        st.gripCons = nil
    end

    local org = ply.organism
    local other = st.side == "L" and "R" or "L"
    local otherGone = org and org[string.lower(other) .. "armamputated"]
    if not otherGone and not (st.sides and st.sides.L and st.sides.R) then
        local w = FindArmWound(ply.organism, st.side)
        local wpos = WoundPos(rag, w)
        if wpos and IsValid(st.otherHand) then
            local want = wpos + Vector(0, 0, 1.5)
            local holdTarget = st.holdTarget
            if not holdTarget then
                holdTarget = want
            else
                holdTarget = LerpVector(
                    1 - math.exp(-(dt or 0.05) * 8), holdTarget, want)
            end
            st.holdTarget = holdTarget

            for _, p in ipairs({ st.otherUpper, st.otherFore, st.otherHand }) do
                if IsValid(p) then
                    p:SetVelocity(p:GetVelocity() * CFG.HOLD_ARM_DAMP)
                    p:SetAngleVelocity(p:GetAngleVelocity() * CFG.HOLD_ARM_DAMP)
                end
            end

            Pull(st.otherHand, holdTarget, CFG.HOLD_BLEND, CFG.HOLD_GAIN,
                CFG.HOLD_SPEED)
            if IsValid(st.otherFore) then
                Pull(st.otherFore,
                    LerpVector(0.5, st.otherHand:GetPos(), holdTarget),
                    CFG.HOLD_BLEND * 0.6, CFG.HOLD_GAIN * 0.8, CFG.HOLD_SPEED)
            end
            if IsValid(st.otherUpper) then
                local forePos = IsValid(st.otherFore) and st.otherFore:GetPos() or holdTarget
                Pull(st.otherUpper, LerpVector(0.5, forePos, holdTarget),
                    CFG.HOLD_BLEND * 0.35, CFG.HOLD_GAIN * 0.6, CFG.HOLD_SPEED)
            end
        end
    end
end

THOUGHTS = {
    cutArm = {
        "My arm...",
        "It's my arm. It's my arm.",
        "I can see it. I can see the blood.",
        "Why won't it stop?",
        "I need to hold it.",
        "I can see the cut.",
        "The blood is running down my arm.",
        "My fingers are going numb.",
        "I can't stop shaking.",
        "Keep pressure on it. Keep pressure on it.",
        "Don't look at it. Don't look.",
        "The blood is so warm...",
        "My sleeve is soaked.",
        "There's blood everywhere.",
        "I have to hold it together.",
        "Not like this...",
    },
    cutArtery = {
        "That's too much blood.",
        "The blood is coming out too fast...",
        "My arm is opening up...",
        "My wrist... it's open.",
        "It's deeper than I thought.",
        "It went too deep...",
        "I can feel it pulsing.",
        "It's spurting...",
    },
    grip = {
        "I can't get a good grip..",
        "My fingers won't close.",
        "It just slipped out of my hand.",
        "I can't hold it...",
        "My hand is useless like this.",
        "Come on... hold it. Hold it.",
        "I can't grip anything.",
        "My arm won't listen to me.",
    },
    dropGun = {
        "The recoil tore it right out of my hand..",
        "I lost the gun. I lost the gun.",
        "It kicked back and I couldn't hold it.",
        "The gun flew out of my hand..",
        "I can't hold a gun like this...",
        "It slipped.",
        "I lost the gun."
    },
    dropMelee = {
        "The weapon slid right out of my hand.",
        "It just...left my hand.",
        "My fingers let go of the handle.",
        "I can't keep a hold of it.",
        "I couldn't grip it any longer.",
        "It hurts too much to hold anything..",
        "My hand won't hold anything.",
    },
    stand = {
        "I need to keep pressure on it.",
        "It won't stop bleeding.",
        "My arm is on fire.",
        "I have to keep holding it.",
        "Don't let go... Don't let go.",
        "It's getting warm...",
        "I can feel it running down my arm.",
        "This is bad. This is really bad.",
        "My sleeve is soaked.."
    },
    floor = {
        "I'm holding it... it's not stopping.",
        "My arm won't move...",
        "It's so warm...",
        "Somebody... please...",
        "Don't let go. Keep pressing.",
        "I can't feel my fingers...",
        "It's all over the floor...",
    },
    help = {
        "Over here... help me...",
        "Please... my arm...",
        "Don't just stand there...",
        "Press hard...",
        "Please...",
        "I don't want to die here.",
        "I need a tourniquet..",
    },
    fade = {
        "Everything is getting quiet...",
        "My whole arm is cold...",
        "It doesn't hurt as much now...",
        "The light is going out...",
        "Is this...",
        "I can't keep my eyes open...",
    },
    adrenaline = {
        "I cant stop shaking..",
        "My hands are steady...",
        "I can still move...",
        "The pain...",
        "Keep moving. Keep moving.",
        "Not yet... please.",
    },
}

local function ThoughtStage(ply, st, org)
    if st.out then return nil end
    if st.fallen or IsValid(ply.FakeRagdoll) then
        if org.blood and org.blood < 3200 then return "fade" end
        if st.helperNear and (st.floorAge or 0) > 2 then return "help" end
        return "floor"
    end
    if (org.adrenaline or 0) >= 1.5 and not st.adrenalineSaid then
        return "adrenaline"
    end
    return "stand"
end

local function StartState(ply, st, now)
    local org = ply.organism
    st.start = now
    st.sides = st.sides or FindArmSides(org)
    st.side = st.side or PreferredArm(org, st.sides)
        or (st.sides.R and "R" or "L")
    st.wound = st.wound or FindArmWound(org, st.side)
    st.arterial = HasArmArtery(org, st.side)
    st.bluntInjury = not st.arterial
        and not st.realSelfCut
        and not ((org["ZC_ArmShot" .. st.side] or 0) > CurTime() - 15)
    st.painBase = math.Clamp((tonumber(org.pain) or 0) / 120, 0.15, 0.45)
    st.painT = st.painBase
    st.wigglePhase = 0
    st.hold = false
    st.holdEase = 0
    st.rag = nil
    st.ragSide = nil
    st.lastThought = nil
    st.thoughtCount = 0
    st.nextThought = now + math.Rand(1.2, 2.2)
    st.nextSound = now + math.Rand(1.0, 3.0)
    st.prevAttack = ply:KeyDown(IN_ATTACK)
    st.nextGripThought = 0
    st.fallen = false
    st.floorAge = 0
    st.adrenalineSaid = false
    st.out = false
    st.music = (#VICTIM_MUSIC > 0) and VICTIM_MUSIC[math.random(#VICTIM_MUSIC)]
        or CFG.MUSIC_FALLBACK
    st.musicOn = false
    st.musicSent = false
    st.musicStartAt = nil

    ply:SetNWBool("ZC_AA_Active", true)
    ply:SetNWBool("ZC_AA_SideR", st.side == "R")
    ply:SetNWBool("ZC_AA_Hold", false)

    PickThought(ply, st.arterial and THOUGHTS.cutArtery or THOUGHTS.cutArm)
    PlayPainSound(ply, st)

    if ply.AddNaturalAdrenaline then
        pcall(ply.AddNaturalAdrenaline, ply, CFG.ADRENALINE_START)
    end
    org.adrenaline = math.max(org.adrenaline or 0, CFG.ADRENALINE_START)
    org.adrenalineAdd = math.max(org.adrenalineAdd or 0, CFG.ADRENALINE_ADD)
    org.fear = math.max(org.fear or 0, 1)

    -- soundtrack start/stop is handled in UpdatePlayer: it only plays while
    -- the artery is actually cut open and bleeding, never for plain arm damage

end

local function ClearState(ply)
    if not IsValid(ply) then return end
    local st = ply.ZC_ArmArtery
    ply.ZC_ArmArtery = nil
    if st then
        StopPainSound(st)
        SetHoldWound(ply, st, false)
    end
    ply:SetNWBool("ZC_AA_Active", false)
    ply:SetNWBool("ZC_AA_Hold", false)
    ResetArms(ply)
    -- (the soundtrack is NOT stopped here: this state flickers and gets
    -- recreated, which used to restart the track every time; MusicLifecycle
    -- in the artery tick stops it only when the wrist is fixed / unconscious / dead)
end

local function ShouldSlowMeleeS(ply)
    local st = IsValid(ply) and ply.ZC_ArmArtery
    return st and st.side == "R" and st.sides and (st.sides.L or st.sides.R) or false
end

local function WrapMeleeSlowS(wep)
    if not IsValid(wep) or wep.ZC_WristSlowS
        or not IsMeleeWeaponForSlow(wep) then return end
    if not isfunction(wep.PrimaryAttack) then return end

    wep.ZC_WristSlowS = true
    local original = wep.PrimaryAttack
    wep.PrimaryAttack = function(self, ...)
        if ShouldSlowMeleeS(self:GetOwner()) then
            local now = CurTime()
            if now < (self.ZC_WristNextS or 0) then return end
            local wait = tonumber(self.WaitTime1)
                or tonumber(self.AttackTime) or 0.4
            self.ZC_WristNextS = now + math.max(0.05, wait / WRIST_MELEE_SLOW)
        end
        return original(self, ...)
    end
end

local function DropFumbledWeapon(ply, st, wep, vel, melee)
    if not IsValid(ply) or not IsValid(wep) then return end
    local class = wep:GetClass()

    ply:SetNWBool("ZC_AA_FumbleMelee", melee and true or false)
    ply:SetNWFloat("ZC_AA_FumbleAt", CurTime())

    if wep.RemoveFake then pcall(wep.RemoveFake, wep) end
    pcall(ply.DropWeapon, ply, wep, nil, vel)

    if vel and vel:LengthSqr() > 1 then
        timer.Simple(0, function()
            if not IsValid(wep) then return end
            local phys = wep:GetPhysicsObject()
            if IsValid(phys) then
                phys:Wake()
                phys:SetVelocity(vel)
                phys:AddAngleVelocity(VectorRand() * (melee and 70 or 220))
            end
        end)
    end

    if st then
        st.gripLost = true
        st.ragSide = nil
        if CurTime() >= (st.nextGripThought or 0) then
            st.nextGripThought = CurTime() + CFG.GRIP_THOUGHT_GAP
            PickThought(ply, melee and THOUGHTS.dropMelee or THOUGHTS.dropGun)
        end
    end
end

hook.Add("PlayerDroppedWeapon", "ZC_ArmDropAnim", function(ply, wep)
    if not IsValid(ply) or not ply:Alive() or not IsValid(wep) then return end
    local st = ply.ZC_ArmArtery
    if not st or not st.sides or not st.sides.R then return end
    ply:SetNWBool("ZC_AA_FumbleMelee", IsMelee(wep) and true or false)
    ply:SetNWFloat("ZC_AA_FumbleAt", CurTime())
end)

local function UpdatePlayer(ply, st, now, dt)
    local org = ply.organism
    if not (IsValid(ply) and ply:Alive() and org) then
        ClearState(ply)
        return
    end

    local sides = FindArmSides(org)
    if not next(sides) then
        ClearState(ply)
        return
    end
    st.sides = sides
    if not sides[st.side] then
        st.side = PreferredArm(org, sides) or (sides.R and "R" or "L")
        st.ragSide = nil
    end

    local preferred = PreferredArm(org, sides)
    if st.hold and preferred and preferred ~= st.side
        and ArmDamage(org, preferred) > ArmDamage(org, st.side) + 0.35 then
        st.swapTo = preferred
        st.swapAt = now + 0.55
        st.hold = false
        st.holdEase = 0
        ply:SetNWBool("ZC_AA_Hold", false)
        SetHoldWound(ply, st, false)
    elseif not st.hold and not st.swapTo and preferred
        and preferred ~= st.side then
        st.side = preferred
        st.ragSide = nil
        ply:SetNWBool("ZC_AA_SideR", st.side == "R")
    end

    if st.swapTo and now >= (st.swapAt or 0) then
        st.side = st.swapTo
        st.swapTo = nil
        st.ragSide = nil
        ply:SetNWBool("ZC_AA_SideR", st.side == "R")
    end

    st.wound = FindArmWound(org, st.side)
    st.arterial = HasArmArtery(org, st.side)
    CapLimbArteryWounds(org)

    -- soundtrack lifecycle moved to MusicLifecycle in the artery tick below:
    -- it runs for every player independent of this state, which flickers and
    -- used to restart the track every time it re-created

    local activeWep = ply:GetActiveWeapon()
    if IsValid(activeWep) then WrapMeleeSlowS(activeWep) end

    local age = math.max(0, now - (st.start or now))
    local base = math.Clamp(st.painBase or 0.15, 0, 0.9)
    st.painT = base + (1 - base) * Smooth(age / CFG.PAIN_RAMP)
    local painT = st.painT

    local painScale = cvArmPainScale:GetFloat()
    org.painadd = math.max(org.painadd or 0, painT * CFG.PAIN_ADD_MAX * painScale)
    org.avgpain = math.max(org.avgpain or 0, painT * CFG.PAIN_AVG_MAX * painScale)
    if sides.L then org.larm = math.max(org.larm or 0, painT * CFG.LIMB_MAX) end
    if sides.R then org.rarm = math.max(org.rarm or 0, painT * CFG.LIMB_MAX) end

    local out = (org.otrub and org.blood and org.blood <= 2400)
        or org.painUnconscious == true
        or (org.consciousness and org.consciousness < 0.1)
        or false
    if out and not st.out then
        st.out = true
        st.hold = false
        ply:SetNWBool("ZC_AA_Hold", false)
        StopPainSound(st)
        SetHoldWound(ply, st, false)
        ResetArms(ply)
        if st.musicOn then
            st.musicOn = false
            SendMusic(ply, false)
        end
    elseif not out then
        st.out = false
    end

    local attackNow = ply:KeyDown(IN_ATTACK)
    local attackPressed = attackNow and not st.prevAttack
    st.prevAttack = attackNow

    if sides.R and not out and attackPressed then
        local wep = ply:GetActiveWeapon()
        if IsValid(wep) and not IsHands(wep) and not wep.NoDrop then
            local melee = IsMelee(wep)

            if melee then
                local delay = math.max(0.1, (wep.AnimTime1 or (CFG.MELEE_SLIP_DELAY * 2)) * 0.9)
                timer.Simple(delay, function()
                    if not IsValid(ply) or not IsValid(wep) then return end
                    if ply.ZC_ArmArtery ~= st then return end
                    if ply:GetActiveWeapon() ~= wep then return end
                    if math.random(CFG.FUMBLE_CHANCE) ~= 1 then return end

                    local aim = ply:GetAimVector()
                    local flat = Vector(aim.x, aim.y, 0)
                    if flat:LengthSqr() > 0.01 then flat:Normalize() end
                    local vel = flat * CFG.MELEE_SLIP_FORCE
                        + Vector(0, 0, CFG.MELEE_SLIP_UP)
                    DropFumbledWeapon(ply, st, wep, vel, true)
                end)
            else
                timer.Simple(0.1, function()
                    if not IsValid(ply) or not IsValid(wep) then return end
                    if ply.ZC_ArmArtery ~= st then return end
                    if ply:GetActiveWeapon() ~= wep then return end
                    if math.random(CFG.FUMBLE_CHANCE) ~= 1 then return end

                    local clip = (wep.Clip1 and wep:Clip1()) or -1
                    local loaded = clip ~= 0
                    local vel = Vector(0, 0, 0)
                    if loaded then
                        local aim = ply:GetAimVector()
                        local flat = Vector(aim.x, aim.y, 0)
                        if flat:LengthSqr() > 0.01 then flat:Normalize() end
                        vel = -flat * CFG.FUMBLE_RECOIL + Vector(0, 0, CFG.FUMBLE_RECOIL_UP)
                    end
                    DropFumbledWeapon(ply, st, wep, vel, false)
                end)
            end
        end
    end

    if not out and now >= (st.nextThought or 0) then
        st.nextThought = now + math.Rand(CFG.THOUGHT_MIN, CFG.THOUGHT_MAX)
        st.floorAge = (st.fallen or IsValid(ply.FakeRagdoll))
            and ((st.floorAge or 0) + (CFG.THOUGHT_MIN + CFG.THOUGHT_MAX) * 0.5) or 0
        local stage = ThoughtStage(ply, st, org)
        if stage then
            if stage == "adrenaline" then st.adrenalineSaid = true end
            PickThought(ply, THOUGHTS[stage])
        end
    end

    if not out and now >= (st.nextSound or 0) then
        st.nextSound = now + math.Rand(CFG.SOUND_MIN, CFG.SOUND_MAX)
        PlayPainSound(ply, st)
    end

    local fallen = IsValid(ply.FakeRagdoll)
    if fallen ~= st.fallen then
        st.fallen = fallen
        if fallen then
            st.hold = false
            st.holdEase = 0
            ply:SetNWBool("ZC_AA_Hold", false)
            SetHoldWound(ply, st, false)
            ResetArms(ply)
        end
    end
    st.floorAge = fallen and ((st.floorAge or 0) + dt) or 0

    -- the weapon arm is cut open: the fingers let go of whatever they had
    if not st.slipped and HasArmArtery(org, "R") then
        st.slipAt = st.slipAt or now + math.Rand(0.12, 0.45)
        if out or fallen or now > st.slipAt + 1.5 then
            st.slipped = true
        elseif now >= st.slipAt then
            st.slipped = true
            local wep = ply:GetActiveWeapon()
            if IsValid(wep) and not IsHands(wep) and not wep.NoDrop and not ply:InVehicle() then
                DropFumbledWeapon(ply, st, wep, ply:GetVelocity() * 0.6 + ply:GetForward() * 45 + Vector(0, 0, 20), IsMelee(wep))
            end
        end
    end

    local wantHold = not out and not fallen and not st.swapTo
        and ShouldHoldPose(ply, st)

    -- a damaged but NOT cut-open arm is only held for a while: after
    -- HOLD_ARM_SECONDS the player lowers it again and won't raise it back up
    -- for HOLD_ARM_COOLDOWN seconds. An open artery is held a little longer.
    if st.hold then
        st.armHoldSince = st.armHoldSince or now
        if now - st.armHoldSince >= CFG.HOLD_ARM_SECONDS * (st.arterial and 1.5 or 1) then
            wantHold = false
            st.armHoldCooldown = now + CFG.HOLD_ARM_COOLDOWN
        end
    else
        st.armHoldSince = nil
    end

    if st.armHoldCooldown and now < st.armHoldCooldown then
        wantHold = false
    end

    if wantHold then
        if not st.hold then
            st.hold = true
            st.holdEase = 0
            local wep = ply:GetActiveWeapon()
            if IsValid(wep) and wep.SetFists then
                local ok, fists = pcall(wep.GetFists, wep)
                if ok and fists then pcall(wep.SetFists, wep, false) end
            end
            ply:SetNWBool("ZC_AA_SideR", st.side == "R")
            ply:SetNWBool("ZC_AA_Hold", true)
        end
        st.holdEase = math.min(1, st.holdEase + dt / CFG.HOLD_EASE)
        SetHoldWound(ply, st, true)
    elseif st.hold then
        st.hold = false
        st.holdEase = 0
        ply:SetNWBool("ZC_AA_Hold", false)
        SetHoldWound(ply, st, false)
        timer.Simple(CFG.HOLD_RELEASE, function()
            if IsValid(ply) and ply.ZC_ArmArtery == st and not st.hold then
                ResetArms(ply)
            end
        end)
    end

    if fallen and not out and not ply.ZC_Neck and not ply.ZC_SelfCut
        and not ply.ZC_LegArtery then
        RagdollTick(ply, st, now, dt)
    else
        st.rag = nil
        st.ragSide = nil
    end
end

local function ArmFromHit(ply, dmgInfo, hitgroup)
    local group = hitgroup or 0
    if group == HITGROUP_LEFTARM then return "L" end
    if group == HITGROUP_RIGHTARM then return "R" end
    local pos = dmgInfo and dmgInfo.GetDamagePosition and dmgInfo:GetDamagePosition()
    if not isvector(pos) then return end
    local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
    local bestSide, bestDist
    for _, side in ipairs({ "L", "R" }) do
        for _, part in ipairs({ "UpperArm", "Forearm", "Hand" }) do
            local bone = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. part)
            if bone and bone >= 0 then
                local bonePos = ent:GetBonePosition(bone)
                if isvector(bonePos) then
                    local dist = bonePos:DistToSqr(pos)
                    if not bestDist or dist < bestDist then
                        bestDist, bestSide = dist, side
                    end
                end
            end
        end
    end
    return bestSide
end

if SERVER then
    local function IsBulletDamage(dmgInfo)
        if not dmgInfo then return false end
        local dtype = dmgInfo:GetDamageType() or 0
        return dmgInfo:IsBulletDamage()
            or bit.band(dtype, DMG_BULLET) ~= 0
            or bit.band(dtype, DMG_BUCKSHOT) ~= 0
            or bit.band(dtype, DMG_AIRBOAT) ~= 0
    end

    hook.Add("HomigradDamage", "ZC_ArmShotTrack", function(ent, dmgInfo, hitgroup)
        if not IsValid(ent) or not dmgInfo then return end
        local ply = ent
        if ent:IsRagdoll() then
            local owner = hg and hg.RagdollOwner and hg.RagdollOwner(ent)
            if IsValid(owner) and owner:IsPlayer() then ply = owner end
        end
        if not ply:IsPlayer() or not ply:Alive() then return end
        if not IsBulletDamage(dmgInfo) then return end
        local side = ArmFromHit(ply, dmgInfo, hitgroup)
        if not side then return end
        local org = ply.organism
        if type(org) ~= "table" then return end
        org["ZC_ArmShot" .. side] = CurTime()
    end)
end

-- deep sharp-melee hits to an arm can open its artery: the trace-based artery
-- hitboxes (0.2-unit lines along the arm bones) are effectively unhittable
-- with a melee swing, so a slashed wrist never opened its artery without this
-- roll (mirrors the leg artery's HomigradDamage path)
local SHARP_CLASS = {
    "knife", "dagger", "blade", "bayonet", "shard", "glass", "spear",
    "sickle", "machete", "axe",
}
local BLUNT_HINTS = {
    "bat", "club", "hammer", "pipe", "crowbar", "wrench", "stick",
    "shovel", "fist", "knuckle", "baton", "nightstick",
    "kick", "foot", "boot", "shoe", "leg", "knee", "stomp", "finger", "toe",
}
local SHARP_HINTS = {
    "sword", "katana", "saber", "sabre", "cleaver", "scythe", "pitchfork",
    "bayonet", "combatknife", "huntingknife",
}

local function Contains(text, part)
    return text and part and string.find(text, part, 1, true) ~= nil
end

local function IsSharpClass(class)
    if not class then return false end
    local text = string.lower(class)
    if Contains(text, "bottle") and
        (Contains(text, "broken") or Contains(text, "glass")) then
        return true
    end
    for _, part in ipairs(SHARP_CLASS) do
        if Contains(text, part) then return true end
    end
    for _, part in ipairs(BLUNT_HINTS) do
        if Contains(text, part) then return false end
    end
    for _, part in ipairs(SHARP_HINTS) do
        if Contains(text, part) then return true end
    end
    return false
end

local function GetWeaponFromDamage(dmgInfo)
    -- Only the actual inflictor may count as the cutting weapon. The old
    -- attacker-active-weapon fallback meant a kick (inflictor = ragdoll) used
    -- whatever blade the kicker happened to be holding, so kicks could open
    -- arteries. Kicks and fists now have no weapon inflictor and never roll.
    local inflictor = dmgInfo:GetInflictor()
    if IsValid(inflictor) and inflictor:IsWeapon() then return inflictor end
end

-- Resolve the wrist from the actual damage position, not the engine hitgroup.
-- Custom playermodels report wrong hitgroups (a left-arm stab came in as
-- RIGHTARM), which opened the opposite wrist. Nearest hand bone cannot flip.
local function ArmFromDamage(ply, dmgInfo, hitgroup)
    local pos = dmgInfo.GetDamagePosition and dmgInfo:GetDamagePosition()
    if not isvector(pos) then return nil end

    local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply

    -- Position only. Custom playermodels report flipped hitgroups, so even a
    -- "matching" hitgroup is not trustworthy here.
    local bestSide, bestDist
    for _, side in ipairs({ "L", "R" }) do
        local bone = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
        local bonePos = bone and ent:GetBonePosition(bone)
        if isvector(bonePos) then
            local d = bonePos:DistToSqr(pos)
            if not bestDist or d < bestDist then
                bestDist, bestSide = d, side
            end
        end
    end

    -- only a hit at a wrist may open a wrist artery (the sever step uses the
    -- same 10-unit gate; keeping both in sync avoids a side that can never open)
    if not bestSide or not bestDist or bestDist > 10 * 10 then return nil end
    -- second return is the squared distance to the wrist bone: the caller uses
    -- it to tell a deliberate stab from a glancing cut
    return bestSide, bestDist
end

local function SeverArm(ply, side, hit)
    local org = ply.organism
    if type(org) ~= "table" then return false end
    local kind = WRIST_KIND[side]
    if not kind then return false end
    if HasArmArtery(org, side) then return true end
    if org[side:lower() .. "armamputated"] then return false end

    local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply

    -- only a hit at the wrist may open the wrist artery; a slash across the
    -- upper arm or mid-forearm must not start the wrist holding/artery state
    local handBone = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
    local wristPos = handBone and ent:GetBonePosition(handBone)
    if not isvector(wristPos) or not isvector(hit and hit.pos) then return false end
    if wristPos:DistToSqr(hit.pos) > 10 * 10 then return false end

    -- wrist arteries live at the distal forearm; place the cut on the forearm
    -- bone closest to the actual hit position
    local candidates = { "Forearm" }
    local boneName = "ValveBiped.Bip01_" .. side .. "_Forearm"
    if isvector(hit and hit.pos) then
        local bestDist
        for _, part in ipairs(candidates) do
            local b = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. part)
            if b and b >= 0 then
                local bpos = ent:GetBonePosition(b)
                if isvector(bpos) then
                    local dist = bpos:DistToSqr(hit.pos)
                    if not bestDist or dist < bestDist then
                        bestDist, boneName = dist, "ValveBiped.Bip01_" .. side .. "_" .. part
                    end
                end
            end
        end
    end
    local bone = ent:LookupBone(boneName)

    -- primary: go through the organ input, which creates the arterial wound
    -- with the proper local position plus the pain and attacker-harm effects
    local list = hg and hg.organism and hg.organism.input_list
    local input = list and list[kind]
    if input and bone then
        local bonePos = ent:GetBonePosition(bone)
        if isvector(bonePos) then
            local dmg = DamageInfo()
            dmg:SetDamage(25)
            dmg:SetDamageType(DMG_SLASH)
            dmg:SetDamageForce(Vector(0, 0, 0))
            dmg:SetDamagePosition(bonePos)
            local attacker = hit and hit.attacker
            if not IsValid(attacker) then attacker = ply end
            dmg:SetAttacker(attacker)
            dmg:SetInflictor(ent)
            local dir = -ent:GetUp() + Vector(0, 0, 0.2)
            pcall(input, org, bone, 5, dmg, boneName, dir, false)
        end
    end

    if HasArmArtery(org, side) then return true end

    -- fallback: create the arterial wound directly, same shape hitArtery makes
    if not bone or bone < 0 then return false end
    local bonePos, boneAng = ent:GetBonePosition(bone)
    if not isvector(bonePos) then return false end

    local lp, la = bonePos, boneAng or Angle(0, 0, 0)
    -- Use the real hit point (the wrist) so the bleeding wound and its blood
    -- spray sit on the wrist instead of at the forearm bone's origin (elbow).
    local point = (isvector(hit and hit.pos) and hit.pos) or bonePos
    local ok, lpos, lang = pcall(WorldToLocal, point, Angle(0, 0, 0), bonePos, boneAng)
    if ok and isvector(lpos) then lp = lpos end
    if ok and lang then la = lang end
    local out = -ent:GetUp() + Vector(0, 0, 0.3)
    out:Normalize()
    local _, dirAng = WorldToLocal(vector_origin, out:Angle(), vector_origin, boneAng)

    org.arterialwounds = org.arterialwounds or {}
    org[kind] = 1
    if hg.PlayArteryCutSound then hg.PlayArteryCutSound(ply, point) end
    table.insert(org.arterialwounds, {
        6, lp, la, boneName, CurTime(), dirAng:Forward() * 100, kind,
    })
    ply:SetNetVar("arterialwounds", org.arterialwounds)
    return true
end

-- glass shards open a wrist through this (homigrad/fake/sv_glass_shards.lua)
if SERVER and hg then hg.SeverWristArtery = SeverArm end

local armMeleeChance = CreateConVar("hg_armartery_melee_chance2", "4",
    FCVAR_ARCHIVE + FCVAR_NOTIFY,
    "Percent chance a sharp melee hit near the wrist opens its artery. A cut right across the wrist has nine times this chance.")

hook.Add("HomigradDamage", "ZC_ArmMeleeArtery", function(ent, dmgInfo, hitgroup)
    if not IsValid(ent) or not dmgInfo then return end
    local ply = ent
    if ent:IsRagdoll() then
        local owner = hg and hg.RagdollOwner and hg.RagdollOwner(ent)
        if IsValid(owner) and owner:IsPlayer() then ply = owner end
    end
    if not ply:IsPlayer() or not ply:Alive() then return end

    local side, wristDistSqr = ArmFromDamage(ply, dmgInfo, hitgroup)
    if not side then return end

    local damageType = dmgInfo:GetDamageType() or 0
    local bullet = dmgInfo:IsBulletDamage() or
        bit.band(damageType, DMG_BULLET) ~= 0 or
        bit.band(damageType, DMG_BUCKSHOT) ~= 0
    if bullet then return end

    local wep = GetWeaponFromDamage(dmgInfo)
    if not IsSharpClass(IsValid(wep) and wep:GetClass() or nil) then return end
    -- the damage the blade came in with: hitting the arm bone first scales
    -- what is left in dmgInfo to almost nothing
    local rawDmg = hg and hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
    if (tonumber(rawDmg) or 0) < 2 then return end

    -- plain values only in the deferred roll: DamageInfo objects are not
    -- guaranteed to survive into the next tick
    local hit = {
        attacker = IsValid(dmgInfo:GetAttacker()) and dmgInfo:GetAttacker() or nil,
        dmg = tonumber(rawDmg) or 0,
        pos = dmgInfo.GetDamagePosition and dmgInfo:GetDamagePosition() or nil,
    }
    timer.Simple(0, function()
        if not IsValid(ply) or not ply:Alive() then return end
        local org = ply.organism
        if type(org) ~= "table" then return end
        if HasArmArtery(org, side) then return end

        -- Hands hang beside the hips and are raised in front of the chest, so
        -- eight units was nearly every body slash: only the wrist itself counts.
        local precise = wristDistSqr and wristDistSqr <= 3.5 * 3.5

        local chance = math.Clamp(armMeleeChance:GetFloat(), 0, 100)
        if precise then chance = math.min(chance * 9, 100) end
        if chance <= 0 or math.Rand(0, 100) > chance then return end

        SeverArm(ply, side, hit)
    end)
end)

local function StartFor(ply, now)
    local org = ply.organism
    if not (IsValid(ply) and ply:Alive() and org) then return end

    local sides = FindArmSides(org)
    if not next(sides) then return end

    local st = {
        sides = sides,
        side = PreferredArm(org, sides) or (sides.R and "R" or "L"),
    }
    ply.ZC_ArmArtery = st
    StartState(ply, st, now)
end

-- victim soundtrack lifecycle, kept independent of the artery state (which can
-- flicker and rebuild): the track plays while a wrist/arm artery is cut open
-- and bleeding, and only stops when the wrist is fixed, the player is
-- unconscious, or they die / the round ends. It never restarts while the
-- artery stays open - the track is kept per player until the artery closes.
local function MusicLifecycle(ply, now)
    local rec = ply.ZC_AAMusic
    local org = ply.organism

    if not IsValid(ply) or not ply:Alive() then
        -- death / round end: gone for good
        ply.ZC_AAMusic = nil
        ply.ZC_AAMusicGone = nil
        if rec and rec.on then SendMusic(ply, false) end
        return
    end

    local unconscious = org and org.otrub == true
    local arterial = false
    if org and not unconscious then
        arterial = HasArmArtery(org, "L") or HasArmArtery(org, "R")
    end
    local bleeding = arterial and (tonumber(org.bleed) or 0) > 0

    if arterial and bleeding then
        if not rec then
            rec = {
                path = (#VICTIM_MUSIC > 0) and VICTIM_MUSIC[math.random(#VICTIM_MUSIC)] or CFG.MUSIC_FALLBACK,
                on = false,
            }
            ply.ZC_AAMusic = rec
        end
        ply.ZC_AAMusicGone = nil
        if not rec.on then
            rec.on = true
            SendMusic(ply, true, rec.path)
        end
        return
    end

    if not rec then return end

    -- unconscious: the track goes away, but the episode keeps its track, so
    -- waking up brings the same one back instead of a new random one
    if unconscious then
        if rec.on then
            rec.on = false
            SendMusic(ply, false)
        end
        return
    end

    -- wrist fixed (no artery left): stop after a short grace, so a one-tick
    -- flicker in the wounds cannot kill and restart the track
    ply.ZC_AAMusicGone = ply.ZC_AAMusicGone or now
    if now - ply.ZC_AAMusicGone >= 2 then
        ply.ZC_AAMusic = nil
        ply.ZC_AAMusicGone = nil
        if rec.on then SendMusic(ply, false) end
    end
end

local scanAcc = 0
timer.Create("ZC_ArmArteryTick", CFG.TICK, 0, function()
    local now = CurTime()
    scanAcc = scanAcc + CFG.TICK

    if scanAcc >= CFG.SCAN_INTERVAL then
        scanAcc = 0
        for _, ply in ipairs(player.GetAll()) do
            if not ply.ZC_ArmArtery then
                StartFor(ply, now)
            end
        end
    end

    for _, ply in ipairs(player.GetAll()) do
        local st = ply.ZC_ArmArtery
        if st then
            UpdatePlayer(ply, st, now, CFG.TICK)
        end
        MusicLifecycle(ply, now)
    end
end)

hook.Add("PlayerSpawn", "ZC_ArmArteryClear", ClearState)
hook.Add("PlayerDeath", "ZC_ArmArteryClear", ClearState)
hook.Add("PostPlayerDeath", "ZC_ArmArteryClear", ClearState)
hook.Add("PlayerSilentDeath", "ZC_ArmArteryClear", ClearState)
hook.Add("Player_Death", "ZC_ArmArteryClear", ClearState)
hook.Add("Player Spawn", "ZC_ArmArteryClear", ClearState)
hook.Add("PlayerDisconnected", "ZC_ArmArteryClear", function(ply)
    if IsValid(ply) then ClearState(ply) end
end)

local function TestWound(ply, side)
    local org = ply.organism
    if not (IsValid(ply) and ply:Alive() and org) then return end
    local kind = WRIST_KIND[side]
    local bone = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
    org[kind] = 1
    org.bleed = math.max(org.bleed or 0, 2)
    org.arterialwounds = org.arterialwounds or {}
    table.insert(org.arterialwounds, {
        6, Vector(0, 0, 0), Angle(0, 0, 0), bone, CurTime(),
        Vector(0, 0, 1), kind,
    })
    ply:SetNetVar("arterialwounds", org.arterialwounds)
end

local function TestWrist(ply)
    local org = ply.organism
    if not (IsValid(ply) and ply:Alive() and org) then return end
    local side = "L"
    local kind = WRIST_KIND[side]
    local bone = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
    org[kind] = 1
    org.bleed = math.max(org.bleed or 0, 2)
    org.arterialwounds = org.arterialwounds or {}
    table.insert(org.arterialwounds, {
        6, Vector(0, 0, 0), Angle(0, 0, 0), bone, CurTime(),
        Vector(0, 0, 1), kind,
    })
    ply:SetNetVar("arterialwounds", org.arterialwounds)
end

local function ResolveTestPly(ply)
    if IsValid(ply) then return ply end
    if IsListenServerHost then
        local ok, host = pcall(IsListenServerHost)
        if ok and IsValid(host) then return host end
    end
    return player.GetAll()[1]
end

local function CanUseTest(ply)
    if not IsValid(ply) then return true end
    if game.SinglePlayer() then return true end
    return (ply.IsSuperAdmin and ply:IsSuperAdmin())
        or (ply.IsAdmin and ply:IsAdmin()) or false
end

local function RunArmTest(ply, args)
    local caller = ply
    ply = ResolveTestPly(ply)
    if not CanUseTest(caller) then
        return
    end
    local a = string.upper((args and args[1]) or "R")
    if a == "WRIST" or a == "W" then
        TestWrist(ply)
        ClearState(ply)
        StartFor(ply, CurTime())
        return
    end
    if a == "L" then
        TestWound(ply, "L")
    elseif a == "BOTH" or a == "B" then
        TestWound(ply, "L")
        TestWound(ply, "R")
    else
        TestWound(ply, "R")
    end
    ClearState(ply)
    StartFor(ply, CurTime())
    if not IsUnarmed(ply) then
        -- the Fractured fists (weapon_hg_coolhands) in fractured; the old
        -- weapon_hands_sh no longer exists in this build
        local hands = ply:GetWeapon("weapon_hg_coolhands") or ply:GetWeapon("weapon_hands_sh")
        if IsValid(hands) then pcall(ply.SelectWeapon, ply, hands:GetClass()) end
    end
end

local function RunArmReset(ply)
    local caller = ply
    ply = ResolveTestPly(ply)
    if not CanUseTest(caller) then
        return
    end
    local org = ply.organism
    if org then
        for i = #(org.arterialwounds or {}), 1, -1 do
            local w = org.arterialwounds[i]
            if w[7] == "larmartery" or w[7] == "rarmartery"
                or w[7] == "lwristartery" or w[7] == "rwristartery" then
                table.remove(org.arterialwounds, i)
            end
        end
        org.larmartery = 0
        org.rarmartery = 0
        org.lwristartery = 0
        org.rwristartery = 0
        if IsValid(ply) then ply:SetNetVar("arterialwounds", org.arterialwounds) end
    end
    ClearState(ply)
end

concommand.Add("armartery_test", function(ply, cmd, args) RunArmTest(ply, args) end)
concommand.Add("armartery_reset", function(ply) RunArmReset(ply) end)

net.Receive("ZC_ArmTest", function(_, ply)
    local which = net.ReadString()
    local arg1 = net.ReadString()
    if which == "test" then
        RunArmTest(ply, { arg1 })
    elseif which == "reset" then
        RunArmReset(ply)
    end
end)

hook.Add("PlayerSay", "ZC_ArmTestChat", function(ply, text)
    if not IsValid(ply) then return end
    local msg = string.lower(text or "")
    if string.sub(msg, 1, 15) == "!armartery_test" then
        local arg = string.Trim(string.sub(text, 16))
        RunArmTest(ply, { arg })
        return ""
    elseif msg == "!armartery_reset" then
        RunArmReset(ply)
        return ""
    end
end)

hook.Add("Org Clear", "ZC_ArmArteryOrgClear", function(org)
    if type(org) ~= "table" or not IsValid(org.owner) then return end
    local ply = org.owner
    if not ply:IsPlayer() and hg and hg.RagdollOwner then
        local owner = hg.RagdollOwner(ply)
        if IsValid(owner) then ply = owner end
    end
    if IsValid(ply) and ply:IsPlayer() then
        ClearState(ply)
        ply.ZC_LastThought = nil
    end
end)

hook.Add("Move", "ZC_ArmWristSpeedFloor", function(ply, mv)
    local st = IsValid(ply) and ply.ZC_ArmArtery
    if not st or not st.sides or not (st.sides.L or st.sides.R) then return end
    if not ply:OnGround() then return end

    local buttons = mv:GetButtons() or 0
    if ply:Crouching() or bit.band(buttons, IN_DUCK) ~= 0 then return end
    local f = (bit.band(buttons, IN_FORWARD) ~= 0 and 1 or 0)
        - (bit.band(buttons, IN_BACK) ~= 0 and 1 or 0)
    local s = (bit.band(buttons, IN_MOVERIGHT) ~= 0 and 1 or 0)
        - (bit.band(buttons, IN_MOVELEFT) ~= 0 and 1 or 0)
    if f == 0 and s == 0 then return end

    local sprint = bit.band(buttons, IN_SPEED) ~= 0
    local base = sprint and (ply:GetRunSpeed() or 400)
        or (ply:GetWalkSpeed() or 200)
    if ply:Crouching() then
        local mult = ply.GetCrouchedWalkSpeed and ply:GetCrouchedWalkSpeed() or 0.5
        base = base * mult
    end

    local floorSpeed = base * 0.85
    local max = mv:GetMaxSpeed() or 0
    if max < floorSpeed then mv:SetMaxSpeed(floorSpeed) end
    local client = mv:GetMaxClientSpeed()
    if client and client > 0 and client < floorSpeed then
        mv:SetMaxClientSpeed(floorSpeed)
    end

    local fv = mv:GetForwardSpeed() or 0
    local sv = mv:GetSideSpeed() or 0
    local cur = math.sqrt(fv * fv + sv * sv)
    if cur > 1 and cur < floorSpeed * 0.85 then
        local scale = floorSpeed / cur
        mv:SetForwardSpeed(fv * scale)
        mv:SetSideSpeed(sv * scale)
    end
end)
