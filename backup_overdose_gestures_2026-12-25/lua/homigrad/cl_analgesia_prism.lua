-- Prism screen effects driven by Z-City's replicated analgesia.
-- Overdose (analgesia above 1.5, where breathing starts failing in sv_lungs):
-- world textures drift and melt, faces around you twist. Scales up to 4.
-- Fractured: added from the user's overdose.zip (only this file; the other
-- files in that zip were older copies of files changed since). Small fixes:
-- shader match also accepts *_DX9 names, rejected textures are remembered,
-- strength slider in Settings -> Gameplay.
local sin,cos,pi = math.sin,math.cos,math.pi
local time,level = 0,0
local strength = CreateClientConVar("hg_overdose_fx","1",true,false,"Analgesia overdose visual intensity",0,1)

local function RegisterSetting()
    if not (hg and hg.settings and hg.settings.Add) then return false end
    hg.settings:Add({ category = "Gameplay", convar = "hg_overdose_fx", title = "Overdose visuals",
        desc = "How strongly the world melts and faces twist while overdosing on painkillers. 0 turns it off.",
        type = "float", min = 0, max = 1, decimals = 2 })
    return true
end
if not RegisterSetting() then
    hook.Add("InitPostEntity", "hg_prism_setting", function() RegisterSetting() end)
    timer.Simple(2, RegisterSetting)
end

local function pulse()
    return (0.5+0.5*sin(time*3.4+0.75*sin(time*1.17)))^2
end

local function ramp(v,low,high)
    local f = math.Clamp((v-low)/(high-low),0,1)
    return f*f*(3-2*f)
end

-- Retire the earlier client hooks when refreshing Lua in an active session.
local old = hook.GetTable()
for _,id in ipairs({"hg_prism_silence","hg_prism_restore"}) do
    local cleanup = old.OnReloaded and old.OnReloaded[id]
    if cleanup then cleanup() end
end
hook.Remove("Post Pre Post Processing","hg_analgesia_prism")
hook.Remove("PostDrawTranslucentRenderables","hg_prism_haze")
hook.Remove("HG_PlayerFootstep_Notify","hg_prism_surface")
hook.Remove("Think","hg_prism_psychology")
hook.Remove("OnReloaded","hg_prism_silence")
hook.Remove("ShutDown","hg_prism_silence")

-- Resample diffuse textures in their own repeating UV space before the world draws.
-- A fixed pool bounds GPU memory even on maps with thousands of materials.
local base = "$basetexture"
local targets = {}
local source = CreateMaterial("hg_prism_melt_source","UnlitGeneric",{
    ["$basetexture"]="color/white", ["$ignorez"]="1", ["$nocull"]="1"
})
local cols,rows = 32,6
local points,face = {},{}
for i=1,(cols+1)*(rows+1) do points[i]={} end

-- Each material turns independently. Sample randomness only at turn boundaries.
local function direction(p)
    if not p.angle then
        p.angle = math.random()*2*pi
        p.turn = 0
        p.untilTime = time
    end
    if time >= p.untilTime then
        p.angle = (p.angle+p.turn)%(2*pi)
        p.turn = (math.random()*2-1)*pi
        p.startTime = time
        p.untilTime = time+1.5+math.random()*1.5
    end
    local angle = p.angle+p.turn*ramp(time,p.startTime,p.untilTime)
    return cos(angle),sin(angle)
end

-- Slide the entire pattern independently of the local melting strands.
local function drift(phase,weight)
    local radius = weight*(0.055+0.095*ramp(level,1,2.5))
    local angle = time*1.15+phase+0.32*sin(time*0.83+phase)
    return radius*cos(angle),radius*0.8*sin(angle)
end

