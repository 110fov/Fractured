--
local PLAYER = FindMetaTable("Player")

-- Which way the kick looks, never how hard it is (drawn by homigrad/cl_kick_pose.lua):
-- 1 the recorded animation (crouched), 2 the push kick, leaning well back
-- with the hands up, 3 the big straight one, standing tall, 8 the side kick. They take turns.
-- Stomps: 4 the heel driven straight down, 5 the leg swung up and dropped, 6 a jump
-- onto it with all your weight, 7 two quick stamps with the second one landing.
function hg.PickKickStyle(ply, anim)
    local style = 1
    if anim ~= "curbstomp_base" and anim ~= "kick_pistol_base_crouch" then
        style = ply.hgLastKickStyle == 2 and 3 or ply.hgLastKickStyle == 3 and 8 or 2
        ply.hgLastKickStyle = style
    elseif anim == "curbstomp_base" then
        style = math.random(4, 7)
        if style == ply.hgLastStomp then style = style == 7 and 4 or style + 1 end
        ply.hgLastStomp = style

        -- the spot the foot comes down on
        local rag = hg.StompTarget and hg.StompTarget(ply)
        local head = IsValid(rag) and rag:LookupBone("ValveBiped.Bip01_Head1")
        local spot = head and rag:GetBonePosition(head)
        if not spot then
            local eye, look = ply:EyePos(), ply:EyeAngles()
            look.p = math.max(look.p, 10)
            spot = util.TraceHull({ start = eye, endpos = eye + look:Forward() * 90, mins = Vector(-4, -4, -4), maxs = Vector(4, 4, 4),
                filter = { ply, hg.GetCurrentCharacter(ply) }, mask = MASK_SHOT }).HitPos
        end
        local feet = ply:GetPos()
        local off = spot - feet
        off.z = 0
        if off:Length() > 30 then off = off:GetNormalized() * 30 end
        ply:SetNWVector("hg_StompAt", Vector(feet.x + off.x, feet.y + off.y, math.Clamp(spot.z, feet.z - 10, feet.z + 24)))
    end
    ply:SetNWInt("hg_KickStyle", style)
end

-- the foot landed on a body: a moment where everything stands still
function hg.StompStop(ply, ent, pos, long)
    if not IsValid(ent) or not (ent:IsPlayer() or ent:IsRagdoll() or ent:IsNPC()) then return end
    hg.Hitstop(ply, ent, long or 0.13, pos)
    util.ScreenShake(pos, 3, 25, 0.25, 90)
    ply:ViewPunch(Angle(3.5, math.Rand(-1, 1), math.Rand(-1.5, 1.5)))
