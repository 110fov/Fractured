 
local att, ent, oldEntView
follow = follow or nil
local vecZero, vecFull, angZero = Vector(0, 0, 0), Vector(1, 1, 1), Angle(0, 0, 0)
local vecPochtiZero = Vector(0.1, 0.1, 0.1)
local view = {}
local math_Clamp = math.Clamp
local ang
local att_Ang, ot
local angEye = Angle(0, 0, 0)
local firstPerson

local deathLocalAng = Angle(0, 0, 0)

local angle

local hg_coolcamera = ConVarExists("hg_coolcamera") and GetConVar("hg_coolcamera") or CreateConVar("hg_coolcamera", 0, FCVAR_ARCHIVE + FCVAR_REPLICATED, "Cool camera movement", 0, 1)
local hg_coolcameralerpmult = ConVarExists("hg_coolcameralerpmult") and GetConVar("hg_coolcameralerpmult") or CreateConVar("hg_coolcameralerpmult", 1, FCVAR_ARCHIVE + FCVAR_REPLICATED, "Cool camera movement lerp multiplier", 0, 5)
function GetCoolCameraBool()
	return hg_coolcamera:GetBool() and !lply:InVehicle() and lply:Alive()
end
local vpangs

hook.Add("CreateMove", "asdasdas22", function(cmd)
	if hg.InGame() or !GetCoolCameraBool() then return end

	hook.Run("InputMouseApply", cmd, 0, 0, (realanglelerp or Angle()) + (vpangs or Angle()))
end)

local diff = Angle()
hook.Add("InputMouseApply", "fakeCameraAngles", function(cmd, x, y, angle)
	local tbl = {}
	local cc = GetCoolCameraBool()
	if cc then
		realanglelerp = realanglelerp or angle
		vpangs = GetViewPunchAngles2() * 1 + GetViewPunchAngles() * 1 + GetViewPunchAngles3() * 1 + GetViewPunchAngles4() * 1
		diff = diff + realanglelerp + vpangs - angle
		diff.r = 0
		realangle = realangle and (realangle - diff) or angle
		realangle:Normalize()
		angle = realangle
	end
	
	tbl.cmd = cmd
	tbl.x = x
	tbl.y = y
	tbl.angle = angle
	
	if cc then
		tbl.angle = realangle
	end

	hook.Run("HG.InputMouseApply", tbl)

	if !lply:Alive() then
		tbl.angle.r = 0
	end

	cmd = tbl.cmd
	x = tbl.x
	y = tbl.y
	angle = tbl.angle
	
	if cc then
		realangle = tbl.angle
	end

	if not tbl.override_angle then
		angle.pitch = math.Clamp(angle.pitch + y / 50, -89, 89)
		angle.yaw = angle.yaw - x / 50
	end

	if cc then
		realanglelerp = LerpAngleFT(0.09 * (hg_coolcameralerpmult:GetFloat() or 1), realanglelerp, realangle)
		angle = realanglelerp + vpangs
		if !IsValid(lply.FakeRagdoll) then angle[1] = math.Clamp(angle[1], -89, 89) end
		realangle = realangle + diff
		diff = LerpAngleFT(0.02 / game.GetTimeScale(), diff, angle_zero)
		cmd:SetViewAngles(angle)
	else
		cmd:SetViewAngles(angle)
	end
	
	lply.fakeangles = angle

	return true
end)

