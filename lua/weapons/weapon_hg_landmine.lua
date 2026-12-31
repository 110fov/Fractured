if SERVER then AddCSLuaFile() end
SWEP.Base = "weapon_bandage_sh"
SWEP.Category = "ZCity Other"
SWEP.Spawnable = true
SWEP.Primary.Automatic = false
SWEP.HoldType = "slam"
SWEP.ViewModel = ""
SWEP.Slot = 4
SWEP.SlotPos = 4
SWEP.WorkWithFake = false
SWEP.offsetVec = Vector(3.5, -1.5, 0)
SWEP.offsetAng = Angle(0, 0, 180)
SWEP.showstats = false
SWEP.DeploySnd = ""
SWEP.HolsterSnd = ""
SWEP.ShouldDeleteOnFullUse = false
function SWEP:Animation() end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end
function SWEP:Heal() end
-- The landmine: down on the knees, a hole scraped open, the mine set on its edge, the pin pulled, both
-- hands press it down as slowly as they can, and earth is brushed over it
-- (homigrad/sh_frac_mines.lua, entities/ent_frac_mine.lua)
SWEP.PrintName = "Landmine"
SWEP.Instructions = "LMB: bury it in front of you. Get up before the mine is pressed in and you still have it. Whoever steps on it hears a click, and lives for as long as they stand still. Scissors cut the fuse."
SWEP.WorldModel = "models/fractured/landmine.mdl"
SWEP.FallSnd = "physics/metal/metal_grenade_impact_hard2.wav"
SWEP.modeNames = { [1] = "mine" }
SWEP.modeValuesdef = { [1] = { 1, true } }
if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/icons/ico_landmine.png")
	SWEP.IconOverride = "vgui/icons/ico_landmine.png"
	SWEP.BounceWeaponIcon = false
end
-- the hole is open, the mine stands on its edge, the fingers have the ring, the pin is out, it is pressed in, covered
local DUG, SET, RING, PIN, IN, COVERED, LEN = 1.45, 1.95, 2.35, 2.75, 3.6, 4.75, 5.2
local PROUD = 2.1 -- how far it sticks out until it is pressed in

function SWEP:InitializeAdd() self:SetHold(self.HoldType) self.modeValues = { [1] = 1 } end
function SWEP:SetupDataTablesAdd()
	self:NetworkVar("Float", 1, "PutAt")
	self:NetworkVar("Float", 2, "PutYaw")
	self:NetworkVar("Vector", 1, "Spot")
	self:NetworkVar("Vector", 2, "SpotUp")
end
function SWEP:Ground()
	local ply = self:GetOwner()
	local f = Angle(0, ply:EyeAngles().y, 0):Forward()
	local at = ply:GetPos() + f * 20 + vector_up * 24
	local tr = util.TraceLine({ start = at, endpos = at - vector_up * 40, filter = ply, mask = MASK_SOLID })
	if not tr.Hit or tr.StartSolid or not tr.HitWorld or tr.HitNormal.z < 0.8 then return end
	if util.TraceLine({ start = ply:GetPos() + vector_up * 24, endpos = at, filter = ply, mask = MASK_SOLID }).Hit then return end
	return tr.HitPos, tr.HitNormal
end
function SWEP:PrimaryAttack()
	local ply = self:GetOwner()
	if CLIENT or self:GetPutAt() > 0 or not ply:IsOnGround() then return end
	if not hg.CanUseRightHand(ply) then return end
	local at, n = self:Ground()
	if not at then return end
	self:SetSpot(at)
	self:SetSpotUp(n)
	self:SetPutYaw(ply:EyeAngles().y)
	self:SetPutAt(CurTime())
	self.dug, self.put = 0, nil
	ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 55, 95)
end

local function Busy(ply)
	local w = ply:GetActiveWeapon()
	local at = IsValid(w) and w:GetClass() == "weapon_hg_landmine" and w.GetPutAt and w:GetPutAt() or 0
	return at > 0 and CurTime() - at
end
hook.Add("SetupMove", "hg_landmine", function(ply, mv)
	if Busy(ply) then mv:SetMaxClientSpeed(1) mv:SetMaxSpeed(1) end
end)
hook.Add("StartCommand", "hg_landmine", function(ply, cmd)
	local t = Busy(ply)
	if t and t < LEN - 0.4 then cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK)) end
end)

