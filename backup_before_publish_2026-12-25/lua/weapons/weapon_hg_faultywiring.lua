-- Faulty wiring (traitor item). Look at a metal melee weapon lying on the
-- ground (knife, pipe, crowbar, axe...) and left click to rig it. Whoever
-- picks it up next is electrocuted (lua/homigrad/sv_electrocution.lua). A
-- rigged weapon that kills stays gripped in the corpse's hand, still live.
-- Console (admin / singleplayer): faultywiring_test -> rig the weapon you look at.
--
-- Held like weapon_fiberwire (its skeleton says where the hands go), but what is
-- drawn is a taped coil of flex with bare copper ends (bottom of this file). It never
-- strangles. Based on weapon_melee, not on the fiber wire: the fiber wire's
-- methods call self.BaseClass, which recurses forever from a child class.

if SERVER then AddCSLuaFile() end

SWEP.Base = "weapon_melee"
SWEP.PrintName = "Faulty Wiring"
SWEP.Author = "Fractured"
SWEP.Instructions = "LMB on a metal melee weapon lying on the ground: rig it to electrocute whoever picks it up.\n\nLMB anywhere else: whip with the wire."
SWEP.Category = "ZCity Traitor"
SWEP.Spawnable = true
SWEP.AdminOnly = false

-- same as weapon_fiberwire
SWEP.WorldModel = "models/hmc/weapons/w_fibrewire.mdl"
SWEP.WorldModelReal = "models/hmc/weapons/v_fibrewire.mdl"
SWEP.ViewModel = ""
SWEP.HoldType = "melee"
SWEP.HoldPos = Vector(-6, 0, 0)
SWEP.basebone = 94
SWEP.weaponPos = Vector(0, 0, -8)
SWEP.weaponAng = Angle(0, -90, 0)
SWEP.attack_ang = Angle(0, 0, 0)
SWEP.sprint_ang = Angle(15, 0, 0)
SWEP.BlockHoldPos = Vector(-6, 0, 0)
SWEP.BlockHoldAng = Angle(0, 0, 0)
SWEP.setlh = true
SWEP.setrh = true
SWEP.DeploySnd = "Plastic_Box.ImpactSoft" -- weapon_melee's default is the knife draw

SWEP.AnimList = {
	["idle"] = "idle_1",
	["idle2"] = "idle_2",
	["deploy"] = "draw",
	["attack"] = "Swing",
	["attack2"] = "idle_1",
	["charge_idle"] = "charge_idle",
	["holster"] = "holster",
	["drop"] = "drop",
}

SWEP.holsteredBone = "ValveBiped.Bip01_Pelvis"
SWEP.holsteredPos = Vector(6, -1.5, -6)
SWEP.holsteredAng = Angle(65, 0, 0)

SWEP.AttackTime = 0.4
SWEP.AnimTime1 = 1.3
SWEP.WaitTime1 = 1
SWEP.AttackLen1 = 60
SWEP.AttackRads = 85
SWEP.ViewPunch1 = Angle(0, -5, 3)
SWEP.StaminaPrimary = 8
SWEP.DamageType = DMG_CLUB
SWEP.AttackHit = "Canister.ImpactSoft"
SWEP.AttackHitFlesh = "Flesh.ImpactHard"
SWEP.DamagePrimary = 7
SWEP.DamageSecondary = 0
SWEP.Slot = 4
SWEP.SlotPos = 3
SWEP.DrawAmmo = false
SWEP.weaponInvCategory = 5

if CLIENT then
	SWEP.WepSelectIcon = Material("vgui/wep_jack_hmcd_fibrewire")
	SWEP.IconOverride = "vgui/wep_jack_hmcd_fibrewire"
	SWEP.BounceWeaponIcon = false
end

-- Metal melee weapons a wire can be wrapped around. Explicit list of the
-- Fractured classes (the old substring list missed ~20, the metal bat among
-- them), plus a substring fallback for melee weapons from other addons.
local METAL_CLASS = {}
for _, c in ipairs({
	"weapon_batmetal", "weapon_bayonet", "weapon_buck200knife", "weapon_drill", "weapon_fiberwire",
	"weapon_golfclub", "weapon_hammer", "weapon_hatchet", "weapon_hatchethmcd", "weapon_hg_axe",
	"weapon_hg_cleaver", "weapon_hg_crovel", "weapon_hg_crowbar",
	"weapon_hg_crowbar_gordon", "weapon_hg_dragonslayer", "weapon_hg_extinguisher",
	"weapon_hg_fireaxe", "weapon_hg_fubar", "weapon_hg_katana", "weapon_hg_kukri", "weapon_hg_mace",
	"weapon_hg_machete", "weapon_hg_metalpot", "weapon_hg_pickaxe", "weapon_hg_pitchfork", "weapon_hg_razor",
	"weapon_hg_shovel", "weapon_hg_sledgehammer", "weapon_hg_spear_knife", "weapon_hg_spear_pro",
	"weapon_hg_stunstick", "weapon_hg_taiga", "weapon_hg_wrench", "weapon_hg_zweihander", "weapon_kabar",
	"weapon_kitchenknife", "weapon_leadpipe", "weapon_pan", "weapon_pocketknife", "weapon_scalpel",
	"weapon_screwdriver", "weapon_sogknife", "weapon_tomahawk", "weapon_tridagger", "weapon_ballistic_shield",
}) do METAL_CLASS[c] = true end

