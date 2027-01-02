local view = render.GetViewSetup()
local whitelist = {
	weapon_physgun = true,
	gmod_tool = true,
	gmod_camera = true,
	weapon_crowbar = true,
	weapon_pistol = true,
	weapon_crossbow = true,
	gmod_smoothcamera = true,
	none = true
}

local vecZero, vecFull = Vector(0.001, 0.001, 0.001), Vector(1, 1, 1)
 
local CameraTransformApply
local hook_Run = hook.Run
local result
local util_TraceLine, util_TraceHull = util.TraceLine, util.TraceHull
local math_Clamp = math.Clamp
local Round, Max, abs = math.Round, math.max, math.abs
local compression = 12
local traceBuilder = {
	filter = lply,
	mins = -Vector(5, 5, 5),
	maxs = Vector(5, 5, 5),
	mask = MASK_SOLID,
	collisiongroup = COLLISION_GROUP_DEBRIS
}

local anglesYaw = Angle(0, 0, 0)
local vecVel = Vector(0, 0, 0)
local angVel = Angle(0, 0, 0)
local limit = 4
local sideMul = 5
local eyeAngL = Angle(0, 0, 0)
local IsValid = IsValid

local hg_fov = ConVarExists("hg_fov") and GetConVar("hg_fov") or CreateClientConVar("hg_fov", "70", true, false, "Change first-person field of view", 75, 120)
local hg_realismcam = ConVarExists("hg_realismcam") and GetConVar("hg_realismcam") or CreateClientConVar("hg_realismcam", "0", true, false, "Toggle realism first-person camera view", 0, 1)
local hg_gopro = ConVarExists("hg_gopro") and GetConVar("hg_gopro") or CreateClientConVar("hg_gopro", "0", true, false, "Toggle GoPro-like first-person camera view", 0, 1)
local hg_gopro_x = CreateClientConVar("hg_gopro_x", "0", true, false, "GoPro camera X setting", -10, 10)
local hg_gopro_y = CreateClientConVar("hg_gopro_y", "0", true, false, "GoPro camera Y setting", -10, 10)
local hg_gopro_z = CreateClientConVar("hg_gopro_z", "0", true, false, "GoPro camera Z setting", -10, 10)

local oldview = render.GetViewSetup()
local breathing_amount = 0
local walk_amount = 0
local curTime = CurTime()
local curTime2 = CurTime()
local angfuk23 = Angle(0,0,0)
local vecdiff = Vector(0, 0, 0)
angle_difference_localvec = Vector(0, 0, 0)
angle_difference_localvec2 = Vector(0, 0, 0)
angle_difference = Angle(0, 0, 0)
angle_difference2 = Angle(0, 0, 0)
position_difference = Vector(0, 0, 0)
position_difference2 = Vector(0, 0, 0)
position_difference23 = Vector(0, 0, 0)
position_difference3 = Vector(0, 0, 0)

offsetView = offsetView or Angle(0, 0, 0)

camera_position_addition = Vector(0,0,0)

local swayAng = Angle(0, 0, 0)
hook.Add("Camera", "Weapon", function(ply, ...)
	local ply = ply or lply
	wep = ply:GetActiveWeapon()
	if wep.Camera then return wep:Camera(...) end
end)

hook.Add("MotionBlur", "Weapon", function(x,y,w,z)
	wep = lply:GetActiveWeapon()
	if wep.Blur then return wep:Blur(x,y,w,z) end
end)

hook.Add("GetMotionBlurValues", "MotionBlurEffect", function( x, y, w, z)
    local blur = hook_Run("MotionBlur",x,y,w,z)
	if blur then
		return blur[1],blur[2],blur[3],blur[4]
	end
end)

local TickInterval = engine.TickInterval

-- local hg.clamp = hg.hg.clamp

local lerpholdbreath = 1

local velocityAdd = Vector()
local velocityAddVel = Vector()
local walkLerped = 0
local walkTime = 0