local turned = false
local anglesadd = Angle()
local oldangs = Angle()
local lerpedq = Quaternion()
local hg_newfakecam = ConVarExists("hg_newfakecam") and GetConVar("hg_newfakecam") or CreateConVar("hg_newfakecam", 0, FCVAR_ARCHIVE, "New camera rotate", 0, 1)
local rollang = 0
local ctime
local vecUpX, vecUpY, vecUpZ = Vector(1, 0, 0), Vector(0, 1, 0), Vector(0, 0, 1)
hook.Add("HG.InputMouseApply", "fakeCameraAngles2", function(tbl)
	if not IsValid(lply) then return end
	if IsValid(follow) and ctime != CurTime() then
		ctime = CurTime()

		hook.Run("ViewpunchThink", tbl)
	end

	local cmd = tbl.cmd
	local x = tbl.x
	local y = tbl.y
	local angle = tbl.angle

	local wep = lply:GetActiveWeapon()

	local consmul = lply.organism and (1 - hg.CalculateConsciousnessMul()) or 0

	if lply.organism and (wep.weight or wep.visualweight) and ((wep.weight and wep.weight > 0 or wep.visualweight and wep.visualweight > 0) or lply.organism.larmamputated or consmul > 0.3) then
		ViewPunch3(Angle(-y / 50 / 16, x / 50 / 16, 0) * math.min(((wep.visualweight ~= nil and wep.visualweight > 0) and wep.visualweight) or wep.weight, 10) / 3 / (1 - consmul * 0.5) * (lply.organism.larmamputated and 4 or 1) * (lply.organism.rarmamputated and 2 or 1))
	end

	ViewPunch4(Angle(y / 50 / 16, -x / 50 / 16, -x / 50 / 1) * 0.1)

	if !IsValid(lply) or !lply:Alive() then return end

	if lply.lean and math.abs(lply.lean) < 0.01 then
		oldlean = 0
		lean_lerp = 0
	end

	--[[local follow
	if not lply:OnGround() and lply:GetMoveType() ~= MOVETYPE_NOCLIP then
		follow = follow or lply
	end]]

	if lply:InVehicle() and not IsValid(follow) and !(hg.NoCameraInCar(lply:GetVehicle()) or hg.NoFakeInCar(lply:GetVehicle())) then
		tbl.override_angle = true
		tbl.angle = angle_zero
		return true
	end

	if !IsValid(follow) then
		tbl.angle.roll = lean_lerp * 10
		
		return
	end

	local att = follow:GetAttachment(follow:LookupAttachment("eyes"))
	if not att or not istable(att) then return end
	local att_Ang = att.Ang
	local vel = follow:GetVelocity()
	local huy = vel:Dot(angle:Right()) / 1500

	angle.roll = angle.roll
	angle.roll = math.NormalizeAngle(angle.roll)
	local adda = 1--math.Clamp((0.7 - math.abs(angle.roll / 90)), 0, 1) * math.Clamp((0.7 - math.abs(angle.pitch / 90)), 0, 1)
	
	local angle2 = -(-angle)
	rollang = follow == lply.OldRagdoll and 0 or rollang
	angle2.roll = rollang
	
	if GetGlobalBool("hg_shitty_fake", true) and math.abs(math.AngleDifference(rollang, angle.roll)) < 60 then
		angle = LerpAngleFT(follow == lply.OldRagdoll and 0.1 or 0.01, angle, angle2)--math.Approach(angle.roll, rollang, adda * ftlerped * 80)
	end

	local fucke = false--!hg_newfakecam:GetBool()
	local oldroll = angle.roll
	angle.roll = fucke and 0 or angle.roll - (tbl.vpangle and tbl.vpangle.roll or 0)

	rollang = rollang + lean_lerp * 0.5

	local q = Quaternion():SetAngle(angle)
    local q_pitch = Quaternion():SetAngleAxis(y / 50, vecUpY)
    local q_yaw = Quaternion():SetAngleAxis(-x / 50, vecUpZ)
    local q_roll = Quaternion():SetAngleAxis(lean_lerp * 0.5 + huy + x / 50 * math.abs(angle.pitch / 90), vecUpX)
	
	q = q * q_pitch * q_yaw * q_roll

	--oldangs = oldangs or q
	--local diffq = -(-q):Invert() * oldangs * 1
	--oldangs = -(-q)
	--if diffq then lerpedq:SLerp(diffq, 0.1) end
	
	--q = q * lerpedq

    local newAng = q:Angle() --thank you, Bara :3

	angle.pitch = newAng.p
    angle.yaw = newAng.y
    angle.roll = fucke and oldroll + lean_lerp * 0.5 or newAng.r

	if wep.IsResting and wep:IsResting() then
		angle.roll = math.Clamp(angle.roll, -15, 15)
	end

	if lply:InVehicle() then
		angle.roll = 0
	end
	
	tbl.override_angle = true
	tbl.angle = angle
end)

fakeTimer = fakeTimer or nil
local hg_cshs_fake = CreateConVar("hg_cshs_fake", "0", FCVAR_ARCHIVE, "Toggle C'SHS-like ragdoll camera view", 0, 1)
local hg_firstperson_death = CreateClientConVar("hg_firstperson_death", "0", true, false, "Toggle first-person death camera view", 0, 1)
local hg_firstperson_ragdoll = CreateConVar("hg_firstperson_ragdoll", "0", FCVAR_ARCHIVE, "Toggle first-person ragdoll camera view", 0, 1)
local hg_fov = CreateClientConVar("hg_fov", "70", true, false, "Change first-person field of view", 75, 120)
local hg_gopro = CreateClientConVar("hg_gopro", "0", true, false, "Toggle GoPro-like camera view", 0, 1)
local hg_thirdperson = CreateConVar("hg_thirdperson", "0", FCVAR_REPLICATED, "Toggle third-person camera view", 0, 1)

local k = 0
local wepPosLerp = Vector(0,0,0)
local CalcView
local angleZero = Angle(0,0,0)

