if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_melee"
SWEP.PrintName = "Mace"
SWEP.Instructions = "A blunt medieval weapon built for crushing armor, the mace features a solid metal head mounted on a reinforced shaft. Designed to deliver high-impact strikes, it was favored by foot soldiers and knights for its reliability against plate and chainmail.\n\nLMB: swing. Right with D, left with A, overhead with S, or each in turn.\nHold LMB: wind up. Overhead, or with D from the right, with A from the left, with S an uppercut.\nRMB: block. RMB + LMB: drive the head into them."
SWEP.Category = "Weapons - Melee"
SWEP.Spawnable = true
SWEP.AdminOnly = false

SWEP.Weight = 0

SWEP.WorldModel = "models/wm/mace/w.mdl"
SWEP.WorldModelReal = "models/wm/mace/v.mdl"
SWEP.ViewModel = ""

SWEP.HoldType = "camera"

SWEP.DamageType = DMG_SLASH

SWEP.HoldPos = Vector(-33.5,5,0)

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 1.7
SWEP.WaitTime1 = 1.3
SWEP.ViewPunch1 = Angle(1,2,0)

SWEP.Attack2Time = 0.4
SWEP.AnimTime2 = 1.85
SWEP.WaitTime2 = 0.8
SWEP.ViewPunch2 = Angle(0,0,-2)

SWEP.attack_ang = Angle(0,0,-15)
SWEP.sprint_ang = Angle(15,0,0)

SWEP.basebone = 94

SWEP.weaponPos = Vector(0,0,0)
SWEP.weaponAng = Angle(0,-90,0)

SWEP.DamageType = DMG_CLUB
SWEP.weight = 1.4
SWEP.DamagePrimary = 45
SWEP.DamageSecondary = 30
SWEP.BreakBoneMul = 2.5
SWEP.ImmobilizationMul = 1.5
SWEP.ShockMultiplier = 1.23

SWEP.PenetrationPrimary = 5
SWEP.PenetrationSecondary = 7

SWEP.MaxPenLen = 6

SWEP.PenetrationSizePrimary = 3
SWEP.PenetrationSizeSecondary = 1.25

SWEP.StaminaPrimary = 33
SWEP.StaminaSecondary = 18


SWEP.AttackLen1 = 60
SWEP.AttackLen2 = 45

SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis" -- Different attachment point
SWEP.holsteredPos = Vector(3.5, -14, -5.3) -- Adjust position
SWEP.holsteredAng = Angle(205, 75, 230) -- Adjust rotation
SWEP.Concealed = false -- wont show up on the body
SWEP.HolsterIgnored = false -- the holster system will ignore

SWEP.BlockHoldPos = Vector(-31, 7, -3)
SWEP.BlockHoldAng = Angle(15, 2, -65)
SWEP.BlockSound = "physics/metal/metal_solid_impact_bullet3.wav"

SWEP.AnimList = {
    ["idle"] = "idle",
    ["deploy"] = "draw",
    ["attack"] = "slash3",
    ["attack2"] = "slash2",

}

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wm_mace_i.png")
	SWEP.IconOverride = "vgui/wm_mace_i.png"
	SWEP.BounceWeaponIcon = false
end

if SERVER then 
    util.PrecacheSound("sledgehit/hit1.mp3")
    util.PrecacheSound("sledgehit/hit2.mp3")
    util.PrecacheSound("sledgehit/hit3.mp3")
end

SWEP.setlh = true
SWEP.setrh = true


SWEP.AttackHit = "Canister.ImpactHard"
SWEP.Attack2Hit = "Canister.ImpactHard"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.Attack2HitFlesh = "Flesh.ImpactHard"
SWEP.DeploySnd = "physics/wood/wood_plank_impact_soft2.wav"

SWEP.AttackPos = Vector(0,0,0)


SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis" -- Different attachment point
SWEP.holsteredPos = Vector(0, -10, -5.3) -- Adjust position
SWEP.holsteredAng = Angle(195, 75, 230) -- Adjust rotation
SWEP.Concealed = false -- wont show up on the body
SWEP.HolsterIgnored = false -- the holster system will ignore

