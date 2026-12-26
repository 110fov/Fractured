if SERVER then
    hg = hg or {}
    hg.organism = hg.organism or {}
    hg.organism.module = hg.organism.module or {}

    hg.organism.module.teeth = {}
    local module = hg.organism.module.teeth

    -- init: create 32 teeth, track broken count and pain timer
    module[1] = function(org)
        org.teeth_state = {}
        for i = 1, 32 do
            org.teeth_state[i] = 0 -- 0 intact, 1 broken
        end
        org.teeth_broken = 0
        org.nextTeethPain = nil
        org.nextTeethThought = nil
        org.nextTeethAmbient = nil
    end

    ---------------------------------------------------------------------------
    -- Broken-teeth thoughts: one right after teeth come out (by how many, and
    -- how many are gone in total) and an occasional one while they're missing.
    ---------------------------------------------------------------------------
    local THOUGHT_GAP = 8          -- min seconds between two "just lost" thoughts
    local AMBIENT_MIN, AMBIENT_MAX = 70, 140

    local lostOne = {
        "I think I just lost a tooth...",
        "Something hard in my mouth... that's a tooth.",
        "Spat out a tooth. Great.",
    }
    local lostSome = {
        "My teeth... a few of them are gone.",
        "I can feel the gaps where my teeth were.",
        "Teeth. On the floor. Mine.",
    }
    local lostMany = {
        "Half my teeth are gone...",
        "My mouth is full of blood and broken teeth...",
        "I can't feel my front teeth anymore.",
    }
    local ambientFew = {
        "My tongue keeps finding the gap.",
        "That missing tooth throbs.",
    }
    local ambientMany = {
        "Every breath whistles through the gaps.",
        "My gums won't stop aching.",
        "I'm going to be eating soup for a while.",
    }

    local function CanThink(org)
        local ply = org and org.owner
        return IsValid(ply) and ply:IsPlayer() and ply:Alive() and org.alive and not org.otrub and ply.Notify
    end

    local function Pick(t) return t[math.random(#t)] end

    local function LostThought(org, n)
        local now = CurTime()
        if (org.nextTeethThought or 0) > now then return end
        org.nextTeethThought = now + THOUGHT_GAP
        -- push the ambient ones back so they don't stack on top
        org.nextTeethAmbient = now + math.Rand(AMBIENT_MIN, AMBIENT_MAX)
        local total = org.teeth_broken or n
        local list = (total >= 12 or n >= 4) and lostMany or (n >= 2 and lostSome or lostOne)
        local msg = Pick(list)
        timer.Simple(math.Rand(0.9, 1.6), function()
            if CanThink(org) then org.owner:Notify(msg, 5, "teeth_lost", 0) end
        end)
    end

    -- tick: periodic pain based on broken teeth
    module[2] = function(owner, org, timeValue)
        -- no teeth pain when dead
        if not org.alive or (owner:IsPlayer() and not owner:Alive()) then
            org.nextTeethPain = nil
            return
        end

        local broken = org.teeth_broken or 0
        -- stop pulses after heal
        if broken <= 0 then
            org.nextTeethPain = nil
            org.nextTeethAmbient = nil
            return
        end

        if CanThink(org) then
            local now = CurTime()
            if not org.nextTeethAmbient then
                org.nextTeethAmbient = now + math.Rand(AMBIENT_MIN, AMBIENT_MAX)
            elseif org.nextTeethAmbient <= now then
                org.nextTeethAmbient = now + math.Rand(AMBIENT_MIN, AMBIENT_MAX)
                org.owner:Notify(Pick(broken >= 6 and ambientMany or ambientFew), 4, "teeth_ambient", 0)
            end
        end

        if not org.nextTeethPain or org.nextTeethPain <= CurTime() then
            -- random 2-5s pulse
            org.nextTeethPain = CurTime() + math.Rand(2, 5)
            org.painadd = org.painadd + math.min(0.6 * broken, 6)
        end
    end

    ---------------------------------------------------------------------------
    -- Knocked-out teeth: props that fly out of the mouth and despawn once they
    -- have lain still for 15 seconds (fading out). A hard cap keeps a
    -- brawl-heavy round from piling up props.
    ---------------------------------------------------------------------------
    if SERVER then util.AddNetworkString("hg_teeth_bloodcloud") end
    local TOOTH_MODEL = "models/phobias/general/teeth.mdl"
    local IDLE_DESPAWN = 15
    local MAX_TEETH_PROPS = 60
    local teethProps = {} -- { { ent = e, still = time or nil }, ... }

    local function RemoveTooth(rec)
        local e = rec.ent
        if not IsValid(e) then return end
        e:SetRenderMode(RENDERMODE_TRANSCOLOR)
        e:SetRenderFX(kRenderFxFadeSlow)
        SafeRemoveEntityDelayed(e, 1.5)
    end

    timer.Create("HG_TeethDespawn", 1, 0, function()
        if #teethProps == 0 then return end
        local now = CurTime()
        for i = #teethProps, 1, -1 do
            local rec = teethProps[i]
            local e = rec.ent
            if not IsValid(e) then
                table.remove(teethProps, i)
            else
                local phys = e:GetPhysicsObject()
                local moving = IsValid(phys) and phys:IsMotionEnabled() and phys:GetVelocity():LengthSqr() > 16
                if moving or e:IsPlayerHolding() then
                    rec.still = nil
                else
                    rec.still = rec.still or now
                    if now - rec.still >= IDLE_DESPAWN then
                        RemoveTooth(rec)
                        table.remove(teethProps, i)
                    end
                end
            end
        end
    end)

    -- the body the player's face is on right now
    local function FaceBody(owner)
        if not IsValid(owner) then return nil end
        if not owner:IsPlayer() then return owner end
        local ent = owner:GetNWEntity("RagdollDeath")
        if not IsValid(ent) then ent = owner:GetNWEntity("FakeRagdoll") end
        if not IsValid(ent) and IsValid(owner.FakeRagdoll) then ent = owner.FakeRagdoll end
        if not IsValid(ent) then ent = owner end
        return ent
    end

    -- mouth position + the direction the face looks
    function hg.organism.MouthPos(body)
        if not IsValid(body) then return nil end
        local att = body:LookupAttachment("mouth")
        if att and att > 0 then
            local a = body:GetAttachment(att)
            if a then return a.Pos, a.Ang:Forward() end
        end
        local eyes = body:LookupAttachment("eyes")
        local head = body:LookupBone("ValveBiped.Bip01_Head1")
        if eyes and eyes > 0 then
            local a = body:GetAttachment(eyes)
            if a then return a.Pos - a.Ang:Up() * 4.5, a.Ang:Forward() end
        end
        if head then
            local pos, ang = body:GetBonePosition(head)
            if pos then return pos + ang:Forward() * 4 + ang:Up() * -2, ang:Right() end
        end
    end

    -- a very small blood cloud at the mouth that follows the face for a moment
    -- (drawn client-side: autorun/client/cl_teeth_bloodcloud.lua). The owner is
    -- sent, not the body, so it follows into / out of a ragdoll.
    local function MouthMist(owner, pos, n)
        if not IsValid(owner) then return end
        net.Start("hg_teeth_bloodcloud")
        net.WriteEntity(owner)
        net.WriteUInt(math.Clamp(n, 1, 15), 4)
        net.SendPVS(pos)
    end

    local function SpawnTooth(pos, ang, vel)
        if #teethProps >= MAX_TEETH_PROPS then
            RemoveTooth(teethProps[1])
            table.remove(teethProps, 1)
        end
        local ok, e = pcall(function()
            local ent = ents.Create("prop_physics")
            if not IsValid(ent) then return nil end
            ent:SetModel(TOOTH_MODEL)
            ent.HGIsTooth = true -- blocks pickup / use (hooks at the end of this file)
            ent:SetPos(pos)
            ent:SetAngles(ang)
            ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
            ent:Spawn()
            ent:Activate()
            return ent
        end)
        if not ok or not IsValid(e) then return nil end
        local phys = e:GetPhysicsObject()
        if IsValid(phys) then
            phys:Wake()
            phys:SetVelocity(vel)
            phys:AddAngleVelocity(VectorRand() * 600)
        end
        teethProps[#teethProps + 1] = { ent = e }
        return e
    end

    -- Knock up to `count` teeth out of org's mouth. opts.dir: main throw
    -- direction (default: out of the face), opts.speed. Returns how many came out.
    function hg.organism.KnockTeeth(org, count, opts)
        if not org or (count or 0) <= 0 then return 0 end
        opts = opts or {}
        org.teeth_state = org.teeth_state or {}

        local intact = {}
        for i = 1, 32 do
            if (org.teeth_state[i] or 0) < 1 then intact[#intact + 1] = i end
        end
        local n = math.min(count, #intact)
        if n <= 0 then return 0 end
        for _ = 1, n do
            local k = math.random(#intact)
            org.teeth_state[intact[k]] = 1
            table.remove(intact, k)
        end
        org.teeth_broken = (org.teeth_broken or 0) + n
        LostThought(org, n)

        local owner = org.owner
        local body = FaceBody(owner)
        if not IsValid(body) then return n end
        local pos, face = hg.organism.MouthPos(body)
        if not pos then return n end

        -- out of the mouth, forwards. Only a mouth pressed to the floor sends them
        -- the way of the blow instead.
        local hitDir = isvector(opts.dir) and opts.dir or nil
        local dir = face or hitDir or vector_up
        if face and hitDir and face.z < -0.6 then dir = hitDir end
        local speed = (opts.speed or 90) * 1.7
        local carry = (owner.GetVelocity and owner or body):GetVelocity() * 0.6
        for _ = 1, n do
            local v = (dir * math.Rand(0.7, 1.35) + VectorRand() * 0.2 + Vector(0, 0, 0.22)) * speed + carry
            SpawnTooth(pos + dir * 2.5 + VectorRand() * 0.8, AngleRand(), v)
        end
        -- blood round the mouth until they respawn (cl_teeth_bloodcloud.lua)
        if IsValid(owner) then
            owner:SetNWInt("hg_mouthblood", math.min(owner:GetNWInt("hg_mouthblood", 0) + n, 32))
        end
        body:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 75, n > 2 and 170 or 200, 1, CHAN_AUTO)

        MouthMist(owner, pos, n)

        -- the mouth bleeds, more with more teeth gone (coagulates via the blood module)
        if org.alive and IsValid(owner) and (not owner:IsPlayer() or owner:Alive()) and hg.organism.AddWoundManual then
            local bone = body:LookupBone("ValveBiped.Bip01_Head1") or 0
            hg.organism.AddWoundManual(owner, math.min(0.02 * n, 0.14), Vector(0, 0, 0), Angle(0, 0, 0), bone, CurTime())
        end
        org.painadd = (org.painadd or 0) + 3 * n
        return n
    end

    hook.Add("Player Spawn", "hg_mouthblood", function(ply)
        if IsValid(ply) and ply:GetNWInt("hg_mouthblood", 0) ~= 0 then ply:SetNWInt("hg_mouthblood", 0) end
    end)

    -- direction the hit pushes the teeth, nil = straight out of the face
    local function ThrowDir(dmgInfo)
        local f = dmgInfo and dmgInfo:GetDamageForce()
        return (isvector(f) and f:LengthSqr() > 1) and f:GetNormalized() or nil
    end

    -- the jaw just broke (called once per break by whoever took org.jaw to 1):
    -- a crack, a small mist at the mouth and a bunch of teeth. The sound and the
    -- mist come even when there are no teeth left to lose.
    function hg.organism.JawBreak(org, dmgInfo)
        if not org then return end
        local owner = org.owner
        local body = FaceBody(owner)
        if not IsValid(body) then return end
        local pos = hg.organism.MouthPos(body)
        if not pos then return end

        body:EmitSound("bones/bone" .. math.random(8) .. ".mp3", 78, math.random(82, 94), 1, CHAN_AUTO)
        sound.Play("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", pos, 72, math.random(105, 118), 0.7)
        if hg.organism.KnockTeeth(org, math.random(5, 9), { dir = ThrowDir(dmgInfo), speed = 110 }) == 0 then
            MouthMist(owner, pos, 5)
        end
    end

    -- called when the jaw takes damage without breaking (sv_bone
    -- input_list.jaw). A hard blunt hit takes a bunch at once.
    function hg.organism.TeethOnJawDamage(org, delta, dmgInfo, boneindex)
        if (delta or 0) <= 0 or not dmgInfo then return end
        local club = dmgInfo:IsDamageType(DMG_CLUB) or dmgInfo:IsDamageType(DMG_CRUSH)
        local bullet = dmgInfo:IsDamageType(DMG_BULLET) or dmgInfo:IsDamageType(DMG_BUCKSHOT)
        local chance = club and 75 or (bullet and 35 or 45) -- percent
        if math.random(100) > chance then return end

        local count = math.random(1, 2)
        if club then
            local hard = delta >= 0.3 or dmgInfo:GetDamage() >= 25
            count = hard and math.random(4, 7) or math.random(1, 3)
        end
        hg.organism.KnockTeeth(org, count, { dir = ThrowDir(dmgInfo) })
    end

    -- jawbreak_test  (admin / singleplayer): break your own jaw, with the effects
    concommand.Add("jawbreak_test", function(ply)
        if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
        if not ply.organism then return end
        ply.organism.jaw = 1
        hg.organism.JawBreak(ply.organism)
    end)

    -- teeth_test [count]  (admin / singleplayer): knock teeth out of yourself
    concommand.Add("teeth_test", function(ply, _, args)
        if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
        if not ply.organism then return end
        ply.organism.nextTeethThought = nil
        local n = hg.organism.KnockTeeth(ply.organism, math.Clamp(tonumber(args[1]) or 1, 1, 32))
        ply:ChatPrint("teeth_test: knocked out " .. n .. ", " .. (ply.organism.teeth_broken or 0) .. " gone in total")
    end)
end


-- teeth can't be picked up or used
hook.Add("AllowPlayerPickup", "HG_NoPickup_Teeth", function(ply, ent)
	if IsValid(ent) and ent.HGIsTooth then return false end
end)

hook.Add("PlayerUse", "HG_NoUse_Teeth", function(ply, ent)
	if IsValid(ent) and ent.HGIsTooth then return false end
end)