local lerped_ang = Angle(0,0,0)
function HGAddView(ply, origin, angles, velLen)
	if ply:Alive() then
		local ent = hg.GetCurrentCharacter(ply)
		local org = ply.organism or {}
		local pulse = org.pulse or 70
		local adrenaline = org.adrenaline or 0
		local temp = org.temperature or 36.6
		local o2 = org.o2 and org.o2[1] or 30
		local analgesia = org.analgesia or 0

		local wep = ply:GetActiveWeapon()
		local inSight = IsValid(wep) and wep.IsZoom and wep:IsZoom()

		--breathing_amount = breathing_amount + math.max((math.Clamp(pulse, 0, 80) / 120 / 30 + velLen / 100 - (30 - o2) / 3000), 0)
		local breathing_amount = math.sin((org.pulsethink or 0) + 0.8) * (math.max(((org.heartbeat or 0) / 120 - 1) * 0.05, 0) + math.Clamp((org.stamina and org.stamina[1] and (1 - math.min(1, org.stamina[1] / (org.stamina.max * 0.75))) or 1), 0, 0.5))
		--walk_amount = walk_amount + velLen / 100

		--[[camera_position_addition[1] = 0
		camera_position_addition[2] = 0
		camera_position_addition[3] = 0]]
		
		camera_position_addition[1] = 0
		camera_position_addition[2] = 0
		camera_position_addition[3] = (math.sin(breathing_amount + math.pi)) * 0.5

		local spine = ply:LookupBone("ValveBiped.Bip01_Spine")
		local spinem = spine and ply:GetBoneMatrix(spine)
		local anga2 = spinem and spinem:GetAngles() or Angle(-90, ply:EyeAngles().y, 0)
		anga2:RotateAroundAxis(anga2:Right(), 90)
		--anga2[1] = 0
		camera_position_addition:Rotate(anga2)

		origin:Add(camera_position_addition)

		-- View sway toned down a little from the 1:1 meleecity v1 port
		-- (0.6 = 40% less eye shake / breathing sway, punch inherits the scale).
		local sway = 0.6 * (hg.NicotineSway and hg.NicotineSway() or 1)
		local ang = AngleRand(-0.1, 0.1) * math.Rand(0, math.min(adrenaline, 1)) * sway
		ang[1] = ang[1] + breathing_amount * sway
		ang[3] = 0

		lerped_ang = LerpFT(0.2, lerped_ang, ang * (inSight and 1 or 1) * math.max(org.recoilmul or 1, 0.1))

		-- view sway ported from meleecity v1: temperature / adrenaline
		-- shaking, the breathing eye sway and the recoil view punch
		-- fractured: this was a new random angle on every frame, for everybody a little cold or a little
		-- excited. The cold has its own shudder (organism/sh_shiver.lua); adrenaline has to be high for
		-- it, and it is a tremor that comes and goes
		local high = math.Clamp((adrenaline - 1.2) / 2.5, 0, 1)
		if high > 0 then
			local now = CurTime()
			local wave = math.max(math.sin(now * 0.9) * math.sin(now * 0.37 + 1), 0)
			ang[3] = ang[3] + (math.sin(now * 37) * 0.6 + math.sin(now * 51 + 2) * 0.4) * 0.11 * high * wave * sway
		end

		-- Do NOT add the sway to the real eye angles. Every frame used to do
		-- ply:SetEyeAngles(ply:EyeAngles() + lerped_ang / 2), which integrated
		-- the breathing/adrenaline sway into the player's actual view and made
		-- the camera drift (downwards) forever. The sway is applied to the
		-- rendered view only.
		angles:Add(ang)
		ViewPunch2(lerped_ang * 2)

		--[[if hg_realismcam:GetBool() then
			origin = origin + angle_difference_localvec2 * 100
		end]]

		local vel = ent:GetVelocity()
		local vellen = vel:Length()
	
		local vellenlerp = velocityAdd and velocityAdd:Length() or vellen
		
		walkLerped = LerpFT(0.1, walkLerped, ply:InVehicle() and 0 or vellenlerp * 100)
		
		local walk = math.Clamp(walkLerped / 100, 0, 1)
		
		walkTime = walkTime + walk * FrameTime() * 2 * game.GetTimeScale() * (ply:OnGround() and 1 or 0)
		
		velocityAddVel = LerpFT(0.9, velocityAddVel * 0.9, -vel * 0.1)
	
		velocityAdd = LerpFT(0.1, velocityAdd, velocityAddVel)
	
		if ply:IsSprinting() then
			walk = walk * 1
		end
	
		local huy = walkTime
		
		local x, y = math.cos(huy) * math.sin(huy) * walk * 1, math.sin(huy) * walk * 1
		local x2, y2 = math.cos(huy) * math.sin(huy) * walk + math.sin(huy + 0.25) * 0.25 * walk, math.sin(huy) * walk + math.cos(huy) * 0.25 * walk

		//angles[1] = angles[1] + x * 1
		//angles[2] = angles[2] + y * 1
		ViewPunch4(Angle(y2, x2, x2 * 50) * 0.0005 * (ishgweapon(wep) and 1.5 or 1))

		local music = hg.DynamicMusicV2.Player.GetTrack()

		if music then
			local layer = hg.DynamicMusicV2.Player.Layers[1] and hg.DynamicMusicV2.Player.Layers[1][2] or false

			if layer then
				local offset = music.Offset or 0
				local bpm = music.BPM or 140
				local intensity = 1 - ((layer:GetTime() - offset) / 60 * bpm)
				intensity = (intensity - math.Round(intensity)) % 1
				intensity = math.Clamp((intensity * 0.25 + 0.75), 0, 1)
				intensity = math.ease.InExpo(intensity) * 1
			
			--angles[1] = angles[1] + intensity * 1
			end
		end

		ply.xMove = x

		if(ply.MovementInertiaAddView)then
			angles = angles + ply.MovementInertiaAddView
			ply.MovementInertiaAddView.r = Lerp(FrameTime() * 5, ply.MovementInertiaAddView.r, 0)
			ply.MovementInertiaAddView.p = Lerp(FrameTime() * 5, ply.MovementInertiaAddView.p, 0)
		end
	else
		if(ply.MovementInertiaAddView)then
			ply.MovementInertiaAddView.r = 0
			ply.MovementInertiaAddView.p = 0
		end
	end

	local ply_override, origin_override, angles_override = hook.Run("HGAddView", ply, origin, angles)
	if origin_override ~= nil then
		origin, angles = origin_override, angles_override
	end
	
	return origin, angles