local function melt(texture,slot,phase,weight,dx,dy)
    local rt = targets[slot]
    if not rt then
        rt = GetRenderTargetEx("hg_prism_melt_hd_"..slot,1024,1024,RT_SIZE_NO_CHANGE,
            MATERIAL_RT_DEPTH_NONE,0,0,IMAGE_FORMAT_RGBA8888)
        targets[slot] = rt
    end
    source:SetTexture(base,texture)
    render.PushRenderTarget(rt)
    cam.Start2D()
    surface.SetMaterial(source)
    surface.SetDrawColor(255,255,255,255)
    -- Boost only the UV motion above 2.5 analgesia, peaking at 4.
    local high = ramp(level,1,2.5)
    local t = time*1.35+phase
    -- Use periodic strands perpendicular to each motion axis to keep tile seams aligned.
    local function pullAt(a)
        local strand = (0.5+0.5*sin(3*a+sin(2*a+t)+0.4*sin(5*a-t)))^2
        return weight*(1+high*(1.65+0.55*pulse()))*(0.035+0.115*strand)*(0.55-0.45*cos(t+sin(a)))
    end
    local horizontal = {}
    for j=0,rows do horizontal[j] = dx*pullAt(2*pi*j/rows) end
    for i=0,cols do
        local u = i/cols
        local a = 2*pi*u
        local pull = dy*pullAt(a)
        for j=0,rows do
            local v = j/rows
            local k = i*(rows+1)+j+1
            local p = points[k]
            p.x,p.y = 1024*u,1024*v
            p.u = u-horizontal[j]*(0.72+0.28*cos(a-t))+weight*((0.012+0.018*high)*sin(2*pi*v+t+sin(a))+0.045*high*sin(0.73*t))
            p.v = v-pull*(0.72+0.28*cos(2*pi*v-t))
            if i>0 and j>0 then
                face[1],face[2],face[3],face[4]=points[k-rows-2],points[k-1],p,points[k-rows-1]
                surface.DrawPoly(face)
            end
        end
    end
    cam.End2D()
    render.PopRenderTarget()
    return rt
end

local moving, originals, slots, matrices = {}, {}, {}, {}
local transform = "$basetexturetransform"
local faceAmount = 0
local faces = setmetatable({}, {__mode="k"})

local posed = {}
-- Some corpses and client ragdolls never go through hg.renderOverride.
local function restoreFaces()
    for ent,f in pairs(posed) do
        if IsValid(ent) and ent:GetModel()==f.model then
            ent:SetFlexScale(f.originalScale)
            for id,c in pairs(f.controls) do ent:SetFlexWeight(id,c.original) end
        end
        posed[ent] = nil
    end
end
-- Independent eased transitions keep expressions asymmetric without frame noise.
local function randomPose(c,scale)
    if not c.duration or time-c.start >= c.duration then
        c.from,c.start = c.to,time
        c.duration = scale and (0.45+math.random()*0.8) or (0.2+math.random()*0.72)
        if scale then
            c.to = math.min(4,2.5+math.random()*1.8)
        else
            c.to = math.random()<0.4 and 0 or math.random()^0.55
        end
    end
    return c.from+(c.to-c.from)*ramp(time-c.start,0,c.duration)
end

local function poseFace(ent)
    local count = ent:GetFlexNum()
    if count <= 0 then return end
    local f = faces[ent]
    if not f or f.model ~= ent:GetModel() then
        f = {model=ent:GetModel(),controls={},scale={to=1},phase=math.random()*2*pi}
        faces[ent] = f
        for id=0,count-1 do
            local name = (ent:GetFlexName(id) or ""):lower()
            for _,key in ipairs({"brow","smile","frown","sneer","squint","cheek","pucker","grin","mouth","lip","jaw","wrinkl","nose","chin","dimpl","stretch","funnel","raiser","depressor","tighten","half_closed","left_part","right_part"}) do
                if name:find(key,1,true) then
                    local side = (name:find("left",1,true) or name:match("_l$")) and -1
                        or (name:find("right",1,true) or name:match("_r$")) and 1 or 0
                    f.controls[id] = {to=ent:GetFlexWeight(id),side=side}
                    break
                end
            end
        end
    end
    if not next(f.controls) then return end
    local high = ramp(level,0.9,2.5)
    local blend = faceAmount*(0.5+0.4*high)
    posed[ent] = f
    local savedScale = ent:GetFlexScale()
    f.originalScale = savedScale
    local factor = randomPose(f.scale,true)
    -- Level is analgesia above 1.5. Reach 4x the original scale at 4 analgesia.
    local intensity = strength:GetFloat()*ramp(level,0,2.5)
    ent:SetFlexScale(savedScale*(1+(factor-1)*intensity))
    for id,c in pairs(f.controls) do
        local normal = ent:GetFlexWeight(id)
        c.original = normal
        local bias = c.side*sin(time*1.8+f.phase)*high
        local target = math.Clamp(randomPose(c,false)+bias*0.58,0,1)
        ent:SetFlexWeight(id,normal+(target-normal)*blend)
    end
end

