-- One shared table: cl_input.lua (explode / impact clouds) and cl_main.lua use
-- the global bloodparticles2, this renderer used hg.bloodparticles2. They were
-- two different tables, so no blood cloud / mist was ever drawn.
hg.bloodparticles2 = hg.bloodparticles2 or bloodparticles2 or {}
bloodparticles2 = hg.bloodparticles2
bloodparticles_hook = bloodparticles_hook or {}

local tr = {
    output = {},
    mask = MASK_SOLID_BRUSHONLY,
	--filter = function(ent) return not ent:IsPlayer() and not ent:IsRagdoll() end
}

local vecZero = Vector(0,0,0)
local LerpVector = LerpVector

local util_TraceLine = util.TraceLine
local render_SetMaterial = render.SetMaterial
local render_DrawSprite = render.DrawSprite

local color = Color(90,0,0,122)

bloodparticles_hook[3] = function(anim_pos)
    local time = CurTime()

    local currentMaterial
    for i = 1, #hg.bloodparticles2 do
        local part = hg.bloodparticles2[i]
        if not part then continue end
        local animpos = math.max((part[7] - time) / part[8], 0)
        color.a = part.water and (200 * animpos) or (122 * animpos)
        local sizeing = part.water and math.max((1 - animpos), 0.1) or 1
        if currentMaterial ~= part[4] then
            currentMaterial = part[4]
            render_SetMaterial(currentMaterial)
        end
        local pos = part[2] == part[1] and part[2] or LerpVector(anim_pos,part[2],part[1])
        render_DrawSprite(pos,part[5] * sizeing, part[6] * sizeing, color)
    end
end

local waterOffset = Vector(0, 0, 7)

local radius = 20000
local radiusSqr = radius * radius

hook.Add("InitPostEntity", "sizeget2", function()
	radius = hg.GetWorldSize()
    radiusSqr = radius * radius
end)

local traceEnd, waterPoint = Vector(), Vector()
bloodparticles_hook[4] = function(mul)
    local parts = hg.bloodparticles2
    local n = #parts
    if n == 0 then return end
    local time = CurTime()
    local firstRemoved
    -- Keep the original trace order. Compact expired or colliding puffs in
    -- one pass so an entire cloud can disappear without shifting every tail.
    for i = n, 1, -1 do
        local part = parts[i]
        if part and part[7] > time then
            local pos, posSet = part[1], part[2]
            traceEnd:Set(part[3])
            traceEnd:Mul(mul)
            traceEnd:Add(posSet)
            tr.start, tr.endpos = posSet, traceEnd
            local result = util_TraceLine(tr)
            local hitPos = result.HitPos
            if not result.Hit and hitPos:LengthSqr() <= radiusSqr then
                pos:Set(posSet)
                posSet:Set(hitPos)
                part[3] = LerpVector(0.5 * mul, part[3], vecZero)
                waterPoint:Set(pos)
                waterPoint:Add(waterOffset)
                if bit.band(util.PointContents(waterPoint), CONTENTS_WATER) ~= CONTENTS_WATER then
                    part[3][3] = -1 -- the mist hangs and sinks slowly
                end
                continue
            end
        end
        parts[i] = nil
        firstRemoved = i
    end
    if not firstRemoved then return end
    local dst = firstRemoved
    for i = firstRemoved + 1, n do
        if parts[i] then
            parts[dst] = parts[i]
            dst = dst + 1
        end
    end
    for i = dst, n do parts[i] = nil end
end