end

hook.Add("ShouldDrawLocalPlayer","drawlocalplayeralways",function(ply)
	--return true
end)
local materialsWheelDirve = {
	["dirt"] = true, ["sand"] = true, ["grass"] = true
}

LookX, LookY = 0, 0
local altlook = false

lerpfovadd = 0
local CalcView
local oldVechicleAng = Angle(0,0,0)
local viewOverride

local hg_thirdperson = ConVarExists("hg_thirdperson") and GetConVar("hg_thirdperson") or CreateClientConVar("hg_thirdperson", "0", true, false, "Toggle third-person camera view", 0, 1)
local hg_legacycam = ConVarExists("hg_legacycam") and GetConVar("hg_legacycam") or CreateConVar("hg_legacycam", 0, FCVAR_REPLICATED, "Toggle legacy first-person camera view if hg_thirdperson is enabled", 0, 1)
-- Third person is for playing alone. This file creates the setting first, as one of the player's own:
-- on a server anybody could switch it on in the console and look round corners. Ask here, never the setting
local alone = game.SinglePlayer()
function hg.ThirdPerson() return alone and hg_thirdperson:GetBool() end
local lerpasad = 0

hook.Remove("CalcView", "wac_air_calcview")
hook.Remove("CreateMove", "wac_cl_seatswitch_centerview")
//PrintTable(wac)

local lerpaim = 1
local hg_leancam_mul = ConVarExists("hg_leancam_mul") and GetConVar("hg_leancam_mul") or CreateClientConVar("hg_leancam_mul", "7", true, false, "Multiply first-person camera view leaning angle", -10, 10)
zooming = false
lerpfovadd2 = 0

local lastZoomEyes = nil
local function SyncZoomEyes()
	if lastZoomEyes == zooming then return end
	lastZoomEyes = zooming
	if not net then return end
	net.Start("HG_ZoomEyes")
		net.WriteBool(zooming)
	net.SendToServer()
end

concommand.Add("+hg_zoom",function()
	zooming = true
	SyncZoomEyes()
end)

concommand.Add("-hg_zoom",function()
	zooming = false
	SyncZoomEyes()
end)

concommand.Add("hg_zoom",function()
	zooming = not zooming
	SyncZoomEyes()
end)

-- (the GoPro: cl_gopro.lua)
local hg_allow_gopro = GetConVar("hg_allow_gopro")

local hg_coolcamera = ConVarExists("hg_coolcamera") and GetConVar("hg_coolcamera") or CreateConVar("hg_coolcamera", 0, FCVAR_ARCHIVE + FCVAR_REPLICATED, "Cool camera movement", 0, 5)