local METAL_PART = { "knife", "pipe", "crowbar", "machete", "axe", "hatchet", "sledge", "hammer", "blade",
	"wrench", "shovel", "katana", "sword", "cleaver", "screwdriver", "dagger", "razor", "scalpel", "metal" }

function hg.IsMetalMelee(wep)
	if not IsValid(wep) or not wep:IsWeapon() then return false end
	local c = string.lower(wep:GetClass())
	if c == "weapon_hg_faultywiring" then return false end
	if METAL_CLASS[c] then return true end
	for _, part in ipairs(METAL_PART) do
		if string.find(c, part, 1, true) then return true end
	end
	return false
end

local REACH = 80

-- Weapon lying on the ground that the player is aiming at, or nil. The
-- direct trace can miss a dropped weapon (debris collision group), so a
-- small search around the aim point picks the weapon closest to the aim line.
local function TargetOf(owner)
	local eye = owner:EyePos()
	local aim = owner:GetAimVector()
	local char = hg.GetCurrentCharacter and hg.GetCurrentCharacter(owner) or owner
	local tr = util.TraceLine({
		start = eye,
		endpos = eye + aim * REACH,
		filter = { owner, char },
		mask = MASK_SHOT,
	})
	local ent = tr.Entity
	if IsValid(ent) and ent:IsWeapon() and not IsValid(ent:GetOwner()) then return ent end

	local best, bestD
	for _, e in ipairs(ents.FindInSphere(tr.HitPos, 28)) do
		if e:IsWeapon() and not IsValid(e:GetOwner()) then
			local p = e:WorldSpaceCenter()
			local along = (p - eye):Dot(aim)
			if along > 0 and along <= REACH + 16 then
				local d = (eye + aim * along):DistToSqr(p)
				if d < 18 * 18 and (not bestD or d < bestD) then best, bestD = e, d end
			end
		end
	end
	return best
end

function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient)
	if CLIENT then
		self.setlh = not (anim == "idle" or anim == "idle2" or anim == "charge_idle")
		self:HideDummyBone()
	end
	return self.BaseClass.PlayAnim(self, anim, time, cycling, callback, reverse, sendtoclient)
end

-- the viewmodel's bone 60 is a dummy (same as weapon_fiberwire)
function SWEP:HideDummyBone()
	if not CLIENT then return end
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	local vm = owner:GetViewModel()
	if not IsValid(vm) then return end
	vm:ManipulateBoneScale(60, vector_origin)
	vm:ManipulateBonePosition(60, vector_origin)
end

-- base Deploy plays the draw (unfolding) animation and the deploy sound,
-- then it settles into the idle hold
function SWEP:Deploy()
	local ok = self.BaseClass.Deploy(self)
	timer.Simple(1, function()
		if not IsValid(self) then return end
		local owner = self:GetOwner()
		if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
		self:PlayAnim("idle", 10, true)
	end)
	return ok
end

function SWEP:CanBlock() return false end
function SWEP:CanSecondaryAttack() return false end
function SWEP:CanPrimaryAttack() return true end
function SWEP:SecondaryAttack() end
function SWEP:Reload() end

function SWEP:TryRig()
	local owner = self:GetOwner()
	if not IsValid(owner) or not owner:Alive() then return end
	if IsValid(owner.FakeRagdoll) then return end
	local target = TargetOf(owner)
	-- no target: nothing (the prompt only shows while aiming at one)
	if not target then return end
	if not hg.IsMetalMelee(target) then
		owner:ChatPrint("The wire needs something metal to live in.")
		return
	end
	if target:GetNWBool("hgFaultyWired", false) then
		owner:ChatPrint("That one is already rigged.")
		return
	end
	if not hg.RigFaultyWeapon then return end
	self:StartRig(target)
end

