AddCSLuaFile("cl_init.lua")
AddCSLuaFile("shared.lua")
include("shared.lua")

SWEP.ENT = "ent_hg_bugbait"

local POOP_EQUIP_SOUND = "poop_equip.mp3"
local POOP_THROW_SOUND = "poop_throw.mp3"

if SERVER then
	resource.AddFile("sound/" .. POOP_EQUIP_SOUND)
	resource.AddFile("sound/" .. POOP_THROW_SOUND)
	util.PrecacheSound(POOP_EQUIP_SOUND)
	util.PrecacheSound(POOP_THROW_SOUND)
end

if SERVER then
	local function IsIndianPoopUser(ply)
		return IsValid(ply) and ply:IsPlayer() and (ply.PlayerClassName == "indian" or hg.IsLunatic(ply))
	end

	local function StripPoopFromNonIndian(ply)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		-- An unset class means the class system has not assigned anyone yet;
		-- do not strip before we can tell (the sweep catches it later).
		local class = ply.PlayerClassName
		if not class or class == "" or class == "indian" or hg.IsLunatic(ply) then return end

		local wep = ply:GetWeapon("weapon_hg_bugbait")
		if not IsValid(wep) then return end

		ply:StripWeapon("weapon_hg_bugbait")
		if not ply.HG_PoopRestrictedWarned then
			ply.HG_PoopRestrictedWarned = true
			ply:ChatPrint("[poop] Only Indian players can carry poop.")
		end
	end

	hook.Add("WeaponEquip", "HG_PoopIndianOnly", function(wep, ply)
		if not IsValid(wep) or wep:GetClass() ~= "weapon_hg_bugbait" then return end
		if not IsValid(ply) or IsIndianPoopUser(ply) or not ply.PlayerClassName then return end
		timer.Simple(0, function() StripPoopFromNonIndian(ply) end)
	end)

	hook.Add("PlayerSpawn", "HG_PoopIndianOnly", function(ply)
		if not IsValid(ply) then return end
		ply.HG_PoopRestrictedWarned = nil
		ply.HG_PoopCrouchLatched = nil
		timer.Simple(1, function() StripPoopFromNonIndian(ply) end)
	end)

	-- Class assignment can happen well after the weapon is given, so also
	-- sweep occasionally instead of relying on the spawn/equip checks alone.
	local nextSweep = 0
	hook.Add("Think", "HG_PoopIndianSweep", function()
		local now = CurTime()
		if now < nextSweep then return end
		nextSweep = now + 2

		for _, ply in ipairs(player.GetAll()) do
			StripPoopFromNonIndian(ply)
		end
	end)

	-- Crouching while holding the poop out consumes it, matching the throw.
	-- SetupMove gives us a reliable press/hold edge on the server.
	hook.Add("SetupMove", "HG_PoopCrouchConsume", function(ply, mv)
		if not IsValid(ply) or not mv then return end

		local wep = ply:GetWeapon("weapon_hg_bugbait")
		if not IsValid(wep) or ply:GetActiveWeapon() ~= wep or not mv:KeyDown(IN_DUCK) then
			ply.HG_PoopCrouchLatched = nil
			return
		end

		if ply.HG_PoopCrouchLatched then return end
		ply.HG_PoopCrouchLatched = true
		wep:ConsumePoop()
	end)
end

function SWEP:CreateSpoon(entownr)
end

function SWEP:Deploy( wep )
	-- Never let a non-Indian class use or hold the poop. The guards above also
	-- strip it, but stopping the deploy keeps the first frame from showing it.
	if SERVER then
		local owner = self:GetOwner()
		if IsValid(owner) and owner.PlayerClassName and owner.PlayerClassName ~= "indian" and not hg.IsLunatic(owner) then
			timer.Simple(0, function()
				if IsValid(owner) then owner:StripWeapon("weapon_hg_bugbait") end
			end)
			return false
		end
	end

	-- Roll and play before PlayAnim so a client-only/absent animation helper
	-- can never swallow the rare sound.
	if SERVER and math.random(1, 100) <= 5 then
		local owner = self:GetOwner()
		local emitter = IsValid(owner) and owner or self
		emitter:EmitSound(POOP_EQUIP_SOUND, 80, math.random(97, 103), 0.9, CHAN_AUTO)
		print("[poop] rare equip sound triggered")
	end

	self:PlayAnim("deploy")
end