CalcView = function(ply, origin, angles, fov, znear, zfar)
	if g_VR and g_VR.active then return end
	if GetViewEntity() ~= (ply or LocalPlayer()) then return end

	local view = {
		["origin"] = origin,
		["angles"] = angles,
		["fov"] = fov,
		["znear"] = znear,
		["zfar"] = zfar,
		["drawviewer"] = false,
	}

	if drive.CalcView(ply, view) then return view end

	local rlEnt = hg.GetCurrentCharacter(ply)
	lerpfovadd = LerpFT(0.01, lerpfovadd, (ply:IsSprinting() and rlEnt == ply and rlEnt:GetVelocity():LengthSqr() > 1500 and 10 or 0) - ( ply.organism and (ply.organism and (((ply.organism.immobilization or 0) / 4) - (ply.organism.adrenaline or 0) * 5 - (ply.organism.noradrenaline or 0) * 15)) or 0) / 2 - (ply.suiciding and (ply:GetNetVar("suicide_time",CurTime()) < CurTime()) and (1 - math.max(ply:GetNetVar("suicide_time",CurTime()) + 8 - CurTime(),0) / 8) * 20 or 0))
	lerpfovadd2 = LerpFT(0.1, lerpfovadd2, zooming and -25 or 0)

	fov = hg_fov:GetInt()
	
	if not IsValid(ply) then return end
	//do return end

	--print(ply, ply.FakeRagdoll, ply:GetNWEntity("FakeRagdoll"))
	
	if LocalPlayer().lean and math.abs(LocalPlayer().lean) < 0.01 then
		oldlean = 0
		lean_lerp = 0
	end

	--angles.roll = (turned and 180 or 0) + lean_lerp * 10

	local vpang = GetViewPunchAngles2() + GetViewPunchAngles3()
	--vpang[3] = 0



	-- a mode with cameras of its own for the dead (Beatdown)
	if not lply:Alive() then
		local round = CurrentRound and CurrentRound()
		if round and round.SpectView then
			local own = round:SpectView(lply, origin, angles, fov)
			-- (seen from outside: whoever is watched keeps head, hat and gloves)
			hg.spectOutside = own and FrameNumber() or nil
			if own then return own end
		end
	end

	if IsValid(follow) then
		return hg.CalcViewFake(ply, origin, angles, fov, znear, zfar)
	end
	if ply:InVehicle() then
		ply.lockcamera = false//true
	else
		ply.lockcamera = false
	end

	if not ply:Alive() and not follow then
		if lply:GetNWInt("viewmode",0) == 1 then
			ply = lply:GetNWEntity("spect",NULL)
			
			if IsValid(ply) then
				origin = ply:EyePos()
				angles = ply:EyeAngles()
				--lply:SetEyeAngles(ply:EyeAngles())
			end
		else
			return hook.Run("HG_CalcView", lply, origin, angles, fov, znear, zfar)
		end
	end

	if not IsValid(ply) or not ply.LookupBone or not ply:LookupBone("ValveBiped.Bip01_Head1") then return end
	
	if not ply.GetAimVector then return end

	local firstPerson = GetViewEntity() == lply

	local fova = {0}
	hook.Run("HG_CalcView", ply, origin, angles, fova, znear, zfar)
	
	if not firstPerson then return end
	
	att = ply:GetAttachment(ply:LookupAttachment("eyes"))
	if not att or not istable(att) then return end
	
	--ply:SetupBones()
	--selfdraw = true
	--ply:DrawModel()
	--selfdraw = nil
	//hg.DoTPIK(lply, lply)
	local tr, hullcheck, headm = hg.eyeTrace(ply, 10, ply, att.Ang)
	
	--[[if hg_realismcam:GetBool() and ishgweapon(ply:GetActiveWeapon()) then
		tr = hg.torsoTrace(ply)
		local huy = angles[3]
		angles = tr.Normal:Angle()
		angles[3] = huy
		local att = ply:GetAttachment(ply:LookupAttachment("eyes"))
		angles = LerpAngle(0.5, angles, att.Ang)
	end]]

	local eyePos = tr.StartPos
	local vehicle = ply:GetVehicle()
	local vehiclebase = ply.GetSimfphys and ply:GetSimfphys() or nil
	local BadSurfaceDrive = false
	local vel = ply:GetMoveType() ~= MOVETYPE_NOCLIP and ( ( ply:InVehicle() and -vehicle:GetVelocity() or -ply:GetVelocity()) / (ply:InVehicle() and (BadSurfaceDrive and 150 or 550) or 200)) or vector_origin

	//local ent = tr.Entity
	//if IsValid(ent) then
	//	debugoverlay.Line(ent:GetPos(), ent:GetPos() + ent:GetAngles():Forward() * 102, 1, color_white, false)
	//end

	if IsValid(vehicle) then
		if IsValid(vehiclebase) then
			vehicle = vehiclebase
		end
		local tr = util.TraceLine( {
			start = vehicle:GetPos(),
			endpos = vehicle:GetPos() + vector_up * -75,
			mask = MASK_SOLID_BRUSHONLY,
		} )
		local surfaces = util.GetSurfacePropName( tr.SurfaceProps )
		if materialsWheelDirve[surfaces] then
			BadSurfaceDrive = true
		end
		local angPunch = vehicle:GetAngles()
		--oldVechicleAng = angPunch
		angPunch:Sub(oldVechicleAng)
		angPunch:Normalize()
		angPunch:Div(5) -- Ставьте это на 1 чтобы врубить блевота мод
		
		--print(angPunch)
		local PunchFinal = -angPunch
		--print(PunchFinal)
		ViewPunch2(PunchFinal)
		ViewPunch(PunchFinal)
		oldVechicleAng = vehicle:GetAngles()
		--oldVechicleAng:Normalize()
		vel = vehicle:GetVelocity() / (BadSurfaceDrive and 350 or 550)
	end

	local velLen = vel:Length()
	--print()
	ViewPunch(AngleRand(-1,1) * velLen / (BadSurfaceDrive and 5 or 50))

	eyePos:Add(VectorRand() * ( (ply:InVehicle() or velLen > 2) and (velLen +( ply:InVehicle() and 0 or - 2)) / (ply:InVehicle() and 50 or 10) or 0))
	hg.clamp(vel, limit)
	angles = ply:InVehicle() and ply:GetAimVector():AngleEx(vehicle:GetUp()) or angles

	--angles = angles + Angle(LookY,-LookX,0)
	
	hg.cam_things(ply,view,angles)
	--print(ply:EyeAngles())
	if not RENDERSCENE then
		--[[local CamControl = hook.Run("HG_CalcView",ply, origin, angles, fov, znear, zfar)
		if CamControl ~= nil then
			return CamControl
		end]]

		local HuyControl = (zb and zb.OverrideCalcView) and zb.OverrideCalcView(ply, origin, angles, fov, znear, zfar)
		if HuyControl ~= nil then
			return HuyControl
		end
	end

	--ply:ManipulateBoneScale(ply:LookupBone("ValveBiped.Bip01_Head1"), firstPerson and (not hg_thirdperson:GetBool() or hg_legacycam:GetBool() or lerpaim < 0.3) and vecZero or vecFull)

	--local angle = tr.Normal:Angle()
	--angle[3] = angles[3]

	if hg.ThirdPerson() then
		if not ply.lean then ply.lean = 0 end
		lerpaim = LerpFT(0.1, lerpaim, (not IsAimingNoScope(ply)) and 1 or (hg_legacycam:GetBool() and 1 or 0))
		leanmul1 = ((ply.lean < 0 and ply.lean * 2.2 or 0) + 1)
		leanmul2 = ((ply.lean > 0 and ply.lean * 1.2 or 0) + 1)
		origin = origin + ((angles:Forward() * -50 + angles:Right() * 18 * (leanmul1) * leanmul2))
		view = hook.Run("Camera", ply, view.origin, view.angles, view, vector_origin) or view
		lerpasad = Lerp(0.1, lerpasad, ((IsAimingNoScope(ply) or hg_legacycam:GetBool()) and 0.001 or 1))

		local trace = util.TraceLine({
			start = ply:GetShootPos(),
			endpos = origin,
			filter = ply,
			mask = MASK_SOLID_BRUSHONLY
		})
		
		if trace.Hit then
			origin = trace.HitPos - (origin - ply:GetShootPos()):GetNormalized() * 5
		end

		view.origin = origin
		view.angles = angles
		view.drawviewer = true
		view.fov = 50 + lerpfovadd + lerpfovadd2 + (lerpaim * 30)
		view.znear = 0.7
		if hg.KickView then hg.KickView(ply, view, 0.5) end
		return view
	end

	view.znear = 1
	view.zfar = zfar
	view.fov = math.Clamp(hg_fov:GetFloat(),75,120) + fova[1] + lerpfovadd + lerpfovadd2
	view.drawviewer = true--not hullcheck.Hit
	view.origin = origin
	view.angles = angles

	--local fixVal = math.min(math.max(angles[1] -30,0),40)/40
	--fixLerp = LerpFT(.4,fixLerp, fixVal)
	--local fixBlinkingModel = angles:Forward() * (-8 * fixLerp) + angles:Up()* (2 * fixLerp)
	--eyePos:Add( fixBlinkingModel )

	--view.fov = view.fov - 10 * fixVal
	
	if !(ply:InVehicle() and hg.NoCameraInCar(ply:GetVehicle())) then
		result = hook_Run("Camera", ply, eyePos, angles, view, velLen * 200)
	end

	--if not RENDERSCENE then
	view.origin, view.angles = HGAddView(ply, view.origin, view.angles, velLen)
	--end
	
	realangle = realangle or lply:EyeAngles()

	if GetCoolCameraBool() then
		view.angles = realangle + GetViewPunchAngles() * 0.4 + vpang
		view.angles[3] = view.angles[3] - GetViewPunchAngles4()[3]
		angles = view.angles
	end

	-- (about the upright axis: looking down and to the side used to lay the view on its side)
	-- the eyes go round the neck with the head, or the own neck is in the way over the shoulder
	if LookX ~= 0 then
		local ent = hg.GetCurrentCharacter(ply)
		local bone = IsValid(ent) and ent:LookupBone("ValveBiped.Bip01_Neck1")
		local at = bone and ent:GetBoneMatrix(bone)
		if at then
			local off = view.origin - at:GetTranslation()
			if off:Length2DSqr() < 400 then
				-- (never closer to the neck than a face is)
				local flat = Vector(off.x, off.y, 0)
				local far = flat:Length()
				local want = math.max(far, 5.5)
				flat = far > 0.5 and flat * (want / far) or Angle(0, view.angles[2], 0):Forward() * want
				flat:Rotate(Angle(0, -LookX, 0))
				local to = at:GetTranslation() + flat
				local k = math.min(math.abs(LookX) / 30, 1)
				view.origin = LerpVector(k, view.origin, Vector(to.x, to.y, view.origin.z))
			end
		end
	end
	view.angles[2] = view.angles[2] - LookX
	view.angles[1] = math.Clamp(view.angles[1] + LookY, -89, 89)
	--[[if lply:InVehicle() then
		local FPersPos =  lply:GetAttachment(lply:LookupAttachment( "eyes" ))
		view.origin = FPersPos.Pos
		view.angles = FPersPos.Ang
		return view
	end--]]
	if hg.LensOn and hg.LensOn() then -- (the GoPro, or the body cam of the police: cl_gopro.lua)
		-- (this file can be loaded before the setting exists: looked up here, or the police see nothing)
		hg_allow_gopro = hg_allow_gopro or GetConVar("hg_allow_gopro")
		if not hg.GoPro.Worn(ply) and not (hg_allow_gopro and hg_allow_gopro:GetBool()) then
			RunConsoleCommand("hg_gopro", 0) -- i ain't gonna make over 9999 exceptions for hg_allow_gopro convar
			return
		end

		local cam = GoProCam(ply, origin, view.angles, lerpfovadd2)
		if cam then return cam end
	end

	if result == view then
		if hg.KickView then hg.KickView(ply, view) end
		traceBuilder.start = origin
		traceBuilder.endpos = view.origin
		local trace = hg.hullCheck(ply:EyePos() - vector_up * 10,view.origin,ply)
		view.origin = trace.HitPos
		
		view.angles:Add(-vpang)
		view.angles[3] = view.angles[3] + GetViewPunchAngles4()[3]
		hook_Run("PostHGCalcView", ply, view)
		return view
	end

	view.origin = eyePos
	view.angles = angles
	if hg.KickView then hg.KickView(ply, view) end

	view.angles:Add(-vpang)
	view.angles[3] = view.angles[3] + GetViewPunchAngles4()[3]

	wep = ply:GetActiveWeapon()
	if IsValid(wep) and whitelist[wep:GetClass()] then return end
	result = hook_Run("PostPostHGCalcView", ply, view)
	if result then
		return result
	end

	return view
