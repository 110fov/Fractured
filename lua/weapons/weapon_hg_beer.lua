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
-- A bottle of stout. Attack: the thumb works the cork out, it foams over, and for as long as the
-- key is down it is held over the open mouth and poured in. What it does: homigrad/sh_frac_drugs.lua
SWEP.PrintName = "Bottle of Stout"
SWEP.Instructions = "Hold LMB: pop the cork, then drink. Takes the edge off pain. One is fine. Three is a different evening."
SWEP.WorldModel = "models/fractured/beer.mdl"
SWEP.FallSnd = "physics/glass/glass_bottle_impact_hard1.wav"
SWEP.modeNames = { [1] = "beer" }
SWEP.modeValuesdef = { [1] = { 1, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_beer.png")
	SWEP.IconOverride = "vgui/icons/ico_beer.png"
	SWEP.BounceWeaponIcon = false
end
local POP, LEN, RAISE, WHOLE = 0.95, 1.7, 0.55, 7 -- the cork, until it is free to drink, up, seconds in the bottle

function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 1 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "OpenAt")
	self:NetworkVar("Float", 2, "DrinkAt")
	self:NetworkVar("Float", 3, "OutAt")
	self:NetworkVar("Float", 4, "Left")
	if SERVER then self:SetLeft(1) end
end

if SERVER then
	function SWEP:Stop()
		if self:GetDrinkAt() <= 0 then return end
		self:SetDrinkAt(0)
		self:SetOutAt(CurTime())
		local ply = self:GetOwner()
		if IsValid(ply) and hg.Foam then timer.Simple(0.6, function() if IsValid(ply) then hg.Foam.Stop(ply) end end) end
	end
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, now = self:GetOwner(), CurTime()
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local org = ply.organism
		local dt = math.min(now - (self.tick or now), 0.1)
		self.tick = now
		self:NextThink(now)
		local can = org and not org.otrub and not org.rarmamputated and self:GetLeft() > 0 and ply:KeyDown(IN_ATTACK) and not ply:GetNWBool("BeingChoked", false)
		local open = self:GetOpenAt()
		if open <= 0 then
			if can then
				self:SetOpenAt(now)
				self:EmitSound("physics/wood/wood_strain2.wav", 50, 190, 0.35)
				timer.Simple(POP, function()
					if not IsValid(self) then return end
					self:EmitSound("physics/cardboard/cardboard_box_impact_bullet1.wav", 72, 165, 1)
					self:EmitSound("ambient/water/water_spray1.wav", 60, 150, 0.5)
					timer.Simple(1.5, function() if IsValid(self) then self:StopSound("ambient/water/water_spray1.wav") end end)
				end)
			end
			return true
		end
		if now < open + LEN then return true end
		if not can then self:Stop() return true end
		if self:GetDrinkAt() <= 0 then
			if now - self:GetOutAt() < 0.4 then return true end
			self:SetDrinkAt(now)
			self.gulp = now + RAISE + 0.2
		end
		if now >= self:GetDrinkAt() + RAISE then
			local part = math.min(dt / WHOLE, self:GetLeft())
			self:SetLeft(self:GetLeft() - part)
			self.modeValues[1] = self:GetLeft()
			org.hgBooze = (org.hgBooze or 0) + part
			hg.Drugs.Pass(self, ply, part)
			if now >= self.gulp then
				self.gulp = now + math.Rand(0.62, 0.8)
				local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
				ent:EmitSound("snd_jack_hmcd_drink" .. math.random(3) .. ".wav", 60, math.random(95, 106), 0.7)
				-- only froth, nothing is wrong with them
				ply.hgFoamTold = now + 30
				if hg.Foam then hg.Foam.Start(ply, 1.2, 0.45) end
			end
			if self:GetLeft() <= 0 then
				self:Stop()
				ply:EmitSound("vo/npc/male01/moan04.wav", 50, 120, 0.25)
				timer.Simple(0.9, function()
					if not IsValid(self) or self:GetOwner() ~= ply then return end
					self:SpawnGarbage(self.WorldModel)
					if ply:GetActiveWeapon() == self then ply:SelectWeapon("weapon_hands_sh") end
					self:Remove()
				end)
			end
		end
		return true
	end
	function SWEP:Holster(w) self:Stop() return self.BaseClass.Holster(self, w) end
	function SWEP:OnDrop() self:Stop() end
	function SWEP:OwnerChanged() self:Stop() end
	function SWEP:SetInfo(info)
		self.modeValues = info
		self:SetLeft(istable(info) and tonumber(info[1]) or 1)
		if self:GetLeft() < 1 then self:SetOpenAt(1) end
	end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD() end
local sin, clamp = math.sin, math.Clamp

local function Froth(st, pos, vel, size, life)
	st.em = st.em or ParticleEmitter(pos)
	local p = st.em and st.em:Add("particle/smokesprites_000" .. math.random(6), pos)
	if not p then return end
	p:SetVelocity(vel) p:SetGravity(Vector(0, 0, -170)) p:SetDieTime(life or 0.6) p:SetAirResistance(60)
	p:SetStartAlpha(245) p:SetEndAlpha(0) p:SetStartSize(size) p:SetEndSize(size * 0.6) p:SetRoll(math.Rand(0, 360))
	p:SetColor(250, 240, 214)
end

function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, up = 0, w = 0 }
	self.hgT = st
	local dt = clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local open, drink = self:GetOpenAt(), self:GetDrinkAt()
	local t = now - open
	local corking = open > 0 and E(t / 0.3) * (1 - E((t - POP - 0.15) / 0.4)) or 0
	st.up = math.Approach(st.up, drink > 0 and 1 or 0, dt / RAISE)
	local up = E(st.up)
	local f, r, z, eye = fr.fwd, fr.right, fr.up, ply:EyeAngles()
	local own = hg.InOwnEyes and hg.InOwnEyes(ply)
	local head, mouth = H.BoneMat(ply, "ValveBiped.Bip01_Head1"), nil
	if own then mouth = EyePos() + eye:Forward() * 5.6 - eye:Up() * 3.6
	elseif head then mouth = head:GetTranslation() + head:GetAngles():Right() * 5 + head:GetAngles():Forward() * 1.2
	else mouth = fr.mid + f * 7 + z * 9 end

	local wob = sin(now * 1.4) * 0.05
	local cup = (z + r * (0.12 + wob) + f * 0.12 * corking):GetNormalized()
	-- the neck on the lips; the emptier it is, the higher the bottom goes, and it comes down a little for each swallow
	local tilt = math.rad(8 + 50 * (1 - self:GetLeft()) + 5 * sin(now * 4.4) * up)
	local pour = (-f * math.cos(tilt) - z * math.sin(tilt) - r * 0.1):GetNormalized()
	if up > 0 then cup = (cup * (1 - up) + pour * up + (z * 0.5 - r * 0.15) * sin(up * math.pi)):GetNormalized() end
	local nose = -r
	nose = (nose - cup * nose:Dot(cup)):GetNormalized()
	local rest = fr.mid + f * (13 + 2 * corking) + r * (6 - 4 * corking) - z * (8 - 1.5 * corking)
	local over = mouth + f * (own and 0.9 or 0.35) - cup * 6.9
	local grip = LerpVector(up, rest, over) + f * (2 * sin(up * math.pi)) - z * (1.2 * sin(up * math.pi))
	local ang = H.PalmAngle(nose:Cross(cup), nose)
	H.ElbowOut(ply, fr, "R", 9 + 3 * up, 10 - 9 * up, 3)
	H.Place(ply, self, "R", H.Reach(fr, "R", grip - ang:Forward() * 3.5 - ang:Right() * 1.5, 24), ang, E(st.w))
	H.Fingers(ply, "R", { -26, -36, -24, w = st.w })

	if corking > 0 and hg.CanUseLeftHand(ply) then
		-- the left thumb under the cork, pushing; then it is off
		local top = grip + cup * (7.2 + 1.5 * E((t - POP) / 0.1))
		local la = H.PalmAngle(r * 0.8 + z * 0.35, -z * 0.7 - f * 0.2)
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 12, 7, 1)
		H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(top + VectorRand(-0.1, 0.1) * (t < POP and 1 or 0), la), 22), la, corking)
		H.Fingers(ply, "L", { -28, -40, -28, w = corking, at = grip + cup * 7.1, atw = 1 })
	end
	st.body = { up = up, cork = corking, t = t }
	st.top, st.mouth, st.pour = grip + cup * 6.9, mouth, nil

	if open > 1 and t > POP and t < POP + 2.4 and (st.f or 0) < now then
		if not st.flew then
			st.flew = true
			local c = ClientsideModel(self.WorldModel)
			if IsValid(c) then
				c:SetPos(grip) c:ManipulateBoneScale(0, Vector(0.001, 0.001, 0.001))
				local v, p, id = cup * 210 + f * 60 + VectorRand(-30, 30), Vector(grip), "hg_cork" .. c:EntIndex() .. now
				hook.Add("Think", id, function()
					if not IsValid(c) then hook.Remove("Think", id) return end
					local d = FrameTime() v.z = v.z - 500 * d p = p + v * d c:SetPos(p) c:SetAngles(Angle(now * 700 % 360 + p.z * 9, 0, 0))
				end)
				SafeRemoveEntityDelayed(c, 1.4)
			end
		end
		st.f = now + 0.012
		local k = 1 - (t - POP) / 2.4
		for _ = 1, 3 do Froth(st, st.top + VectorRand(-0.4, 0.4), cup * math.Rand(6, 60) * k + VectorRand(-14, 14), math.Rand(0.35, 0.8), math.Rand(0.4, 0.9)) end
	end
	if st.pour and (st.f or 0) < now then
		st.f = now + 0.02
		Froth(st, mouth + VectorRand(-0.5, 0.5), VectorRand(-9, 9) + z * 8, math.Rand(0.25, 0.6), 0.4)
	end
	if st.em and not st.pour and t > POP + 4 then st.em:Finish() st.em = nil end
