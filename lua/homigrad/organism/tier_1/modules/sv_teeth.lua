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
        org.looseTooth = nil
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

    local LooseTick -- (at the end of the file)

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
            LooseTick(owner, org)
            org.nextTeethPain = nil
            org.nextTeethAmbient = nil
            return
        end

        LooseTick(owner, org)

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

    -- how many teeth this blow may take: none for a bullet, a blast or a blade, now and then one for
    -- a fist, a few for something heavy that lands in the face
    local function TeethFor(dmgInfo, broke)
        if not dmgInfo then return broke and math.random(2, 4) or 0 end
        if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_BLAST + DMG_BURN) then return 0 end
        if not dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH + DMG_FALL + DMG_VEHICLE) then return 0 end
        local inf, att = dmgInfo:GetInflictor(), dmgInfo:GetAttacker()
        local wep = IsValid(inf) and inf:IsWeapon() and inf or IsValid(att) and att:IsPlayer() and att:GetActiveWeapon() or nil
        if IsValid(wep) and wep:GetClass() == "weapon_hands_sh" then
            return (broke and math.random(100) <= 60 or math.random(100) <= 9) and 1 or 0
        end
        local hard = dmgInfo:GetDamage()
        if broke then return hard >= 18 and math.random(2, 4) or math.random(1, 2) end
        if hard < 18 or math.random(100) > math.Clamp(hard * 1.2, 20, 55) then return 0 end
        return hard >= 32 and math.random(1, 3) or 1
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
        local count = TeethFor(dmgInfo, true)
        if count == 0 or hg.organism.KnockTeeth(org, count, { dir = ThrowDir(dmgInfo), speed = 110 }) == 0 then
            MouthMist(owner, pos, 5)
        end
    end

    -- called when the jaw takes damage without breaking (sv_bone
    -- input_list.jaw). A hard blunt hit takes a bunch at once.
    function hg.organism.TeethOnJawDamage(org, delta, dmgInfo, boneindex)
        if (delta or 0) <= 0 or not dmgInfo then return end
        if dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH + DMG_FALL) then hg.organism.LoosenTooth(org, dmgInfo) end
        local count = TeethFor(dmgInfo)
        if count > 0 then hg.organism.KnockTeeth(org, count, { dir = ThrowDir(dmgInfo) }) end
    end

    ---------------------------------------------------------------------------
    -- A tooth that was only knocked loose. They go on as if nothing was wrong, and some time
    -- later it comes out: the tongue finds it, and it is spat out on the floor, or into the
    -- hand when there is a hand free and a quiet moment to look at it.
    -- (the hands, the head and the face: homigrad/cl_toothspit.lua)
    ---------------------------------------------------------------------------
    util.AddNetworkString("hg_toothspit")
    local LOOSE_CHANCE = 0.14
    local LOOSE_MIN, LOOSE_MAX = 9, 32 -- seconds until it comes out
    local SPIT_AT, FLOOR_LEN = 1.42, 2.9
    local HAND_DROP, HAND_LEN = 3.35, 3.9

    local looseSaid = {
        fist = { "That punch got a tooth. It's moving.", "They hit me right in the teeth. One of them is loose." },
        kick = { "That was a boot in my mouth. Something's loose in there.", "One of my teeth is moving after that kick." },
        fall = { "I hit the ground with my face. A tooth is moving.", "I landed on my teeth. One of them is loose." },
        club = { "That caught my mouth. A tooth is hanging on by a thread.", "Something in my mouth is loose after that." },
        any = { "Something's loose in my mouth.", "My tongue just moved a tooth. That's not good." },
    }
    local spitFirst = { "There goes a tooth.", "That used to be mine.", "Just like that. A tooth." }
    local spitMore = { "And another one.", "There goes one more.", "I'm running out of these." }
    local spitMany = { "I don't have many of these left.", "Soup it is, then." }
    local spitFight = { "Tooth. I'll deal with that later.", "Not now. Spit it out and keep going." }
    local spitHand = { "That's my tooth. That is actually my tooth.", "Look at that. All the way down to the root.", "It looks so small out here." }

    local function Say(org, msg, key) if CanThink(org) then org.owner:Notify(msg, 5, key, 0) end end

    function hg.organism.LoosenTooth(org, dmgInfo, sure)
        if not org or org.looseTooth or not org.teeth_state then return end
        org.looseHit = CurTime()
        if not sure and (dmgInfo and dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH + DMG_BLAST) or math.random() > LOOSE_CHANCE) then return end
        local how = "any"
        if dmgInfo then
            local inf, att = dmgInfo:GetInflictor(), dmgInfo:GetAttacker()
            local wep = IsValid(inf) and inf:IsWeapon() and inf or IsValid(att) and att:IsPlayer() and att:GetActiveWeapon() or nil
            if dmgInfo:IsDamageType(DMG_FALL) or not IsValid(att) or att == org.owner then how = "fall"
            elseif org.owner.hgHitKind and org.owner.hgHitKind.kind == "kick" and CurTime() - org.owner.hgHitKind.time < 0.2 then how = "kick"
            elseif IsValid(wep) and wep:GetClass() == "weapon_hands_sh" then how = "fist"
            elseif dmgInfo:IsDamageType(DMG_CLUB) then how = "club" end
        end
        org.looseTooth, org.looseHow = CurTime() + math.Rand(LOOSE_MIN, LOOSE_MAX), how
    end

    -- one of them is gone; nothing else happens
    local function TakeOne(org)
        local intact = {}
        for i = 1, 32 do if (org.teeth_state[i] or 0) < 1 then intact[#intact + 1] = i end end
        if #intact == 0 then return false end
        org.teeth_state[intact[math.random(#intact)]] = 1
        org.teeth_broken = (org.teeth_broken or 0) + 1
        return true
    end

    local function Blood(owner, body)
        if hg.organism.AddWoundManual then
            hg.organism.AddWoundManual(owner, 0.03, Vector(0, 0, 0), Angle(0, 0, 0), body:LookupBone("ValveBiped.Bip01_Head1") or 0, CurTime())
        end
        owner:SetNWInt("hg_mouthblood", math.min(owner:GetNWInt("hg_mouthblood", 0) + 1, 32))
    end

    -- force: "hand" or "floor" (test)
    function hg.organism.SpitTooth(ply, force)
        local org = ply.organism
        if not org or not org.teeth_state or not TakeOne(org) then return false end
        local body = FaceBody(ply)
        local now = CurTime()
        local calm = now - (org.looseHit or 0) > 7 and (org.pain or 0) < 45
        local wep = ply:GetActiveWeapon()
        local hand = body == ply and calm and hg.LeftHandFree and hg.LeftHandFree(ply) and ply:OnGround() and ply:GetVelocity():Length2D() < 60
            and IsValid(wep) and wep:GetClass() == "weapon_hands_sh" and math.random() < 0.65
        if force then hand = force == "hand" end
        ply.hgToothUntil = now + (hand and HAND_LEN or FLOOR_LEN)

        net.Start("hg_toothspit")
        net.WriteEntity(ply)
        net.WriteBool(hand)
        net.SendPVS(body:GetPos())

        local many, first = (org.teeth_broken or 0) >= 10, (org.teeth_broken or 0) <= 1
        org.nextTeethAmbient = now + math.Rand(AMBIENT_MIN, AMBIENT_MAX)
        timer.Simple(0.25, function() Say(org, Pick(looseSaid[org.looseHow or "any"] or looseSaid.any), "teeth_loose") end)
        timer.Simple(SPIT_AT, function()
            if not IsValid(ply) or ply.organism ~= org or not ply:Alive() then return end
            local b = FaceBody(ply)
            local pos, face = hg.organism.MouthPos(b)
            if not pos then return end
            b:EmitSound("weapons/slam/throw.wav", 58, math.random(168, 184), 0.35)
            b:EmitSound("physics/flesh/flesh_squishy_impact_hard" .. math.random(4) .. ".wav", 56, math.random(150, 170), 0.22)
            ply:ViewPunch(Angle(hand and 1.6 or 2.6, 0, 0))
            Blood(ply, b)
            org.painadd = (org.painadd or 0) + 2
            if not hand or b ~= ply then
                hand = false
                local dir = (face or ply:GetAimVector()) + Vector(0, 0, -0.35)
                SpawnTooth(pos + dir * 2.5, AngleRand(), dir * math.Rand(120, 170) + VectorRand() * 14 + b:GetVelocity() * 0.6)
            end
        end)
        timer.Simple(SPIT_AT + (hand and 0.9 or 0.7), function()
            if not IsValid(ply) or ply.organism ~= org then return end
            Say(org, Pick(hand and spitHand or not calm and spitFight or many and spitMany or first and spitFirst or spitMore), "teeth_spit")
        end)
        if hand then
            timer.Simple(HAND_DROP, function()
                if not IsValid(ply) then return end
                -- it is let go where the hand is
                local b = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
                local yaw = Angle(0, ply:EyeAngles().y, 0)
                local at = b == ply and ply:GetShootPos() + yaw:Forward() * 13 - yaw:Right() * 6 - Vector(0, 0, 17) or b:WorldSpaceCenter()
                SpawnTooth(at, AngleRand(), Vector(0, 0, -20) + yaw:Forward() * 14 + ply:GetVelocity() * 0.6)
            end)
        end
        return true
    end

    LooseTick = function(owner, org)
        if not org.looseTooth or CurTime() < org.looseTooth or not CanThink(org) then return end
        local ply = org.owner
        -- not in the middle of something else that has the hands or the mouth
        if ply.hgCraft or ply.hgDress or ply.hgPull or ply:GetNWBool("ZC_NeckActive", false) or ply:GetNWBool("ZC_AA_Hold", false) or (ply.hgToothUntil or 0) > CurTime() then
            org.looseTooth = CurTime() + 3
            return
        end
        org.looseTooth = nil
        hg.organism.SpitTooth(ply)
    end

    -- toothspit_test [hand|floor]  (admin / singleplayer)
    concommand.Add("toothspit_test", function(ply, _, args)
        if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) or not ply.organism then return end
        hg.organism.SpitTooth(ply, args[1])
    end)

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