---------------------------------------------------------------------------
-- rigging takes a while: the item is picked up, the wire is wound round it turn by
-- turn, the bare ends are twisted together and it goes back where it lay.
-- RMB, walking off, being knocked down or switching weapons stops it.
---------------------------------------------------------------------------
local RIG_TIME, RIG_TURNS = 5.4, 9
local RIG_FROM, RIG_TO = 0.2, 0.8 -- the part of it that is winding

-- turns laid down so far
local function RigTurns(f)
	local x = math.Clamp((f - RIG_FROM) / (RIG_TO - RIG_FROM), 0, 1)
	x = x * (0.55 + 0.45 * x * (2 - x)) -- the first turns are the careful ones
	-- each turn is pulled through in one go, with a short check at the top
	local n = x * RIG_TURNS
	return n - math.sin(n * math.pi * 2) * 0.09
end

if SERVER then
	local function PutBack(target)
		if not IsValid(target) or not target.hgRigging then return end
		target.hgRigging = nil
		target:SetNoDraw(false)
		target:RemoveSolidFlags(FSOLID_NOT_SOLID)
		local phys = target:GetPhysicsObject()
		if IsValid(phys) then phys:EnableMotion(true) phys:Wake() end
	end

	function SWEP:StartRig(target)
		local owner = self:GetOwner()
		if target.hgRigging or target.fracHeld or IsValid(target:GetParent()) or constraint.HasConstraints(target) then
			-- in somebody's dead hand, slung on a body: wired where it is
			if not target.hgRigging then self:Rigged(target) end
			return
		end
		target.hgRigging = self
		self.hgRigEnt, self.hgRigFrom, self.hgRigTurn = target, owner:GetPos(), 0
		local mdl = target.WorldModelExchange
		if not isstring(mdl) or not file.Exists(mdl, "GAME") then mdl = target.ResolveWorldModel and target:ResolveWorldModel(false) or target:GetModel() end
		self:SetNW2String("hgRigModel", mdl or "")
		self:SetNW2Float("hgRigScale", target:GetModelScale())
		self:SetNW2Vector("hgRigPos", target:GetPos())
		self:SetNW2Angle("hgRigAng", target:GetAngles())
		self:SetNW2Float("hgRigAt", CurTime())
		target:SetNoDraw(true)
		target:AddSolidFlags(FSOLID_NOT_SOLID)
		local phys = target:GetPhysicsObject()
		if IsValid(phys) then phys:EnableMotion(false) end
		owner:EmitSound("fzk/cloth_movement_sneak_01.wav", 55, 95, 0.6)
	end

	function SWEP:StopRig()
		if not self.hgRigEnt then return end
		PutBack(self.hgRigEnt)
		self.hgRigEnt = nil
		self:SetNW2Float("hgRigAt", 0)
		self.hgNextRig = CurTime() + 0.4
		self:SetNextPrimaryFire(CurTime() + 0.6)
	end

	function SWEP:Rigged(target)
		local owner = self:GetOwner()
		hg.RigFaultyWeapon(target, owner)
		if hg.FaultySparks then hg.FaultySparks(target) end
		owner:ChatPrint("Rigged: " .. (target.PrintName or target:GetClass()))
		owner:StripWeapon(self:GetClass())
	end

	function SWEP:RigThink(owner, now)
		local target = self.hgRigEnt
		if not target then return end
		if not IsValid(target) or IsValid(target:GetOwner()) or not owner:Alive() or IsValid(owner.FakeRagdoll)
			or owner:KeyPressed(IN_ATTACK2) or owner:GetPos():DistToSqr(self.hgRigFrom) > 42 * 42 then
			self:StopRig()
			return
		end
		local f = (now - self:GetNW2Float("hgRigAt", 0)) / RIG_TIME
		local turn = math.floor(RigTurns(f))
		if turn > self.hgRigTurn then
			self.hgRigTurn = turn
			if turn % 3 == 1 then
				owner:EmitSound("weapons/nmrih/items/medkit/tape_unravel_01.wav", 50, math.random(112, 128), 0.3)
			else
				owner:EmitSound("fzk/cloth_movement_sneak_0" .. math.random(8) .. ".wav", 50, math.random(105, 122), 0.4)
			end
		end
		if f > 0.84 and not self.hgRigTwist then
			self.hgRigTwist = true
			owner:EmitSound("buttons/lever7.wav", 52, 125, 0.7)
		elseif f < 0.5 then
			self.hgRigTwist = nil
		end
		if f >= 1 then
			self:StopRig()
			self:Rigged(target)
		end
	end

	function SWEP:Holster(...)
		self:StopRig()
		if self.BaseClass.Holster then return self.BaseClass.Holster(self, ...) end
		return true
	end
	function SWEP:OnDrop(...)
		self:StopRig()
		if self.BaseClass.OnDrop then return self.BaseClass.OnDrop(self, ...) end
	end
	function SWEP:OnRemove(...)
		self:StopRig()
		if self.BaseClass.OnRemove then return self.BaseClass.OnRemove(self, ...) end
	end

	hook.Add("PlayerCanPickupWeapon", "hg_faultywiring_rig", function(_, wep)
		if wep.hgRigging then
			if IsValid(wep.hgRigging) then return false end
			PutBack(wep)
		end
	end)