-- Pose once per frame, including the local model and unowned ragdolls.
local function poseBodies()
    for _,ent in ents.Iterator() do
        if IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll() or ent:GetClass()=="prop_ragdoll"
            or ent:GetClass()=="class C_ClientRagdoll") then
            poseFace(ent)
        end
    end
end

local function restoreTextures()
    restoreFaces()

    for material, matrix in pairs(matrices) do
        material:SetMatrix(transform,matrix)
        matrices[material] = nil
    end
    for material, original in pairs(originals) do
        material:SetTexture(base,original)
        originals[material] = nil
    end
end
hook.Add("PostRender","hg_prism_restore",restoreTextures)
hook.Add("OnReloaded","hg_prism_restore",restoreTextures)
hook.Add("ShutDown","hg_prism_restore",restoreTextures)

local scan, nextScan = 0, 0
local rejected = {} -- texture names that can't be melted, so they aren't looked up again
hook.Add("PreRender","hg_prism_scroll",function()
    restoreTextures()
    local ply = LocalPlayer()
    local org = IsValid(ply) and ply:Alive() and ply.organism
    local scale = strength:GetFloat()
    local dt = FrameTime()
    if scale<=0 or not istable(org) or org.otrub or not isnumber(org.analgesia) then
        level = 0
    else
        level = math.Approach(level,math.Clamp(org.analgesia-1.5,0,2.5),dt*1.25)
    end
    if level<=0 then
        faceAmount = 0
        if next(moving) then moving,slots = {},{} end
        nextScan = 0
        return
    end
    time = time+dt*0.6
    local amount = scale*ramp(level,0,1.8)
    faceAmount = amount
    poseBodies()
    -- Sample the center, floor and peripheral surfaces without scanning the map.
    if time >= nextScan then
        nextScan = time + 0.045
        local eye, view = ply:EyePos(), ply:EyeAngles()
        for i=1,3 do
            local a = scan*2.4
            local radius = (scan%5)*0.27
            local dir = view:Forward() + view:Right()*(radius*cos(a)) + view:Up()*(radius*sin(a))
            scan = scan+1
            local tr = util.TraceLine({start=eye,endpos=eye+dir*1500,mask=MASK_SOLID_BRUSHONLY})
            local name = tr.HitTexture
            if tr.HitWorld and not tr.HitSky and name and name ~= "" and name:sub(1,1) ~= "*" then
                local entry = moving[name]
                if not entry and not rejected[name] then
                    local material = Material(name)
                    local shader = not material:IsError() and (material:GetShader() or ""):lower() or ""
                    if shader:find("lightmappedgeneric",1,true)
                        and bit.band(material:GetInt("$flags") or 0,0x200100)==0 and material:GetTexture(base) then
                        entry = {mat=material, born=time, phase=a}
                        moving[name] = entry
                    else
                        rejected[name] = true
                    end
                end
                if entry then entry.seen = time end
            end
        end
    end

    -- Keep drift for the entire episode. Only the extra melt uses a limited slot.
    for slot=1,6 do
        local p = slots[slot]
        if p and time-p.seen > 4 then
            p.slot = nil
            slots[slot] = nil
        end
        if not slots[slot] then
            local best
            for _,candidate in pairs(moving) do
                if not candidate.slot and time-candidate.seen < 1 and
                    (not best or candidate.seen > best.seen) then best = candidate end
            end
            if best then
                best.slot, best.blend = slot,0
                slots[slot] = best
            end
        end
    end

    for _,p in pairs(moving) do
        local weight = amount*ramp(time-p.born,0,0.4)
        local mat = p.mat
        if weight > 0.001 and not matrices[mat] and not originals[mat] then
            local matrix = mat:GetMatrix(transform)
            if matrix then
                local x,y = drift(p.phase,weight)
                local offset = Matrix()
                offset:SetTranslation(Vector(-x,-y,0))
                matrices[mat] = matrix
                mat:SetMatrix(transform,offset*matrix)
            end
            if p.slot then
                local target = time-p.seen < 3 and 1 or 0
                p.blend = math.Approach(p.blend,target,FrameTime()*1.5)
                local original = mat:GetTexture(base)
                if original and p.blend > 0 then
                    local result = melt(original,p.slot,p.phase,weight*p.blend,direction(p))
                    originals[mat] = original
                    mat:SetTexture(base,result)
                end
            end
        end
    end
end)
