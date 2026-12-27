if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Medicine"
SWEP.Spawnable = true
SWEP.Primary.Automatic = true
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.Slot = 5
SWEP.SlotPos = 1
SWEP.WorkWithFake = true
SWEP.offsetVec = Vector(3.5, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
function SWEP:Animation() end
function SWEP:PrimaryAttack() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end
-- A packet of cigarettes. Attack: one out of it into the mouth, the lighter under it. From then on
-- it burns by itself in the other hand (homigrad/sh_smoke.lua), whatever you take in this one
SWEP.PrintName = "Cigarettes"
SWEP.Instructions = "LMB: light one. It calms you down and steadies the hands. It stays in your left hand while you hold a pistol. LMB again throws it away. One after the other makes you cough."
SWEP.WorldModel = "models/fractured/cigpack.mdl"
SWEP.FallSnd = "physics/cardboard/cardboard_box_impact_soft1.wav"
SWEP.modeNames = { [1] = "cigarettes" }
SWEP.modeValuesdef = { [1] = { 6, true } }
SWEP.Primary.Automatic = false
SWEP.LEN = 3
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_cigpack.png")
	SWEP.IconOverride = "vgui/icons/ico_cigpack.png"
	SWEP.BounceWeaponIcon = false
end
function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 6 } end
function SWEP:SetupDataTablesAdd() self:NetworkVar("Float", 1, "LightAt") end
function SWEP:Think() self:SetHold(self.HoldType) end

if SERVER then
	function SWEP:PrimaryAttack()
		local ply, now = self:GetOwner(), CurTime()
		if not IsValid(ply) or not ply:IsPlayer() or now < (self.nextUse or 0) then return end
		local org = ply.organism
		if not org or org.otrub or org.rarmamputated or ply:WaterLevel() > 2 then return end
		self.nextUse = now + 0.8
		if hg.Smoke.Of(ply) then hg.Smoke.Stop(ply, true) return end
		if (self.modeValues[1] or 0) <= 0 then return end
		self.nextUse = now + self.LEN + 0.3
		self:SetLightAt(now)
		for _, t in ipairs({ 1.35, 1.62 }) do timer.Simple(t, function() if IsValid(self) and ply:GetActiveWeapon() == self then self:EmitSound("weapons/pistol/pistol_empty.wav", 55, 210, 0.35) end end) end
		timer.Simple(2.25, function()
			if not IsValid(self) or not IsValid(ply) or not ply:Alive() or ply:GetActiveWeapon() ~= self then return end
			self.modeValues[1] = self.modeValues[1] - 1
			self:SetNetVar("modeValues", self.modeValues)
			hg.Smoke.Light(ply, self)
			if self.modeValues[1] <= 0 then
				timer.Simple(0.9, function()
					if not IsValid(self) then return end
					self:SpawnGarbage(self.WorldModel)
					if IsValid(ply) and ply:GetActiveWeapon() == self then ply:SelectWeapon("weapon_hands_sh") end
					self:Remove()
				end)
			end
		end)
	end
	return