function SWEP:CanSecondaryAttack()
    self.DamageType = DMG_CLUB
    self.AttackHit = "Canister.ImpactHard"
    self.Attack2Hit = "Canister.ImpactHard"
    return true
end

function SWEP:CanPrimaryAttack()
    self.DamageType = DMG_CLUB
    self.AttackHit = "Concrete.ImpactHard"
    self.Attack2Hit = "Concrete.ImpactHard"
    return true
end


-- Overtake function - allows breaking blocks with superior condition
function SWEP:CheckOvertake(target)
    if not SERVER then return false end
    if not IsValid(target) or not target:IsPlayer() then return false end
    
    local attacker = self:GetOwner()
    if not IsValid(attacker) or not attacker:IsPlayer() then return false end
    
    -- Check if target has a melee weapon and is blocking
    local targetWeapon = target:GetActiveWeapon()
    if not IsValid(targetWeapon) or not targetWeapon.ismelee then return false end
    
    local isBlocking = false
    if targetWeapon.GetIsBlocking then
        isBlocking = targetWeapon:GetIsBlocking()
    elseif targetWeapon.GetBlocking then
        isBlocking = targetWeapon:GetBlocking()
    end
    
    if not isBlocking then return false end
    
    -- Check if both players have organism data
    if not attacker.organism or not target.organism then return false end
    
    -- Calculate condition scores (stamina + adrenaline*10)
    local attackerStamina = attacker.organism.stamina and attacker.organism.stamina[1] or 0
    local attackerAdrenaline = attacker.organism.adrenaline or 0
    local attackerCondition = attackerStamina + (attackerAdrenaline * 10)
    
    local defenderStamina = target.organism.stamina and target.organism.stamina[1] or 0
    local defenderAdrenaline = target.organism.adrenaline or 0
    local defenderCondition = defenderStamina + (defenderAdrenaline * 10)
    
    -- Need at least 20 point advantage to attempt overtake
    local conditionDiff = attackerCondition - defenderCondition
    if conditionDiff < 20 then return false end
    
    -- Calculate overtake chance (15-25% base, increased by condition difference)
    local baseChance = math.random(15, 25)
    local bonusChance = math.min(conditionDiff * 0.3, 20) -- Max 20% bonus
    local totalChance = baseChance + bonusChance
    
    -- Roll for overtake success
    if math.random(1, 100) > totalChance then return false end
    
    -- Overtake successful! Break the block
    if targetWeapon.EndBlock then
        targetWeapon:EndBlock()
    end
    if targetWeapon.SetBlockCooldown then
        targetWeapon:SetBlockCooldown(CurTime() + 4.0) -- Longer cooldown than normal
    end
    
    -- Heavy stamina penalty for failed block
    local staminaPenalty = math.random(25, 40)
    target.organism.stamina.subadd = target.organism.stamina.subadd + staminaPenalty
    
    -- Brief stun effect
    if target.organism then
        target.organism.stun = CurTime() + 1.5
    end
    
    -- 30-40% chance to drop weapon on overtake
    if math.random(1, 100) <= math.random(30, 40) then
        timer.Simple(0.1, function()
            if IsValid(target) and IsValid(targetWeapon) then
                hg.drop(target)
            end
        end)
        
        -- Add knockback when weapon is dropped
        local knockbackForce = (target:GetPos() - attacker:GetPos()):GetNormalized() * 200
        target:SetVelocity(knockbackForce + Vector(0, 0, 50))
    end
    
    -- Play overtake sound effect
    attacker:EmitSound("physics/metal/metal_solid_impact_hard" .. math.random(1, 5) .. ".wav", 70, math.random(90, 110))
    target:EmitSound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", 65, math.random(95, 105))
    
    -- Small adrenaline boost for successful overtake
    if attacker.organism then
        attacker.organism.adrenalineAdd = math.min(attacker.organism.adrenalineAdd + 0.2, 4)
    end
    
    return true
end

function SWEP:PrimaryAttackAdd(ent)
    if hgIsDoor(ent) and math.random(7) > 3 then
        hgBlastThatDoor(ent,self:GetOwner():GetAimVector() * 50 + self:GetOwner():GetVelocity())
    end
    if ent:IsPlayer() then
        self:CheckOvertake(ent)
    end
    if SERVER and IsValid(ent) and self:IsEntSoft(ent) then
        self:GetOwner():EmitSound("sledgehit/hit" .. math.random(1,3) .. ".mp3", 50, math.random(95, 115))
    end