local deathlerp = 0
local tblfollow = {}
local lerpasad = 0
local hg_allow_gopro = GetConVar("hg_allow_gopro")
CalcView = function(ply, origin, angles, fov, znear, zfar)
	if GetViewEntity() ~= (ply or LocalPlayer()) then return end
	local oldorigin = -(-origin)
	local oldangles = -(-angles)
	fov = hg_fov:GetInt()
	lerpfovadd2 = LerpFT(0.1, lerpfovadd2, zooming and -25 or 0)
	
	if not lply:Alive() then
		fakeTimer = fakeTimer or CurTime() + 30
	end
	
	if not lply:Alive() and follow and ((fakeTimer < CurTime()) or lply:KeyPressed(IN_RELOAD) or lply:KeyPressed(IN_ATTACK) or lply:KeyPressed(IN_ATTACK2)) then
		follow = nil

		return
	end
	
	if not lply:Alive() and not follow then
		return hook.Run("HG_CalcView", ply, origin, angles, fov, znear, zfar)
	end

	if LocalPlayer().lean and math.abs(LocalPlayer().lean) < 0.01 then
		oldlean = 0
		lean_lerp = 0
	end

	angles.roll = (turned and 180 or 0) + lean_lerp * 10

	if ply:InVehicle() then
		local ex = ply:GetAimVector():AngleEx(ply:GetVehicle():GetUp())
		ex[3] = 0
		angles = ex

		if ply:GetVehicle():GetParent().MovePlayerView then
			ply.lockcamera = false
			ply:GetVehicle():GetParent().MovePlayerView = function() end
		end
	end


	if not lply:Alive() and hg.DeathCam and hg.DeathCamAvailable(ply) then return hg.DeathCam(ply,origin,angles,fov,znear,zfar) end

	if not IsValid(ply) then return end
	if not IsValid(follow) then return end
	local headBone = follow:LookupBone("ValveBiped.Bip01_Head1")
	if not headBone then return end
	
	local vpang = GetViewPunchAngles2() + GetViewPunchAngles3()
	vpang[3] = 0

	view.fov = GetConVar("hg_fov"):GetInt()
	firstPerson = GetViewEntity() == lply
	
	if not firstPerson then return end

	att = follow:GetAttachment(follow:LookupAttachment("eyes"))
	if not att or not istable(att) then return end
	ang = angles
	ang:Normalize()
	
	att_Ang = att.Ang
	att_Ang:Normalize()
	
	local _, ot = WorldToLocal(vector_origin, ang, vector_origin, att_Ang)
	ot:Normalize()

	ot[2] = math.Clamp(ot[2], -90, 90)
	ot[1] = math.Clamp(ot[1], -90, 90)

	local _, angEye = LocalToWorld(vector_origin, ot, vector_origin, att_Ang)
	angEye:Normalize()
	
	angEye[3] = false--[[!hg_newfakecam:GetBool()]] and (math.Round(ply.fakeangles[3] / 180) * 180) or (ply.fakeangles and ply.fakeangles[3] or 0)
	--angEye = ang
	--angEye = att_Ang

	if ply:InVehicle() then
		angEye = angles
	end

	if ply.organism and ply.organism.otrub then
		angEye = att_Ang
	end

	local cshs_fake = hg_cshs_fake:GetBool() or (ply.organism and ply.organism.otrub) or (!hg.KeyDown(ply, IN_USE) and !ply:InVehicle()) or (follow:GetVelocity():Length() > 350 and !ply:InVehicle())
	
	if IsValid(ply.OldRagdoll) then DrawPlayerRagdoll(follow, ply) end

	local pos = hg.eye(ply, 10, follow, att_Ang)

	--local dot = ang:Forward():Dot((pos - att.Pos):GetNormalized())
	

	if cshs_fake then
		deathlerp = LerpFT(0.1,deathlerp,not ply.bGetUp and 1 or 0)
		att_Ang:Normalize()
	else
		deathlerp = LerpFT( 0.1, deathlerp, 0 )
	end

	local angdeath = LerpAngle(deathlerp, angEye, att_Ang)
	angEye = angdeath

	view.angles = angEye

	if ply:Alive() then
		deathLocalAng:Set(view.angles)
	end

	hg.cam_things(ply, view, angleZero)
	
	-- (the timer is for the dead only. One frame of "not alive" right after a spawn, which a high ping
	-- gives, started it again: the next fall was then seen from outside for up to 30 seconds)
	if hg_thirdperson:GetBool() or hg.RagdollCombatInUse(ply) or (not lply:Alive() and fakeTimer and fakeTimer > CurTime()) then
		local ownFakeRag = IsValid(lply.FakeRagdoll) and lply.FakeRagdoll or lply:GetNWEntity("FakeRagdoll")
		local ownFake = IsValid(ownFakeRag) and follow == ownFakeRag
		if hg_firstperson_death:GetBool() or (hg.ForceFirstPersonDeath and not lply:Alive()) then -- dead: always first person (cl_death_shatter.lua)
			deathlerp = LerpFT(0.05,deathlerp,1)
			local angdeath = LerpAngle(deathlerp,deathLocalAng,att_Ang)

			if not follow:GetManipulateBoneScale(headBone):IsEqualTol(vecZero,0.001) then
				follow:ManipulateBoneScale(headBone, (ownFake or firstPerson) and vecPochtiZero or vecFull )
				if ownFake then follow.HG_HeadHidden = true end
			end

			view.origin = pos
			view.angles = att_Ang
		else
			if not follow:GetManipulateBoneScale(headBone):IsEqualTol(vecZero,0.001) then
				follow:ManipulateBoneScale(headBone, ownFake and vecPochtiZero or (lerpasad > 0.9 and vecFull or vecPochtiZero))
				if ownFake then follow.HG_HeadHidden = true end
			end

			lerpasad = Lerp(0.1, lerpasad, (IsAimingNoScope(ply) and 0 or 1))

			local ang = ply:EyeAngles()
			
			if !hg_firstperson_ragdoll:GetBool() then
				local tr = {}
				tr.start = pos
				tr.endpos = pos - ang:Forward() * 60 * lerpasad + ang:Right() * 15 * lerpasad
				tr.filter = {ply, follow}
				tr.mask = MASK_SOLID

				view.origin = util.TraceLine(tr).HitPos + ((tr.endpos - tr.start):GetNormalized() * -5) * lerpasad
			else
				view.origin = pos
			end

			view.angles = ang

			-- fractured: the camera is behind your own fake body this frame
			-- (sh_render shows the head, accessories draw on it)
			if ownFake and not hg_firstperson_ragdoll:GetBool() and (hg_thirdperson:GetBool() or lerpasad > 0.9) then
				hg.OwnFakeCamOutsideFrame = FrameNumber()
			end
		end
	else
		view.origin = pos
	end
	
	view.angles:Add(ply:GetViewPunchAngles())
	//view.origin, view.angles = HGAddView(lply, view.origin, view.angles, 0)

	view.angles:Add(-vpang)
	view.angles[3] = view.angles[3] + GetViewPunchAngles4()[3]
	view.angles:RotateAroundAxis(view.angles:Up(),-LookX)
	view.angles:RotateAroundAxis(view.angles:Right(),-LookY)
	-- Keep the FOV the player picked in the settings (same 75-120 range as the
	-- normal camera in cl_camera.lua). The old 75-100 clamp dropped anyone who
	-- chose a wider FOV back to 100 the moment they entered fake.
	view.fov = math.Clamp(hg_fov:GetFloat(),75,120) + lerpfovadd + lerpfovadd2
	view.znear = 1

	local fade = ply.hgUpFade or 1
	if ply.gettingup and (ply.gettingup + fade - CurTime()) > 0 then
		local k2 = math_Clamp((CurTime() - ply.gettingup) / fade, 0, 1)
		k2 = k2 * k2 * (3 - 2 * k2)
		//view.origin = LerpVector(k2, view.origin, oldorigin)
		view.angles = LerpAngle(k2, view.angles, oldangles)
	end
	//view.angles = angles

	view = hook.Run("Camera", ply, view.origin, view.angles, view, vector_origin) or view
	
	if GetCoolCameraBool() and !hg_cshs_fake:GetBool() and ply:Alive() then
		local angcool = realangle + GetViewPunchAngles() * 0.2 - vpang
		view.angles = LerpAngle(deathlerp,angcool,deathLocalAng)
		view.angles:RotateAroundAxis(view.angles:Up(),-LookX)
		view.angles:RotateAroundAxis(view.angles:Right(),-LookY)
		view.angles[3] = view.angles[3]
	else
		view.angles = view.angles + GetViewPunchAngles() * 0.2
	end

	local wep = ply:GetActiveWeapon()
	
	k = Lerp(0.1, k, ply:KeyDown(IN_JUMP) and 1 or 0)
	--[[if wep.GetMuzzleAtt then
		wep:WorldModel_Transform()
		wep:DrawAttachments()
	end--]]
	
	if ply.organism and ply.organism.otrub then view.angles = att_Ang end

	if hg.LensOn and hg.LensOn() then
		local cam = GoProCam(ply, origin, view.angles, lerpfovadd2, nil, nil, follow)
		if cam then return cam end
	end

	hook.Run("PostHGCalcView", ply, view)

	result = hook.Run("PostPostHGCalcView", ply, view)
	if result then
		return result
	end

	return view