if SERVER then
	-- when, what, how loud, how high
	local function Dirt() return "player/footsteps/dirt" .. math.random(4) .. ".wav", 58, math.random(78, 98), 0.9 end
	local STEPS = {
		{ 0.45, Dirt, true }, { 0.72, Dirt, true }, { 0.99, Dirt, true }, { 1.26, Dirt, true },
		{ SET - 0.08, function() return "physics/metal/metal_grenade_impact_soft" .. math.random(3) .. ".wav", 58, 82, 0.8 end },
		{ RING + 0.1, function() return "weapons/m67/handling/m67_pinpull.wav", 58, 88, 0.9 end },
		{ PIN + 0.45, function() return "physics/metal/metal_solid_strain" .. math.random(3, 4) .. ".wav", 50, 160, 0.3 end },
		{ IN - 0.05, function() return "buttons/lever7.wav", 55, 120, 0.6 end },
		{ 3.8, Dirt, true }, { 4.08, Dirt, true }, { 4.36, Dirt, true }, { 4.6, Dirt, true },
	}
	function SWEP:Done(ply)
		self:Remove()
		if IsValid(ply) and ply:HasWeapon("weapon_hands_sh") then ply:SelectWeapon("weapon_hands_sh") end
	end
	function SWEP:Think()
		self:SetHold(self.HoldType)
		local ply, at = self:GetOwner(), self:GetPutAt()
		self:NextThink(CurTime())
		if at <= 0 or not IsValid(ply) then return true end
		local t = CurTime() - at
		if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply.organism and ply.organism.otrub or ply:GetPos():Distance(self:GetSpot()) > 44 then
			-- it is in the ground already, or still theirs
			if self.put then self:Done(ply) else self:SetPutAt(0) end
			return true
		end
		local s = STEPS[(self.dug or 0) + 1]
		if s and t > s[1] then
			self.dug = (self.dug or 0) + 1
			local snd, lvl, pitch, vol = s[2]()
			sound.Play(snd, self:GetSpot(), lvl, pitch, vol)
			if s[3] then local e = EffectData() e:SetOrigin(self:GetSpot()) e:SetScale(14) util.Effect("ThumperDust", e) end
		end
		if t > IN and not self.put then
			self.put = true
			local m = ents.Create("ent_frac_mine")
			if IsValid(m) then
				local pos, ang = hg.Mines.Lay(self:GetSpot(), self:GetSpotUp(), self:GetPutYaw())
				m:SetPfm(false)
				m:SetPos(pos) m:SetAngles(ang)
				m.by = ply
				m:Spawn()
				if CPPI and m.CPPISetOwner then m:CPPISetOwner(ply) end
			end
		end
		if t > LEN then self:Done(ply) end
		return true
	end
	function SWEP:Holster(w)
		if self:GetPutAt() > 0 then
			if self.put then local ply = self:GetOwner() timer.Simple(0, function() if IsValid(self) then self:Done(ply) end end) else self:SetPutAt(0) end
		end
		return self.BaseClass.Holster(self, w)
	end
	function SWEP:OnDrop() if self.put then self:Remove() else self:SetPutAt(0) end end
	return
end

function SWEP:Think() self:SetHold(self.HoldType) end
function SWEP:DrawHUD()
	local K = hg.Kit
	if not K or self:GetPutAt() > 0 then return end
	local at = self:Ground()
	self.hudA = Lerp(FrameTime() * 9, self.hudA or 0, at and 1 or 0)
	if self.hudA > 0.02 then K.Text("Bury it here", "FracK_Small", ScrW() / 2, ScrH() / 2 + K.U(92), Color(232, 224, 210, 255 * self.hudA), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP, true) end
end