end

function SWEP:FracBody()
	local b = self.hgT and self.hgT.body
	if not b then return end
	-- the back goes hollow and the head right over for it
	local gulp = b.up * sin(CurTime() * 8.5)
	local back = 1 - self:GetLeft() * 0.65
	return -5 * back * b.up + 5 * b.cork, 2 * b.up - 5 * b.cork, 0.4 * b.up + 0.8 * b.cork, 0, -1 * b.up, -18 * back * b.up + 11 * b.cork + 1.2 * gulp
end

local BEER = Material("sprites/physbeama")
hook.Add("PostDrawTranslucentRenderables", "hg_beer_pour", function(_, sky)
	if sky then return end
	for _, ply in player.Iterator() do
		local w = ply:GetActiveWeapon()
		local st = IsValid(w) and w.hgT
		if not st or not st.pour or not st.top or CurTime() - st.pour > 0.1 then continue end
		local l = render.ComputeLighting(st.top, vector_up)
		local c = clamp((l.x + l.y + l.z) / 3 + 0.3, 0.25, 1)
		render.SetColorMaterial()
		local mid = (st.top + st.mouth) / 2 + VectorRand(-0.06, 0.06)
		render.StartBeam(3)
		render.AddBeam(st.top, 0.5, 0, Color(96 * c, 46 * c, 14 * c, 235))
		render.AddBeam(mid, 0.38, 0.5, Color(120 * c, 62 * c, 20 * c, 225))
		render.AddBeam(st.mouth, 0.5, 1, Color(214 * c, 180 * c, 120 * c, 230))
		render.EndBeam()
	end
end)

function SWEP:AfterDrawModel(model)
	local open = self:GetOpenAt()
	model:ManipulateBoneScale(1, open > 0 and CurTime() > open + POP and Vector(0.001, 0.001, 0.001) or Vector(1, 1, 1))
	model:SetupBones()
end