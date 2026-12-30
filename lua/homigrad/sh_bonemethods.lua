hg.bone = hg.bone or {} -- посттравматический синдром личности

local tbl = {
	["head"] = "ValveBiped.Bip01_Head1",
	["spine"] = "ValveBiped.Bip01_Spine",
	["spine1"] = "ValveBiped.Bip01_Spine1",
	["spine2"] = "ValveBiped.Bip01_Spine2",
	["pelvis"] = "ValveBiped.Bip01_Pelvis",
	["r_upperarm"] = "ValveBiped.Bip01_R_UpperArm",
	["r_forearm"] = "ValveBiped.Bip01_R_Forearm",
	["l_upperarm"] = "ValveBiped.Bip01_L_UpperArm",
	["l_forearm"] = "ValveBiped.Bip01_L_Forearm",
}

hg.bone.client_only = {
	["r_finger0"] = "ValveBiped.Bip01_R_Finger0",
	["r_finger1"] = "ValveBiped.Bip01_R_Finger1",
	["r_finger11"] = "ValveBiped.Bip01_R_Finger11",
	["r_finger12"] = "ValveBiped.Bip01_R_Finger12",
	["l_finger0"] = "ValveBiped.Bip01_L_Finger0",
	["l_finger01"] = "ValveBiped.Bip01_L_Finger01",
	["l_finger02"] = "ValveBiped.Bip01_L_Finger02",
	["l_finger1"] = "ValveBiped.Bip01_L_Finger1",
	["l_finger11"] = "ValveBiped.Bip01_L_Finger11",
	["l_finger2"] = "ValveBiped.Bip01_L_Finger2",
	["l_finger21"] = "ValveBiped.Bip01_L_Finger21",
	["l_finger3"] = "ValveBiped.Bip01_L_Finger3",
	["l_finger31"] = "ValveBiped.Bip01_L_Finger31",
	["l_finger4"] = "ValveBiped.Bip01_L_Finger4",
	["l_finger41"] = "ValveBiped.Bip01_L_Finger41",
}

local PLAYER = FindMetaTable("Player")

function PLAYER:MBPosition(bone, pos)
	--if self:GetManipulateBonePosition(bone):IsEqualTol(pos, 0.01) then return end

	timer.Simple(0, function()
		self:ManipulateBonePosition(bone, pos)
	end)
end

function PLAYER:MBAngles(bone, ang)
	--if self:GetManipulateBoneAngles(bone):IsEqualTol(ang, 0.01) then return end

	timer.Simple(0, function()
		self:ManipulateBoneAngles(bone, ang)
	end)
end

hg.bone.matrixManual_Name = tbl

local matrix, matrixSet

local vecZero, angZero, vecFull = Vector(0, 0, 0), Angle(0, 0, 0), Vector(1, 1, 1)

local function reset(ply)
	ply.manipulated = ply.manipulated or {}
	ply.unmanipulated = {}
	ply.manipulate = {}
	ply.matrixes = {}
	
	for bone = 0, ply:GetBoneCount() - 1 do
		ply:ManipulateBonePosition(bone, vecZero, true)
		ply:ManipulateBoneAngles(bone, angZero, true)
		ply:ManipulateBoneScale(bone, vecFull, true)
	end
	
	ply.manipulated = {}
end

local function resolveBone(ply, name)
	if isnumber(name) then return name end
	return ply:LookupBone(hg.bone.matrixManual_Name[name] or name)
end

local function createLayer(ply, layer, id)
	local bones = ply.manipulated or {}
	ply.manipulated = bones
	local bone = bones[id]
	if not bone then
		bone = {Pos = Vector(), Ang = Angle(), layers = {}}
		bones[id] = bone
	end
	local state = bone.layers[layer]
	if not state then
		state = {Pos = Vector(), Ang = Angle()}
		bone.layers[layer] = state
	end
	return bone, state
end

hook.Add("Player Getup", "homigrad-bones", function(ply) reset(ply) end)

local CurTime, LerpVector, LerpAngle = CurTime, LerpVector, LerpAngle
local m, mSet, mAngle, mPos
local vecZero, angZero = Vector(0, 0, 0), Angle(0, 0, 0)
local tickInterval = engine.TickInterval
local FrameTime = FrameTime
local math_min = math.min
local mul = 1
local timeHuy = CurTime()
local hook_Run = hook.Run
local angle = FindMetaTable("Angle")

function math.EqualWithTolerance(val1, val2, tol)
    return math.abs(val1 - val2) <= tol