end
function PLAYER:LegAttack()
    if not self:Alive() or hg.GetCurrentCharacter(self):IsRagdoll() or self:GetNWFloat("InLegKick",0) > CurTime() or not self:IsOnGround() or self:IsSprinting() then return end
    if self.InLegKick and self.InLegKick > CurTime() then return end
    if self:GetNWBool("TauntStopMoving", false) then return end
    if hook.Run( "PlayerCanLegAttack", self ) == false then return end

	local handClass = "weapon_hands_sh"
	if self:HasWeapon("weapon_hg_coolhands") then
		handClass = "weapon_hg_coolhands"
	else
		handClass = "weapon_hands_sh"
	end

    local hands = self:GetWeapon(handClass)
    if not IsValid(hands) then
        self:Notify("Where is your hands swep???", 1, "WHERE YOUR HANDS AT??", 0)
    return end

    -- the head of someone on the ground, under the crosshair (homigrad/sv_curbstomp.lua)
    local stompRag = hg.StompTarget and hg.StompTarget(self) or nil
    local anim = "kick_pistol_base"
    anim = (self:KeyDown(IN_DUCK) or self:Crouching()) and "kick_pistol_base_crouch" or (self:EyeAngles()[1] > 60 or stompRag) and "curbstomp_base" or self:EyeAngles()[1] > 35 and "kick_pistol_25_base" or self:EyeAngles()[1] > 20 and "kick_pistol_45_base" or anim

    -- crouched: the leg sweep (homigrad/sh_kick_charge.lua)
    if anim == "kick_pistol_base_crouch" and not stompRag and self.LegSweep then return self:LegSweep() end

    self:EmitSound("player/clothes_generic_foley_0" .. math.random(1,5) .. ".wav",65)

    local org = self.organism
    if not org or not org.stamina then return end
    org.stamina.subadd = org.stamina.subadd + (anim == "curbstomp_base" and 12 or 20) / (org.superfighter and 2 or 1)
    local speedmul = (2 - (org.stamina[1] / org.stamina.max))
    local speed = 1.5 * speedmul
    local animstopAdjust = 0.3 * speedmul
    local dmg = anim == "curbstomp_base" and 22 or 10 * math.max(2 - speedmul, 0.4) -- (out of breath it was nothing at all)
    dmg = dmg * (self:IsBerserk() and org.berserk * 5 or 1)
    dmg = dmg * (org.legstrength or 1)
    --print(dmg)
    --print(speedmul)
    hg.PickKickStyle(self, anim)
    self:PlayCustomAnims(anim, true, speed, true, animstopAdjust, {
        [0.12] = function(self)
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end
            local ang = self:EyeAngles()
            ang[1] = 0

            --self:SetVelocity(ang:Forward() * -120)
            local reportPos = self:GetPos() + self:OBBCenter()
            local tr = util.TraceLine({
                start = reportPos,
                endpos = reportPos + ang:Forward() * 32,
                filter = {hg.GetCurrentCharacter(self),self}
            })
            if tr.Hit and self:IsOnGround() then
                self:SetVelocity(ang:Forward() * -300)
            end
        end,
        [0.21] = function(self)
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end
            local ang = self:EyeAngles()
            -- (the view: hg.KickView in homigrad/cl_kick_pose.lua)
            if (ang[1] > 55 or stompRag) and not (self:KeyDown(IN_DUCK) or self:Crouching()) then return end
            ang[1] = 0
            local reportPos = self:GetPos() + self:OBBCenter()
            local tr = util.TraceLine({
                start = reportPos,
                endpos = reportPos + ang:Forward() * 72,
                filter = {hg.GetCurrentCharacter(self),self}
            })
            if tr.Hit and self:IsOnGround() then
                --self:EmitSound("weapons/melee/blunt_light" .. math.random(1,8) .. ".wav")
                self:SetVelocity(ang:Forward() * -150)
            end
        end,
        [0.33] = function(self) -- kick moment
            if hg.GetCurrentCharacter(self):IsRagdoll() then return end
            if !self:IsOnGround() then self:PlayCustomAnims("") return end
            local ang = self:EyeAngles()
            ang[1] = 0

            self:EmitSound("player/shove_0" .. math.random(1,5) .. ".wav",65)

            local inDuck = (self:KeyDown(IN_DUCK) or self:Crouching())
            if not inDuck and hg.TryStompHead and hg.TryStompHead(self, stompRag) then return end

            ang = self:EyeAngles()
            ang[1] = inDuck and 0 or math.max(ang[1],10)

            local reportPos = self:GetPos() + self:OBBCenter() + self:GetUp() * ( -5 )
            local rad = Vector(5,5,5)
            local tr = util.TraceHull({
                start = (inDuck and reportPos) or self:EyePos(),
                endpos = ((inDuck and reportPos) or self:EyePos()) + ang:Forward() * 82 ,
                filter = {hg.GetCurrentCharacter(self),self},
                maxs = rad,
                mins = -rad
            })

            local org = self.organism
            if org.rleg == 1 or org.rlegdislocation then
                org.painadd = org.painadd + 20
            end
            
            local entss = {}--ents.FindInBox( tr.HitPos + rad, tr.HitPos - rad )
            if !table.HasValue(entss, tr.Entity) then
                entss[#entss+1] = tr.Entity
            end
            local soundplayed = false
            local blacklist = {[self] = true, [hg.GetCurrentCharacter(self)] = true}
            if tr.Hit then
                soundplayed = true
                if org.rleg == 1 or org.rlegdislocation then
                    org.painadd = org.painadd + 20
                end
                self:EmitSound("weapons/melee/blunt_light" .. math.random(1,8) .. ".wav")
                -- walls, doors and props knock back too (people: PostEntityTakeDamage in sh_hitstop.lua)
                local e = tr.Entity
                if not (IsValid(e) and (e:IsPlayer() or e:IsNPC() or e:IsRagdoll())) then hg.Hitstop(self, game.GetWorld(), 0.06, tr.HitPos) end
            end

            if tr.Entity.fires then
            local key, fire = next(tr.Entity.fires)

                if key then 
                    tr.Entity.fires[key] = nil

                    if IsValid(key) then
                        key:Remove()
                    end
                end
            end

            for k,ent in ipairs(entss) do
                if IsValid(ent) and not blacklist[ent] then
                    local normal = ang:Forward()
                    local hitBone = hg.HitPhysBone(ent, tr.HitPos, tr.HitGroup) or tr.PhysicsBone or 0
                    local phys = ent:GetPhysicsObjectNum(hitBone)
                    if !ent:IsPlayer() and not IsValid(phys) then continue end
                    if not soundplayed then
                        soundplayed = true

                        if org.rleg == 1 or org.rlegdislocation then
                            org.painadd = org.painadd + 20
                        end

                        self:EmitSound("weapons/melee/blunt_light" .. math.random(1,8) .. ".wav")
                    end

                    local dmginfo = DamageInfo()

                    dmginfo:SetAttacker(self)
                    local inflictor = self:GetWeapon(handClass)
                    dmginfo:SetInflictor(inflictor)
                    dmginfo:SetDamage(dmg)
                    dmginfo:SetDamageForce(normal * dmg)
                    dmginfo:SetDamageType((ent:GetClass() == "func_breakable_surf") and DMG_SLASH or DMG_CLUB)
                    dmginfo:SetDamagePosition(tr.HitPos)

                    if anim == "curbstomp_base" then hg.StompStop(self, ent, tr.HitPos) end
                    PenetrationGlobal = 1
					MaxPenLenGlobal = 1
                    hg.AddForceRag(ent, hitBone, normal * dmg * 1000, 0.25)
                    -- three kicks out of four end on the floor (autorun/server/hg_stumble.lua)
                    if hg.NoteHitKind then hg.NoteHitKind(ent:IsPlayer() and ent or hg.RagdollOwner(ent), "kick", 0.75) end
                    ent:TakeDamageInfo(dmginfo)
                    
                    if IsValid(phys) then
                        phys:ApplyForceOffset(normal * dmg * 200, tr.HitPos)
                    end

					if ent:IsPlayer() or ent:GetClass() == "prop_ragdoll" then
						hg.HitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", tr.HitPos, 68, math.random(85, 105), 0.8)
					end

                    if ent:IsPlayer() then
                        -- crouched there is nothing to brace with: down, even right after getting up
                        local low = ent:Crouching() and not ent:InVehicle()
                        timer.Simple(0,function()
                            if IsValid(ent) and ent:Alive() and not IsValid(ent.FakeRagdoll) then hg.Fake(ent, nil, nil, low) end
                        end)

                        ent:SetVelocity(normal * 150)
                    end
                    if hgIsDoor(ent) and !ent:GetNoDraw() then
                        ent.HP = ent.HP or 200
                        ent.HP = ent.HP - dmg * (tr.MatType == MAT_METAL and 1 or 2)
                        ent:EmitSound( "physics/wood/wood_crate_impact_hard" .. math.random(1,4) .. ".wav" )
                        
                        if DoorIsOpen(ent) then
                            local oldname = self:GetName()
                            if !DoorIsOpen2(ent) then
                                ent:FastOpenDoor(self, 5, true)
                                --ent:Use(self)
                                self:SetName(oldname..self:EntIndex())
                                if ent:GetClass() == "func_door_rotating" then
                                    ent:Fire("open", self:GetName(), 0, self, self)
                                elseif ent:GetClass() == "prop_door_rotating" then
                                    ent:Fire("openawayfrom", self:GetName(), 0, self, self)
                                end
                                self:SetName(oldname)
                            else
                                ent:FastOpenDoor(self, 2, true)
                                ent:Fire("Close", oldname, 0, self, self)
                            end

                            ent:EmitSound("physics/wood/wood_box_impact_hard3.wav")
                        end

                        if ent.HP <= 0 then
                            hgBlastThatDoor(ent, normal * 125)
                        end
                    end
                end
            end
        end
    })
    self.InLegKick = CurTime() + speed - animstopAdjust
    self:SetNWFloat("InLegKick",CurTime() + speed - animstopAdjust)
end

hook.Add("HG_MovementCalc_2","HG-LegKickAnim",function(mul, ply, cmd, mv)
    if ply:GetNWFloat("InLegKick",0) > CurTime() then
        cmd:RemoveKey(IN_MOVELEFT)
        cmd:RemoveKey(IN_MOVERIGHT)
        cmd:RemoveKey(IN_JUMP)

        mv:RemoveKey(IN_MOVELEFT)
        mv:RemoveKey(IN_MOVERIGHT)
        mv:RemoveKey(IN_JUMP)

        mul[1] = math.min(math.max(0.001,1 - (ply:GetNWFloat("InLegKick",0) - CurTime()) * 2 ),1)

        if cmd:KeyDown(IN_DUCK) or ply:Crouching() then
            cmd:AddKey(IN_DUCK)
            mv:AddKey(IN_DUCK)
        else
            cmd:RemoveKey(IN_DUCK)
            mv:RemoveKey(IN_DUCK)
        end
    end
end)

concommand.Add("hg_kick",function(ply)
    if not IsValid(ply) then return end
    -- ragdolled there is only the charged kick, CTRL + LMB / RMB (homigrad/fake/sv_ragdoll_kicks.lua)
    if IsValid(ply.FakeRagdoll) then return end
    if hg.KickCharge and hg.KickCharge.Stop then hg.KickCharge.Stop(ply) end
    ply:LegAttack()
end)