local Angle, Vector, AngleRand, VectorRand, math, hook, util, game = Angle, Vector, AngleRand, VectorRand, math, hook, util, game
--\\ Inertia & stuff
	--\\ Antibhop accelerate (not used anyway)
		--[[hook.Add("OnPlayerHitGround", "Movement", function(ply, inWater, onFloater, speed)
			local vel = ply:GetVelocity()

			if (ply.MovementInertia and vel:LengthSqr() > 10000) then
				ply.MovementInertia = ply.MovementInertia + (vel / vel:Length() * math.abs(vel[3])) * 0.75
			end
		end)]]
	--//

	--\\ Side movement calculation
		local function calc_vector2d_angle(vector)
			return math.deg(math.atan2(vector.y, vector.x))
		end

		local function calc_forward_side_moves(inertia, ply_angles)
			local ply_angle = ply_angles.y
			local inertia_angle = calc_vector2d_angle(inertia)
			local angdiff = math.AngleDifference(inertia_angle, ply_angle)

			return math.cos(math.rad(angdiff)), -math.sin(math.rad(angdiff))
		end

		local function calc_forward_side_moves_to_vector2d(fm, sm, ply_angles)
			local ply_angle = ply_angles.y
			--ply_angle = ply_angle + (CLIENT and offsetView[2] or 0)

			local vec = Vector(fm * math.cos(math.rad(ply_angle)) - sm * math.cos(math.rad(ply_angle + 90)), fm * math.sin(math.rad(ply_angle)) - sm * math.sin(math.rad(ply_angle + 90)), 0)

			return vec:GetNormalized()
		end

		local function approach_vector(vector_from, vector_to, change)
			return Vector(math.Approach(vector_from.x, vector_to.x, change), math.Approach(vector_from.y, vector_to.y, change), math.Approach(vector_from.z, vector_to.z, change))
		end

		local function approach_vector_smooth(vector_from, vector_to, lerp)
			return Vector(Lerp(lerp, vector_from.x, vector_to.x), Lerp(lerp, vector_from.y, vector_to.y), Lerp(lerp, vector_from.z, vector_to.z))
		end

		hg.approach_vector = approach_vector
	--//

	local hg_movement_stamina_debuff = CreateConVar("hg_movement_stamina_debuff", "0.3", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Multiply movement debuff when having low stamina", 0, 1)
	local hg_inertiamul = CreateConVar("hg_inertiamul", "1", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Multiply inertia for player movement", 0.01, 5)
	local hg_inertiaenabled = CreateConVar("hg_inertiaenabled", "0", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Enable inertia", 0, 1)
	local hg_divejump = CreateConVar("hg_divejump", "0", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Toggle dive jumps on crouch jump", 0, 1)
	local hg_movement_speed_gain_mul = CreateConVar("hg_movement_speed_gain_mul", "1", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Multiply speed gain", 0.01, 5)
	local hg_movement_speed_lose_mul = CreateConVar("hg_movement_speed_lose_mul", "1", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Multiply speed lose", 0.01, 5)
	local hg_movement_backsprint_scale = CreateConVar("hg_movement_backsprint_scale", "0.5", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Backwards sprint speed as a fraction of forward sprint speed (0 disables sprinting backwards)", 0, 1)
	local hg_movement_weightmul_mul = CreateConVar("hg_movement_weightmul_mul", "1", {FCVAR_REPLICATED,FCVAR_ARCHIVE,FCVAR_NOTIFY}, "Multiply speed lose", 0.01, 5)

	local vomitVPAng, vecZero = Angle(1, 0, 0), Vector()
	hook.Add("SetupMove", "HG(StartCommand)", function(ply, mv, cmd)
		local tab = ply:GetTable() -- (ply.x goes through a function every time)
		local lastStart = tab.LastStartCommand
		--\\ DeltaTime
			tab.LastStartCommand = tab.LastStartCommand or SysTime()
			local delta_time = SysTime() - tab.LastStartCommand--FrameTime()
			tab.LastStartCommand = SysTime()
		--//

		if(not IsValid(ply) or not ply:Alive())then
			return
		end

		local org = tab.organism

		if( ( not org ) or ( not org.brain ) )then
			return
		end

		-- Just stood up: the client still shows the old body for a moment, but the
		-- legs are theirs again. They used to be held (and ducked) until it was gone.
		local upFor = CurTime() - ply:GetNWFloat("hgUpAt", -10)
		local risen = upFor >= 0 and upFor < 1
		if IsValid(tab.FakeRagdoll) and !hg.RagdollCombatInUse(ply) and not (CLIENT and risen and tab.FakeRagdoll == tab.hgUpBody) then
			cmd:SetForwardMove(0)
			cmd:SetSideMove(0)

			mv:SetForwardSpeed(0)
			mv:SetSideSpeed(0)

			cmd:RemoveKey(IN_JUMP)
			mv:RemoveKey(IN_JUMP)

			-- (a bot keeps its command from one tick to the next: it would stay crouched for good)
			if not ply:IsBot() then cmd:AddKey(IN_DUCK) end
			mv:AddKey(IN_DUCK)

			if tab.MovementInertia then
				tab.MovementInertia:Zero()
			end

			-- Lying there their feet carry them nowhere: how fast they could walk is worked out on every
			-- fourth tick, over the time of all four. (Not with a hurt brain, that presses keys by itself)
			if SERVER and org.brain <= 0.05 then
				local n = (tab.hgLieTick or 0) + 1
				tab.hgLieTick = n
				if n % 4 ~= 0 then tab.LastStartCommand = lastStart return end
			end
		end

		if (ply:GetMoveType() == MOVETYPE_NOCLIP) then
			hook.Run("HG_MovementCalc", vecZero, 0, 1, ply, cmd, mv)
			hook.Run("HG_MovementCalc_2", {1}, ply, cmd, mv)

			return
		end

		if(ply:InVehicle())then
			return
		end

		-- Sprinting backwards is allowed, but at hg_movement_backsprint_scale of
		-- the forward sprint speed (see the back running debuff below).
		local backsprint_mul = hg_movement_backsprint_scale:GetFloat()
		local crouching = ply:Crouching()
		local fast = ply:KeyDown(IN_SPEED) and not crouching
		local back, ahead = fast and ply:KeyDown(IN_BACK), fast and ply:KeyDown(IN_FORWARD)
		local back_sprinting = backsprint_mul > 0 and back and not ahead
		local runnin = fast and (ahead or back_sprinting)

		--[[if runnin then
			mv:SetSideSpeed(0) --meh
			cmd:SetSideMove(0)
			cmd:RemoveKey(IN_BACK)
		end]]

		if backsprint_mul <= 0 and back and not IsValid(tab.FakeRagdoll) then
			cmd:RemoveKey(IN_SPEED)
		end

		local wep = ply:GetActiveWeapon()
		local vel = ply:GetVelocity()
		local velLen = vel:Length()
		local fm = cmd:GetForwardMove() * (org.brain and org.brain > 0.1 and math.sin(CurTime() / 2) or 1)
		local sm = cmd:GetSideMove() * (org.brain and org.brain > 0.1 and math.sin(CurTime() / 2) or 1)

		local slow_walking = ply:KeyDown(IN_WALK)
		local aiming = ply:KeyDown(IN_ATTACK2) and wep and IsValid(wep) and ishgweapon(wep)
		local walk_speed = ply:GetWalkSpeed()
		local slow_walk_speed = ply:GetSlowWalkSpeed()
		local crouch_walk_speed = ply:GetCrouchedWalkSpeed()
		local weightmul = hg.CalculateWeight(ply, 140)
		local rag = hg.GetCurrentCharacter(ply)
		tab.weightmul = weightmul
		weightmul = math.max(weightmul > 0.9 and 1 or weightmul / 0.9, 0.1)

		--\\ Experimental pz-like sprint code
			--[[ply:SetRunSpeed((IsValid(wep) and wep ~= NULL and wep:GetClass() == "weapon_hands_sh" and slow_walking) and 390 or 230)
			if IsValid(wep) and wep ~= NULL and wep:GetClass() == "weapon_hands_sh" and runnin and slow_walking then
				mv:SetSideSpeed(0)
				cmd:SetSideMove(0)
				cmd:RemoveKey(IN_BACK)
			end]]
		--//

		--ply:SetRunSpeed(350)

		if ply:GetNWBool("TauntHolsterWeapons", false) then
			if IsValid(ply:GetWeapon("weapon_hands_sh")) then
				cmd:SelectWeapon(ply:GetWeapon("weapon_hands_sh"))
				if SERVER then ply:SelectWeapon(ply:GetWeapon("weapon_hands_sh")) end
			end
		end

		if org.brain and org.brain > 0.05 then
			local brainadjust = org.brain > 0.05 and math.Clamp(((org.brain - 0.05) * math.sin(CurTime() + 10) * 20), -2, 2) or 0

			if brainadjust > 1 then
				local in_jump = cmd:KeyDown(IN_JUMP)

				if in_jump then
					cmd:RemoveKey(IN_JUMP)
					cmd:AddKey(IN_DUCK)
					mv:RemoveKey(IN_JUMP)
					mv:AddKey(IN_DUCK)
				end
			end

			if brainadjust < -1 then
				local in_duck = cmd:KeyDown(IN_DUCK)

				if in_duck then
					cmd:RemoveKey(IN_DUCK)
					cmd:AddKey(IN_JUMP)
					mv:RemoveKey(IN_DUCK)
					mv:AddKey(IN_JUMP)
				end
			end
		end

		local vomiting = ply:GetNetVar("vomiting", 0)
		if vomiting > CurTime() then
			if not ply:IsBot() then cmd:AddKey(IN_DUCK) end
			mv:AddKey(IN_DUCK)
			if ply == lply then ViewPunch(vomitVPAng) end
		end

		--\\ Running
		tab.CurrentSpeed = tab.CurrentSpeed or walk_speed
		tab.CurrentFrictionMul = tab.CurrentFrictionMul or 1
		tab.FrictionGainMul = 0.01
		tab.FrictionLoseMul = 0.2

		tab.SpeedGainMul = 240 * weightmul * (tab.organism.superfighter and 5 or 1) * (ply:GetNWInt("SpeedGainClassMul", 1) or 1)
		tab.SpeedGainMul = tab.SpeedGainMul * hg_movement_speed_gain_mul:GetFloat()

		tab.SpeedLoseMul = 10000
		tab.SpeedLoseMul = tab.SpeedLoseMul * hg_movement_speed_lose_mul:GetFloat()

		tab.SpeedSharpLoseMul = 0.007
		tab.InertiaBlend = 2000 * weightmul * (tab.organism.superfighter and 100 or 1)
		tab.DuckingSlowdown = tab.DuckingSlowdown or 0
		-- tab.InertiaBlend = 15 * weightmul * tab.CurrentFrictionMul
		local inertia_blend_mul = 1

		if(velLen <= slow_walk_speed)then
			inertia_blend_mul = 1
		end

		--[[
		if tab.WasDucking and not ply:KeyDown(IN_DUCK) then
			tab.WasDucking = false
			tab.DuckingSlowdown = math.Approach(tab.DuckingSlowdown,5,delta_time * 5000)
		end

		ply:SetDuckSpeed(0.4 * (5 - tab.DuckingSlowdown) / 5)
		ply:SetUnDuckSpeed(0.4 * (5 - tab.DuckingSlowdown) / 5)

		tab.WasDucking = ply:KeyDown(IN_DUCK)
		tab.DuckingSlowdown = math.Approach(tab.DuckingSlowdown,0,-delta_time * 1)
		--]]

		tab.InertiaBlend = tab.InertiaBlend * inertia_blend_mul

		hook.Run("HG_MovementCalc", vel, velLen, weightmul, ply, cmd, mv)

		local mul = {(tab.move or tab.CurrentSpeed) / ply:GetRunSpeed()}

		hook.Run("HG_MovementCalc_2", mul, ply, cmd, mv)

		mul = mul[1]

		if mul <= 0.01 then
			mul = 0.01
		end

		mul = mul * (ply:GetNWBool("TauntStopMoving", false) and 0.01 or 1)

		if(runnin and velLen >= 10)then
			tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, (tab.move or ply:GetRunSpeed()) * mul, delta_time * tab.SpeedGainMul)
		else
			if(crouching)then
				tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, crouch_walk_speed * mul, delta_time * tab.SpeedLoseMul)
			elseif(slow_walking)then
				tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, slow_walk_speed * mul, delta_time * tab.SpeedLoseMul)
			elseif(aiming)then
				tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, slow_walk_speed * mul, delta_time * tab.SpeedLoseMul)
			else
				tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, walk_speed * mul, delta_time * tab.SpeedLoseMul)
			end
		end
		--//

		--\\ Speed acceleration & deceleration
		tab.LastVelocity = tab.LastVelocity or vel
		tab.LastVelocityLen = tab.LastVelocityLen or velLen
		local vel1 = velLen
		local vel2 = tab.LastVelocityLen

		if(vel1 == 0)then
			vel1 = 1
		end

		if(vel2 == 0)then
			vel2 = 1
		end

		local change = math.abs(math.AngleDifference(calc_vector2d_angle(tab.LastVelocity), calc_vector2d_angle(vel))) // * (SERVER and 0 or 5)

		if tab.LastVelocity == vel and tab.LastChangeVelocity then // this is so bullshit but it works
			change = tab.LastChangeVelocity
		end

		local change_mul = math.abs(tab.CurrentSpeed - slow_walk_speed)

		tab.LastChangeVelocity = change
		tab.CurrentSpeed = math.Approach(tab.CurrentSpeed, slow_walk_speed * mul, delta_time * change * change_mul * tab.SpeedSharpLoseMul * 0.25 * 200)
		tab.LastVelocity = vel
		tab.LastVelocityLen = velLen
		--//

		local speed = tab.CurrentSpeed
		-- the first steps after getting up pick up speed instead of starting at once
		if risen then
			local pick = math.min(upFor / 0.6, 1)
			speed = speed * (0.45 + 0.55 * pick * pick * (3 - 2 * pick))
		end
		--\\ Inertia
		local ply_angles = cmd:GetViewAngles()

		tab.MovementInertia = tab.MovementInertia or vel

		--\\ Side & back running debuffs
			fm = fm / math.abs(fm ~= 0 and fm or 1)
			sm = sm / math.abs(sm ~= 0 and sm or 1)
			local movement_penalty = math.abs(sm * 1.2)

			if(movement_penalty == 0)then
				movement_penalty = 1
			end

			if(fm < 0)then
				movement_penalty = math.max(movement_penalty, 1.3)
				-- Backwards sprint: cap at the configured fraction of a forward sprint.
				if back_sprinting then
					movement_penalty = math.max(movement_penalty, 1 / backsprint_mul)
				end
			end

			--if(CLIENT)then
				speed = speed / movement_penalty
			--end
		--//

		local inertia_to = calc_forward_side_moves_to_vector2d(fm, sm, ply_angles) * speed
		--\\ Air & water walking debuffs
			local water_level = ply:WaterLevel()

			if((not ply:OnGround()) and (water_level < 1))then
				if(fm ~= 0 or sm ~=0)then
					local start_pos = ply:GetPos()
					local trace_data = {
						start = start_pos,
						endpos = start_pos + inertia_to / speed * 50,
						filter = ply
					}

					if(util.TraceLine(trace_data).Hit)then
						movement_penalty = 1
					else
						movement_penalty = 5
					end

					--if(CLIENT)then
						speed = speed / movement_penalty
					--end

					inertia_to = calc_forward_side_moves_to_vector2d(fm, sm, ply_angles) * speed
				end
			end
		--//

		--\\ Friction
			local consciousness = 1

			if tab.organism and tab.organism.consciousness then
				consciousness = consciousness * tab.organism.consciousness
				consciousness = consciousness * math.Clamp(tab.organism.blood / 4000, 0.5, 1)
			end

			local consmul = math.Clamp(((consciousness - 1) * 4 + 1), 0.1, 1)

			//if(water_level > 0)then
			//	tab.CurrentFrictionMul = math.Approach(tab.CurrentFrictionMul, 0.2, delta_time * tab.FrictionLoseMul * water_level)
			//else
				// tab.CurrentFrictionMul = math.Approach(tab.CurrentFrictionMul, consmul, delta_time * tab.FrictionGainMul * (consmul < tab.CurrentFrictionMul and 100 or 10))
			//end

			tab.CurrentFrictionMul = 0.5 / hg_inertiamul:GetFloat()
			tab.InertiaBlend = tab.InertiaBlend * tab.CurrentFrictionMul

			-- local new_inertia = LerpVector(0.5^(delta_time * tab.InertiaBlend), tab.MovementInertia, inertia_to)
			-- local new_inertia = LerpVector(1 - 0.5^(delta_time * tab.InertiaBlend), tab.MovementInertia, inertia_to)
			//local new_inertia = approach_vector(tab.MovementInertia, inertia_to, 1000)//SERVER and delta_time * tab.InertiaBlend * ply:Ping() / 100 or delta_time * tab.InertiaBlend)
			//local new_inertia = approach_vector_smooth(tab.MovementInertia, inertia_to, hg.lerpFrameTime2(0.075, delta_time))
			if !ply:OnGround() then
				tab.MovementInertia = tab.LastVelocity	
			end

			local new_inertia = approach_vector(tab.MovementInertia, inertia_to, delta_time * tab.InertiaBlend)

			tab.MovementInertia = new_inertia

			local inertia_len = math.sqrt(tab.MovementInertia.x * tab.MovementInertia.x + tab.MovementInertia.y * tab.MovementInertia.y)

			/*if (SERVER or (tab.huy or 0) < SysTime()) and inertia_len > 10 then
				if CLIENT then tab.huy = SysTime() + engine.ServerFrameTime() end
				print(new_inertia, inertia_to)
			end*/

			local forward_move, side_move = calc_forward_side_moves(tab.MovementInertia, ply_angles)

			if(CLIENT)then
				tab.MovementInertiaAddView = tab.MovementInertiaAddView or Angle(0,0,0)
				tab.MovementInertiaAddView.r = tab.MovementInertiaAddView.r + side_move * delta_time * inertia_len * 0.03
				tab.MovementInertiaAddView.p = tab.MovementInertiaAddView.p + math.abs(side_move) * delta_time * inertia_len * 0.01
			end
		--//

		local move = ply:GetRunSpeed() * 1.1
		local k = 1 * math.min(weightmul / hg_movement_weightmul_mul:GetFloat(), 1)
		k = k * math.Clamp(consmul, 0.7, 1)
		k = k * math.Clamp((org.temperature and (1 - (org.temperature - 38) * 0.25) or 1), 0.5, 1)
		k = k * math.Clamp((org.temperature and ((org.temperature - 35) * 0.25 + 1) or 1), 0.5, 1)
		k = k * math.Clamp(math.Round((org.stamina and org.stamina[1] or 180), 0) / 120, hg_movement_stamina_debuff:GetFloat(), 1)
		k = k * math.Clamp(5 / ((org.immobilization or 0) + 1), 0.45, 1)
		k = k * math.Clamp((org.blood or 0) / 5000, 0, 1)
		k = k * math.Clamp(10 / ((org.shock or 0) + 1), 0.45, 1)
		k = k * (math.min(math.Round((org.adrenaline or 0), 1) / 24, 0.3) + 1)
		k = k * math.Clamp((org.lleg and org.lleg >= 0.5 and math.max(1 - org.lleg, 0.6) or 1) * (org.lleg and org.rleg >= 0.5 and math.max(1 - org.rleg, 0.6) or 1) * ((org.analgesia * 1 + 1)), 0, 1)
		k = k * (org.llegdislocation and 0.75 or 1) * (org.rlegdislocation and 0.75 or 1)
		k = k * (org.pelvis == 1 and 0.4 or 1)
		local carry = ply:GetNetVar("carryent")
		if not IsValid(carry) then carry = ply:GetNetVar("carryent2") end
		k = k * (IsValid(carry) and math.Clamp(50 / math.max(ply:GetNetVar("carrymass", 0) + ply:GetNetVar("carrymass2", 0), 1), 0.5, 1) or 1)
		k = k * math.Clamp(20 / ((org.pain or 0) + 1), 0.01, 1)
		//k = k * (ishgweapon(wep) and not wep:IsPistolHoldType() and not wep:ReadyStance() and 0.75 or 1)

		local slwdwn = ply:GetNetVar("slowDown", 0)
		if(slwdwn > 0)then
			//if(SERVER)then
				//ply:SetNetVar("slowDown", math.Approach(slwdwn, 0, delta_time * 250))
			//end
			k = k * math.Clamp((250 - slwdwn) / 250, 0.75, 1)
		end

		k = math.max(k, 20 / 200)

		if vomiting > (CurTime() - 3) then
			k = k * 0.25
		end

		local ent = carry

		if SERVER and inertia_len > 5 and runnin then
			local mul = math.Clamp(inertia_len / 200, 0.5, 1) * 5 * (ply:Crouching() and 0.01 or 1)
			if ply == rag then
				if org.pelvis == 1 then
					org.painadd = org.painadd + FrameTime() * mul
				end
				if (org.lleg == 1) or org.llegdislocation then
					org.painadd = org.painadd + FrameTime() * mul
				end

				if (org.rleg == 1) or org.rlegdislocation then
					org.painadd = org.painadd + FrameTime() * mul
				end
			end
		end

		if IsValid(ent) then
			local bon = ply:GetNetVar("carrybone",0) ~= 0 and ply:GetNetVar("carrybone",0) or ply:GetNetVar("carrybone2",0)
			local bone = ent:TranslatePhysBoneToBone(bon)
			local mat = ent:GetBoneMatrix(bone)
			local pos = mat and mat:GetTranslation() or ent:GetPos()
			local lpos = IsValid(ent) and ply:GetNetVar("carrypos",nil) or ply:GetNetVar("carrypos2",nil)

			if lpos then
				if not ent:IsRagdoll()then
					pos = ent:LocalToWorld(lpos)
				else
					pos = LocalToWorld(lpos, angle_zero, mat:GetTranslation(), mat:GetAngles())
				end
			end

			local eyetr = hg.eyeTrace(ply)
			local dist = pos:DistToSqr(eyetr.StartPos)
			local reachdist = weapons.GetStored("weapon_hands_sh").ReachDistance + 30
			if dist > reachdist*reachdist then
				local moving_to = calc_forward_side_moves_to_vector2d(fm, sm, ply_angles)
				local dot = moving_to:Dot((pos - eyetr.StartPos):GetNormalized())
				k = k * dot
			end
		end

		move = move * k
		tab.move = move

		if SERVER and not IsValid(tab.FakeRagdoll) then
			local eyes = ply:EyeAngles()
			local before = tab.eyeAnglesOld or eyes
			tab.eyeAnglesOld = eyes

			if (velLen > 200 and (math.random(150) == 1 or eyes:Forward():Dot(before:Forward()) <= 0.99)) then
				local tr = {}
				tr.start = ply:GetPos()
				tr.endpos = tr.start - vector_up * 1
				tr.filter = ply
				tr = util.TraceLine(tr)

				if tr.SurfaceProps and util.GetSurfaceData(tr.SurfaceProps) and util.GetSurfaceData(tr.SurfaceProps).friction < 0.2 then
					local b1 = ply:TranslateBoneToPhysBone(ply:LookupBone("ValveBiped.Bip01_L_Calf"))
					local phys1 = hg.IdealMassPlayer["ValveBiped.Bip01_L_Calf"]

					local b2 = ply:TranslateBoneToPhysBone(ply:LookupBone("ValveBiped.Bip01_R_Calf"))
					local phys2 = hg.IdealMassPlayer["ValveBiped.Bip01_R_Calf"]

					local torso = ply:TranslateBoneToPhysBone(ply:LookupBone("ValveBiped.Bip01_Spine2"))
					local phystorso = hg.IdealMassPlayer["ValveBiped.Bip01_Spine2"]
					local force = vel:GetNormalized() * 150

					hg.AddForceRag(ply, torso, -force * 5 * phystorso, 0.5)
					hg.AddForceRag(ply, b1, (force * 5 - vector_up * 2) * phys1, 0.5)
					hg.AddForceRag(ply, b2, (force * 5 - vector_up * 2) * phys2, 0.5)

					timer.Simple(0,function()
						hg.StunPlayer(ply)
					end)
				end
			end
		end

		--// Dive jump
		if hg_divejump:GetBool() then
			tab.lastInDuck = ply:KeyPressed(IN_DUCK) and CurTime() or tab.lastInDuck or 0
			tab.lastInJump = ply:KeyPressed(IN_JUMP) and CurTime() or tab.lastInJump or 0
			if(SERVER && rag == ply && (tab.lastInJump + 0.1 > CurTime()) && (tab.lastInDuck + 0.1 > CurTime()))then
				local force = ply:GetAimVector() * 400
				force[3] = 0
				local torso = ply:TranslateBoneToPhysBone(ply:LookupBone("ValveBiped.Bip01_Spine2"))
				local phystorso = hg.IdealMassPlayer["ValveBiped.Bip01_Spine2"]
				hg.AddForceRag(ply, torso, force * phystorso, 0.5)
				ply.hgOwnFakeAt = CurTime()
				hg.Fake(ply)
			end
		end

		--print(speed.." "..(CLIENT and "c" or "s"))
		--speed = SERVER and speed + 50 or speed

		if ply:GetMoveType() == MOVETYPE_LADDER or ply:GetMoveType() == MOVETYPE_NONE then
			inertia_len = 100
		end

		if org.noradrenaline and org.noradrenaline > 0 and inertia_len > 0 and ply:GetMoveType() ~= MOVETYPE_LADDER then
			inertia_len = inertia_len + 200 * math.Round(org.noradrenaline, 1)
		end
		
		mv:SetMaxSpeed(inertia_len)
		mv:SetMaxClientSpeed(inertia_len)
		ply:SetMaxSpeed(math.max(100, inertia_len))
		ply:SetJumpPower(DEFAULT_JUMP_POWER * math.min(k, 1.1) * (not ply:GetNWBool("TauntStopMoving", false) and 1 or 0) * (tab.organism.superfighter and 1.5 or 1) * (tab.JumpPowerMul or 1))

		if(CLIENT)then
			local fwangs = math.rad(GetViewPunchAngles2()[2] + GetViewPunchAngles3()[2])

			forward_move = forward_move * math.cos(fwangs) + side_move * math.sin(fwangs)
			side_move = side_move * math.cos(fwangs) + forward_move * math.sin(fwangs)

			cmd:SetForwardMove(forward_move * inertia_len)
			cmd:SetSideMove(side_move * inertia_len)
		end

		if hg_inertiaenabled:GetBool() then
			mv:SetForwardSpeed(forward_move * inertia_len)
			mv:SetSideSpeed(side_move * inertia_len)
		end
	end)
--//

--\\ Remove sandbox jump boost
	local gamemod = engine.ActiveGamemode()
	hook.Add("PlayerSpawn", "RemoveSandboxJumpBoost", function(ply)
		if (gamemod != "sandbox") then return end

		local PLAYER = baseclass.Get("player_sandbox")

		PLAYER.FinishMove           = nil       -- Disable boost
		PLAYER.StartMove           	= nil       -- Disable boost
		PLAYER.SlowWalkSpeed		= 100		-- How fast to move when slow-walking (+WALK)
		PLAYER.WalkSpeed			= 190		-- How fast to move when not running
		PLAYER.RunSpeed				= 320		-- How fast to move when running
		PLAYER.CrouchedWalkSpeed	= 0.4		-- Multiply move speed by this when crouching
		PLAYER.DuckSpeed			= 0.3		-- How fast to go from not ducking, to ducking
		PLAYER.UnDuckSpeed			= 0.3		-- How fast to go from ducking, to not ducking
		PLAYER.JumpPower			= 200		-- How powerful our jump should be
	end)
--//

--\\ Anti-gmod PVP system (anti crouch spam)
	hook.Add("StartCommand", "HG_AntiGmodPVP", function(ply, cmd)
		ply.NowCrouched = cmd:KeyDown(IN_DUCK)
		ply.OldCrouched = ply.OldCrouched or cmd:KeyDown(IN_DUCK)

		if not ply:OnGround() and ply:WaterLevel() < 2 and ply:GetMoveType() == MOVETYPE_WALK and ply.OldCrouched != ply.NowCrouched then
			cmd:AddKey(IN_DUCK)
		end

		ply.OldCrouched = cmd:KeyDown(IN_DUCK)
	end)
--//