end

function angle:IsEqualTol(ang, tol)
    if (tol == nil) then
        return self == ang
    end

    return math.EqualWithTolerance(self[1], ang[1], tol)
        and math.EqualWithTolerance(self[2], ang[2], tol)
        and math.EqualWithTolerance(self[3], ang[3], tol)
end

function angle:AngIsEqualTo(otherAng, huy)
	if not angle.IsEqualTol then return false end
	return self:IsEqualTol(otherAng, huy)
end

local hg_anims_draw_distance = ConVarExists("hg_anims_draw_distance") and GetConVar("hg_anims_draw_distance") or CreateClientConVar("hg_anims_draw_distance", 1024, true, nil, "Modify draw anims distance in hammer units (0 = infinite)", 0, 4096)
local hg_anim_fps = ConVarExists("hg_anim_fps") and GetConVar("hg_anim_fps") or CreateClientConVar("hg_anim_fps", 66, true, nil, "Modify bone manipulate frames amount (not tpik) (0 = maximum fps available)", 0, 250)

local function recursive_bones(ply, bone)
	local children = ply:GetChildBones(bone)

	local parent = ply:GetBoneParent(bone)
	parent = parent ~= -1 and parent or 0

	local matp = ply.unmanipulated[parent] or ply:GetBoneMatrix(parent)

	if ply.matrixes[bone] then
		local new_matrix = ply.matrixes[bone]
		--print(new_matrix:GetAngles())
		local old_matrix = ply.unmanipulated[bone]
		
		local lmat = old_matrix:GetInverse() * new_matrix
		local ang = lmat:GetAngles()
		local vec, _ = WorldToLocal(new_matrix:GetTranslation(), angle_zero, old_matrix:GetTranslation(), matp:GetAngles())
		--print(old_matrix:GetTranslation())
		--ply.manipulate[bone] = {vec, ang}

		--ply:ManipulateBonePosition(bone, vec)
		--ply:ManipulateBoneAngles(bone, lmat:GetAngles())

		--ply:MBPosition(bone, vec)
		--ply:MBAngles(bone, lmat:GetAngles())

		--ply:MBPosition(bone, lpos)
		--ply:MBAngles(bone, ang)
	end

	for i = 1, #children do
		local bonec = children[i]

		recursive_bones(ply, bonec)
	end
end

