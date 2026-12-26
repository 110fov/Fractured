$me='body'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\body_tools.ps1"
Claim-File 'lua\autorun\sh_nosebleed.lua'
Swap-Text 'lua\autorun\sh_nosebleed.lua' @(,@("		return ONE_HANDED[ht] == true`n	end`n","		return ONE_HANDED[ht] == true`n	end`n	hg.LeftHandFree = LeftHandFree -- sv_screen_blood.lua: wiping the face`n"))

$sv="lua\autorun\server\sv_screen_blood.lua"
Swap-Text $sv @(,@('function hg.SendBloodScreen(ply, severity)','-- area: nil anywhere, 1 round the mouth (bottom), 2 round the nose (middle)
function hg.SendBloodScreen(ply, severity, area)')
,@('        net.WriteUInt(math.floor(severity * 255 + 0.5), 8)
','        net.WriteUInt(math.floor(severity * 255 + 0.5), 8)
        net.WriteUInt(area or 0, 2)
')
,@('local function Splash(ply, severity)','local function Splash(ply, severity, area)')
,@('	hg.SendBloodScreen(ply, severity)
end

local function OwnerOf','	hg.SendBloodScreen(ply, severity, area)
end

-- where on the face it landed: 1 mouth, 2 nose, nil somewhere else on the head
local function FaceArea(ent, pos)
	if not IsValid(ent) or not pos or pos:IsZero() then return end
	local att = ent:LookupAttachment("eyes")
	local eyes = att and att > 0 and ent:GetAttachment(att)
	if not eyes then return end
	local d = pos - eyes.Pos
	if d:LengthSqr() > 14 * 14 or d:Dot(eyes.Ang:Forward()) < -3 or math.abs(d:Dot(eyes.Ang:Right())) > 4.5 then return end
	local h = d:Dot(eyes.Ang:Up())
	if h < -3 then return 1 elseif h < 0.3 then return 2 end
end

local function OwnerOf')
,@('hook.Add("HomigradDamage", "HG_ScreenBlood_HeadHit", function(victim, dmgInfo, hitgroup)','hook.Add("HomigradDamage", "HG_ScreenBlood_HeadHit", function(victim, dmgInfo, hitgroup, ent)')
,@('	Splash(ply, math.Clamp(0.45 + (dmg - HEAD_HIT_MIN_DAMAGE) / 60, 0.45, 1))','	Splash(ply, math.Clamp(0.45 + (dmg - HEAD_HIT_MIN_DAMAGE) / 60, 0.45, 1), FaceArea(IsValid(ent) and ent or victim, dmgInfo:GetDamagePosition()))')
,@('timer.Simple(1, DisableLegacyScreenBlood)','timer.Simple(1, DisableLegacyScreenBlood)

-- ----------------------------------------------------------------------------
-- A face full of blood is wiped with the left hand. Only the client knows how much
-- is on its screen, so it asks; the server decides if the hand is free, and everybody
-- sees it (hg.FaceWipeHands in cl_screen_blood.lua).
-- ----------------------------------------------------------------------------
util.AddNetworkString("HG_FaceWipe")
local WIPE_COOLDOWN = 7

net.Receive("HG_FaceWipe", function(_, ply)
	local now = CurTime()
	if (ply.hgFaceWipeNext or 0) > now then return end
	ply.hgFaceWipeNext = now + 0.8 -- asked too early: again in a moment
	if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:InVehicle() or (ply.organism and ply.organism.otrub) then return end
	if hg.LeftHandFree and not hg.LeftHandFree(ply) then return end
	if ply.ZC_Neck or ply:GetNWBool("BeingChoked", false) or now - ply:GetNWFloat("hg_nosewipe_at", 0) < 2.4 then return end
	if ply:KeyDown(IN_ATTACK) or ply:KeyDown(IN_ATTACK2) or ply:KeyDown(IN_USE) or ply:GetNWFloat("InLegKick", 0) > now then return end
	local wep = ply:GetActiveWeapon()
	if IsValid(wep) and wep:GetNextPrimaryFire() > now + 0.2 then return end
	ply.hgFaceWipeNext = now + WIPE_COOLDOWN
	ply:SetNWFloat("hg_facewipe_at", now)
end)
hook.Add("PlayerSpawn", "HG_FaceWipe", function(ply)
	ply.hgFaceWipeNext = nil
	if ply:GetNWFloat("hg_facewipe_at", 0) ~= 0 then ply:SetNWFloat("hg_facewipe_at", 0) end
end)'))
Publish-File 'lua\autorun\sh_nosebleed.lua',$sv

$cl="lua\autorun\client\cl_screen_blood.lua"
$wipe=@'
-- ============================================================================
-- Wiping it off. Two things do it: the nose wipe (sh_nosebleed.lua) and, with a lot
-- of blood on the screen, a wipe across the whole face. The hand has a place on the
-- screen; blood it passes over is dragged along, blurs and thins out.
-- ============================================================================
local NOSE_LEN, FACE_LEN = 2.4, 1.9

local function Ease(x)
    x = math.Clamp(x, 0, 1)
    return x * x * (3 - 2 * x)
end

-- how far each stroke across the face has come, 0..1 (first over the brow, then back
-- over the mouth) and how firmly the hand presses
local function FaceStroke(f)
    return Ease((f - 0.16) / 0.24), Ease((f - 0.44) / 0.22), Ease((f - 0.12) / 0.06) * (1 - Ease((f - 0.66) / 0.06))
end

-- place of the hand on the screen (0..1), its reach, and how hard it wipes
local function WipeHand(ply, now)
    local f = (now - ply:GetNWFloat("hg_facewipe_at", 0)) / FACE_LEN
    if f >= 0 and f < 1 then
        local a, b, press = FaceStroke(f)
        if press <= 0 then return end
        return Lerp(b, Lerp(a, 0.95, 0.05), 0.92), Lerp(b, Lerp(a, 0.26, 0.4), 0.76), 0.2, 0.36, press
    end
    f = (now - ply:GetNWFloat("hg_nosewipe_at", 0)) / NOSE_LEN
    if f > 0.18 and f < 0.58 then
        -- the same two passes as hg.NoseHands
        local pass = f < 0.2 and 0 or f < 0.38 and Ease((f - 0.2) / 0.18) or f < 0.45 and 1 - Ease((f - 0.38) / 0.07) or Ease((f - 0.45) / 0.12)
        return Lerp(pass, 0.7, 0.24), 0.68, 0.13, 0.22, 0.85
    end
end

local lastX, lastY, rubbed
local function WipeSplats(now, dt)
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local hx, hy, rx, ry, press = WipeHand(lp, now)
    if not hx then lastX, rubbed = nil, nil return end
    if not rubbed then
        rubbed = true
        lp:EmitSound("fzk/cloth_movement_sneak_0" .. math.random(8) .. ".wav", 55, math.random(92, 104), 0.35)
    end
    local sw, sh = ScrW(), ScrH()
    hx, hy, rx, ry = hx * sw, hy * sh, rx * sw, ry * sh
    local mx, my = lastX and hx - lastX or 0, lastX and hy - lastY or 0
    lastX, lastY = hx, hy
    local speed = math.sqrt(mx * mx + my * my) / math.max(dt, 0.001) / sw
    if speed < 0.05 then return end
    for i = 1, #splats do
        local s = splats[i]
        local ox, oy = (s.x - hx) / rx, (s.y - hy) / ry
        local near = 1 - math.sqrt(ox * ox + oy * oy)
        if near > 0 then
            near = math.min(near * 1.8, 1) * press
            -- the first touch smears more than it takes away
            s.smear = math.min((s.smear or 0) + near * dt * 7, 1)
            s.left = (s.left or 1) * math.exp(-dt * near * (3 + 9 * s.smear))
            s.x, s.y = s.x + mx * near * 0.3, s.y + my * near * 0.3
            s.sx = Lerp(near * 0.3, s.sx or mx, mx)
            s.sy = Lerp(near * 0.3, s.sy or my, my)
        end
    end
end

-- how much of the screen is under blood right now (about 0.02 for one spot)
local function BloodAmount(now)
    local sum, n = 0, 0
    for i = 1, #splats do
        local s = splats[i]
        local t = math.Clamp((now - s.start) / s.duration, 0, 1)
        local a = s.alpha * (1 - math.Clamp((t - 0.12) / 0.88, 0, 1)) ^ 1.5 * (s.left or 1)
        if a > 30 then sum, n = sum + s.w * s.h * a / 255, n + 1 end
    end
    return sum / (ScrW() * ScrH()), n
end

local WIPE_FROM = 0.13
local heavySince
timer.Create("HG_FaceWipeAsk", 0.3, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) or not lp:Alive() or #splats < 6 then heavySince = nil return end
    local now = CurTime()
    local much, n = BloodAmount(now)
    if much < WIPE_FROM or n < 6 then heavySince = nil return end
    heavySince = heavySince or now
    -- it takes a moment to raise a hand
    if now - heavySince < 0.9 or now - lp:GetNWFloat("hg_facewipe_at", 0) < 7 then return end
    heavySince = now
    net.Start("HG_FaceWipe")
    net.SendToServer()
end)

-- The arm, for everybody who can see it. On the shared hands (homigrad/cl_frac_hands.lua),
-- called with the nose wipe from hg.MainTPIKFunction.
function hg.FaceWipeHands(ply, ent, wpn)
    local at = ply:GetNWFloat("hg_facewipe_at", 0)
    if at <= 0 then return end
    local f = (CurTime() - at) / FACE_LEN
    if f < 0 or f >= 1 or ent ~= ply or not ply:Alive() or not IsValid(wpn) then return end
    if ply:GetNWBool("ZC_NeckStagger", false) or IsValid(ply:GetNWEntity("FracLootEnt")) then return end
    local H = hg.FracHands
    if not H or not hg.CanUseLeftHand(ply) then return end
    local fr = H.Frame(ply)
    local eatt = ply:LookupAttachment("eyes")
    local eyes = eatt and eatt > 0 and ply:GetAttachment(eatt)
    if not fr or not eyes then return end
    local E = H.Ease
    local up = fr.up
    local yaw = Angle(0, eyes.Ang.y, 0)
    local fwd, right = yaw:Forward(), yaw:Right()

    local a, b, press = FaceStroke(f)
    -- over the brow from right to left, back lower down over the nose and mouth
    local side = Lerp(b, Lerp(a, 5.2, -4.6), 4.2)
    local high = Lerp(b, Lerp(a, 0.9, -0.4), -4.6)
    local round = 1 - math.min(math.abs(side) / 5.2, 1) ^ 2 -- round the curve of the face
    local face = eyes.Pos + up * high + right * side + fwd * (1.4 + 1.9 * round + 1.2 * (1 - press))
    -- then it is flicked off, down and away
    local off = E((f - 0.68) / 0.16)
    local away = fr.mid - fr.right * 11 + fr.fwd * (8 - 3 * E((f - 0.8) / 0.12)) - up * 15
    local palm = LerpVector(off, face, away)
    local fingers = LerpVector(off, right * 0.85 + up * Lerp(b, 0.5, 0.15), -up * 0.7 + fr.fwd * 0.6)
    local normal = LerpVector(off, -fwd - up * 0.15, fr.right)
    local ang = H.PalmAngle(fingers, normal)
    local w = E(f / 0.14) * (1 - E((f - 0.86) / 0.14))

    ply.lerp_lh = 1
    H.ElbowOut(ply, fr, "L", 13, 9, 0)
    H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 21), ang, w)
    H.Fingers(ply, "L", { Lerp(off, -8, -22), Lerp(off, -12, -26), Lerp(off, -6, -14), w = w, amp = 0.05, rate = 9 })
end

timer.Simple(0, function()
    if hg.FaceWipeWrapped or not hg.NoseHands then return end
    hg.FaceWipeWrapped = true
    local nose = hg.NoseHands
    function hg.NoseHands(ply, ent, wpn)
        nose(ply, ent, wpn)
        hg.FaceWipeHands(ply, ent, wpn)
    end
end)

-- the nose starts to run, the mouth starts to bleed: it shows where it comes from
local noseEnd, mouth = 0, 0
timer.Create("HG_ScreenBloodFace", 0.15, 0, function()
    local lp = LocalPlayer()
    if not IsValid(lp) then return end
    local n, m = lp:GetNWFloat("hg_nosebleed_end", 0), lp:GetNWInt("hg_mouthblood", 0)
    if lp:Alive() then
        if n > noseEnd + 0.5 then hg.ScreenBlood(0.12 + 0.14 * lp:GetNWInt("hg_nosebleed_sev", 1), 2) end
        if m > mouth then hg.ScreenBlood(math.Clamp(0.3 + 0.08 * (m - mouth), 0.3, 0.9), 1) end
    end
    noseEnd, mouth = n, m
end)

local function DrawSplat(s, x, y, grow, alpha)
    surface.SetDrawColor(255, 245, 240, alpha)
    surface.DrawTexturedRectRotated(x, y, s.w * grow, s.h * grow, s.rot)
end

hook.Add("HUDPaint", "HG_ScreenBlood", function()
    if not splats[1] then return end
    local now = CurTime()
    WipeSplats(now, math.min(FrameTime(), 0.05))
'@
$drawOld=@'
hook.Add("HUDPaint", "HG_ScreenBlood", function()
    local now = CurTime()
'@
$bodyOld=@'
            local alpha = s.alpha * (1 - fade) ^ 1.5
            if alpha > 0.5 then
                surface.SetMaterial(s.mat)
                surface.SetDrawColor(255, 245, 240, alpha)
                surface.DrawTexturedRectRotated(s.x, s.y, s.w, s.h, s.rot)
            end
'@
$bodyNew=@'
            local alpha = s.alpha * (1 - fade) ^ 1.5 * (s.left or 1)
            local smear = s.smear
            if alpha > 0.5 then
                surface.SetMaterial(s.mat)
                if smear and smear > 0.02 then
                    -- rubbed out of shape: faint copies trailing along the way the hand went
                    local len = math.sqrt(s.sx * s.sx + s.sy * s.sy)
                    local d = len > 0.01 and s.w * 0.75 * smear / len or 0
                    DrawSplat(s, s.x, s.y, 1 + 0.12 * smear, alpha * (1 - 0.62 * smear))
                    for k = -2, 3 do
                        if k ~= 0 then DrawSplat(s, s.x - s.sx * d * k * 0.38, s.y - s.sy * d * k * 0.38, 1 + 0.1 * math.abs(k) * smear, alpha * smear * 0.24) end
                    end
                else
                    DrawSplat(s, s.x, s.y, 1, alpha)
                end
            elseif smear then
                s.duration = 0.01 -- wiped off
            end
'@
Swap-Text $cl @(,@('function hg.ScreenBlood(severity)','-- area: nil or 0 anywhere, 1 round the mouth (bottom), 2 round the nose (middle)
local function InArea(area, sw, sh)
    local spread = (math.random() + math.random() + math.random()) / 1.5 - 1 -- mostly near the middle
    if area == 1 then return sw * (0.5 + spread * 0.3), sh * (1.0 - 0.24 * math.random() ^ 1.4) end
    return sw * (0.5 + spread * 0.13), sh * math.Rand(0.52, 0.76)
end

function hg.ScreenBlood(severity, area)
    if area == 0 then area = nil end')
,@('        local x, y
        if math.random() < 0.70 then','        local x, y
        if area then
            x, y = InArea(area, sw, sh)
            if area == 2 then size = size * 0.75 end
        elseif math.random() < 0.70 then')
,@('        local y = math.Rand(0.02 * sh, 0.98 * sh)
        MakeSplat(','        local y = math.Rand(0.02 * sh, 0.98 * sh)
        if area then x, y = InArea(area, sw, sh) end
        MakeSplat(')
,@('        hg.ScreenBlood(severity)
    end)','        hg.ScreenBlood(severity, net.ReadUInt(2))
    end)')
,@($drawOld,$wipe)
,@($bodyOld,$bodyNew)
,@('concommand.Add("screendamage_test", function(_, _, args)
    hg.ScreenBlood(tonumber(args and args[1]) or 0.7)','-- screendamage_test [0..1] [mouth|nose]
concommand.Add("screendamage_test", function(_, _, args)
    hg.ScreenBlood(tonumber(args and args[1]) or 0.7, args[2] == "mouth" and 1 or args[2] == "nose" and 2 or nil)')
)
Publish-File $cl
Note "4 screen blood areas, smear + face wipe (cl/sv_screen_blood.lua, one export line in sh_nosebleed.lua): published, live test pending"
sls -Path "$g\lua\homigrad\cl_tpik.lua" -Pattern 'NoseHands' | %{ "$($_.LineNumber): $($_.Line)" }
Enter-Game 5