local sin, cos = math.sin, math.cos
function SWEP:FracHold(ply, ent)
	if ent ~= ply then return end
	local H, M = hg.FracHands, hg.Mines
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local E, now = H.Ease, CurTime()
	local st = self.hgT or { at = now, w = 0 }
	self.hgT = st
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at, st.w = now, math.Approach(st.w, 1, dt / 0.35)
	local f, r, z = fr.fwd, fr.right, fr.up
	local t = self:GetPutAt() > 0 and now - self:GetPutAt() or -1
	local w = E(st.w)
	-- carried: on both hands, the weight goes from one to the other
	local c = fr.mid + f * 13 - z * 9 + z * (0.15 * sin(now * 1.5)) + r * (0.35 * sin(now * 0.7))
	local handR, handL = c + r * 3.7, c - r * 3.7
	local fingR, palmR = f * 0.85 - z * 0.4 - r * 0.25, -r * 0.8 + z * 0.55
	local fingL, palmL = f * 0.85 - z * 0.4 + r * 0.25, r * 0.8 + z * 0.55
	local curlR, curlL = 1, 1
	st.gone, st.k, st.lay, st.out, st.pinGone, st.soil = false, 0, 0, nil, false, 0
	st.head, st.side, st.work = 0, 0, 0
	if t >= 0 then
		local spot, up = self:GetSpot(), self:GetSpotUp()
		local pos, ang = M.Lay(spot, up, self:GetPutYaw(), M.DEEP)
		local k = E(t / 0.35) * (1 - E((t - LEN + 0.5) / 0.45))
		st.k = k
		local over = E((t - DUG) / (SET - DUG))           -- from beside the hole onto its edge
		local press = E((t - PIN - 0.3) / (IN - PIN - 0.35)) -- and down
		local dig = E((t - 0.3) / 0.15) * (1 - E((t - DUG + 0.1) / 0.2))
		local ring = E((t - SET - 0.03) / (RING - SET - 0.08))
		local pull = E((t - RING - 0.05) / (PIN - RING - 0.05))
		local away = E((t - PIN) / 0.3)
		local cover = E((t - IN - 0.08) / 0.2)
		local off = E((t - COVERED) / 0.3)
		st.gone = t > IN + 0.12
		st.soil = E((t - 0.35) / (DUG - 0.35)) * k
		-- where the mine is: held aside on the left hand, then over the hole
		local beside = spot - r * 8.5 + z * 4.2
		local top = LerpVector(over, beside, spot + up * (PROUD * (1 - press) + 0.3))
		st.lay, st.ang = E(t / 0.35), ang
		st.pos = LerpVector(over, beside - z * 1.2, pos + up * (PROUD * (1 - press)))
		local work = LerpVector(k, c, top)
		handL = work - r * (3.6 - 0.6 * press) + z * 0.4
		handR = work + r * (3.6 - 0.6 * press) + z * 0.4
		if t > DUG then
			-- the last inch: flat on the rim with stretched fingers, trembling
			local fear = press * (1 - cover) * 0.09
			handL = handL + VectorRand(-fear, fear) handR = handR + VectorRand(-fear, fear)
			fingL, palmL = LerpVector(over, fingL, f * 0.8 + r * 0.45 - z * 0.3), LerpVector(over, palmL, r * 0.45 - z * 0.8)
			fingR, palmR = LerpVector(over, fingR, f * 0.8 - r * 0.45 - z * 0.3), LerpVector(over, palmR, -r * 0.45 - z * 0.8)
		end
		-- the right hand scrapes the hole open: in, back towards them, out, round again
		if dig > 0 then
			local a = t * 11.6
			local at = spot + r * (0.8 + 1.6 * sin(a * 0.5)) + f * (1.6 + 3.4 * cos(a)) + z * (1.2 + 1.5 * math.max(sin(a), -0.25))
			handR = LerpVector(dig * k, handR, at)
			fingR, palmR = LerpVector(dig, fingR, f * 0.55 - z * 0.8), LerpVector(dig, palmR, -f * 0.75 - z * 0.45)
			st.work = sin(a) * dig
		end
		-- the ring of the pin: hooked, a short hard pull, and the hand goes off with it
		if ring > 0 and t < PIN + 0.75 then
			local side, fwd = ang:Forward(), -ang:Right()
			local at = st.pos + side * 3.9 + fwd * 1.1 + up * 1.1
			local gone = side * (6.5 * pull) + z * (1.6 * pull) + (r * 3 - f * 6 + z * 1.5) * away
			local back = E((t - PIN - 0.3) / 0.3)
			local g = ring * (1 - back)
			handR = LerpVector(g, handR, at + gone + z * 0.5)
			fingR, palmR = LerpVector(g, fingR, -r * 0.75 + f * 0.5 - z * 0.3), LerpVector(g, palmR, -z * 0.8 - f * 0.45)
			curlR = 1 + 1.1 * g
			-- (the pin itself: in the mine's own frame)
			local o = gone
			st.out = Vector(o:Dot(ang:Forward()), -o:Dot(ang:Right()), o:Dot(ang:Up()))
			st.pinGone = t > PIN + 0.32
			-- the face turned away while it comes out
			st.head = ring * (1 - E((t - PIN - 0.05) / 0.4))
		elseif t >= PIN then st.pinGone = true end
		-- earth over it with both hands, from the outside in, then patted
		if cover > 0 then
			local a = (t - IN) * 8.6
			local pat = E((t - COVERED + 0.4) / 0.15) * (1 - off)
			local s, l = sin(a), cos(a)
			local inR = spot + r * (4.6 - 2.4 * math.max(s, 0) - 0.8) + f * (1.5 + 1.8 * l) + up * (1.5 + 0.7 * math.max(-s, 0))
			local inL = spot - r * (4.6 - 2.4 * math.max(-s, 0) - 0.8) + f * (1.5 - 1.8 * l) + up * (1.5 + 0.7 * math.max(s, 0))
			inR = LerpVector(pat, inR, spot + r * 4.6 + f * 1 + up * (1.4 + 1.2 * math.abs(sin(t * 13))))
			inL = LerpVector(pat, inL, spot - r * 4.6 + f * 1 + up * (1.4 + 1.2 * math.abs(cos(t * 13))))
			local g = cover * (1 - off)
			handR, handL = LerpVector(g, handR, inR), LerpVector(g, handL, inL)
			fingR, palmR = LerpVector(cover, fingR, f * 0.8 - z * 0.4 - r * 0.45), LerpVector(cover, palmR, -z - r * 0.35)
			fingL, palmL = LerpVector(cover, fingL, f * 0.8 - z * 0.4 + r * 0.45), LerpVector(cover, palmL, -z + r * 0.35)
			curlR, curlL = Lerp(cover, curlR, 0.5), Lerp(cover, curlL, 0.5)
			st.work = s * g
		end
		st.side = over * (1 - cover)
		-- up again with empty hands
		handR, handL = LerpVector(off, handR, fr.mid + f * 9 + r * 6 - z * 13), LerpVector(off, handL, fr.mid + f * 9 - r * 6 - z * 13)
	end
	st.c = c
	self.hgKneel = st.k
	if st.k > 0 then fr = hg.Mines.Bent(ply, fr) end
	local ra, la = H.PalmAngle(fingR, palmR), H.PalmAngle(fingL, palmL)
	H.ElbowOut(ply, fr, "R", 9, 7, 1)
	H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(handR, ra), 24.8), ra, w)
	H.Fingers(ply, "R", { -16 * curlR, -24 * curlR, -18 * curlR, w = w })
	if hg.CanUseLeftHand(ply) then
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 9, 7, 1)
		H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(handL, la), 24.8), la, w)
		H.Fingers(ply, "L", { -16 * curlL, -24 * curlL, -18 * curlL, w = w })
	end