end

SWEP.NoHolster = true

SWEP.AttackTimeLength = 0.155
SWEP.Attack2TimeLength = 0.01

SWEP.AttackRads = 95
SWEP.AttackRads2 = 0

SWEP.SwingAng = -165
SWEP.SwingAng2 = 0

SWEP.MinSensivity = 0.87

---------------------------------------------------------------------------
-- Both hands and the mace itself are posed, not played from a clip:
-- homigrad/melee_combat/cl_mace_pose.lua. Here: which way it is swung, and that the
-- blow goes the way the head of it goes.
---------------------------------------------------------------------------
local RIGHT, LEFT, OVER, LOW = 1, 2, 3, 4

-- winding up: melee_combat/sh_melee_charge.lua (hit: share of the swing until it lands)
SWEP.MeleeCharge = { delay = 0.15, wind = 0.9, min = 0.45, hold = 0, hit = 0.17, slow = 1.1, dmg = 1.8, pen = 1.5, stam = 1.8 }

-- ang: the way it goes (0 from right to left, -90 down, 90 up), rads: how far round.
-- punch: what the swing does to your view
local WAY = {
	[RIGHT] = { ang = -12, rads = 95, full = 125, punch = Angle(1, 2.6, -1.2) },
	[LEFT] = { ang = -168, rads = 95, full = 125, punch = Angle(1, -2.6, 1.2) },
	[OVER] = { ang = -88, rads = 80, full = 100, punch = Angle(3.2, 0.3, 0) },
	[LOW] = { ang = 80, rads = 90, full = 105, punch = Angle(-3.4, 0.8, 0) },
}
local WHOOSH = {
	short = { "weapons/tfa_l4d_mw2019/bat/bat_swing_miss1.wav", "weapons/tfa_l4d_mw2019/bat/bat_swing_miss2.wav" },
	full = { "weapons/tfa_l4d_mw2019/sledgehammer/guitar_swing_miss1.wav", "weapons/tfa_l4d_mw2019/sledgehammer/guitar_swing_miss2.wav" },
}
SWEP.AttackSwing = WHOOSH.short[1]

function SWEP:SetupDataTables()
	self.BaseClass.SetupDataTables(self)
	self:NetworkVar("Int", 11, "SwingDir")
end

-- the way the keys ask for; nil: none of them
local function Asked(ply, charging)
	if not ply:IsPlayer() then return end
	local l, r = hg.KeyDown(ply, IN_MOVELEFT), hg.KeyDown(ply, IN_MOVERIGHT)
	if hg.KeyDown(ply, IN_BACK) and not hg.KeyDown(ply, IN_FORWARD) then return charging and LOW or OVER end
	if r and not l then return RIGHT end
	if l and not r then return LEFT end
	if charging and hg.KeyDown(ply, IN_FORWARD) then return OVER end
end

-- winding up, it can still be brought over to another side
function SWEP:ThinkAdd()
	local charge, ply = self.hgCharge, self:GetOwner()
	if not charge or not charge.wound or not IsValid(ply) or not self.SetSwingDir then return end
	if CLIENT and ply ~= LocalPlayer() then return end
	charge.dir = Asked(ply, true) or charge.dir or OVER
	if self:GetSwingDir() ~= charge.dir then self:SetSwingDir(charge.dir) end
end

local function Pick(self, full)
	local last = self.GetSwingDir and self:GetSwingDir() or 0
	if full then return last >= RIGHT and last <= LOW and last or OVER end
	local ply = self:GetOwner()
	local dir = IsValid(ply) and Asked(ply, false)
	-- one after the other; after a pause from the right again
	if not dir then dir = CurTime() - self:GetLastAttack() < 3 and (last == RIGHT and LEFT or last == LEFT and OVER) or RIGHT end
	return dir
end

