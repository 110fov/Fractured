hg.Appearance = hg.Appearance or {}

-- File manager

hg.Appearance.SelectedAppearance = ConVarExists("hg_appearance_selected") and GetConVar("hg_appearance_selected") or CreateClientConVar("hg_appearance_selected","main",true,false,"name of selected appearance json file")
hg.Appearance.ForcedRandom = ConVarExists("hg_appearance_force_random") and GetConVar("hg_appearance_force_random") or CreateClientConVar("hg_appearance_force_random","0",true,false,"forced appearance random",0,1)

local dir = "zcity/appearances/"
function hg.Appearance.CreateAppearanceFile(strFile_name, tblAppearance)
	file.CreateDir(dir)
	file.Write(dir .. strFile_name .. ".json", util.TableToJSON(tblAppearance, true) )
end

function hg.Appearance.LoadAppearanceFile(strFile_name)
	if not file.Exists(dir .. strFile_name .. ".json", "DATA") then return false end
	local tblAppearance = util.JSONToTable(file.Read(dir .. strFile_name .. ".json"))

	if not hg.Appearance.AppearanceValidater(tblAppearance) then return false, "file is damaged [data/zcity/appearances/" .. strFile_name .. ".json]"  end

	return tblAppearance
end

function hg.Appearance.GetAppearanceList()
	local files = file.Find( dir .. "*.json" )
	return files
end

-- Send from client...
net.Receive("Get_Appearance", function()
	local forced_random = hg.Appearance.ForcedRandom:GetBool()
    net.Start("Get_Appearance")
		local tbl,reason

		if not forced_random then
			tbl,reason = hg.Appearance.LoadAppearanceFile(hg.Appearance.SelectedAppearance:GetString())
		end
		
        net.WriteTable(tbl and tbl or {})
        net.WriteBool(not tbl)
    net.SendToServer()

	if not tbl and not forced_random and reason and IsValid(LocalPlayer()) then LocalPlayer():ChatPrint("[Appearance] file load failed - " .. reason) end
end)

local function OnlyGetAppearance()
	local forced_random = hg.Appearance.ForcedRandom:GetBool()
    net.Start("OnlyGet_Appearance")
		local tbl,reason

		if not forced_random then 
			tbl,reason = hg.Appearance.LoadAppearanceFile(hg.Appearance.SelectedAppearance:GetString())
		end

        net.WriteTable(tbl or {})

    net.SendToServer()

	if not tbl and not forced_random and reason and IsValid(LocalPlayer()) then LocalPlayer():ChatPrint("[Appearance] file load failed - " .. reason) end
end

net.Receive("OnlyGet_Appearance", OnlyGetAppearance)

-- Render things

local whitelist = {
    weapon_physgun = true,
    gmod_tool = true,
    gmod_camera = true,
    weapon_crowbar = true,
    weapon_pistol = true,
    weapon_crossbow = true
}

local islply

-- One frame's view information, shared by everything drawn on the bodies in it.
-- A single frame renders a body in several passes; asking the engine and the
-- netvars all over again in every pass was pure repeated work.
local viewToken, viewLp, viewSpec, viewViewer, viewFountains
local function FrameToken()
	local perf = hg.Perf
	return perf and perf.Token and perf.Token() or FrameNumber()
end
local function FrameInfo()
	local token = FrameToken()
	if viewToken ~= token then
		viewToken = token
		local lp = LocalPlayer()
		viewLp = lp
		viewSpec = lp:Alive() and lp or lp:GetNWEntity("spect", lp)
		viewViewer = GetViewEntity()
		viewFountains = GetNetVar("fountains")
	end
	return viewToken, viewLp, viewSpec, viewViewer, viewFountains
end

