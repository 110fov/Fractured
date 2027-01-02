local plymeta = FindMetaTable("Player")
hg.ConVars = hg.ConVars or {}
--\\ AimVector fix
	hg.GetAimVector = hg.GetAimVector or plymeta.GetAimVector

	function plymeta:GetAimVector()
		if self == LocalPlayer() then
			return hg.GetAimVector(self)
		elseif self:InVehicle() then
			local ang = self:EyeAngles()
			--ang:Add(-self:GetVehicle():GetAngles())
			return ang:Forward()
		end
		return hg.GetAimVector(self)
	end
--//

--\\ Check if player is seeing local perspective for himself
	function plymeta:IsLocal()
		local lply = LocalPlayer()
		return ((self ~= lply) or (lply ~= GetViewEntity()))
	end
--//

--\\ Debug useful commands
	if CLIENT then
		function PrintPosParameters(ent)
			for i = 0, ent:GetNumPoseParameters() - 1 do
				local min, max = ent:GetPoseParameterRange( i )
				print( ent:GetPoseParameterName( i ) .. ' ' .. min .. " / " .. max )
			end
		end

		function PrintBones( entity )
			for i = 0, entity:GetBoneCount() - 1 do
				print( i, entity:GetBoneName( i ) )
			end
		end

		function PrintBodygroups( entity )
			PrintTable(entity:GetBodyGroups())
		end

		function PrintAnims( entity )
			PrintTable(entity:GetSequenceList())
		end

		concommand.Add("printanims", function(ply)
			PrintAnims(ply)
		end)

		concommand.Add("printbones", function(ply)
			PrintBones(ply)
		end)

		concommand.Add("printbodygroups", function(ply)
			PrintBodygroups(ply)
		end)

		concommand.Add("printanimswm", function(ply)
			PrintAnims(ply:GetActiveWeapon():GetWM())
		end)

		concommand.Add("printanimszmodel", function(ply)
			if IsValid(ply.zmodel) then PrintAnims(ply.zmodel) end
		end)

		concommand.Add("printboneswm", function(ply)
			PrintBones(ply:GetActiveWeapon():GetWM())
		end)

		concommand.Add("printbodygroupswm", function(ply)
			PrintBodygroups(ply:GetActiveWeapon():GetWM())
		end)
	end
--//

--\\ Holster think for weapons & automatic attack stuff
	if CLIENT then
		hook.Add("Player Think", "fucking bullshit", function(ply)
			local wep = ply:GetActiveWeapon()

			if IsValid(wep) and wep.ismelee and ply != LocalPlayer() then
				if wep.Think and not wep.HomicideSWEP then
					wep:Think()
				end

				if hg.KeyDown(ply, IN_ATTACK) and wep:CanPrimaryAttack() and not wep.HomicideSWEP then
					if not wep.Primary.Automatic then
						if not ply.keypress1 then
							wep:PrimaryAttack()
							ply.keypress1 = true
						end
					else
						wep:PrimaryAttack()
					end
				else
					ply.keypress1 = false
				end

				if hg.KeyDown(ply, IN_ATTACK2) and wep:CanSecondaryAttack() and not wep.HomicideSWEP then
					if not wep.Primary.Automatic then
						if not ply.keypress2 then
							wep:SecondaryAttack()
							ply.keypress2 = true
						end
					else
						wep:SecondaryAttack()
					end
				else
					ply.keypress2 = false
				end
			end
		end)
	end
--//