end

local angleZero = Angle(0,0,0)
local torsoOld

function hg.cam_things(ply, view, angles)
	local wep = ply:GetActiveWeapon()
	local eyeAngs = ply:EyeAngles()
	eyeAngs[3] = 0
	local oldviewa = oldview or view
	local ent = hg.GetCurrentCharacter(ply)
	if not ent:LookupBone("ValveBiped.Bip01_Spine") then return end
	if not ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Spine")) then return end
	local torso = ent:GetBoneMatrix(ent:LookupBone("ValveBiped.Bip01_Spine")):GetAngles()
	--local oldorigin = originnew or ply:EyePos()
	oldviewa = not ply:Alive() and view or oldviewa
	
	local different, _ = WorldToLocal(eyeAngs:Forward(), angle_zero, (eyeAnglesOld or eyeAngs):Forward(), angle_zero)
	local different2, _ = WorldToLocal(torso:Forward(), angle_zero, (torsoOld or torso):Forward(), angle_zero)
	local _, localAng = WorldToLocal(vector_origin, eyeAngs, vector_origin, eyeAnglesOld or eyeAngs)

	torsoOld = torso

	local fthuy = ftlerped * 150 * game.GetTimeScale()--hg.FrameTimeClamped() * 300
	fthuy = math.max(0.0001, fthuy) -- WHAT IF...
	
	angle_difference_localvec = LerpVectorFT(0.08, angle_difference_localvec, -different / (fthuy))
	angle_difference_localvec2 = LerpVectorFT(0.08, angle_difference_localvec2, -different2 / (fthuy))
	angle_difference = LerpAngleFT(0.08, angle_difference, localAng * 2 / (fthuy))
	angle_difference2 = LerpAngleFT(0.1, angle_difference2, localAng * 2 / (fthuy))
	local vela = -(hg.GetCurrentCharacter(ply):GetVelocity() / 50)
	position_difference = LerpVectorFT(0.15, position_difference, vela)
	position_difference2 = LerpVectorFT(0.05, position_difference2, vela)
	position_difference23 = ply:EyeAngles():Right() * math.Clamp(position_difference2:Dot(ply:EyeAngles():Right()), -4, 4) + ply:EyeAngles():Up() * math.Clamp(position_difference2:Dot(ply:EyeAngles():Up()), -4, 4)
	--if hg.GetCurrentCharacter(ply) ~= ply then position_difference:Zero() end

	table.CopyFromTo(view, oldview)
	--originnew = ply:GetPos()

	position_difference3[1] = 0
	position_difference3[3] = 0
	position_difference3[2] = position_difference:Dot(eyeAngs:Right())-- * (fthuy)
	
	hg.clamp(position_difference, 2)
	hg.clamp(position_difference3, 5)
	hg.clamp(angle_difference_localvec, 10)
	hg.clamp(angle_difference, 10)
	hg.clamp(angle_difference2, 10)
	
	if not hg.KeyDown(ply, IN_SPEED) then
		offsetView[1] = math_Clamp(offsetView[1] - angle_difference2[1] / 18, -2, 2)
		offsetView[2] = math_Clamp(offsetView[2] - angle_difference2[2] / 18, -4, 4)
	end

	offsetView = LerpFT(0.001,offsetView,angleZero)

	eyeAnglesOld = eyeAngs
	local position_differencedot = position_difference:Dot(angles:Right()) * 2
	angles[3] = angles[3] - angle_difference[2] * 2.5
	--angles[3] = angles[3] - position_differencedot
	angles[3] = angles[3] - (lean_lerp or 0) * hg_leancam_mul:GetInt()
