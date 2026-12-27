AddCSLuaFile()
-- Mighty Foot Engaged (cleaned)
-- Removes all clientside leg model creation while preserving third-person animations and server logic.


-- Sounds (kickbody now uses the addon's own bone pack)
sound.Add({
    name = "mightyfoot.kickbody",
    channel = CHAN_AUTO,
    level = 70,
    volume = 1,
    pitch = {80, 110},
    sound = {
        "bones/bone1.mp3",
        "bones/bone2.mp3",
        "bones/bone3.mp3",
        "bones/bone4.mp3",
        "bones/bone5.mp3",
        "bones/bone6.mp3",
        "bones/bone7.mp3",
        "bones/bone8.mp3"
    }
})

sound.Add({
    name = "mightyfoot.kickwall",
    channel = CHAN_AUTO,
    level = 70,
    volume = 1,
    pitch = {80, 110},
    sound = "player/smod_kick/foot_kickwall.wav"
})

sound.Add({
    name = "mightyfoot.fire",
    channel = CHAN_AUTO,
    level = 65,
    volume = 1,
    pitch = {80, 110},
    sound = {
        "weapons/nmrih/items/shove_01.wav",
        "weapons/nmrih/items/shove_02.wav",
        "weapons/nmrih/items/shove_03.wav",
        "weapons/nmrih/items/shove_04.wav",
        "weapons/nmrih/items/shove_05.wav"
    }
})

sound.Add({
    name = "mightyfoot.kickdoor",
    channel = CHAN_AUTO,
    level = 80,
    volume = 1,
    pitch = {90, 110},
    sound = {"physics/wood/wood_furniture_break1.wav", "physics/wood/wood_furniture_break2.wav", "physics/wood/wood_panel_break1.wav"}
})

util.PrecacheSound("mightyfoot.kickbody")
util.PrecacheSound("mightyfoot.kickwall")
util.PrecacheSound("mightyfoot.fire")

local cvarflags = FCVAR_REPLICATED+FCVAR_ARCHIVE
local cvarnotify = cvarflags+FCVAR_NOTIFY

local cvartable = {
    mf_powerscale = {"1", cvarflags, "Multiply EVERY value by this much.", 1.00} ,
    mf_simpletrace = {"0", cvarflags, "Use the player's eye position for the kick instead of the middle point.", 0, 1},
    mf_dropkickmult = {"2.00", cvarflags, "Kicking mid-air multiplies damage by this much.", 1.00},
    mf_kickrange = {"1.00", cvarflags, "Range multiplier for the kick. Relative to player hull height.", 0},
    
    
    mf_blowdoorlocked = {"0", cvarflags, "Allow blowing off locked doors.", 0, 1},
    mf_blowdoorsliding = {"0", cvarflags, "Allow blowing off sliding doors.", 0, 1},
    mf_blowdoorchance = {"0", cvarflags, "Chance, in %, to blow a door off its hinges. 0 to disable.", 0, 100},
    mf_blowdoorgib = {"0", cvarflags, "Instantly gib unhinged doors.", 0, 1},
    mf_blowdoorgibcount = {"10", cvarflags, "Amount of gibs to create.", 0, 32},
    mf_blowdoorforce = {"1", cvarflags, "Multiply the door blowing force by this much.", 0},
    mf_doorkick = {"1", cvarflags, "Enable opening doors by kicking.", 0, 1},
    mf_doorkickany = {"0", cvarflags, "Enable opening ANY door entity by kicking.", 0, 1},
    mf_slowdown = {"0", cvarflags, "Slow down players while kicking.", -1, 2},
    mf_effect = {"1", cvarflags, "The dust effect from kicking static stuff.", 0, 1},
    
    mf_disarm_player = {"0", cvarflags, "Enable disarming kicked players.", 0, 1},
    mf_disarm_npc = {"0", cvarflags, "Enable disarming kicked NPCs.", 0, 1},
    mf_unlock = {"1", cvarflags, "Enable unlocking locked doors via kick.", 0, 1},
    mf_physforce = {"1", cvarflags, "Strength multiplier for most physics interactions.", 0},
    mf_hitshake = {"0", cvarflags, "The shake effect from kicking something.", 0, 1},
    mf_viewpunchscale = {"1", cvarflags, "The strength of the viewpunch effect."},
    mf_ragforce = {"1", cvarflags, "Strength multiplier for ragdoll interactions.", 0},
    mf_doorrespawntime = {"25", cvarflags, "The time it takes for a blown door to respawn.", 1},
    mf_doordamage = {"0", cvarflags, "Whether certain types of doors should deal damage when kicked open.", 0, 1},
    mf_damagebyspeed = {"0", cvarflags, "Enable bonus damage calculation by player velocity.", 0, 1},
    mf_damagebyspeedmult = {"1", cvarflags, "The amount by which the bonus damage is divided.", 0},
    mf_projectileparry = {"0", cvarflags, "Parry any projectiles with a kick.", 0, 1},
    mf_projectileparrymult = {"1", cvarflags, "Parry force multiplier.", 0},
    mf_propscaledforce = {"0", cvarflags, "Enable kicking any prop at strength relative to its mass.", 0, 1},
    mf_pushback = {"100", cvarflags, "The amount of knockback you get from kicking."},
    mf_heldpropkick = {"1", cvarflags, "Enable kicking entities being held by players.", 0, 1},
    mf_trollphysics = {"0", cvarflags, "Cover yourself in oil.", 0, 1},
    mf_kickholster = {"0", cvarflags, "Holster your weapon while kicking.", 0, 1},
    mf_kickfast = {"0", cvarflags, "Allows you to kick again as soon as it should land.", 0, 1},
}
-- grand plans for reworking this stuff

local powerscale = CreateConVar("mf_powerscale", "1", cvarflags, "Multiply EVERY value by this much.", 1.00)
local simpletrace = CreateConVar("mf_simpletrace", "0", cvarflags, "Use the player's eye position for the kick instead of the middle point.", 0, 1)
local dropkickmult = CreateConVar("mf_dropkickmult", "2", cvarflags, "Kicking mid-air multiplies damage by this much.", 1.00)
local kickrange = CreateConVar("mf_kickrange", "0.90", cvarflags, "Range multiplier for the kick. Relative to player hull height.", 0.1)
local stompmult = CreateConVar("mf_stompmult", "1.6", cvarflags, "Stomp damage multiplier when pitching steeply.", 1.00)
 
 
local blowdoorlocked = CreateConVar("mf_blowdoorlocked", "0", cvarflags, "Allow blowing off locked doors.", 0, 1)
local blowdoorsliding = CreateConVar("mf_blowdoorsliding", "0", cvarflags, "Allow blowing off sliding doors.", 0, 1)
local blowdoorchance = CreateConVar("mf_blowdoorchance", "0", cvarflags, "Chance, in %, to blow a door off its hinges. 0 to disable.", 0, 100)
local doorgib = CreateConVar("mf_blowdoorgib", "0", cvarflags, "Instantly gib unhinged doors.", 0, 1)
local doorgibcount = CreateConVar("mf_blowdoorgibcount", "10", cvarflags, "Amount of gibs to create.", 0, 32)
local blowdoorforce = CreateConVar("mf_blowdoorforce", "1", cvarflags, "Multiply the door blowing force by this much.", 0)
local doorkick = CreateConVar("mf_doorkick", "1", cvarflags, "Enable opening doors by kicking.", 0, 1)
local doorkickany = CreateConVar("mf_doorkickany", "0", cvarflags, "Enable opening ANY door entity by kicking.", 0, 1)
local slowdown = CreateConVar("mf_slowdown", "0", cvarflags, "Slow down players while kicking.", -1, 2)
local effect = CreateConVar("mf_effect", "1", cvarflags, "The dust effect from kicking static stuff.", 0, 1)
 
local disarmply = CreateConVar("mf_disarm_player", "0", cvarflags, "Enable disarming kicked players.", 0, 1)
local disarmnpc = CreateConVar("mf_disarm_npc", "0", cvarflags, "Enable disarming kicked NPCs.", 0, 1)
local unlock = CreateConVar("mf_unlock", "1", cvarflags, "Enable unlocking locked doors via kick.", 0, 1)
local unlockchance = CreateConVar("mf_unlockchance", "10", cvarflags, "Chance, in %, to unlock locked doors via kick.", 0, 100)
local physforce = CreateConVar("mf_physforce", "1", cvarflags, "Strength multiplier for most physics interactions.", 0)
local hitshake = CreateConVar("mf_hitshake", "0", cvarflags, "The shake effect from kicking something.", 0, 1)
local viewpunchscale = CreateConVar("mf_viewpunchscale", "1", cvarflags, "The strength of the viewpunch effect.")
local ragforce = CreateConVar("mf_ragforce", "1", cvarflags, "Strength multiplier for ragdoll interactions.", 0)
local doorrespawntime = CreateConVar("mf_doorrespawntime", "25", cvarflags, "The time it takes for a blown door to respawn.", 1)
local doordamage = CreateConVar("mf_doordamage", "0", cvarflags, "Whether certain types of doors should deal damage when kicked open.", 0, 1)
local damagebyspeed = CreateConVar("mf_damagebyspeed", "0", cvarflags, "Enable bonus damage calculation by player velocity.", 0, 1)
local damagebyspeedmult = CreateConVar("mf_damagebyspeedmult", "1", cvarflags, "The amount by which the bonus damage is divided.", 0)
local parry = CreateConVar("mf_projectileparry", "0", cvarflags, "Parry any projectiles with a kick.", 0, 1)
local parrymult = CreateConVar("mf_projectileparrymult", "1", cvarflags, "Parry force multiplier.", 0)
local propscaledforce = CreateConVar("mf_propscaledforce", "0", cvarflags, "Enable kicking any prop at strength relative to its mass.", 0, 1)
local pushback = CreateConVar("mf_pushback", "185", cvarflags, "The amount of knockback you get from kicking.")
local heldpropkick = CreateConVar("mf_heldpropkick", "1", cvarflags, "Enable kicking entities being held by players.", 0, 1)
local trollphysics = CreateConVar("mf_trollphysics", "0", cvarflags, "Cover yourself in oil.", 0, 1)
local kickholster = CreateConVar("mf_kickholster", "0", cvarflags, "Holster your weapon while kicking.", 0, 1)
local kickfast = CreateConVar("mf_kickfast", "0", cvarflags, "Allows you to kick again as soon as it should land.", 0, 1)

local tick = engine.TickInterval()

if CLIENT then
    -- CLIENT CONFIGURATION MENU (Safe version for non-leg builds)
    local notify = CreateClientConVar("mf_notify", "1", true, true, "Notifications about the convar menu.", 0, 1)

    hook.Add("PopulateToolMenu", "AddMightyFootOptions", function()
        spawnmenu.AddToolMenuOption("Options", "Chen's Addons", "mf_options", "Mighty Foot", "", "", function(panel)
            local cl, sv, anim, phys, door = vgui.Create("DForm"), vgui.Create("DForm"), vgui.Create("DForm"), vgui.Create("DForm"), vgui.Create("DForm")
            cl:SetName("Client Options")
            sv:SetName("Server Options")
            anim:SetName("Animation")
            phys:SetName("Physics")
            door:SetName("Door Interaction")

            panel:AddItem(cl)
            panel:AddItem(sv)

            -- ░░ CLIENT OPTIONS ░░
            cl:Help("Basic client configuration for Mighty Foot.")
            cl:CheckBox("Show configuration notifications", "mf_notify")
            cl:Button("Reset client settings", "mf_reset_cl")

            -- ░░ ANIMATION ░░
            anim:Help("Third-person animation support only. First-person leg models are disabled in this build.")
            anim:Help("Requires either xdReanims, DynaBase, or WiltOS Extended Animations for advanced gestures.")
            anim:ControlHelp("Animations automatically switch based on crouch, jump, and pitch angles.")

            -- ░░ SERVER OPTIONS ░░
            sv:CheckBox("Enable dust effect", "mf_effect")
            sv:CheckBox("Enable screen shake on hit", "mf_hitshake")
            sv:NumSlider("Viewpunch Scale", "mf_viewpunchscale", 0, 2, 1)
            
            
            sv:NumSlider("Kick Range", "mf_kickrange", 0.1, 5, 2)
            sv:NumSlider("Dropkick Multiplier", "mf_dropkickmult", 1, 5, 2)
            sv:CheckBox("Quick Kick (KickFast)", "mf_kickfast")
            sv:CheckBox("Holster weapon during kick", "mf_kickholster")
			
			-- ░░ SLOWDOWN ░░
            local slowdown = sv:ComboBox("Player Slowdown During Kick", "mf_slowdown")
            slowdown:SetSortItems(false)
            slowdown:AddChoice("No Slowdown", -1)
            slowdown:AddChoice("Jog Speed", 0)
            slowdown:AddChoice("Walk Speed", 1)
            slowdown:AddChoice("Full Stop", 2)


            -- ░░ PHYSICS ░░
            phys:NumSlider("Kick Force Multiplier", "mf_physforce", 0, 25, 2)
            phys:NumSlider("Ragdoll Force", "mf_ragforce", 0, 25, 2)
            phys:NumSlider("Player Pushback", "mf_pushback", 0, 1000, 0)
            phys:CheckBox("Mass-scaled Prop Kicks", "mf_propscaledforce")
            phys:CheckBox("Allow kicking held props", "mf_heldpropkick")

            -- ░░ DOORS ░░
            door:CheckBox("Enable Door Kicking", "mf_doorkick")
            door:CheckBox("Allow Unlocking Doors", "mf_unlock")
            door:NumSlider("Unlock Chance (%)", "mf_unlockchance", 0, 100, 0)
            door:NumSlider("Door Blow Chance (%)", "mf_blowdoorchance", 0, 100, 0)
            door:NumSlider("Door Respawn Time (s)", "mf_doorrespawntime", 1, 600, 0)
            door:NumSlider("Door Blow Force", "mf_blowdoorforce", 0, 25, 2)
            door:CheckBox("Enable Door Gibbing", "mf_blowdoorgib")
            door:NumSlider("Door Gib Count", "mf_blowdoorgibcount", 0, 32, 0)
            door:CheckBox("Enable Door Damage", "mf_doordamage")
            door:CheckBox("Allow Blowing Locked Doors", "mf_blowdoorlocked")
            door:CheckBox("Allow Blowing Sliding Doors", "mf_blowdoorsliding")
            door:CheckBox("Kick Any Door Entity", "mf_doorkickany")

            panel:AddItem(anim)
            panel:AddItem(phys)
            panel:AddItem(door)

            sv:Button("Reset Server Settings", "mf_reset_sv")
        end)
    end)
	
    function MFResetCL()
        legmodel:Revert()
        notify:Revert()
        print("Clientside kicking variables have been reset!")
    end
    concommand.Add("mf_reset_cl", MFResetCL, nil, "Reset all clientside values to default. This is irreversible!", {FCVAR_SERVER_CANNOT_QUERY})

    -- DO NOT FUCK WITH THIS ONE AT ALL
    function MFEngaged()
        local ply = LocalPlayer()
        if !IsValid(ply) then return end
        if ply.GetObserverMode and ply:GetObserverMode() != 0 then return end
        local org = ply.organism
        if ply.GetNetVar and (ply:GetNetVar("lastFake", 0) or 0) > CurTime() then return end
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        local speed, fast = (1.0 * staminaFrac), kickfast:GetBool()
        local delay = 0.12 * (1 - staminaFrac)
        local ct, time = CurTime(), (fast and 0.7 or 1.4) / speed + delay + engine.TickInterval()
        if ply:GetMoveType() == 10 or !ply:Alive() or ply:IsFrozen() or ply:InVehicle() then return end
        if (org and (org.otrub or org.fake)) or IsValid(ply.FakeRagdoll) then return end

        if !ply.MFNextKick then
            ply.MFNextKick = ct + time
        elseif ply.MFNextKick and ply.MFNextKick <= ct then
            SafeRemoveEntity(ply.MFRig)
            SafeRemoveEntity(ply.MFLeg)
            ply.MFKickTime = ct or 0
            ply.MFNextKick = ply.MFKickTime + time
            ply.MFDrawTime = 0.75 / speed
            -- if kickholster:GetBool() then
                -- ply:DrawViewModel(false)
            -- end
            net.Start("EngageMF")
            net.SendToServer()
        end
    end


	-- Clientside: minimal interface
	if CLIENT then
		concommand.Add("mightyfootengaged", function()
		-- Simple client command to trigger a kick: it notifies the server to perform the kick
			net.Start("EngageMF")
			net.SendToServer()
		end)
	end


    -- Ensure local player's kick timers exist to avoid nil checks in other client hooks
    local function MFInitStateClient()
        local ply = LocalPlayer()
        if not IsValid(ply) then return end
        local time = 0.3
        ply.MFKickTime = 0
        ply.MFNextKick = (ply.MFKickTime or 0) + time
        ply.MFDrawTime = 0
    end
    hook.Add("InitPostEntity", "MFInitStateClient", MFInitStateClient)
    hook.Add("PlayerSpawn", "MFInitStateClientSpawn", MFInitStateClient)

    -- Respect server slowdown choice locally (prevents movement during kick)
    hook.Add("StartCommand", "MFMoveHook_Client", function(ply, cmd)
        -- Only act for the local player
        if ply ~= LocalPlayer() then return end
        local stopmove = slowdown:GetInt()
        local org = ply.organism
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        local time = (ply.MFKickTime or 0) + (0.8 / math.max((1.0 * staminaFrac), 0.0001))
        if time > CurTime() then
            if kickholster:GetBool() then
                cmd:ClearButtons()
            end
            local mt = ply:GetMoveType()
            if stopmove >= 0 and mt ~= MOVETYPE_NOCLIP then
                if stopmove == 2 then
                    cmd:ClearMovement()
                elseif stopmove == 1 then
                    cmd:AddKey(IN_WALK)
                end
                cmd:RemoveKey(IN_SPEED)
            end
        end
    end)
end

-- ░░ SERVER-SIDE MOVEMENT SLOWDOWN HANDLER ░░
if SERVER then
    hook.Add("SetupMove", "MF_SlowdownHandler", function(ply, mv, cmd)
        if not IsValid(ply) or not ply:IsPlayer() then return end

        local stopmove = slowdown:GetInt()
        if stopmove < 0 then return end  -- No slowdown selected

        local speedMult = 1
        local org = ply.organism
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        local activeWindow = (ply.MFKickTime or 0) + (0.8 / math.max((1.0 * staminaFrac), 0.0001))

        -- Only apply slowdown during active kick window
        if CurTime() < activeWindow then
            if stopmove == 2 then
                -- Full stop: cancel horizontal movement
                mv:SetForwardSpeed(0)
                mv:SetSideSpeed(0)
                return
            elseif stopmove == 1 then
                -- Walk speed
                speedMult = ply:GetWalkSpeed() / ply:GetRunSpeed()
            elseif stopmove == 0 then
                -- Jog speed (~60% of run speed)
                speedMult = 0.6
            end

            mv:SetMaxClientSpeed(ply:GetRunSpeed() * speedMult)
            mv:SetMaxSpeed(ply:GetRunSpeed() * speedMult)
        end
    end)
end


if CLIENT then
    local hullvec_dbg = Vector(14, 14, 14)
    hook.Add("PostDrawTranslucentRenderables", "MF_DebugKickTrace", function()
        local dev = GetConVar("developer")
        if not dev or dev:GetInt() <= 0 then return end
        local ply = LocalPlayer()
        if not IsValid(ply) or (ply.GetObserverMode and ply:GetObserverMode() ~= 0) then return end
        local pos = simpletrace:GetBool() and ply:EyePos() or ply:WorldSpaceCenter()
        local _, b = ply:GetHull()
        if not b then return end
        local forward = ply:GetAimVector()
        local forwardDist = b.z * kickrange:GetFloat()
        local target = pos + forward * forwardDist - Vector(0, 0, b.z * 0.35)
        local tr = util.TraceHull({
            start = pos,
            endpos = target,
            filter = {ply},
            mins = -hullvec_dbg,
            maxs = hullvec_dbg,
            mask = 1174421515
        })
        debugoverlay.SweptBox(pos, target, -hullvec_dbg, hullvec_dbg, Angle(0, 0, 0), 0.05, Color(255, 200, 0, 255))
        if tr.Hit then
            debugoverlay.Cross(tr.HitPos, 6, 0.05, Color(0, 255, 0, 255), true)
        end
    end)
end

-- Shared utility: visual effect
local function MFEffect(tr, sf)
    if effect:GetBool() then
        local fx = EffectData()
        fx:SetStart(tr.HitPos)
        fx:SetOrigin(tr.HitPos)
        fx:SetNormal(tr.HitNormal)
        util.Effect(string.find(sf.name, "glass") and "GlassImpact" or "mf_groundhit", fx)
    end
end

-- Server-side core logic (preserved)
if SERVER then
    local hullvec, offvec = Vector(14, 14, 14), Vector(0,0,16)
    local movetypo = { false, false, false, true, true, true}
    local DoorClasses = {
        prop_door_rotating = true,
        func_door = true,
        func_door_rotating = true
    }

    util.AddNetworkString("EngageMF")
    util.AddNetworkString("MFDoorBust")

    function MFHit(ply)
        -- the head of someone on the ground, under the crosshair (sv_curbstomp.lua)
        local stompRag = ply.hgStompRag
        ply.hgStompRag = nil
        if hg.TryStompHead and hg.TryStompHead(ply, stompRag) then return end

        ply:LagCompensation(true)
        local dropkicking = (!ply:OnGround() and ply:WaterLevel() < 2) and ply:GetMoveType() ~= MOVETYPE_LADDER and ply:GetMoveType() ~= MOVETYPE_NOCLIP
        local org = ply.organism
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        local baseDamage = 15
        local damage = string.find(engine.ActiveGamemode(), "nzombies") and ((30 + (45 / nzRound:GetNumber()) or 75) * staminaFrac) or (baseDamage * powerscale:GetFloat() * (dropkicking and dropkickmult:GetFloat() or 1) * staminaFrac)
        local clsname = ply.PlayerClassName or ""
        local isHomer = clsname == "homer"
        local isBart = clsname == "bart"
        local pitch = ply:EyeAngles().x
        local isStomp = pitch > 60
        if isStomp then
            damage = damage * stompmult:GetFloat()
        end
        local aimvector = ply:GetAimVector() * powerscale:GetFloat() * (dropkicking and dropkickmult:GetFloat() or 1)

        local posCenter = ply:WorldSpaceCenter()
        local footBone = ply:LookupBone("ValveBiped.Bip01_R_Foot")
        local calfBone = ply:LookupBone("ValveBiped.Bip01_R_Calf")
        local thighBone = ply:LookupBone("ValveBiped.Bip01_R_Thigh")
        local footPos = footBone and ({ply:GetBonePosition(footBone)})[1] or nil
        local calfPos = calfBone and ({ply:GetBonePosition(calfBone)})[1] or nil
        local thighPos = thighBone and ({ply:GetBonePosition(thighBone)})[1] or nil
        local startPos = calfPos or thighPos or posCenter
        local endPos = footPos or startPos
        if isStomp then
            endPos = endPos + Vector(0,0,-12)
        end

        local kickFilter = {ply}
        if IsValid(ply.FakeRagdoll) then table.insert(kickFilter, ply.FakeRagdoll) end
        if IsValid(ply:GetNWEntity("RagdollDeath", NULL)) then table.insert(kickFilter, ply:GetNWEntity("RagdollDeath", NULL)) end
        if IsValid(ply:GetNWEntity("FakeRagdoll", NULL)) then table.insert(kickFilter, ply:GetNWEntity("FakeRagdoll", NULL)) end
        local trable = {
            start = startPos,
            endpos = endPos,
            filter = kickFilter,
            mins = -hullvec,
            maxs = hullvec,
            mask = 1174421515
        }
        local trace = util.TraceHull(trable)

        -- a stomp lands where you look, not where the recorded leg happens to be
        local stomping = not dropkicking and ply:GetNWString("hg_CustomAnim", "") == "curbstomp_base"
        if stomping and not (IsValid(trace.Entity) and (trace.Entity:IsPlayer() or trace.Entity:IsRagdoll())) then
            local spot = ply:GetNWVector("hg_StompAt", endPos)
            local down = util.TraceHull({ start = Vector(spot.x, spot.y, ply:GetPos().z + 34), endpos = spot - Vector(0, 0, 8),
                filter = kickFilter, mins = -hullvec, maxs = hullvec, mask = 1174421515 })
            if down.Hit and not down.StartSolid then
                trace = down
                startPos, endPos = down.StartPos, down.HitPos
            end
        end

        local velocity = ply:GetVelocity():Length()

        if trace.Hit and not trace.HitSky then
            local ent, dir = trace.Entity, (endPos - startPos):GetNormalized()

            -- the target caught the kick (MOUSE_5, melee_combat): no damage, no knockdown
            if hg.MeleeCombat and hg.MeleeCombat.TryCatchKick and hg.MeleeCombat.TryCatchKick(ply, ent, trace) then
                ply:LagCompensation(false)
                return
            end
            local entclass = ent:GetClass()
            local phys = IsValid(ent:GetPhysicsObjectNum(trace.PhysicsBone)) and ent:GetPhysicsObjectNum(trace.PhysicsBone) or IsValid(ent:GetPhysicsObject()) and ent:GetPhysicsObject()
            local isliving = (ent:IsPlayer() or ent:IsNextBot() or ent:IsNPC())
            local physcalc = dir * (propscaledforce:GetBool() and phys and phys:GetMass() or ply:GetPhysicsObject():GetMass()) ^ 2
        local stompForceMult = (isStomp and 1.25 or 1) * (hg.BrawlerMul and hg.BrawlerMul(ply, "kick") or 1)
        local force = physcalc * physforce:GetFloat() * stompForceMult
        local ragf = physcalc * ragforce:GetFloat() * stompForceMult
        if isHomer then
            damage = damage * 5
            ragf = ragf * 2.5
        elseif isBart then
            damage = damage * 0.2
            ragf = ragf * 0.05
        end
            if damagebyspeed:GetBool() then
                local speed1, speed2 = ent:GetVelocity():Length() > 0 and ent:GetVelocity():Length(), velocity > 0 and velocity
                local formula, formula2, formula3 = damage * (ent:GetVelocity():GetNormalized() - trace.Normal):Length() , damage * (ply:GetVelocity():GetNormalized() + trace.Normal):Length(), speed1 and speed2 and speed2 / speed1 or 0.5
                damage = (formula + formula2) * 0.5 * damagebyspeedmult:GetFloat()
            end

            local airLaunchMul = dropkicking and (1.6 + math.Clamp(velocity / 350, 0, 1.3)) or 1.35
            local kickinfo = DamageInfo()
            kickinfo:SetDamage(damage)
            kickinfo:SetDamageForce(((ent:IsRagdoll() or isliving) and ragf or force) * airLaunchMul)
            kickinfo:SetAttacker(ply)
            kickinfo:SetInflictor(ply)
            local dmgPos = trace.HitPos
            if ent:IsRagdoll() then
                local pb = trace.PhysicsBone
                if type(pb) == "number" and pb >= 0 then
                    local boneIdx = ent:TranslatePhysBoneToBone(pb)
                    if boneIdx and boneIdx >= 0 then
                        local bpos = ({ent:GetBonePosition(boneIdx)})[1]
                        if bpos then dmgPos = bpos end
                    end
                end
            end
            kickinfo:SetDamagePosition(dmgPos)
            kickinfo:SetReportedPosition(startPos)
            kickinfo:SetDamageType(DMG_CLUB)
            kickinfo:SetDamageCustom(67)

            if hitshake:GetBool() then
                util.ScreenShake(trace.HitPos, 5, 100, 0.5, 100)
            end

            local surfprop = util.GetSurfaceData(trace.SurfaceProps) or util.GetSurfaceData(0)
            local sndpos = trace.HitPos + trace.HitNormal * 4
            if string.find(surfprop.name, "flesh") or string.find(surfprop.name, "antlion") then
                sound.Play("mightyfoot.kickbody", sndpos, 65, math.random(90, 110), 1)
            else
                MFEffect(trace, surfprop)
                sound.Play("mightyfoot.kickwall", sndpos, 65, math.random(90, 110), 1)
            end

            hg.HitSound(surfprop.impactSoftSound, sndpos, 65, math.random(90, 110), 1)

            -- NZOMBIES SUPPORT
            if string.find(engine.ActiveGamemode(), "nzombies") then
                if ent:IsNextBot() or ent:IsNPC() then
                    kickinfo:SetDamageForce(ragf)
                    ent:TakeDamageInfo(kickinfo)
                elseif entclass == "func_breakable_surf" then
                    ent:Fire("Shatter", "0.5 0.5 256")
                end
            end

            local pushbackamt = aimvector * -pushback:GetFloat()

            if movetypo[ent:GetMoveType()] then
                ent:SetPhysicsAttacker(ply, 3)
                if ent:IsPlayerHolding() then
                    if heldpropkick:GetBool() then
                        ent:ForcePlayerDrop()
                    end
                    if ent:GetPhysicsAttacker() == ply and not trollphysics:GetBool() then
                        pushbackamt = vector_origin
                    end
                elseif parry:GetBool() and (ent:GetVelocity() + ent:GetBaseVelocity()):LengthSqr() >= 10000 then
                    kickinfo:SetDamage(0)
                    dir = ply:GetAimVector()
                    if phys then
                        if ent:GetInternalVariable("m_bLaunched") then
                            phys:ClearGameFlag(FVPHYSICS_NO_NPC_IMPACT_DMG)
                            phys:AddGameFlag(FVPHYSICS_DMG_DISSOLVE+FVPHYSICS_HEAVY_OBJECT)
                        end
                        phys:SetVelocity(dir * phys:GetVelocity():Length() * parrymult:GetFloat())
                        phys:SetAngleVelocity(-phys:GetAngleVelocity())
                    else
                        ent:SetVelocity(dir * (ent:GetVelocity():Length() + ent:GetBaseVelocity():Length()))
                    end
                    if not isliving then ent:SetOwner(ply) end
                end
            end


            if not ent:IsWorld() then
                ent:TakeDamageInfo(kickinfo)
                if stomping and hg.StompStop then hg.StompStop(ply, ent, trace.HitPos) end
            end

            -- Knock-down + head-kick pain (meleecity integration)
            local victim = ent:IsPlayer() and ent or (ent:IsRagdoll() and hg.RagdollOwner(ent) or nil)
            if IsValid(victim) and victim:IsPlayer() and victim ~= ply and victim.organism then
                -- Head kick deals heavy pain whether the victim is standing or already down
                if trace.HitGroup == HITGROUP_HEAD then
                    victim.organism.painadd = (victim.organism.painadd or 0) + 50
                    victim.organism.shock = math.min((victim.organism.shock or 0) + 15, 70)
                end
                -- acid in the eyes, stumbling about: down they go, with a fall of its own (sh_acid.lua)
                local acidDown = hg.Acid and hg.Acid.KickDown and hg.Acid.KickDown(victim, dir, ply)
                -- 75% chance to knock the victim into a brief ragdoll (they can get back up)
                if dropkicking and not acidDown and hg.DropLaunch then
                    local way = dir * 1
                    timer.Simple(0, function() if IsValid(ent) then hg.DropLaunch(ent, way, math.Clamp(velocity / 420, 0.15, 1)) end end)
                elseif not acidDown and victim:Alive() and not IsValid(victim.FakeRagdoll) and math.random() < 0.75 then
                    hg.Fake(victim)
                end

                -- Momentum from an air kick should throw the knocked-down
                -- body in the kick direction instead of folding on the spot.
                local launchDir = (dir + Vector(0, 0, 1) * (dropkicking and 0.18 or 0.06)):GetNormalized()
                local launchPower = (dropkicking and (620 + velocity * 1.8) or 360)
                timer.Simple(0, function()
                    if not IsValid(victim) or acidDown or dropkicking and hg.DropLaunch then return end
                    if IsValid(victim.FakeRagdoll) then
                        local vphys = victim.FakeRagdoll:GetPhysicsObject()
                        if IsValid(vphys) then
                            vphys:ApplyForceCenter(launchDir * vphys:GetMass() * launchPower * 0.55)
                            vphys:SetVelocity(vphys:GetVelocity() + launchDir * launchPower * 0.33)
                        end
                    elseif victim:Alive() then
                        hg.AddForceRag(victim, 0, launchDir * launchPower * 3, 0.35)
                    end
                end)
            end

            if ent:IsRagdoll() and IsValid(phys) then
                local mult = isHomer and 2.5 or (isBart and 0.2 or 1)
                phys:ApplyForceOffset(dir * phys:GetMass() * 600 * stompForceMult * mult * airLaunchMul, dmgPos)
                phys:SetVelocity(phys:GetVelocity() + dir * 330 * stompForceMult * mult * airLaunchMul)
            end

            -- Self-pushback: do not double it on dropkicks and never launch the kicker.
            -- Only apply a modest recoil, and skip it while ragdolled.
            if not IsValid(ply.FakeRagdoll) then
                local recoil = ply:GetAimVector() * -math.min(pushback:GetFloat(), 120)
                ply:SetVelocity(recoil)
            end

            if org then
                local run = math.max(ply:GetRunSpeed(), 1)
                local velNorm = math.min(velocity, run) / run
                local speedScore = math.max(staminaFrac, velNorm)
                local pitch = ply:EyeAngles().x
                local stompFactor = (pitch > 60 and 0.2) or (pitch > 35 and 0.4) or (pitch > 20 and 0.7) or 1
                local targetFactor = isliving and 0.3 or 1
                if org.rlegdislocation then
                    local painAdd = 10 + 20 * speedScore
                    if dropkicking then painAdd = painAdd + 8 end
                    org.painadd = (org.painadd or 0) + painAdd
                    local count = (org.rlegKickCount or 0) + 1
                    org.rlegKickCount = count
                    local base = math.max(speedScore - 0.7, 0)
                    local breakChance = math.Clamp(base * base * 0.2, 0, 1) * stompFactor * targetFactor * (0.5 + 0.2 * count)
                    if dropkicking then breakChance = breakChance * 2.0 end
                    breakChance = math.Clamp(breakChance, 0, 0.45)
                    if math.Rand(0,1) < breakChance then
                        org.rleg = 1
                        org.painadd = (org.painadd or 0) + 40
                    end
                else
                    local base = math.max(speedScore - 0.75, 0)
                    local chance = math.Clamp(base * base * 0.22, 0, 1) * stompFactor * targetFactor
                    if dropkicking then chance = chance * 2.0 end
                    chance = math.Clamp(chance, 0, 0.3)
                    if math.Rand(0,1) < chance then
                        org.rlegdislocation = true
                        org.rlegKickCount = 0
                    end
                end
            end

            if string.find(entclass, "button") then
                ent:Use(ply)
            elseif entclass == "func_breakable_surf" then
                ent:Fire("Shatter", "0.5 0.5 256")
            elseif doorkick:GetBool() and DoorClasses[(IsValid(ent:GetMoveParent()) and ent:GetMoveParent():GetClass()) or entclass] then
                local door = IsValid(ent:GetMoveParent()) and ent:GetMoveParent() or ent
                local class = door:GetClass()
                local slider = class == "func_door"
                if not ( (string.find(class, "func") and door:HasSpawnFlags(256+1024)) or (string.find(class, "prop") and not door:HasSpawnFlags(32768)) or doorkickany:GetBool() ) then return end
                ply.oldname = ply:GetName()
                ply:SetName("kickingpl" .. ply:EntIndex())

                if unlock:GetBool() and door:GetInternalVariable("m_bLocked") then
                    if math.Rand(0, 100) <= unlockchance:GetInt() then
                        door:SetSaveValue("m_bLocked", false)
                    end
                end

                if (blowdoorlocked:GetBool() or not door:GetInternalVariable("m_bLocked")) and (not slider or blowdoorsliding:GetBool()) and (blowdoorchance:GetBool() and math.Rand(0, 100) <= blowdoorchance:GetInt()) then
                    local prop = MFDoorBust(door, ent)
                    if prop then
                        prop:SetPhysicsAttacker(ply, 3)
                        prop:GetPhysicsObject():ApplyForceOffset(physcalc * blowdoorforce:GetFloat(), LerpVector(0.75,posCenter,prop:WorldSpaceCenter())+offvec)
                    end
                end

                local oldSpeed, oldDist = door:GetInternalVariable("m_flSpeed") or 100, door:GetInternalVariable("m_flDistance") and door:GetInternalVariable("m_flDistance") or 90
                local oldDirection = door:GetInternalVariable("opendir")
                local oldDmg = door:GetInternalVariable("dmg")
                local flags = door:GetSpawnFlags()

                if not (door:GetInternalVariable("m_toggle_state") == 0 or door:GetInternalVariable("m_eDoorState") == 2) and not door:GetInternalVariable("m_bLocked") then
                    sound.Play("MetalVent.ImpactHard", door:WorldSpaceCenter(), 80, math.random(90, 110), 1)
                    local snd = CreateSound(door, "mightyfoot.kickdoor")
                    snd:Play()
                    snd:FadeOut(not slider and 1 or 0)
                    door:SetKeyValue("speed", oldSpeed*5)
                    door:Fire("close", "kickingpl" .. ply:EntIndex())
                    if string.find(class, "func") then
                        if not door:GetNWBool("dooropened") then
                            door:Use(ply)
                            door:SetNWBool("dooropened", true)
                        end
                        if door:HasSpawnFlags(18) then
                            door:SetSaveValue("m_vecAngle2", door:HasSpawnFlags(2) and -door:GetInternalVariable("m_vecAngle2") or door:GetInternalVariable("m_vecAngle2"))
                            door:SetKeyValue("spawnflags", flags - (door:HasSpawnFlags(16) and 16 or 0))
                            timer.Simple(0.015, function()
                                door:SetKeyValue("spawnflags", flags)
                                door:SetSaveValue("m_vecAngle2", door:HasSpawnFlags(2) and -door:GetInternalVariable("m_vecAngle2") or door:GetInternalVariable("m_vecAngle2"))
                            end)
                        end
                        door:Fire("open", "kickingpl" .. ply:EntIndex())
                        door:SetKeyValue("speed", oldSpeed)
                    else
                        door:SetKeyValue("opendir", 0)
                        door:Fire("openawayfrom", "kickingpl" .. ply:EntIndex())
                        timer.Simple(((oldDist / oldSpeed)), function()
                            if not IsValid(door) then return end
                            door:SetKeyValue("spawnflags", flags)
                            door:SetKeyValue("speed", oldSpeed)
                            door:SetKeyValue("opendir", oldDirection)
                            if timer.Exists("MFDoorTimer"..door:EntIndex()) then return end
                            door.MFKickedDown = false
                        end)
                    end
                    door.MFKickedDown = true
                end

                if doordamage:GetBool() then
                    door:SetKeyValue("dmg", oldSpeed * 0.5)
                    timer.Simple(0.25, function()
                        if not IsValid(door) then return end
                        door:SetKeyValue("dmg", oldDmg or 0)
                    end)
                end
            end
        end
        ply:LagCompensation(false)
    end

    hook.Add( "AcceptInput", "MFBlockInput", function( ent, name, activator, caller, data )
        if DoorClasses[ent:GetClass()] and (activator:IsPlayer() or activator:IsNPC() or activator:IsNextBot()) and ent.MFKickedDown then
            return true
        end
    end )

    -- Door bust helper (preserved)
    function MFDoorBust(door, ent)
        local rety = door:GetClass() == "prop_door_rotating" and "returndelay" or "m_flWait"
        local object = door == ent and door or ent
        if IsValid(object:GetPhysicsObject()) then
            local pos = object:GetPos()
            local ang = object:GetAngles()
            local model = object:GetModel()
            local skin = object:GetSkin()
            local bg = object:GetBodygroup(1)
            local rendermode = object:GetRenderMode()
            local renderfx = object:GetRenderFX()
            local color = object:GetColor()
            local resettime = door:GetInternalVariable(rety)
            if resettime != -1 then
                door:SetSaveValue(rety, resettime + doorrespawntime:GetInt())
            end
            door:SetNotSolid(true)
            door:SetNoDraw(true)

            local prop = ents.Create("prop_physics_multiplayer")
            prop:SetPos(pos)
            prop:SetAngles(ang)
            prop:SetModel(model)
            prop:SetSkin(skin or 0)
            prop:SetBodygroup(1,bg or 0)
            prop:SetRenderMode(rendermode)
            prop:SetRenderFX(renderfx)
            prop:SetColor(color)
            prop:SetHealth(door:Health())
            if doorgib:GetBool() then
                prop:SetSaveValue("m_takedamage", 1)
                prop:SetMaxHealth(1)
                prop:SetHealth(1)
                if prop:GetInternalVariable("m_iszBreakableModel") != nil then
                    prop:SetSaveValue("m_iBreakableCount", doorgibcount:GetInt())
                    prop:SetSaveValue("m_iNumBreakableChunks", doorgibcount:GetInt())
                    prop:SetSaveValue("m_iszBreakableModel", "WoodChunks")
                end
                prop:PrecacheGibs()
                prop:Spawn()
                prop:Fire("SetHealth", 0)
            else
                for k, v in ipairs(door:GetChildren()) do
                    if not IsValid(v:GetModel()) then continue end
                    v:SetNotSolid(true)
                    v:SetNoDraw(true)
                    local extra = ents.Create("prop_dynamic")
                    extra:SetPos(v:GetPos())
                    extra:SetAngles(v:GetAngles())
                    extra:SetModel(v:GetModel())
                    extra:SetSkin(v:GetSkin() or 0)
                    extra:SetBodygroup(1,v:GetBodygroup(1) or 0)
                    extra:SetRenderMode(v:GetRenderMode())
                    extra:SetRenderFX(v:GetRenderFX())
                    extra:SetColor(v:GetColor())
                    extra:SetHealth(v:Health())
                    extra:Spawn()
                    extra:SetParent(prop)
                    extra:SetCollisionGroup(10)
                    extra:SetCollisionGroup(COLLISION_GROUP_WEAPON)
                    extra:PhysicsInit(SOLID_NONE)
                end
            end
            prop:PhysicsInit(SOLID_VPHYSICS)
            prop:SetModelScale(0.95, 0.1)
            prop:Activate()
            prop:SetModelScale(1, 1)
            local snd = CreateSound(prop, "Wood_Box.Break")
            snd:Play()
            snd:FadeOut(1)

            timer.Simple(0, function()
                if not IsValid(prop) then return end
                net.Start("MFDoorBust")
                net.WriteEntity(prop)
                net.Broadcast()
            end)

            timer.Create("MFDoorBust" .. door:EntIndex(), 2, 1, function()
                if not IsValid(prop) or not IsValid(prop:GetPhysicsObject()) then return end
                local phys = prop:GetPhysicsObject()
                prop:SetCollisionGroup(COLLISION_GROUP_WEAPON)
                phys:RecheckCollisionFilter()
            end)

            timer.Create("MFDoorTimer" .. door:EntIndex(), doorrespawntime:GetInt(), 1, function()
                if door:IsValid() then
                    door:SetSaveValue(rety, resettime)
                    for k, v in ipairs(table.Add({[1] = door}, door:GetChildren())) do
                        v:SetNoDraw(false)
                        v:SetRenderMode(2)
                        v:SetRenderFX(24)
                        timer.Simple(1, function()
                            if not v:IsValid() then return end
                            v:SetNotSolid(false)
                            v:SetRenderMode(rendermode)
                            v:SetColor(color)
                            v:SetRenderFX(renderfx)
                        end)
                    end
                    timer.Simple(1, function()
                        door.MFKickedDown = false
                    end)
                end
                if prop:IsValid() then
                    for k, v in ipairs(table.Add({[1] = prop}, prop:GetChildren())) do
                        v:SetRenderMode(2)
                        v:SetRenderFX(24)
                    end
                end

                SafeRemoveEntityDelayed(prop, 1)
            end)
            return IsValid(prop:GetPhysicsObject()) and prop
        end
    end

	-- Determine available animation variant and perform server-side third-person animation + damage handling
	local vt = file.Exists("wos/dynabase/registers/vuth_extendedanimations.lua", "LUA")
	local xd = file.Exists("models/xdreanims/m_anm_base.mdl", "GAME")
	local db = file.Exists("models/player/wiltos/anim_dynamic_pointer.mdl", "GAME")

	-- Default animation indices (basic GMod fallback)
	local anims = file.Exists("wos/dynabase/registers/vuth_extendedanimations.lua", "LUA")
	local anim1, anim2, anim3, anim4, anim5, anim6, anim7, anim8, anim9 = 1, 1, 1, 1, 1, 1, 1, 1, 1

	-- If WiltOS Extended Animations or Dynamic Base are detected, shift indices upward
	if vt and (xd or db) then
		anim1, anim2, anim3, anim4, anim5, anim6, anim7, anim8, anim9 = 2, 3, 4, 5, 6, 7, 8, 9, 10
	end


    function MightyFootEngaged(ply)
        if ply:GetObserverMode() ~= 0 then return end
        local mt = ply:GetMoveType()
        if mt == 10 or not ply:Alive() or ply:IsFrozen() or ply:InVehicle() then return false end
        local org = ply.organism
        if (org and (org.otrub or org.fake)) or IsValid(ply.FakeRagdoll) then return false end
        if (ply.fakecd and ply.fakecd > CurTime()) or (ply.lastFake and ply.lastFake > CurTime()) then return false end
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        local speed, fast = (1.0 * staminaFrac), kickfast:GetBool()
        local delay = 0.12 * (1 - staminaFrac)
        local rate = (fast and 0.7 or 1.4) / speed
        local ct, time = CurTime(), rate + delay
        local dropkicking = (not ply:OnGround() and ply:WaterLevel() < 2) and mt ~= MOVETYPE_LADDER and mt ~= MOVETYPE_NOCLIP
        if dropkicking then
            time = time * 1.5
        end
		local anim = anim1

		if anims then
			local pitch = ply:EyeAngles().x

			-- Prevent upward kicks (because how else im gonna animate this, first person body doesn't allow visible body past half your playermodel's height)
			if pitch < -10 then
				return false
			end

			-- Priority order (top-down)
			if dropkicking then
				if pitch > 60 then
					anim = anim6
				elseif pitch > 25 then
					anim = anim8
				else
					anim = anim2
				end
			elseif ply:Crouching() then
				if pitch > 50 then
					anim = anim5
				else
					anim = anim4
				end
			else
				if pitch > 60 then
					anim = anim3
				elseif pitch > 35 then
					anim = anim9
				elseif pitch > 20 then
					anim = anim7
				else
					anim = anim1
				end
			end
		end



		if ply.MFNextKick and ply.MFNextKick <= ct then
			ply.MFKickTime = ct
			ply.MFNextKick = ply.MFKickTime + time
            if org and org.stamina then
                local cost = 24
                org.stamina[1] = math.max((org.stamina[1] or 0) - cost, 0)
                if org.rlegdislocation then
                    org.painadd = (org.painadd or 0) + 8
                end
            end
			local wep = ply:GetActiveWeapon()

            -- Third-person animation. The gesture activities below
            -- (ACT_MP_*_MELEE) mostly do not exist on ZCity's player
            -- animations, so the kick usually played nothing. Ground kicks
            -- now play ZCity main's hg_kick sequences through the same
            -- PlayCustomAnims path (and InLegKick, which lowers the weapon,
            -- steadies movement and drives the cl_tpik fallback pose).
            -- Duration 1.8: main's kick moment is at cycle 0.33, which lands
            -- on MFHit's fixed 0.6s.
            local zcAnim
            if not dropkicking then
                local pitch = ply:EyeAngles().x
                local crouched = ply:Crouching() or ply:KeyDown(IN_DUCK)
                ply.hgStompRag = not crouched and hg.StompTarget and hg.StompTarget(ply) or nil
                if crouched then
                    zcAnim = "kick_pistol_base_crouch"
                elseif pitch > 60 or ply.hgStompRag then
                    zcAnim = "curbstomp_base"
                elseif pitch > 35 then
                    zcAnim = "kick_pistol_25_base"
                elseif pitch > 20 then
                    zcAnim = "kick_pistol_45_base"
                else
                    zcAnim = "kick_pistol_base"
                end
                if (ply:LookupSequence(zcAnim) or -1) < 0 then zcAnim = nil end
            end
            if zcAnim and ply.PlayCustomAnims then
                -- 1:1 with Z-City main's PLAYER:LegAttack: same speed and
                -- stamina scaling, same foley / step-back / view punch / shove
                -- at the same cycles. The hit itself is still MFHit (doors,
                -- props, disarm), fired at main's kick moment (cycle 0.33).
                local frac = (org and org.stamina and org.stamina.max and org.stamina[1]) and math.Clamp(org.stamina[1] / org.stamina.max, 0, 1) or 1
                local speedmul = 2 - frac
                local dur, stopAdjust = 1.5 * speedmul, 0.3 * speedmul
                ply:EmitSound("player/clothes_generic_foley_0" .. math.random(1, 5) .. ".wav", 65)
                if hg.PickKickStyle then hg.PickKickStyle(ply, zcAnim) end
                ply:PlayCustomAnims(zcAnim, true, dur, true, stopAdjust, {
                    [0.12] = function(p)
                        if hg.GetCurrentCharacter(p):IsRagdoll() then return end
                        if not p:IsOnGround() then p:PlayCustomAnims("") return end
                        local ang = p:EyeAngles() ang[1] = 0
                        local rp = p:GetPos() + p:OBBCenter()
                        local tr = util.TraceLine({ start = rp, endpos = rp + ang:Forward() * 32, filter = { hg.GetCurrentCharacter(p), p } })
                        if tr.Hit then p:SetVelocity(ang:Forward() * -300) end
                    end,
                    [0.21] = function(p)
                        if hg.GetCurrentCharacter(p):IsRagdoll() then return end
                        if not p:IsOnGround() then p:PlayCustomAnims("") return end
                        local ang = p:EyeAngles()
                        if (ang[1] > 55 or IsValid(p.hgStompRag)) and not (p:KeyDown(IN_DUCK) or p:Crouching()) then
                            p:ViewPunch(Angle(2, -1, 1))
                            return
                        end
                        p:ViewPunch(Angle(-2, 1, -1))
                        ang[1] = 0
                        local rp = p:GetPos() + p:OBBCenter()
                        local tr = util.TraceLine({ start = rp, endpos = rp + ang:Forward() * 72, filter = { hg.GetCurrentCharacter(p), p } })
                        if tr.Hit then p:SetVelocity(ang:Forward() * -150) end
                    end,
                    [0.33] = function(p)
                        if hg.GetCurrentCharacter(p):IsRagdoll() then return end
                        p:EmitSound("player/shove_0" .. math.random(1, 5) .. ".wav", 65)
                    end,
                })
                ply.InLegKick = ct + dur - stopAdjust
                ply:SetNWFloat("InLegKick", ct + dur - stopAdjust)
                ply.MFNextKick = ct + dur - stopAdjust
                timer.Simple(dur * 0.33, function()
                    if not IsValid(ply) or not ply:Alive() then return end
                    if IsValid(ply.FakeRagdoll) or not ply:IsOnGround() then return end
                    MFHit(ply)
                end)
                return
            else
                ply:DoCustomAnimEvent(PLAYERANIMEVENT_ATTACK_GRENADE, 670 + anim)
            end
            if kickholster:GetBool() then
                ply:SetActiveWeapon(NULL)
            end

            timer.Simple(0.3 / speed, function()
                if not IsValid(ply) or not ply:Alive() then return end
                ply:ViewPunch(Angle(-10, math.Rand(-2, 2), 0) * viewpunchscale:GetFloat())
                ply:EmitSound("mightyfoot.fire")
            end)

            timer.Simple(0.6, function()
                if not IsValid(ply) or not ply:Alive() then return end
                MFHit(ply)
                if kickholster:GetBool() and IsValid(wep) then
                    ply:SelectWeapon(wep)
                end
            end, ply)
        end
    end

    net.Receive("EngageMF", function(l,ply) MightyFootEngaged(ply) end)

    function MFInitState(ply)
        local time = 0.3
        ply.MFKickTime = 0
        ply.MFNextKick = ply.MFKickTime + time
    end

    hook.Add("PlayerSpawn", "MFInitState", MFInitState)
    hook.Add("PlayerDeath", "MFInitState", MFInitState)

    hook.Add("PostEntityTakeDamage", "CATMFDamageModifiers", function(ent, dinfo, took)
        if not (IsValid(ent) and ((!took and dinfo:GetDamage() == 0) or took) and dinfo:GetDamageCustom() == 67 and ent.GetActiveWeapon) then return end
        if (ent:IsPlayer() and disarmply:GetBool() or (ent:IsNPC() or ent:IsNextBot()) and disarmnpc:GetBool()) and IsValid(ent:GetActiveWeapon()) then
            ent:DropWeapon()
        end
    end)
end

-- Gesture handling for third-person animations (shared)
local anims_table = {
    ACT_GMOD_GESTURE_MELEE_SHOVE_2HAND,
    ACT_MP_STAND_MELEE,
    ACT_MP_JUMP_MELEE,
    ACT_MP_ATTACK_STAND_MELEE_SECONDARY,
    ACT_MP_CROUCH_MELEE,
	ACT_MP_ATTACK_CROUCH_MELEE_SECONDARY,
	ACT_MP_ATTACK_SWIM_MELEE,
	ACT_MP_RUN_MELEE,
	ACT_MP_JUMP_LAND_MELEE,
	ACT_MP_WALK_MELEE
}

hook.Add("PlayerSwitchWeapon", "MFEngaged_SwitchBlock", function(ply, old, new)
    if not kickholster:GetBool() then return end
    local org = ply.organism
    local staminaFrac = 1
    if org and org.stamina and org.stamina.max and org.stamina[1] then
        staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
    end
    local ct, speed = CurTime(), 0.3 / math.max(staminaFrac, 0.0001)
    if ply.MFKickTime and ply.MFKickTime + speed > ct then
        return true
    end
end)


hook.Add("DoAnimationEvent", "MFEngaged_DoAnim", function(ply, event, data)
    if event == PLAYERANIMEVENT_ATTACK_GRENADE and (data >= 671 and data <= 681) then
        local anim = anims_table[data-670]
        ply:AnimRestartGesture(GESTURE_SLOT_GRENADE, anim, true)
        local org = ply.organism
        local staminaFrac = 1
        if org and org.stamina and org.stamina.max and org.stamina[1] then
            staminaFrac = math.Clamp(org.stamina[1] / org.stamina.max, 0.25, 1)
        end
        ply:SetLayerDuration(GESTURE_SLOT_GRENADE, 1.2 / math.max((1.0 * staminaFrac), 0.0001))
        return ACT_INVALID
    end
end)