end

-- lean, twist, knees, roll, step, nod: the back goes with every scrape, and the head turns off from the pin
function SWEP:FracBody()
	local st = self.hgT
	if not st then return end
	local k = st.k or 0
	local breath = sin(CurTime() * 1.5)
	return 5 * st.w + (45 + 4 * (st.work or 0)) * k, (6 * (st.work or 0) - 9 * (st.head or 0)) * k, 0.6 * st.w + 9 * k, (3 * (st.work or 0) + 5 * (st.head or 0)) * k, -3 * k,
		(4 + 0.8 * breath) * st.w + (3 - 15 * (st.head or 0)) * k
end

function SWEP:DrawWorldModel() if not IsValid(self:GetOwner()) then self:DrawModel() end end
function SWEP:DrawWorldModel2(hidden)
	local st, ply = self.hgT, self:GetOwner()
	if hidden or not IsValid(ply) or not st or not st.c or st.at < CurTime() - 0.2 then return end
	-- the earth comes up before there is a mine in it
	if st.soil and st.soil > 0.02 and not st.gone and self:GetPutAt() > 0 then
		local spot = self:GetSpot()
		if self.soilAt ~= spot then self.soilAt, self.hgSoil = spot, nil end
		hg.Mines.Earth(self, spot, st.ang, st.soil)
	end
	if st.gone then return end
	if not IsValid(self.mdl) then self.mdl = ClientsideModel(self.WorldModel) self.mdl:SetNoDraw(true) end
	-- where the hands really are
	local a, b = ply:LookupBone("ValveBiped.Bip01_R_Hand"), ply:LookupBone("ValveBiped.Bip01_L_Hand")
	local at = st.c
	if st.lay < 1 and a and b then
		local ma, mb = ply:GetBoneMatrix(a), ply:GetBoneMatrix(b)
		if ma and mb then at = (ma:GetTranslation() + ma:GetAngles():Forward() * 3.6 + mb:GetTranslation() + mb:GetAngles():Forward() * 3.6) / 2 end
	end
	local pos, ang = at - vector_up * 0.9, Angle(0, ply:EyeAngles().y - 90, 0)
	if st.lay > 0 and st.pos then pos, ang = LerpVector(st.lay, pos, st.pos), LerpAngle(st.lay, ang, st.ang) end
	self.mdl:SetPos(pos) self.mdl:SetAngles(ang)
	hg.Mines.Dress(self.mdl, 0, st.out, st.pinGone)
	self.mdl:DrawModel()
end
function SWEP:OnRemove() if IsValid(self.mdl) then self.mdl:Remove() end end