end

hg.CalcViewFake = CalcView

local MAX_EDICT_BITS = 13

function net.ReadEntity2()

	local i = net.ReadUInt( MAX_EDICT_BITS )
	if ( !i ) then return end

	return Entity( i ), i

end

--hook.Add("EntityNetworkedVarChanged","huhuhuasd",function()
	
--end)

local hook_Run = hook.Run
local indexes = {}
net.Receive("Player Ragdoll", function()
	--local ply, ragdoll_index = net.ReadEntity(), net.ReadInt(32) --,net_ReadTable()
	local ply, ragdoll, ragdoll_index = net.ReadEntity(), net.ReadEntity2() --,net_ReadTable()
	if not ragdoll_index or not IsValid(ply) then return end
	local ragdoll = IsValid(ragdoll) and ragdoll
	--print(ragdoll)

	if ragdoll_index == 0 then
		local fade = net.ReadFloat()
		hg.KeepLastPose(ply, fade > 0 and fade or 0.8)
	end

	ply.ragdoll_index = ragdoll_index
end)

-- Getting up ends with the body handed over to the player. The last pose of the
-- body is kept and carried along with the player, so it changes into their own
-- pose wherever they walk. (Following the old ragdoll instead dragged the body
-- behind, or back to where it had been.)
function hg.KeepLastPose(ply, fade)
	local rag = ply.FakeRagdoll
	ply.hgUpFade, ply.hgUpBody, ply.hgUpPose = fade, rag, nil
	if not IsValid(rag) or rag:IsDormant() then return end
	local pose, some = {}, false
	for i = 0, rag:GetBoneCount() - 1 do
		local m = rag:GetBoneMatrix(i)
		if m then pose[i] = {m:GetTranslation(), m:GetAngles()} some = true end
	end
	if some then ply.hgUpPose = pose end