end

concommand.Add("+altlook",function()
	altlook = true
end)
concommand.Add("-altlook",function()
	altlook = false
end)

-- (what the mouse does while it is held, and the body that goes with it: cl_look_pose.lua)
function hg.AltLooking() return altlook end

hg.CalcView = CalcView
hook.Add("CalcView", "homigrad-view", function(ply, origin, angles, fov, znear, zfar)
	local viewa = viewOverride
	viewOverride = nil
	return viewa or CalcView(ply, origin, angles, fov, znear, zfar)
end)

local hook_Run = hook.Run
local render_RenderView = render.RenderView
local renderView = {
	x = 0,
	y = 0,
	drawhud = true,
	drawviewmodel = true,
	dopostprocess = true,
	drawmonitors = true,
	fov = 100
}
local fliprt = GetRenderTarget( "fb_flipped", ScrW(), ScrH(), false )
local fliprtmat = CreateMaterial(
    "fliprtmat",
    "UnlitGeneric",
    {
        [ '$basetexture' ] = fliprt,
        [ '$basetexturetransform' ] = "center .5 .5 scale -1 1 rotate 0 translate 0 0",
    }
)

local invertCam = CreateClientConVar("hg_cheats","0",false,false,"Toggle uselezz cheats",0,1)

hook.Add("HG.InputMouseApply","ASdInvert",function(tbl)
	if invertCam:GetBool() then
		tbl.x = -tbl.x
		--print("huy")
		--return true
	end
end)