function hg.HomigradBones(ply, dtime)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	if CLIENT and (not ply.shouldTransmit or ply.NotSeen) then return end

	local now = SysTime()
	local dtime2 = now - (ply.timeFrameasd or (now - 1))
	if CLIENT then
		local fps = hg_anim_fps:GetInt()
		if dtime2 < 1 / (fps ~= 0 and fps or 99999) then return end
	elseif dtime2 < 0.2 then return end

	ply.timeFrameasd = now
	local time = CurTime()
	hook_Run("Bones", ply, dtime2)
	
	--[[for bonename, tbl in pairs(ply.manipulated) do
		boneName = hg.bone.matrixManual_Name[bonename]
		boneID = ply:LookupBone(boneName)
		ply:ManipulateBonePosition(boneID, tbl.Pos, false)
		ply:ManipulateBoneAngles(boneID, tbl.Ang, false)
	end--]]

	--[[for i = 1, 10 do
		print(ent:GetFlexName(i))
	end--]]

	--[[local ent = hg.GetCurrentCharacter(ply)
	local blink = ent:GetFlexIDByName("blink")
	local set = ply.suiciding and 1 or 0
	if blink and ent:GetFlexWeight(blink) != set then
		ent:SetFlexWeight(blink, set)
	end--]]
	
	if ply.organism and ply.IsBerserk and ply:IsBerserk() and !IsValid(ply.FakeRagdoll) and ply.organism.llegamputated and ply.organism.rlegamputated then
		hg.bone.Set(ply, 0, -vector_up * 15, angle_zero, "berserk", 0.01, dtime2)
	end

	--ent:SetFlexWeight()

	if IsValid(ply.FakeRagdoll) then return end

	if not ply.manipulated then reset(ply) return end
	
	for id, bone in pairs(ply.manipulated) do
		for layer, state in pairs(bone.layers) do
			if state.lastset ~= time then
				if state.Pos:IsEqualTol(vector_origin, 0.01) and state.Ang:IsEqualTol(angle_zero, 0.01) then
					-- A finished recoil layer must not discard an active lean or aim.
					bone.layers[layer] = nil
					if next(bone.layers) then
						bone.Pos:Sub(state.Pos)
						bone.Ang:Sub(state.Ang)
						hg.bone.SetRaw(ply, id, bone.Pos, bone.Ang)
					else
						ply:ManipulateBonePosition(id, vector_origin, false)
						ply:ManipulateBoneAngles(id, angle_zero, false)
						ply.manipulated[id] = nil
					end
				else
					hg.bone.Set(ply, id, vector_origin, angle_zero, layer, 0.01, dtime2)
				end
			end
		end
	end

	do return end

	if SERVER then return end

	--[[
	local vec = Vector(0,0,0)
	local ang = Angle(0,50,0)

	ply:MBPosition(1, vec)
	ply:MBAngles(1, ang)

	local vec = ply:GetManipulateBonePosition(1)
	local ang = ply:GetManipulateBoneAngles(1)

	local mat = ply:GetBoneMatrix(1)
	local matp = ply:GetBoneMatrix(0)

	local ang1 = matp:GetAngles()

	local vec2 = ang1:Forward() * vec[1] + ang1:Right() * -vec[2] + ang1:Up() * vec[3]
	local ang2 = mat:GetAngles()
	--ОБЯЗАТЕЛЬНО В ПОРЯДКЕ 3 1 2!!! (roll pitch yaw)
	ang2:RotateAroundAxis(ang2:Forward(), -ang[3])
	ang2:RotateAroundAxis(ang2:Right(), ang[1])
	ang2:RotateAroundAxis(ang2:Up(), -ang[2])

	mat:SetTranslation(mat:GetTranslation() - vec2)
	mat:SetAngles(ang2)

	print(mat:GetTranslation(), mat:GetAngles(), 1)
	
	local ang2 = mat:GetAngles()
	local mat = ply:GetBoneMatrix(10)

	local ang1 = mat:GetAngles()

	ang1:RotateAroundAxis(ang2:Forward(), -ang[3])
	ang1:RotateAroundAxis(ang2:Right(), ang[1])
	ang1:RotateAroundAxis(ang2:Up(), -ang[2])

	mat:SetTranslation(mat:GetTranslation() - vec2)
	mat:SetAngles(ang1)

	print(mat:GetTranslation(), mat:GetAngles(), 2, "\n")
	--проблема в том что оно не учитывает то что позиция кости меняется при ее повороте...
	--]]

	--better version, здесь учитывает
	--[[
	local vec = Vector(0,0,0)
	local ang = Angle(0,0,0)

	ply:MBPosition(1, vec)
	ply:MBAngles(1, ang)

	local vec = ply:GetManipulateBonePosition(1)
	local ang = ply:GetManipulateBoneAngles(1)

	local mat = ply:GetBoneMatrix(1)
	local matp = ply:GetBoneMatrix(0)

	local ang1 = matp:GetAngles()

	local vec2 = ang1:Forward() * vec[1] + ang1:Right() * -vec[2] + ang1:Up() * vec[3]
	local ang2 = mat:GetAngles()
	--ОБЯЗАТЕЛЬНО В ПОРЯДКЕ 3 1 2!!! (roll pitch yaw)
	ang2:RotateAroundAxis(ang2:Forward(), -ang[3])
	ang2:RotateAroundAxis(ang2:Right(), ang[1])
	ang2:RotateAroundAxis(ang2:Up(), -ang[2])

	mat:SetTranslation(mat:GetTranslation() - vec2)
	mat:SetAngles(ang2)

	print(mat:GetTranslation(), mat:GetAngles(), 1)
	
	local mat2 = ply:GetBoneMatrix(10)

	local mats = mat * (ply:GetBoneMatrix(1):GetInverse() * mat2)

	print(mats:GetTranslation(), mats:GetAngles(), 2, "\n")
	--]]

	if not ply.matrixes then return end
	--ply:MBAngles(ply:LookupBone("ValveBiped.Bip01_Spine2"), Angle(0,0,0))

	--[[
	--о да.

	--ply:MBAngles(ply:LookupBone("ValveBiped.Bip01_R_UpperArm"), Angle(50,50,50))
	--ply:MBAngles(ply:LookupBone("ValveBiped.Bip01_R_Forearm"), Angle(50,50,50))

	--print(ply.unmanipulated[ply:LookupBone("ValveBiped.Bip01_R_Hand")]:GetTranslation())
	--reset(ply)

	
	local arm = ply:LookupBone("ValveBiped.Bip01_R_Forearm")
	local uparm = ply:LookupBone("ValveBiped.Bip01_R_UpperArm")
	local mat = ply:GetBoneMatrix(arm)
	local unmanip = ply.unmanipulated[arm]

	mat:SetTranslation(unmanip:GetTranslation() + vector_up * 10)
	mat:SetAngles(ply:EyeAngles())

	local lmat = unmanip:GetInverse() * mat
	--print(lmat:GetAngles(),lmat:GetTranslation())

	local vec = mat:GetTranslation() - unmanip:GetTranslation()
	local matp = ply.unmanipulated[uparm]
	local vec, _ = WorldToLocal(mat:GetTranslation(), angle_zero, unmanip:GetTranslation(), matp:GetAngles())

	--vec:Rotate(ang)

	--ply:ManipulateBonePosition(arm, vec)
	--ply:ManipulateBoneAngles(arm, lmat:GetAngles())
	--]]
	
	--recursive_bones(ply, 0)

	--[[for i = 0, ply:GetBoneCount() - 1 do
		if not ply.manipulate[i] then continue end
		hg.bone.Set(ply, i, ply.manipulate[i][1], ply.manipulate[i][2], "huy", 1, dtime, true)
	end--]]