end

local fadeMat, fadeA, fadeB = Matrix(), Matrix(), Matrix()
local headSmall = Vector(0.01, 0.01, 0.01)
-- true when it did the job of hg.SmoothUnfake (sh_render.lua)
function hg.UnfakeBlend(ent, ply)
	local pose, from = ply.hgUpPose, ply.gettingup
	if not pose or not from or ply.hgUpBody ~= ent or ent == ply then return end
	local fade = ply.hgUpFade or 0.8
	-- where they stood when it began: walking on takes the kept pose along
	if ply.hgUpFrom ~= from then
		ply.hgUpFrom, ply.hgUpAnchor = from, ply:GetPos()
	end
	local moved = ply:GetPos() - ply.hgUpAnchor
	-- faster than anybody walks: the position was only put right, nobody went there
	if moved:Length2D() > 40 + 260 * math.max(CurTime() - from, 0) then
		ply.hgUpAnchor = ply:GetPos()
		moved = Vector(0, 0, 0)
	end
	local k = math_Clamp((CurTime() - from) / fade, 0, 1)
	k = k * k * (3 - 2 * k)

	local head = ply == lply and lply == GetViewEntity() and not hg.OtherEye and ent:LookupBone("ValveBiped.Bip01_Head1")
	-- SetMatrix replaces all four components for each bone.
	local q1, q2 = Quaternion(), Quaternion()
	for i = 0, ent:GetBoneCount() - 1 do
		local a, m2 = pose[i], ply:GetBoneMatrix(i)
		if not a or not m2 then continue end
		fadeA:SetAngles(a[2])
		fadeB:SetAngles(m2:GetAngles())
		q1:SetMatrix(fadeA)
		q2:SetMatrix(fadeB)
		fadeMat:Identity()
		fadeMat:SetTranslation(LerpVector(k, a[1] + moved, m2:GetTranslation()))
		fadeMat:SetAngles(q1:SLerp(q2, k):Angle())
		fadeMat:SetScale(i == head and headSmall or m2:GetScale())
		ent:SetBoneMatrix(i, fadeMat)
		ply:SetBoneMatrix(i, fadeMat)
	end
	return true
end

-- The game leaves out what it takes to be off the screen, going by a box around the physics
-- of the body. Arms, legs and what it wears reach out of that box, and with the box just out
-- of view all of it was gone. A box with room for a whole person, however they lie
local ROOM = Vector(76, 76, 76)
local function GiveRoom(rag)
	if rag.hgRoom == rag:GetModel() then return end
	if not rag:LookupBone("ValveBiped.Bip01_Pelvis") then return end
	rag.hgRoom = rag:GetModel()
	rag:SetRenderBounds(-ROOM, ROOM)
end
timer.Create("hg_body_room", 0.5, 0, function()
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if rag:IsDormant() then rag.hgRoom = nil else GiveRoom(rag) end
	end
end)