-- fractured: the local player's own fake body seen from outside (third
-- person / ragdoll camera): the head is drawn, so its accessories must be too
-- (and so must they in a mirror or on the picture of a camera)
local function OwnFakeSeenFromOutside(ent, lp, through)
	lp = lp or LocalPlayer()
	through = through or GetViewEntity()
	-- (or you look out of a camera that stands somewhere)
	if hg.OtherEye or IsValid(through) and through ~= lp then
		return IsValid(ent) and (ent == lp or ent == follow or ent == lp.FakeRagdoll or ent == lp:GetNWEntity("FakeRagdoll"))
	end
	if not IsValid(ent) or not ent:IsRagdoll() then return false end
	if not (hg.OwnFakeCamOutside and hg.OwnFakeCamOutside()) then return false end
	local fake = IsValid(lp.FakeRagdoll) and lp.FakeRagdoll or lp:GetNWEntity("FakeRagdoll")
	return ent == fake
end

local hg_firstperson_death = ConVarExists("hg_firstperson_death") and GetConVar("hg_firstperson_death") or CreateClientConVar("hg_firstperson_death", "0", "first person death", true, false, 0, 1)

-- Drawing anything the engine merges onto a body puts that body back into its plain
-- animation, without the punches, kicks and falls that bent it: the head would slide out
-- of its mask, and whatever is drawn after it would miss as well. So where the bones are
-- is written down first, and everything worn goes there.
local wornBones = {} -- which bones that takes, for each body model
local laid, laidOf = {}, nil
local shared = {}
-- model path -> the model name used as a flex name (cached: this used to split
-- the path twice for every accessory on every render pass)
local flexNames = {}
local function FlexName(model)
	if not model or model == "" then return end
	local name = flexNames[model]
	if name == nil then
		local parts = string.Split(string.sub(model, 1, -5), "/")
		name = parts[#parts] or false
		flexNames[model] = name
	end
	return name or nil
end

local ENT = FindMetaTable("Entity")
local function WriteDown(ent)
	for k in pairs(laid) do laid[k] = nil end
	local get = ENT.GetBoneMatrix
	for b in pairs(wornBones[ent:GetModel() or ""] or laid) do laid[b] = get(ent, b) end
	laidOf = ent
end

-- (fake/sh_render.lua: as soon as the body is posed, before anything at all is drawn on it.
-- Written down any later it could be the plain pose already, and a hat stayed up in the air
-- over somebody who is bent double)
function hg.WriteWorn(ent)
	if ent then WriteDown(ent) else laidOf = nil end
end
function hg.WornHead(ent, bone, mat)
	if laidOf == ent and laid[bone] then laid[bone]:SetScale(mat:GetScale()) end
end

local function WornBone(ent, bone)
	local mdl = ent:GetModel() or ""
	wornBones[mdl] = wornBones[mdl] or {}
	wornBones[mdl][bone] = true
	return laidOf == ent and laid[bone] or ent:GetBoneMatrix(bone)
end

local function LayOn(model)
	local ent = laidOf
	if not IsValid(ent) or model.hgWornBy ~= ent then
		-- (a portrait, the menu: nothing was written down, but cloth hangs there too)
		if model.hgDye and IsValid(model.hgWornBy) then hg.Cloth.Lay(model, model.hgWornBy, nil, FrameToken()) end
		return
	end
	local a, b = model:GetModel() or "", ent:GetModel() or ""
	shared[a] = shared[a] or {}
	local list = shared[a][b]
	if not list then
		list = {}
		wornBones[b] = wornBones[b] or {}
		for i = 0, (model:GetBoneCount() or 0) - 1 do
			local on = ent:LookupBone(model:GetBoneName(i) or "")
			if on then
				list[#list + 1] = { i, on }
				wornBones[b][on] = true
			end
		end
		if #list > 0 then shared[a][b] = list end
		-- what loose cloth has to stay outside of
		if model.hgDye then
			for _, name in ipairs(hg.Cloth.Need(model) or {}) do
				local on = ent:LookupBone(name)
				if on then wornBones[b][on] = true end
			end
		end
		return
	end
	local set = ENT.SetBoneMatrix
	for i = 1, #list do
		local m = laid[list[i][2]]
		if m then set(model, list[i][1], m) end
	end
	if model.hgDye then hg.Cloth.Lay(model, ent, laid, FrameToken()) end
end

function RenderAccessories(ply, accessories, setup)

	if not IsValid(ply) or not accessories then return end

	if accessories == "none" then return end

	local wep = ply:IsPlayer() and ply:GetActiveWeapon()

	local fakeRag = ply.FakeRagdoll
	local fake = IsValid(fakeRag) and fakeRag
		or (ply.GetNWEntity and ply:GetNWEntity("FakeRagdoll"))
	local oldRag = ply.OldRagdoll
	local old = IsValid(oldRag) and oldRag:IsRagdoll() and oldRag or nil

	-- Prefer the body that is actually being animated. During a getup the
	-- active fake ragdoll is the current body; a still-valid OldRagdoll is only
	-- the transition corpse and would leave hats/clothes attached to it.
	local ent
	if IsValid(fake) then
		ent = fake
	elseif IsValid(old) then
		ent = old
	else
		ent = ply
	end

	local token, lp, spec, viewer, fountains = FrameInfo()
	islply = ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == spec and viewer == spec
	
	if ent == follow and (hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and !(fountains and fountains[ent]) then islply = true end
	-- (worked out once, not again for every accessory drawn below)
	local seenOutside = OwnFakeSeenFromOutside(ent, lp, viewer)
	if islply and seenOutside then islply = false end

	if islply and IsValid(wep) and whitelist[wep:GetClass()] then
		if not ent.modelAccess then return end
		for k,v in ipairs(ent.modelAccess) do
			if IsValid(v) then
				v:Remove()
				v = nil
			end
		end
		return
	end

	-- (out of the picture they are only not drawn: they used to be thrown away and made anew every time you turned round)
	if ent.shouldTransmit and ent.NotSeen then return end
	if not ent.shouldTransmit then
		if not ent.modelAccess then return end
		for k,v in ipairs(ent.modelAccess) do
			if IsValid(v) then
				v:Remove()
				v = nil
			end
		end
		return
	end

	if laidOf ~= ent then WriteDown(ent) end
	local entModel = IsValid(ent) and ent:GetModel() or ""
	local fem = ThatPlyIsFemale(ent)
	if istable(accessories) then
		for k = 1, #accessories do
			local accessoriess = accessories[k]
			local accessData = hg.Accessories[accessoriess]
			if not accessData then continue end
			if accessData.needcoolRender then continue end

			DrawAccesories(ply, ent, accessoriess, accessData, islply, nil, setup, accessories, seenOutside, fem, entModel, token)
		end
	else
		local accessData = hg.Accessories[accessories]
		if accessData and not accessData.needcoolRender then
			DrawAccesories(ply, ent, accessories, accessData, islply, nil, setup, nil, seenOutside, fem, entModel, token)
		end
	end
	laidOf = nil
end

local huy_addvec = Vector(0.4,0,0.4)
function DrawAccesories(ply, ent, accessories,accessData, islply, force, setup, tAccessories, seenOutside, fem, entModel, token)
	if not accessories then return end
	-- ("none" is an empty entry: no model and no bone. Looking its bone up is an error, and that error
	-- took everything drawn after it along: weapons, items, a held head)
	if not accessData or not accessData["model"] then return end
	local boneName = accessData["bone"]

	ply.modelAccess = ply.modelAccess or {}

	if fem == nil then fem = ThatPlyIsFemale(ent) end
	if entModel == nil then entModel = IsValid(ent) and ent:GetModel() or "" end
	local cachedModel = ply.modelAccess[accessories]
	-- a bone belongs to one model: reuse the one already found for this parent
	local bone
	if IsValid(cachedModel) and cachedModel.hgParentEnt == ent and cachedModel.hgParentModel == entModel and cachedModel.hgParentBone then
		bone = cachedModel.hgParentBone
	else
		bone = boneName and IsValid(ent) and ent.LookupBone and ent:LookupBone(boneName) or nil
	end
	-- The cached accessory model is built for one body sex: when the player's
	-- model changes (disguise swap / random appearance) recreate it with the
	-- right model and scale, otherwise hats end up in incorrect places.
	if not IsValid(cachedModel) or cachedModel.hgFem ~= fem then
		if not accessData["model"] then return end
		if IsValid(cachedModel) then
			cachedModel:Remove()
			ply.modelAccess[accessories] = nil
		end
		ply.modelAccess[accessories] = ClientsideModel(fem and accessData["femmodel"] or accessData["model"], RENDERGROUP_BOTH)
		ply.modelAccess[accessories].hgFem = fem

		local model = ply.modelAccess[accessories]
		model:SetNoDraw(true)
		model:SetModelScale( accessData[fem and "fempos" or "malepos"][3] )
		local skin = accessData["skin"]
		local skinFn = isfunction(skin)
		model:SetSkin( skinFn and skin(ent) or skin )
		-- A fixed skin only has to be set when the model is made.
		if not skinFn then model.hgSkinDone = true end
		model:SetBodyGroups( accessData["bodygroups"] or "" )
		model:SetParent(ent, bone)
		model.hgParentEnt = ent
		model.hgParentBone = bone
		model.hgParentModel = entModel
		if accessData.bonemerge then
			model:AddEffects(EF_BONEMERGE)
			model.hgDye = accessData.dye -- keffiyeh and qamis: colours of their own, and cloth that swings
			model:AddCallback("BuildBonePositions", LayOn)
		end
		if accessData["bSetColor"] then
			if ply.GetPlayerColor then 
				model:SetColor(ply:GetPlayerColor():ToColor())
			else
				model:SetColor(ply:GetNWVector("PlayerColor",Vector(1,1,1)):ToColor())
			end
		end

		if accessData["SubMat"] then
			model:SetSubMaterial(0,accessData["SubMat"])
		end

		ply:CallOnRemove("RemoveAccessories"..accessories,function() 
			if ply.modelAccess and IsValid(model) then
				model:Remove()
				model = nil
			end
		end)
		ent:CallOnRemove("RemoveAccessories2"..accessories,function() 
			if ply.modelAccess and IsValid(model) then
				model:Remove()
				model = nil
			end
		end)
	end

	local model = ply.modelAccess[accessories]
	if IsValid(model) and IsValid(ent) and ent.LookupBone then
		if bone and (model.hgParentEnt ~= ent or model.hgParentBone ~= bone) then
			model:SetParent(ent, bone)
			model.hgParentEnt = ent
			model.hgParentBone = bone
		end
		model.hgParentModel = entModel
	end
	--print(ent:GetModel(),ent)
	local mdl = FlexName(entModel)
	if mdl then
		local flexId = model.hgFlexId
		if model.hgFlexFor ~= mdl then
			flexId = model:GetFlexIDByName(mdl)
			model.hgFlexFor, model.hgFlexId = mdl, flexId
		end
		if flexId then model:SetFlexWeight(flexId, 1) end
	end

	-- something that was measured on every face by itself (the grapes)
	local place = accessData.faces and mdl and accessData.faces[mdl]
	if place and model.hgFaceFor ~= mdl then
		model:SetModelScale(place[3])
		model.hgFaceFor = mdl
	end

	if accessData["modelPreRenderCallback"] then
		accessData["modelPreRenderCallback"](ply,ent,model,tAccessories)
	end
	--if model:GetFlexIDByName(ThatPlyIsFemale(ply) and "F" or "M") then
	--	model:SetFlexWeight(model:GetFlexIDByName(ThatPlyIsFemale(ply) and "F" or "M"),1)
	--end
	local skin = accessData["skin"]
	if isfunction(skin) then
		model:SetSkin(skin(ent))
	elseif not model.hgSkinDone then
		model:SetSkin(skin)
		model.hgSkinDone = true
	end

	if not IsValid(model) then ply.modelAccess[accessories] = nil return end

	-- (a qamis stays on under a vest)
	if not accessData.underArmor and ply.armors and accessData["placement"] and ply.armors[accessData["placement"]] then

		return
	end

	if not accessData.underArmor and accessData["placement"] and hg.EquipmentAppearanceSlots[accessData["placement"]] and IsValid(ply:GetEquipmentBySlot(hg.EquipmentAppearanceSlots[accessData["placement"]])) then

		return
	end

	-- Dead players keep their face accessories on the corpse: the old guard
	-- returned for every dead owner, which also killed the render on the death
	-- ragdoll itself. Only hide them when the body is the (undrawn) player
	-- entity, not when it is the corpse ragdoll.
	if not force and ((ent.NotSeen or not ent.shouldTransmit) or (ply:IsPlayer() and not ply:Alive() and not ent:IsRagdoll())) then

		return
	end

	-- Head hats/face accessories must follow the networked beheading state;
	-- a stale organism copy would otherwise leave a hat floating on the stump.
	if accessData["bone"] == "ValveBiped.Bip01_Head1" then
		if hg.HeadGone(ent, ply) then return end
	end

	local ampBone = boneName and hg.amputatedlimbs2 and hg.amputatedlimbs2[boneName]
	if ampBone then
		local gone = (ent.GetNWBool and (ent:GetNWBool("HG_Amputated_" .. ampBone, false)
			or ent:GetNWBool("HG_LegAmputated_" .. ampBone, false)))
			or (ply.GetNWBool and (ply:GetNWBool("HG_Amputated_" .. ampBone, false)
				or ply:GetNWBool("HG_LegAmputated_" .. ampBone, false)))
			or (ent.organism and ent.organism[ampBone.."amputated"])
			or (ply.organism and ply.organism[ampBone.."amputated"])
		if gone and not hg.LimbCut(ent, ply, ampBone) then return end
	end

	-- own fake body seen from outside: the fake camera shrinks the head bone
	-- for first person, but the renderer draws the head back at full size
	if seenOutside == nil then seenOutside = OwnFakeSeenFromOutside(ent) end
	if seenOutside then islply = false end

	if setup != false then
		if not bone then return end
		if not seenOutside and ent:GetManipulateBoneScale(bone):LengthSqr() < 0.1 then return end
		local token = token or FrameToken()
		local pos, ang
		-- The same body pose is drawn in several passes in one frame: work its
		-- accessory offsets out once, then hand the same ones to every pass.
		if model.hgRenderFrame == token and model.hgRenderEnt == ent and model.hgRenderModel == entModel
			and model.hgRenderBone == bone and model.hgRenderFem == fem and model.hgRenderEye == hg.OtherEye then
			pos, ang = model.hgRenderPos, model.hgRenderAng
		else
			local matrix = WornBone(ent, bone)
			if not matrix then return end

			local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()

			local addvec = ((entModel == "models/player/group01/male_06.mdl") and ((accessData.placement == "head") or (accessData.placement == "face"))) and huy_addvec or nil

			local lp = place or accessData[fem and "fempos" or "malepos"]
			pos, ang = LocalToWorld(lp[1], lp[2], bonePos, boneAng)
			if addvec then pos, ang = LocalToWorld(addvec, angle_zero, pos, ang) end

			model.hgRenderFrame, model.hgRenderEnt, model.hgRenderModel = token, ent, entModel
			model.hgRenderBone, model.hgRenderFem, model.hgRenderEye = bone, fem, hg.OtherEye
			model.hgRenderPos, model.hgRenderAng = pos, ang
		end
		
		--model:SetupBones()
		model:SetRenderOrigin(pos)
		model:SetRenderAngles(ang)
	end

	if model:GetParent() != ent then model:SetParent(ent, bone) end
	if !(islply and accessData.norender) and (!setup or accessData.bonemerge) then
		-- a colour of your own on it (cl_cloth.lua)
		local own = not accessData.dye and hg.Cloth.Own(ent, ply, tAccessories, accessories) or nil
		if own then
			hg.Cloth.Paint(model, accessData, own)
		elseif model.hgPainted then
			hg.Cloth.Bare(model, accessData)
		end
		if accessData["bSetColor"] and not own then
			local colorDraw = accessData["vecColorOveride"] or ( ply.GetPlayerColor and ply:GetPlayerColor() or ply:GetNWVector("PlayerColor",Vector(1,1,1)) )
			render.SetColorModulation( colorDraw[1],colorDraw[2],colorDraw[3] )
		end
		
		if accessData.bonemerge then
			model.hgWornBy = ent
			model:InvalidateBoneCache()
		end
		if accessData.dye then hg.Cloth.Draw(model, accessData.dye, ent, ply, tAccessories) else model:DrawModel() end
		
		if accessData["bSetColor"] or own then
			render.SetColorModulation( 1, 1, 1 )
		end
	end
end

local flpos,flang = Vector(4,-1,0),Angle(0,0,0)

local offsetVec,offsetAng = Vector(1,0,0),Angle(100,90,0)

local mat2 = Material("sprites/light_glow02_add_noz")
local mat3 = Material("effects/flashlight/soft")

function DrawAppearance(ent, ply, setup)
	if IsValid(ent) then
		local Access = ent:GetNetVar("Accessories") or ent.PredictedAccessories
		if Access then
			RenderAccessories(ply, Access, setup)
		end
	end
	
	if setup then return end
	
	if not ply:IsPlayer() then return end
	
	local inv = ply:GetNetVar("Inventory")
	local invWeapons = inv and inv["Weapons"]
	if not invWeapons or not invWeapons["hg_flashlight"] then
		if ply.flashlight then
			ply.flashlight:Remove()
			ply.flashlight = nil
		end
		if ply.flmodel then
			ply.flmodel:Remove()
			ply.flmodel = nil
		end
		return
	end

	local wep = ply:GetActiveWeapon()
	local flashlightwep

	if IsValid(wep) then
		local laser = wep.attachments and wep.attachments.underbarrel
		local attachmentData
		if ( laser and !table.IsEmpty(laser) ) or wep.laser then
			if laser and !table.IsEmpty(laser) then
				attachmentData = hg.attachments.underbarrel[laser[1]]
			else
				attachmentData = wep.laserData
			end
		end

		if attachmentData then flashlightwep = attachmentData.supportFlashlight end
	end

	if IsValid(ply.flmodel) then
		ply.flmodel:SetNoDraw(!(ply:GetNetVar("flashlight") and (!wep.IsPistolHoldType or wep:IsPistolHoldType())) or wep.reload or flashlightwep)
	end

	if ply:GetNetVar("flashlight") and not flashlightwep and (!wep.IsPistolHoldType or wep:IsPistolHoldType() or ply.PlayerClassName == "Gordon") and not wep.reload then
		local hand = ent:LookupBone("ValveBiped.Bip01_L_Hand")
		if not hand then return end

		local handmat = ent:GetBoneMatrix(hand)
		if not handmat then return end

		local pos,ang = handmat:GetTranslation(),handmat:GetAngles()--ply:EyeAngles()--(ply:GetEyeTrace().HitPos - ply:EyePos()):Angle()
		local pos,ang = LocalToWorld(offsetVec,offsetAng,pos,ang)

		ply.flmodel = IsValid(ply.flmodel) and ply.flmodel or ClientsideModel("models/runaway911/props/item/flashlight.mdl")
		ply.flmodel:SetModelScale(0.75)

		if ent ~= ply then pos = handmat:GetTranslation() end

		local pos,_ = LocalToWorld(flpos,flang,pos,handmat:GetAngles())

		if IsValid(ply.flmodel) and (ply ~= LocalPlayer() or ply ~= GetViewEntity()) then
			local veclh,lang = hg.FlashlightTransform(ply)
		end

		ply.flmodel:DrawModel()

		ply.flashlight = IsValid(ply.flashlight) and ply.flashlight or ProjectedTexture()
		if ply.flashlight and ply.flashlight:IsValid() and (ply.FlashlightUpdateTime or 0) < CurTime() then
			local flash = ply.flashlight
			ply.FlashlightUpdateTime = CurTime() + 0.01
			flash:SetTexture(mat3:GetTexture("$basetexture"))
			flash:SetFarZ(1500)
			flash:SetHorizontalFOV(60)
			flash:SetVerticalFOV(60)
			flash:SetConstantAttenuation(0.1)
			flash:SetLinearAttenuation(50)
			flash:SetPos(ply.flmodel:GetPos() + ply.flmodel:GetAngles():Forward() * (ply:GetVelocity():Length() / 10 + 15))
			flash:SetAngles(ply.flmodel:GetAngles())
			if hg.Perf and hg.Perf.Light then hg.Perf.Light(flash, ply, ply.flmodel:GetPos()) end
			flash:Update()
		end

		--[[ply.dlight = DynamicLight( ply:EntIndex() )
		if ( ply.dlight ) then
			ply.dlight.pos = ply.flmodel:GetPos()
			ply.dlight.r = 255
			ply.dlight.g = 255
			ply.dlight.b = 255
			ply.dlight.brightness = -3
			ply.dlight.decay = 400
			ply.dlight.size = 100
			ply.dlight.dietime = CurTime() + 0.1
		else
			ply.dlight = DynamicLight( ply:EntIndex() )
		end--]]

		local view = render.GetViewSetup(true)
		local deg = ply.flmodel:GetAngles():Forward():Dot(view.angles:Forward())
		deg = math.ease.InBack(-deg + 0.05) * 2
		deg = -deg
		local chekvisible = util.TraceLine({
			start = ply.flmodel:GetPos() + ply.flmodel:GetAngles():Forward() * 6,
			endpos = view.origin,
			filter = {ply, ent, ply.flmodel, LocalPlayer()},
			mask = MASK_VISIBLE
		})

		if deg < 0 and not chekvisible.Hit then
			render.SetMaterial(mat2)
			render.DrawSprite(ply.flmodel:GetPos() + ply.flmodel:GetAngles():Forward() * 5 + ply.flmodel:GetAngles():Right() * -0.5, 50 * math.min(deg, 0), 50 * math.min(deg, 0), color_white)
		end
	else
		if ply.flashlight and IsValid(ply.flashlight) then
			ply.flashlight:Remove()
			ply.flashlight = nil
		end
	end
end

hook.Add("RenderScreenspaceEffects","AppearanceShitty",function()
	if (not LocalPlayer():Alive()) or LocalPlayer():GetViewEntity() ~= LocalPlayer() then return end
	local ply = LocalPlayer()
	local acsses = ply:GetNetVar("Accessories", "none")

	if istable(acsses) then
		for k,accessoriess in ipairs(acsses) do
			local accessData = hg.Accessories[accessoriess]
			if not accessData then continue end
			if ply.armors and accessData["placement"] and ply.armors[accessData["placement"]] then continue end
			if accessData.ScreenSpaceEffects then
				accessData.ScreenSpaceEffects()
			end
		end
	elseif acsses then
		local accessData = hg.Accessories[acsses]
		if not accessData then return end
		if ply.armors and accessData["placement"] and ply.armors[accessData["placement"]] then return end
		if accessData.ScreenSpaceEffects then
			accessData.ScreenSpaceEffects()
		end
	end
end)

function CoolRenderAccessories(ply, accessories)

	if not IsValid(ply) or not accessories then return end

	if accessories == "none" then return end

	local wep = ply:IsPlayer() and ply:GetActiveWeapon()

	local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply

	local token, lp, spec, viewer = FrameInfo()
	islply = not hg.OtherEye and ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == spec and viewer == spec

	if islply and IsValid(wep) and whitelist[wep:GetClass()] then
		if not ent.modelAccess then return end
		for k,v in ipairs(ent.modelAccess) do
			if IsValid(v) then
				v:Remove()
				v = nil
			end
		end
		return
	end

	-- (out of the picture they are only not drawn: they used to be thrown away and made anew every time you turned round)
	if ent.shouldTransmit and ent.NotSeen then return end
	if not ent.shouldTransmit then
		if not ent.modelAccess then return end
		for k,v in ipairs(ent.modelAccess) do
			if IsValid(v) then
				v:Remove()
				v = nil
			end
		end
		return
	end

	-- (worked out once, not again for every accessory drawn below)
	local seenOutside = OwnFakeSeenFromOutside(ent, lp, viewer)
	local entModel = IsValid(ent) and ent:GetModel() or ""
	local fem = ThatPlyIsFemale(ent)
	if istable(accessories) then
		for k = 1, #accessories do
			local accessoriess = accessories[k]
			local accessData = hg.Accessories[accessoriess]
			if not accessData then continue end
			if not accessData.needcoolRender then continue end

			DrawAccesories(ply,ent,accessoriess,accessData,islply,nil,nil,nil,seenOutside,fem,entModel,token)
		end
	else
		local accessData = hg.Accessories[accessories]
		if not accessData then return end
		if not accessData.needcoolRender then return end

		DrawAccesories(ply,ent,accessories,accessData,islply,nil,nil,nil,seenOutside,fem,entModel,token)
	end
end

function RenderAccessoriesCool(ent,ply)
	if not IsValid(ent) then return end
	local accessories = ent:GetNetVar("Accessories")
	if accessories then
		CoolRenderAccessories(ent, accessories)
	end
end

-- fractured: hg_corpse_acc_debug - look at a corpse and run it: prints every
-- reason its accessories could be skipped (same checks as DrawAccesories)
concommand.Add("hg_corpse_acc_debug", function()
	local lp = LocalPlayer()
	local tr = util.TraceLine({ start = EyePos(), endpos = EyePos() + EyeAngles():Forward() * 400, filter = lp })
	local rag = IsValid(tr.Entity) and tr.Entity:IsRagdoll() and tr.Entity or nil
	if not rag then
		local best, bd = nil, 200 * 200
		for _, r in ipairs(ents.FindByClass("prop_ragdoll")) do
			local d = r:GetPos():DistToSqr(tr.HitPos)
			if d < bd then best, bd = r, d end
		end
		rag = best
	end
	if not rag then print("[corpse acc] no ragdoll in front of you") return end
	local function p(...) print("[corpse acc] " .. string.format(...)) end
	local owner = rag:GetNWEntity("ply")
	local nv = rag:GetNetVar("Accessories")
	p("ragdoll %s  owner %s  owner alive %s  owner fake %s", tostring(rag), tostring(owner),
		tostring(IsValid(owner) and owner:Alive()), tostring(IsValid(owner) and owner.FakeRagdoll == rag))
	p("Accessories netvar: %s   PredictedAccessories: %s", istable(nv) and table.concat(nv, ", ") or tostring(nv),
		istable(rag.PredictedAccessories) and table.concat(rag.PredictedAccessories, ", ") or tostring(rag.PredictedAccessories))
	p("shouldTransmit %s  NotSeen %s  RenderOverride %s", tostring(rag.shouldTransmit), tostring(rag.NotSeen), tostring(rag.RenderOverride ~= nil))
	local hb = rag:LookupBone("ValveBiped.Bip01_Head1")
	p("head bone %s scale %s (accessories skipped below 0.32)", tostring(hb), hb and tostring(rag:GetManipulateBoneScale(hb)) or "-")
	p("armors %s", rag.armors and table.ToString(rag.armors, "", false) or "nil")
	p("head gone: NW %s/%s  organism %s", tostring(rag:GetNWBool("HG_HeadAmputated", false)), tostring(rag:GetNWBool("HG_NoHead", false)),
		tostring(rag.organism and rag.organism.headamputated))
	local list = rag:GetNetVar("Accessories") or rag.PredictedAccessories
	if isstring(list) then list = { list } end
	for _, name in ipairs(istable(list) and list or {}) do
		local d = hg.Accessories[name]
		if not d then p("  %s: unknown accessory", name) continue end
		local why = "should draw"
		if d.needcoolRender then why = "drawn by the 'cool' path" end
		if rag.armors and d.placement and rag.armors[d.placement] then why = "hidden by armor in slot " .. d.placement end
		local slot = d.placement and hg.EquipmentAppearanceSlots and hg.EquipmentAppearanceSlots[d.placement]
		local eq = slot and rag:GetEquipmentBySlot(slot)
		if IsValid(eq) then why = "hidden by equipment " .. tostring(eq) .. " in slot " .. d.placement end
		local m = rag.modelAccess and rag.modelAccess[name]
		p("  %s (bone %s, placement %s): %s  model %s", name, tostring(d.bone), tostring(d.placement), why, tostring(m))
	end
end)