end

function hg.get_unmanipulated_bones(ply, bone, matmodify)--set bone to 0 for the 1-st recurse
	ply.unmanipulated = ply.unmanipulated or {}
	matmodify = matmodify or Matrix()

	local vec = ply:GetManipulateBonePosition(bone)
	local ang = ply:GetManipulateBoneAngles(bone)

	local parent = ply:GetBoneParent(bone)
	parent = parent != -1 and parent or 0
	local mat = ply:GetBoneMatrix(bone)
	local matp = ply:GetBoneMatrix(parent)

	local ang1 = matp:GetAngles()

	local vec2 = ang1:Forward() * vec[1] + ang1:Right() * -vec[2] + ang1:Up() * vec[3]
	local ang2 = mat:GetAngles()
	--ОБЯЗАТЕЛЬНО В ПОРЯДКЕ 3 1 2!!! (roll pitch yaw)
	ang2:RotateAroundAxis(ang2:Forward(), -ang[3])
	ang2:RotateAroundAxis(ang2:Right(), ang[1])
	ang2:RotateAroundAxis(ang2:Up(), -ang[2])

	mat:SetTranslation(mat:GetTranslation() - vec2)
	mat:SetAngles(ang2)

	if matmodify then
		mat = matmodify * mat
	end

	ply.unmanipulated[bone] = mat

	local children = ply:GetChildBones(bone)

	local modify = mat * ply:GetBoneMatrix(bone):GetInverse()
	
	for i = 1, #children do
		local bonec = children[i]

		hg.get_unmanipulated_bones(ply, bonec, modify)
	end
end

hook.Add("Player Think", "homigrad-bones", function(ply, time, dtime)
	hg.HomigradBones(ply, dtime)
end)

function hg.bone.Set(ply, lookup_name, vec, ang, layer, lerp, dtime)
	local id = resolveBone(ply, lookup_name)
	if not id or layer == "all" then return end
	local bone, state = createLayer(ply, layer or "unspecified", id)
	if lerp then
		local fraction = hg.lerpFrameTime(lerp, dtime)
		vec = LerpVector(fraction, state.Pos, vec)
		ang = LerpAngle(fraction, state.Ang, ang)
	end

	-- Keep the original subtraction/addition order. The caller can reuse its inputs.
	local pos, rot = bone.Pos - state.Pos, bone.Ang - state.Ang
	pos:Add(vec)
	rot:Add(ang)
	hg.bone.SetRaw(ply, id, pos, rot)
	state.Pos:Set(vec)
	state.Ang:Set(ang)
	state.lastset = CurTime()
end

function hg.bone.SetRaw(ply, id, vec, ang)
	ply.manipulated = ply.manipulated or {}
	local bone = ply.manipulated[id]
	if not bone then
		bone = {layers = {}}
		ply.manipulated[id] = bone
	end
	bone.Pos, bone.Ang = vec, ang
	ply:ManipulateBonePosition(id, vec, false)
	ply:ManipulateBoneAngles(id, ang, false)
end

function hg.bone.Get(ply, lookup_name)
	local id = resolveBone(ply, lookup_name)
	local bone = id and ply.manipulated and ply.manipulated[id]
	if bone then return bone.Pos, bone.Ang end
end
