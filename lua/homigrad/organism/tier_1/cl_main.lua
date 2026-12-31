hg.bonetohitgroup = {
	["ValveBiped.Bip01_Head1"] = HITGROUP_HEAD,
	["ValveBiped.Bip01_L_UpperArm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Forearm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Hand"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_R_UpperArm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Forearm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Hand"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_Pelvis"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine2"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine1"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_Spine4"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_L_Thigh"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Calf"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Foot"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_R_Thigh"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Calf"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Foot"] = HITGROUP_RIGHTLEG
}

hg.amputeetable = {
    ["ValveBiped.Bip01_L_UpperArm"] = "larm",
	["ValveBiped.Bip01_L_Forearm"] = "larm",
	["ValveBiped.Bip01_L_Hand"] = "larm",
    ["ValveBiped.Bip01_R_UpperArm"] = "rarm",
	["ValveBiped.Bip01_R_Forearm"] = "rarm",
	["ValveBiped.Bip01_R_Hand"] = "rarm",
    ["ValveBiped.Bip01_L_Thigh"] = "lleg",
	["ValveBiped.Bip01_L_Calf"] = "lleg",
	["ValveBiped.Bip01_L_Foot"] = "lleg",
    ["ValveBiped.Bip01_R_Thigh"] = "rleg",
	["ValveBiped.Bip01_R_Calf"] = "rleg",
	["ValveBiped.Bip01_R_Foot"] = "rleg"
}

--[[hg.amputeetable = {
	[HITGROUP_LEFTLEG] = "lleg",
	[HITGROUP_RIGHTLEG] = "rleg",
	[HITGROUP_LEFTARM] = "larm",
	[HITGROUP_RIGHTARM] = "rarm",
	//[HITGROUP_HEAD] = 0.5
}--]]

hook.Add("ScalePlayerDamage", "remove-effects", function(ent, hitgroup, dmgInfo)
	if dmgInfo:IsDamageType(DMG_BUCKSHOT + DMG_BULLET + DMG_SLASH) then
		return true
	end
end)

local min = math.min
local pain_mat = Material("sprites/mat_jack_hmcd_narrow")

local tab = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

local tabblood = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0,
}

local k1, k2, k3

local upDir = Vector(0, 0, 1)
local fwdDir = Vector(0, 2.5, 0)
local rightDir = Vector(2.5, 0, 0)

local function FadeAtlasChat(alpha, time)
	if not hg.FadeAtlasChat then return end
	hg.FadeAtlasChat(alpha, time)
end

local function plyCommand(ply,cmd)
	local time = CurTime()
	ply.cmdtimer = ply.cmdtimer or time

	if cmd == "soundfade 100 99999" then
		if IsValid(hg.chat) then
			hg.chat:SetRealAlpha(0)
		end

		FadeAtlasChat(0, 0)

		timer.Create("otrubhuy", 1, 1, function()
			if lply.organism and not lply.organism.otrub then lply:ConCommand("soundfade 0 1") end
			if IsValid(hg.chat) then hg.chat:AnimateRealAlpha(255) end
			FadeAtlasChat(255, 1.5)
		end)
	end

	if ply.cmdtimer < time then
		ply.cmdtimer = time + 0.1

		ply:ConCommand(cmd)
	end
end

local clr_black1 = Color( 0, 0, 0, 255)
local clr_black2 = Color( 0, 0, 0, 255)

local mat1 = hg.GradMat("vgui/gradient-u")
local mat2 = hg.GradMat("vgui/gradient-d")

local ang1 = Angle()
local ang2 = Angle()

hook.Add("HUDShouldDraw", "hg.HUDShouldDraw", function(id)
	if (fakeTimer and fakeTimer - 2 > CurTime()) then
		-- (a mode with a death screen of its own draws it on the HUD)
		local round = CurrentRound and CurrentRound()
		if round and round.NoDeathScreen then return end
		return false
	end
end)

hook.Add("HG_OnOtrub", "adsadsadhuy!!", function(ply)	
	if ply == LocalPlayer() then
		lply:SetDSP(17)
		plyCommand(lply,"soundfade 100 99999")
	end
end)

hook.Add("Player_Death", "adsadsadhuy!!", function(ply)	
	if ply == LocalPlayer() then
		lply:SetDSP(17)
		plyCommand(lply,"soundfade 100 99999")
	end
end)

local alivestart = CurTime()
hg.screens = hg.screens or {}
local screens = hg.screens
local screened = 0
local curscreen = 1
local switch = false
local file_Delete = file.Delete
hg.alivecntr = hg.alivecntr or 0

local function remove_imgs()
	if file.Exists("dreams", "DATA") then
		local files, _ = file.Find("dreams/*", "DATA")

		for i, file in pairs(files) do
			file_Delete("dreams/"..file)
		end
	end
end

local disorientationLerp = 0

hook.Add("Player Spawn", "screenshot_game", function(ply)
	if OverrideSpawn then return end

	if ply == lply then
		disorientationLerp = 0

		alivestart = CurTime()
		lply.tried_fixing_limb = nil

		hg.alivecntr = hg.alivecntr + 1

		for i, screen in ipairs(hg.screens) do
			hg.screens[i] = nil
		end

		remove_imgs()
	end
end)

hook.Add("InitPostEntity", "removeshits", function()
	remove_imgs()
end)

hook.Add("Player Disconnected", "removeshits", function()
	remove_imgs()
end)

