AddCSLuaFile()
local angFull = Angle(-30, 30, 30)
local angZero = Angle(0, 0, 0)
hg.attachments = hg.attachments or {}
SWEP.availableAttachments = {}
local hg_random_atts = ConVarExists("hg_random_atts") and GetConVar("hg_random_atts") or CreateConVar("hg_random_atts", 0, FCVAR_SERVER_CAN_EXECUTE, "Toggle random attachments on weapon spawn", 0, 1)
function SWEP:ClearAttachments()
	self.attachments = {
		barrel = {},
		sight = {},
		mount = {},
		grip = {},
		underbarrel = {},
		magwell = {},
	}

	if SERVER then
		if self.attachments and table.IsEmpty(self.attachments.barrel) then self.attachments.barrel = self.availableAttachments.barrel and self.availableAttachments.barrel["empty"] or {} end
		if self.attachments and table.IsEmpty(self.attachments.sight) then self.attachments.sight = self.availableAttachments.sight and self.availableAttachments.sight["empty"] or {} end
		if self.attachments and table.IsEmpty(self.attachments.mount) then self.attachments.mount = self.availableAttachments.mount and self.availableAttachments.mount["empty"] or {} end
	end

	if self.StartAtt then
		for i,att in ipairs(self.StartAtt) do
			hg.SetAttachment(self.attachments,att,self:GetClass())
		end
	end

	if SERVER then timer.Simple(0.2, function() if IsValid(self) then self:SetNetVar("attachments",self.attachments) end end) end
	self:CallOnRemove("removeAtt", function()
		self.attachments = nil
		if self.modelAtt then
			for atta, model in pairs(self.modelAtt) do
				if not atta then continue end
				if IsValid(model) then model:Remove() end
				self.modelAtt[atta] = nil
			end
		end
	end)

	return self.attachments
end

function hg.ClearAttachments(wep)
	local self = weapons.Get(wep)
	local tbl = {}

	tbl.attachments = {
		barrel = {},
		sight = {},
		mount = {},
		grip = {},
		underbarrel = {},
		magwell = {},
	}

	if SERVER then
		if tbl.attachments and table.IsEmpty(tbl.attachments.barrel) then tbl.attachments.barrel = self.availableAttachments.barrel and self.availableAttachments.barrel["empty"] or {} end
		if tbl.attachments and table.IsEmpty(tbl.attachments.sight) then tbl.attachments.sight = self.availableAttachments.sight and self.availableAttachments.sight["empty"] or {} end
		if tbl.attachments and table.IsEmpty(tbl.attachments.mount) then tbl.attachments.mount = self.availableAttachments.mount and self.availableAttachments.mount["empty"] or {} end
	end

	if self.StartAtt then
		for i,att in ipairs(self.StartAtt) do
			hg.SetAttachment(tbl.attachments,att,wep)
		end
	end
	
	return tbl.attachments
end

function hg.SetAttachment(tbl,att,wep)
	if not wep then return end
	local wep = weapons.Get(wep)
	if not wep then return end
	local placement = nil

	for plc, tbl in pairs(hg.attachments) do
		placement = tbl[att] and tbl[att][1] or placement
	end

	if not placement then return end

	local i
	if wep.availableAttachments[placement] then
		for n, atta in pairs(wep.availableAttachments[placement]) do
			i = istable(atta) and atta[1] == att and n or i
		end
	end
	
	tbl[placement] = i and wep.availableAttachments[placement][i] or {att, {}}
end

function SWEP:HasAttachment(whereabouts, attachment)
	if whereabouts == "sight" and attachment == "optic" and self.scopedef then return true, false end
	if not self.attachments then return false end
	local has = self.attachments[whereabouts]
	if not has or table.IsEmpty(has) then return false end
	if attachment then
		has = string.find(has[1], attachment) and true
	else
		has = has[1] ~= "empty"
	end
	
	return has and self.attachments[whereabouts], has and hg.attachments[whereabouts][self.attachments[whereabouts][1]]
end

function SWEP:GetAttachmentModel(whereabouts, attachment)
	if self:HasAttachment(whereabouts,attachment) and self.modelAtt and self.modelAtt[whereabouts] then
		return self.modelAtt[whereabouts]
	end
end

function SWEP:GetAttachmentInfo(whereabouts, attachment)
	local att,attdata = self:HasAttachment(whereabouts,attachment)

	return attdata
end

function SWEP:ThinkAtt()
end

local colBlackTransparent = Color(0, 0, 0, 125)
local angZero = Angle(0, 0, 0)
local vecZero = Vector(0, 0, 0)
function SWEP:ThinkAtt()
	if true then return end
	if SERVER then return end
	local att = self:GetMuzzleAtt()
	local owner = self:GetOwner()
	if not self:IsLocal() then return end
end


local angZero = Angle(0, 0, 0)
local vecZero = Vector(0, 0, 0)
local vecadd = Vector(0,0,0)
local hg_attachment_draw_distance = ConVarExists("hg_attachment_draw_distance") and GetConVar("hg_attachment_draw_distance") or CreateClientConVar("hg_attachment_draw_distance", 0, true, nil, "distance to draw attachments", 0, 4096)

-- 50% white overlay, faded in/out only while the attachment-name phase runs.
local WHITE_FADE = 1
local function InspectWhiteAmount(wep)
	if not CLIENT then return 0 end
	local ply = LocalPlayer()
	if not IsValid(ply) or wep ~= ply:GetActiveWeapon() then return 0 end
	if wep.hgInspectNoAttachments then return 0 end

	local now = CurTime()
	local s, e = wep.hgInspectWhiteStart, wep.hgInspectWhiteEnd
	if not s or not e or now <= s or now >= e then return 0 end
	local fade = math.min((now - s) / WHITE_FADE, (e - now) / WHITE_FADE)
	return math.Clamp(fade, 0, 1) * 0.6
end