hook.Add( "CreateMove", "flipmove", function( cmd )	
	if invertCam:GetBool() then
		cmd:SetSideMove( -cmd:GetSideMove() )
	end
end)

--local hg_norenderoverride = ConVarExists("hg_norenderoverride") and GetConVar("hg_norenderoverride") or CreateClientConVar("hg_norenderoverride", 0, true, false, "if you have lags you can try turning that on", 0, 1)
local mapswithfog = { -- Надо от сервер сайда сделать...
	--["gm_freespace_09_super_extended_night"] = 5500,
	--["gm_white_forest_countryside"] = 6000,
	--["gm_york_remaster"] = 9500,
	--["gm_city_of_silence"] = 1500,
	----["gm_construct"] = 8000,
	--["gm_fork"] = 9500,
	--["rp_zapolye_v2"] = 7500
}
--GlobalRenderOverideTickOFF = true
local zfar = mapswithfog[game.GetMap()] or 0
local map = game.GetMap()

local entmeta = FindMetaTable("Entity")
local eyepos = entmeta.EyePos
local eyeangles = entmeta.EyeAngles
local fLPly = LocalPlayer
local IsValid = IsValid
local function renderscene(pos, angle, fov)
	-- a menu nobody can see through: do not draw the world for nothing
	if hg.WorldCovered and hg.WorldCovered() then
		render.Clear(0, 0, 0, 255, true, true)
		return true
	end
	lply = IsValid(lply) and lply or fLPly()
	if not IsValid(lply) then return end
	
	pos = eyepos(lply)
	angle = eyeangles(lply)
	-- somebody else holds the camera (cl_killcam.lua)
	local other = hg.SceneView and hg.SceneView()
	if other then fov = other.fov or fov end
	local view = other or CalcView(lply, pos, angle, fov)
	viewOverride = view
	hg.OtherEye = nil
	hg.viewAt = view and view.origin -- (hg.ThroughOwnEyes in cl_fist_pose.lua)
	
	local invert = invertCam:GetBool()
	
	RENDERSCENE = nil
	if not view or not isvector(view.origin) or not isangle(view.angles) then return end
	local oldrt
	if invert then
		oldrt = render.GetRenderTarget()
		render.SetRenderTarget( fliprt )
	end

	--hook.Run("HG_RenderScene", pos, angle, fov)

	renderView.w, renderView.h = ScrW(), ScrH()
	renderView.fov = fov
	renderView.origin = view.origin
	renderView.angles = view.angles
	if mapswithfog[map] then
		renderView.zfar = zfar
	end
	-- the black start of a round: the HUD has to be drawn, the world behind it does not
	local black = hg.WorldBlack and hg.WorldBlack()
	if black then renderView.zfar = 16
	elseif not mapswithfog[map] then renderView.zfar = nil end
	//local cur = hg.GetCurrentCharacter(lply)
	//if cur == lply then hg.renderOverride(cur, lply) end

	local previous = lply.norender
	lply.norender = true
	local ok, err = pcall(render_RenderView, renderView)
	lply.norender = previous
	if not ok then
		if invert then render.SetRenderTarget(oldrt) end
		error(err, 0)
	end

	if invert then
		render.SetRenderTarget( oldrt )
		fliprtmat:SetTexture( "$basetexture", fliprt )
		render.SetMaterial( fliprtmat )
		render.DrawScreenQuad()
	end

	return true
