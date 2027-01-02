function hg.GetCurrentArmor(ply)
	return ply:GetNetVar("Armor",{})
end

if CLIENT then
	local whitelist = {
		weapon_physgun = true,
		gmod_tool = true,
		gmod_camera = true,
		weapon_crowbar = true,
		weapon_pistol = true,
		weapon_crossbow = true
	}
	
	local models_female = {
		["models/player/group01/female_01.mdl"] = true,
		["models/player/group01/female_02.mdl"] = true,
		["models/player/group01/female_03.mdl"] = true,
		["models/player/group01/female_04.mdl"] = true,
		["models/player/group01/female_05.mdl"] = true,
		["models/player/group01/female_06.mdl"] = true,
		["models/player/group03/female_01.mdl"] = true,
		["models/player/group03/female_02.mdl"] = true,
		["models/player/group03/female_03.mdl"] = true,
		["models/player/group03/female_04.mdl"] = true,
		["models/player/group03/female_05.mdl"] = true,
		["models/player/group03/police_fem.mdl"] = true
	}
	
	local PixVis
	hook.Add("Initialize", "SetupPixVis", function() PixVis = util.GetPixelVisibleHandle() end)
	local islply
	
	local blmodels = {
		["models/monolithservers/kerry/swat_male_02.mdl"] = true,
		["models/monolithservers/kerry/swat_male_04.mdl"] = true,
		["models/monolithservers/kerry/swat_male_07.mdl"] = true,
		["models/monolithservers/kerry/swat_male_08.mdl"] = true,
		["models/monolithservers/kerry/swat_male_09.mdl"] = true,
		["models/dejtriyev/smo/ukr_soldier.mdl"] = true,
		["models/dejtriyev/smo/zuperzoldat.mdl"] = true,
		["models/pms/quantum_break/characters/operators/monarchoperator01playermodel.mdl"] = true,
	}

	local blVestmodels = {
		["models/player/group03m/male_01.mdl"] = true,
    	["models/player/group03m/male_02.mdl"] = true,
    	["models/player/group03m/male_03.mdl"] = true,
    	["models/player/group03m/male_04.mdl"] = true,
    	["models/player/group03m/male_05.mdl"] = true,
    	["models/player/group03m/male_06.mdl"] = true,
    	["models/player/group03m/male_07.mdl"] = true,
    	["models/player/group03m/male_08.mdl"] = true,
    	["models/player/group03m/male_09.mdl"] = true,
    	["models/player/group03m/female_01.mdl"] = true,
    	["models/player/group03m/female_02.mdl"] = true,
    	["models/player/group03m/female_03.mdl"] = true,
    	["models/player/group03m/female_04.mdl"] = true,
    	["models/player/group03m/female_05.mdl"] = true,
    	["models/player/group03m/female_06.mdl"] = true,
		["models/player/group03/male_01.mdl"] = true,
    	["models/player/group03/male_02.mdl"] = true,
    	["models/player/group03/male_03.mdl"] = true,
    	["models/player/group03/male_04.mdl"] = true,
    	["models/player/group03/male_05.mdl"] = true,
    	["models/player/group03/male_06.mdl"] = true,
    	["models/player/group03/male_07.mdl"] = true,
    	["models/player/group03/male_08.mdl"] = true,
    	["models/player/group03/male_09.mdl"] = true,
    	["models/player/group03/female_01.mdl"] = true,
    	["models/player/group03/female_02.mdl"] = true,
    	["models/player/group03/female_03.mdl"] = true,
    	["models/player/group03/female_04.mdl"] = true,
    	["models/player/group03/female_05.mdl"] = true,
    	["models/player/group03/female_06.mdl"] = true,

        ["models/1000shells/hl2rp/rebels/rebels_standart/van.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/ted.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/joe.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/eric.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/art.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/sandro.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/mike.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/vance.mdl"] = true,
        ["models/1000shells/hl2rp/rebels/rebels_standart/erdim.mdl"] = true,

		["models/romka/player/combine_super_soldier.mdl"] = true,
		["models/romka/player/combine_soldier.mdl"] = true
	}

	-- model path -> the model name used as a flex name (cached: splitting the
	-- path twice for every armor on every render pass made garbage)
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

	function RenderArmors(ply, armors, ent)

		if not IsValid(ply) or not armors then return end
	
		--if armors and #armors < 1 then return end
		
		local lp = LocalPlayer()
		local spec = lp:Alive() and lp or lp:GetNWEntity("spect", lp)
		islply = ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == spec and GetViewEntity() == spec
	
		if islply then
			local wep = ply:IsPlayer() and ply:GetActiveWeapon()
			if IsValid(wep) and whitelist[wep:GetClass()] then
				if not ent.modelArmor then return end
				for k,v in ipairs(ent.modelArmor) do
					if IsValid(v) then
						v:Remove()
						v = nil
					end
				end
				return
			end
		end
		
	
		-- (out of the picture it is only not drawn, not thrown away and made anew)
		if ent.shouldTransmit and ent.NotSeen then return end
		if not ent.shouldTransmit then
			if not ent.modelArmor then return end
			for k,v in ipairs(ent.modelArmor) do
				if IsValid(v) then
					v:Remove()
					v = nil
				end
			end
			return
		end
		
		DrawArmors(ply,armors,ent)

	end	

	function DrawArmors(ply, armors, ent)
		if not IsValid(ply) or not armors then return end
		local plyModel = ply:GetModel()
		if blmodels[plyModel] then return end
		local lp = LocalPlayer()
		local alive = lp:Alive()
		local lply = alive and lp or lp:GetNWEntity("spect")
		islply = not hg.OtherEye and ((ply:IsRagdoll() and hg.RagdollOwner(ply)) or ply) == lply and (alive and (GetViewEntity() == lply) or (viewmode == 1 and (hg.spectOutside or 0) < FrameNumber() - 2))
		local currentEnt = hg.GetCurrentCharacter(ply)
		
		for placement, armor in pairs(armors) do
			if placement == "torso" and blVestmodels[plyModel] then continue end
			local armorData = hg.armor[placement][armor]

			if armorData["model"] == "" then continue end

			-- A helmet/face mask must not render on a beheaded body.
			if placement == "head" or placement == "face"
				or armorData["bone"] == "ValveBiped.Bip01_Head1" then
				if hg.HeadGone(ent, ply) then continue end
			end

			ply.modelArmor = ply.modelArmor or {}
			local fem = ThatPlyIsFemale(ent)

			if not IsValid(ply.modelArmor[armor]) then
				ply.modelArmor[armor] = ClientsideModel(armorData["model"])
				local model = ply.modelArmor[armor]
				model:SetNoDraw(true)
				model:SetModelScale( (fem and armorData.femscale) or armorData.scale or 1 )
				local fallback_mat = istable(armorData.material) and armorData.material[1] or armorData.material
				local matName = ply:GetNWString("ArmorMaterials" .. armor, fallback_mat)
				if model.materialset != matName then
					model.materialset = matName
					model:SetSubMaterial(0, matName)
				end
				-- once for every model, and again when its material changes
				if hg.FixArmorSkin and model.skinFixed ~= (model.materialset or "") then
					model.skinFixed = model.materialset or ""
					hg.FixArmorSkin(model, armorData.model)
				end

				if ent:GetNWInt("ArmorSkins" .. armor, 0) and not model.skinset then
					model.skinset = true
					model:SetSkin(ply:GetNWInt("ArmorSkins" .. armor, 0))
				end
				if not armorData.nobonemerge then
					model:AddEffects(EF_BONEMERGE)
				end
				
				ply:CallOnRemove("removearmors"..placement,function()
					if ply.modelArmor and IsValid(model) then
						model:Remove()
						model = nil
					end
				end)
				ent:CallOnRemove("removearmors"..placement,function()
					if ent.modelArmor and IsValid(model) then
						model:Remove()
						model = nil
					end
				end)
			end
			
			local ent = currentEnt
	
			if not IsValid(ent) then return end
	
			local model = ply.modelArmor[armor]
			
			if not IsValid(model) then return end
			
			if ent.NotSeen or not ent.shouldTransmit then
				return
			end

			local mdl = FlexName(ent:GetModel())
			if mdl then
				local flexId = model.hgFlexId
				if model.hgFlexFor ~= mdl then
					flexId = model:GetFlexIDByName(mdl)
					model.hgFlexFor, model.hgFlexId = mdl, flexId
				end
				if flexId then model:SetFlexWeight(flexId, 1) end
			end
			
			local bone = ent:LookupBone(armorData["bone"])
			local matrix = bone and ent:GetBoneMatrix(bone)
			if not matrix then
				return
			end
			
			local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()
			bonePos:Add(boneAng:Forward() * (fem and armorData.femPos[1] or 0) + boneAng:Up() * (fem and armorData.femPos[2] or 0) + boneAng:Right() * (fem and armorData.femPos[3] or 0))
			local pos, ang = LocalToWorld(armorData[3], armorData[4], bonePos, boneAng)
			model:SetRenderOrigin(pos)
			model:SetRenderAngles(ang)

			model:SetParent(ent, bone)
			
			--model:SetupBones()
			
			if not (islply and armorData.norender) then
				model:DrawModel()
			end
		end
	end
	
	hook.Add("OnNetVarSet","ArmorVarSet",function(index, key, var)
		if key == "Armor" then
			timer.Simple(.1,function()
				local ent = Entity(index)

				local armors = ent.armors or {}

				for k,v in pairs(ent.modelArmor or {}) do
					if IsValid(ent.modelArmor[k]) then
						ent.modelArmor[k]:Remove()
					end
					ent.modelArmor[k] = nil
				end

				ent.armors = var
			end)
		end
	end)
	
	local mat = Material("sprites/mat_jack_hmcd_helmover")
	loopingsound = nil

	local blurMat2, Dynamic2 = Material("pp/blurscreen"), 0

	local function BlurScreen(density,alpha)
		local layers, density, alpha = 1, density or .4, alpha or 255
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.SetMaterial(blurMat2)
		local FrameRate, Num, Dark = 1 / FrameTime(), 3, 150

		for i = 1, Num do
			blurMat2:SetFloat("$blur", (i / layers) * density * Dynamic2)
			blurMat2:Recompute()
			render.UpdateScreenEffectTexture()
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		end

		Dynamic2 = math.Clamp(Dynamic2 + (1 / FrameRate) * 7, 0, 1)
	end

	local BlurAfterNVG = 5
	local CustomSndPlayed = false
	local NVGEnabled = false
	local cd = 0

	hook.Add( "Think", "NVGEnabling", function( )
		--print(lply:GetNWBool("NVG_Enabled", false))
		if lply:GetNWBool("NVG_Enabled", false) != NVGEnabled then
			--if cd > CurTime() then return end
			--cd = CurTime() + 1
			local armors = LocalPlayer().armors
			if armors and armors["face"] and hg.armor.face[armors["face"]].NVGRender then
				BlurAfterNVG = 5
				NVGEnabled = lply:GetNWBool("NVG_Enabled", false)
			end
		end
	end )

	local white = Material("color/white")
	local brainhemorrhage = Material( "overlays/brainhemorrhageoverlay.png" )

	local hg_gopro = ConVarExists("hg_gopro") and GetConVar("hg_gopro") or CreateClientConVar("hg_gopro", "0", true, false, "Toggle GoPro-like first-person camera view", 0, 1)
	hook.Add("Post Pre Post Processing", "renderHelmetThingy", function()
		cam.IgnoreZ(true)
		//cam.Start2D()
		local armors = lply.armors

		if lply.soundhuy and not (armors["face"] and hg.armor.face[armors["face"]].loopsound) then
			lply:StopSound(lply.soundhuy)
			lply.soundhuy = nil
		end

		if GetViewEntity() != lply then
			return
		end
	
		lply.NVGEnabled = NVGEnabled

		if armors and armors["face"] then

			if hg.armor.face[armors["face"]].NVGRender and NVGEnabled then
				hg.armor.face[armors["face"]].NVGRender()

				if BlurAfterNVG > 0.01 then
					BlurScreen(BlurAfterNVG,BlurAfterNVG*125)
					local color = color_black
					color.a = BlurAfterNVG*75
					draw.RoundedBox(0,-1,-1,ScrW()+2, ScrH()+2,color)
					BlurAfterNVG = Lerp(0.5*FrameTime(),BlurAfterNVG,0)
				end
			end
			if hg.armor.face[armors["face"]].CustomSnd and not CustomSndPlayed and NVGEnabled then
				surface.PlaySound("snds_jack_gmod/equip2.wav")
				timer.Simple(0.6,function()
					surface.PlaySound(hg.armor.face[armors["face"]].CustomSnd)
					ViewPunch2(Angle(1,1,-2))
				end)
				CustomSndPlayed = true
			end

			if hg.armor.face[armors["face"]].viewmaterial and !(hg.LensOn and hg.LensOn()) then
				local custommat = hg.armor.face[armors["face"]].viewmaterial

				surface.SetDrawColor(255,255,255,255)
				surface.SetMaterial(custommat or mat)
				surface.DrawTexturedRect(-1, -1, ScrW()+1, ScrH()+1)
				
				if lply:GetNetVar("zableval_masku", false) and lply.organism and not lply.organism.otrub then
					draw.NoTexture()
					surface.SetDrawColor(100,0,0,240)
					surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
					surface.SetDrawColor(255,255,255,255)
					surface.SetMaterial(brainhemorrhage)
					surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
				end
			end

			if hg.armor.face[armors["face"]].loopsound and (lply.organism and lply.organism.pulse <= 85) then
				if not lply.soundhuy then
					//lply.soundhuy = lply.organism and lply.organism.pulse > 80 and "scp cb/breath1gas.wav" or hg.armor.face[armors["face"]].loopsound
					lply.soundhuy = hg.armor.face[armors["face"]].loopsound
					lply:StartLoopingSound(lply.soundhuy)
				end
			end
		end
		
		//local shouldplaysnd = lply.organism and lply.organism.pulse > 80 and "scp cb/breath1gas.wav" or hg.armor.face[armors["face"]].loopsound
		if lply.soundhuy and ((not (armors["face"] and hg.armor.face[armors["face"]].loopsound)) or (lply.organism and lply.organism.pulse > 85)) then// or shouldplaysnd != lply.soundhuy) then
			lply:StopSound(lply.soundhuy)
			lply.soundhuy = nil
		end

		if armors and armors["head"] then
			local custommat = hg.armor.head[armors["head"]].viewmaterial
			
			if custommat != false then
				surface.SetDrawColor(255,255,255,255)
				surface.SetMaterial(custommat or mat)
				surface.DrawTexturedRect(-1, -1, ScrW()+1, ScrH()+1)
			end
			
			local customviewfunc = armors["head"] and hg.armor.head[armors["head"]].customviewrender
			if customviewfunc then
				customviewfunc(lply)
			end
		end

		if IsValid(lply.EZNVGlamp) and armors and ((not armors["face"]) or (armors["face"] and !NVGEnabled)) then
			CustomSndPlayed = false
			lply.EZNVGlamp:Remove()
			surface.PlaySound("snds_jack_gmod/equip1.wav")
			BlurAfterNVG = 5
			NVGEnabled = false
			ViewPunch2(Angle(-2,-1,2))
			hook.Add("RenderScreenspaceEffects","renderblur",function()
				BlurScreen(BlurAfterNVG,BlurAfterNVG*55)
				local color = color_black
				color.a = BlurAfterNVG*55
				draw.RoundedBox(0,-1,-1,ScrW()+2, ScrH()+2,color)
				BlurAfterNVG = Lerp(0.5*FrameTime(),BlurAfterNVG,0)
				if BlurAfterNVG <= 0.01 or IsValid(lply.EZNVGlamp) then
					hook.Remove("RenderScreenspaceEffects","renderblur")
					BlurAfterNVG = 5
				end
			end)
		end
		cam.IgnoreZ(false)
		//cam.End2D()
	end)

	hook.Add("Player_Death", "stopgasmasksound", function(ply)
		if ply == lply and lply.soundhuy then
			lply:StopSound(lply.soundhuy)
			lply.soundhuy = nil
		end
	end)
	
	local function equipmentMenu()
		RunConsoleCommand("hg_get_equipment")

		return 0
	end
	
	hook.Add("radialOptions", "equipment", function()
		local armors = LocalPlayer().armors or {}
		local inventory = LocalPlayer():GetNetVar("Inventory",{})
		inventory["Weapons"] = inventory["Weapons"] or {}
		local organism = LocalPlayer().organism or {}
	
		local tbl = table.Copy(armors)
		if inventory["Weapons"]["hg_flashlight"] then
			tbl["hg_flashlight"] = inventory["Weapons"]["hg_flashlight"]
		end

		if inventory["Weapons"]["hg_sling"] then
			tbl["hg_sling"] = inventory["Weapons"]["hg_sling"]
		end

		for _, item in ipairs({"hg_melee_belt", "hg_meleeholster"}) do
			if inventory["Weapons"][item] then tbl[item] = true end
		end

		if inventory["Weapons"]["hg_brassknuckles"] then
			tbl["hg_brassknuckles"] = inventory["Weapons"]["hg_brassknuckles"]
		end
	
		if not organism.otrub and table.Count(tbl) > 0 then
			hg.radialOptions = hg.radialOptions or {}
			local newEntry = {equipmentMenu, "Drop Equipment"}
			hg.radialOptions[#hg.radialOptions + 1] = newEntry
		end
	end)
	
	
	concommand.Add("hg_add_equipment", function(ply, cmd, args)
		local att = args[1]
		net.Start("hg_add_equipment")
		net.WriteString(att)
		net.SendToServer()
	end)
	
	concommand.Add("hg_drop_equipment", function(ply, cmd, args)
		local att = args[1]
		net.Start("hg_drop_equipment")
		net.WriteString(att)
		net.SendToServer()
	end)

	local CreateMenu
	local function dropArmor(arm)
		RunConsoleCommand("hg_drop_equipment", arm)
	end

	local plyEquipment = plyEquipment or {}
	local armors = plyEquipment or {}
	local drop = true
	local gray = Color(200, 200, 200)
	local blue = Color(200, 200, 255)
	local red = Color(75,25,25)
	local redselected = Color(150,0,0)
	local whitey = Color(255, 255, 255)
	local menuPanel
	local chosen2

	local blurMat = Material("pp/blurscreen")
    local Dynamic = 0
	BlurBackground = BlurBackground or hg.DrawBlur

	local function refreshtbl()
		local tblcpy = {}

		local tbl = lply:GetNetVar("Armor", {})
		local inventory = lply:GetNetVar("Inventory", {})

		inventory["Weapons"] = inventory["Weapons"] or {}

		for i, att in pairs(tbl) do
			if !att then continue end
			table.insert(tblcpy, att)
		end

		if inventory["Weapons"]["hg_flashlight"] then
			tblcpy["hg_flashlight"] = inventory["Weapons"]["hg_flashlight"]
		end

		if inventory["Weapons"]["hg_sling"] then
			tblcpy["hg_sling"] = inventory["Weapons"]["hg_sling"]
		end

		for _, item in ipairs({"hg_melee_belt", "hg_meleeholster"}) do
			if inventory["Weapons"][item] then tblcpy[item] = true end
		end

		if inventory["Weapons"]["hg_brassknuckles"] then
			tblcpy["hg_brassknuckles"] = inventory["Weapons"]["hg_brassknuckles"]
		end

		return tblcpy
	end

	hook.Add("OnNetVarSet", "equipmentPanelRefresh", function(index, key, var)
		if IsValid(hg.armorMenuPanel) and (key == "Armor" or key == "Inventory") then
			if hg.armorMenuPanel.RefreshTbl and Entity(index) == lply then
				hg.armorMenuPanel:RefreshTbl()
			end
		end
	end)

	-- what you are wearing, on a sheet of paper: point at something, click to drop it
	local SLOTS = { torso = "Body", head = "Head", face = "Face", ears = "Ears", back = "Back", legs = "Legs" }
	local WORN = { hg_brassknuckles = "Hands", hg_melee_belt = "Waist", hg_meleeholster = "Waist" }
	local EQ_VIS = 6

	CreateMenu = function()
		if IsValid(hg.armorMenuPanel) then
			hg.armorMenuPanel:Remove()
			hg.armorMenuPanel = nil
		end
		local K = hg.Kit
		local U = K.U

		local frame = vgui.Create("EditablePanel")
		hg.armorMenuPanel = frame
		frame:SetSize(ScrW(), ScrH())
		frame:MakePopup()
		frame:SetKeyboardInputEnabled(false)
		frame.born, frame.scroll = RealTime(), 0

		function frame:RefreshTbl()
			local where = {}
			for placement, name in pairs(lply:GetNetVar("Armor", {})) do
				if name then where[name] = SLOTS[placement] or string.NiceName(placement) end
			end
			local list = {}
			for k, v in pairs(refreshtbl()) do
				if not hg.armorNames[v] and isnumber(k) then continue end
				local key = tostring(k)
				-- a belt, a sling, knuckles... are entities with a name and a picture of their own
				local item = not isnumber(k) and scripted_ents.Get(key) or nil
				local prefix = string.find(key, "_", 1, true)
				if prefix then key = string.sub(key, prefix + 1) end
				list[#list + 1] = {
					-- (the whole name: without its hg_ the server does not know what to drop)
					drop = isnumber(k) and v or tostring(k),
					name = hg.armorNames[v] or item and item.PrintName or string.NiceName(key),
					where = where[v] or WORN[k] or "Carried",
					icon = hg.armorIcons[v] and Material(hg.armorIcons[v], "smooth mips") or item and item.IconOverride and Material(item.IconOverride, "smooth mips") or nil,
				}
			end
			table.SortByMember(list, "name", true)
			self.list = list
			self.scroll = math.Clamp(self.scroll, 0, math.max(0, #list - EQ_VIS))
		end
		frame:RefreshTbl()

		function frame:Sheet()
			local w = U(640)
			local rows = math.Clamp(#self.list, 1, EQ_VIS)
			local h = U(150) + rows * U(84) + U(66)
			return math.floor((self:GetWide() - w) / 2), math.floor((self:GetTall() - h) / 2), w, h, rows
		end
		function frame:Close()
			if not self.closing then self.closing = RealTime() end
			self:SetMouseInputEnabled(false)
		end
		function frame:Think()
			if self.closing then
				if RealTime() - self.closing > 0.2 then self:Remove() end
			elseif not lply:Alive() or gui.IsGameUIVisible() or (lply.organism and lply.organism.otrub) then
				self:Close()
			end
		end
		function frame:OnMouseWheeled(d)
			self.scroll = math.Clamp(self.scroll - d, 0, math.max(0, #self.list - EQ_VIS))
		end
		function frame:OnMousePressed(code)
			if code == MOUSE_RIGHT then self:Close() return end
			if code ~= MOUSE_LEFT then return end
			if self.over then
				surface.PlaySound("shitty/tap_release.wav")
				dropArmor(self.over.drop)
				return
			end
			local x, y, w, h = self:Sheet()
			local mx, my = self:CursorPos()
			if mx < x or mx > x + w or my < y or my > y + h then self:Close() end
		end

		function frame:Paint(sw, sh)
			local e = K.Out((RealTime() - self.born) / 0.3)
			if self.closing then e = e * (1 - K.Out((RealTime() - self.closing) / 0.2)) end
			surface.SetDrawColor(0, 0, 0, 150 * e)
			surface.DrawRect(0, 0, sw, sh)
			local x, y, w, h, rows = self:Sheet()
			y = y + math.floor((1 - e) * U(40))
			K.Glow(sw / 2, y + h / 2, w * 0.8, h * 0.8, 255, 236, 200, 26 * e)
			K.Paper(x, y, w, h, 220, 213, 197, 255 * e, 9, 2.4)
			local a = 255 * e
			local soft = Color(98, 89, 79, a)
			draw.SimpleText(K.Say("equipment", "Equipment", 0.1, 0.5), "FracK_Title", x + U(36), y + U(24), Color(26, 23, 21, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText("What you have on you", "FracK_Text", x + U(38), y + U(106), soft, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

			local mx, my = self:CursorPos()
			local was = self.over
			self.over = nil
			local ry, rh = y + U(144), U(76)
			if #self.list == 0 then
				draw.SimpleText("Nothing you could take off.", "FracK_Text", x + w / 2, ry + rh / 2, soft, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
			for i = 1, rows do
				local r = self.list[i + self.scroll]
				if not r then break end
				local rx, rw = x + U(26), w - U(52)
				local hov = not self.closing and mx >= rx and mx <= rx + rw and my >= ry and my <= ry + rh
				if hov then self.over = r end
				r.k = K.To(r.k or 0, hov and 1 or 0, 14)
				local ra = a * K.Out((RealTime() - self.born - 0.08 - i * 0.04) / 0.3)
				K.Stroke(rx + U(88), ry, rw - U(170), rh, K.Out(r.k), 30, 27, 25, ra)
				local v = Lerp(r.k, 26, 238)
				if r.icon and not r.icon:IsError() then
					-- the pictures are pale: a smudge under them
					K.Glow(rx + U(48), ry + rh / 2, U(58), U(42), 24, 21, 19, 170 * ra / 255)
					surface.SetMaterial(r.icon)
					surface.SetDrawColor(255, 255, 255, ra)
					surface.DrawTexturedRect(rx + U(16), ry + U(6), U(64), U(64))
				end
				draw.SimpleText(K.Fit(r.name, "FracK_Num", rw - U(280)), "FracK_Num", rx + U(104) + U(8) * r.k, ry + rh / 2, Color(v, v * 0.98, v * 0.94, ra), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
				draw.SimpleText(r.k > 0.5 and "Drop it" or r.where, "FracK_Text", rx + rw - U(24), ry + rh / 2, Color(Lerp(r.k, 98, 150), Lerp(r.k, 89, 28), Lerp(r.k, 79, 24), ra), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
				ry = ry + U(84)
			end
			if self.over and self.over ~= was then surface.PlaySound("ui/buttonrollover.wav") end
			self:SetCursor(self.over and "hand" or "arrow")
			local foot = "Click to drop, right click to close"
			if #self.list > EQ_VIS then foot = (self.scroll + 1) .. " to " .. math.min(self.scroll + EQ_VIS, #self.list) .. " of " .. #self.list .. ".  " .. foot end
			draw.SimpleText(foot, "FracK_Small", x + U(38), y + h - U(26), soft, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
		end
	end
	concommand.Add("hg_get_equipment", function(ply, cmd, args)
		if ply == LocalPlayer() then
			CreateMenu()
		end
	end)

	hook.Add("radialOptions", "9NVG", function()
		local ply = LocalPlayer()
		local organism = ply.organism or {}
		local armors = ply.armors
		if !armors or !armors["face"] or !hg.armor.face[armors["face"]].NVGRender then return end
		if ply:Alive() and not organism.otrub then
			local tbl = {function(mouseClick)
				RunConsoleCommand("hg_enable_nvg")
			end, ply:GetNWBool("NVG_Enabled", false) and "Disable NVG" or "Enable NVG"}
			hg.radialOptions[#hg.radialOptions + 1] = tbl
		end
	end)
end

if SERVER then
	concommand.Add("hg_enable_nvg", function( ply, cmd, args )
		if ply.NVG_CD and ply.NVG_CD > CurTime() then return end
		local armors = ply.armors
		if !armors or !armors["face"] or !hg.armor.face[armors["face"]].NVGRender then return end

		ply.NVG_CD = CurTime() + 1
		hg.RunZManipAnim( ply, "visordown", ply:GetNWBool("NVG_Enabled", false), ply:GetNWBool("NVG_Enabled", false) and 1 or 1.5 )
		timer.Simple(0.5,function()
			if not IsValid(ply) then return end
			ply:SetNWBool("NVG_Enabled", !ply:GetNWBool("NVG_Enabled", false))
		end)
	end)

	hook.Add("PlayerDeath","NVG_DisableAfterDeath",function(ply)
		if ply:GetNWBool("NVG_Enabled", false) then
			ply:SetNWBool("NVG_Enabled", false)
		end
	end)
end