--\\ Remove cl models on cleanup
	hg.oldClientsideModel = hg.oldClientsideModel or ClientsideModel
	hg.ClientsideModels = hg.ClientsideModels or {}

	function ClientsideModel(...)
		local model = hg.oldClientsideModel(...)
		table.insert(hg.ClientsideModels,model)
		--print(model)
		return model
	end

	function hg.PrintModels()
		for i,mdl in ipairs(hg.ClientsideModels) do
			if not IsValid(mdl) then continue end
			print(mdl,mdl:GetModel())
		end
	end

	function hg.ClearClientsideModels()
		-- What somebody is carrying survives the cleanup, and so do the models it is drawn
		-- with: made again they would stand in their first frame until the next swing
		local keep = {}
		for _, ply in player.Iterator() do
			for _, wep in ipairs(ply:GetWeapons()) do
				for _, v in pairs(wep:GetTable() or {}) do
					if isentity(v) then keep[v] = true
					elseif istable(v) then
						for _, v2 in pairs(v) do if isentity(v2) then keep[v2] = true end end
					end
				end
			end
		end
		local left = {}
		for i,mdl in pairs(hg.ClientsideModels) do
			if not IsValid(mdl) then continue end
			if keep[mdl] then left[#left + 1] = mdl continue end
			mdl:Remove()
		end
		hg.ClientsideModels = left
	end

	hook.Add("PostCleanupMap","fuckclientsidemodels",hg.ClearClientsideModels)
	hook.Add("PostCleanupMap","remove_this_stupid_clside_ragdolls",function()
		for k,v in ipairs(ents.FindByClass('class C_ClientRagdoll')) do v:Remove() end
	end)
--//

--\\ Fake status info for scare mode
	local keys = {
		[KEY_S] = "s",
		[KEY_T] = "t",
		[KEY_A] = "a",
		[KEY_U] = "u",
		[KEY_ENTER] = "\n",
		[KEY_SPACE] = " ",
		[KEY_SEMICOLON] = ";",
	}
	local status = {
		[KEY_S] = false,
		[KEY_T] = false,
		[KEY_A] = false,
		[KEY_U] = false,
		[KEY_ENTER] = false,
		[KEY_SPACE] = false,
		[KEY_SEMICOLON] = false,
		[KEY_BACKSPACE] = false,
	}
	local strstatus = ""
	hook.Add("Move", "fakestatus", function(ply, mv)
		if !CurrentRound then return end
		-- CurrentRound() returns nil while a round is transitioning (and the
		-- returned table can be missing .name for a type-only round). Indexing
		-- it directly spammed "attempt to index local 'rnd'" every frame.
		local rnd, roundType = CurrentRound()
		if !rnd then return end
		if rnd.name != "fear" and roundType != "fear" then return end
		local alive = zb:CheckAlive()
		if (#alive != 1) or (alive[1] != ply) then return end
		for v, val in pairs(status) do
			if input.IsKeyDown(v) then
				if !val then
					status[v] = true
					if v == KEY_BACKSPACE then
						strstatus = string.sub(strstatus, 1, string.len(strstatus) - 1)
					else
						strstatus = strstatus .. keys[v]
					end
					--print(strstatus)
				end
			else
				if val then
					status[v] = false
				end
			end
		end
		local st, en = string.find(strstatus, "status")
		local st2, en2 = string.find(strstatus, "\n")
		if st2 then
			strstatus = ""
		end
		if st and st2 and st2 > st then
			timer.Simple(0, function()
				local bignum = math.pow(2, 20)
				for i = 1, 20 do 
					print(("\n"):rep(bignum))
				end
				MsgC(color_white, string.format([[
hostname: %s
version : 2025.03.26/24 9748 secure
udp/ip  : %s:27015  (public ip: %s)
steamid : [A-1:%s(63621)] (%s)
map     : %s at: 0 x, 0 y, 0 z
uptime  : %s, %s server
players : 1 humans, 0 bots (20 max)
# userid name                uniqueid            connected ping loss state
#      2 "%s"           %s   %s    %s    0 active
]], GetHostName(), game.GetIPAddress(), game.GetIPAddress(), lply:AccountID(), lply:SteamID64(), game.GetMap(), string.FormattedTime(CurTime(), "%02i h %02i m"), string.FormattedTime(CurTime(), "%02i h %02i m"), lply:Name(), lply:SteamID(), string.FormattedTime(CurTime(), "%02i:%02i:%02i"), lply:Ping()))
			end)
		end
	end)
--//

--\\ Network created ragdolls
	hook.Add("NetworkEntityCreated", "network_ragdoll_created", function(ent)
		local index = ent:EntIndex()
		if IsValid(ent) and zb.net and zb.net[index] and zb.net[index].waiting then
			zb.net[index].waiting = nil
			for key,var in pairs(zb.net[index]) do
				hook.Run("OnNetVarSet", index, key, var)
			end
		end
	end)
--//

--\\ Supression
	if CLIENT then
		suppressionVec = Vector(0, 0, 0)
		suppressionDist = 0
		suppressionDistAdd = 0
		net.Receive("add_supression", function()
			if not IsValid(lply) or not lply:IsPlayer() then return end
			if !lply:Alive() or !lply.organism or lply.organism.otrub then return end

			local pos = net.ReadVector()
			local eyePos = LocalPlayer():EyePos()
			local dist = pos:Distance(eyePos)
			if dist > 500 then return end
			local isVisible = not util.TraceLine({
				start = pos,
				endpos = eyePos,
				filter = {lply},
				mask = MASK_SHOT
			}).Hit
			if not isVisible then dist = dist * 2 end

			Suppress(dist * 25)
			ViewPunch(AngleRand(-1,1) * dist / 100)
			ViewPunch2(AngleRand(-1,1) * dist / 100)
		end)

		local anguse = Angle(0,0,0)
		s_suppression = s_suppression or 0
		hook.Add("PostEntityFireBullets","bulletsuppression2",function(ent,bullet)
			if not lply:Alive() then return end
			if not IsValid(lply) or not lply:IsPlayer() then return end
			if !lply:Alive() or !lply.organism or lply.organism.otrub then return end
			local CustomAmmoType = false
			if hg.ammotypeshuy[bullet.AmmoType] then
				CustomAmmoType = hg.ammotypeshuy[bullet.AmmoType]
			end
			local subsonic = !(CustomAmmoType and CustomAmmoType.BulletSettings and CustomAmmoType.BulletSettings.Speed and CustomAmmoType.BulletSettings.Speed > 340)
			
			local tr = bullet.Trace
			local mr = math.random(17)
			local view = render.GetViewSetup(true)
			if tr.StartPos:Distance( tr.HitPos ) > 5000 and !subsonic then
				local time = view.origin:Distance(tr.StartPos+tr.HitPos/2) / 17836
				timer.Simple(time,function()
					EmitSound("cracks/distant/dist_crack_" .. ( mr < 9 and "0" or "") .. mr .. ".ogg", tr.StartPos+tr.HitPos*0.35, 0, CHAN_AUTO, 1,SNDLVL_140dB)
				end)
			end

			local self = ent
			if tr.Entity == hg.GetCurrentCharacter(lply) then

				Suppress( 10 )
				return
			end

			if not IsValid(self) or self:GetOwner() == lply:GetViewEntity() then return end
			local eyePos = view.origin
			local dis, pos = util.DistanceToLine(tr.StartPos, tr.HitPos, eyePos)
			local isVisible = not util.TraceLine({
				start = pos,
				endpos = eyePos,
				filter = {self, lply, lply:GetViewEntity(), self:GetOwner(), hg.GetCurrentCharacter(lply)},
				mask = MASK_SHOT
			}).Hit

			if not isVisible then return end

			local dist = pos:Distance(eyePos)
			local shooterdist = tr.StartPos:Distance(eyePos)
			local mr = math.random(9)

			if not IsLookingAt(self:GetOwner(),eyePos) then return end
			local SND = subsonic and "weapons/bullets/fx/subsonic_0" .. mr .. ".wav"
				or bullet.Damage >= 50 and "cracks/" .. "heavy/heav" .. "_crack_0" .. mr .. ".ogg"
				or bullet.Damage >= 30 and "cracks/" .. "medium/med" .. "_crack_0" .. mr .. ".ogg"
				or "cracks/" .. "light/light" .. "_crack_0" .. mr .. ".ogg"

			if dist < 180 then
				timer.Simple(0.02,function()
					EmitSound("weapons/bullets/fx/subsonic_0" .. mr .. ".wav", pos - tr.Normal * 25, 0, CHAN_ITEM, 1, 155)
				end)
				if !subsonic then
					EmitSound(SND, pos - tr.Normal * 25, 0, CHAN_ITEM, 1, 155)
					EmitSound(SND, pos - tr.Normal * 25, 0, CHAN_WEAPON, 1, 155)
					EmitSound(SND, pos - tr.Normal * 25, 0, CHAN_REPLACE, 1, 155)
					EmitSound(SND, pos - tr.Normal * 25, 0, CHAN_BODY, 1, 155)
				end
			else return end
			-- if dist > 120 then return end
			-- if !subsonic then
			-- 	EmitSound(SND, pos - tr.Normal * 25, 0, CHAN_AUTO, 1, 75)
			-- end

			dist = dist / math.abs((tr.HitPos - tr.StartPos):GetNormalized():Dot((tr.StartPos - eyePos):GetNormalized()))
			dist = math.Clamp(1 / dist, 0.05,0.25)
			local localpos = (eyePos - pos):GetNormalized()

			local ang_yaw = localpos:Dot(lply:EyeAngles():Right())
			local ang_pitch = localpos:Dot(lply:EyeAngles():Up())

			anguse[2] = -ang_yaw / (dist * 30)
			anguse[1] = -ang_pitch / (dist * 30)

			local badass = lply.organism and lply.organism.recoilmul or 1
			local bulletdmg = math.max(bullet.Damage / 15,1)
			if hg_suppression_viewpunch and hg_suppression_viewpunch:GetBool() then
				ViewPunch(anguse * badass * bulletdmg)
				ViewPunch2((anguse * badass * bulletdmg)/-2)
			end
			Suppress((dist * 45) * badass * bulletdmg)
		end)
		-- SIB - Salatis Imersive Base
		SIB_suppress = SIB_suppress or {}
		SIB_suppress.Force = 0

		function Suppress(force)
			SIB_suppress.Force = math.Clamp(SIB_suppress.Force + force / 1, 0, 10)
		end

		local pain_mat = Material("sprites/mat_jack_hmcd_narrow")

		local colormodify = {
			[ "$pp_colour_addr" ] = 0,
			[ "$pp_colour_addg" ] = 0,
			[ "$pp_colour_addb" ] = 0,
			[ "$pp_colour_brightness" ] = 0,
			[ "$pp_colour_contrast" ] = 1,
			[ "$pp_colour_colour" ] = 0,
			[ "$pp_colour_mulr" ] = 0,
			[ "$pp_colour_mulg" ] = 0,
			[ "$pp_colour_mulb" ] = 0
		}

		local hg_potatopc = GetConVar("hg_potatopc") or CreateClientConVar("hg_potatopc", "0", true, false, "Toggle potato (low-end pc) mode", 0, 1)

		hg.ConVars.potatopc = hg_potatopc

		local vignetteMat = Material( "effects/shaders/zb_vignette" )
		hook.Add("RenderScreenspaceEffects","SIB_Suppresss",function()
			if not LocalPlayer():Alive() then return end

			local fraction = math.Clamp(SIB_suppress.Force / 5, 0, 1)

			local force = SIB_suppress.Force - 1

			if force > 0 then
				render.UpdateScreenEffectTexture()

				vignetteMat:SetFloat("$c2_x", CurTime() + 10000) //Time
				vignetteMat:SetFloat("$c0_z", force / 3 ) //ColorIntensity
				vignetteMat:SetFloat("$c1_y", force / 12 ) //Vignette

				render.SetMaterial(vignetteMat)
				render.DrawScreenQuad()
			end

			if force > 6 then
				colormodify["$pp_colour_colour"] = math.max(2 - force / 6, .4)
				DrawColorModify(colormodify)
			end

			if !hg_potatopc:GetBool() and fraction > 0.1 then DrawToyTown(2,math.min(math.ease.InBack(fraction),0.85) * ScrH() * force / 10) end

		end)

		hook.Add("Think","SIB_Suppresss_Think",function()
			SIB_suppress.Force = Lerp(0.25 * FrameTime(), SIB_suppress.Force,0)
		end)

		hook.Add("PlayerDeath","huyDeathRemoveSuppression",function()
			SIB_suppress.Force = 0
		end)
	end
--//

--\\ CL Custom player think
	local hook_Run = hook.Run
	local CurTime = CurTime

	local lastcall = SysTime() - 0.01

	hg.ragdolls = hg.ragdolls or {}

	hook.Add("EntityRemoved", "huyasdowo", function(ent)
		table.RemoveByValue(hg.ragdolls, ent)
	end)

	hook.Add("Think", "hg-playerthink", function()
		local time = CurTime()
		local dtime = SysTime() - lastcall
		lastcall = SysTime()

		if CLIENT then
			lply = IsValid(lply) and lply or LocalPlayer()
			local entities = hg.seenents
			
			for i = 1, #entities do
				local ent = entities[i]
				
				if not IsValid(ent) or (ent:IsPlayer() and not ent:Alive()) or IsValid(ent.FakeRagdoll) then continue end
				--print(ent, CurTime())
				local ply = ent:IsPlayer() and ent or IsValid(ent.ply) and ent.ply
				-- limiter
				//if (ent.lasttimethink or 0) > CurTime() then continue end
				//ent.lasttimethink = CurTime() + (ply and ply == lply and 0 or 0.1)

				if ply and ply:IsPlayer() and ply:Alive() then
					hook_Run("Player Think", ply, time, dtime)
				end

				hook_Run("Player-Ragdoll think", ply or ent, ent, time, dtime)
			end
		end
	end)
--//
--\\ Flinching net (WHY THE HELL WE FORGOT TO ADD THIS :skull:)
	net.Receive("DoPlayerFlinch", function(len)
		local gest = net.ReadInt(32)
		local ply = net.ReadEntity()
		if !IsValid( ply ) or not gest then return end
		ply:AnimRestartGesture( GESTURE_SLOT_FLINCH, gest, true )
	end)
--//
--\\ Custom emitsound
	local vectorZero = Vector(0,0,0)
	oldEmitSound = oldEmitSound or EmitSound
	local entMeta = FindMetaTable("Entity")

	local function EarParams()
		if not IsValid(lply) then return false end
		local armors = lply:GetNetVar("Armor")
		local ears = armors and armors["ears"]
		return ears and hg.armor.ears[ears] or false
	end

	function EmitSound( soundName, position, entity, channel, volume, soundLevel, soundFlags, pitch, dsp, filter )
		soundName = soundName or ""
		position = position or vectorZero
		entity = entity or 0
		volume = volume or 1
		soundLevel = soundLevel or 75
		soundFlags = soundFlags or 0
		pitch = pitch or 100
		pitch = changePitch(pitch)
		dsp = dsp or 0
		filter = filter or nil
		local sndparms = EarParams()
		local sndBool = sndparms and true or false
		oldEmitSound(soundName, position, entity, channel, sndBool and volume > sndparms.NormalizeSnd[1] and sndparms.NormalizeSnd[2] or volume + (sndBool and sndparms.VolumeAdd or 0) , soundLevel + (sndBool and sndparms.SoundlevelAdd or 0), soundFlags, pitch, dsp, filter)
	end

	hg.EmitSound = EmitSound

	oldEntEmitSound = oldEntEmitSound or entMeta.EmitSound

	function entMeta.EmitSound(self,soundName,soundLevel,pitch,volume,channel,soundFlags,dsp,filter)
		soundName = soundName or ""
		volume = volume or 1
		soundLevel = soundLevel or 75
		soundFlags = soundFlags or 0
		pitch = pitch or 100
		--pitch = changePitch(pitch) or 1
		dsp = dsp or 0
		filter = filter or nil
		local sndparms = EarParams()
		local sndBool = sndparms and true or false
		oldEntEmitSound(self, soundName, soundLevel + (sndBool and sndparms.SoundlevelAdd or 0), pitch, sndparms and volume > sndparms.NormalizeSnd[1] and sndparms.NormalizeSnd[2] or volume + (sndBool and sndparms.VolumeAdd or 0), channel, soundFlags, dsp, filter)
	end
--//

--\\ custom sens
	local hg_zoomsensitivity = ConVarExists("hg_zoomsensitivity") and GetConVar("hg_zoomsensitivity") or CreateConVar("hg_zoomsensitivity", 1, FCVAR_ARCHIVE, "Multiply aiming zoom sensivity", 0, 3)

	hook.Add("AdjustMouseSensitivity", "AdjustRunSensivityHUY", function(defaultSensitivity)
		if not IsValid(lply) or not lply:Alive() then return end--kakoy sencivity NOOB
		local org = lply.organism or {}
		if not org or not org.brain then return end

		local vel = lply:GetVelocity()
		local isrunning = lply:KeyDown(IN_SPEED) and vel:Length() >= 10 and not lply:Crouching() and not IsValid(lply:GetNWEntity("FakeRagdoll"))
		local eyeAngles = lply:EyeAngles()
		local self = lply:GetActiveWeapon()
		self = IsValid(self) and self
		local wepMul = self and self.IsZoom and self:IsZoom() and ((self:HasAttachment("sight", "optic")) and not self.viewmode1 and math.min(self.ZoomFOV / 60, 0.5) or 0.4) * hg_zoomsensitivity:GetFloat() or 1
		local weaponAdjust = 1

		if IsValid(self) and self.AdjustMouseSensitivity then
			weaponAdjust = self:AdjustMouseSensitivity() or 1
		end

		local hookResult = hook.Run("hg_AdjustMouseSensitivity",lply)
		if hookResult ~= nil then
			return hookResult
		end
		eyeAngles[1] = 0

		local forwardMoving = math.max(vel:GetNormalized():Dot(eyeAngles:Forward()), 0.6)
		local brainadjust = org.brain > 0.05 and math.Clamp(((org.brain - 0.05) * math.sin(CurTime()) * 20), -2, 2) or 0
		local stunmul = math.max((1 - math.max(LocalPlayer():GetLocalVar("stun", CurTime()) - CurTime(), 0) / 3), 0)
		if lply:KeyDown(IN_SPEED) and lply:KeyDown(IN_WALK) and vel:LengthSqr() >= 10000 and IsValid(wep) and wep:GetClass() == "weapon_hands_sh" then
			return (math.max((lply.PlayerClassName == "furry" and 0.2 or 0.25) / ((org.immobilization or 0) / 30 + 1),0.2) * wepMul) * weaponAdjust * stunmul + brainadjust
		end
		-- aiming on the run already has the aiming sensitivity: do not halve it again
		if isrunning and not (self and self.IsZoom and self:IsZoom()) and lply:GetMoveType() ~= MOVETYPE_NOCLIP then
			return 0.5 * math.max(1 / ((org.immobilization or 0) / 30 + 1),0.4) * wepMul * weaponAdjust * stunmul + brainadjust
		end

		return (math.max(1 / ((org.immobilization or 0) / 30 + 1),0.4) * wepMul) * weaponAdjust * stunmul + brainadjust
	end)
--//

--\\ flashlighs move to CL util
	local flashlightPos,flashlightAng = Vector(3, -2, -1),Angle(0, 0, 0)

	function hg.FlashlightTransform(ply)
		local lh = ply:LookupBone("ValveBiped.Bip01_L_Hand")
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		local lhmat = ent:GetBoneMatrix(lh)
		local pos = lhmat:GetTranslation()
		local ang = lhmat:GetAngles()
		pos, ang = LocalToWorld(flashlightPos,flashlightAng,pos,ang)
		ply.flmodel = IsValid(ply.flmodel) and ply.flmodel or ClientsideModel("models/runaway911/props/item/flashlight.mdl")
		ply.flmodel:SetNoDraw(true)
		ply.flmodel:SetModelScale(0.75)
		if IsValid(ply.flmodel) then
			ply.flmodel:SetRenderOrigin(pos)
			ply.flmodel:SetRenderAngles(ply:EyeAngles())
		end
	end

	hook.Add("Player_Death","removeflashlight",function(ply)
		if ply.flashlight and ply.flashlight:IsValid() then
			ply.flashlight:Remove()
		end
	end)
--//

--\\ Can see or not
	--local checkcd = 0
	local ents_FindByClass = ents.FindByClass
	local player_GetAll = player.GetAll
	local render_GetViewSetup = render.GetViewSetup
	LocalPlayerSeen = true
	hg.seenents = {}
	hg.seenents2 = {}
	local hg_fov = GetConVar("hg_fov")
	local math_cos = math.cos
	local math_rad = math.rad
	local util_DistanceToLine = util.DistanceToLine
	local table_Add = table.Add

	-- fractured: the same list as before, without making new tables and vectors for every body
	local sizes = {} -- model -> how big it is
	local listed = {}
	local seen, seen2 = hg.seenents, hg.seenents2
	hook.Add("Think", "CanBeSeenOrNot", function()
		for i = #seen, 1, -1 do seen[i] = nil end
		for i = #seen2, 1, -1 do seen2[i] = nil end
		hg.seenents, hg.seenents2 = seen, seen2
		if not IsValid(lply) then lply = LocalPlayer() end
		if not IsValid(lply) then return end

		if g_VR and g_VR.active then return end

		local view = render_GetViewSetup()
		local origin = view.origin
		local forward = view.angles:Forward()
		local ox, oy, oz, fx, fy, fz = origin.x, origin.y, origin.z, forward.x, forward.y, forward.z
		local mincos = math_cos(math_rad(hg_fov:GetInt()))
		local mybody, alive, spect = lply.FakeRagdoll, lply:Alive(), lply:GetNWEntity("spect")
		local n = 0

		local function Look(v)
			if listed[v] then return end
			listed[v] = true
			local sent = v.shouldTransmit
			if sent then seen2[#seen2 + 1] = v end

			if (v == mybody) or (alive and v == lply) or (not alive and v == spect) then
				v.NotSeen = false
				n = n + 1
				seen[n] = v
				return
			end

			local can = false
			if sent then
				local mdl = v:GetModel() or ""
				local len = sizes[mdl]
				if not len then
					local mins, maxs = v:GetModelBounds()
					len = mins and (maxs - mins):Length() or 72
					sizes[mdl] = len
				end
				local p = v:GetPos()
				local dx, dy, dz = p.x - ox, p.y - oy, p.z - oz
				-- moved by its size towards the line you look along
				local along = math.Clamp(dx * fx + dy * fy + dz * fz, 0, 9999)
				local tx, ty, tz = fx * along - dx, fy * along - dy, fz * along - dz
				local l = math.sqrt(tx * tx + ty * ty + tz * tz)
				if l > 0 then dx, dy, dz = dx + tx / l * len, dy + ty / l * len, dz + tz / l * len end
				l = math.sqrt(dx * dx + dy * dy + dz * dz)
				can = l > 0 and (dx * fx + dy * fy + dz * fz) / l > mincos
			end
			v.NotSeen = not can
			if v == lply then LocalPlayerSeen = can end
			if can then
				n = n + 1
				seen[n] = v
			end
		end

		for k in pairs(listed) do listed[k] = nil end
		for _, v in ipairs(ents_FindByClass("prop_ragdoll")) do Look(v) end
		for _, v in player.Iterator() do Look(v) end
		for ent in pairs(hg.organism_ents) do
			if IsValid(ent) then Look(ent) else hg.organism_ents[ent] = nil end
		end
	end)
--//

--\\ move it to CL util
		local meta = FindMetaTable( "Panel" )

		function meta:SlideDown( length, delay )

			local height = self:GetTall()
			self:SetVisible( true )
			self:SetTall( 0 )

			local anim = self:SizeTo( -1, height, length, delay or 0, 0.2 )

		end
	
		local hull = 10
		local HullMaxs = Vector(hull, hull, 72)
		local HullMins = -Vector(hull, hull, 0)
		local HullDuckMaxs = Vector(hull, hull, 36)
		local HullDuckMins = -Vector(hull, hull, 0)
		local ViewOffset = Vector(0, 0, 64)
		local ViewOffsetDucked = Vector(0, 0, 38)

		gameevent.Listen( "OnRequestFullUpdate" )
		hook.Add("OnRequestFullUpdate","SetHull",function()
			local ply = LocalPlayer()
			if not IsValid(ply) then return end
			ply:SetHull(HullMins, HullMaxs)
			ply:SetHullDuck(HullDuckMins, HullDuckMaxs)
			ply:SetViewOffset(ViewOffset)
			ply:SetViewOffsetDucked(ViewOffsetDucked)
		end)

		hook.Add("PlayerStartVoice","huy_CheckVoice",function(ply)
			if not IsValid(ply) then return end

			ply.IsSpeak = true
		end)

		hook.Add("PlayerEndVoice","huy_CheckVoice",function(ply)
			if not IsValid(ply) then return end
			
			ply.IsSpeak = false
			ply.hgTalks = nil
		end)

		hg.playerInfo = hg.playerInfo or {}

		local function UpdateVoiceDSP(listener, talker)
			if not talker:IsSpeaking() then return end
			if not IsValid(listener) or not IsValid(talker) or listener == talker then return end

			local trace = util.TraceLine({
				start = listener:EyePos(),
				endpos = talker:EyePos(),
				mask = MASK_SOLID_BRUSHONLY,
			})

			local volume = (talker:WaterLevel() == 3) and 0.25 or (trace.Hit and 0.5 or 1)
			if zb and zb.ROUND_STATE == 3 then volume = 1 end -- (the round is over: no walls)

			talker:SetVoiceVolumeScale(!hg.muteall and math.min(hg.playerInfo[talker:SteamID()] and hg.playerInfo[talker:SteamID()][2] or 1, volume) or 0)
		end

		local cachedLerp = Lerp
		-- Flex indices are fixed per model; looking all nine up on every
		-- think of every faked player was pure repeated work.
		local MOUTH_FLEXES = { "jaw_drop", "left_part", "right_part", "left_mouth_drop", "right_mouth_drop", "lower_lip", "blink", "wrinkler", "half_closed" }
		local mouthFlexCache = {}
		local function MouthFlexes(ent)
			local mdl = ent:GetModel() or ""
			local flex = mouthFlexCache[mdl]
			if flex then return flex end
			flex = {}
			for i = 1, #MOUTH_FLEXES do
				local name = MOUTH_FLEXES[i]
				flex[i] = ent:GetFlexIDByName(name) or false
				flex[name] = flex[i]
			end
			mouthFlexCache[mdl] = flex
			return flex
		end

		local function mouthmove(ply)
			if ply:IsSpeaking() or (ply.hgVoiceAt or 0) < RealTime() then
			ply.hgVoiceAt = RealTime() + 0.2
			ply:SetVoiceVolumeScale(!hg.muteall and (!hg.mutespect or ply:Alive()) and (hg.playerInfo[ply:SteamID()] and hg.playerInfo[ply:SteamID()][2] or 1) or 0)
			end

			if not ply:Alive() then return end
			
			local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
			
			if ply:VoiceVolume() != 0 then
				if (ply.timedupdate or 0) < CurTime() then
					UpdateVoiceDSP(lply, ply)
					
					ply.timedupdate = CurTime() + 0.5
				end
			end

			if ply ~= lply and hg.Perf and hg.Perf.Unseen and hg.Perf.Unseen(ent) then return end
			if lply:GetPos():DistToSqr(ent:GetPos()) > 1500 * 1500 then return end
			
			local flexes = MouthFlexes(ent)

			local weight = (ply:IsSpeaking() and math.Clamp( ply:VoiceVolume() * 5, 0, 2 )) or 0

			-- Animated faces (autorun/client/hg_pain_face_cl.lua) own the jaw,
			-- brows and blinking; voice chat is passed in as one of its inputs.
			if hg.Face and hg.Face.Apply and hg.Face.Apply(ply, ent, weight) then return end

			for k = 1, 6 do
				local v = flexes[ k ]
				if v then ent:SetFlexWeight( v, weight ) end
			end

			local org = ent.organism
			if not org then return end

			if ply:IsPlayer() and ply:Alive() and not org.otrub then
				ent.Blink = ent.Blink or 0
				ent.Blink = ent.Blink + 0.25
				ent.LastBlinking = ent.Blinking or 0
				if ent.Blink > 940 then
					ent.Blinking = cachedLerp(FrameTime() * 65,ent.Blinking or 0,1)
					if ent.Blink > 951 then
						ent.Blink = 0
					end
				else
					ent.Blinking = cachedLerp(FrameTime() * 65,ent.Blinking or 0,0)
				end
			elseif (ent.Blinking or 0) < 0.95 then
				ent.Blinking = cachedLerp(FrameTime() * 5,ent.Blinking or 0,1)
			end

			if ply.suiciding then
				ent.Blinking = 1
			end
			
			local blink = ent.Blinking or 0
			if flexes.blink then ent:SetFlexWeight(flexes.blink, blink) end
			if flexes.wrinkler then ent:SetFlexWeight(flexes.wrinkler, blink) end
			if flexes.half_closed then ent:SetFlexWeight(flexes.half_closed, blink) end
		end

		hook.Add("Player Think", "MouthThink", function(ply) if IsValid(ply.FakeRagdoll) then mouthmove(ply) end end)

		hg.mouthmove = mouthmove
--//

--\\ Falling effects like in mirror's edge
	local fallsnd = false
	local windsnd = false

	local fallSndStation
	local fallSnd_Volume = 0

	local windSndStation
	local windSnd_Volume = 0
	local windSnd_VolumeSpeed = 0

	local function createSnd()
		if IsValid(fallSndStation) then
			fallSndStation:Stop()
			fallSndStation = nil
		end
		sound.PlayFile( "sound/zcity/other/fallstatic.wav", "noplay noblock", function(station, _, _)
			if IsValid(station) then
				station:EnableLooping( true )
				station:SetVolume( 0 )
				fallSndStation = station
			end
		end)

		if IsValid(windSndStation) then
			windSndStation:Stop()
			windSndStation = nil
		end
		sound.PlayFile( "sound/zcity/other/runwind.wav", "noplay noblock", function(station, _, _)
			if IsValid(station) then
				station:EnableLooping( true )
				station:SetVolume( 0 )
				windSndStation = station
			end
		end)
	end

	hook.Add("SetupMove","hg_FallSound",function()
		local ply = LocalPlayer()
		if not ply:Alive() or not ply.organism or ply.organism.otrub then
			if fallsnd and IsValid(fallSndStation) then
				fallSndStation:SetVolume(0)
				fallSnd_Volume = 0
				fallsnd = false
			end
			if windsnd and IsValid(windSndStation) then
				windSndStation:SetVolume(0)
				windSndStation:Pause()
				windSnd_Volume = 0
				windSnd_VolumeSpeed = 0
				windsnd = false
			end

			return
		end

		local ent = hg.GetCurrentCharacter(ply)
		if not IsValid(ent) then 
			if fallsnd then 
				fallsnd = false 
			end 
			return 
		end
		local vel = ent:GetVelocity():Length()
		if -ent:GetVelocity().z > 700 and (ent:IsRagdoll() or !ply:OnGround()) and (ent:IsRagdoll() and !ent:IsConstrained() or ply:GetMoveType() == MOVETYPE_WALK) and ply:Alive() then
			if not fallsnd then
				fallsnd = true
			end
			local value = 1 - vel / 500
			local ang = AngleRand(-value, value)

			Suppress(0.05)

			if hg.GetCurrentCharacter(ply):IsRagdoll() then
				ang.r = 0
				ply:SetEyeAngles(ply:EyeAngles() + ang)
			else
				SetViewPunchAngles(ang)
			end
		elseif fallsnd then
			fallsnd = false
		end

		if vel > 250 and ply:Alive() and IsValid(windSndStation) and (ent:IsRagdoll() or ply:GetMoveType() == MOVETYPE_WALK) then
			if not windsnd then
				windsnd = true
			end

			windSnd_VolumeSpeed = vel/1400
			windSndStation:SetPlaybackRate(math.min(math.max(vel/700,1),3))
		elseif windsnd then
			windsnd = false
		end
	end)

	hook.Add("Think","hg_FallSnd",function()
		if not IsValid(fallSndStation) or not IsValid(windSndStation) then
			createSnd()
			return 
		end
		-- Fall
		if fallSndStation:GetState() != GMOD_CHANNEL_PLAYING and fallSnd_Volume > 0.01 then
			fallSndStation:Play()
		end

		fallSnd_Volume = LerpFT(0.05, fallSnd_Volume, fallsnd and 1 or 0)
		fallSndStation:SetVolume(fallSnd_Volume)

		if fallSnd_Volume < 0.01 then
			fallSndStation:Pause()
			fallSndStation:SetTime(0)
		end
		-- Wind
		if windSndStation:GetState() != GMOD_CHANNEL_PLAYING and windSnd_Volume > 0.01 then
			windSndStation:Play()
		end

		windSnd_Volume = LerpFT(0.05, windSnd_Volume, windsnd and windSnd_VolumeSpeed or 0)
		windSndStation:SetVolume(windSnd_Volume)

		if windSnd_Volume < 0.01 then
			windSndStation:Pause()
			windSndStation:SetTime(0)
		end
	end)
--//

--\\ CL Utils setting adjustments
	if CLIENT then
		--RunConsoleCommand("mp_decals", "4096")  -- "4194304" - if you set this value you will get crashed :3

		hook.Add("Think","RemoveMe_001",function()
			hook.Remove("PostPlayerDraw","BA2_GasmaskDraw")
			hook.Remove("Think","RemoveMe_001")
		end)
	end
--//

--\\ Tinnitus function
	if CLIENT then
		local lply = LocalPlayer()
		local function AddTinnitus(time, needSound)
			lply = LocalPlayer()
			if not IsValid(lply) then return end
			lply.tinnitus = CurTime() + time * 4
			lply:SetDSP(32)
		end

		local plymeta = FindMetaTable("Player")
		function plymeta:AddTinnitus(time,needSound)
			needSound = needSound or false
			AddTinnitus(time,needSound)
		end

		net.Receive("send_tinnitus",function()
			local time = net.ReadFloat()
			local bool = net.ReadBool()
			AddTinnitus(time,bool)
		end)

		-- MeleeCity head-trauma / custom sound helpers
		net.Receive("send_custom_tinnitus", function()
			local snd = net.ReadString()
			local ply = LocalPlayer()
			if not IsValid(ply) then return end

			-- the head against the floor: once, and mostly while they are down (what follows would
			-- never let it be heard then)
			if snd == "headhit.mp3" then
				if not ply:Alive() then return end
				-- (the recording is very quiet: made louder, which only a channel can)
				sound.PlayFile("sound/" .. snd, "noblock", function(station)
					if not IsValid(station) then return end
					if IsValid(ply._headHit) then ply._headHit:Stop() end
					ply._headHit = station
					station:SetVolume(4)
					station:Play()
				end)
				return
			end

			-- Stop the previous tinnitus channel first. The long-tinnitus
			-- manager replays the file every 8 seconds, and the old receiver
			-- overwrote the handle without stopping it, so every replay stacked
			-- another full-volume channel (a very loud, horrible noise).
			if ply._customTinnitus then
				pcall(function() ply._customTinnitus:Stop() end)
				ply._customTinnitus = nil
			end

			-- Do not ring in the head of a knocked-out/faked body. The server
			-- long-tinnitus loop keeps retrying, so the player was forced to
			-- listen to it while unable to stand.
			local fakeBody = not ply:Alive()
				or IsValid(ply.FakeRagdoll)
				or IsValid(ply:GetNWEntity("FakeRagdoll"))
			if fakeBody then return end

			local station = CreateSound(ply, snd)
			if station and station.PlayEx then
				station:PlayEx(1, 100)
				ply._customTinnitus = station
			else
				-- Fallback if CreateSound failed (e.g. missing sound file)
				surface.PlaySound(snd)
			end
		end)

		net.Receive("stop_custom_tinnitus", function()
			local ply = LocalPlayer()
			if IsValid(ply) and ply._customTinnitus then
				pcall(function() ply._customTinnitus:Stop() end)
				ply._customTinnitus = nil
			end
		end)

		-- Stop a tinnitus channel as soon as the local player enters fake/death.
		-- The long-tinnitus server loop only fires every 8 seconds, so waiting
		-- for the next message left the loud ringing playing for the whole time
		-- the player was stuck on the floor.
		hook.Add("Think", "HG_StopTinnitusWhenDowned", function()
			local ply = LocalPlayer()
			if not IsValid(ply) or not ply._customTinnitus then return end
			if ply:Alive() and not IsValid(ply.FakeRagdoll)
				and not IsValid(ply:GetNWEntity("FakeRagdoll")) then return end
			pcall(function() ply._customTinnitus:Stop() end)
			ply._customTinnitus = nil
		end)

		net.Receive("hg_play_client_sound", function()
			local snd = net.ReadString()
			surface.PlaySound(snd)
		end)

		net.Receive("hg_play_client_sound_file", function()
			local snd = net.ReadString()
			sound.PlayFile("sound/" .. snd, "noblock", function(station, err)
				if IsValid(station) then
					station:SetVolume(1)
					station:Play()
				end
			end)
		end)
	end
--//

--\\ Remove CLIENT side hit particles
	hook.Add("ScalePlayerDamage","remove_cl_hit_particles",function()
		return !game.SinglePlayer() -- i hate singleplayer in gmod. WHY I SHOULD DO THIS STUPID IDIOTIC SHIT, i hate it.
	end)
--//

--\\ Remove sfbreath effect
	hook.Add("Think","RemoveSF2_breath",function()
		hook.Remove("PostPlayerDraw", "StormFox2.Effect.Breath")
		timer.Remove("StormFox2.Effect.BreathT")

		hook.Remove("Think","RemoveSF2_breath")
	end)
--//

--\\ Flash effect
	hook.Add("Player_Death","fixEyeAngles",function(ply)
		timer.Simple(0.1,function()
			if IsValid(ply) then
				local ang = ply:EyeAngles()
				ang[3] = 0
				ply:SetEyeAngles(ang)
			end
		end)
	end)

	hg.flashes = {}
	local tab = {}

	local blackout_mat = Material("sprites/mat_jack_hmcd_narrow")

	function hg.AddFlash(eyepos, dot, pos, time, size)
		time = time or 20
		size = size or 1000--pixels
		size = size / math.max(pos:Distance(eyepos) / 64,0.01) * (dot^2)
		local taint = math.max(200 - size,0) / 200 * time * 0.9
		local scr = pos:ToScreen()

		local entry = {x = scr.x, y = scr.y, time = CurTime() + time - taint, lentime = time, size = size}
		table.insert(hg.flashes, entry)
		return entry
	end

	-- MeleeCity directional head-trauma flash
	net.Receive("headtrauma_flash", function()
		local pos = net.ReadVector()
		local time = net.ReadFloat()
		local size = net.ReadInt(20)
		local ply = LocalPlayer()

		if not IsValid(ply) then return end

		local entry = hg.AddFlash(ply:EyePos(), 1, pos, time, size)
		-- much fainter and without the flicker for people who are sensitive to light (cl_impact_frames.lua)
		if hg.ReducedFlashes and hg.ReducedFlashes() then entry.faint = 0.2 end
		-- trigger dazed blinking
		hg = hg or {}
		hg.dazedUntil = CurTime() + math.max(time * 4, 4)
	end)

	local flash
	local mat = Material("sprites/orangeflare1_gmod")
	local mat2 = Material("sprites/glow04_noz")

	amtflashed = 0
	amtflashed2 = 0
	
	hook.Add("Player_Death","huyhuyhuy",function(ply)
		if ply == LocalPlayer() then
			hg.flashes = {}
			amtflashed = 0
			amtflashed2 = 0
		end
	end)

	hook.Add("PreCleanupMap", "noflashesforyouMreowe", function()
		hg.flashes = {}
		amtflashed = 0
		amtflashed2 = 0
	end)

	hook.Add("Post Post Pre Post Processing","flasheseffect",function()
		if not IsValid(lply) or not lply:Alive() then
			if next(hg.flashes) then hg.flashes = {} end
			amtflashed, amtflashed2 = 0, 0
			return
		end
		amtflashed = 0
		if #hg.flashes == 0 and amtflashed2 <= 0 then return end
		-- Compact in draw order. Expired entries must leave the list before
		-- the second pass uses its size to calculate opacity.
		local now, count = CurTime(), 0
		for i = 1, #hg.flashes do
			local entry = hg.flashes[i]
			if (entry.time or 0) > now and (entry.lentime or 0) > 0 then
				count = count + 1
				hg.flashes[count] = entry
				entry.animpos = (entry.time - now) / entry.lentime
				amtflashed = amtflashed + entry.animpos * entry.size / 5000 * (entry.faint or 1)
			end
		end
		for i = #hg.flashes, count + 1, -1 do hg.flashes[i] = nil end
		amtflashed = amtflashed + amtflashed2
		amtflashed2 = math.min(math.Approach(amtflashed2, 0, FrameTime() / 20),2)
		
		if amtflashed < 0.8 then
			tab["$pp_colour_brightness"] = 0 - math.max(amtflashed - 0.1,0)
			DrawColorModify(tab)
		end

		//amtflashed = math.max(amtflashed - math.ease.InOutCubic(math.max(0, math.sin(CurTime() * 1) - 0.6) / 0.4),0)

		for i = 1, #hg.flashes do
			flash = hg.flashes[i]
			
			local animpos = flash.animpos
			local size = flash.size

			local huy = (1 - animpos) * -100
			surface.SetMaterial(mat)
			surface.SetDrawColor(255, 255, 255, (animpos * 255 + (flash.faint and 0 or math.Rand(-10,10)) * animpos) * (flash.faint or 1) * (0.5 / #hg.flashes) * (amtflashed < 0.8 and 1.5 or 1))
			surface.DrawTexturedRect(flash.x - size / 2 + huy, flash.y - size / 2 + huy, size, size)
			surface.SetMaterial(mat2)
			surface.DrawTexturedRect(flash.x - size / 2 + huy, flash.y - size / 2 + huy, size, size)
		end
	end)
--//

--\\ Jump Gun viewpunch
	hg_jump_gun_viewpunch = CreateConVar("hg_jump_gun_viewpunch", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Jump viewpunch var", 0, 1)

	hook.Add("OnPlayerJump", "hg.JumpGunViewpunch", function(ply)
		if hg.IsLocal(ply) and hg_jump_gun_viewpunch:GetBool() and IsFirstTimePredicted() then
			ViewPunch(Angle(-1,0,0))
			ViewPunch2(Angle(math.random(3,5),math.Rand(-2,0.5),0))
		end
	end)
--//