end


--[[cvars.AddChangeCallback( "hg_norenderoverride", function(cvar, old, new)
	if tonumber(new) == 0 then
		hook.Add("RenderScene", "jopa", renderscene)
	else
		--hook.Remove("RenderScene", "jopa")
	end
end, "huynuck")]]

hook.Add("RenderScene", "jopa", renderscene)

local vector_zero = Vector(0,0,0)

local n = 35
local color = Color(render.GetFogColor())
local fogcolor = Color(render.GetFogColor())
local tbl = {}
local function DrawFog(bDepth, bSkybox)
	if not mapswithfog[map] then return end
	--if ( bSkybox ) then return end

	render.SetColorMaterial()

	local view = render.GetViewSetup()
	local pos = view.origin
	local ang = view.angles

	zfar = LerpFT(0.005, zfar, not util.IsSkyboxVisibleFromPoint( pos ) and 15000 or mapswithfog[map])

	local zfar = zfar-(mapswithfog[map]/2.5)
	for i = 1, n do
		tbl[i] = tbl[i] or ColorAlpha(color, (i/n) * 110 )
		--tbl[i]["r"] = fogcolor["r"]
		--tbl[i]["g"] = fogcolor["g"]
		--tbl[i]["b"] = fogcolor["b"]
		render.DrawSphere( pos, -(zfar+((i-1)*(n))), 15, 15, tbl[i] )
	end
	--local clr1, clr2, clr3 = render.GetFogColor()
	--fogcolor["r"] = clr1
	--fogcolor["g"] = clr2
	--fogcolor["b"] = clr3
end
hook.Add( "PreDrawTranslucentRenderables", "FPS_Fog", function( bDepth, bSkybox )
	DrawFog(bDepth, bSkybox)
end )

--hook.Add( "PreDrawOpaqueRenderables", "FPS_Fog", function( bDepth, bSkybox )
--	--DrawFog(bDepth, bSkybox)
--end )