hook.Add("radialOptions", "DislocatedJoint", function()
    if !lply:Alive() or !lply.organism or lply.organism.otrub then return end
	if (lply.tried_fixing_limb or 0) > CurTime() then return end
	local org = lply.organism
	if org.pain > 60 then return end
    
    if org.llegdislocation or org.rlegdislocation then
        local tbl = {
            function()
				lply.tried_fixing_limb = CurTime() + 0.5
				if hg.StartDislocationMinigame then
					hg.StartDislocationMinigame(1)
				else
					RunConsoleCommand("hg_fixdislocation", 1, 0)
				end
            end,
            "Fix dislocation (leg)"
        }
        hg.radialOptions[#hg.radialOptions + 1] = tbl
	else
		local ent = hg.eyeTrace(lply).Entity

		if ent.organism and (ent.organism.llegdislocation or ent.organism.rlegdislocation) then
			local tbl = {
				function()
					lply.tried_fixing_limb = CurTime() + 0.5
					if hg.StartDislocationMinigame then
						hg.StartDislocationMinigame(1, ent:IsPlayer() and ent or (ent.organism and ent.organism.owner))
					else
						RunConsoleCommand("hg_fixdislocation", 1, 1)
					end
				end,
				"Fix "..ent:GetPlayerName().."'s dislocation (leg)"
			}
			hg.radialOptions[#hg.radialOptions + 1] = tbl
		end
    end
end)

hook.Add("radialOptions", "DislocatedJoint2", function()
    if !lply:Alive() or !lply.organism or lply.organism.otrub then return end
	if (lply.tried_fixing_limb or 0) > CurTime() then return end
	local org = lply.organism
	if org.pain > 60 then return end
	
    if org.larmdislocation or org.rarmdislocation then
        local tbl = {
            function()
				lply.tried_fixing_limb = CurTime() + 0.5
				if hg.StartDislocationMinigame then
					hg.StartDislocationMinigame(2)
				else
					RunConsoleCommand("hg_fixdislocation", 2, 0)
				end
            end,
            "Fix dislocation (arm)"
        }
        hg.radialOptions[#hg.radialOptions + 1] = tbl
	else
		local ent = hg.eyeTrace(lply).Entity

		if ent.organism and (ent.organism.larmdislocation or ent.organism.rarmdislocation) then
			local tbl = {
				function()
					lply.tried_fixing_limb = CurTime() + 0.5
					if hg.StartDislocationMinigame then
						hg.StartDislocationMinigame(2, ent:IsPlayer() and ent or (ent.organism and ent.organism.owner))
					else
						RunConsoleCommand("hg_fixdislocation", 2, 1)
					end
				end,
				"Fix "..ent:GetPlayerName().."'s dislocation (arm)"
			}
			hg.radialOptions[#hg.radialOptions + 1] = tbl
		end
    end
end)

hook.Add("radialOptions", "DislocatedJaw", function()
    if !lply:Alive() or !lply.organism or lply.organism.otrub then return end
	if (lply.tried_fixing_limb or 0) > CurTime() then return end
	local org = lply.organism
	if org.pain > 60 then return end
	
    if org.jawdislocation then
        local tbl = {
            function()
				lply.tried_fixing_limb = CurTime() + 0.5
				if hg.StartDislocationMinigame then
					hg.StartDislocationMinigame(3)
				else
					RunConsoleCommand("hg_fixdislocation", 3, 0)
				end
            end,
            "Fix dislocation (jaw)"
        }
        hg.radialOptions[#hg.radialOptions + 1] = tbl
	else
		local ent = hg.eyeTrace(lply).Entity

		if ent.organism and ent.organism.jawdislocation then
			local tbl = {
				function()
					lply.tried_fixing_limb = CurTime() + 0.5
					if hg.StartDislocationMinigame then
						hg.StartDislocationMinigame(3, ent:IsPlayer() and ent or (ent.organism and ent.organism.owner))
					else
						RunConsoleCommand("hg_fixdislocation", 3, 1)
					end
				end,
				"Fix "..ent:GetPlayerName().."'s dislocation (jaw)"
			}
			hg.radialOptions[#hg.radialOptions + 1] = tbl
		end
    end
end)

hook.Add("PostRender", "screenshot_think", function()
	local org = lply.organism
	
	if not org or not org.brain or org.otrub or !lply:Alive() then return end
	
	local part = CurTime() - alivestart
	//print(part)
	if part % 60 > 59 and (screened != math.Round(part / 60, 0)) then
		screened = math.Round(part / 60, 0)
		//gui.HideGameUI()

		if gui.IsGameUIVisible() or gui.IsConsoleVisible() or IsValid(vgui.GetHoveredPanel()) then return end

		local data = render.Capture( {
			format = "jpeg",
			x = 0,
			y = 0,
			w = ScrW(),
			h = ScrH(),
			quality = 1,
			//alpha = false
		} )

		if not data then return end

		local name = "dreams/dream"..hg.alivecntr.."_"..(#screens + 1)..".jpeg"
		
		if not file.Exists("dreams", "DATA") then file.CreateDir("dreams") end
		file.Write(name, data)
		
		timer.Simple(1, function()
			screens[#screens + 1] = Material("data/"..name)
		end)
	end
end)

local braindeathstart = CurTime() + 20
local lerpedpart = 0
local lerpedbrain = 0

hook.Add("Post Post Pre Post Processing", "ShowScreens", function()
	local org = lply.organism
	
	if !lply:Alive() then return end
	if not org or not org.brain then return end

	local part = CurTime() - braindeathstart

	local show_multiki = org.brain > 0.1 and org.otrub

	if show_multiki then
		lerpedbrain = LerpFT(0.05, lerpedbrain, org.brain)
		local time = 40 - (lerpedbrain - 0.1) * 20
		if part % time > time / 3 and curscreen <= #screens and screens[curscreen] and !screens[curscreen]:IsError() then
			switch = true
			local part2 = math.ease.InOutSine(math.sin(((part % time) - time / 3) / (time / 3 * 2) * math.pi))
			lerpedpart = LerpFT(0.1, lerpedpart, part2)
			
			surface.SetDrawColor(255, 255, 255, math.Clamp(lerpedpart * 50, 0, 255))
			surface.SetMaterial(screens[curscreen])
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
			
			DrawToyTown(4, ScrH())
		else
			if switch then
				curscreen = curscreen == #screens and 1 or curscreen + 1
				switch = false
			end
		end
	else
		braindeathstart = CurTime()
	end
end)

local blindoverlay = Material("zcity/neurotrauma/blindoverlay.png")

local hg_potatopc
local old = false
local tinnitusSoundFactor
local hg_gopro = ConVarExists("hg_gopro") and GetConVar("hg_gopro") or CreateClientConVar("hg_gopro", "0", true, false, "Toggle GoPro-like first-person camera view", 0, 1)
hook.Add("Post Post Pre Post Processing", "organism-effects", function()
	local spect = IsValid(lply:GetNWEntity("spect")) and lply:GetNWEntity("spect")
	local organism = lply:Alive() and lply.organism or (viewmode == 1 and IsValid(spect) and spect.organism) or {}
	local new_organism = lply:Alive() and lply.new_organism or (viewmode == 1 and IsValid(spect) and spect.new_organism) or {}

	//hg.DrawAffliction(0, 0, 100, 100, 1, "pale")

	if organism.owner == LocalPlayer() then
		if new_organism.otrub and !old then
			hook.Run("HG_OnOtrub", new_organism.owner)
		end
		
		old = new_organism.otrub
	end

	--LerpVariables(FrameTime(),organism,new_organism)

	if not organism then return end
	local alive = lply:Alive() or (spect and spect:Alive())

	local health = (lply:Alive() and lply:Health()) or 100

	if not alive or follow then end

	local org = organism
	
	if not org.brain then return end
	
	local adrenaline = org.adrenaline or 0
	local pulse = org.pulse or 70
	local pain = org.pain or 0
	local hurt = org.hurt or 0
	local blood = org.blood or 5000
	local bleed = org.bleed or 0
	local o2 = org.o2 and org.o2[1] or 30
	local brain = org.brain or 0
	local otrub = lply:Alive() and org.otrub or false
	local analgesia = organism.analgesia or 0
	-- a seizure warps the view like a heavy dose does
	local analgesiaVisual = new_organism.seizureActive and math.max(analgesia * 3, 3) or analgesia
	-- Fentanyl loses awareness progressively: muffle the world once the dose
	-- is high enough (the visual stages live in cl_opioid.lua).
	local fentanylFog = 0
	if org.opioidType == "fentanyl" then
		fentanylFog = math.Clamp((analgesia - 1.2) / 2 + (org.opioidOverdose or 0) * 0.5, 0, 1)
	end
	local health = health
	local disorientation = org.disorientation or 0
	local immobilization = org.immobilization or 0
	local incapacitated = org.incapacitated or false
	local critical = org.critical or false
	tinnitusSoundFactor = Lerp(FrameTime()*2.5,tinnitusSoundFactor or 0, math.min(math.max( lply.tinnitus and (lply.tinnitus - CurTime()) or 0, 0)*7.5,120))
	local tinnitusSoundFactor2 = tinnitusSoundFactor + (hook.Run("ModifyTinnitusFactor", tinnitusSoundFactor) or 0)

	--print(lply.tinnitus)
	local adrenK = math.min(math.max(1 + adrenaline, 1), 1.2)

	if org.otrub then
		//DrawMotionBlur(0.1, 1., 0.1)
		//lply:ScreenFade( SCREENFADE.IN, clr_black2, 2, 0.5 )
	end
	
	--maybe 56, 30?
	local normaldsp = hg_gopro:GetBool() and 55 or 0
	lply:SetDSP(normaldsp)

	if not lply:Alive() and hg.FracShatterActive and hg.FracShatterActive() then
		-- the death sequence (cl_death_shatter.lua) has its own sounds: keep
		-- the leftover tinnitus / knockout fade from muting them
		plyCommand(lply, "soundfade 0 0")
	elseif otrub or ((fakeTimer and fakeTimer - 2 > CurTime()) and GetConVar("hg_deathfadeout"):GetBool()) then
		--if otrub or (fakeTimer and fakeTimer - 2 > CurTime()) then
		clr_black1.a = math.Clamp(pain / 50 * 255, 250, 255)
		//lply:ScreenFade( SCREENFADE.IN, clr_black2, 2, 0.5 )
		--lply:ScreenFade( SCREENFADE.IN, Color(0,0,0,255), 2, 0.5 )
		
		if isnumber(zb.ROUND_STATE) and (zb.ROUND_STATE ~= 1) then
			lply:SetDSP(normaldsp)
			plyCommand(lply,"soundfade "..tinnitusSoundFactor2.." 25")
		elseif lply:Alive() then
			lply:SetDSP(17)
			plyCommand(lply,"soundfade 100 25")
		end
	else
		plyCommand(lply,"soundfade "..tinnitusSoundFactor2.." 25")

		if ((disorientation and disorientation > 3) or (brain and brain > 0.2) or lply.PlayerClassName == "headcrabzombie" or lply:GetNetVar("headcrab") or fentanylFog > 0.35) and lply:Alive() then
			lply:SetDSP(130)
		else
			lply:SetDSP((lply.suiciding and lply:Alive()) and 130 or normaldsp)
		end
	end

	if not alive then
		return false
	end
	
	k1 = Lerp(FrameTime() * 15, k1 or 0, math.min(math.min(adrenaline / 1, 2),1.5))
	k2 = (30 - (o2 or 30)) / 30 + (1 - (consciousnessLerp or 1)) * 1-- + brain * 2
	k3 = ((5000 / math.max(blood, 1000)) - 1) * 1.5

	DrawSharpen(k1 * 2, k1 * 1)
	local lowpulse = math.max((70 - pulse) / 70, 0) + math.max(3000 * ((math.cos(CurTime()/2) + 1) / 2 * 0.1 + 1) - (blood * adrenK - 300),0) / 400

	if (lply.PlayerClassName == "headcrabzombie" or lply:GetNetVar("headcrab")) and lply:Alive() then
		disorientation = disorientation + 100
	end

	disorientation = disorientation + amtflashed * 5

	local amount = 1 - math.Clamp(lowpulse + disorientation / 4 + k2 * 2,0,1)

	disorientationLerp = LerpFT(disorientation > disorientationLerp and 1 or 0.01, disorientationLerp, math.max(lply.suiciding and 1.5 or 0, disorientation))

	if (disorientationLerp > 1) and lply:Alive() or brain > 0 then
		local add2 = disorientationLerp - 1
		if not brain_motionblur and lply.PlayerClassName ~= "headcrabzombie" then DrawMotionBlur(0.15 - math.Clamp(add2 / 1, 0, 0.1), add2 * 2, 0.001) end
		if disorientationLerp > 2 then
			local add = (disorientationLerp - 2) * 2
			local time = CurTime() * 3
			local mul = math.Clamp(add / 16, 0, 0.2)

			ang1[1] = math.cos(time) + math.sin(time * 0.5) + math.sin((time - 5) * 1.1)
			ang1[2] = math.sin(time) + math.cos(time * 0.5) + math.sin((time + 1) * 1.1)
			ViewPunch(ang1 * mul * 0.125)
			//ViewPunch2(ang1 * mul * 1 * 0.25)

			//local ang = lply:EyeAngles()
			//lply:SetEyeAngles(ang - ang1 * 0.01)

			ang2[3] = math.Rand(-15,15) * mul
			//SetViewPunchAngles(ang2)
			//ViewPunch(ang1 * mul * 1)
		end
	end


	//pain = math.abs(math.cos(CurTime())) * 40
	if (pain > 0) or (hurt > 0) or (immobilization > 0) or (brain > 0) then
		local k = ((hurt + immobilization / 15) / 2)
		--DrawToyTown(1, k * ScrH())
		local newpain = pain - 10
		if newpain > 0 then
			//surface.SetDrawColor(0, 0, 0, (newpain / 20) * 255 - math.ease.InOutCirc(math.abs(math.cos(CurTime()))) * 50)
			//surface.SetMaterial(pain_mat)
			//surface.DrawTexturedRect(-1, -1, ScrW()+1, ScrH()+1)
			local blur = math.max((newpain / 30 + brain * 10),0) / 30
			if blur > 0 then
				DrawMaterialOverlay( "sprites/mat_jack_hmcd_scope_aberration", blur )
			end
		end
	end
	hg_potatopc = hg_potatopc or hg.ConVars.potatopc
	local potato = hg_potatopc:GetBool()
	if (k1 > 0) or (k2 > 0) or (k3 > 0) or brain > 0 then
		if !potato then
			DrawToyTown(2, (k3 * 3 + k2 * 1 + brain * 10) * ScrH() / 2)
		else

		end
	end

	--DrawMaterialOverlay( "homigrad/vgui/bloodblur.png", 0)
	local view = render.GetViewSetup()
	--RenderSuperDoF(view.origin,view.angles,0)
	if analgesiaVisual > 1 then
		DrawMaterialOverlay( "particle/warp4_warp_noz", -(analgesiaVisual - 0.5) * math.sin(CurTime()) * 5 / 150 )
	end

	/*

	local amt = (math.cos(addtime) + math.sin(addtime * 3) + math.sin(addtime * 2)) / 90
	local amt2 = (math.sin(addtime) + math.cos(addtime * 5) + math.sin(addtime * 6)) / 90
	surface.SetDrawColor(255,255,255,math.abs(amt * 255 * 30))
	surface.SetMaterial(blindoverlay)

	local mat = Matrix({
		{1 - amt, amt, 0, -amt2 / 2},
		{amt2, 1 - amt2, 0, -amt / 2},
		{0, 0, 1, 0},
		{0, 0, 0, 1},
	})
	blindoverlay:SetMatrix("$basetexturetransform", mat)
	surface.DrawTexturedRect(0, 0, ScrW(), ScrH())

	*/

	tabblood["$pp_colour_colour"] = Lerp(FrameTime() * 30, tabblood["$pp_colour_colour"], math.max(0, (blood / 5000) * (potato and (blood / 5000) or 1) + (math.max(analgesiaVisual - 1, 0) * math.sin(CurTime()) * 5)))
	//tabblood["$pp_colour_contrast"] = Lerp(FrameTime() * 30, tabblood["$pp_colour_contrast"], health < 80 and math.max(1.5 * ( 1 - math.min(health / 50, 1) ), 1 ) or 1)
	tabblood["$pp_colour_brightness"] = Lerp(FrameTime() * 30, tabblood["$pp_colour_brightness"], (potato and (blood / 5000 - 1) / 2 or 0) )
	tabblood["$pp_colour_addb"] = !org.otrub and ((potato and k2 / 5 or 0)) or 0
	//tabblood["$pp_colour_addg"] = k2 / 15
	//tabblood["$pp_colour_addr"] = k2 / 15
	--tab["$pp_colour_brightness"] = k1 > 1 and -(k1 - 1) / 20 or 0
	--tab["$pp_colour_contrast"] = k1 > 1 and -(k1 - 1) / 10 + 1 or 1
	--DrawBloom( 0.80, 2, 9, 9, 1, 1, 1, 1, 1 )
	//DrawColorModify(tab)
	
	DrawColorModify(tabblood)

	local ent = IsValid(lply.FakeRagdoll) and lply.FakeRagdoll or lply

	if otrub then
		--[[render.PushFilterMag( TEXFILTER.ANISOTROPIC )
		render.PushFilterMin( TEXFILTER.ANISOTROPIC )

		local textOtrub = "You are unconscious. "
		local textOtrub2 =  
			( critical and "You can't be saved." ) or 
			( incapacitated and "You will not get up without someone's help." ) or 
			( 
				"You will probably wake up in "
				..( 	
					( pain < 50 and "about a minute." ) or 
					( pain < 100 and "about two minutes." ) or 
					"a few minutes."
				) 
			)

		local parsed = markup.Parse( 
			"<font=HomigradFontMedium>"..
			( critical and "You're criticaly injured." or textOtrub )..
			"\n<colour=255,"..( critical and 25 or 255 )..","..( critical and 25 or 255 ) ..",255>"..
			( textOtrub2 ).."</colour></font>" 
		)
		--((critical and "You can not be saved.") or 
		--(incapacitated and "You will not get up without someone's help.") or 
		--( "You will probably wake up in " .. (pain < 50 and "about a minute.") ) or 
		--((pain < 100 and "about two minutes.") or "a few minutes.")) -- WTF???
		
		--surface.SetTextColor(255,255,255,255)
		--surface.SetFont("HomigradFontMedium")
		--local txtSizeX, txtSizeY = surface.GetTextSize(textOtrub)
		--surface.SetTextPos(ScrW()/2 - (txtSizeX/2),ScrH()/1.1 - (txtSizeY/2))
		--surface.DrawText(textOtrub)

		parsed:Draw( ScrW()/2, ScrH()/1.1, TEXT_ALIGN_CENTER, nil, nil, TEXT_ALIGN_CENTER )
		
		render.PopFilterMag()
		render.PopFilterMin()--]]
	end
	
	if IsValid(ent) and ent.Blinking and lply:Alive() then
		surface.SetDrawColor(0,0,0,255)
		if amtflashed and amtflashed > 0.1 and amtflashed < 0.8 and ent.Blinking > 0.1 then
			surface.DrawRect(-1, -1,ScrW() + 1,ScrH() + 1)
			//surface.DrawRect(-1,-1,ScrW()+1,ent.Blinking * ScrH())
			//surface.DrawRect(-1,ScrH() + 1,ScrW()+1,-ent.Blinking * ScrH())
		end
	end
end)

hook.Remove("HUDPaint", "hg_deathstate_countdown") -- the "You are incapacitated" text is gone
hook.Add("OnNetVarSet","wounds_netvar",function(index, key, var)
	if key == "wounds" then
		local ent = Entity(index)
		--local ent = hg.RagdollOwner(ent) or ent
		
		if IsValid(ent) then
			if ent.wounds then
				for i = 1, #ent.wounds do
					if !var or !var[i] then continue end
					var[i][5] = ent.wounds[i][5]
				end
			end

			ent.wounds = var
			--PrintTable(ent.wounds)
			local rag = IsValid(ent:GetNWEntity("FakeRagdoll")) and ent:GetNWEntity("FakeRagdoll")-- or IsValid(ent:GetNWEntity("RagdollDeath")) and ent:GetNWEntity("RagdollDeath")
			if IsValid(rag) then
				rag.wounds = rag:GetNetVar("wounds") or var
			end
		end
	end
end)

hook.Add("OnNetVarSet","wounds_netvar2",function(index, key, var)
	if key == "arterialwounds" then
		local ent = Entity(index)
		--local ent = hg.RagdollOwner(ent) or ent
		
		if IsValid(ent) then
			if ent.arterialwounds and var then
				for i = 1, #ent.arterialwounds do
					if not var[i] then continue end
					var[i][5] = ent.arterialwounds[i][5]
				end
			end

			ent.arterialwounds = var
			local rag = IsValid(ent:GetNWEntity("FakeRagdoll")) and ent:GetNWEntity("FakeRagdoll")-- or IsValid(ent:GetNWEntity("RagdollDeath")) and ent:GetNWEntity("RagdollDeath")
			
			if IsValid(rag) then
				rag.arterialwounds = rag:GetNetVar("arterialwounds") or var
			end
		end
	end
end)

hook.Add("Player Spawn", "removewounds", function(ply)
	if OverrideSpawn then return end

	ply.wounds = {}
	ply.arterialwounds = {}
end)

hook.Add("Fake", "huyhuyhuy235", function(ply,ragdoll)
	if not IsValid(ragdoll) then return end

	ragdoll.wounds = ply.wounds
	ragdoll.arterialwounds = ply.arterialwounds
end)

function hg.applyFountain(pos, ang, mul, mul2, forward, ent)
	if bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER then
		if math.random(2) == 1 then return end
		hg.addBloodPart2(pos, ang:Forward() * forward * 0.5 + VectorRand(-25,25) * mul2, nil, nil, nil, nil, true, nil, ent)
		hg.addBloodPart2(pos + VectorRand(-1,1), ang:Forward() * forward * 0.25 + VectorRand(-10,10) * mul2, nil, nil, nil, nil, true, nil, ent)
		//hg.addBloodPart2(pos + VectorRand(-1,1), ang:Forward() * forward * 0.25 + VectorRand(-10,10) * mul2, nil, nil, nil, nil, true, nil, ent)
	else
		hg.addBloodPart(pos, ang:Forward() * forward * 2 * math.abs(math.sin(CurTime() * 3) + math.cos(CurTime() * 5) + math.sin(CurTime() * 2) + 4) * 0.1 + ang:Right() * 15 * (math.sin(CurTime()) * 1) + ang:Right() * math.sin(CurTime() * 2) * 15 + VectorRand(-3, 3),nil,nil,nil,true)
		hg.addBloodPart(pos + VectorRand(-1,1), ang:Forward() * 55 + VectorRand(-25,25) * mul2,nil,nil,nil,nil, nil, ent)
		//hg.addBloodPart(pos + VectorRand(-1,1), ang:Forward() * 55 + VectorRand(-25,25) * mul2,nil,nil,nil,nil, nil, ent)
	end
end

local hg_old_blood = ConVarExists("hg_old_blood") and GetConVar("hg_old_blood") or CreateClientConVar("hg_old_blood", 0, true, false, "new decals, or old", 0, 1)
local vecTorso = Vector(1, 1, 1)
local checkpulsebones = {
	["ValveBiped.Bip01_Head1"] = true,
	["ValveBiped.Bip01_R_Hand"] = true,
	["ValveBiped.Bip01_L_Hand"] = true,
}
local hg_blood_fps = ConVarExists("hg_blood_fps") and GetConVar("hg_blood_fps") or CreateClientConVar("hg_blood_fps", 24, true, nil, "fps to draw blood", 12, 165)

local pitchAddClasses = {
	["furry"] = 20,
	["headcrabzombie"] = -60
}
local muffedClasses = {
	["headcrabzombie"] = true
}

local hg_heartbeat_volume = ConVarExists("hg_heartbeat_volume") and GetConVar("hg_heartbeat_volume") or CreateClientConVar("hg_heartbeat_volume", 1, true, nil, "heartbeat loudness", 0, 4)

hook.Add("Player-Ragdoll think", "organism-think-client-blood", function(ply, ent, time)
	--local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	--print(ply,ent,ply.organism.owner,ply.new_organism.owner)
	local organism = ply.organism
	local new_organism = ply.new_organism
	
	local seen = ent.shouldTransmit-- and not ent.NotSeen
	local wounds = ply.wounds
	local arterialwounds = ply.arterialwounds

	local org = ent.organism

	if !org then return end

	-- The same owner organism is shared by the standing player and the fake
	-- ragdoll. The think hook runs for both characters, and both used to read
	-- the same wound table and emit an arterial stream, which produced two
	-- identical spray columns after a headshot. Only the currently visible
	-- character is allowed to emit blood.
	local currentCharacter = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	if IsValid(currentCharacter) and ent ~= currentCharacter then return end

	-- seenents can contain the same entity more than once (ragdolls are also
	-- walked from other lists). Running the wound loop twice in one frame
	-- doubled every arterial stream. Process each visible character once.
	if time then
		if ent.hgBloodThinkTime == time then return end
		ent.hgBloodThinkTime = time
	end

	if org and org.pulse and org.o2 and org.o2[1] and org.heartbeat then
		local pulse = org.heartbeat or 70
		org.pulsethink = org.pulsethink or 0
		local speed = math.Clamp((org.heartbeat or 70) / 60, 1, 3.3) * 0.5 * (org.o2[1] < 8 and 0 or 1)
		org.pulsethink = org.pulsethink + (org.heartbeat > 1 and 1 or 0) * (org.holdingbreath and 0 or 1) * FrameTime() * 5.6 * (speed) * (org.lungsfunction and 1 or 0) * ((org.alive and !ent.headexploded) and 1 or 0)
		
		local torso = ent:LookupBone("ValveBiped.Bip01_Spine2")
		--local chest = ent:LookupBone("ValveBiped.Bip01_Spine1")
		
		if torso then
			if ent:GetPos():DistToSqr(lply:GetPos()) > 450 * 450 then return end
			local sin = (math.sin(org.pulsethink) + 1) * 0.5
			local amt = 0.05 * sin * math.max(org.pulse / 70, 0.5)
			
			local size = 1 + amt
			vecTorso[1] = size
			vecTorso[2] = size
			vecTorso[3] = size
			
			ent:ManipulateBoneScale(torso, vecTorso)
			//ent:ManipulateBoneAngles(torso, Angle(0, amt, 0))

			vecTorso[1] = 0
			vecTorso[2] = amt * 2
			vecTorso[3] = 0
			
			if sin < 0.1 and org.analgesia <= 1.5 and not org.breathed then
				org.lastbreathed = CurTime()
				org.breathed = true
				local heartbeat = org.heartbeat or 0
				local muffed
				local pitch = math.Clamp(heartbeat / 200 * 100, 100, 100) * math.Clamp((org.stamina and org.stamina[1] and (1 + (1 - org.stamina[1] / org.stamina.max) * 0.2) or 1), 1, 1.2)
				local vol = math.Remap(heartbeat, 70, 300, 0, 0.25) + (org.stamina and org.stamina[1] and 1 - org.stamina[1] / org.stamina.max or 0)

				if ent.armors then
					muffed = ent.armors["face"] == "mask2" or ent.PlayerClassName == "Combine"
				end

				if ply.PlayerClassName and muffedClasses[ply.PlayerClassName] then
					muffed = muffedClasses[ply.PlayerClassName]
				end

				local pitchadd = 0
				if ply.PlayerClassName and pitchAddClasses[ply.PlayerClassName] then
					pitchadd = pitchAddClasses[ply.PlayerClassName]
				end

				if vol > 1.5 and ply == lply then
					local amta = (vol - 1.5)
					local ang1 = Angle(amta * -0.5, 0, 0)
					local ang2 = Angle(amta * 5, 0, 0)

					--[[ViewPunch4(ang1)
					--ViewPunch(ang1)

					timer.Simple(speed, function()
						ViewPunch4(-ang1)
						--ViewPunch(-ang2)
					end)--]]

				end

				ply:EmitSound("snds_jack_hmcd_breathing/" .. (ThatPlyIsFemale(ent) and "f" or "m") .. math.random(4) .. ".wav", min(heartbeat * 2 / ( muffed and 2.5 or 4), 45), pitch + pitchadd + math.Rand(-2, 2), vol, CHAN_AUTO, 0, muffed and 16 or 0)
			elseif org.breathed and sin >= 0.1 then
				org.breathed = false
			end

			--ent:ManipulateBonePosition(torso, vecTorso)

			--local size = 1 - 0.02 * math.sin(org.pulsethink)
			--vecTorso[1] = size
			--vecTorso[2] = size
			--vecTorso[3] = size

			--ent:ManipulateBoneScale(chest, vecTorso)
		end
	end

	ply.pulse_breathe = ply.pulse_breathe or {}
	ent.pulse_breathe = ply.pulse_breathe
	
	-- (a hundred values: every frame for your own body and whoever you watch, ten times a
			-- second for everybody else, whose numbers nobody reads)
			local own = ply == lply or ply == lply:GetNWEntity("spect")
			local step = own and FrameTime() or CurTime() - (ply.hgLerpAt or 0)
			if own or step > 0.1 or step < 0 then
				ply.hgLerpAt = CurTime()
				hg.LerpVariables(math.Clamp(step * 10, 0, 1), organism, new_organism)
			end
	
	local org = ent.organism or {}
	local owner = ent
	
	local beatsPerSecond = math.max(min(30 / math.max(org.pulse or 70,2), 4), 0.1) * (!hg_old_blood:GetBool() and 0.3 or 1)
	
	if org.pulse and (org.heartbeat or 0) > 30 and (org.lastpulse or 0) + (1 / math.Clamp(org.heartbeat or 70, 1, 600)) * 60 < CurTime() then
		org.lastpulse = CurTime()
		local pulse = org.heartbeat or 0
		local pain = org.pain or 0
		
		local dist = owner:GetPos():DistToSqr(lply:GetPos())
		-- other people's hearts are only heard by a doctor checking them (occupations/cl_occ_pulse.lua)
		local checkingplayer = false
		
		if dist < 64 * 64 and ((ply == lply and !checkingplayer) or checkingplayer) then
			local vol = checkingplayer and 2 or ((pain > 60 and ply == lply) and 1 or (pulse > 200 and ((200 - 95) / 50 + 0.12 - (pulse - 200) / 1000) or pulse > 95 and (pulse - 95) / 50 + 0.12 or 0.12))
			if not checkingplayer then
				vol = math.Clamp(vol, 0, 0.7) * hg_heartbeat_volume:GetFloat()
			end

			--ply:EmitSound("heartbeat/heartbeat_single.wav", 55, 60, vol)
			if ent:GetVelocity():LengthSqr() < 10 then
				sound.Play("heartbeat/heartbeat_single.wav", ply:EyePos(), 55, 60, vol * 1.5)
			else
				EmitSound("heartbeat/heartbeat_single.wav", ply:EyePos(), ply:EntIndex(), CHAN_AUTO, vol, 55, nil, 60)
			end
		end
	end

	--why? because
	if org.pulse and (ent.pulse_breathe.lastbreathe or 0) < CurTime() and org.lastbreathed and org.lastbreathed + 5 < CurTime() then
		local heartbeat = org.heartbeat or 0
		ent.pulse_breathe.lastbreathe = CurTime() + (1 / math.Clamp(org.heartbeat + (org.o2[1] - 30) * 1, 1, 120)) * 90 + ( org.o2[1] < 20 and 5 or 0)
		
		if org.analgesia <= 1.5 and org.heartbeat > 1 then
			if (ent:WaterLevel() < 3) then
				local muffed

				if ent.armors then
					muffed = ent.armors["face"] == "mask2" or ent.PlayerClassName == "Combine"
				end
				
				if org.timeValue and org.o2.curregen <= org.timeValue * 0.5 and org.o2[1] < 20 then
					ply:EmitSound("zcitysnd/real_sonar/"..(ThatPlyIsFemale(ent) and "fe" or "").."male_wheeze"..math.random(5)..".mp3", 40, nil, nil, nil, nil, 1)
				end
			else
				if org.o2[1] < 15 then
					ply:EmitSound("zcitysnd/real_sonar/"..(ThatPlyIsFemale(ent) and "fe" or "").."male_drown"..math.random(5)..".mp3", 60)
				end
			end
		end
	end

	local fountains = GetNetVar("fountains")
	-- (a body that is made as the head comes off is not known here yet when that list arrives, and its
	-- neck stayed dry: it says so itself)
	local list = fountains and fountains[ent]
	if not list and ent:IsRagdoll() and ent:GetNWBool("HG_HeadAmputated", false) then
		list = ent.hgStumpStream
		if not list then
			local neck = ent:LookupBone("ValveBiped.Bip01_Neck1") or ent:LookupBone("ValveBiped.Bip01_Head1")
			list = { neck and { bone = neck, lpos = ThatPlyIsFemale(ent) and Vector(4, 0, 0) or Vector(5, 0, 0), lang = Angle(0, 0, 0) } }
			ent.hgStumpStream = list
		end
	end
	if list then
		-- a head stump pours several arterial streams; the entry is a list of
		-- fountains (older single-table entries are still supported)
		if list.bone then list = { list } end

		-- A headless body's heart stops almost at once, which left the stump
		-- dribbling. The stump keeps spewing on its own pressure: strong for the
		-- first seconds, then fading out over ~20s (the real pulse wins if higher).
		ent.hgFountainStart = ent.hgFountainStart or CurTime()
		local since = CurTime() - ent.hgFountainStart
		local stumpPulse = since < 6 and 110 or math.max(110 * (1 - (since - 6) / 14), 0)
		local pulse = math.max(org.pulse or 0, stumpPulse)

		for _, tbl in ipairs(list) do
			if (tbl.time or 0) < CurTime() and pulse > 3 then
				local mul = 1 / math.max(pulse / 40 * 25, 2) * 0.75
				local mul2 = math.max(pulse, 1) / 15
				local forward = mul2 * 150
				tbl.time = CurTime() + mul * 0.5

				if seen then
					local mat = tbl.bone and ent:GetBoneMatrix(tbl.bone)

					if mat then
						local pos, ang = LocalToWorld(tbl.lpos, tbl.lang, mat:GetTranslation(), mat:GetAngles())

						hg.applyFountain(pos, ang, mul, mul2, forward, ent)
					end
				else
					local pos, ang = ent:GetPos(), angle_zero
					hg.applyFountain(pos, ang, mul, mul2, forward, ent)
				end
			end
		end
	end
	
	if org and org.blood and org.blood > 10 and wounds and #wounds > 0 then
		-- Only normal head wounds need the carotid check.
		local headArteryBleed = false
		if arterialwounds then
			for _, w in ipairs(arterialwounds) do
				if w[7] == "arteria" then headArteryBleed = true break end
			end
		end
		if (owner:IsPlayer() and owner:Alive()) or not owner:IsPlayer() then
			for i, wound in pairs(wounds) do
				if wound[5] + beatsPerSecond < time then
					local size = math.random(0, 1) * math.max(math.min(wound[1], 1), 0.5)
					local bone = wound[4]
					local id = seen and (isnumber(bone) and bone or (bone and ent:LookupBone(bone)))
					if id then
						if isnumber(bone) then bone = ent:GetBoneName(id) end
						local should = bone == "ValveBiped.Bip01_Head1" and !org.headamputated or bone ~= "ValveBiped.Bip01_Head1" and !hg.BoneLost(org, bone)

						if !should then continue end

						-- The carotid stream is the single stream while the head
						-- is intact; suppress the extra normal head/neck drips.
						-- An amputated head uses only its two stump fountains.
						local headBoneWound = (bone == "ValveBiped.Bip01_Head1"
							or bone == "ValveBiped.Bip01_Neck1")
						if headBoneWound and (headArteryBleed or org.headamputated
							or ent.headexploded or ent.noHead) then
							wound[5] = time + 0.5
							continue
						end

						local mat = ent:GetBoneMatrix(id)
						if not mat then continue end
						local bonePos, boneAng = mat:GetTranslation(), mat:GetAngles()
						if not wound[2] or not wound[3] or not bonePos or not boneAng then continue end
						local pos, ang = LocalToWorld(wound[2], wound[3], bonePos, boneAng)

						local water = bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER
						if water then
							if wound[5] + 1 < time then
								hg.addBloodPart2(pos, VectorRand(-5, 5), nil, nil, nil, nil, true, nil, ent)
							end
						else
							-- a wound drips: mostly down, a little out of the wound,
							-- carried with the body so it trails behind a moving victim
							local outw = ang:Forward() * math.Rand(1, 4)
							hg.addBloodPart(pos, outw + Vector(math.Rand(-2, 2), math.Rand(-2, 2), math.Rand(-14, -4)) + ent:GetVelocity() * 0.6, nil, size, size, false, nil, ent)
						end

						wound[5] = time + (water and 2 or (math.Rand(0, 1) * (!hg_old_blood:GetBool() and 0.5 or 1) / wound[1] * 15))
					else
						local pos = ent:GetPos()

						local water = bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER
						if water then
							hg.addBloodPart2(pos, VectorRand(-5, 5), nil, nil, nil, nil, true, nil, ent)
						else
							hg.addBloodPart(pos, VectorRand(-15, 15), nil, size, size, false, nil, ent)
						end

						wound[5] = time + (water and 2 or (math.Rand(0, 1) * (!hg_old_blood:GetBool() and 0.5 or 1) / wound[1] * 15))
					end
				end
			end
		end
	end
	
	if org and org.blood and org.blood > 10 and arterialwounds and #arterialwounds > 0 then
		local addtime = seen and 1 / math.Clamp(org.pulse or 70, 1, 15) * 0.25 or 0.06
		for i, wound in pairs(arterialwounds) do
			-- Other head/neck arterial columns stay disabled (ordinary headshots
			-- no longer pour a permanent column), but an opened carotid
			-- ("arteria", a slit neck) must bleed: nothing else draws its blood.
			local woundBone = wound[4]
			local id
			if isnumber(woundBone) then
				id = woundBone
				woundBone = ent:GetBoneName(id)
			end
			if wound[7] ~= "arteria" and (woundBone == "ValveBiped.Bip01_Neck1" or woundBone == "ValveBiped.Bip01_Head1") then
				wound[5] = time + 2
				continue
			end

			if wound[5] + addtime >= time then continue end
			id = id or (woundBone and ent:LookupBone(woundBone))
			if id then
				if (owner:IsPlayer() and owner:Alive()) or not owner:IsPlayer() then
					local size = math.random(1, 2) * math.max(math.min(wound[1], 1), 0.5)
					if seen then
						local bone = woundBone
						local _, ang = ent:GetBonePosition(id)
						if not ang or not wound[6] then continue end
						local should = bone == "ValveBiped.Bip01_Head1" and !org.headamputated or bone ~= "ValveBiped.Bip01_Head1" and !hg.BoneLost(org, bone)

						if !should then continue end

						-- An amputated head already pours two streams from the
						-- stump fountains. Do not add the carotid wound's own
						-- stream on top (it would become a third column).
						if (bone == "ValveBiped.Bip01_Neck1" or bone == "ValveBiped.Bip01_Head1")
							and (org.headamputated or ent.headexploded or ent.noHead) then
							continue
						end
						
						local mat = ent:GetBoneMatrix(id)
						if not mat then continue end
						local bonePos, boneAng = mat:GetTranslation(), mat:GetAngles()
						if not wound[2] or not wound[3] or not bonePos or not boneAng then continue end
						local pos = LocalToWorld(wound[2], wound[3], bonePos, boneAng)

						local wrist = wound[7] == "lwristartery" or wound[7] == "rwristartery"
						local dir = wound[6]
						local len = dir:Length() * (org.pulse or 70) / 70
						local _, dir = LocalToWorld(vector_origin, dir:Angle(), vector_origin, ang)
						
						dir = -dir:Forward() * len

						local water = bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER
						if water then
							hg.addBloodPart2(pos, VectorRand(-5, 5), nil, nil, nil, nil, true, nil, ent)
						elseif wrist then
							-- Wrist arteries run rather than spray: drops keep
							-- falling off the underside of the wrist, thicker on
							-- each heartbeat. While the wrist is being held they
							-- start at the hands as drawn, and some of the blood
							-- runs down the forearm and falls off the elbow.
							local heldPos, elbowPos
							if hg.WristBloodPoint then heldPos, elbowPos = hg.WristBloodPoint(ent, wound[7]) end
							local from = heldPos or pos
							local carry = ent:GetVelocity() * 0.35
							local beat = (CurTime() * (org.pulse or 70) / 60) % 1
							for _ = 1, beat < 0.3 and 2 or 1 do
								local thick = size * math.Rand(0.8, 1.25)
								hg.addBloodPart(from + VectorRand(-0.5, 0.5),
									Vector(math.Rand(-3, 3), math.Rand(-3, 3), -math.Rand(14, 34)) + carry,
									nil, thick, thick, true, nil, ent)
							end
							if elbowPos and math.random(3) == 1 then
								hg.addBloodPart(elbowPos + VectorRand(-0.4, 0.4),
									Vector(math.Rand(-1, 1), math.Rand(-1, 1), -math.Rand(4, 12)) + carry,
									nil, size * 0.8, size * 0.8, true, nil, ent)
							end
							-- not held: a weak spurt out of the cut now and then
							if not heldPos and beat < 0.3 and math.random(1, 3) == 1 then
								hg.addBloodPart(pos, -dir:GetNormalized() * math.Rand(18, 36) + carry
									+ VectorRand(-4, 4), nil, size, size, true, nil, ent)
							end
						else
							-- Jet straight out of the wound, surging on each heartbeat and
							-- easing between beats, aimed with only a slow small drift
							-- (the old ±25 wobble threw it all over the place). The body's
							-- own movement is carried, so a moving victim leaves a trail
							-- that starts at the wound.
							local pulse = org.pulse or 70
							local beat = (CurTime() * pulse / 60 + i * 0.37) % 1
							local surge = beat < 0.22 and (1 - beat / 0.22) or 0
							local out = dir:GetNormalized()
							local dang = out:Angle()
							local t = CurTime()
							local aim = (out + dang:Right() * math.sin(t * 1.3 + i) * 0.06 + dang:Up() * math.cos(t * 0.9 + i) * 0.06):GetNormalized()
							local speed = len * 2.5 * (0.3 + 0.9 * surge)
							hg.addBloodPart(pos, aim * speed + VectorRand(-1, 1) * (1 + speed * 0.04) + ent:GetVelocity() * 0.6, nil, size, size, true, nil, ent)
						end

						wound[5] = time + (water and 2 or (wrist and (15 / math.max(org.pulse or 70, 20)) or (0.5 * 1 / hg_blood_fps:GetInt())))
					else
						local pos = ent:GetPos()
						
						local water = bit.band(util.PointContents(pos), CONTENTS_WATER) == CONTENTS_WATER
						if water then
							hg.addBloodPart2(pos, VectorRand(-5, 5), nil, nil, nil, nil, true, nil, ent)
						else
							hg.addBloodPart(pos, VectorRand(-15, 15), nil, size, size, true, nil, ent)
						end

						wound[5] = time + (water and 2 or 0)
					end
				end
			end
		end
	end
end)

-- Amputation-stump "flesh nugget". This build is missing
-- models/grub_nugget_small.mdl, and a ClientsideModel of a missing model
-- renders as a solid black box -- the "black hole" that appeared on a
-- severed neck/chest. Prefer the original when present, otherwise fall back
-- to an existing flesh prop so the stump reads as meat instead of a void.
local grubPath = "models/grub_nugget_small.mdl"
if not file.Exists(grubPath, "GAME") then grubPath = "models/mosi/fnv/props/gore/meatbit01.mdl" end
local grub = Model(grubPath)
local grubValid = file.Exists(grubPath, "GAME")
local vecalmostzero = Vector(0.01, 0.01, 0.01)
local headboom_mdl

-- stable per-entity random bend angles so broken knees don't jitter frame to frame
local legBreakCache = setmetatable({}, { __mode = "k" })
local function legBreakAngles(ent, bone)
	local cache = legBreakCache[ent]
	if not cache then
		cache = {}
		legBreakCache[ent] = cache
	end

	local a = cache[bone]
	if not a then
		a = {
			math.Rand(20, 55) * (math.random(2) == 1 and 1 or -1),
			math.Rand(-18, 18),
			math.Rand(-14, 14),
		}
		cache[bone] = a
	end

	return a
end

local modelPlacements = {
	[1] = {
		["ValveBiped.Bip01_L_Calf"] = {Vector(15.5, 0, 0), Angle(0, 90, 0)},
		["ValveBiped.Bip01_R_Calf"] = {Vector(15.5, 0, 0), Angle(0, 90, 0)},
		["ValveBiped.Bip01_R_Forearm"] = {Vector(11, 0.5, 0.5), Angle(0, 90, 0)},
		["ValveBiped.Bip01_L_Forearm"] = {Vector(11, 0.5, -0.5), Angle(0, 90, 0)},
	},
	[0] = {
		["ValveBiped.Bip01_L_Calf"] = {Vector(17.5, 0, 0), Angle(0, 90, 0)},
		["ValveBiped.Bip01_R_Calf"] = {Vector(17.5, 0, 0), Angle(0, 90, 0)},
		["ValveBiped.Bip01_R_Forearm"] = {Vector(11, 0.5, 0.5), Angle(0, 90, 0)},
		["ValveBiped.Bip01_L_Forearm"] = {Vector(11, 0, -1), Angle(0, 90, 0)},
	}
}

local limbs = {
	["lleg"] = "ValveBiped.Bip01_L_Calf",
	["rleg"] = "ValveBiped.Bip01_R_Calf",
	["larm"] = "ValveBiped.Bip01_L_Forearm",
	["rarm"] = "ValveBiped.Bip01_R_Forearm",
	["head"] = "ValveBiped.Bip01_Head1"
}

-- The networked and organism flag names never change, so build them once
-- instead of concatenating a dozen strings for every limb on every render pass.
local limbFlags = {}
for limb in pairs(limbs) do
	limbFlags[limb] = {
		amputated = "HG_Amputated_" .. limb,
		legAmputated = "HG_LegAmputated_" .. limb,
		legBroken = "HG_LegBroken_" .. limb,
		orgAmputated = limb .. "amputated",
	}
end
local goreFlagLimbs = { "head", "lleg", "rleg", "larm", "rarm" }

function hg.amputatedbone(ent, bone)
	if ent.organism and hg.amputatedlimbs2[bone] then
		if ent.organism[hg.amputatedlimbs2[bone].."amputated"] then
			return true
		end
	end
end

hg.amputatedlimbs = limbs

hg.amputatedlimbs2 = {}
for k, v in pairs(limbs) do
	hg.amputatedlimbs2[v] = k
end

local vecFull = Vector(1, 1, 1)
local vecAlmostZero = Vector(0.01, 0.01, 0.01)

-- Is the head of this body really gone? Only the server's flag on the body itself
-- counts (gib/init_sv.lua sets it for every way to lose a head). The organism copy
-- on the client can still be the one of the player's previous life, which made
-- the head of a freshly downed player invisible.
function hg.HeadGone(ent, ply)
	if not IsValid(ent) then return false end
	if IsValid(ply) and ply:IsPlayer() and ply:Alive()
		and (ent == ply or ply.FakeRagdoll == ent or ply:GetNWEntity("FakeRagdoll") == ent) then
		return false -- losing the head kills
	end
	return ent:GetNWBool("HG_HeadAmputated", false) or ent:GetNWBool("HG_NoHead", false)
end

function hg.GoreCalc(ent, ply)
	-- torn in half: the wound covers it, there are no legs with stumps of their own
	-- (nothing missing a moment ago: that is nearly everybody, and this ran for every pass of every picture)
	if (ent.hgWholeTill or 0) > RealTime() and not ent.HG_HeadHidden then return end
	local whole = not ent.HG_HeadHidden -- (hidden for one's own eyes: a mirror needs it back at once)
	local halved = ent:IsRagdoll() and hg.TorsoGone and hg.TorsoGone(ent)
	if halved then hg.TorsoCut(ent) end

	local org = ent.new_organism or ent.organism

	-- Bone indices are constant for a model. Looking all five up on every
	-- rendered frame of every character was pure repeated work.
	local goreBones = ent.hgGoreBones
	local goreModel = ent:GetModel()
	if not goreBones or ent.hgGoreBoneModel ~= goreModel then
		goreBones = {}
		for bone, nam in pairs(limbs) do
			goreBones[bone] = ent:LookupBone(nam)
		end
		goreBones.ends = {}
		for limb, nam in pairs(hg.LimbEndBone) do goreBones.ends[limb] = ent:LookupBone(nam) end
		ent.hgGoreBones = goreBones
		ent.hgGoreBoneModel = goreModel
	end

	if !org then
		-- corpses: the break/amputation state is copied onto the ragdoll as
		-- NW flags when it spawns, since it has no organism data
		local flagged = false
		if ent.GetNWBool then
			for _, limb in ipairs(goreFlagLimbs) do
				local keys = limbFlags[limb]
				if ent:GetNWBool(keys.amputated, false)
					or ent:GetNWBool(keys.legAmputated, false) then
					flagged = true
					break
				end
			end
			if ent:GetNWBool("HG_HeadAmputated", false) or ent:GetNWBool("HG_NoHead", false)
				or ent:GetNWBool("HG_LegBroken_lleg", false) or ent:GetNWBool("HG_LegBroken_rleg", false) then
				flagged = true
			end
		end
		if flagged then
			org = {}
		else
			ent.hgWholeTill = RealTime() + 0.05
			return
		end
	end

	for bone, nam in pairs(limbs) do
		local keys = limbFlags[bone]
		if halved and (bone == "lleg" or bone == "rleg") then continue end
		local amputated = org[keys.orgAmputated]
		local broken = org[bone] == 1

		-- Generic networked amputation flag, used by every limb. Player
		-- organism copies can be stale on a corpse/fake body, which made the
		-- missing limb scale back to full size for a frame.
		if bone == "head" then
			amputated = hg.HeadGone(ent, ply)
		elseif ent.GetNWBool and ent:GetNWBool(keys.amputated, false) then
			amputated = true
		end
		if not amputated and bone ~= "head" and IsValid(ply) and ply.GetNWBool
			and ply:GetNWBool(keys.amputated, false) then
			amputated = true
		end

		if bone == "lleg" or bone == "rleg" then
			if ent.GetNWBool then
				-- corpse / ragdoll fallback when the organism table is missing
				if not amputated then amputated = ent:GetNWBool(keys.legAmputated, false) end
				if not broken then broken = ent:GetNWBool(keys.legBroken, false) end
			end

			-- A fake ragdoll/player can hold a stale copy of the organism.
			-- Trust the networked amputation flag and the visible owner too,
			-- otherwise GoreCalc restores the missing leg to full scale.
			if not amputated and IsValid(ply) then
				if ply.GetNWBool and ply:GetNWBool(keys.legAmputated, false) then
					amputated = true
				elseif ply.organism and ply.organism[keys.orgAmputated] then
					amputated = true
				end
			end
		end

		if !amputated then
			local bon = goreBones[bone]
			if !bon then continue end

			-- the fake system hides the head bone in first person so the camera
			-- never sits inside the skull; do not force it back to full size
			if bone == "head" and ent.HG_HeadHidden then
				ent:ManipulateBoneScale(bon, vecAlmostZero)
				continue
			end

			if !ent:GetManipulateBoneScale(bon):IsEqualTol(vecFull, 0.01) then
				ent:ManipulateBoneScale(bon, vecFull)
				-- (and the hand or the foot with it: left at nothing it drew the limb out to a thin string)
				local tip = goreBones.ends[bone]
				if tip and !ent:GetManipulateBoneScale(tip):IsEqualTol(vecFull, 0.01) then ent:ManipulateBoneScale(tip, vecFull) end
			end

			-- Broken legs are gameplay state only now. The old visual knee
			-- bend applied a ragdoll bone matrix to the player entity and
			-- corrupted unrelated bones (neck/legs snapping, cross-player
			-- breakage). Default Z-City has no visual bend - keep it that way.

			continue
		end
		
		whole = false
		-- only the hand or the foot came off: everything above it stays
		local code = bone ~= "head" and hg.StumpCode(ent, ply, bone) or 0
		local cut = code >= 200 and code < 400
		local bon = cut and goreBones.ends[bone] or goreBones[bone]
		if cut then
			nam = hg.LimbEndBone[bone]
			local whole = goreBones[bone]
			if whole and !ent:GetManipulateBoneScale(whole):IsEqualTol(vecFull, 0.01) then ent:ManipulateBoneScale(whole, vecFull) end
		end
		if !bon then continue end

		-- the stump: what is gone folds away inside the limb, the wound closes the end (cl_stumps.lua)
		if hg.TornOff and hg.TornOff(ent, bone) then continue end
		if bone ~= "head" then
			-- (not measured yet: drawn in, without the wound, for a few frames)
			if !hg.DrawStump(ent, ply, bone, bon, code) then hg.FoldAway(ent, bon) end
			continue
		end

		local mat = ent:GetBoneMatrix(bon)
		local mat2 = ent:GetBoneMatrix(bon - 1)
		if !mat or !mat2 then continue end

		mat:SetScale(vecalmostzero)
		
		hg.bone_apply_matrix(ent, bon, mat)
		
		if IsValid(ply.OldFakeRagdoll) then
			-- resolve on ply: ent (the fake or old ragdoll) can have a
			-- different bone layout, and ent indices applied to ply landed
			-- on the wrong bones (head/neck corruption)
			local pbon = ply:LookupBone(nam)
			if pbon then hg.bone_apply_matrix(ply, pbon, mat) end
		end

		local fem = ThatPlyIsFemale(ent) and 1 or 0
		
		if !modelPlacements[fem][nam] then continue end

		local pos, ang = LocalToWorld(modelPlacements[fem][nam][1], modelPlacements[fem][nam][2], mat2:GetTranslation(), mat2:GetAngles())

		-- default zcity stump: the flesh grub blob at the severed bone. Skip it
		-- entirely when the model is missing -- drawing a missing model produces
		-- a solid black box (the "black hole" on a severed limb/neck).
		if grubValid then
			if !IsValid(headboom_mdl) then
				headboom_mdl = ClientsideModel(grub)
				headboom_mdl:SetNoDraw(true)
				headboom_mdl:SetSubMaterial(0, "models/flesh")
				headboom_mdl:SetModelScale(0.8)
			end

			headboom_mdl:SetRenderOrigin(pos)
			headboom_mdl:SetRenderAngles(ang)
			headboom_mdl:SetupBones()
			headboom_mdl:DrawModel()
		end
	end
	if whole and not halved then ent.hgWholeTill = RealTime() + 0.05 end
end

local prank = {}
local time_troll = 100

local DontCallMe = false
hook.Add("HG.InputMouseApply","zzzzzzzzzzzzbrain_death",function(tbl)
	 

	if lply:Alive() and lply.organism and (lply.organism.brain or 0) > 0.1 then
		if #prank < time_troll then table.insert(prank,1,{tbl.x,tbl.y}) end
		if #prank >= time_troll then table.remove(prank,#prank) end
		
		local amt = lply.organism.brain / 0.3

		local xa = Lerp(1 * amt,tbl.x,prank[#prank][1])// + math.sin(CurTime() / 5) * amt * 10
		local ya = Lerp(1 * amt,tbl.y,prank[#prank][2])// + math.cos(CurTime() / 5) * math.sin(CurTime() / 2) * amt * 10

		tbl.angle.pitch = math.Clamp(tbl.angle.pitch + tbl.y / 100 + ya / 100, -89, 89)
		tbl.angle.yaw = tbl.angle.yaw - tbl.x / 100 - xa / 100
		tbl.override_angle = true
	end

	--[[local actwep = LocalPlayer():GetActiveWeapon()
	if not actwep or not actwep.GetTrace then return end
	local hitpos,pos,ang = actwep:GetTrace()

	local ply = hg.GetCurrentCharacter(Entity(2))
	local dist = ply:EyePos():Distance(LocalPlayer():EyePos())
	ply:SetupBones()
	scr = ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_Head1")):GetTranslation():ToScreen()

	angle.pitch = math.Clamp(angle.pitch + (scr.y - (pos+ang:Forward() * dist):ToScreen().y) / 50, -89, 89)
	angle.yaw = angle.yaw - (scr.x - (pos+ang:Forward() * dist):ToScreen().x) / 50
	cmd:SetViewAngles(angle)

	return true--]]
end)