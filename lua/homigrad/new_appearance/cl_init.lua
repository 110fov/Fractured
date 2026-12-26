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

-- fractured: the local player's own fake body seen from outside (third
-- person / ragdoll camera): the head is drawn, so its accessories must be too
-- (and so must they in a mirror or on the picture of a camera)
local function OwnFakeSeenFromOutside(ent)
	local lp, through = LocalPlayer(), GetViewEntity()
	-- (or you look out of a camera that stands somewhere)
	if hg.OtherEye or IsValid(through) and through ~= lp then
		return IsValid(ent) and (ent == lp or ent == follow or ent == lp.FakeRagdoll or ent == lp:GetNWEntity("FakeRagdoll"))
	end
	if not IsValid(ent) or not ent:IsRagdoll() then return false end
	if not (hg.OwnFakeCamOutside and hg.OwnFakeCamOutside()) then return false end
	local lp = LocalPlayer()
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

local function WriteDown(ent)
	for k in pairs(laid) do laid[k] = nil end
	for b in pairs(wornBones[ent:GetModel() or ""] or laid) do laid[b] = ent:GetBoneMatrix(b) end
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
	if not IsValid(ent) or model.hgWornBy ~= ent then return end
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
		return
	end
	for i = 1, #list do
		local m = laid[list[i][2]]
		if m then model:SetBoneMatrix(list[i][1], m) end
	end
end

function RenderAccessories(ply, accessories, setup)

	if not IsValid(ply) or not accessories then return end

	if accessories == "none" then return end

	local wep = ply:IsPlayer() and ply:GetActiveWeapon()

	local fake = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll
		or (ply.GetNWEntity and ply:GetNWEntity("FakeRagdoll"))
	local old = IsValid(ply.OldRagdoll) and ply.OldRagdoll:IsRagdoll() and ply.OldRagdoll or nil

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

	islply = ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == (LocalPlayer():Alive() and LocalPlayer() or LocalPlayer():GetNWEntity("spect",LocalPlayer())) and GetViewEntity() == (LocalPlayer():Alive() and LocalPlayer() or LocalPlayer():GetNWEntity("spect",LocalPlayer()))
	
	local fountains = GetNetVar("fountains") or {}
	if ent == follow and (hg_firstperson_death:GetBool() or (hg.FirstPersonDead and hg.FirstPersonDead())) and !fountains[ent] then islply = true end
	if islply and OwnFakeSeenFromOutside(ent) then islply = false end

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

	if not ent.shouldTransmit or ent.NotSeen then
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
	if istable(accessories) then
		for k = 1, #accessories do
			local accessoriess = accessories[k]
			local accessData = hg.Accessories[accessoriess]
			if not accessData then continue end
			if accessData.needcoolRender then continue end

			DrawAccesories(ply, ent, accessoriess, accessData, islply, nil, setup, accessories)
		end
	else
		local accessData = hg.Accessories[accessories]
		if accessData and not accessData.needcoolRender then
			DrawAccesories(ply, ent, accessories, accessData, islply, nil, setup)
		end
	end
	laidOf = nil
end

