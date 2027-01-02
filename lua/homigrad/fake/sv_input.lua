local cooldown = 0.5

local function ToggleFake(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return end
	if not ply:Alive() then return end
	-- fractured: the key during a stumble lets go of it (hg_stumble.lua)
	if hg.FakeDoubleStumble and hg.FakeDoubleStumble(ply) then return end
	if ply.fakecd and ply.fakecd > CurTime() then return end
	if ply:IsFlagSet( FL_FROZEN ) then return end
	--ply.fakecd = CurTime() + cooldown
	if not IsValid(ply.FakeRagdoll) then
		ply.hgVoluntaryFakeAt = CurTime() -- going down on purpose never stumbles
		ply.hgOwnFakeAt = CurTime() -- (hg.StaysUp)
		hg.Fake(ply)
	elseif hg.InGetup and hg.InGetup(ply) then
		hg.GetupHurry(ply) -- on the way up already: faster
	else
		-- Stand-up animation (sv_getup.lua). If it cannot start (in the air,
		-- leaning on a wall, model missing, hg_getup_anim 0, ...) fall back to
		-- the stock Z-City exit below.
		if hg.PlayGetupAnim and hg.GetupAnimEnabled and hg.GetupAnimEnabled() and not ply:InVehicle() then
			local ok, started = pcall(hg.PlayGetupAnim, ply)
			if not ok then
				print("[GetupAnim] error: " .. tostring(started))
			elseif started then
				return
			end
			-- Not started: hg.FakeUp re-runs every "Should Fake Up" blocker,
			-- so the fallback cannot bypass one, and it gives the reason.
		end

		local stood = hg.FakeUp(ply)
		-- (people hammer this key now: not a line for every press)
		if not stood and IsValid(ply) and (ply.hgNoStandSaid or 0) < CurTime() then
			ply.hgNoStandSaid = CurTime() + 2
			local org = ply.organism
			if org and org.otrub then
				ply:ChatPrint("[Fake] You are unconscious.")
			elseif ply:InVehicle() then
				ply:ChatPrint("[Fake] Exit the vehicle first.")
			else
				ply:ChatPrint("[Fake] You cannot stand right now.")
			end
		end
	end
end

concommand.Add("fake", ToggleFake)

util.AddNetworkString("HG_FakeToggle")
net.Receive("HG_FakeToggle", function(_, ply)
	ToggleFake(ply)
end)


hook.Add("PlayerInitialSpawn", "PlayerColideCallback", function(ply) ply:AddCallback("PhysicsCollide", function(phys, data) hook.Run("PlayerCollide", ply, data.HitEntity, data) end) end)
hook.Add("PlayerCollide", "Fake", function(ply, ent, data)
	if (not ent:IsPlayerHolding()) and data.Speed > math.max(700 - ent:GetPhysicsObject():GetMass(), 200) and ent:GetPhysicsObject():GetMass() > 20 and ent:GetClass() ~= "prop_ragdoll" and ent:GetPhysicsObject():GetVelocity():Length() > 50 then		--[[local d = DamageInfo()
		d:SetDamageType(DMG_CRUSH)
		d:SetAttacker(data.HitEntity)
		d:SetDamage(data.Speed / 40)
		ply:TakeDamageInfo(d)]]
		--
		timer.Simple(0,function()
			hg.LightStunPlayer(ply, 2)
		end)
	end
end)

-- Landing on the feet from too high. The legs take it first, then the back, and from
-- high enough the rest. (A body that falls lying down is hurt by its own hits:
-- organism/tier_1/sv_input.lua.)
--   hg_falldamage 1    how much of it, 0 is none
local cvFall = CreateConVar("hg_falldamage", "1", {FCVAR_ARCHIVE, FCVAR_NOTIFY}, "Damage from landing on your feet, 0 is none", 0, 5)
local FALL_SAFE, FALL_DEAD = 470, 1080 -- units/s: about 3.5 and 18 metres

function hg.FallDamage(ply, speed)
	local org, mul = ply.organism, cvFall:GetFloat()
	if not org or org.godmode or ply:HasGodMode() or not ply:Alive() or ply.zcNoFall or speed <= FALL_SAFE or mul <= 0 then return end
	local list = hg.organism.input_list
	local k = (speed - FALL_SAFE) / (FALL_DEAD - FALL_SAFE)

	local info = DamageInfo()
	info:SetDamageType(DMG_FALL)
	info:SetDamage(100 * k)
	info:SetAttacker(game.GetWorld())
	info:SetInflictor(game.GetWorld())
	info:SetDamagePosition(ply:GetPos())
	info:SetDamageForce(Vector(0, 0, -speed))

	-- never both legs the same: one always lands first
	local first = math.random(2) == 1
	local leg = (0.12 + k * 1.5) * mul
	list[first and "llegup" or "rlegup"](org, 1, leg * math.Rand(0.95, 1.25), info)
	list[first and "rlegup" or "llegup"](org, 1, leg * math.Rand(0.5, 0.95), info)
	org.painadd = org.painadd + (6 + 40 * k) * mul
	org.shock = org.shock + 22 * k * mul
	ply:AddNaturalAdrenaline(math.min(k * 1.5, 2))

	if k > 0.45 then
		list.pelvis(org, 1, k * 1.1 * mul, info)
		list.spine1(org, 1, (k - 0.3) * math.Rand(0.3, 1.6) * mul, info)
		org.internalBleed = org.internalBleed + (k - 0.45) * 7 * mul
	end
	if k > 0.8 then
		list.chest(org, 1, k * 1.4 * mul, info)
		list.skull(org, 1, (k - 0.55) * math.Rand(1.5, 5) * mul, info)
		org.consciousness = math.max(org.consciousness - (k - 0.5) * mul, 0)
		org.needotrub = true
	end
	if k >= 1 and k * mul >= 1 then
		org.brain = math.min((org.brain or 0) + (k - 0.4) * mul, 1)
		if k * mul > 1.15 then timer.Simple(0, function() if IsValid(ply) and ply:Alive() and ply.organism == org then ply:Kill() end end) end
	end
	ply:EmitSound("physics/body/body_medium_impact_hard" .. math.random(6) .. ".wav", 70, math.random(90, 100), math.min(0.45 + k, 1))
	hook.Run("Org Think Call", ply, org)
	ply.fullsend = true
	hg.send_organism(org, ply)
end

hook.Add("OnPlayerHitGround","fallStun",function(ply,inwater,onfloater,speed)
	if IsValid(ply.FakeRagdoll) then return true end
	local tr = {}
	tr.start = ply:GetPos()
	tr.endpos = ply:GetPos() - vector_up * 2
	tr.filter = ply
	local bottom, top = ply:GetHull()
	bottom[3] = bottom[3] - 5
	tr.mins = bottom
	tr.maxs = top

	tr = util.TraceHull(tr)

	-- (or somebody who jumped to land hard: modes/beatdown)
	if ply:IsBerserk() or ply.bdAct then
		return
	end

	if ply.GetPlayerClass and ply:GetPlayerClass() and ply:GetPlayerClass().FallDmgFunc then
		ply:PlayerClassEvent("FallDmgFunc", speed, tr)

		return
	end

	if (ply.PlayerClassName == "furry" and speed > 350 or speed > 250) and tr.Entity:IsPlayer() then
		hg.drop(tr.Entity)
		hg.LightStunPlayer(tr.Entity,2)
		--tr.Entity:TakeDamage(speed / 5,ply,ply)
	end

	-- someone or something soft under the feet takes half of it
	if not inwater then hg.FallDamage(ply, tr.Entity:IsPlayer() and speed * 0.75 or speed) end
	if speed > 600 and not inwater then
		hg.LightStunPlayer(ply, 2)
	end
end)

concommand.Add("force_fake", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	ply = Player(tonumber(args[1]))
	if not IsValid(ply.FakeRagdoll) then
		hg.Fake(ply)
	else
		hg.StandUp(ply)
	end
end)