end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0 }
	self.hgT = st
	st.w = math.Approach(st.w, 1, math.Clamp(now - st.at, 0, 0.1) / 0.35)
	st.at = now
	local t = self:GetLightAt() > 0 and now - self:GetLightAt() or 99
	local busy = t < self.LEN
	local f, r, z, eye = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local mouth = hg.Smoke.Mouth(ply)
	-- the packet goes down out of the way, the lighter comes up
	local swap = busy and E((t - 0.75) / 0.3) * (1 - E((t - 2.5) / 0.4)) or 0
	local light = busy and E((t - 1.0) / 0.35) * (1 - E((t - 2.35) / 0.35)) or 0
	st.lighter = busy and t > 0.98 and t < 2.6
	local rest = fr.mid + f * 12.5 + r * 6 - z * (8 + 7 * math.sin(swap * math.pi))
	local tip = mouth + eye:Forward() * 3.7
	local grip = LerpVector(light, rest, tip - z * 3.4 + r * 0.4)
	local nose, cup = -r, (z + r * 0.1 - f * 0.05):GetNormalized()
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	H.ElbowOut(ply, fr, "R", 7, 11 - 3 * light, 3)
	H.Place(ply, self, "R", H.Reach(fr, "R", grip - ang:Forward() * 3.5 - ang:Right() * 1.2, 24), ang, E(st.w))
	H.Fingers(ply, "R", { -30, -40, -28, w = st.w, at = grip + cup * 2.1 + ang:Forward() * -0.3, atw = light })
	st.flame = light > 0.9 and t > 1.62 and t < 2.35 and grip + cup * 2.3 or nil

	-- left: one out of the packet, into the mouth, then round the flame
	if busy and hg.CanUseLeftHand(ply) then
		local w = E(t / 0.3) * (1 - E((t - 2.4) / 0.4))
		local take, lips, cupd = rest + z * 2.8 - r * 1.5, mouth + eye:Forward() * 2.4 - r * 1.2, tip - r * 2.6 + f * 1.2 - z * 0.5
		local k, c = E((t - 0.42) / 0.38), E((t - 1.05) / 0.3)
		local at = LerpVector(c, LerpVector(k, take, lips), cupd)
		local la = H.PalmAngle(LerpVector(c, r * 0.8 + z * 0.4, z * 0.8 + r * 0.35 + f * 0.3), LerpVector(c, -z * 0.4 - f * 0.6, r * 0.8 - f * 0.5))
		local wr, a, pole = H.Settle(ply, fr, "L", at, la, 23)
		ply.lerp_lh = 1
		H.Pole(ply, "L", pole, w)
		H.Place(ply, self, "L", wr, a, w)
		H.Fingers(ply, "L", { Lerp(c, -30, -14), Lerp(c, -34, -20), Lerp(c, -18, -14), w = w, at = c < 0.5 and at + r * 1.4 or nil })
	end
	st.cig = busy and t > 0.4 and t < 2.3
	st.k = busy and E((t - 0.42) / 0.38) or 0
	st.b = light
end
function SWEP:FracBody()
	local st = self.hgT
	if not st then return end
	return 5 * (st.b or 0), -3 * (st.b or 0), 0.5 * (st.b or 0), 0, 0, 13 * (st.b or 0)
end
local PACK, FIRE = "models/fractured/cigpack.mdl", Material("sprites/fire1")
local lighter
function SWEP:DrawWorldModel2(nodraw)
	local st, ply = self.hgT, self:GetOwner()
	self.WorldModel = IsValid(ply) and st and st.lighter and "models/fractured/lighter.mdl" or PACK
	weapons.GetStored("weapon_bandage_sh").DrawWorldModel2(self, nodraw)
	self.WorldModel = PACK
	if nodraw or not IsValid(ply) or not st then return end
	if st.cig and not hg.Smoke.Of(ply) then
		local m, e = hg.Smoke.Mouth(ply), ply:EyeAngles()
		local pos, dir = m, e:Forward()
		if st.k < 1 then
			local h = ply:GetBoneMatrix(ply:LookupBone("ValveBiped.Bip01_L_Finger12") or 0)
			if h then pos, dir = LerpVector(st.k, h:GetTranslation(), m), LerpVector(st.k, vector_up, dir) end
		end
		hg.Smoke.DrawCig(pos, dir, 0, st.flame and 1 or 0)
	end
	if st.flame then
		render.SetMaterial(Material("sprites/light_glow02_add"))
		render.DrawSprite(st.flame + vector_up * 0.7, 9, 9, Color(255, 150, 60, 150))
		render.DrawSprite(st.flame + vector_up * (0.55 + 0.1 * math.sin(CurTime() * 40)), 1.1, 2.6, Color(255, 200, 110))
		render.DrawSprite(st.flame + vector_up * 0.3, 0.8, 1.2, Color(255, 240, 210))
		local l = DynamicLight(self:EntIndex() + 3000)
		if l then l.pos = st.flame + ply:EyeAngles():Forward() l.r, l.g, l.b, l.brightness, l.size, l.decay, l.dietime = 255, 150, 70, 1, 70, 900, CurTime() + 0.1 end
	end
end