hook.Add("NetworkEntityCreated", "HG_GiveRenderOverride", function(ragdoll)
	if ragdoll:GetClass() == "prop_ragdoll" then
		GiveRoom(ragdoll)
		if !IsValid(ragdoll:GetNWEntity("ply")) then
			ragdoll.RenderOverride = function(self, flags)
				if not IsValid(self) or self:IsDormant() then return end
				if not hg.BodyPosed(self) then return end
				if not self:GetNWString("PlayerName") then return end
				local ply = self:GetNWEntity("ply")
				local ply = (IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == self) and ply or self
				
				hg.renderOverride(ply, self, flags)
			end
		end

		for _, v in ipairs(ents.FindInSphere(ragdoll:GetPos(),16)) do
			if IsValid(v) and v:IsPlayer() and v:GetModel() == ragdoll:GetModel() then
				--ragdoll:SetNWString("PlayerName", v:Name())
				ragdoll:SetNWVector("PlayerColor", v:GetPlayerColor())
				ragdoll.PredictedAccessories = v:GetNetVar("Accessories","none")
				ragdoll.PredictedArmor = v:GetNetVar("Armor",{})
				ragdoll.PredictedHideArmorRender = v:GetNetVar("HideArmorRender", false)

				hook.Run("RagdollPerdiction",ragdoll,v)
				break
			end
		end
	end
end)
--h
hook.Add("RagdollEntityCreated", "RagdollFinder", function(ply, ent, key)
	if not IsValid(ply) then return end
	--print(ply)
	local oldrag = ply.FakeRagdoll
	ply.bGetUp = false
	
	if IsValid(ent) then
		ent.RenderOverride = function(self, flags)
			if not IsValid(self) or self:IsDormant() then return end
			if not hg.BodyPosed(self) then return end
			local ply = (IsValid(ply) and ply:IsPlayer() and ply:Alive() and ply.FakeRagdoll == self) and ply or self
			
			hg.renderOverride(ply, self, flags)
		end
	end
	
	ply.FakeRagdoll = (key == "FakeRagdoll" and ent or ply.FakeRagdoll)-- or (key == "RagdollDeath" and IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ent)
	
	if key == "RagdollDeath" and ply == LocalPlayer() then
		ply.FakeRagdoll = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ent
	end

	--if key == "RagdollDeath" then ply.FakeRagdoll = nil return end

	--ply:SetNWEntity("FakeRagdoll", ent)
	--if not IsValid(oldrag) then oldrag = ent end
	hook.Run("ServerRagdollTransferDecals", ply, ent)

	 

	local ragdoll = ply.FakeRagdoll
	
	ragdoll = IsValid(ragdoll) and ragdoll
	
	if ply == lply then
		follow = ragdoll

		if follow and hg.IsChanged(follow,1,tblfollow) then
			tblfollow[1] = follow
		end
	end

	if ragdoll then
		--ragdoll:SetPredictable(true)--causes ragdoll to shake bruh lol
		ragdoll.ply = ply
		ragdoll.organism = ply.organism

		-- Death and fake-body notifications can refer to the same entity.
		if not table.HasValue(hg.ragdolls, ragdoll) then
			hg.ragdolls[#hg.ragdolls + 1] = ragdoll
		end
		
		ragdoll:CallOnRemove("RagdollRemove",function()
			hook.Run("RagdollRemove",ply,ragdoll)
		end)

		//ply.FakeRagdollOld = nil

		ply.FakeRagdoll = ragdoll
		hook_Run("Fake", ply, ragdoll)
	else
		if IsValid(oldrag) then
			ply.fakecd = CurTime() + 2
		end

		if IsValid(ply) then ply:SetNoDraw(false) end
		ply:SetRenderMode(RENDERMODE_NORMAL)
		
		if IsValid(oldrag) then oldrag.ply = nil end
		//ply.FakeRagdollOld = oldrag

		ply.FakeRagdoll = nil

		hook_Run("FakeUp", ply, ragdoll)
	end
	
	--if IsValid(ply) and ply.BoneScaleChange then ply:BoneScaleChange() end

	ply.ragdollindex = nil
end)

local vec123 = Vector(0,0,0)
local entityMeta = FindMetaTable("Entity")

-- (this one is found before one that was given to a single entity: a limb on the floor, a head or a
-- copy of somebody said its colour and nobody asked, so their clothes were black)
function entityMeta:GetPlayerColor()
	local own = self:GetTable()
	own = own and own.GetPlayerColor
	if own and own ~= entityMeta.GetPlayerColor then
		local col = own(self)
		if col then return col end
	end
	return self:GetNWVector("PlayerColor",vec123)
end

function entityMeta:GetPlayerName()
	return self:GetNWString("PlayerName","")
end

local playerMeta = FindMetaTable("Player")

function playerMeta:GetPlayerViewEntity()
	return (IsValid(self:GetNWEntity("spect")) and self:GetNWEntity("spect")) or (IsValid(self.FakeRagdoll) and self.FakeRagdoll) or self
end

function playerMeta:GetPlayerName()
	return self:GetNWString("PlayerName","")
end

function playerMeta:IsFirstPerson()
	if IsValid(self:GetNWEntity("spect",NULL)) then
		return self:GetNWInt("viewmode",viewmode or 1) == 1
	else
		return (GetViewEntity() == self)
	end
end

-- local ents_FindByClass = ents.FindByClass
-- function playerMeta:BoneScaleChange()
-- 	do return end
-- 	local firstPerson = LocalPlayer():IsFirstPerson()
-- 	local viewEnt = LocalPlayer():GetPlayerViewEntity()
	
-- 	for i,ent in ipairs(ents_FindByClass("prop_ragdoll")) do
-- 		if not ent:LookupBone("ValveBiped.Bip01_Head1") then continue end
-- 		if ent:GetManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1")) == vector_origin then continue end
-- 		--if not hg.RagdollOwner(ent) then continue end
-- 		if ent == viewEnt then
-- 			ent:ManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1"),firstPerson and vecPochtiZero or vecFull)
-- 		else
-- 			ent:ManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1"),vecFull)
-- 		end
-- 	end

-- 	for i,ent in player.Iterator() do
-- 		if not ent:LookupBone("ValveBiped.Bip01_Head1") then continue end
-- 		if ent:GetManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1")) == vector_origin then continue end
-- 		if ent == viewEnt then
-- 			ent:ManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1"),firstPerson and vecPochtiZero or vecFull)
-- 		else
-- 			ent:ManipulateBoneScale(ent:LookupBone("ValveBiped.Bip01_Head1"),vecFull)
-- 		end
-- 	end
-- end

-- hook.Add("PostCleanupMap","wtfdude",function()
-- 	LocalPlayer():BoneScaleChange()
-- end)

local function funcrag(ply, name, oldval, ragdoll)
	--ragdoll = IsValid(ragdoll) and ragdoll or IsValid(ply:GetNWEntity("FakeRagdoll")) and ply:GetNWEntity("FakeRagdoll") or ply:GetNWEntity("RagdollDeath")
	--if ply.onetime then return end
	--ply.onetime = true
	pcall(hook.Run, "RagdollEntityCreated", ply, ragdoll, name)
	--ply.onetime = false
end

hook.Add("PlayerInitialSpawn","asdfgacke",function(ply)
	ply:SetNWVarProxy("RagdollDeath",funcrag)
	ply:SetNWVarProxy("FakeRagdoll", funcrag)
end)

hook.Add("InitPostEntity","fuckyou",function()
	for i, ply in player.Iterator() do
		ply:SetNWVarProxy("RagdollDeath",funcrag)
		ply:SetNWVarProxy("FakeRagdoll", funcrag)
	end
end)

-- (somebody who joined after you had nobody watching for their first fall: until they spawned
-- again everything done to the lying body went to where they had stood)
hook.Add("NetworkEntityCreated", "hg_watch_falls", function(ent)
	if not ent:IsPlayer() then return end
	ent:SetNWVarProxy("RagdollDeath", funcrag)
	ent:SetNWVarProxy("FakeRagdoll", funcrag)
end)
timer.Create("hg_watch_falls", 0.3, 0, function()
	for _, ply in player.Iterator() do
		local rag = ply:GetNWEntity("FakeRagdoll")
		if not IsValid(ply.FakeRagdoll) and IsValid(rag) and ply:Alive() and rag:GetNWEntity("ply") == ply then
			-- (twice in a row: it may be on its way)
			if ply.hgMissedFall == rag then funcrag(ply, "FakeRagdoll", nil, rag) else ply.hgMissedFall = rag end
		else ply.hgMissedFall = nil end
	end
end)

-- the own body is looked for every frame: until it is found the view stays up where you stood and
-- looks down at yourself. With a high ping the message can come before the body does
local ownSeen, ownSince
hook.Add("Think", "hg_watch_own_fall", function()
	local ply = lply
	if not IsValid(ply) or not ply:Alive() then ownSeen = nil return end
	local rag = ply:GetNWEntity("FakeRagdoll")
	if not IsValid(rag) or rag:GetNWEntity("ply") ~= ply or follow == rag and ply.FakeRagdoll == rag then ownSeen = nil return end
	if ownSeen ~= rag then ownSeen, ownSince = rag, RealTime() return end
	if RealTime() - ownSince < 0.04 then return end
	ownSeen = nil
	if ply.FakeRagdoll == rag then follow = rag else funcrag(ply, "FakeRagdoll", nil, rag) end
end)

hook.Add("Player Getup", "Fake", function(ply)
	if ply == lply then
		ply.bGetUp = true
		fakeTimer = nil
	end

	ply:SetNWVarProxy("RagdollDeath", funcrag)
	ply:SetNWVarProxy("FakeRagdoll", funcrag)
end)

-- true while the local player's camera is outside their own fake body
-- (set each frame by the fake CalcView; stale = false, so another camera
-- taking over can't leave it on)
function hg.OwnFakeCamOutside()
	local f = hg.OwnFakeCamOutsideFrame
	return f ~= nil and FrameNumber() - f <= 1
end

function hg.RagdollOwner(ragdoll)
	if not IsValid(ragdoll) then return end
	local ply = ragdoll:GetNWEntity("ply")
	return IsValid(ply) and ply:GetNWEntity("FakeRagdoll") == ragdoll and ply
end

hook.Add("Player_Death", "Fake", function(ply)		
	if ply != lply then return end
	
	fakeTimer = CurTime() + 5

	hg.override[ply] = nil

	-- timer.Simple(0.5 * math.max(ply:Ping() / 30,1),function()
	-- 	//ply:BoneScaleChange()
	-- end)
end)

function hg.GetCurrentCharacter(ply)
	if not IsValid(ply) then return end

	return (IsValid(ply.FakeRagdoll) and ply.FakeRagdoll) or ply
end

-- GoreCalc can shrink a camera-hidden head again to 0.01. Clear the
-- camera flag on release, but never undo a missing or amputated head.
local function RestoreCameraHead(rag)
	local hidden = rag.HG_HeadHidden
	rag.HG_HeadHidden = nil
	local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if not bone then return end
	local scale = rag:GetManipulateBoneScale(bone)
	if not scale:IsEqualTol(vecPochtiZero, 0.001) and not (hidden and scale:IsEqualTol(headSmall, 0.001)) then return end
	if hg.HeadGone and hg.HeadGone(rag) then return end
	rag:ManipulateBoneScale(bone, vecFull)
end

hook.Add("Player Spawn", "fuckingremoveragdoll", function(ply)
	local ragdoll = ply:GetNWEntity("FakeRagdoll")
	
	if IsValid(ragdoll) then
		ragdoll:SetNWEntity("ply", NULL)
		RestoreCameraHead(ragdoll)
	end
	--FUCKING SHIT
	if IsValid(ply.FakeRagdoll) then
		ply.FakeRagdoll.ply = nil
		ply.FakeRagdoll = nil
	end
	
	if ply == lply then
		fakeTimer = nil
		follow = nil
		-- fractured: the own fake body / death camera shrinks the head bone to
		-- vecPochtiZero (first person). When you die that body stays behind as
		-- your corpse, but only the NW FakeRagdoll was restored above, so old
		-- corpses kept a shrunk head bone and every head / face accessory on
		-- them was skipped (DrawAccesories hides accessories on a shrunk bone).
		for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
			RestoreCameraHead(rag)
		end
	end

	ply:SetNWEntity("FakeRagdoll", NULL)
	ply:SetNWEntity("RagdollDeath", NULL)
end)

local override = {}
hg.override = override
net.Receive("Override Spawn", function() override[net.ReadEntity()] = true end)
hook.Add("Player Spawn", "!Override", function(ply)
	if override[ply] then
		override[ply] = nil
		return false
	end
end)

hook.Add("Player Spawn", "zOverride", function(ply)
	if override[ply] then
		override[ply] = nil
		return false
	end
end)

hook.Add("PlayerFootstep", "CustomFootstep", function(ply) if IsValid(ply.FakeRagdoll) then return true end end)

hook.Add("EntityRemoved", "ragdollmodelsnatchinstance", function(ent)
	if IsValid(ent.ply) and not ent.HG_DecalTransferred then
		ent.ply:SnatchModelInstance(ent)
		ent.HG_DecalTransferred = true
	end
end)

hook.Add("ServerRagdollTransferDecals","raghuy", function(ent, rag)
    if IsValid(ent) && IsValid(rag) && !rag.DecalTransferDone then
        rag:SnatchModelInstance( ent )
        rag.DecalTransferDone = true
    end
end)


--[[hook.Add("OnEntityCreated", "TryCopyAppearanceNow", function( ent )
	--if not ent:IsRagdoll() then return end
	--for k,ply in ipairs(ents.FindInSphere(ent:GetPos(),15)) do
	--	if ply:IsPlayer() then
	--		ent:SetPlayerColor(ply:GetPlayerColor())
	--		local copy = duplicator.CopyEntTable(ply)
	--		duplicator.DoGeneric(ent,copy)
--
	--		ent:SetNWString("PlayerName",ply:Name())
	--		--ent:SetNWVector("PlayerColor",ply:GetPlayerColor())
	--		ent:SetNetVar("Armor", ply:GetNetVar("Armor",{}))
	--		ent:SetNetVar("Accessories", ply:GetNetVar("Accessories","none"))
	--	end
	--end
end)]]

--[[local sphereRadius = 12
hook.Add("Move","PushAwayRagdolls",function(ply) --// lagging
	do return end
	if not ply:Alive() and not hg.GetCurrentCharacter(ply):IsPlayer() then return end
	local playerPos = ply:GetPos()
    local sphereCenter = playerPos
    local entities = ents.FindInSphere(sphereCenter, sphereRadius)
    for _, ent in ipairs(entities) do
		if not ent:IsRagdoll() then continue end
		ent.pushCooldown = ent.pushCooldown or 0
		if ent.pushCooldown < CurTime() then
			if ply:GetVelocity():Length() > 200 then
				ViewPunch(Angle(15,math.random(-1,1),0))
			end
		end
		ent.pushCooldown = CurTime() + 0.1
    end
end)]]
-- fractured: a body keeps the first-person head shrink (vecPochtiZero) after
-- the camera has left it, e.g. your fake body became your corpse and you
-- respawned. That hides the head bone's accessories on the corpse for good.
-- Twice a second, give every ragdoll that is not the body the camera is in
-- (or your own live fake body) its head back. A removed head (vecZero) and
-- decapitation flags are left alone.
timer.Create("HG_CorpseHeadRestore", 0.5, 0, function()
	local lp = lply
	if not IsValid(lp) then return end
	local ownFake = lp:Alive() and (IsValid(lp.FakeRagdoll) and lp.FakeRagdoll or lp:GetNWEntity("FakeRagdoll")) or nil
	local viewing = (not lp:Alive()) and follow or nil
	for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
		if rag == ownFake or rag == viewing then continue end
		RestoreCameraHead(rag)
	end
end)

-- The local player's own fake ragdoll must never show its head, in first or
-- third person. CalcView only covers first person and early-returns while the
-- ragdoll is being created, so close the gap every frame.
hook.Add("Think", "HG_FakeHeadHide", function()
	local ply = lply
	if not IsValid(ply) or not ply:Alive() then return end
	local rag = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("FakeRagdoll")
	if not IsValid(rag) then return end
	local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
	if not bone then return end
	if not rag:GetManipulateBoneScale(bone):IsEqualTol(vecPochtiZero, 0.001) then
		rag:ManipulateBoneScale(bone, vecPochtiZero)
		rag.HG_HeadHidden = true
		for _, child in ipairs(rag:GetChildren()) do
			if IsValid(child) then
				local mdl = child:GetModel()
				if mdl and string.find(mdl, "headboom", 1, true) then
					child:SetNoDraw(true)
				end
			end
		end
	end
end)