-- Manual check so the sound file/volume can be verified without waiting for
-- the 5% roll. Only works for the player holding the poop weapon.
concommand.Add("poop_equip_test", function(ply)
	if not IsValid(ply) then return end
	local wep = ply:GetWeapon("weapon_hg_bugbait")
	if not IsValid(wep) then
		ply:ChatPrint("[poop] hold the poop weapon first.")
		return
	end
	ply:EmitSound(POOP_EQUIP_SOUND, 80, 100, 0.9, CHAN_AUTO)
end)

function SWEP:InitAdd()
	self:PlayAnim("deploy")
end

function SWEP:ThinkAdd()
	self:AddStep()
	self:SetHold(self.HoldType)
	self.lastOwner = self:GetOwner()
	self.thrown = false
	if not SERVER then return end

	if not self.timeToBoom then
		local ent = scripted_ents.GetStored(self.ENT)--scripted_ents.Get("ent_"..string.sub(self:GetClass(),8))

		-- The entity can be missing during a partial content hot-load; do not
		-- let a nil stored table kill the weapon's Think.
		self.timeToBoom = (ent and ent.timeToBoom) or 5
	end

	if self.ReadyToThrow and ( ( self.IsLowThrow and not self:KeyDown(IN_ATTACK2) ) or not self.IsLowThrow and not self:KeyDown(IN_ATTACK) ) and not self.InThrowing then
		self:PlayAnim(self.IsLowThrow and "attack2" or "attack")
		self.InThrowing = true
		self:SetShowGrenade(false)
		if self.Spoon then
			self.SpoonTime = CurTime()
			self:CreateSpoon(self:GetOwner())
			self.Spoon = false
			self:SetShowSpoon(false)
		end
	end

	if self.ReadyToThrow and ( ( self.IsLowThrow and self:KeyDown(IN_ATTACK) ) or not self.IsLowThrow and self:KeyDown(IN_ATTACK2) ) and not self.InThrowing and not self.SpoonTime then
		self.SpoonTime = CurTime()
		self:CreateSpoon(self:GetOwner())
		self.Spoon = false
		self:SetShowSpoon(false)
	end
	if self.SpoonTime and self.Debug then
		self:GetOwner():ChatPrint(self.SpoonTime - CurTime())
	end
end

function SWEP:Holster( wep )
	if SERVER then
		self:PlayAnim("idle")
		self:SetShowSpoon(true)
		self:SetShowGrenade(true)
		self:SetShowPin(true)
		if self.ReadyToThrow then
			if self.Spoon then
				self:CreateSpoon(self:GetOwner())
				self.Spoon = false
				self:SetShowSpoon(false)
			end
			self:Throw(0, self.SpoonTime or CurTime(),nil,Vector(0,0,0),Angle(0,0,0))
		end

		return true
	end
end

if SERVER then
    function SWEP:OnRemove() end

	function SWEP:OnDrop()
		timer.Simple(0.2,function()
			if IsValid(self) and self.ReadyToThrow then
				if self.Spoon then
					self:CreateSpoon(self:GetOwner())
					self.Spoon = false
					self:SetShowSpoon(false)
				end
				self:Throw(0, self.SpoonTime or CurTime(),nil,Vector(0,0,0),Angle(0,0,0))
			end
		end)
	end
end

function SWEP:PickupFunc(ply)
    local wep = ply:GetWeapon(self:GetClass())
    if IsValid(wep) and wep.count < 3 and wep != self then
        
        wep.count = wep.count + self.count
		self.count = 0
        
        return true
    end
    return false
end

function SWEP:Reload()
	local time = CurTime()
	if self.SqueezeCD > time then return end

	self:PlayAnim("special", 0.6)
	self:EmitSound("snd_jack_hmcd_fart.wav", 90, math.random(82, 102))
	self.SqueezeCD = time + 2

	local SelfPos = self:GetPos()
	hg.EmitAISound(SelfPos, 512, 16, 512)

	for _, npc in ipairs(ents.FindInSphere(SelfPos, 512)) do
		if IsValid(npc) and npc:IsNPC() and npc:GetClass() == "npc_antlion" then
			npc:AddRelationship("player D_LI 99")
			npc:SetLastPosition(SelfPos)
			npc:SetSchedule(SCHED_FORCED_GO_RUN)
			npc:EmitSound("npc/antlion/distract1.wav", 80, math.random(90, 110))
			npc.SatisfactionEndTime = CurTime() + 60

			if not npc.SatisfactionEndTime then
				hook.Add("Think", npc:EntIndex(), function()
					if npc.SatisfactionEndTime < CurTime() or not IsValid(npc) then
						npc:AddRelationship("player D_HT 99")
						npc.SatisfactionEndTime = nil
						hook.Remove("Think", npc:EntIndex())
					end
				end)
			end
		end
	end
end

print("[poop] indian-only consume/regrow v1 loaded")