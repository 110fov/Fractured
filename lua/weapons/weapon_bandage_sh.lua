if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_base"
SWEP.PrintName = "Bandage"
SWEP.Instructions = "A wad of gauze bandage, can help stop light bleeding. Since the bandage is not in its packaging, there is little chance that it is sterilized. RMB to use on someone else."
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.Primary.ClipSize = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic = true
SWEP.Primary.Wait = 1
SWEP.Primary.Next = 0
SWEP.Primary.Ammo = "none"
SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic = true
SWEP.Secondary.Ammo = "none"
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.WorldModel = "models/bandages.mdl"
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_bandage")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_bandage.png"
	SWEP.BounceWeaponIcon = false
end

SWEP.ScrappersSlot = "Medicine"

SWEP.Weight = 0
SWEP.AutoSwitchTo = false
SWEP.AutoSwitchFrom = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = false
SWEP.Slot = 3
SWEP.SlotPos = 1

SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(4, -3.5, 0)
SWEP.offsetAng = Angle(90, 90, 0)

local hg_healanims = CreateConVar("hg_healanims", 1, FCVAR_REPLICATED + FCVAR_ARCHIVE, "Toggle heal/food animations", 0, 1)

modelshuy = modelshuy or {}

function SWEP:DrawWorldModel()
	if not IsValid(self:GetOwner()) then
		self:DrawWorldModel2()
	end
end

function SWEP:DrawWorldModel2(nodraw)
	if self.Color then
		render.SetColorModulation(self.Color.r/255,self.Color.g/255,self.Color.b/255)
	end

	local mdl = self.Model or self.WorldModel
	modelshuy[mdl] = IsValid(modelshuy[mdl]) and modelshuy[mdl] or ClientsideModel(mdl)
	modelshuy[mdl]:SetNoDraw(true)
	local WorldModel = modelshuy[mdl]
	local owner = self:GetOwner()
	owner = hg.GetCurrentCharacter(owner)
	if not IsValid(WorldModel) then return end

	for i = 1, #self:GetBodyGroups() do
		WorldModel:SetBodygroup(i, self:GetBodygroup(i))
	end

	if self.ModelScale then
		WorldModel:SetModelScale(self.ModelScale or 1)
	end
	if self.Color then
		WorldModel:SetColor(self.Color or color_white)
	end
	
	if IsValid(owner) then
		local offsetVec = self.offsetVec
		local offsetAng = self.offsetAng
		local boneid = owner:LookupBone(((owner.organism and owner.organism.rarmamputated) or (owner.zmanipstart ~= nil and owner.zmanipseq == "interact" and not owner.organism.larmamputated)) and "ValveBiped.Bip01_L_Hand" or "ValveBiped.Bip01_R_Hand")
		if not boneid then return end
		local matrix = owner:GetBoneMatrix(boneid)
		if not matrix then return end
		local newPos, newAng = LocalToWorld(offsetVec, offsetAng, matrix:GetTranslation(), matrix:GetAngles())
		WorldModel:SetPos(newPos)
		WorldModel:SetAngles(newAng)
		WorldModel:SetupBones()
	else
		WorldModel:SetPos(self:GetPos())
		WorldModel:SetAngles(self:GetAngles())
	end

	WorldModel:SetupBones()

	if self.AfterDrawModel then
		self:AfterDrawModel(WorldModel,nodraw)
	end
	
	if not nodraw then WorldModel:DrawModel() end

	if self.Color then
		render.SetColorModulation(1,1,1)
	end
end

function SWEP:OnRemove()
	if SERVER then return end
end

function SWEP:SetHold(value)
	self:SetWeaponHoldType(value)
	self:SetHoldType(value)
	self.holdtype = value
end

function SWEP:SetupDataTables()
    self:NetworkVar("Float",0,"Holding")
	if self.SetupDataTablesAdd then
		self:SetupDataTablesAdd()
	end
end

local bone, name
function SWEP:BoneSet(lookup_name, vec, ang)
	local owner = self:GetOwner()
    if IsValid(owner) and !owner:IsPlayer() then return end
	hg.bone.Set(owner, lookup_name, vec, ang, "bandage", 0.01)
end

local lang1, lang2 = Angle(0, -10, 0), Angle(0, 10, 0)
function SWEP:Animation()
	local owner = self:GetOwner()
	local aimvec = self:GetOwner():GetAimVector()
	local hold = self:GetHolding()
	if (owner.zmanipstart ~= nil and not owner.organism.larmamputated) then return end
	self:BoneSet("r_upperarm", vector_origin, Angle(30 - hold / 4, -30 + hold / 2 + 20 * aimvec[3], 5 - hold / 3.5))
    self:BoneSet("r_forearm", vector_origin, Angle(hold / 10, -hold / 2.5, 35 -hold/1.5))
end

SWEP.usetime = 2
local math = math
function SWEP:Think()
	self:SetHold(self.HoldType)

	if self:GetClass() == "weapon_bandage_sh" then
		self.ModelScale = math.Clamp(self.modeValues[1] / (self.modeValuesdef[1][1] * 0.8), 0.5, 1)
	end

	if not self:GetOwner():KeyDown(IN_ATTACK) and hg_healanims:GetBool() then
		self:SetHolding(math.max(self:GetHolding() - 12, 0))
	end

	--[[if self.modeValuesdef[self.mode][2] then
		local time = CurTime()
		local ply = self:GetOwner()
		local entownr = hg.GetCurrentCharacter(ply)

		if not self.attack and ply:KeyPressed(IN_ATTACK) then
			self.startedheal = CurTime()
			self.healsubject = ply
			self.attack = 1
		end

		if self.attack == 1 and ply:KeyReleased(IN_ATTACK) then
			self.endheal = CurTime()
		end

		if not self.attack and ply:KeyPressed(IN_ATTACK2) then
			self.startedheal = CurTime()
			self.healsubject = hg.eyeTrace(self:GetOwner()).Entity
			self.attack = 2
		end

		if self.attack == 2 and ply:KeyReleased(IN_ATTACK2) then
			self.endheal = CurTime()
		end

		if self.startheal and (self.endheal or (self.startheal + self.usetime <= CurTime())) then
			self.endheal = self.endheal or self.startheal + self.usetime
			local usedmuch = (self.endheal - self.startheal) / self.usetime

			self:Heal(self.healsubject, self.mode, usedmuch)
			self.startheal = nil 
			self.endheal = nil 
			self.attack = nil 
			self.healsubject = nil
		end
	end--]]
