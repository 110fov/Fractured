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
		hg.Fake(ply)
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
		if not stood and IsValid(ply) then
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

	if ply:IsBerserk() then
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

	if speed > 600 then
		hg.LightStunPlayer(ply,2)
	end
end)

concommand.Add("force_fake", function(ply, cmd, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	ply = Player(tonumber(args[1]))
	if not IsValid(ply.FakeRagdoll) then
		hg.Fake(ply)
	else
		hg.FakeUp(ply)
	end
end)