end
-- The rig is done here, from the server's own key state, instead of relying
-- on PrimaryAttack: weapon_melee's attack pipeline swallowed the click.
-- With nothing to rig in front of it the wire is a whip.
function SWEP:PrimaryAttack()
	local owner = self:GetOwner()
	if not IsValid(owner) or self:GetNW2Float("hgRigAt", 0) > 0 or TargetOf(owner) then
		self:SetNextPrimaryFire(CurTime() + 0.5)
		return
	end

	local before = self:GetLastAttack()
	self.BaseClass.PrimaryAttack(self)
	local mine = self:GetLastAttack()
	if mine == before then return end

	timer.Simple(self.WaitTime1, function()
		if IsValid(self) and self:GetLastAttack() == mine then self:PlayAnim("idle", 10, true) end
	end)
end

function SWEP:Think()
	if self.BaseClass.Think then self.BaseClass.Think(self) end
	if CLIENT then return end
	local owner = self:GetOwner()
	if not IsValid(owner) or owner:GetActiveWeapon() ~= self then return end
	if self.hgRigEnt then
		self:RigThink(owner, CurTime())
		return
	end
	if owner:KeyPressed(IN_ATTACK) and (self.hgNextRig or 0) < CurTime() then
		self.hgNextRig = CurTime() + 0.5
		self:TryRig()
	end
end