end
SWEP.net_cooldown2 = 0
-- Returns true if the organism actually needs bandaging.
-- The wound table is NOT part of the organism_send payload, so on the client
-- it only exists on the entity via the "wounds" NetVar (the OnNetVarSet hook
-- in organism/tier_1/cl_main.lua writes ent.wounds / rag.wounds). Check both
-- sources so the client guard matches what the server will actually bandage.
function SWEP:NeedsBandage(org, ent)
	local function Check(o)
		if not o then return false end
		if (o.wounds and #o.wounds > 0) then return true end
		if o.lleg == 1 or o.rleg == 1 or o.rarm == 1 or o.larm == 1 then return true end
		if (o.skull or 0) >= 0.6 then return true end
		if o.chest == 1 then return true end
		return false
	end
	if Check(org) then return true end
	if IsValid(ent) then
		if (ent.wounds and #ent.wounds > 0) then return true end
		-- client-side organism updates land in new_organism (the organism
		-- table itself is only replaced on force sends, so it can be stale)
		if Check(ent.new_organism) then return true end
	end
	return false
end

function SWEP:PrimaryAttack()
	if self.UseMinigame then
		local owner = self:GetOwner()
		local org = owner and owner.organism
		if not self:NeedsBandage(org, owner) then
			return
		end
		if CLIENT and IsFirstTimePredicted() then
			self:StartMinigame(1)
		end
		return
	end

	if SERVER then--and not self.modeValuesdef[self.mode][2] then

		self.healbuddy = self:GetOwner()
		local done = self:Heal(self.healbuddy, self.mode)
		
		if(done and self.PostHeal)then
			self:PostHeal(self.healbuddy, self.mode)
		end

		if self.net_cooldown2 < CurTime() then
			self:SetNetVar("modeValues",self.modeValues)
			--self.net_cooldown2 = CurTime() + 0.1
		end
	end
end

if CLIENT then
	local colWhite = Color(255, 255, 255, 255)
	local colGray = Color(200, 200, 200, 200)
	local lerpthing = 1
	local colBrown = Color(40,40,40)
	SWEP.showstats = true
	SWEP.ofsV = Vector(10,-2,1)
	SWEP.ofsA = Angle(-90,-40,270)
	local vector_one = Vector(1,1,1)
	-- Fractured: medical supplies left, as thin lines under the crosshair
	local function MedFonts()
		local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
		surface.CreateFont("FracMed_Label", { font = face, size = math.max(11, math.floor(15 * ScrH() / 1080)), weight = 600, antialias = true, extended = true })
		surface.CreateFont("FracMed_Val", { font = face, size = math.max(12, math.floor(22 * ScrH() / 1080)), weight = 500, italic = true, antialias = true, extended = true })
	end
	MedFonts()
	hook.Add("OnScreenSizeChanged", "FracMed_Fonts", MedFonts)
	local function FracMedStats(self)
		local W, H = ScrW(), ScrH()
		local bw = math.floor(W * 0.16)
		local x0 = math.floor(W / 2 - bw / 2)
		local y = math.floor(H * 0.74)
		self.fracMedShown = self.fracMedShown or {}
		for i, val in ipairs(self.modeValues) do
			if not val or not self.modeValuesdef or not self.modeValuesdef[i] or not self.modeValuesdef[i][1] then continue end
			local k = math.Clamp(val / self.modeValuesdef[i][1], 0, 1)
			local shown = Lerp(math.min(FrameTime() * 8, 1), self.fracMedShown[i] or k, k)
			self.fracMedShown[i] = shown
			local active = i == self.mode
			local a = active and 255 or 120
			local label = string.upper(string.NiceName(tostring(self.modeNames[i] or "")))
			draw.SimpleText(label, "FracMed_Label", x0 + 1, y + 1, Color(0, 0, 0, a * 0.8), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			draw.SimpleText(label, "FracMed_Label", x0, y, Color(235, 235, 235, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
			local pct = math.Round(k * 100) .. "%"
			draw.SimpleText(pct, "FracMed_Val", x0 + bw + 1, y + 2, Color(0, 0, 0, a * 0.8), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			draw.SimpleText(pct, "FracMed_Val", x0 + bw, y + 1, Color(245, 245, 245, a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
			local ly = y + math.floor(H * 0.006)
			surface.SetDrawColor(0, 0, 0, a * 0.5)
			surface.DrawRect(x0, ly + 1, bw, 2)
			surface.SetDrawColor(255, 255, 255, a * 0.18)
			surface.DrawRect(x0, ly, bw, 1)
			surface.SetDrawColor(255, 255, 255, a)
			surface.DrawRect(x0, ly - 1, math.floor(bw * shown), 2)
			if active then
				surface.DrawRect(x0 + math.floor(bw * shown) - 1, ly - 4, 1, 8)
			end
			y = y + math.floor(H * 0.045)
		end
	end
	function SWEP:DrawHUD()
		-- fractured: while the minigame is open it owns the screen; the
		-- crosshair, target name and supply bars drew over its text
		local mini = false
		if self.UseMinigame then
			self:MinigameThink()
			if self.MinigameActive then
				self:DrawMinigame()
				mini = true
			end
		end

		local owner = self:GetOwner()
		if !owner:IsPlayer() then return end
		if GetViewEntity() ~= owner then return end
		if owner:InVehicle() then return end
		if not IsValid(modelshuy[self.Model or self.WorldModel]) then return end
		local Tr = hg.eyeTrace(owner)
		if !Tr then return end
		local Size = math.max(math.min(1 - Tr.Fraction, 0.5), 0.1)
		local x, y = Tr.HitPos:ToScreen().x, Tr.HitPos:ToScreen().y
		if Tr.Hit and not mini then
			lerpthing = Lerp(0.1, lerpthing, 1)
			colWhite.a = 255 * Size
			surface.SetDrawColor(colGray)
			draw.NoTexture()
			surface.SetDrawColor(colWhite)
			draw.NoTexture()
			surface.DrawRect(x - 25 * lerpthing, y - 2.5, 50 * lerpthing, 5)
			surface.DrawRect(x - 2.5, y - 25 * lerpthing, 5, 50 * lerpthing)
			local col = Tr.Entity:GetPlayerColor():ToColor()
			local coloutline = (col.r < 50 and col.g < 50 and col.b < 50) and Color(255,255,255) or Color(0,0,0)
			coloutline.a = 255 * Size * 2
			draw.DrawText(Tr.Entity:IsPlayer() and Tr.Entity:GetPlayerName() or Tr.Entity:IsRagdoll() and Tr.Entity:GetPlayerName() or "", "HomigradFontLarge", x + 1, y + 31, coloutline, TEXT_ALIGN_CENTER)
			draw.DrawText(Tr.Entity:IsPlayer() and Tr.Entity:GetPlayerName() or Tr.Entity:IsRagdoll() and Tr.Entity:GetPlayerName() or "", "HomigradFontLarge", x, y + 30, col, TEXT_ALIGN_CENTER)
		end
		local mdl = modelshuy[self.Model or self.WorldModel]
		self:DrawWorldModel2(true)
		local p,a = mdl:GetPos(), mdl:GetAngles()
		local pos,ang = LocalToWorld(self.ofsV,self.ofsA,p,a)
		if not mini and self.showstats and self.modeValues and istable(self.modeValues) then
			FracMedStats(self)
		end
	end
end

SWEP.mode = 1
SWEP.modes = 1
SWEP.modeNames = {
	[1] = "bandaging"
}

function SWEP:InitializeAdd()
	self.ModelScale = 0.9
end

SWEP.DeploySnd = "physics/body/body_medium_impact_soft5.wav"
SWEP.HolsterSnd = ""
SWEP.FallSnd = "physics/body/body_medium_impact_soft5.wav"

if CLIENT then
	SWEP.HowToUseInstructions = "<font=ZCity_Tiny>"..string.upper( (input.LookupBinding("+use") or "BIND YOUR +USE KEY PLEASE. WRITE \"bind e +use\" IN CONSOLE FOR THE LOVE OF GOD") ).." to pickup</font>"
end

function SWEP:Initialize()
	if self:GetClass() == "weapon_bandage_sh" then
		self.UseMinigame = true
	end

	self:SetHold(self.HoldType)

	self.modeValues = {
		[1] = 40,
	}

	if CLIENT then
		self.HudHintMarkup = markup.Parse("<font=ZCity_Tiny>".. self.PrintName .."</font>\n<font=ZCity_SuperTiny><colour=125,125,125>".. self.HowToUseInstructions .."</colour></font>", 450)
	end

	util.PrecacheSound(self.DeploySnd)
	util.PrecacheSound(self.HolsterSnd)
	util.PrecacheSound(self.FallSnd)
	util.PrecacheSound("snd_jack_hmcd_needleprick.wav")
	
	self:AddCallback("PhysicsCollide",function(ent,data)
		if data.Speed > 200 then
			ent:EmitSound(self.FallSnd or self.DeploySnd,65,math.random(90,110))
		end
	end)

	self:InitializeAdd()
end

SWEP.modeValuesdef = {
	[1] = {40,true},
}

function SWEP:GetInfo()
	if not IsValid(self) then
		local modevalues = {}
		for i,val in ipairs(self.modeValuesdef) do
			modevalues[i] = istable(val) and val[1] or val
		end
		return modevalues
	end
	return self.modeValues
end

function SWEP:SetInfo(info)
	self:SetNetVar("modeValues",info)
	self.modeValues = info
end

function SWEP:SecondaryAttack()
	if self.UseMinigame then
		if CLIENT and IsFirstTimePredicted() then
			local owner = self:GetOwner()
			local Tr = hg.eyeTrace(owner)
			local ent = Tr and Tr.Entity
			local org = IsValid(ent) and ent.organism or nil
			if not self:NeedsBandage(org, ent) then
				-- only when you're actually looking at someone, through the usual notifications
				if IsValid(ent) and (ent:IsPlayer() or ent:IsRagdoll()) and (self.NoBandageNext or 0) < CurTime() then
					self.NoBandageNext = CurTime() + 2
					if owner.Notify then owner:Notify("They don't need a bandage", 2) end
				end
				return
			end
			self:StartMinigame(2)
		end
		return
	end

	--self:SetHolding(math.min(self:GetHolding() + 9, 100))
	if SERVER then
		if IsValid(self:GetNWEntity("fakeGun")) then return end
		local ent = hg.eyeTrace(self:GetOwner()).Entity
		self.healbuddy = ent
		if !IsValid(self.healbuddy) then return end
		if hg.GetCurrentCharacter(self.healbuddy) == hg.GetCurrentCharacter(self:GetOwner()) then return end
		local done = self:Heal(self.healbuddy, self.mode)
		if(done and self.PostHeal)then
			self:PostHeal(self.healbuddy, self.mode)
		end		

		if self.net_cooldown2 < CurTime() then
			self:SetNetVar("modeValues",self.modeValues)
			--self.net_cooldown2 = CurTime() + 0.1 * game.GetTimeScale()
		end
	end
end

if SERVER then
	util.AddNetworkString("select_mode")
else
	net.Receive("select_mode",function()
		net.ReadEntity().mode = net.ReadInt(4)
	end)
end

function SWEP:Reload()
	if SERVER and self:GetOwner():KeyPressed(IN_RELOAD) and #self.modeValuesdef > 1 then
		self.mode = ((self.mode + 1) > self.modes) and 1 or (self.mode + 1)
		--self:GetOwner():ChatPrint("You have chosen the " .. self.modeNames[self.mode] .. " mode")
		net.Start("select_mode")
		net.WriteEntity(self)
		net.WriteInt(self.mode,4)
		net.Broadcast()
	end
end
if CLIENT then
	hook.Add("OnNetVarSet","bandage-net-var",function(index,key,var)
		if key == "modeValues" then
			local ent = Entity(index)

			ent.modeValues = var
		end
	end)
end

local function PhysCallback(ent, data)
	if data.DeltaTime < 0.2 then return end
	ent:EmitSound(Sound(ent.FallSnd))
end

local ents_Create, gamemod, clr_garbage = ents.Create, engine.ActiveGamemode(), Color(200, 200, 200)
local gibRemoveTime = 60
function SWEP:SpawnGarbage(mdl_custom, skin_custom, snd_custom, clr_custom, bgs_custom)
	if CLIENT then return end

	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	local boneid
	if IsValid(owner) then
		if owner:IsPlayer() then
			local chr = hg.GetCurrentCharacter(owner)
			boneid = chr:LookupBone(((owner.organism and owner.organism.rarmamputated) or (owner.zmanipstart ~= nil and owner.zmanipseq == "interact" and not owner.organism.larmamputated)) and "ValveBiped.Bip01_L_Hand" or "ValveBiped.Bip01_R_Hand")
		else
			boneid = owner:LookupBone("ValveBiped.Bip01_R_Hand") or 1
		end
	end

	if not boneid then return end
	local matrix = owner:GetBoneMatrix(boneid)
	if not matrix then return end

	local ent = ents_Create("prop_physics")
	ent:SetModel(Model((mdl_custom and mdl_custom ~= "" and mdl_custom ~= nil and isstring(mdl_custom)) and mdl_custom or self.WorldModel))

	if skin_custom and skin_custom ~= nil and isnumber(skin_custom) then
		ent:SetSkin(skin_custom or 0)
	end

	ent:SetPos(matrix:GetTranslation())
	ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	ent:SetAngles(AngleRand(-180, 180))
	ent:Activate()
	ent:Spawn()
	ent:SetOwner(owner)
	if snd_custom or self.FallSnd then
		ent.FallSnd = Sound((snd_custom and snd_custom ~= nil) and snd_custom or self.FallSnd)
	end

	if clr_custom and clr_custom ~= nil and IsColor(clr_custom) then
		ent:SetColor(clr_custom)
	else
		ent:SetColor(clr_garbage)
	end

	if bgs_custom and bgs_custom ~= nil and isstring(bgs_custom) then
		ent:SetBodyGroups(bgs_custom)
	end

	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:SetVelocity(self:GetVelocity() + (owner:GetAimVector() * 200) + VectorRand(-50, 50))
		phys:AddAngleVelocity(VectorRand(-100, 100))
	end

	ent:AddCallback("PhysicsCollide", PhysCallback)

	if zb.CROUND and zb.CROUND ~= "hmcd" or gamemod == "sandbox" then
		ent:DrawShadow(false)
		ent:SetModelScale(0.5, gibRemoveTime)
		SafeRemoveEntityDelayed(ent, gibRemoveTime)
	end
end

-- WoundTBL = {dmgBlood / 2, localPos, localAng, bone, time}
SWEP.ShouldDeleteOnFullUse = true
if SERVER then
	-- Apply part of the current bandage roll to the largest wound. Used by
	-- the wrapping minigame so the roll count visibly drops while the player
	-- is still dragging, not only when the circle is completed.
	function SWEP:BandageTick(ent, amount, bone)
		if self.modeValues[1] <= 0 or not IsValid(ent) or not ent.organism then return false end
		if not isstring(bone) or bone == "" then bone = nil end
		local remaining = self.modeValues[1]
		local spend = math.min(amount, remaining)
		if spend <= 0 then return false end

		-- Give Bandage() only the chunk being applied. If the aimed bone has
		-- no wound, it leaves the chunk unused; previously the code still
		-- consumed the roll, so the counter drained while nothing was wrapped.
		self.modeValues[1] = spend
		local done = self:Bandage(ent, bone)
		local leftover = math.max(self.modeValues[1] or 0, 0)
		local used = math.max(spend - leftover, 0)
		self.modeValues[1] = math.max(remaining - used, 0)
		self:SetNetVar("modeValues", self.modeValues)
		return done, used
	end

	function SWEP:Bandage(ent, bone)
		local org = ent.organism
		local owner = self:GetOwner()
		if not org then return end
		
		-- Если растрелять труп а потом его взорвать гранатой, после перевязать - крашнет сервер why?
		if self.modeValues[1] <= 0 or not (#org.wounds > 0 or org.lleg == 1 or org.rleg == 1 or org.skull >= 0.6 or org.chest == 1 or org.rarm == 1 or org.larm == 1) then return end
		table.sort(org.wounds, function(a, b) return a[1] > b[1] end)
		
		local done = false
		local bandaged = false
		
		if not bone then
			--print(#org.wounds)
			for i = 1, #org.wounds do
				if self.modeValues[1] > 0 and #org.wounds > 0 then
					local biggestWound = org.wounds[1][1]
					local healedWound = math.max(biggestWound - self.modeValues[1], 0)
					local woundHeal = self.modeValues[1] - (biggestWound - healedWound)-- * ((owner.Profession == "doctor") and 0.33 or 1)
					org.bleed = math.max(org.bleed - (biggestWound - healedWound), 0)
					org.wounds[1][1] = healedWound
					self.modeValues[1] = woundHeal > 0.1 and woundHeal or 0
					
					if (biggestWound - healedWound) > 0.1 then
						bandaged = true
					end

					local owner = self:GetOwner()
					if owner.Karma then
						--owner.Karma = math.Clamp(owner.Karma + 0.25,0,zb.MaxKarma)
					end
					ent.bandaged_limbs = ent.bandaged_limbs or {}
					local bone_name = org.wounds[1][4]
					if not ent.bandaged_limbs[bone_name] then
						ent.bandaged_limbs[bone_name] = true
						done = true
					end
					if org.wounds[1][1] == 0 then table.remove(org.wounds, 1) end
				end
			end
		else
			local bonewounds = {}
			
			for i, tbl in pairs(org.wounds) do
				if ent:GetBoneName(ent:LookupBone(tbl[4])) == bone then
					table.insert(bonewounds,i)
				end
			end
			
			for i = 1, #bonewounds do
				if self.modeValues[1] ~= 0 and #bonewounds > 0 then
					if org.wounds[bonewounds[1]] then
						local biggestWound = org.wounds[bonewounds[1]][1]
						local healedWound = math.max(biggestWound - self.modeValues[1], 0)
						local woundHeal = self.modeValues[1] - (biggestWound - healedWound)
						org.bleed = math.max(org.bleed - (biggestWound - healedWound), 0)
						org.wounds[bonewounds[1]][1] = healedWound
						self.modeValues[1] = woundHeal

						org.avgpain = math.max(org.avgpain - (biggestWound - healedWound) / 4, 0)

						if (biggestWound - healedWound) > 0.1 then
							bandaged = true
						end

						ent.bandaged_limbs = ent.bandaged_limbs or {}
						local bone_name = ent:GetBoneName(ent:LookupBone(org.wounds[bonewounds[1]][4]))
						
						if not ent.bandaged_limbs[bone_name] then
							ent.bandaged_limbs[bone_name] = true
							done = true
						end

						if org.wounds[bonewounds[1]][1] == 0 then table.remove(org.wounds, bonewounds[1]) end
					end
					table.remove(bonewounds, 1)
				end
			end
		end
		org.owner:SetNetVar("wounds",org.wounds)
		timer.Create("bandage_limbs"..ent:EntIndex(),0.1,1,function()
			ent:SetNetVar("bandaged_limbs",ent.bandaged_limbs)
			if ent:IsRagdoll() and hg.RagdollOwner(ent) and hg.RagdollOwner(ent):Alive() then
				hg.RagdollOwner(ent):SetNetVar("bandaged_limbs",ent.bandaged_limbs)
			end
		end)

		local doctor = hg.occs and hg.occs.Active(owner, "doctor")
		local who = (self:GetOwner() == org.owner) and "You" or (doctor and "A doctor" or "Someone")
		local mul = hg.occs and hg.occs.DoctorMedCost(owner) or 1
		local amt = 25 * mul
		if org.skull >= 0.6 and self.modeValues[1] >= amt then
			org.skull = 0.59
			self.modeValues[1] = self.modeValues[1] - amt
			org.bandagedskull = true
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if org.chest == 1 and self.modeValues[1] >= amt then
			org.chest = org.chest - 0.05
			self.modeValues[1] = self.modeValues[1] - amt
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if org.lleg == 1 and self.modeValues[1] >= amt and !org.llegamputated then
			org.lleg = org.lleg - 0.05
			self.modeValues[1] = self.modeValues[1] - amt
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if org.rleg == 1 and self.modeValues[1] >= amt and !org.rlegamputated then
			org.rleg = org.rleg - 0.05
			self.modeValues[1] = self.modeValues[1] - amt
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if org.rarm == 1 and self.modeValues[1] >= amt and !org.rarmamputated then
			org.rarm = org.rarm - 0.05
			self.modeValues[1] = self.modeValues[1] - amt
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if org.larm == 1 and self.modeValues[1] >= amt and !org.larmamputated then
			org.larm = org.larm - 0.05
			self.modeValues[1] = self.modeValues[1] - amt
			org.avgpain = math.max(org.avgpain - 7, 0)
			done = true
		end

		if done then
			owner:EmitSound("snd_jack_hmcd_bandage.wav", 60, math.random(95, 105))

			if self.poisoned2 then
				org.poison4 = CurTime()

				self.poisoned2 = nil
			end
		end

		return done
	end

	function SWEP:Heal(ent, mode, bone)
		if ent:IsNPC() then
			self:NPCHeal(ent, 0.15, "snd_jack_hmcd_bandage.wav")
		end

		local org = ent.organism
		if not org then return end
	
		local owner = self:GetOwner()
		if ent == hg.GetCurrentCharacter(owner) and hg_healanims:GetBool() then
			self:SetHolding(math.min(self:GetHolding() + 10, 100))

			if self:GetHolding() < 100 then return end
		end

		local done = self:Bandage(ent, bone)
		if self.modeValues[1] <= 0 and self.ShouldDeleteOnFullUse then
			owner:SelectWeapon("weapon_hands_sh")
			self:Remove()
		end
		
		return done
	end
	
	function SWEP:PostHeal(ent, mode)
		local org = ent.organism
		
		if(org and IsValid(org.owner))then
			local organism_owner = org.owner
			
			if(organism_owner.SubRole == "traitor_chemist")then
				if(self.FoodModelsKCNNeutralizers and self.FoodModelsKCNNeutralizers[self:GetModel()])then
					self.ConsumePoisoned_KCN = math.max(self.ConsumePoisoned_KCN or 0 - self.FoodModelsKCNNeutralizers[self:GetModel()], 0)
				end
				
				if((self.ConsumePoisoned_KCN or 0) > 0)then
					local ply_kcn_accumulated = AddChemicalToPlayer(organism_owner, "KCN", 50 * (self.ConsumePoisoned_KCN or 0))
					
					if(ply_kcn_accumulated > 100)then
						self:PoisonKCNOrganism(org)
					end
					
					MODE.NetworkChemicalResistanceOfPlayer(organism_owner)
					
					organism_owner.PassiveAbility_ChemicalAccumulation_NextNetworkTime = CurTime() + 1
				end
			else
				if(self.FoodModelsKCNNeutralizers and self.FoodModelsKCNNeutralizers[self:GetModel()])then
					self.ConsumePoisoned_KCN = math.max(self.ConsumePoisoned_KCN or 0 - self.FoodModelsKCNNeutralizers[self:GetModel()], 0)
				end
				
				if((self.ConsumePoisoned_KCN or 0) > 0)then
					self:PoisonKCNOrganism(org)
				end
			end
		end
	end
	
	function SWEP:PoisonKCNOrganism(org)
		if(org and self.ConsumePoisoned_KCN)then
			org.Poison_KCN = org.Poison_KCN or {}
			org.Poison_KCN.StartTime = org.Poison_KCN.StartTime or CurTime()
			org.Poison_KCN.Potency = (org.Poison_KCN.Potency or 0) + self.ConsumePoisoned_KCN
			self.ConsumePoisoned_KCN = nil
		end
	end

	function SWEP:SetFakeGun(ent)
		self:SetNWEntity("fakeGun", ent)
		self.fakeGun = ent
	end

	function SWEP:RemoveFake()
		if not IsValid(self.fakeGun) then return end
		self.fakeGun:Remove()
		self:SetFakeGun()
	end

	local function GetPhysBoneNum(ent,string)
		if not IsValid(ent) then return 7 end
		return ent:TranslateBoneToPhysBone(ent:LookupBone(string))
	end
	
	function SWEP:CreateFake(ragdoll)
		if IsValid(self:GetNWEntity("fakeGun")) then return end
		local ent = ents.Create("prop_physics")
		local physbonelh = GetPhysBoneNum(ragdoll,"ValveBiped.Bip01_L_Hand")
		local physbonerh = GetPhysBoneNum(ragdoll,"ValveBiped.Bip01_R_Hand")
		local lh = ragdoll:GetPhysicsObjectNum(physbonelh)
		local rh = ragdoll:GetPhysicsObjectNum(physbonerh)
		--rh:SetPos(rh:GetPos() + self:GetOwner():EyeAngles():Forward() * 20)
		--rh:SetAngles(self:GetOwner():EyeAngles() + Angle(0, 0, -90))
		--lh:SetPos(rh:GetPos())
		ent:SetModel(self.WorldModel)
		ent:SetPos(rh:GetPos())
		ent:SetAngles(rh:GetAngles() + Angle(0, 0, 180))
		ent:Spawn()
		ent:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		ent:SetOwner(ragdoll)
		ent:GetPhysicsObject():SetMass(0)
		ent:SetModel(self.Model or self.WorldModel)
		ent:SetNoDraw(true)
		ent.dontPickup = true
		ent.fakeOwner = self
		ragdoll:DeleteOnRemove(ent)
		ragdoll.fakeGun = ent
		if IsValid(ragdoll.ConsRH) then ragdoll.ConsRH:Remove() end
		self:SetFakeGun(ent)
		ent:CallOnRemove("homigrad-swep", self.RemoveFake, self)
		local vec = Vector(0, 0, 0)
		vec:Set(self.RHandPos or vector_origin)
		vec:Rotate(ent:GetAngles())
		--rh:SetPos(ent:GetPos() + vec)
		constraint.Weld( ragdoll, ent, physbonerh, 0, 0, false, false )
	end

	function SWEP:RagdollFunc(pos, angles, ragdoll)
		local physbonelh = GetPhysBoneNum(ragdoll,"ValveBiped.Bip01_L_Hand")
		local physbonerh = GetPhysBoneNum(ragdoll,"ValveBiped.Bip01_R_Hand")
		shadowControl = shadowControl or hg.ShadowControl
		local fakeGun = ragdoll.fakeGun
		pos:Add(angles:Forward() * 20)
		--shadowControl(fakeGun, 0, 0.001, angles, 100, 90, pos, 1000, 900)
		angles:RotateAroundAxis(angles:Forward(), 180)
		shadowControl(ragdoll, 7, 0.001, angles, 500, 30, pos, 500, 50)
	end
end


hg.TourniquetGuys = hg.TourniquetGuys or {}

if SERVER then
	util.AddNetworkString("send_tourniquets")
	local tourniqet_bones = {
		["ValveBiped.Bip01_L_UpperArm"] = {
			["ValveBiped.Bip01_L_Forearm"] = true,
			["ValveBiped.Bip01_L_Hand"] = true
		},
		["ValveBiped.Bip01_L_Forearm"] = {
			["ValveBiped.Bip01_L_Hand"] = true
		},

		["ValveBiped.Bip01_R_UpperArm"] = {
			["ValveBiped.Bip01_R_Forearm"] = true,
			["ValveBiped.Bip01_R_Hand"] = true
		},
		["ValveBiped.Bip01_R_Forearm"] = {
			["ValveBiped.Bip01_R_Hand"] = true
		},

		["ValveBiped.Bip01_L_Thigh"] = {
			["ValveBiped.Bip01_L_Calf"] = true,
			["ValveBiped.Bip01_L_Foot"] = true
		},
		["ValveBiped.Bip01_L_Calf"] = {
			["ValveBiped.Bip01_L_Foot"] = true
		},
		["ValveBiped.Bip01_L_Foot"] = {
			["ValveBiped.Bip01_L_Calf"] = true
		},

		["ValveBiped.Bip01_R_Thigh"] = {
			["ValveBiped.Bip01_R_Calf"] = true,
			["ValveBiped.Bip01_R_Foot"] = true
		},
		["ValveBiped.Bip01_R_Calf"] = {
			["ValveBiped.Bip01_R_Foot"] = true
		},
		["ValveBiped.Bip01_R_Foot"] = {
			["ValveBiped.Bip01_R_Calf"] = true
		},
	}
	-- arterial wounds store either a bone name (string) or a bone index
	-- (number), and a bone missing from the target's model makes LookupBone
	-- return nil, which crashed GetBoneName
	local function woundBoneName(ent, bone)
		if isstring(bone) then
			local idx = ent:LookupBone(bone)
			return idx and ent:GetBoneName(idx) or nil
		end
		if isnumber(bone) then
			return ent:GetBoneName(bone)
		end
		return nil
	end
	function SWEP:Tourniquet(ent, bone)
		local org = ent.organism
		if not org then return end
		if #org.arterialwounds > 0 then
			local ent = org.isPly and org.owner or ent
			ent.tourniquets = ent.tourniquets or {}

			local pw
			local bonewounds = {}
			if not bone then
				for i,wound in pairs(org.arterialwounds) do
					if wound[7] != "arteria" then 
						pw = i 
						for i1,tbl in pairs(org.wounds) do
							local bonename = woundBoneName(ent, tbl[4])
							if not bonename then continue end
							local sec_bonename = woundBoneName(ent, wound[4])
							--print(1,bonename,sec_bonename)
							if bonename == sec_bonename or (tourniqet_bones[sec_bonename] and tourniqet_bones[sec_bonename][bonename]) then
								--print(2,bonename,sec_bonename)
								table.insert(bonewounds,i1)
							end
						end
						--PrintTable(bonewounds)
					break end
				end
				
			else
				for i,wound in pairs(org.arterialwounds) do
					if woundBoneName(ent, wound[4]) == bone then pw = i break end
				end
				for i,tbl in pairs(org.wounds) do
					local bonename = woundBoneName(ent, tbl[4])
					if not bonename then continue end
					if bonename == bone or (tourniqet_bones[bone] and tourniqet_bones[bone][bonename]) then
						table.insert(bonewounds,i)
					end
				end
			end		
			if not pw and bone then
				-- The wound may be stored on a neighbouring bone (a wrist
				-- wound is on the Forearm while the bandage was aimed at the
				-- Hand). Prefer the related same-side bone before falling
				-- back to a random wound.
				for i, wound in pairs(org.arterialwounds) do
					local b = woundBoneName(ent, wound[4])
					if b and ((tourniqet_bones[b] and tourniqet_bones[b][bone])
						or (tourniqet_bones[bone] and tourniqet_bones[bone][b])) then
						pw = i
						break
					end
				end
			end
			if not pw and bone then
				-- Last resort: nearest arterial wound to the aimed bone,
				-- instead of picking a random arm.
				local targetId = ent:LookupBone(bone)
				local targetPos = targetId and ent:GetBonePosition(targetId)
				if targetPos then
					local best
					for i, wound in pairs(org.arterialwounds) do
						local b = woundBoneName(ent, wound[4])
						local bid = b and ent:LookupBone(b)
						local p = bid and ent:GetBonePosition(bid)
						if p then
							local d = p:DistToSqr(targetPos)
							if not best or d < best then best, pw = d, i end
						end
					end
				end
			end
			pw = pw or math.random(#org.arterialwounds)

			local wound = org.arterialwounds[pw]
			if not wound then return false end
			
			ent.tourniquets[#ent.tourniquets + 1] = {wound[2], wound[3], wound[4], wound[7]}
			org[wound[7]] = 0

			if wound[7] == "arteria" then org.o2.regen = 0 end

			table.remove(org.arterialwounds,pw)

			org.owner:SetNetVar("arterialwounds",org.arterialwounds)

			for i = 1, #bonewounds do
				if org.wounds[bonewounds[i]] then
					--print(org.wounds[bonewounds[i]], bonewounds[i])
					org.wounds[bonewounds[i]][1] = 0
				end
			end
			for i = 1, #bonewounds do
				if org.wounds[bonewounds[i]] then
					table.remove(org.wounds, bonewounds[i])
				end
			end

			org.owner:SetNetVar("wounds",org.wounds)

			ent:SetNetVar("Tourniquets",ent.tourniquets)
			if IsValid(ent.FakeRagdoll) then
				ent.FakeRagdoll:SetNetVar("Tourniquets",ent.tourniquets)
			end
			
			if not table.HasValue(hg.TourniquetGuys,ent) then
				table.insert(hg.TourniquetGuys,ent)
			end

			for i,ent in ipairs(hg.TourniquetGuys) do
				if not IsValid(ent) or not ent.tourniquets or table.IsEmpty(ent.tourniquets) then table.remove(hg.TourniquetGuys,i) end
			end

			SetNetVar("TourniquetGuys",hg.TourniquetGuys)

			self:GetOwner():EmitSound("snd_jack_hmcd_bandage.wav", 65, math.random(95, 105))
			return true
		end
	end

	hook.Add("Player Spawn", "remove-tourniquets", function(ply)
		if OverrideSpawn then return end
		ply:SetNetVar("Tourniquets",{})
		ply.tourniquets = {}
	end)

	hook.Add("Player_Death", "remove-tourniquetshuy", function(ply)
		if IsValid(ply.FakeRagdoll) then
			ply.FakeRagdoll.tourniquets = table.Copy(ply.tourniquets)
			ply.FakeRagdoll:SetNetVar("Tourniquets",ply.FakeRagdoll.tourniquets)
		end
		ply:SetNetVar("Tourniquets",{})
		ply.tourniquets = {}
	end)

	hook.Add("Player Spawn", "remove-bandages", function(ply)
		if OverrideSpawn then return end
		ply:SetNetVar("bandaged_limbs",{})
		ply.bandaged_limbs = {}
	end)

	hook.Add("Player_Death", "remove-bandageshuy", function(ply)
		if IsValid(ply.FakeRagdoll) then
			ply.FakeRagdoll.bandaged_limbs = table.Copy(ply.bandaged_limbs)
			ply.FakeRagdoll:SetNetVar("bandaged_limbs",ply:GetNetVar("bandaged_limbs",ply.FakeRagdoll.bandaged_limbs))
		end
		ply:SetNetVar("bandaged_limbs",{})
		ply.bandaged_limbs = {}
	end)
	

	hook.Add("Fake", "rtourniquetsss", function(ply,ragdoll)
		if not IsValid(ragdoll) then return end	
		
		ragdoll.tourniquets = table.Copy(ply.tourniquets)
		ply:SetNetVar("Tourniquets",ply.tourniquets)
		ragdoll:SetNetVar("Tourniquets",ragdoll.tourniquets)
	end)

	hook.Add("Fake", "bandages-setfake", function(ply,ragdoll)
		if not IsValid(ragdoll) then return end	
		
		ragdoll.bandaged_limbs = table.Copy(ply.bandaged_limbs)
		ply:SetNetVar("bandaged_limbs",ply.bandaged_limbs)
		ragdoll:SetNetVar("bandaged_limbs",ragdoll.bandaged_limbs)
	end)
	
else
	local boneScale = {
		["ValveBiped.Bip01_Head1"] = 1,
		["ValveBiped.Bip01_Neck1"] = 0.8,
		["ValveBiped.Bip01_L_UpperArm"] = 0.9,
		["ValveBiped.Bip01_L_Forearm"] = 0.8,
		["ValveBiped.Bip01_R_UpperArm"] = 0.9,
		["ValveBiped.Bip01_R_Forearm"] = 0.8,
		["ValveBiped.Bip01_L_Thigh"] = 1.4,
		["ValveBiped.Bip01_L_Calf"] = 1.1,
		["ValveBiped.Bip01_R_Thigh"] = 1.2,
		["ValveBiped.Bip01_R_Calf"] = 1.2,
	}

	local boneOffset = {
		["ValveBiped.Bip01_Neck1"] = {Vector(0, -1.5, -2), Angle(90, 90, 90)},
		["ValveBiped.Bip01_L_UpperArm"] = {Vector(5, -0.5, -3.2), Angle(90, 90, 90)},
		["ValveBiped.Bip01_L_Forearm"] = {Vector(5, -0.1, -2.8), Angle(90, 90, 90)},
		["ValveBiped.Bip01_R_UpperArm"] = {Vector(7, -0.1, -1.5), Angle(90, 90, 90)},
		["ValveBiped.Bip01_R_Forearm"] = {Vector(5, -0.2, -1.5), Angle(90, 90, 90)},
		["ValveBiped.Bip01_L_Thigh"] = {Vector(13, 0, -4.2), Angle(90, -90, 90)},
		["ValveBiped.Bip01_L_Calf"] = {Vector(5, 0.2, -3.2), Angle(90, -90, 90)},
		["ValveBiped.Bip01_R_Thigh"] = {Vector(13, -0.3, -2.6), Angle(90, -90, 90)},
		["ValveBiped.Bip01_R_Calf"] = {Vector(5, 0.3, -3.1), Angle(90, -90, 90)},
	}

	local function remove_tourniquets(ent)
		if not ent.tourniquetsM then return end
		
		for i,model in pairs(ent.tourniquetsM) do
			if IsValid(model) then
				model:Remove()
				ent.tourniquetsM[i] = nil
			end
		end
	end

	hook.Add("OnNetVarSet","tourniquetnisser",function(index, key, var)
		if not IsValid(Entity(index)) then return end
		if key == "Tourniquets" then
			local ent = Entity(index)
			
			remove_tourniquets(ent)
			
			ent.tourniquets = var
			
			ent:CallOnRemove("remove_tourniquets",function()
				remove_tourniquets(ent)
			end)
		end
	end)

	hook.Add("Fake","gsdgsdgsdgsdsdgTURNIKET",function(ply,ragdoll)
		remove_tourniquets(ply)
		if IsValid(ragdoll) then
			remove_tourniquets(ragdoll)
		end
	end)

	hook.Add("Player_Death","huyhuyhuyFuckyou",function(ply)
		remove_tourniquets(ply)
	end)

	--hook.Add("PostDrawPlayerRagdoll", "draw_tourniquets", function(ent,ply)
	function hg.RenderTourniquets(ent, ply)
		if !ply.tourniquets or !next(ply.tourniquets) then return end
		for i, wound in ipairs(ply.tourniquets) do
			ply.tourniquetsM = ply.tourniquetsM or {}
			ply.tourniquetsM[i] = IsValid(ply.tourniquetsM[i]) and ply.tourniquetsM[i] or ClientsideModel("models/tourniquet/tourniquet_put.mdl")
			local model = ply.tourniquetsM[i]
			model:SetNoDraw(true)

			if not IsValid(model) then return end
			
			local matrix = ent:GetBoneMatrix(ent:LookupBone(wound[3]))
			if not matrix then
				model:SetNoDraw(true)
				return
			end
			
			local bonePos, boneAng = matrix:GetTranslation(), matrix:GetAngles()
			
			local tourniquetOffset = -wound[1]:GetNegated()
			tourniquetOffset[2] = 0
			tourniquetOffset[3] = 0
			tourniquetOffset[1] = 0

			if not boneOffset[ent:GetBoneName(ent:LookupBone(wound[3]))] then continue end

			-- Wrist arteries sit at the distal forearm: move the tourniquet a
			-- little toward the hand. Other arm arteries keep the old spot.
			local wristAdd = (wound[4] == "lwristartery" or wound[4] == "rwristartery")
				and Vector(6, 0, 0) or vector_origin
			-- Fibular/ankle arteries sit at the distal calf: put the strap on
			-- the lower lower leg, just above the ankle.
			local fibularAdd = (wound[4] == "lfibularartery" or wound[4] == "rfibularartery")
				and Vector(3, 0, 0) or vector_origin
			local offset = boneOffset[ent:GetBoneName(ent:LookupBone(wound[3]))][1] + tourniquetOffset + wristAdd + fibularAdd
			local offset2 = boneOffset[ent:GetBoneName(ent:LookupBone(wound[3]))][2]
			local pos, ang = LocalToWorld(offset, offset2, bonePos, boneAng)
			model:SetRenderOrigin(pos)
			model:SetRenderAngles(ang)
			model:SetModelScale(boneScale[ent:GetBoneName(ent:LookupBone(wound[3]))])
			model:SetupBones()
			model:DrawModel()
		end
	end
	--end)

	

	function remove_bandages(ent)
		if IsValid(ent.bandagesModel) then
			ent.bandagesModel:Remove()
		end
		ent.bandagesModel = nil
	end

	hook.Add("OnNetVarSet","bandage_netvar",function(index, key, var)
		if key == "bandaged_limbs" then
			local ent = Entity(index)
	
			if IsValid(ent) then
	
				remove_bandages(ent)
	
				ent.bandaged_limbs = var
	
				ent:CallOnRemove("remove_bandages",function()
					remove_bandages(ent)
				end)
			end
		end
	end)

	local BadagesModelMale = "models/distac/newbandage.mdl"
	local BadagesModelFemale = "models/distac/newbandage_f.mdl"
	local BodyGroupsMale = {
		["ValveBiped.Bip01_Pelvis"] = "belly",
		["ValveBiped.Bip01_Spine"] = "groin",
		["ValveBiped.Bip01_Spine1"] = "belly",
		["ValveBiped.Bip01_Spine2"] = "Chest",
		["ValveBiped.Bip01_L_UpperArm"] = "HandUpLeft",
		["ValveBiped.Bip01_L_Forearm"] = "HandDownLeft",
		["ValveBiped.Bip01_L_Hand"] = "HandLeft",
		["ValveBiped.Bip01_R_UpperArm"] = "HandUpRight",
		["ValveBiped.Bip01_R_Forearm"] = "HandDownRight",
		["ValveBiped.Bip01_R_Hand"] = "HandRight",
		["ValveBiped.Bip01_L_Thigh"] = "LegUpLeft",
		["ValveBiped.Bip01_L_Calf"] = "LegDownLeft",
		["ValveBiped.Bip01_R_Thigh"] = "LegUpRught",
		["ValveBiped.Bip01_R_Calf"] = "LegDownRught",
	}

	local BodyGroupsFemale = {
		["ValveBiped.Bip01_Pelvis"] = "belly-f",
		["ValveBiped.Bip01_Spine"] = "groin-f",
		["ValveBiped.Bip01_Spine1"] = "belly-f",
		["ValveBiped.Bip01_Spine2"] = "Chest-f",
		["ValveBiped.Bip01_L_UpperArm"] = "HandUpLeft-f",
		["ValveBiped.Bip01_L_Forearm"] = "HandDownLeft-f",
		["ValveBiped.Bip01_L_Hand"] = "HandLeft-f",
		["ValveBiped.Bip01_R_UpperArm"] = "HandUpRight-f",
		["ValveBiped.Bip01_R_Forearm"] = "HandDownRight-f",
		["ValveBiped.Bip01_R_Hand"] = "HandRight-f",
		["ValveBiped.Bip01_L_Thigh"] = "LegUpLeft-f",
		["ValveBiped.Bip01_L_Calf"] = "LegDownLeft-f",
		["ValveBiped.Bip01_R_Thigh"] = "LegUpRught-f",
		["ValveBiped.Bip01_R_Calf"] = "LegDownRught-f",
	}

	--hook.Add("PostDrawPlayerRagdoll", "draw_bandages", function(ent,ply)
	function hg.RenderBandages(ent, ply)
		--PrintTable(ent.bandaged_limbs)
		-- Fractured: head / neck / foot wraps the bodygroup model has no groups
		-- for (cl_bandage_wraps.lua). Before the early return so its local test
		-- mode works without real bandages.
		if hg.DrawBandageWraps then hg.DrawBandageWraps(ent, ent.bandaged_limbs) end
		if not ent.bandaged_limbs then return end
		if !next(ent.bandaged_limbs) then return end
		if not IsValid( ent.bandagesModel ) then
			ent.bandagesModel = (ThatPlyIsFemale(ent) and ClientsideModel(BadagesModelFemale) or ClientsideModel(BadagesModelMale))
			local model = ent.bandagesModel
			ent:CallOnRemove("removebandages",function()
				if IsValid(model) then
					model:Remove()
					model = nil
				end
			end)
		end
		
		local model = ent.bandagesModel
		model:SetNoDraw(true)
		model:SetPos(ent:GetPos() + vector_up * 1)
		model:SetParent(ent)
		model:AddEffects(EF_BONEMERGE)
		local dontmakehands = false
		if !hg.Appearance.FuckYouModels[1][ent:GetModel()] and !hg.Appearance.FuckYouModels[2][ent:GetModel()] then dontmakehands = true end
		
		-- Re-apply every view, not only the first one. A player who gets a
		-- second limb wrapped after the model was created used to keep the
		-- first bodygroup set forever: the wrap appeared on the wrong limb (or
		-- not at all) even though the wound itself was bandaged.
		for k, v in pairs(ent.bandaged_limbs) do
			if dontmakehands and (k == "ValveBiped.Bip01_L_Hand" or k == "ValveBiped.Bip01_R_Hand") then continue end -- ez
			local group = ThatPlyIsFemale(ent) and BodyGroupsFemale[k] or BodyGroupsMale[k]
			local id = group and model:FindBodygroupByName(group)
			if id and id >= 0 then model:SetBodygroup(id, 1) end
		end

		for k, v in pairs(hg.amputatedlimbs2) do
			local children = hg.get_children(ent, k)
			table.insert(children, k)

			for k2, v2 in ipairs(children) do
				if ent.bandaged_limbs[v2] and ent.organism and ent.organism[hg.amputatedlimbs2[v2].."amputated"] then
					local group = ThatPlyIsFemale(ent) and BodyGroupsFemale[v2] or BodyGroupsMale[v2]
					local id = group and model:FindBodygroupByName(group)
					if id and id >= 0 then model:SetBodygroup(id, 0) end
				end
			end
		end

		model.BodygroupsApplied = true
		model:DrawModel()
	end
	--end)
end

function SWEP:IsLocal()
	return CLIENT and self:GetOwner() == LocalPlayer()
end

function SWEP:Holster(wep)
	if not IsValid(wep) or wep == self then return true end

	if SERVER or CLIENT and self:IsLocal() then
		self:EmitSound(self.HolsterSnd,50)
	end

	return true
end

function SWEP:NPCHeal(npc, mul, snd)
	if not npc then
		npc = self:GetOwner()
	end

	if npc:IsNPC() then
		self:SetHold("melee")
		if not mul then
			mul = 0.3
		end
		npc:SetHealth(math.Clamp(npc:Health() + (npc:GetMaxHealth() * 1 * mul), 0, npc:GetMaxHealth() * math.Clamp(2 * mul, 2, 100)))
		npc:EmitSound(snd or "snd_jack_hmcd_bandage.wav", 75, math.random(95, 105))

		if SERVER then
			self:Remove()
		end
	end
end

function SWEP:OwnerChanged()
	local owner = self:GetOwner()
	if IsValid(owner) and owner:IsNPC() then
		self:NPCHeal(owner, 0.15, "snd_jack_hmcd_bandage.wav")
	end
end

function SWEP:Deploy()
	if SERVER or CLIENT and self:IsLocal() then
		self:EmitSound(self.DeploySnd, 50, math.random(90, 110))
	end

	if self.DeployAdd then self:DeployAdd() end

	return true
end

function SWEP:CanBePickedUpByNPCs()
	return true
end

function SWEP:GetNPCRestTimes()
	return 0.1, 0.1
end

-- Minigame Implementation
-- How much there is to dress on that part of the body, and how many times the
-- bandage has to go round for it. The client draws from this, the server times it.
local WRAP_SPEED = 170 -- degrees a second, the most the hands manage
local function WrapLoad(org, bone)
	local on, all = 0, 0
	for _, w in ipairs(org.wounds or {}) do
		local n = math.max(tonumber(w[1]) or 0, 0)
		all = all + n
		if w[4] == bone then on = on + n end
	end
	for _, w in ipairs(org.arterialwounds or {}) do
		local n = math.max(tonumber(w[1]) or 0, 0) * 0.7
		all = all + n
		if w[4] == bone then on = on + n end
	end
	return bone and on or all
end
local function WrapTurns(load) return math.Clamp(math.ceil(load / 6), 1, 7) end

if CLIENT then
	local matOuter = Material("vgui/bandageouter.png")
	local matRoll = Material("vgui/bandageroll.png")

	local function WoundWorldPos(ent, wound)
		local bone = wound[4]
		local id = isstring(bone) and ent:LookupBone(bone) or bone
		if not id or id < 0 then return end
		local mat = ent:GetBoneMatrix(id)
		if not mat or not wound[2] then return end
		return LocalToWorld(wound[2], wound[3] or angle_zero, mat:GetTranslation(), mat:GetAngles())
	end

	-- Pick the wound the player is actually aiming at. The old minigame sent
	-- no bone at all, so the server healed the biggest wound and drew the wrap
	-- on a different limb than the one under the cursor.
	local function PickBandageBone(ent, org, hitPos)
		if not IsValid(ent) or not org then return end
		local best, bestD, tallest
		for _, wound in ipairs(org.wounds or {}) do
			local bone = wound[4]
			if isstring(bone) and not ent:LookupBone(bone) then continue end
			local pos = WoundWorldPos(ent, wound)
			if not tallest and pos then tallest = bone end
			if pos and hitPos then
				local d = pos:DistToSqr(hitPos)
				if not bestD or d < bestD then
					bestD, best = d, bone
				end
			end
		end
		return best or tallest
	end

	-- bandaging sounds (all from the fractured content addon)
	local SND_RUSTLE = {}
	for i = 1, 8 do SND_RUSTLE[i] = "fzk/cloth_movement_sneak_0" .. i .. ".wav" end
	local SND_FUMBLE = {}
	for i = 1, 5 do SND_FUMBLE[i] = "fzk/me_cloth_sidestep" .. i .. ".wav" end
	local SND_PULL = { "ground_control/player/bandage1.mp3", "ground_control/player/bandage2.mp3", "ground_control/player/bandage3.mp3" }
	local SND_UNROLL = "weapons/nmrih/items/medkit/tape_unravel_01.wav"
	local SND_SNIP = { "weapons/nmrih/items/medkit/scissors_snip_01.wav", "weapons/nmrih/items/medkit/scissors_snip_02.wav", "weapons/nmrih/items/medkit/scissors_snip_03.wav" }
	local SND_CLOTH = "snd_jack_hmcd_bandage.wav"

	local function BandSound(snd, vol, pitch)
		local lp = LocalPlayer()
		if not IsValid(lp) then return end
		lp:EmitSound(snd, 60, math.Clamp(pitch or 100, 60, 160), vol or 0.5, CHAN_AUTO)
	end

	local function PainBreath()
		local lp = LocalPlayer()
		local female = IsValid(lp) and string.find(string.lower(lp:GetModel() or ""), "female", 1, true)
		BandSound(female and "homigrad/player/female/female_hard_breathe1.wav"
			or ("homigrad/player/male/male_hard_breathe" .. math.random(1, 2) .. ".wav"), 0.4, math.random(96, 106))
	end

	function SWEP:StartMinigame(attackType)
		if self.MinigameActive then
			return
		end

		local lp = LocalPlayer()
		local trace = hg.eyeTrace(lp)
		local target = attackType == 1 and hg.GetCurrentCharacter(lp) or (trace and trace.Entity)
		if not IsValid(target) then return end
		local org = target.organism or nil
		if not org then return end
		self.MinigameBone = PickBandageBone(target, org, trace and trace.HitPos)
		local woundLoad = WrapLoad(org, self.MinigameBone)
		local turns = WrapTurns(woundLoad)
		local totalBandage = self.modeValues and self.modeValues[1] or 40
		self.MinigameTarget = target
		-- every turn is one layer of dressing; bigger wounds need more of them
		self.MinigameRequired = 360 * turns
		self.MinigameDrain = math.Clamp(woundLoad * 0.9, math.min(3, totalBandage), totalBandage)
		self.MinigameWound = math.Clamp(woundLoad / 40, 0, 1) ^ 0.7 -- 0 a scratch, 1 massive
		self.MinigameSeed = math.random(1, 900)
		self.MinigamePulseAt, self.MinigamePulseNext, self.MinigameStrain = nil, nil, 0
		net.Start("BandageMinigameStart")
			net.WriteEntity(self)
			net.WriteEntity(target)
			net.WriteUInt(turns, 3)
			net.WriteString(self.MinigameBone or "")
		net.SendToServer()
		self.MinigameTotalBandage = totalBandage
		self.MinigameDisplayLeft = totalBandage
		self.MinigameSentDrain = 0

		self.MinigameActive = true
		self.MinigameAttackType = attackType
		self.MinigameAngle = -90
		self.MinigameProgress = 0
		self.MinigameRollRot = 0
		self.MinigameLastMouseAngle = nil
		self.MinigameDragging = false
		self.MinigameSlipAt = nil
		self.MinigameOpenAt = nil
		self.MinigameLayersDone = 0
		self.MinigameSpeed = 0
		self.MinigameNextRollSnd = 0
		self.MinigamePending = 0
		self.MinigameShownFrac = 0
		BandSound(SND_UNROLL, 0.4, math.random(95, 105))

		gui.EnableScreenClicker(true)

		local hookName = "BandageMinigameSafety_" .. self:EntIndex()
		hook.Add("Think", hookName, function()
			if not IsValid(self) or not self.MinigameActive or self:GetOwner() ~= LocalPlayer() or LocalPlayer():GetActiveWeapon() ~= self then
				if IsValid(self) and self.StopMinigame then
					self:StopMinigame()
				else
					gui.EnableScreenClicker(false)
					hook.Remove("Think", hookName)
				end
			end
		end)
	end

	function SWEP:StopMinigame()
		self.MinigameActive = false
		self.MinigameDragging = false
		gui.EnableScreenClicker(false)
		hook.Remove("Think", "BandageMinigameSafety_" .. self:EntIndex())
	end

	function SWEP:MinigameThink()
		if not self.MinigameActive then return end

		if not IsValid(self) or self:GetOwner() ~= LocalPlayer() then
			self:StopMinigame()
			return
		end

		local cx, cy = ScrW() / 2, ScrH() / 2
		local size = ScreenScale(64)
		local rad = math.rad(self.MinigameAngle)
		local rollDist = size * 1.05 -- matches the drawn roll position
		local rx = cx + math.cos(rad) * rollDist
		local ry = cy + math.sin(rad) * rollDist

		local mx, my = input.GetCursorPos()
		local dist = math.sqrt((mx - rx)^2 + (my - ry)^2)
		local interactRadius = size * 0.45

		if input.IsMouseDown(MOUSE_LEFT) then
			if not self.MinigameDragging then
				if dist <= interactRadius then
					self.MinigameDragging = true
					self.MinigameLastMouseAngle = math.deg(math.atan2(my - cy, mx - cx))
				end
			end
		else
			self.MinigameDragging = false
			self.MinigameLastMouseAngle = nil
			self.MinigamePending = 0
		end

		-- pain makes the hands clumsy: the roll moves slower and can slip out
		local lorg = LocalPlayer().organism
		local painK = math.Clamp(((lorg and lorg.pain) or 0) / 100, 0, 1)
		self.MinigamePainK = painK
		-- Pain comes in waves. A heartbeat announces one, then for half a second the
		-- hands cramp: whoever keeps pulling through it loses the roll, whoever holds
		-- still for a moment keeps it.
		local now, dt = RealTime(), FrameTime()
		self.MinigameTremor = Lerp(1 - math.exp(-dt * 7), self.MinigameTremor or 0, painK)
		if painK > 0.15 and self.MinigameProgress > 20 then
			self.MinigamePulseNext = self.MinigamePulseNext or now + math.Rand(1, 2)
			if now >= self.MinigamePulseNext then
				self.MinigamePulseAt = now
				self.MinigamePulseNext = now + math.Rand(2, 3.4) * (1.35 - 0.6 * painK)
				BandSound("player/heartbeat1.wav", 0.35 + 0.4 * painK, math.random(96, 104))
			end
		end
		local wave = self.MinigamePulseAt and now - self.MinigamePulseAt or 9
		local cramp = wave > 0.42 and wave < 0.92
		if cramp and self.MinigameDragging then
			local hard = math.Clamp(((self.MinigameSpeed or 0) - 45) / 90, 0, 1)
			self.MinigameStrain = math.min((self.MinigameStrain or 0) + dt * hard * (2 + 2.4 * painK), 1)
		else
			self.MinigameStrain = math.max((self.MinigameStrain or 0) - dt * 2.5, 0)
		end
		if self.MinigameDragging and self.MinigameStrain >= 1 then
			self.MinigameStrain = 0
			self.MinigameDragging = false
			self.MinigameLastMouseAngle = nil
			self.MinigameSlipAt = now
			self.MinigamePending = 0
			self.MinigameRegrabAt = now + 0.35 + 0.4 * painK
			-- the last bit of the turn unravels
			local lapFloor = math.floor(self.MinigameProgress / 360) * 360
			local back = math.min(25 + 45 * painK, self.MinigameProgress - lapFloor)
			self.MinigameProgress = self.MinigameProgress - back
			self.MinigameAngle = self.MinigameAngle - back
			BandSound(SND_FUMBLE[math.random(#SND_FUMBLE)], 0.5, math.random(90, 105))
			if (self.MinigameNextBreath or 0) < now then
				self.MinigameNextBreath = now + 2.5
				timer.Simple(0.12, PainBreath)
			end
		end
		self.MinigameSpeed = (self.MinigameSpeed or 0) * math.exp(-dt * 9) -- it is raised again below while turning
		if self.MinigameRegrabAt and RealTime() < self.MinigameRegrabAt then
			self.MinigameDragging = false
		end

		if self.MinigameDragging then
			local angle = math.deg(math.atan2(my - cy, mx - cx))

			if self.MinigameLastMouseAngle then
				local delta = angle - self.MinigameLastMouseAngle
				if delta > 180 then delta = delta - 360 end
				if delta < -180 then delta = delta + 360 end

				-- fractured: smoother wrapping. The speed cap is per second (it
				-- was per frame, so it changed with the framerate) and mouse
				-- movement past the cap is buffered (up to 70 degrees) instead
				-- of thrown away, so the roll glides after the cursor.
				if delta > 0 then
					self.MinigamePending = math.min((self.MinigamePending or 0) + delta, 30)
				end
				local tremor = self.MinigameTremor or 0
				local drag = 1 - tremor * (0.38 + 0.17 * math.sin(now * 6.3) + 0.1 * math.sin(now * 15.1))
				local cap = WRAP_SPEED * FrameTime() * math.Clamp(drag, 0.3, 1)
				delta = math.min(self.MinigamePending or 0, cap)
				self.MinigamePending = (self.MinigamePending or 0) - delta

				if delta > 0 then
					-- A steady wrap is slower than the old free-spin. Bigger
					-- wounds also need more turns (see MinigameRequired).
					self.MinigameProgress = math.min(self.MinigameProgress + delta, self.MinigameRequired or 360)
					self.MinigameAngle = self.MinigameAngle + delta

					-- the roll visibly rolls along the track as it is dragged
					-- (rolling without slipping: spin = travel angle * radius ratio)
					local rollRadius = size * 0.45 / 2
					self.MinigameRollRot = ((self.MinigameRollRot or 0) + delta * (rollDist / rollRadius)) % 360

					-- visible bandage count drops while wrapping
					local frac = self.MinigameProgress / math.max(self.MinigameRequired or 360, 1)
					self.MinigameDisplayLeft = math.max((self.MinigameTotalBandage or 40) - (self.MinigameDrain or 0) * frac, 0)

					-- Send the consumed amount in small chunks so the server
					-- roll count and the wound healing are authoritative.
					local want = (self.MinigameDrain or 0) * frac
					if want - (self.MinigameSentDrain or 0) >= 0.5 then
						local amount = want - (self.MinigameSentDrain or 0)
						self.MinigameSentDrain = want
						net.Start("BandageMinigameTick")
							net.WriteEntity(self)
							net.WriteEntity(self.MinigameTarget or NULL)
							net.WriteFloat(amount)
							net.WriteString(self.MinigameBone or "")
						net.SendToServer()
					end

					-- cloth rustle: faster and higher the quicker the roll turns
					local speed = delta / math.max(FrameTime(), 0.001)
					self.MinigameSpeed = Lerp(0.3, self.MinigameSpeed or 0, speed)
					local sp = math.Clamp((self.MinigameSpeed or 0) / 260, 0, 1)
					if (self.MinigameNextRollSnd or 0) < RealTime() then
						self.MinigameNextRollSnd = RealTime() + Lerp(sp, 0.42, 0.16)
						self.MinigameRollN = (self.MinigameRollN or 0) + 1
						local pitch = 88 + sp * 22 + math.random(-6, 6)
						if self.MinigameRollN % 4 == 0 then
							BandSound(SND_CLOTH, 0.25 + sp * 0.15, pitch)
						else
							BandSound(SND_RUSTLE[math.random(#SND_RUSTLE)], 0.3 + sp * 0.25, pitch)
						end
					end

					-- a layer just went all the way round: pull it tight
					local layers = math.floor(self.MinigameProgress / 360)
					if layers > (self.MinigameLayersDone or 0) and self.MinigameProgress < (self.MinigameRequired or 360) then
						self.MinigameLayersDone = layers
						BandSound(SND_PULL[math.random(#SND_PULL)], 0.55, math.random(95, 108))
					end
				end
			end
			self.MinigameLastMouseAngle = angle
		end

		if self.MinigameProgress >= (self.MinigameRequired or 360) then
			self:FinishMinigame()
		end
	end

	function SWEP:FinishMinigame()
		BandSound(SND_PULL[math.random(#SND_PULL)], 0.6, math.random(92, 100))
		timer.Simple(0.18, function() BandSound(SND_SNIP[math.random(#SND_SNIP)], 0.5, math.random(96, 104)) end)
		net.Start("BandageMinigameComplete")
		net.WriteEntity(self)
		net.WriteInt(self.MinigameAttackType, 3)
		net.WriteEntity(self.MinigameTarget or NULL)
		net.WriteString(self.MinigameBone or "")
		net.SendToServer()
		self:StopMinigame()
	end

	function SWEP:DrawArc(cx, cy, radius, thickness, startAng, endAng, segs)
		local vertices = {}

		table.insert(vertices, { x = cx, y = cy })

		local range = endAng - startAng
		local numSegs = math.max(math.ceil(math.abs(range) / 10), 10)

		for i = 0, numSegs do
			local ang = math.rad(startAng + (i / numSegs) * range)
			table.insert(vertices, {
				x = cx + math.cos(ang) * radius,
				y = cy + math.sin(ang) * radius
			})
		end

		surface.DrawPoly(vertices)
	end

	local function BandFonts()
		local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
		local function mk(name, size, weight, italic)
			surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
		end
		mk("FracBand_Big", 58, 500)
		mk("FracBand_Mid", 26, 400, true)
		mk("FracBand_Label", 15, 600)
	end
	BandFonts()
	hook.Add("OnScreenSizeChanged", "FracBandage_Fonts", BandFonts)

	local gradMat = hg.GradMat("vgui/gradient-d")

	local discPoly = {}
	local function Disc(x, y, r)
		for i = 1, 56 do
			local a = math.pi * 2 * i / 56
			local v = discPoly[i]
			if not v then v = {} discPoly[i] = v end
			v.x, v.y = x + math.cos(a) * r, y + math.sin(a) * r
		end
		surface.DrawPoly(discPoly)
	end

	-- a ring segment between radii r1 < r2, angles in degrees (clockwise on screen)
	local function Ring(cx, cy, r1, r2, a0, a1, segStep)
		if a1 <= a0 then return end
		local n = math.max(math.ceil((a1 - a0) / (segStep or 4)), 1)
		draw.NoTexture()
		for i = 0, n - 1 do
			local s = math.rad(a0 + (a1 - a0) * i / n)
			local e = math.rad(a0 + (a1 - a0) * (i + 1) / n)
			local cs, ss, ce, se = math.cos(s), math.sin(s), math.cos(e), math.sin(e)
			surface.DrawPoly({
				{ x = cx + cs * r2, y = cy + ss * r2 },
				{ x = cx + ce * r2, y = cy + se * r2 },
				{ x = cx + ce * r1, y = cy + se * r1 },
				{ x = cx + cs * r1, y = cy + ss * r1 },
			})
		end
	end

	local function Spaced(text, font, x, y, col, align, spacing)
		surface.SetFont(font)
		local w = 0
		local chars = {}
		for ch in string.gmatch(text, utf8 and utf8.charpattern or ".") do
			local cw = surface.GetTextSize(ch)
			chars[#chars + 1] = { ch, cw }
			w = w + cw + spacing
		end
		w = w - spacing
		local px = align == TEXT_ALIGN_CENTER and x - w / 2 or (align == TEXT_ALIGN_RIGHT and x - w or x)
		for _, c in ipairs(chars) do
			draw.SimpleText(c[1], font, px + 1, y + 1, Color(0, 0, 0, col.a * 0.8), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(c[1], font, px, y, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			px = px + c[2] + spacing
		end
	end

	---------------------------------------------------------------------------
	-- the dressing, built up as it is wrapped
	---------------------------------------------------------------------------
	local function Noise(a, b)
		local v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
		return v - math.floor(v)
	end
	-- smooth noise round a circle, 0..1
	local function Wave(seed, deg, waves)
		local r = math.rad(deg)
		return 0.5 + 0.25 * math.sin(r * waves + seed * 1.7) + 0.25 * math.sin(r * (waves + 2) + seed * 2.9)
	end

	local quad = { {}, {}, {}, {} }
	local function Quad(x1, y1, x2, y2, x3, y3, x4, y4)
		quad[1].x, quad[1].y, quad[2].x, quad[2].y = x1, y1, x2, y2
		quad[3].x, quad[3].y, quad[4].x, quad[4].y = x3, y3, x4, y4
		surface.DrawPoly(quad)
	end
	local tri = { {}, {}, {} }
	-- a blot: uneven outline, always the same one for the same seed
	local function Blot(cx, cy, r, seed, rough)
		local px, py
		for i = 0, 30 do
			local deg = i * 12
			local rr = r * (1 - rough + rough * 2 * Wave(seed, deg, 3) + rough * 0.5 * (Noise(seed, i % 30) - 0.5))
			local a = math.rad(deg)
			local x, y = cx + math.cos(a) * rr, cy + math.sin(a) * rr
			if px then
				tri[1].x, tri[1].y, tri[2].x, tri[2].y, tri[3].x, tri[3].y = cx, cy, px, py, x, y
				surface.DrawPoly(tri)
			end
			px, py = x, y
		end
	end

	-- The wound: a scratch is a small pale mark, a bad one a large red blot that beats
	-- with the pulse. What is covered no longer shows, the rest soaks through.
	function SWEP:DrawWoundMark(cx, cy, size, frac, intro)
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		self.MinigameCover = Lerp(1 - math.exp(-FrameTime() * 5), self.MinigameCover or 0, frac)
		local cover = self.MinigameCover
		local now = RealTime()
		local beat = math.max(math.sin(now * (4.5 + 3 * sev)), 0) ^ 6 * 0.06 * sev * (1 - cover)
		local r = size * (0.09 + 0.4 * sev) * (1 - 0.8 * cover) * (0.4 + 0.6 * intro) * (1 + beat)
		local red = math.Clamp(sev * 2.4, 0, 1)
		-- under the cloth it goes brown and faint
		local cr = Lerp(red, 158, Lerp(cover, 172, 124))
		local cg = Lerp(red, 62, Lerp(cover, 14, 30))
		local cb = Lerp(red, 50, Lerp(cover, 14, 22))
		local a = 255 * intro * (1 - 0.45 * cover)
		draw.NoTexture()
		surface.SetDrawColor(cr * 0.55, cg * 0.5, cb * 0.5, a * 0.55)
		Blot(cx, cy, r * 1.16, seed, 0.2)
		surface.SetDrawColor(cr, cg, cb, a)
		Blot(cx, cy, r, seed + 3, 0.18)
		-- spatter and drops: more of it, the worse it is
		for i = 1, math.floor(1 + sev * 11) do
			local ang = Noise(seed, i) * math.pi * 2
			local d = r * (1.15 + 0.6 * Noise(seed + 5, i))
			Blot(cx + math.cos(ang) * d, cy + math.sin(ang) * d, r * (0.04 + 0.1 * Noise(seed + 9, i)), seed + i, 0.12)
		end
		if sev > 0.35 then
			-- the wet middle
			surface.SetDrawColor(cr * 0.6, 4, 6, a * 0.7 * (1 - cover))
			Blot(cx + r * 0.05, cy + r * 0.06, r * 0.55, seed + 11, 0.22)
			surface.SetDrawColor(255, 200, 190, 40 * (1 - cover) * intro)
			Blot(cx - r * 0.28, cy - r * 0.32, r * 0.12, seed + 14, 0.2)
		end
	end

	-- strips across the limb: each lap lays one, a little askew over the last. The
	-- blood comes through the first ones and less and less through the rest.
	function SWEP:DrawDressing(cx, cy, size, progress, laps, intro)
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		local disc = size * 0.8
		draw.NoTexture()
		for l = 1, laps do
			local k = math.Clamp((progress - (l - 1) * 360) / 300, 0, 1)
			if k <= 0 then break end
			k = k * k * (3 - 2 * k)
			local ang = math.rad((l % 2 == 0 and -1 or 1) * (8 + 13 * Noise(seed, l)) + (l % 3 - 1) * 24)
			local ux, uy = math.cos(ang), math.sin(ang)
			local vx, vy = -uy, ux
			local off = size * 0.17 * (Noise(seed + 2, l) - 0.5) + size * 0.1 * ((l % 3) - 1)
			local half = size * (0.21 + 0.04 * Noise(seed + 4, l))
			local reach = math.sqrt(math.max(disc * disc - off * off, 0))
			local x0, x1 = -reach, -reach + 2 * reach * k
			local shade = 206 + l * 5 + 8 * Noise(seed + 6, l)
			local n = math.max(math.ceil((x1 - x0) / (size * 0.09)), 1)
			for i = 0, n - 1 do
				local a, b = Lerp(i / n, x0, x1), Lerp((i + 1) / n, x0, x1)
				-- uneven edges, narrower where it goes round the limb
				local function edge(x, s)
					local round = math.sqrt(math.max(1 - (x / disc) ^ 2, 0.05))
					return off + s * half * (0.62 + 0.38 * round) * (0.95 + 0.1 * Wave(seed + l * 3 + s, x / size * 160, 2))
				end
				local ta, tb, ba, bb = edge(a, -1), edge(b, -1), edge(a, 1), edge(b, 1)
				local mid = 1 - math.min(math.abs((a + b) * 0.5) / disc, 1) ^ 2 * 0.35 -- darker towards the sides
				local soak = sev * math.exp(-(((a + b) * 0.5) / (size * (0.12 + 0.3 * sev))) ^ 2) * 0.75 ^ (l - 1) * 0.55
				local r, gr, bl = shade * mid, (shade - 6) * mid, (shade - 20) * mid
				surface.SetDrawColor(0, 0, 0, 60 * intro)
				Quad(cx + ux * a + vx * (ba - 1), cy + uy * a + vy * (ba - 1), cx + ux * b + vx * (bb - 1), cy + uy * b + vy * (bb - 1),
					cx + ux * b + vx * (bb + 3), cy + uy * b + vy * (bb + 3), cx + ux * a + vx * (ba + 3), cy + uy * a + vy * (ba + 3))
				-- three bands over the width, so the stain has a middle
				for q = 0, 2 do
					local s = soak * (q == 1 and 1 or 0.45)
					surface.SetDrawColor(Lerp(s, r, 142), Lerp(s, gr, 26), Lerp(s, bl, 22), 247 * intro)
					local a1, a2 = Lerp(q / 3, ta, ba), Lerp((q + 1) / 3, ta, ba)
					local b1, b2 = Lerp(q / 3, tb, bb), Lerp((q + 1) / 3, tb, bb)
					Quad(cx + ux * a + vx * a1, cy + uy * a + vy * a1, cx + ux * b + vx * b1, cy + uy * b + vy * b1,
						cx + ux * b + vx * b2, cy + uy * b + vy * b2, cx + ux * a + vx * a2, cy + uy * a + vy * a2)
				end
				-- weave
				surface.SetDrawColor(118, 106, 90, 46 * intro)
				surface.DrawLine(cx + ux * a + vx * ta, cy + uy * a + vy * ta, cx + ux * a + vx * ba, cy + uy * a + vy * ba)
				if i % 2 == 0 then
					local m1, m2 = Lerp(0.3, ta, ba), Lerp(0.3, tb, bb)
					surface.DrawLine(cx + ux * a + vx * m1, cy + uy * a + vy * m1, cx + ux * b + vx * m2, cy + uy * b + vy * m2)
				end
				surface.SetDrawColor(112, 98, 82, 150 * intro)
				surface.DrawLine(cx + ux * a + vx * ta, cy + uy * a + vy * ta, cx + ux * b + vx * tb, cy + uy * b + vy * tb)
				-- a loose thread here and there
				if Noise(seed + l, i) > 0.86 then
					local fx, fy = cx + ux * a + vx * ba, cy + uy * a + vy * ba
					surface.DrawLine(fx, fy, fx + vx * size * 0.03 + ux * size * 0.02, fy + vy * size * 0.03 + uy * size * 0.02)
				end
			end
		end
	end

	-- round the limb: one long spiral, every turn overlapping the one before
	function SWEP:DrawRoundLayers(cx, cy, size, progress, r0, step, half)
		if progress <= 0 then return end
		local sev, seed = self.MinigameWound or 0, self.MinigameSeed or 1
		local n = math.ceil(progress / 6)
		draw.NoTexture()
		local px1, py1, px2, py2
		for i = 0, n do
			local at = math.min(i * 6, progress)
			local l = at / 360
			local a = math.rad(at - 90)
			local wob = (Wave(seed + math.floor(l), at, 3) - 0.5) * step * 0.7
			local mid = r0 + math.min(l, 6) * step + wob
			local wide = half * (1.02 + 0.3 * (Wave(seed + 20 + math.floor(l), at, 5) - 0.5))
			local c, s = math.cos(a), math.sin(a)
			local x1, y1, x2, y2 = cx + c * (mid - wide), cy + s * (mid - wide), cx + c * (mid + wide), cy + s * (mid + wide)
			if px1 then
				local shade = 198 + math.min(l, 6) * 7 + 9 * (Noise(seed, i) - 0.5)
				local soak = sev * 0.6 * 0.62 ^ math.floor(l) * math.max(Wave(seed + 40, at, 2) - 0.45, 0) * 2
				surface.SetDrawColor(Lerp(soak, shade, 146), Lerp(soak, shade - 6, 30), Lerp(soak, shade - 19, 26), 248)
				Quad(px2, py2, x2, y2, x1, y1, px1, py1)
				surface.SetDrawColor(112, 99, 84, 165)
				surface.DrawLine(px2, py2, x2, y2)
				surface.DrawLine(px1, py1, x1, y1)
				surface.SetDrawColor(120, 110, 96, 60)
				surface.DrawLine(x1, y1, x2, y2)
			end
			px1, py1, px2, py2 = x1, y1, x2, y2
		end
	end

	function SWEP:DrawMinigame()
		local W, H = ScrW(), ScrH()
		local cx, cy = W / 2, H / 2
		local size = ScreenScale(64)
		local now = RealTime()
		if not self.MinigameOpenAt or self.MinigameOpenFor ~= self.MinigameTarget then
			self.MinigameOpenAt, self.MinigameOpenFor = now, self.MinigameTarget
		end
		local intro = math.Clamp((now - self.MinigameOpenAt) / 0.35, 0, 1)
		intro = 1 - (1 - intro) ^ 3

		local required = math.max(self.MinigameRequired or 360, 1)
		local progress = self.MinigameProgress or 0
		local frac = math.Clamp(progress / required, 0, 1)
		local laps = math.max(math.ceil(required / 360), 1)
		local lap = math.min(math.floor(progress / 360) + 1, laps)

		-- backdrop: dark, heavier at the edges, a soft light on the wound
		surface.SetDrawColor(0, 0, 0, 120 * intro)
		surface.DrawRect(0, 0, W, H)
		surface.SetMaterial(gradMat)
		surface.SetDrawColor(0, 0, 0, 170 * intro)
		surface.DrawTexturedRect(0, H * 0.55, W, H * 0.45)
		surface.DrawTexturedRectRotated(W / 2, H * 0.225, W, H * 0.45, 180)
		-- (the stacked-disc glow on the wound was removed: it showed as banded rings)

		-- the limb
		-- (skin, round: darker where it turns away, the light from above on the left)
		draw.NoTexture()
		local limbR = size * (0.9 + 0.1 * intro)
		surface.SetDrawColor(0, 0, 0, 110 * intro)
		Disc(cx + size * 0.03, cy + size * 0.05, limbR * 1.03)
		for i = 0, 21 do
			local k = i / 21
			local e = 1 - (1 - k) ^ 2.2
			surface.SetDrawColor(Lerp(e, 104, 205), Lerp(e, 68, 158), Lerp(e, 54, 132), 255 * intro)
			Disc(cx - size * 0.1 * k, cy - size * 0.12 * k, limbR * (1 - 0.62 * k))
		end

		-- the track the roll travels along: fine dashes
		local rollDist = size * 1.05
		local bandHalf = size * 0.04
		local layerStep = size * 0.032
		local function LayerRadius(l) return rollDist - size * 0.07 + (math.min(l, 6) - 1) * layerStep end
		local bandOut = LayerRadius(laps) + bandHalf
		draw.NoTexture()
		for i = 0, 71 do
			if i % 2 == 0 then
				surface.SetDrawColor(255, 255, 255, 38 * intro)
				Ring(cx, cy, bandOut + size * 0.05, bandOut + size * 0.05 + 2, i * 5, i * 5 + 3, 3)
			end
		end

		-- round the track: what this turn has done so far, filling up behind the roll
		local lapDone = math.Clamp(progress - (lap - 1) * 360, 0, 360)
		if lapDone > 1 then
			surface.SetDrawColor(112, 176, 104, 215 * intro)
			Ring(cx, cy, bandOut + size * 0.03, bandOut + size * 0.075, self.MinigameAngle - lapDone, self.MinigameAngle, 5)
		end

		-- the cloth going across it, lap after lap, and the wound underneath
		self:DrawDressing(cx, cy, size, progress, laps, intro)
		self:DrawWoundMark(cx, cy, size, frac, intro)
		-- the same cloth round the limb
		self:DrawRoundLayers(cx, cy, size, progress, LayerRadius(1), layerStep, bandHalf)
		-- the roll, with a shadow and a glow when it can be grabbed
		local rad = math.rad(self.MinigameAngle)
		local painK = self.MinigamePainK or 0
		local wave = self.MinigamePulseAt and now - self.MinigamePulseAt or 9
		local cramp = wave < 0.92 and (wave < 0.42 and wave / 0.42 * 0.4 or 1) or 0
		local shake = size * (0.035 * painK + 0.05 * cramp * (0.4 + painK))
		local rx = cx + math.cos(rad) * rollDist + math.sin(now * 37) * shake
		local ry = cy + math.sin(rad) * rollDist + math.cos(now * 29) * shake
		local mx, my = input.GetCursorPos()
		local over = math.sqrt((mx - rx) ^ 2 + (my - ry) ^ 2) <= size * 0.45
		self.MinigameGlow = Lerp(math.min(FrameTime() * 12, 1), self.MinigameGlow or 0, (self.MinigameDragging and 1) or (over and 0.6) or 0)
		local rs = size * 0.45 * (1 + self.MinigameGlow * 0.08)
		-- grab cue: a thin ring around the roll instead of a white glow blob
		if self.MinigameGlow > 0.02 then
			local rr = rs * 0.62
			surface.SetDrawColor(255, 255, 255, 170 * self.MinigameGlow * intro)
			Ring(rx, ry, rr, rr + math.max(1.5, size * 0.012), 0, 360, 6)
		end
		surface.SetMaterial(matRoll)
		surface.SetDrawColor(0, 0, 0, 120 * intro)
		surface.DrawTexturedRectRotated(rx + 3, ry + 4, rs, rs, self.MinigameRollRot or 0)
		surface.SetDrawColor(255, 255, 255, 255 * intro)
		surface.DrawTexturedRectRotated(rx, ry, rs, rs, self.MinigameRollRot or 0)

		-- which way to go: always ahead of the roll, fainter while it is moving
		self.MinigameLead = Lerp(math.min(FrameTime() * 8, 1), self.MinigameLead or 1, self.MinigameDragging and 0.35 or 1)
		if progress < required then
			for i = 1, 4 do
				local a = rad + math.rad(10 + i * 9)
				local pulse = (math.sin(now * 5 - i * 0.9) + 1) / 2
				local px, py = cx + math.cos(a) * rollDist, cy + math.sin(a) * rollDist
				local tx, ty = -math.sin(a), math.cos(a)
				local nx, ny = math.cos(a), math.sin(a)
				local s = size * 0.06
				surface.SetDrawColor(255, 255, 255, (60 + 150 * pulse) * intro * self.MinigameLead)
				for k = 0, 1 do
					surface.DrawLine(px - tx * s + nx * s + k, py - ty * s + ny * s, px + tx * s * 0.4 + k, py + ty * s * 0.4)
					surface.DrawLine(px - tx * s - nx * s + k, py - ty * s - ny * s, px + tx * s * 0.4 + k, py + ty * s * 0.4)
				end
			end
		end

		-- progress, under the limb (counts up smoothly instead of jumping)
		self.MinigameShownFrac = Lerp(math.min(FrameTime() * 10, 1), self.MinigameShownFrac or frac, frac)
		local pct = math.floor(self.MinigameShownFrac * 100 + 0.5)
		local ty = cy + bandOut + size * 0.22
		draw.SimpleText(pct .. "%", "FracBand_Big", cx + 2, ty + 2, Color(0, 0, 0, 200 * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText(pct .. "%", "FracBand_Big", cx, ty, Color(245, 245, 245, 255 * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		surface.SetFont("FracBand_Big")
		local _, bh = surface.GetTextSize("0")
		Spaced(laps > 1 and ("LAYER " .. lap .. " OF " .. laps) or "WRAPPING", "FracBand_Label", cx, ty + bh + 2, Color(170, 170, 170, 255 * intro), TEXT_ALIGN_CENTER, 3)

		-- the wave of pain: a ring closes in on the roll, then holds red while the hands cramp
		if wave < 0.92 then
			local near = math.Clamp(wave / 0.42, 0, 1)
			local rr = rs * Lerp(near * near, 1.7, 0.72)
			surface.SetDrawColor(214, 64, 52, (wave < 0.42 and 60 + 130 * near or 220 * (1 - (wave - 0.42) / 0.5 * 0.5)) * intro)
			draw.NoTexture()
			Ring(rx, ry, rr, rr + math.max(2, size * (0.014 + 0.05 * (self.MinigameStrain or 0))), 0, 360, 8)
			surface.SetMaterial(gradMat)
			surface.SetDrawColor(120, 8, 8, 70 * painK * cramp * intro)
			surface.DrawTexturedRect(0, H * 0.7, W, H * 0.3)
			surface.DrawTexturedRectRotated(W / 2, H * 0.15, W, H * 0.3, 180)
		end

		-- pain / slip notes under the percentage
		local noteY = ty + bh + ScreenScale(9)
		local slip = self.MinigameSlipAt and math.Clamp(1 - (now - self.MinigameSlipAt) / 1.2, 0, 1) or 0
		if slip > 0 then
			Spaced("LOST YOUR GRIP", "FracBand_Label", cx, noteY, Color(210, 80, 70, 255 * slip), TEXT_ALIGN_CENTER, 3)
		elseif wave > 0.05 and wave < 0.92 then
			Spaced("HOLD STILL", "FracBand_Label", cx, noteY, Color(224, 92, 78, 255 * intro), TEXT_ALIGN_CENTER, 3)
		elseif painK > 0.35 then
			draw.SimpleText("Your hands are shaking", "FracBand_Mid", cx, noteY, Color(190, 120, 110, (120 + 80 * math.sin(now * 3)) * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		end

		-- instruction, top
		local topY = H * 0.11
		Spaced("DRESS THE WOUND", "FracBand_Label", cx, topY, Color(150, 150, 150, 255 * intro), TEXT_ALIGN_CENTER, 4)
		draw.SimpleText("Drag the roll around the limb", "FracBand_Mid", cx + 1, topY + ScreenScale(8) + 1, Color(0, 0, 0, 200 * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		draw.SimpleText("Drag the roll around the limb", "FracBand_Mid", cx, topY + ScreenScale(8), Color(235, 235, 235, 255 * intro), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)

		-- what's left of the roll, bottom left
		-- the real amount on the roll (the server sends it after every bit used),
		-- eased so it slides down instead of jumping
		local total = self.modeValuesdef and self.modeValuesdef[1] and self.modeValuesdef[1][1] or 40
		local left = (self.modeValues and self.modeValues[1]) or total
		local realRatio = math.Clamp(left / math.max(total, 0.001), 0, 1)
		self.MinigameShownRatio = self.MinigameShownRatio and Lerp(math.min(FrameTime() * 8, 1), self.MinigameShownRatio, realRatio) or realRatio
		local ratio = self.MinigameShownRatio
		local px, py = ScreenScale(16), H - ScreenScale(40)
		local iconSize = ScreenScale(16)
		surface.SetDrawColor(255, 255, 255, 230 * intro)
		surface.SetMaterial(matRoll)
		surface.DrawTexturedRect(px, py, iconSize, iconSize)
		local tx = px + iconSize + ScreenScale(5)
		Spaced(string.upper(self.PrintName or "Bandage"), "FracBand_Label", tx, py, Color(170, 170, 170, 255 * intro), TEXT_ALIGN_LEFT, 3)
		local barW, barH = ScreenScale(80), math.max(3, math.floor(ScreenScale(1.6)))
		local barY = py + iconSize - barH
		surface.SetDrawColor(255, 255, 255, 30 * intro)
		surface.DrawRect(tx, barY, barW, barH)
		local low = ratio < 0.25
		surface.SetDrawColor(low and 200 or 236, low and 70 or 236, low and 60 or 236, 235 * intro)
		surface.DrawRect(tx, barY, barW * ratio, barH)
		draw.SimpleText(math.Round(ratio * 100) .. "% left", "FracBand_Label", tx + barW + ScreenScale(4), barY + barH, Color(200, 200, 200, 255 * intro), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	end
end
if SERVER then
	util.AddNetworkString("BandageMinigameComplete")
	util.AddNetworkString("BandageMinigameTick")
	util.AddNetworkString("BandageMinigameStart")

	-- Reachable, conscious, and the thing in their hands.
	local function CanDress(ply, wep, target)
		if not IsValid(ply) or not ply:Alive() or (ply.organism and ply.organism.otrub) then return false end
		if not IsValid(wep) or wep:GetOwner() ~= ply or ply:GetActiveWeapon() ~= wep or not wep.UseMinigame then return false end
		if not IsValid(target) or target.organism == nil then return false end
		local body = hg.GetCurrentCharacter(target) or target
		local own = hg.GetCurrentCharacter(ply) or ply
		return body == own or target == ply or body:GetPos():DistToSqr(own:GetPos()) < 170 * 170
	end

	-- The server keeps the time: a wrap can't be over before the hands could have done it.
	net.Receive("BandageMinigameStart", function(_, ply)
		local wep, target = net.ReadEntity(), net.ReadEntity()
		local turns, bone = net.ReadUInt(3), net.ReadString()
		if #bone > 64 or (ply.hgWrapNext or 0) > CurTime() or not CanDress(ply, wep, target) then return end
		ply.hgWrapNext = CurTime() + 0.25
		local load = WrapLoad(target.organism, bone ~= "" and bone or nil)
		turns = math.max(turns, WrapTurns(load) - 1, 1)
		ply.hgWrap = { wep = wep, target = target, bone = bone, at = CurTime(), time = turns * 360 / WRAP_SPEED * 0.95, drain = math.max(load * 0.9, 3) + 1, used = 0 }
	end)

	local function WrapOf(ply, wep, target)
		local s = ply.hgWrap
		if s and s.wep == wep and s.target == target and CanDress(ply, wep, target) then return s, (CurTime() - s.at) / s.time end
	end

	net.Receive("BandageMinigameTick", function(len, ply)
		local wep = net.ReadEntity()
		local target = net.ReadEntity()
		local amount = net.ReadFloat()
		local bone = net.ReadString()

		if not (amount > 0 and amount <= 10) then return end
		local s, part = WrapOf(ply, wep, target)
		if not s or not wep.BandageTick then return end
		-- no more cloth than there was time for
		if s.used + amount > 0.6 + s.drain * math.min(part * 1.1, 1) then return end
		s.used = s.used + amount
		bone = s.bone
		local character = hg.GetCurrentCharacter(target) or target
		if IsValid(character) then
			wep:BandageTick(character, amount, bone ~= "" and bone or nil)
		end
	end)

	local function Finish(ply, wep, mode, s)
		if not CanDress(ply, wep, s.target) then return end
		local bone = s.bone ~= "" and s.bone or nil
		-- the minigame replaces the hold-to-heal animation; without this the
		-- heal-anim gate in SWEP:Heal early-returns and the bandage never drains
		if wep.SetHolding then wep:SetHolding(100) end

		if mode == 1 then
			wep.healbuddy = ply
		elseif mode == 2 then
			if IsValid(wep:GetNWEntity("fakeGun")) then return end
			wep.healbuddy = s.target
		else
			return
		end
		local done = wep:Heal(wep.healbuddy, wep.mode, bone)
		if(done and wep.PostHeal)then
			wep:PostHeal(wep.healbuddy, wep.mode)
		end
		wep:SetNetVar("modeValues",wep.modeValues)
	end

	net.Receive("BandageMinigameComplete", function(len, ply)
		local wep = net.ReadEntity()
		local mode = net.ReadInt(3)
		local s = WrapOf(ply, wep, net.ReadEntity())
		if not s then return end
		ply.hgWrap = nil
		-- the network may bring it in a little early; anything more is not possible
		local left = s.at + s.time - CurTime()
		if left > 0.8 then return end
		if left <= 0 then Finish(ply, wep, mode, s) return end
		timer.Simple(left, function() if IsValid(ply) then Finish(ply, wep, mode, s) end end)
	end)
end