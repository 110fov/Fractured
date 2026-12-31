-- Eyes follow whoever is talking and whatever is going on: people close to you look at the
-- one who speaks, or at the shot, the scream and the fight, as far as eyes can turn. Only
-- the eyes move, the head stays the player's own.
local RANGE = 750 * 750
local LIMIT = math.cos(math.rad(62))
local on = CreateClientConVar("hg_eyes_follow", "1", true, false, "People look at whoever is talking or fighting", 0, 1)

local events = {}                    -- { pos, ent, untilTime, loud }
local state = setmetatable({}, { __mode = "k" })

local function Note(ent, pos, loud, keep)
    if #events > 7 then table.remove(events, 1) end
    events[#events + 1] = { pos = pos, ent = ent, untilTime = CurTime() + keep, loud = loud }
end

hook.Add("EntityEmitSound", "Frac_EyesFollow", function(d)
    if (d.SoundLevel or 0) < 75 or (d.Volume or 1) < 0.35 then return end
    local e = d.Entity
    if not IsValid(e) then return end
    local owner = e:IsPlayer() and e or (e:IsWeapon() and e:GetOwner()) or nil
    if not IsValid(owner) and hg.RagdollOwner then owner = hg.RagdollOwner(e) end
    if not IsValid(owner) then return end
    local last = events[#events]
    if last and last.ent == owner and last.untilTime - CurTime() > 1.8 then return end
    Note(owner, owner:EyePos(), d.SoundLevel, 2.4)
end)

-- sounds the server plays (sv_frac_eyes.lua)
net.Receive("Frac_Eyes", function()
    local ply, loud = net.ReadEntity(), net.ReadBool()
    if IsValid(ply) and ply:IsPlayer() then Note(ply, ply:EyePos(), loud and 100 or 80, 2.4) end
end)

local function EyesAt(ent)
    local mdl = ent:GetModel()
    if ent.hgEyesOf ~= mdl then ent.hgEyesOf, ent.hgEyesAt = mdl, ent:LookupAttachment("eyes") end
    local id = ent.hgEyesAt
    local att = id and id > 0 and ent:GetAttachment(id)
    if att then return att.Pos, att.Ang end
    return ent:EyePos(), ent:EyeAngles()
end

-- (everybody looks for it at the same moment: found once for all of them)
local heads, headsAt = {}, -1
local function HeadOf(ply)
    local now = CurTime()
    if headsAt ~= now then heads, headsAt = {}, now end
    local at = heads[ply]
    if not at then
        local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
        at = EyesAt(body)
        heads[ply] = at
    end
    return at
end

local function Pick(ply, eye, fwd)
    local best, bestScore
    local function Try(pos, score)
        local d = pos - eye
        local len = d:Length()
        if len < 8 or len > 1400 then return end
        if fwd:Dot(d / len) < LIMIT then return end
        score = score - len / 1000
        if not bestScore or score > bestScore then best, bestScore = pos, score end
    end
    for _, p in player.Iterator() do
        if p ~= ply and p:Alive() and p:IsSpeaking() then Try(HeadOf(p), 2) end
    end
    local now = CurTime()
    for i = #events, 1, -1 do
        local ev = events[i]
        if ev.untilTime < now then
            table.remove(events, i)
        elseif ev.ent ~= ply then
            Try(IsValid(ev.ent) and HeadOf(ev.ent) or ev.pos, ev.loud > 95 and 3 or 1.4)
        end
    end
    return best
end

local nextPick, turn = 0, 0
hook.Add("Think", "Frac_EyesFollow", function()
    if not on:GetBool() then return end
    local now, me = CurTime(), LocalPlayer()
    if not IsValid(me) then return end
    local view = hg.eyePos or EyePos()
    local pickNow = now >= nextPick
    if pickNow then nextPick = now + 0.2 end
    local ft = math.min(FrameTime() * 9, 1)

    for _, ply in player.Iterator() do
        local s = state[ply]
        local org = ply.organism
        local ok = ply ~= me and not (hg.Perf and hg.Perf.Unseen and hg.Perf.Unseen(ply)) and ply:Alive() and not ply:IsDormant() and not IsValid(ply.FakeRagdoll)
            and ply:GetPos():DistToSqr(view) < RANGE and not (org and org.otrub)
            and ply:GetNWFloat("hgOD", 0) <= 0.04
        if not ok then
            if s then state[ply] = nil end
        elseif pickNow or (s and s.target) or (s and s.cur) then
            s = s or {}
            state[ply] = s
            local eye, ang = EyesAt(ply)
            local fwd = ang:Forward()
            if pickNow then s.target = Pick(ply, eye, fwd) end
            local want = s.target and (s.target - eye):GetNormalized() or fwd
            if s.cur or s.target then
                s.cur = s.cur or fwd
                s.cur = LerpVector(ft, s.cur, want)
                s.cur:Normalize()
                ply:SetEyeTarget(eye + s.cur * 120)
                if not s.target and s.cur:Dot(fwd) > 0.999 then s.cur = nil end
            end
        end
    end
end)