function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient, forceSeq, from)
	-- (called by the attack itself: on the server and on the client that swings it)
	if anim == "attack" and not forceSeq and self.SetSwingDir then
		local full = self.hgSwing ~= nil
		local dir = Pick(self, full)
		self:SetSwingDir(dir)
		local way = WAY[dir]
		self.SwingAng = way.ang
		self.AttackRads = full and way.full or way.rads
		self.ViewPunch1 = way.punch
		self.AttackSwing = table.Random(full and WHOOSH.full or WHOOSH.short)
		forceSeq = "mace_" .. dir .. (full and "_full" or "")
	end
	if CLIENT then
		if GetPredictionPlayer and IsValid(GetPredictionPlayer()) and not IsFirstTimePredicted() then return end
		local MP = hg.MacePose
		if MP and MP.Posed(self) and self:GetOwner():GetActiveWeapon() == self then
			if hg.MeleeCharge then hg.MeleeCharge.AnimStarted(self, forceSeq, anim) end
			self.hgStruck = nil
			if anim == "attack" then
				local dir, full = string.match(forceSeq or "mace_1", "^mace_(%d)(_?%a*)$")
				full = full == "_full"
				-- slowed down with the clip when they are tired; the middle of the blow
				local part = full and self.MeleeCharge.hit or self.AttackTime / self.AnimTime1
				MP.Swing(self, tonumber(dir) or RIGHT, full, time * part + self.AttackTimeLength * 0.5 * (time / self.AnimTime1), time)
			elseif anim == "attack2" then
				MP.Bash(self, time * self.Attack2Time / self.AnimTime2 + 0.03, time * 0.68)
			else
				MP.Stop(self)
			end
			return
		end
	end
	return self.BaseClass.PlayAnim(self, anim, time, cycling, callback, reverse, sendtoclient, forceSeq, from)
end

if CLIENT then
	function SWEP:FracHold(ply, ent)
		if hg.MacePose and hg.MacePose.Posed(self, ply) then hg.MacePose.Hands(self, ply, ent) end
	end

	function SWEP:FracBody()
		if hg.MacePose and hg.MacePose.Posed(self) then return hg.MacePose.Body(self) end
	end

	function SWEP:SetHandPos(noset)
		local ply = self:GetOwner()
		if not (hg.MacePose and hg.MacePose.Posed(self, ply)) then return self.BaseClass.SetHandPos(self, noset) end
		-- (FracHold does the rest)
		self.rhandik, self.lhandik = true, true
		local r, l = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
		ply.rhold, ply.lhold = r and ply:GetBoneMatrix(r), l and ply:GetBoneMatrix(l)
	end

	function SWEP:DrawWorldModel2()
		local owner = self:GetOwner()
		if IsValid(owner) and hg.MacePose and hg.MacePose.Posed(self, owner) then
			if not owner.shouldTransmit or owner.NotSeen then return end
			return hg.MacePose.Draw(self, owner)
		end
		-- lying on the floor, thrown, or somebody else's: the clips of its own model
		if self.mcOwnModel then
			self.mcOwnModel, self.mcSt = nil, nil
			self.hgDrawHide = nil
			if IsValid(owner) and owner:IsPlayer() and owner:GetActiveWeapon() == self then self:PlayAnim("idle", 10, true) end
		end
		return self.BaseClass.DrawWorldModel2(self)
	end

	function SWEP:Camera(eyePos, eyeAng, view, vellen)
		local owner = self:GetOwner()
		if not (hg.MacePose and hg.MacePose.Posed(self, owner)) then return self.BaseClass.Camera(self, eyePos, eyeAng, view, vellen) end
		hg.MacePose.View(self, eyeAng)
		view.origin = eyePos - (angle_difference_localvec * 150) - (position_difference * 0.5)
		view.angles = eyeAng
		return view
	end

	function SWEP:OnStruck(soft)
		if not (hg.MacePose and hg.MacePose.Posed(self)) then return end
		hg.MacePose.Struck(self, soft)
		return true
	end

	function SWEP:OnThrown()
		if not (hg.MacePose and hg.MacePose.Posed(self)) then return end
		hg.MacePose.Struck(self, false, true)
		return true
	end

	function SWEP:InspectPoint(k) return hg.MacePose and hg.MacePose.Point(self, k) end
	function SWEP:InspectLength() return hg.MacePose and hg.MacePose.LookLength or 5 end
end