-- Soft white bloom around the attachments while the white tint is active.
hook.Add("PreDrawHalos", "hg_inspect_attachment_glow", function()
	if not CLIENT then return end
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return end

	local white = InspectWhiteAmount(wep)
	if white <= 0 then return end

	local models = {}
	for plc in pairs(wep.attachments or {}) do
		local model = wep.modelAtt and wep.modelAtt[plc]
		if IsValid(model) then models[#models + 1] = model end
	end
	if #models > 0 then
		halo.Add(models, Color(255, 255, 255, 255 * math.min(white * 2, 1)), 6, 6, 1, true)
	end
end)

function SWEP:DrawAttachments()
	local owner = self:GetOwner()
	self.attacments = self:GetNetVar("attachments",{})
	//self.Supressor = (self:HasAttachment("barrel", "supressor") and true) or self.SetSupressor
	local magwell, magwellData = self:HasAttachment("magwell")
	if magwellData then 
		self.Primary.ClipSize = magwellData.capacity
	else
		self.Primary.ClipSize = self.Primary.ClipSize2 or self.Primary.ClipSize
	end
	
	if SERVER then return end

	local gun = self:GetWeaponEntity()
	local att = self:GetMuzzleAtt(self:GetWM(), true)
	if not att then return end
	local pos, ang = att.Pos, att.Ang
	
	local available = self.availableAttachments

	if not IsValid(gun) or not att then return end
	
	if self.attachments == nil and CLIENT then
		self:SyncAtts()
		return
	end
	

	if self.availableAttachments.mount then
		if self.availableAttachments.mount then
			if not self.attachments then return end
			local data = self.attachments["sight"] and self.attachments["sight"][1] and hg.attachments.sight[self.attachments["sight"][1]] or self.attachments["underbarrel"] and self.attachments["underbarrel"][1] and hg.attachments.underbarrel[self.attachments["underbarrel"][1]]
			if data then
				self.attachments.mount = self.availableAttachments.mount[data.mountType]
			end
		end
	end
	

	self.modelAtt = self.modelAtt or {}
	local flagRemovehuy = false
	for plc,att in pairs(self.attachments) do
		local attdata = hg.attachments[plc][att[1]]
		
		local tblhuy = self:HasAttachment(plc) and available[plc] and ((available[plc][att[1]] and istable(available[plc][att[1]]) and available[plc][att[1]][2]) or (istable(available[plc]["removehuy"]) and available[plc]["removehuy"][attdata.mountType] or available[plc]["removehuy"]))
		if tblhuy then flagRemovehuy = true end
		
		if not tblhuy and not flagRemovehuy then tblhuy = att[2] end
		
		if istable(tblhuy) and not table.IsEmpty(tblhuy) then
			for index, mat in pairs(tblhuy) do
				local submat = gun:GetSubMaterial(index)
				--submat = #submat > 0 and submat or gun:GetMaterials()[index]
				
				if submat ~= (mat or "null") then gun:SetSubMaterial(index, mat or "null") end
			end
		end
		--print(att[1])
		if not self:HasAttachment(plc,att[1]) then continue end

		local model = self.modelAtt[plc]
		
		if owner ~= LocalPlayer() and hg_attachment_draw_distance:GetInt() ~= 0 and (hg_attachment_draw_distance:GetInt() ^ 2) < ((LocalPlayer():GetPos() - gun:GetPos()):LengthSqr()) and not attdata.shouldalwaysdraw then if IsValid(model) then model:Remove() end continue end
		
		if not IsValid(model) and attdata[2] and attdata[2] ~= "" then
			self.modelAtt[plc] = ClientsideModel(attdata[2])
			model = self.modelAtt[plc]
			model:SetNoDraw(true)
		end
		
		if not IsValid(model) then continue end

		if attdata[4] and not table.IsEmpty(attdata[4]) then
			for index, mat in pairs(attdata[4]) do
				local submat = model:GetSubMaterial(index)
				submat = #submat > 0 and submat or model:GetMaterials()[index]

				if submat ~= (mat or "null") then model:SetSubMaterial(index, mat or "null") end
			end
		end

		self:Attachment_Transform(model,pos,ang,plc,att,attdata,available)

		if attdata.drawFunction then
			attdata.drawFunction(self,model)
		end

		hg.attachmentFunc(self, attdata)
	end
end

if CLIENT then
	local vec = Vector()
	local addPos = Vector()
	local vecZero = Vector()
	local posa = Vector()
	local newview = Vector()
	function SWEP:GetCameraOverride(view)
		local info = self:GetAttachmentInfo("sight")
		local sight = info and info.offsetView
		if not info then
			info = self:GetAttachmentInfo("underbarrel")
			sight = info and info.offsetView
		end
		if sight then
			newview[1] = -sight[3]
			newview[2] = -sight[1]
			newview[3] = -sight[2]
			local model = self:GetAttachmentModel(info[1])
			if not IsValid(model) then return view.origin end
			local ang = select(3,self:GetTrace())
			ang:RotateAroundAxis(ang:Forward(),90)
			local pos = LocalToWorld(newview,angle_zero,model:GetPos(),ang)
			
			if info.viewFunction then
				pos = info.viewFunction(self,model,pos)
			end
			
			return pos
		end
		return false
	end
end
function SWEP:Attachment_Transform(model,pos,ang,plc,att,attdata,available)
	vecadd:Zero()
	if att[2] and isvector(att[2]) then vecadd:Add(att[2]) end
	if available[plc] and available[plc]["mount"] and isvector(available[plc]["mount"]) then vecadd:Add(available[plc]["mount"]) end
	if available[plc] and istable(available[plc]["mount"]) and available[plc]["mount"][attdata.mountType] and isvector(available[plc]["mount"][attdata.mountType]) then vecadd:Add(available[plc]["mount"][attdata.mountType]) end
	if attdata.offset and isvector(attdata.offset) then vecadd:Add(attdata.offset) end
	local addAng = attdata[3] + (available[plc] and (isangle(available[plc]["mountAngle"]) and available[plc]["mountAngle"] or istable(available[plc]["mountAngle"]) and available[plc]["mountAngle"][attdata.mountType] or angZero) or angZero)

	vecadd:Rotate(ang)
	vecadd:Add(pos)

	local _, ang = LocalToWorld(vecZero, addAng, vecZero, ang)

	if attdata.transformFunction then
		attdata.transformFunction(self,model,vecadd,ang)
	end

	if attdata.bBonemerge and not model.bBonemerged then
		model:SetParent(self:GetWM())
		model:AddEffects(EF_BONEMERGE)
		model.bBonemerged = true
	end

	if attdata.fScale and not model.bScaled then
		model:SetModelScale(attdata.fScale,0)
	end
	--model:SetParent(self:GetWM())
	model:SetRenderOrigin(vecadd)
	model:SetRenderAngles(ang)

	model:SetPos(vecadd)
	model:SetAngles(ang)
	
	model:SetupBones()
	local addred = string.find(att[1], "supressor") and 5 * self.dmgStack2 / 30 or 0
	local white = InspectWhiteAmount(self)
	render.SetColorModulation(1 + addred,1,1)
	if (IsValid(self:GetOwner()) and attdata.norenderWhenDrop) or not attdata.norenderWhenDrop then
		model:DrawModel()

		if white > 0 then
			local oldMat = model:GetMaterial()
			model:SetMaterial("models/debug/debugwhite")
			render.SetColorModulation(1,1,1)
			render.SetBlend(white)
			render.OverrideDepthEnable(true, false)
			render.SuppressEngineLighting(true)
			model:DrawModel()
			render.SuppressEngineLighting(false)
			render.OverrideDepthEnable(false)
			render.SetBlend(1)
			model:SetMaterial(oldMat or "")
		end
		if self.hgInspectFlashStart and hg.InspectFlashOverlay then hg.InspectFlashOverlay(self, model) end
	end
	render.SetColorModulation(1,1,1)

	if attdata.mount then
		if not IsValid(self.modelAtt["mountex"]) then
			self.modelAtt["mountex"] = ClientsideModel(attdata.mount)
			self.modelAtt["mountex"]:SetNoDraw(true)
		end

		local mount = self.modelAtt["mountex"]
		
		local pos = vecZero
		pos:Set(attdata.mountVec)
		pos:Rotate(model:GetAngles())
		pos:Add(model:GetPos())
		local _, ang = LocalToWorld(vecZero, attdata.mountAng, vecZero, model:GetAngles())
		mount:SetRenderOrigin(pos)
		mount:SetRenderAngles(ang)
		mount:SetPos(pos)
		mount:SetAngles(ang)
		mount:SetupBones()
		mount:DrawModel()

		if white > 0 then
			local oldMountMat = mount:GetMaterial()
			mount:SetMaterial("models/debug/debugwhite")
			render.SetBlend(white)
			render.OverrideDepthEnable(true, false)
			render.SuppressEngineLighting(true)
			mount:DrawModel()
			render.SuppressEngineLighting(false)
			render.OverrideDepthEnable(false)
			render.SetBlend(1)
			mount:SetMaterial(oldMountMat or "")
		end
		if self.hgInspectFlashStart and hg.InspectFlashOverlay then hg.InspectFlashOverlay(self, mount) end
	end

	if attdata.holotex then--just create a second model with only glass for stencil (why cant i render just the glass bruuh)
		local model2 = model.model
		if not IsValid(model2) then
			model2 = ClientsideModel(attdata[2])
			model2:SetNoDraw(true)
			model.model = model2
			
			self.holomodels = self.holomodels or {}
			self.holomodels[model2] = true

			model:CallOnRemove("removeshithole",function()
				self.holomodels = self.holomodels or {}
				
				if self.holomodels then
					self.holomodels[model2] = nil
				end

				if IsValid(model2) then
					model2:Remove()
				end
			end)

		end
		
		if not model2.submats then
			model2:SetSubMaterial(0,"null")
			model2:SetSubMaterial(1,"white")

			model:SetSubMaterial(0,"")
			model:SetSubMaterial(1,"null")
			for i,mat in pairs(model:GetMaterials()) do
				if mat != attdata.holotex or mat != attdata.mat then continue end
				model:SetSubMaterial(i,"null")
			end
			model2.submats = true
		end

		model2:SetRenderOrigin(vecadd)
		model2:SetRenderAngles(ang)

		model2:SetPos(vecadd)
		model2:SetAngles(ang)

		model2:SetupBones()
		model2:SetModelScale(attdata.modelscale or 1)
		//model2:DrawModel()
	end
end

if SERVER then
	util.AddNetworkString("hmcd_togglelaser")
	local laserThingies = {
		[0] = 1,
		[1] = 0,
		[2] = 3,
		[3] = 2,
	}

	concommand.Add("hmcd_togglelaser", function(ply, cmd, args)
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.attachments then return end
		if not wep:HasAttachment("underbarrel") then return end
		wep.lasertoggle = laserThingies[wep.lasertoggle or 0]
		ply:EmitSound("weapons/ump45/ump45_fireselect.wav", 65)
		net.Start("hmcd_togglelaser")
		net.WriteEntity(wep)
		net.WriteInt(wep.lasertoggle, 5)
		net.Broadcast()
	end)

	local flashlightThingies = {
		[0] = 2,
		[2] = 0,
		[1] = 3,
		[3] = 1,
	}

	hook.Add("PlayerSwitchFlashlight", "flashlightHuy", function(ply)
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.attachments then return end
		if not wep:HasAttachment("underbarrel") then return false end
		wep.lasertoggle = flashlightThingies[wep.lasertoggle or 0]
		ply:EmitSound("weapons/ump45/ump45_fireselect.wav", 65)
		net.Start("hmcd_togglelaser")
		net.WriteEntity(wep)
		net.WriteInt(wep.lasertoggle, 5)
		net.Broadcast()
		return false
	end)
else
	net.Receive("hmcd_togglelaser", function()
		local wep = net.ReadEntity()
		local turn = net.ReadInt(5)
		wep.lasertoggle = turn
	end)
end

if CLIENT then
	local function removeFlashlights(self)
		if self.flashlight and self.flashlight:IsValid() then
			self.flashlight:Remove()
			self.flashlight = nil
		end
	end

	local vecZero, angZero = Vector(0, 0, 0), Angle(0, 0, 0)
	local mat = Material("sprites/rollermine_shock")
	local mat2 = Material("sprites/light_glow02_add_noz")
	local mat3 = Material("effects/flashlight/soft")
	local mat4 = Material("sprites/light_ignorez", "alphatest")
	local colorTransparent = Color(0,0,0,0)
	function SWEP:DrawLaser()
		if not self.shouldTransmit then return end
		local laser = self.attachments.underbarrel
		if not laser or table.IsEmpty(laser) and not self.laser then return end
		local attachmentData
		if laser and not table.IsEmpty(laser) then
			attachmentData = hg.attachments.underbarrel[laser[1]]
		else
			attachmentData = self.laserData
		end

		if not self.modelAtt then
			self.modelAtt = {}
			return
		end
		
		local model = self.modelAtt["underbarrel"] or self:GetWeaponEntity()
		if not IsValid(model) then return end
		local pos, anga = model:GetPos(), model:GetAngles()
		local pos, ang = LocalToWorld(attachmentData.offsetPos or vecZero, attachmentData.offsetAng or angZero, pos, anga)
		//local tr, _, _ = self:GetTrace()
		
		//if not IsValid(self:GetOwner()) or not self:GetOwner():IsPlayer() then ang = anga end

		--[[
			if not IsValid(lply.EZNVGlamp) then
				lply.EZNVGlamp = ProjectedTexture()
				lply.EZNVGlamp:SetTexture("effects/flashlight001")
				lply.EZNVGlamp:SetBrightness(.05)
			else
				local Ang = EyeAngles()
				lply.EZNVGlamp:SetPos(lply:EyePos())
				lply.EZNVGlamp:SetEnableShadows(false)
				lply.EZNVGlamp:SetAngles(Ang)
				lply.EZNVGlamp:SetConstantAttenuation(.1)
				local FoV = lply:GetFOV()
				lply.EZNVGlamp:SetFOV(FoV+45)
				lply.EZNVGlamp:SetFarZ(150000 / FoV)
				lply.EZNVGlamp:Update()
			end
		--]]

		if (self.lasertoggle == 2 or self.lasertoggle == 3) and attachmentData.supportFlashlight and (not attachmentData.nvgFlashlight or (lply.NVGEnabled)) then
			self.flashlight = self.flashlight or ProjectedTexture()
			local tr = util.TraceLine({
				start = pos + ang:Forward() * 10,
				endpos = pos + ang:Forward() * 400 ,
				filter = {self, self:GetOwner(), self:GetWeaponEntity(), model, LocalPlayer()},
				mask = MASK_VISIBLE
			})
			if tr.Hit then
				--local dlight = DynamicLight( self:EntIndex() )
				--if ( dlight ) then
				--	local frac = (1 - tr.Fraction)
				--	if (1 - tr.Fraction) > 0.96 then
				--		frac = 0
				--	end
				--	self.DynmanicFlashlightLerpFrac = LerpFT(0.05,self.DynmanicFlashlightLerpFrac or frac, frac)
				--	dlight.pos = tr.HitPos + tr.HitNormal * 30
				--	dlight.r = 255
				--	dlight.g = 255
				--	dlight.b = 255
				--	dlight.brightness = 1 * self.DynmanicFlashlightLerpFrac
				--	dlight.decay = 200
				--	dlight.size = 556 * self.DynmanicFlashlightLerpFrac
				--	dlight.dietime = CurTime() + 0.1
				--end
			end
			if self.flashlight and self.flashlight:IsValid() then
				self.flashlight:SetTexture((attachmentData.mat or mat3):GetTexture("$basetexture"))
				self.flashlight:SetFarZ(attachmentData.farZ or 1500)
				self.flashlight:SetHorizontalFOV(attachmentData.size or 50)
				self.flashlight:SetVerticalFOV(attachmentData.size or 50)
				self.flashlight:SetConstantAttenuation(attachmentData.brightness2 or 1)
				self.flashlight:SetLinearAttenuation(attachmentData.brightness or 50)
				self.flashlight:SetPos(pos + ang:Forward() * 10)
				self.flashlight:SetAngles(ang)
				if (self.flashlightupdate or 0) < CurTime() then 
					self.flashlightupdate = CurTime() + 0.01
					self.flashlight:Update()
				end
				local view = render.GetViewSetup(true)
				local deg = ang:Forward():Dot(view.angles:Forward())
				
				local chekvisible = util.TraceLine({
					start = pos + ang:Forward() * 10,
					endpos = view.origin,
					filter = {self, self:GetOwner(), self:GetWeaponEntity(), model, LocalPlayer()},
					mask = MASK_VISIBLE
				})
				if deg < 0 and not chekvisible.Hit then
					render.SetMaterial(mat2)
					render.DrawSprite(pos + ang:Forward() * 0.5, 200 * math.min(deg, 0), 20 * math.min(deg, 0), color_white)
					render.DrawSprite(pos + ang:Forward() * 0.5, 50 * math.min(deg, 0), 150 * math.min(deg, 0), color_white)
				end
			end
		else
			removeFlashlights(self)
		end

		if self.lasertoggle == 1 or self.lasertoggle == 3 then
			local tr = util.TraceLine({
				start = pos,
				endpos = pos + ang:Forward() * 10000,
				filter = {self, self:GetOwner(), self:GetWeaponEntity(), model, LocalPlayer()},
				mask = MASK_SHOT
			})

			render.SetMaterial(mat)
			render.DrawBeam(pos, tr.HitPos, 5, 0, 800, ColorAlpha(attachmentData.color,20))
			--local view = render.GetViewSetup(true)
			--[[local chekvisible = util.TraceLine({
				start = tr.HitPos,
				endpos = view.origin,
				filter = {self, self:GetOwner(), self:GetWeaponEntity(), model, LocalPlayer()},
				mask = MASK_VISIBLE
			})--]]
			--if not tr.Hit then
				local distance = pos:Distance(tr.HitPos)
				distance = math.max(distance/300,0.2)
				render.SetStencilWriteMask( 0xFF )
				render.SetStencilTestMask( 0xFF )
				render.SetStencilReferenceValue( 0 )
				render.SetStencilCompareFunction( STENCIL_ALWAYS )
				render.SetStencilPassOperation( STENCIL_KEEP )
				render.SetStencilFailOperation( STENCIL_KEEP )
				render.SetStencilZFailOperation( STENCIL_KEEP )
				render.ClearStencil()
				
				-- Enable stencils
				render.SetStencilEnable( true )
				-- Set everything up everything draws to the stencil buffer instead of the screen
				render.SetStencilReferenceValue( 1 )
				render.SetStencilCompareFunction( STENCIL_NOTEQUAL )
				render.SetStencilPassOperation( STENCIL_REPLACE )
				render.SetStencilFailOperation( STENCIL_KEEP )
				render.SetStencilZFailOperation( STENCIL_KEEP )

				render.SetColorMaterial()
				render.DrawSphere(tr.HitPos,math.min(5 * (attachmentData.laserSize or 1) * distance,20),20,20,colorTransparent)

				render.SetStencilCompareFunction( STENCIL_EQUAL )

				--render.ClearBuffersObeyStencil(128,128,128,128,false)
				
				render.SetMaterial(mat2)
				local bLPly = self:GetOwner() == LocalPlayer()
				if bLPly then
					distance = distance * 1.5
				end
				local div = distance/(bLPly and 6 or 2.5) * (attachmentData.laserSize ~= nil and (attachmentData.laserSize / 10) or 1)
				local colore = Color(attachmentData.color.r/(div),attachmentData.color.g/(div),attachmentData.color.b/(div))		
				local fSize = math.min(5 * (attachmentData.laserSize or 1) * distance,bLPly and 120 or 30)
				render.DrawSprite(tr.HitPos, fSize, fSize, colore)

				--render.DrawQuadEasy( tr.HitPos, tr.HitNormal, math.min(5 * distance,20), math.min(5 * distance,20), colore, 0 )

				render.SetStencilEnable( false )

				local view = render.GetViewSetup(true)
				local deg = ang:Forward():Dot(view.angles:Forward())
				deg = math.ease.InBack(-deg-0.355)*40
				deg = -deg
				local distance = math.min(pos:Distance(view.origin)/200,3)
				local chekvisible = util.TraceLine({
					start = pos + ang:Forward() * 10,
					endpos = view.origin,
					filter = {self, self:GetOwner(), self:GetWeaponEntity(), model, LocalPlayer()},
					mask = MASK_VISIBLE
				})
				if deg < 0 and not chekvisible.Hit then
					render.SetMaterial(mat2)
					render.DrawSprite(pos + ang:Forward() * 3, 125 * math.min(deg, 0)*math.max(distance,1), 55 * math.min(deg, 0)*math.max(distance,1), attachmentData.color)
					render.DrawSprite(pos + ang:Forward() * 3, 55 * math.min(deg, 0)*math.max(distance,1), 125 * math.min(deg, 0)*math.max(distance,1), attachmentData.color)
				end
			--end
		end
	end
end

function SWEP:AttachAnim()
	self:SetNWFloat("addAttachment",CurTime())
end

function SWEP:SyncAtts()
	--net.Start("sync_atts")
	--net.WriteEntity(self)
	--net.SendToServer()
end-- ХD

if CLIENT then
	concommand.Add("ZB_AttachAdd", function(ply, cmd, args)
		local att = args[1]
		net.Start("ZB_AttachAdd")
		net.WriteString(att)
		net.SendToServer()
	end)

	concommand.Add("ZB_AttachRemove", function(ply, cmd, args)
		local att = args[1]
		net.Start("ZB_AttachRemove")
		net.WriteString(att)
		net.SendToServer()
	end)

	concommand.Add("ZB_AttachDrop", function(ply, cmd, args)
		local att = args[1]
		net.Start("ZB_AttachDrop")
		net.WriteString(att)
		net.SendToServer()
	end)

	local CreateMenu
	local menuPanel
	local function dropAttachment(att)
		RunConsoleCommand("ZB_AttachDrop", att)
	end

	local function removeAttachment(att)
		RunConsoleCommand("ZB_AttachRemove", att)
		/*timer.Simple(0.6,function()
			if IsValid(menuPanel) then
				CreateMenu()
			end
		end)*/
	end

	local function addAttachment(att)
		RunConsoleCommand("ZB_AttachAdd", att)
		/*timer.Simple(0.6,function()
			if IsValid(menuPanel) then
				CreateMenu()
			end
		end)*/
	end

	surface.CreateFont("AttachFONT", {
		font = "Bahnschrift",
		size = ScreenScale(5),
		extended = true,
		weight = 500,
		antialias = true
	})

	local plyAttachments = {}
	local weaponAttachments = {}
	local drop = false
	local gray = Color(200, 200, 200)
	local red = Color(75,25,25)
	local redselected = Color(150,0,0)
	local blue = Color(200, 200, 255)
	local black = Color(24,24,24)
	local whitey = Color(255, 255, 255)
	local chosen2
	local doubleclick

	local blurMat = Material("pp/blurscreen")
    local Dynamic = 0
	
	local function refreshtbl()
		local tblcpy = {}

		local inv = lply:GetNetVar("Inventory")
		if inv == nil then return end

		local tbl = inv["Attachments"]
		local wep = lply:GetActiveWeapon()
		local achtbl = {}
		if IsValid(wep) and ishgweapon(wep) then
			achtbl = lply:GetActiveWeapon():GetNetVar("attachments")
		end
		
		for i, att in pairs(tbl) do
			if !att then continue end
			table.insert(tblcpy, {att, false})
		end

		if achtbl then
			for i, att in pairs(achtbl) do
				if !att or !next(att) then continue end
				table.insert(tblcpy, {att[1], true})
			end
		end

		return tblcpy
	end

	hg.GetAttachmentsInv = refreshtbl

	hook.Add("OnNetVarSet", "attachmentPanelRefresh", function(index, key, var)
		if key == "Inventory" or key == "attachments" and Entity(index) == lply:GetActiveWeapon() then
			if IsValid(hg.attachmentsMenuPanel) and hg.attachmentsMenuPanel.RefreshTbl then
				hg.attachmentsMenuPanel:RefreshTbl()
			end
		end
	end)

	local mat = Material("homigrad/vgui/gradient_left.png")
	local clr_blackalpha = Color(0, 0, 0, 100)

	-- Fractured equipment menu: black glass, serif type, hairlines
	local function EqFonts()
		local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
		local function mk(name, size, weight, italic)
			surface.CreateFont(name, { font = face, size = math.max(11, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
		end
		mk("FracEq_Title", 44, 500)
		mk("FracEq_Sub", 20, 400, true)
		mk("FracEq_Head", 15, 600)
		mk("FracEq_Item", 23, 400)
		mk("FracEq_Small", 14, 600)
		mk("FracEq_Slot", 13, 700)
	end
	EqFonts()
	hook.Add("OnScreenSizeChanged", "FracEq_Fonts", EqFonts)
	local function U(n) return math.floor(n * ScrH() / 1080) end
	local function EOut(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end

	-- appearance-menu style helpers (sheen, light pool, slot layout)
	local gradDown = hg.GradMat("gui/gradient_down")
	local function Sheen(w, h, a)
		surface.SetMaterial(gradDown)
		surface.SetDrawColor(255, 255, 255, a)
		surface.DrawTexturedRect(0, 0, w, h * 0.6)
		draw.NoTexture()
	end
	local ellipseCache = {}
	local function Ellipse(cx, cy, rx, ry)
		local key = math.floor(rx) .. "_" .. math.floor(ry)
		local base = ellipseCache[key]
		if not base then
			base = {}
			for i = 0, 31 do
				local a = i / 32 * math.pi * 2
				base[#base + 1] = { math.cos(a) * rx, math.sin(a) * ry }
			end
			ellipseCache[key] = base
		end
		local poly = {}
		for i = 1, #base do poly[i] = { x = cx + base[i][1], y = cy + base[i][2] } end
		draw.NoTexture()
		surface.DrawPoly(poly)
	end

	local SLOT_ORDER = { "sight", "mount", "barrel", "grip", "underbarrel", "magwell" }
	local SLOT_NAME = { sight = "SIGHT", mount = "MOUNT", barrel = "MUZZLE", grip = "GRIP", underbarrel = "UNDERBARREL", magwell = "MAGAZINE" }
	-- where each slot sits along the gun (t: 0 back .. 1 front) and up/down (-1..1)
	local SLOT_ANCHOR = { sight = { 0.45, 1 }, mount = { 0.68, 0.85 }, barrel = { 1, 0.3 }, grip = { 0.52, -0.95 }, underbarrel = { 0.74, -0.6 }, magwell = { 0.4, -0.85 } }
	-- box positions on the stage (fractions), for a gun whose muzzle points right
	local SLOT_BOX = { sight = { 0.28, 0.13 }, mount = { 0.62, 0.13 }, barrel = { 0.84, 0.44 }, grip = { 0.40, 0.84 }, underbarrel = { 0.70, 0.78 }, magwell = { 0.12, 0.72 } }

	-- placement of an attachment name, the same lookup the server uses
	local function PlacementOf(att)
		local placement
		for _, tbl in pairs(hg.attachments or {}) do
			placement = tbl[att] and tbl[att][1] or placement
		end
		return placement
	end

	CreateMenu = function()
		if IsValid(hg.attachmentsMenuPanel) then
			hg.attachmentsMenuPanel:Remove()
			hg.attachmentsMenuPanel = nil
		end

		-- stage (weapon + slot boxes) on the left, the list on the right
		local LIST_W = U(470)
		local W, H = U(1180), U(660)
		local frame = vgui.Create("EditablePanel")
		hg.attachmentsMenuPanel = frame
		frame:SetSize(W, H)
		frame:Center()
		frame:MakePopup()
		frame:SetKeyboardInputEnabled(false)
		frame.born = RealTime()
		local pad = U(28)

		local wep = IsValid(lply) and lply:GetActiveWeapon()
		local wepName = IsValid(wep) and ((isstring(wep.PrintName) and wep.PrintName ~= "" and wep.PrintName ~= "Scripted Weapon") and wep.PrintName or string.NiceName((wep:GetClass():gsub("^weapon_", "")))) or "No weapon"
		if isstring(wepName) and string.sub(wepName, 1, 1) == "#" then wepName = language.GetPhrase(string.sub(wepName, 2)) end

		frame.Paint = function(self, w, h)
			local k = EOut((RealTime() - self.born) / 0.25)
			self:SetAlpha(255 * k)
			-- blur what's behind, then dark glass
			local x, y = self:LocalToScreen(0, 0)
			surface.SetMaterial(blurMat)
			surface.SetDrawColor(255, 255, 255, 255)
			for i = 1, 3 do
				blurMat:SetFloat("$blur", i * 2)
				blurMat:Recompute()
				render.UpdateScreenEffectTexture()
				surface.DrawTexturedRect(-x, -y, ScrW(), ScrH())
			end
			surface.SetDrawColor(8, 8, 9, 225)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(255, 255, 255, 30)
			surface.DrawOutlinedRect(0, 0, w, h, 1)
			-- corner ticks
			local tk = U(14)
			surface.SetDrawColor(255, 255, 255, 140)
			surface.DrawRect(0, 0, tk, 1) surface.DrawRect(0, 0, 1, tk)
			surface.DrawRect(w - tk, h - 1, tk, 1) surface.DrawRect(w - 1, h - tk, 1, tk)
			-- header
			draw.SimpleText("EQUIPMENT", "FracEq_Title", pad, pad, Color(240, 240, 240), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(string.upper(tostring(wepName)), "FracEq_Sub", pad + 2, pad + U(50), Color(150, 150, 150), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			surface.SetDrawColor(255, 255, 255, 40)
			surface.DrawRect(pad, pad + U(84), w - pad * 2, 1)
			-- divider between stage and list
			local lx = w - pad - LIST_W - U(16)
			surface.SetDrawColor(255, 255, 255, 18)
			surface.DrawRect(lx, pad + U(96), 1, h - pad * 2 - U(96) - U(34))
			-- footer
			surface.SetDrawColor(255, 255, 255, 40)
			surface.DrawRect(pad, h - pad - U(26), w - pad * 2, 1)
			draw.SimpleText("CLICK  FIT        RIGHT CLICK  TAKE OFF        CLICK A SLOT  FILTER", "FracEq_Small", pad, h - pad, Color(130, 130, 130), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		end

		local close = vgui.Create("DButton", frame)
		close:SetText("")
		close:SetSize(U(30), U(30))
		close:SetPos(W - pad - U(30) + U(6), pad - U(4))
		close.Paint = function(self, w, h)
			local c = self:IsHovered() and 255 or 140
			surface.SetDrawColor(c, c, c, 255)
			local m = U(9)
			for o = 0, 1 do
				surface.DrawLine(m + o, m, w - m + o, h - m)
				surface.DrawLine(w - m + o, m, m + o, h - m)
			end
		end
		close.DoClick = function()
			surface.PlaySound("buttons/lightswitch2.wav")
			frame:Remove()
		end

		-------------------------------------------------------------------
		-- stage: the weapon turning slowly, a box per slot with a line to
		-- roughly where that part sits on the gun. Clicking a box filters
		-- the list on the right to that slot.
		-------------------------------------------------------------------
		frame.filter = nil
		local stageX, stageY = pad, pad + U(96)
		local stageW = W - pad * 2 - LIST_W - U(32)
		local stageH = H - pad * 2 - U(96) - U(34)
		local stage = vgui.Create("DPanel", frame)
		stage:SetPos(stageX, stageY)
		stage:SetSize(stageW, stageH)
		stage.Paint = function(self, w, h)
			-- soft pool of light under the weapon
			local cx, cy = w / 2, h * 0.66
			for i = 4, 1, -1 do
				surface.SetDrawColor(255, 255, 255, 3 + (4 - i) * 2)
				Ellipse(cx, cy, w * 0.13 * i, h * 0.025 * i)
			end
		end

		local anchors = {} -- slot -> {x, y} in stage coords, filled while the model draws
		local frontRight = true
		local mdl = vgui.Create("DModelPanel", stage)
		mdl:Dock(FILL)
		mdl:SetMouseInputEnabled(false)
		mdl:SetFOV(28)
		mdl:SetAmbientLight(Color(55, 55, 55))
		mdl:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
		mdl:SetDirectionalLight(BOX_FRONT, Color(150, 150, 150))
		mdl:SetDirectionalLight(BOX_RIGHT, Color(80, 80, 80))
		local geo -- model geometry, worked out once the model is set
		local worldModel = IsValid(wep) and isstring(wep.WorldModel) and wep.WorldModel ~= "" and wep.WorldModel or nil
		if worldModel then
			mdl:SetModel(worldModel)
			local ent = mdl:GetEntity()
			if IsValid(ent) then
				local mins, maxs = ent:GetRenderBounds()
				local size = maxs - mins
				local center = (mins + maxs) * 0.5
				-- the long horizontal axis is the barrel; the muzzle attachment
				-- (if the model has one) says which end is the front
				local L = size.x >= size.y and Vector(1, 0, 0) or Vector(0, 1, 0)
				local half = (size.x >= size.y and size.x or size.y) * 0.5
				local front = 1
				local mz = ent:LookupAttachment("muzzle")
				if mz and mz > 0 then
					local a = ent:GetAttachment(mz)
					if a then
						local lp = ent:WorldToLocal(a.Pos)
						if (lp - center):Dot(L) < 0 then front = -1 end
					end
				end
				geo = { center = center, L = L * front, half = half, halfZ = size.z * 0.5, len = size:Length() }
				local perp = L:Cross(Vector(0, 0, 1))
				mdl:SetLookAt(vector_origin)
				mdl:SetCamPos(perp * geo.len * 1.9 + Vector(0, 0, geo.len * 0.18))
			end
		end

		function mdl:LayoutEntity(ent)
			if not geo then return end
			-- gentle sway instead of a full spin, so the side stays readable
			local ang = Angle(0, math.sin(RealTime() * 0.45) * 16, 0)
			ent:SetAngles(ang)
			local c = Vector(geo.center)
			c:Rotate(ang)
			ent:SetPos(-c)
		end

		function mdl:PostDrawModel(ent)
			if not geo then return end
			-- project the slot points; calibrate against the look-at point so
			-- this works whether ToScreen is viewport- or screen-relative
			local w, h = self:GetSize()
			local c = vector_origin:ToScreen()
			for slot, an in pairs(SLOT_ANCHOR) do
				local lp = geo.center + geo.L * ((an[1] - 0.5) * 2 * geo.half) + Vector(0, 0, an[2] * geo.halfZ)
				local p = ent:LocalToWorld(lp):ToScreen()
				local a = anchors[slot] or {}
				a.x = math.Clamp(p.x - c.x + w / 2, 0, w)
				a.y = math.Clamp(p.y - c.y + h / 2, 0, h)
				anchors[slot] = a
			end
			if anchors.barrel then frontRight = anchors.barrel.x >= w / 2 end
		end

		-- which slots this weapon has, and what's on them
		local function SlotState()
			local fitted = IsValid(wep) and wep:GetNetVar("attachments") or {}
			local av = IsValid(wep) and wep.availableAttachments or {}
			local pockets = {}
			for _, v in ipairs(refreshtbl() or {}) do
				if not v[2] then
					local plc = PlacementOf(v[1])
					if plc then pockets[plc] = (pockets[plc] or 0) + 1 end
				end
			end
			local out = {}
			for _, slot in ipairs(SLOT_ORDER) do
				local f = fitted[slot]
				local fittedName = istable(f) and isstring(f[1]) and f[1] ~= "empty" and f[1] or nil
				local supported = false
				if istable(av[slot]) then
					for k, v in pairs(av[slot]) do
						if k ~= "empty" and k ~= "noblock" and istable(v) then supported = true break end
					end
				end
				if fittedName or supported or pockets[slot] then
					out[#out + 1] = { slot = slot, fitted = fittedName, pockets = pockets[slot] or 0 }
				end
			end
			return out
		end

		mdl.PaintOver = function(self, w, h)
			if not geo then
				draw.SimpleText(IsValid(wep) and "" or "Nothing in your hands.", "FracEq_Sub", w / 2, h / 2, Color(110, 110, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
				return
			end
			-- lines from each box to its point on the gun
			for _, box in ipairs(stage.boxes or {}) do
				local an = anchors[box.slot]
				if IsValid(box) and an and box:IsVisible() then
					local bx, by = box:GetPos()
					local bw, bh = box:GetSize()
					local sx = (an.x < bx) and bx or (an.x > bx + bw and bx + bw or an.x)
					local sy = (an.y < by) and by or (an.y > by + bh and by + bh or by + bh / 2)
					local hot = box.hov or 0
					local sel = frame.filter == box.slot
					local al = 50 + 120 * math.max(hot, sel and 1 or 0)
					surface.SetDrawColor(235, 235, 235, al)
					surface.DrawLine(sx, sy, an.x, an.y)
					surface.DrawRect(sx - 1, sy - 1, 3, 3)
					local r = U(4) + math.sin(RealTime() * 2.4 + box.phase) * U(1.2)
					surface.DrawOutlinedRect(an.x - r, an.y - r, r * 2, r * 2, 1)
				end
			end
		end

		local function BuildBoxes()
			for _, b in ipairs(stage.boxes or {}) do if IsValid(b) then b:Remove() end end
			stage.boxes = {}
			if not geo then return end
			for i, st in ipairs(SlotState()) do
				local box = vgui.Create("DButton", stage)
				box:SetText("")
				box:SetSize(U(176), U(54))
				box.slot, box.st, box.hov, box.phase = st.slot, st, 0, i * 1.3
				box.born = RealTime() + i * 0.05
				box.Think = function(self)
					local f = SLOT_BOX[self.slot]
					local fx = frontRight and f[1] or (1 - f[1])
					local w, h = self:GetSize()
					self:SetPos(math.Clamp(stageW * fx - w / 2, 0, stageW - w), math.Clamp(stageH * f[2] - h / 2, 0, stageH - h))
				end
				box.Paint = function(self, w, h)
					local a = EOut((RealTime() - self.born) / 0.3)
					self.hov = Lerp(FrameTime() * 12, self.hov, self:IsHovered() and 1 or 0)
					local sel = frame.filter == self.slot
					local open = math.max(self.hov, sel and 1 or 0)
					surface.SetDrawColor(8, 8, 9, 215 * a)
					surface.DrawRect(0, 0, w, h)
					Sheen(w, h, (6 + 8 * open) * a)
					surface.SetDrawColor(255, 255, 255, (18 + 22 * open) * a)
					surface.DrawOutlinedRect(0, 0, w, h, 1)
					-- side accent grows when hovered / selected
					local ah = Lerp(open, h * 0.42, h)
					surface.SetDrawColor(235, 235, 235, 200 * a)
					surface.DrawRect(0, (h - ah) / 2, 2, ah)
					local s = self.st
					draw.SimpleText(SLOT_NAME[s.slot] or string.upper(s.slot), "FracEq_Slot", U(12), U(9), Color(120, 120, 120, 255 * a))
					if s.pockets > 0 then
						draw.SimpleText(s.pockets .. " IN POCKETS", "FracEq_Slot", w - U(10), U(9), Color(150, 150, 150, 255 * a), TEXT_ALIGN_RIGHT)
					end
					local name = s.fitted and (hg.attachmentslaunguage[s.fitted] or s.fitted) or "empty"
					draw.SimpleText(name, "FracEq_Item", U(12), h - U(8), s.fitted and Color(240, 240, 240, 255 * a) or Color(95, 95, 95, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
				end
				box.DoClick = function(self)
					surface.PlaySound("buttons/lightswitch2.wav")
					frame.filter = (frame.filter ~= self.slot) and self.slot or nil
					frame:RefreshTbl()
				end
				stage.boxes[#stage.boxes + 1] = box
			end
		end

		local scroll
		local function Section(text)
			local p = vgui.Create("DPanel")
			p:SetTall(U(34))
			p:Dock(TOP)
			p.Paint = function(self, w, h)
				draw.SimpleText(text, "FracEq_Head", 0, h - U(8), Color(120, 120, 120), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
				surface.SetDrawColor(255, 255, 255, 18)
				surface.DrawRect(0, h - 1, w, 1)
			end
			scroll:AddItem(p)
		end

		local function Row(v, idx)
			local on = v[2]
			local name = hg.attachmentslaunguage[v[1]]
			local row = vgui.Create("DButton")
			row:SetText("")
			row:SetTall(U(58))
			row:Dock(TOP)
			row.born = RealTime() + idx * 0.03
			row.hov = 0
			row.Paint = function(self, w, h)
				local a = EOut((RealTime() - self.born) / 0.25)
				self.hov = Lerp(FrameTime() * 14, self.hov, self:IsHovered() and 1 or 0)
				local hv = self.hov
				if hv > 0.01 then
					surface.SetDrawColor(255, 255, 255, 14 * hv)
					surface.DrawRect(0, 0, w, h)
				end
				if on then
					surface.SetDrawColor(240, 240, 240, 220 * a)
					surface.DrawRect(0, U(10), 2, h - U(20))
				end
				local tx = U(14) + U(42) + U(14)
				draw.SimpleText(name, "FracEq_Item", tx + hv * U(4), h / 2 - U(2), Color(on and 245 or 200, on and 245 or 200, on and 245 or 200, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
				draw.SimpleText(on and "FITTED" or "IN YOUR POCKETS", "FracEq_Small", tx + hv * U(4), h / 2 + U(3), Color(110, 110, 110, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
				surface.SetDrawColor(255, 255, 255, 12)
				surface.DrawRect(0, h - 1, w, 1)
			end

			local img = vgui.Create("DImage", row)
			img:SetSize(U(42), U(42))
			img:SetPos(U(14), U(8))
			img:SetMouseInputEnabled(false)
			if hg.attachmentsIcons[v[1]] then img:SetImage(hg.attachmentsIcons[v[1]]) end

			local dropB = vgui.Create("DButton", row)
			dropB:SetText("")
			dropB:Dock(RIGHT)
			dropB:SetWide(U(78))
			dropB:DockMargin(0, U(14), U(6), U(14))
			dropB.Paint = function(self, w, h)
				local hv = self:IsHovered()
				surface.SetDrawColor(255, 255, 255, hv and 200 or 45)
				surface.DrawOutlinedRect(0, 0, w, h, 1)
				if hv then surface.SetDrawColor(255, 255, 255, 230) surface.DrawRect(0, 0, w, h) end
				draw.SimpleText("DROP", "FracEq_Small", w / 2, h / 2, hv and Color(10, 10, 10) or Color(170, 170, 170), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			dropB.DoClick = function()
				surface.PlaySound("buttons/lightswitch2.wav")
				dropAttachment(v[1])
			end

			row.DoClick = function()
				if on then return end
				surface.PlaySound("buttons/lightswitch2.wav")
				addAttachment(v[1])
			end
			row.DoRightClick = function()
				if not on then return end
				surface.PlaySound("buttons/lightswitch2.wav")
				removeAttachment(v[1])
			end
			scroll:AddItem(row)
		end

		function frame:RefreshTbl()
			local list = refreshtbl() or {}
			if IsValid(scroll) then scroll:Remove() end
			BuildBoxes()
			scroll = vgui.Create("DScrollPanel", frame)
			scroll:SetPos(W - pad - LIST_W, pad + U(96))
			scroll:SetSize(LIST_W, H - pad * 2 - U(96) - U(34))
			frame.scroll = scroll
			local sbar = scroll:GetVBar()
			sbar:SetHideButtons(true)
			sbar:SetWide(U(4))
			sbar.Paint = function(_, w, h) surface.SetDrawColor(255, 255, 255, 12) surface.DrawRect(0, 0, w, h) end
			sbar.btnGrip.Paint = function(s, w, h) surface.SetDrawColor(255, 255, 255, s:IsHovered() and 160 or 70) surface.DrawRect(0, 0, w, h) end

			local fitted, loose = {}, {}
			local filter = frame.filter
			for _, v in ipairs(list) do
				if hg.attachmentslaunguage[v[1]] and (not filter or PlacementOf(v[1]) == filter) then
					if v[2] then fitted[#fitted + 1] = v else loose[#loose + 1] = v end
				end
			end

			-- filtered to one slot: a header that clears the filter when clicked
			if filter then
				local hdr = vgui.Create("DButton")
				hdr:SetText("")
				hdr:SetTall(U(38))
				hdr:Dock(TOP)
				hdr.Paint = function(self, w, h)
					local hv = self:IsHovered()
					draw.SimpleText("SHOWING  " .. (SLOT_NAME[filter] or string.upper(filter)), "FracEq_Head", 0, h / 2, Color(220, 220, 220), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
					draw.SimpleText("SHOW ALL", "FracEq_Small", w - U(4), h / 2, hv and Color(240, 240, 240) or Color(120, 120, 120), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
					surface.SetDrawColor(255, 255, 255, 30)
					surface.DrawRect(0, h - 1, w, 1)
				end
				hdr.DoClick = function()
					surface.PlaySound("buttons/lightswitch2.wav")
					frame.filter = nil
					frame:RefreshTbl()
				end
				scroll:AddItem(hdr)
			end
			local byName = function(a, b) return hg.attachmentslaunguage[a[1]] < hg.attachmentslaunguage[b[1]] end
			table.sort(fitted, byName)
			table.sort(loose, byName)

			if #fitted == 0 and #loose == 0 then
				local p = vgui.Create("DPanel")
				p:SetTall(U(120))
				p:Dock(TOP)
				p.Paint = function(self, w, h)
					draw.SimpleText(filter and "Nothing for this slot." or "Nothing to fit.", "FracEq_Item", w / 2, h / 2 - U(6), Color(170, 170, 170), TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
					draw.SimpleText("Pick up scopes, grips and the like.", "FracEq_Sub", w / 2, h / 2 + U(4), Color(110, 110, 110), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
				end
				scroll:AddItem(p)
				return
			end
			local n = 0
			if #fitted > 0 then
				Section("ON THE WEAPON")
				for _, v in ipairs(fitted) do n = n + 1 Row(v, n) end
			end
			if #loose > 0 then
				Section("IN YOUR POCKETS")
				for _, v in ipairs(loose) do n = n + 1 Row(v, n) end
			end
		end

		frame:RefreshTbl()
	end
	concommand.Add("hg_get_attachments", function(ply, cmd, args)
		CreateMenu()
	end)
end