if CLIENT then
	-----------------------------------------------------------------------
	-- What it looks like. The fiber wire's model is only the skeleton that says where
	-- the hands go; it is not drawn. In its place: a coil of old twin flex held
	-- together with tape, a loose end with the copper stripped bare.
	-----------------------------------------------------------------------
	local MAT = CreateMaterial("frac_faulty_wire2", "UnlitGeneric", { ["$basetexture"] = "color/white", ["$vertexcolor"] = 1, ["$model"] = 0, ["$nocull"] = 1 })
	local INS_A, INS_B, TAPE, COPPER = { 118, 26, 22 }, { 34, 33, 32 }, { 52, 52, 50 }, { 205, 126, 66 }
	local SIDES = 5
	local V = Vector

	-- quads of a tube along pts[1..n]; sun: which way is "lit"
	local function TubeQuads(pts, n, radius, col, sun, bright)
		local px, py
		for i = 1, n - 1 do
			local a, b = pts[i], pts[i + 1]
			local dir = (b - a)
			dir:Normalize()
			if not px then
				px = dir:Cross(math.abs(dir.z) < 0.9 and V(0, 0, 1) or V(1, 0, 0))
			else
				px = px - dir * px:Dot(dir)
			end
			px:Normalize()
			local qy = dir:Cross(px)
			local lx, ly = px, py or qy
			for s = 0, SIDES - 1 do
				local t0, t1 = s / SIDES * math.pi * 2, (s + 1) / SIDES * math.pi * 2
				local n0, n1 = px * math.cos(t0) + qy * math.sin(t0), px * math.cos(t1) + qy * math.sin(t1)
				local s0, s1 = (0.62 + 0.38 * n0:Dot(sun)) * bright, (0.62 + 0.38 * n1:Dot(sun)) * bright
				for v = 1, 4 do
					local nn, sh = (v == 1 or v == 4) and n0 or n1, (v == 1 or v == 4) and s0 or s1
					mesh.Position((v <= 2 and a or b) + nn * radius)
					mesh.Color(math.min(col[1] * sh, 255), math.min(col[2] * sh, 255), math.min(col[3] * sh, 255), 255)
					mesh.AdvanceVertex()
				end
			end
		end
	end
	local function Tube(pts, n, radius, col, bright)
		if n < 2 then return end
		mesh.Begin(MATERIAL_QUADS, (n - 1) * SIDES)
		TubeQuads(pts, n, radius, col, V(0.2, 0.1, 0.97), bright)
		mesh.End()
	end

	-- the coil, once: loops that never quite lie on each other, two strips of tape
	local coil
	local function Coil()
		if coil then return coil end
		local function Rnd(i, k) local v = math.sin(i * 12.99 + k * 78.23) * 43758.55 return v - math.floor(v) - 0.5 end
		local loops, per = 8, 16
		local one, two = {}, {}
		for i = 0, loops * per do
			local l, a = i / per, i / per * math.pi * 2
			local k = math.floor(l)
			local e = l - k
			local r = 2.25 + 0.5 * Lerp(e, Rnd(k, 1), Rnd(k + 1, 1))
			local z = 0.75 * Lerp(e, Rnd(k, 2), Rnd(k + 1, 2)) + 0.18 * math.sin(a + k)
			local x, y = 0.45 * Lerp(e, Rnd(k, 3), Rnd(k + 1, 3)), 0.45 * Lerp(e, Rnd(k, 4), Rnd(k + 1, 4))
			one[#one + 1] = V(x + math.cos(a) * r, y + math.sin(a) * r * 0.88, z)
			two[#two + 1] = V(x + math.cos(a) * (r + 0.2), y + math.sin(a) * (r + 0.2) * 0.88, z + 0.15)
		end
		coil = Mesh(MAT)
		mesh.Begin(coil, MATERIAL_QUADS, (#one - 1) * SIDES * 2 + 2 * SIDES)
		local sun = V(0.2, 0.3, 0.9)
		TubeQuads(one, #one, 0.13, INS_A, sun, 1)
		TubeQuads(two, #two, 0.13, INS_B, sun, 1.25)
		for i = 0, 1 do
			local a = i * math.pi * 0.95 + 0.4
			local at, along = V(math.cos(a) * 2.35, math.sin(a) * 2.05, 0), V(-math.sin(a), math.cos(a), 0)
			TubeQuads({ at - along * 0.55, at + along * 0.55 }, 2, 0.66, TAPE, sun, 1.1)
		end
		mesh.End()
		return coil
	end

	local tint, lastTint = V(1, 1, 1), nil
	local function Light(pos)
		local l = render.ComputeLighting(pos, V(0, 0, 1)) + render.ComputeDynamicLighting(pos, V(0, 0, 1))
		tint.x, tint.y, tint.z = math.Clamp(l.x * 1.1 + 0.05, 0, 1), math.Clamp(l.y * 1.1 + 0.05, 0, 1), math.Clamp(l.z * 1.1 + 0.05, 0, 1)
		MAT:SetVector("$color", tint)
		render.SetMaterial(MAT)
	end

	local mtx = Matrix()
	local function DrawCoil(pos, ang, scale)
		mtx:Identity()
		mtx:Translate(pos)
		mtx:Rotate(ang)
		mtx:Scale(V(scale, scale, scale))
		cam.PushModelMatrix(mtx, true)
		Coil():Draw()
		cam.PopModelMatrix()
	end

	local buf, buf2 = {}, {}
	-- a hanging strand from a to b with some slack, both cores side by side
	local function Strand(a, b, slack, n)
		local side = (b - a):Cross(V(0, 0, 1))
		if side:LengthSqr() < 0.01 then side = V(1, 0, 0) end
		side:Normalize()
		for i = 0, n do
			local t = i / n
			local p = LerpVector(t, a, b)
			p.z = p.z - slack * 4 * t * (1 - t)
			local w = side * (0.13 * math.cos(t * 14)) + V(0, 0, 0.13 * math.sin(t * 14))
			buf[i + 1], buf2[i + 1] = p + w, p - w
		end
		Tube(buf, n + 1, 0.13, INS_A, 1)
		Tube(buf2, n + 1, 0.13, INS_B, 1.25)
	end
	-- the stripped ends: a split pair of copper cores, a few hairs standing off
	local function Bare(at, dir, open)
		dir = dir:GetNormalized()
		local side = dir:Cross(V(0.1, 0.2, 1))
		if side:LengthSqr() < 0.01 then side = V(1, 0, 0) end
		side:Normalize()
		for i = -1, 1, 2 do
			local s = side * i
			Tube({ at, at + dir * 0.7 + s * 0.25 * open }, 2, 0.125, i == 1 and INS_A or INS_B, 1)
			Tube({ at + dir * 0.7 + s * 0.25 * open, at + dir * 1.3 + s * 0.5 * open, at + dir * 1.9 + s * 0.62 * open }, 3, 0.07, COPPER, 1.15)
			Tube({ at + dir * 1.2 + s * 0.45 * open, at + dir * 1.95 + s * 0.95 * open }, 2, 0.025, COPPER, 1.2)
		end
	end

	-- held up in front of the chest, its length from left to right: middle, axis, up, forward
	local function RigFrame(ply, f)
		local H = hg.FracHands
		local fr = H and H.Frame(ply)
		if not fr then return end
		local E = H.Ease
		local turn = RigTurns(f)
		local wind = E((f - RIG_FROM) / 0.05) * (1 - E((f - RIG_TO) / 0.05))
		local mid = fr.mid + fr.fwd * 13.5 - fr.up * (7.5 + 0.25 * math.sin(turn * math.pi * 2) * wind) + fr.right * 1
		-- the left hand turns it against every pull
		local roll = math.rad(9 * math.sin(turn * math.pi * 2 - 0.6) * wind)
		local up = fr.up * math.cos(roll) + fr.fwd * math.sin(roll)
		local axis = (fr.right + fr.up * (0.1 + 0.03 * math.sin(turn * math.pi * 2) * wind) - fr.fwd * 0.12):GetNormalized()
		up = (up - axis * up:Dot(axis)):GetNormalized()
		return mid, axis, up, up:Cross(axis), fr, E, turn, wind
	end

	function SWEP:RigPart()
		local at = self:GetNW2Float("hgRigAt", 0)
		if at <= 0 then return end
		local f = (CurTime() - at) / RIG_TIME
		if f < 0 or f > 1.05 then return end
		return math.min(f, 1)
	end

	-- the item in the hands: the same model, laid along the axis whatever way it was made
	function SWEP:RigGhost(mid, axis, up, fwd, f, E)
		local mdl = self:GetNW2String("hgRigModel", "")
		if mdl == "" then return end
		local g = self.hgRigGhost
		if not IsValid(g) or g:GetModel() ~= mdl then
			if IsValid(g) then g:Remove() end
			g = ClientsideModel(mdl)
			if not IsValid(g) then return end
			g:SetNoDraw(true)
			self.hgRigGhost = g
			local lo, hi = g:GetModelBounds()
			local scale = self:GetNW2Float("hgRigScale", 1)
			local h = (hi - lo) * 0.5 * scale
			local long = h.x >= h.y and h.x >= h.z and 1 or h.y >= h.z and 2 or 3
			g:SetModelScale(scale)
			g.hgMid, g.hgLong, g.hgHalf = (lo + hi) * 0.5 * scale, long, h[long]
			g.hgU = math.Clamp((long == 3 and h.y or h.z) * 0.85, 0.35, 1.15)
			g.hgF = math.Clamp((long == 1 and h.y or h.x) * 0.85, 0.35, 1.15)
		end
		local ang = g.hgLong == 1 and axis:AngleEx(up) or g.hgLong == 2 and axis:Cross(up):AngleEx(up) or fwd:AngleEx(axis)
		local pos = LocalToWorld(-g.hgMid, angle_zero, mid, ang)
		-- up from the floor, and back to it
		local w = E(f / 0.13) * (1 - E((f - 0.9) / 0.1))
		if w < 1 then
			pos = LerpVector(w, self:GetNW2Vector("hgRigPos"), pos)
			ang = LerpAngle(w, self:GetNW2Angle("hgRigAng"), ang)
		end
		g:SetRenderOrigin(pos)
		g:SetRenderAngles(ang)
		g:SetPos(pos)
		g:SetAngles(ang)
		g:SetupBones()
		g:DrawModel()
		return g, w
	end

	-- where along the axis the wire lies: from the holding hand outwards
	local function Zone(g)
		local half = math.min(g and g.hgHalf or 6, 11)
		return -half * 0.22, half * 0.62
	end

	local HELIX = 13
	local wound, wound2 = {}, {}
	function SWEP:DrawRig(ent, f)
		local mid, axis, up, fwd, fr, E, turn = RigFrame(self:GetOwner(), f)
		if not mid then return end
		local g, w = self:RigGhost(mid, axis, up, fwd, f, E)
		if not g or w < 0.98 then
			if f < 0.5 then self:DrawHeldCoil(ent, 1) end
			return
		end
		Light(mid)
		local s0, s1 = Zone(g)
		local ru, rf = g.hgU + 0.12, g.hgF + 0.12
		local n = math.floor(turn * HELIX)
		local last = mid + axis * s0 + up * ru
		if turn > 0.02 then
			-- turns are never quite even
			for i = 0, n + 1 do
				local tt = math.min(i / HELIX, turn)
				local a = tt * math.pi * 2
				local s = Lerp(tt / RIG_TURNS, s0, s1) + 0.16 * math.sin(tt * 5.1) + 0.1 * math.sin(tt * 2.3 + 1)
				local swell = 1 + 0.06 * math.sin(tt * 7.7)
				local p = mid + axis * s + up * (math.cos(a) * ru * swell) + fwd * (math.sin(a) * rf * swell)
				wound[i + 1], wound2[i + 1] = p, p + axis * 0.24
				last = p
			end
			Tube(wound, n + 2, 0.13, INS_A, 1)
			Tube(wound2, n + 2, 0.13, INS_B, 1.25)
			-- the start is taped down, the copper sticks out of it
			Tube({ mid + axis * (s0 - 0.5), mid + axis * (s0 + 0.35) }, 2, math.max(ru, rf) + 0.1, TAPE, 1)
			Bare(mid + axis * (s0 - 0.45) + up * ru, axis * -1 + up * 0.35, 0.8)
		end
		local hb = ent:LookupBone("ValveBiped.Bip01_R_Hand")
		local hm = hb and ent:GetBoneMatrix(hb)
		if f < RIG_TO + 0.02 then
			if hm then
				local ha = hm:GetAngles()
				local grip = hm:GetTranslation() + ha:Forward() * 3.4 - ha:Right() * -1.1
				Strand(last, grip, 0.35 + 0.3 * math.sin(turn * math.pi * 2), 7)
				-- the coil it comes off gets smaller
				DrawCoil(grip + ha:Right() * 1.6, ha, 0.95 - 0.5 * turn / RIG_TURNS)
			end
		else
			-- the two ends twisted together
			Bare(last, up + axis * 0.4, 1 - 0.8 * E((f - 0.82) / 0.06))
		end
	end

	function SWEP:DrawHeldCoil(ent, scale)
		local rb = ent:LookupBone("ValveBiped.Bip01_R_Hand")
		local rm = rb and ent:GetBoneMatrix(rb)
		if not rm then return end
		local ra = rm:GetAngles()
		local at = rm:GetTranslation() + ra:Forward() * 3.6 + ra:Right() * 2.2
		Light(at)
		DrawCoil(at, ra, scale)
		local out = at - ra:Right() * 1 + ra:Forward() * 0.6
		local lb = self.setlh and ent:LookupBone("ValveBiped.Bip01_L_Hand")
		local lm = lb and ent:GetBoneMatrix(lb)
		local to = lm and lm:GetTranslation() + lm:GetAngles():Forward() * 3.3 + lm:GetAngles():Right() * 1.1
		if to and to:DistToSqr(out) < 34 * 34 then
			-- stretched between the hands, the bare end looking out of the left fist
			Strand(out, to, math.Clamp(5 - to:Distance(out) * 0.25, 0.3, 4), 10)
			Bare(to, to - out, 1)
		else
			to = out - V(0, 0, 5.5) + ra:Forward() * (1.2 + 0.4 * math.sin(CurTime() * 1.7))
			Strand(out, to, 0.6, 6)
			Bare(to, V(0, 0, -1) + ra:Forward() * 0.35, 1)
		end
	end

	-- the skeleton stays out of the picture
	function SWEP:DrawWorldModel2(...)
		if IsValid(self.worldModel) and self.worldModel:GetMaterial() ~= "models/effects/vol_light001" then
			self.worldModel:SetMaterial("models/effects/vol_light001")
		end
		return self.BaseClass.DrawWorldModel2(self, ...)
	end

	function SWEP:DrawPostWorldModel()
		local owner = self:GetOwner()
		if not IsValid(owner) then
			Light(self:WorldSpaceCenter())
			local ang = self:GetAngles()
			DrawCoil(self:WorldSpaceCenter(), ang, 1)
			local out = self:WorldSpaceCenter() + ang:Forward() * 2.2
			Strand(out, out + ang:Forward() * 2.6 + ang:Right() * 1.8, 0, 5)
			Bare(out + ang:Forward() * 2.6 + ang:Right() * 1.8, ang:Forward() + ang:Right() * 0.4, 1)
			return
		end
		local ent = hg.GetCurrentCharacter(owner)
		if not IsValid(ent) then return end
		local f = self:RigPart()
		if f and ent == owner then self:DrawRig(ent, f) else self:DrawHeldCoil(ent, 1) end
	end

	-- both hands at work: the left holds and turns it, the right goes round and round
	function SWEP:SetHandPos(...)
		local ret = self.BaseClass.SetHandPos(self, ...)
		local f = self:RigPart()
		local ply = self:GetOwner()
		if not f or not IsValid(ply) or IsValid(ply:GetNWEntity("FakeRagdoll")) or not ply:Alive() then return ret end
		local mid, axis, up, fwd, fr, E, turn, wind = RigFrame(ply, f)
		if not mid then return ret end
		local H = hg.FracHands
		local s0, s1 = Zone(self.hgRigGhost and IsValid(self.hgRigGhost) and self.hgRigGhost)
		local w = E(f / 0.12) * (1 - E((f - 0.93) / 0.07))
		-- bending down for it, and to put it back
		local low = (1 - E((f - 0.02) / 0.12) + E((f - 0.88) / 0.09)) * -5
		if hg.CanUseLeftHand(ply) then
			local palm = mid + axis * (s0 - 2.6) - up * 0.6 + fr.up * low
			local ang = H.PalmAngle((fwd * 0.75 + axis * 0.6 + up * 0.1):GetNormalized(), up)
			ply.lerp_lh = 1
			H.ElbowOut(ply, fr, "L", 9, 9, 1)
			H.Place(ply, self, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 22), ang, w)
			H.Fingers(ply, "L", { -34, -46, -30, w = w, amp = 0.03, rate = 6 })
		end
		if hg.CanUseRightHand(ply) then
			local a = turn * math.pi * 2
			local s = Lerp(turn / RIG_TURNS, s0, s1) + 2.2
			local round = up * (math.cos(a) * 3) + fwd * (math.sin(a) * 2.7)
			-- before: pulls the end off the coil. After: pinches and twists the bare ends
			local pull = E((f - 0.13) / 0.04) * (1 - E((f - 0.18) / 0.04))
			local twist = E((f - RIG_TO) / 0.03) * (1 - E((f - 0.9) / 0.04))
			local palm = mid + axis * (s + 5 * pull) + round * (1 - 0.6 * twist) * (0.4 + 0.6 * math.max(wind, 1 - w)) + up * (1.4 * twist + 1.5 * pull) + fr.up * low
			local fingers = (axis * -0.72 + fwd * (0.45 + 0.2 * math.sin(a) * wind) + up * (0.12 + 0.25 * math.cos(a) * wind)):GetNormalized()
			local spin = twist * math.sin((f - RIG_TO) * RIG_TIME * 17) * 0.55
			local normal = (-up * (0.8 - 0.25 * math.cos(a) * wind) - fwd * (0.35 * math.sin(a) * wind + spin) + fwd * 0.1):GetNormalized()
			local ang = H.PalmAngle(fingers, normal)
			H.ElbowOut(ply, fr, "R", 11, 8, 1)
			H.Place(ply, self, "R", H.Reach(fr, "R", H.WristFor(palm, ang), 22), ang, w)
			H.Fingers(ply, "R", { Lerp(twist, -34, -46), Lerp(twist, -42, -34), Lerp(twist, -26, -14), w = w, amp = 0.04 + 0.1 * twist, rate = 9 })
		end
		return ret
	end

	function SWEP:OnRemove(...)
		if IsValid(self.hgRigGhost) then self.hgRigGhost:Remove() end
		if self.BaseClass.OnRemove then return self.BaseClass.OnRemove(self, ...) end
	end

	-- Prompt only while aiming at a weapon on the ground, or at work.
	local col, colShadow = Color(240, 236, 226, 235), Color(0, 0, 0, 180)
	local function Line(text, x, y)
		draw.SimpleText(text, "FracChokeLine", x + 1, y + 1, colShadow, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(text, "FracChokeLine", x, y, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	function SWEP:DrawHUD()
		local owner = self:GetOwner()
		if not IsValid(owner) then return end
		local s = ScrH() / 1080
		local x, y = ScrW() * 0.5, ScrH() * 0.5 + 48 * s
		local f = self:RigPart()
		if f then
			-- the turns, one tick each
			y = ScrH() * 0.84
			local turn = RigTurns(f)
			for i = 1, RIG_TURNS do
				local k = math.Clamp(turn - i + 1, 0, 1)
				local tx = x + (i - (RIG_TURNS + 1) / 2) * 11 * s
				surface.SetDrawColor(0, 0, 0, 150)
				surface.DrawRect(tx - 2 * s, y - 23 * s, 5 * s, 18 * s)
				surface.SetDrawColor(Lerp(k, 200, 206), Lerp(k, 196, 122), Lerp(k, 186, 62), 60 + 190 * k)
				surface.DrawRect(tx - 1 * s, y - 22 * s, 3 * s, 16 * s)
			end
			Line("RMB to stop", x, y + 8 * s)
			return
		end
		local target = TargetOf(owner)
		if not target then return end
		if not hg.IsMetalMelee(target) then
			Line("Not metal - the wire won't hold", x, y)
		elseif target:GetNWBool("hgFaultyWired", false) then
			Line("Already rigged", x, y)
		else
			Line("LMB to rig the " .. string.lower(target.PrintName or "weapon"), x, y)
		end
	end
end