local huy_addvec = Vector(0.4,0,0.4)
function DrawAccesories(ply, ent, accessories,accessData, islply, force, setup, tAccessories)
	if not accessories then return end
	if not accessData then return end

	ply.modelAccess = ply.modelAccess or {}

	local fem = ThatPlyIsFemale(ent)
	-- The cached accessory model is built for one body sex: when the player's
	-- model changes (disguise swap / random appearance) recreate it with the
	-- right model and scale, otherwise hats end up in incorrect places.
	if not IsValid(ply.modelAccess[accessories]) or ply.modelAccess[accessories].hgFem ~= fem then
		if not accessData["model"] then return end
		if IsValid(ply.modelAccess[accessories]) then
			ply.modelAccess[accessories]:Remove()
			ply.modelAccess[accessories] = nil
		end
		ply.modelAccess[accessories] = ClientsideModel(fem and accessData["femmodel"] or accessData["model"], RENDERGROUP_BOTH)
		ply.modelAccess[accessories].hgFem = fem

		local model = ply.modelAccess[accessories]
		model:SetNoDraw(true)
		model:SetModelScale( accessData[fem and "fempos" or "malepos"][3] )
		model:SetSkin( isfunction(accessData["skin"]) and accessData["skin"](ent) or accessData["skin"] )
		model:SetBodyGroups( accessData["bodygroups"] or "" )
		model:SetParent(ent, ent:LookupBone(accessData["bone"]))
		model.hgParentEnt = ent
		model.hgParentBone = ent:LookupBone(accessData["bone"])
		if accessData.bonemerge then
			model:AddEffects(EF_BONEMERGE)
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
		local parentBone = ent:LookupBone(accessData["bone"])
		if parentBone and (model.hgParentEnt ~= ent or model.hgParentBone ~= parentBone) then
			model:SetParent(ent, parentBone)
			model.hgParentEnt = ent
			model.hgParentBone = parentBone
		end
	end
	--print(ent:GetModel(),ent)
	local mdl = string.Split(string.sub(ent:GetModel(),1,-5),"/")[#string.Split(string.sub(ent:GetModel(),1,-5),"/")]
	if mdl and model:GetFlexIDByName(mdl) then
		model:SetFlexWeight(model:GetFlexIDByName(mdl),1)
	end

	if accessData["modelPreRenderCallback"] then
		accessData["modelPreRenderCallback"](ply,ent,model,tAccessories)
	end
	--if model:GetFlexIDByName(ThatPlyIsFemale(ply) and "F" or "M") then
	--	model:SetFlexWeight(model:GetFlexIDByName(ThatPlyIsFemale(ply) and "F" or "M"),1)
	--end
	model:SetSkin( isfunction(accessData["skin"]) and accessData["skin"](ent) or accessData["skin"] )

	if not IsValid(model) then ply.modelAccess[accessories] = nil return end

	if ply.armors and accessData["placement"] and ply.armors[accessData["placement"]] then

		return
	end

	if accessData["placement"] and hg.EquipmentAppearanceSlots[accessData["placement"]] and IsValid(ply:GetEquipmentBySlot(hg.EquipmentAppearanceSlots[accessData["placement"]])) then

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

	local ampBone = hg.amputatedlimbs2 and hg.amputatedlimbs2[accessData["bone"]]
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
	local seenOutside = OwnFakeSeenFromOutside(ent)
	if seenOutside then islply = false end

	if setup != false then
		local bone = ent:LookupBone(accessData["bone"])
		if not bone then return end
		if not seenOutside and ent:GetManipulateBoneScale(bone):LengthSqr() < 0.1 then return end
		local matrix = WornBone(ent, bone)
		if not matrix then return end

		local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()

		local addvec = ((ent:GetModel() == "models/player/group01/male_06.mdl") and ((accessData.placement == "head") or (accessData.placement == "face"))) and huy_addvec or vector_origin

		local pos, ang = LocalToWorld(accessData[fem and "fempos" or "malepos"][1], accessData[fem and "fempos" or "malepos"][2], bonePos, boneAng)
		local pos = LocalToWorld(addvec, angle_zero, pos, ang)
		
		--model:SetupBones()
		model:SetRenderOrigin(pos)
		model:SetRenderAngles(ang)
	end

	if model:GetParent() != ent then model:SetParent(ent, bone) end
	if !(islply and accessData.norender) and (!setup or accessData.bonemerge) then
		if accessData["bSetColor"] then
			local colorDraw = accessData["vecColorOveride"] or ( ply.GetPlayerColor and ply:GetPlayerColor() or ply:GetNWVector("PlayerColor",Vector(1,1,1)) )
			render.SetColorModulation( colorDraw[1],colorDraw[2],colorDraw[3] )
		end
		
		if accessData.bonemerge then
			model.hgWornBy = ent
			model:InvalidateBoneCache()
		end
		model:DrawModel()
		
		if accessData["bSetColor"] then
			render.SetColorModulation( 1, 1, 1 )
		end
	end
end

local flpos,flang = Vector(4,-1,0),Angle(0,0,0)

local offsetVec,offsetAng = Vector(1,0,0),Angle(100,90,0)

local mat2 = Material("sprites/light_glow02_add_noz")
local mat3 = Material("effects/flashlight/soft")

function DrawAppearance(ent, ply, setup)
    local Access = ent:GetNetVar("Accessories") or ent.PredictedAccessories
	
	if IsValid(ent) and Access then
		RenderAccessories(ply, Access, setup)
	end
	
	if setup then return end
	
	if not ply:IsPlayer() then return end
	
	local inv = ply:GetNetVar("Inventory",{})
	if not inv["Weapons"] or not inv["Weapons"]["hg_flashlight"] then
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

	islply = not hg.OtherEye and ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == (LocalPlayer():Alive() and LocalPlayer() or LocalPlayer():GetNWEntity("spect",LocalPlayer())) and GetViewEntity() == (LocalPlayer():Alive() and LocalPlayer() or LocalPlayer():GetNWEntity("spect",LocalPlayer()))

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

	if not ent.shouldTransmit or ent.NotSeen then
		if not ent.modelAccess then return end
		for k,v in ipairs(ent.modelAccess) do
			if IsValid(v) then
				v:Remove()
				v = nil
			end
		end
		return
	end

	if istable(accessories) then
		for k = 1, #accessories do
			local accessoriess = accessories[k]
			local accessData = hg.Accessories[accessoriess]
			if not accessData then continue end
			if not accessData.needcoolRender then continue end

			DrawAccesories(ply,ent,accessoriess,accessData,islply)
		end
	else
		local accessData = hg.Accessories[accessories]
		if not accessData then return end
		if not accessData.needcoolRender then return end

		DrawAccesories(ply,ent,accessories,accessData,islply)
	end
end

function RenderAccessoriesCool(ent,ply)
	if IsValid(ent) and ent:GetNetVar("Accessories") then
		CoolRenderAccessories(ent, ent:GetNetVar("Accessories", "none"))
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