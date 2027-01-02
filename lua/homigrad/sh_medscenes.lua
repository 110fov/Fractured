-- The other healing things, done with the whole body (the needles: sh_inject.lua, bandages:
-- sh_dress.lua). They run on the clock of sh_craft_hands.lua.
--
--   med_pills  a bottle: the label is read, the cap twisted off, two of them shaken into the
--              left palm, thrown into the mouth and swallowed with the head back
--   kit_open   the first aid kit: held against the belly, zipped open, rummaged through and
--              hung on the hip; what was taken out is then used like the real thing
--   med_give   something for somebody else: down to them, one hand holds them still
--   blood bag  not a scene, it follows the attack key: needle into the arm, the bag held up
--              high to give, low to take
--
-- hg.Give.Mark(ply, ent)  server, every tick: ply is putting something into ent just now

hg = hg or {}
hg.MedKit = hg.MedKit or {}
hg.Give = hg.Give or {}
local C, I, KIT, G = hg.Craft, hg.Inject, hg.MedKit, hg.Give
if not C or not I then return end
local S = C.Scenes

local IsValid, CurTime, FrameNumber = IsValid, CurTime, FrameNumber
local sin, cos, clamp, pi, min, max, abs = math.sin, math.cos, math.Clamp, math.pi, math.min, math.max, math.abs
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Out(x) x = clamp(x, 0, 1) return 1 - (1 - x) * (1 - x) end
local function Bump(t, a, l) return sin(clamp((t - a) / l, 0, 1) * pi) end

---------------------------------------------------------------------------
-- the bottles. col: the colour of the pills
---------------------------------------------------------------------------
local PILLS = {
	weapon_painkillers = { col = { 240, 238, 230 }, garbage = "snd_jack_hmcd_foodbounce.wav", post = true,
		dose = function(org, k) org.analgesiaAdd = min(org.analgesiaAdd + k * 0.4, 4) if hg.DrugMix then hg.DrugMix.Opioid(org, "pills", k * 0.4) end end },
	weapon_thiamine = { col = { 236, 196, 70 }, garbage = "snd_jack_hmcd_foodbounce.wav",
		dose = function(org) org.thiamine = min(org.thiamine + 1, 1) end },
	weapon_betablock = { col = { 232, 142, 150 }, garbage = "snd_jack_hmcd_foodbounce.wav",
		dose = function(org, k) org.adrenalineAdd = math.Approach(org.adrenalineAdd, -4, k * 2) end },
	kit_pills = { col = { 240, 238, 230 }, kit = true, slot = 2,
		dose = function(org, k) org.analgesiaAdd = min(org.analgesiaAdd + k * 0.3, 4) if hg.DrugMix then hg.DrugMix.Opioid(org, "pills", k * 0.3) end end },
}
G.Pills = PILLS
local function PillOf(c, class) return c and c.info and PILLS[c.info] or PILLS[class or c.class] end

local P = { shake = 0.4, twist = 0.88, open = 1.36, tip = 1.7, toss = 2.4, take = 2.6, put = 3.4, len = 4.1 }
local KO = { zip = 0.42, dig = 0.72, out = 1.34, hang = 1.4, len = 1.85 }
local GI = { act = 0.72, len = 1.5 }
G.Times = { pills = P, open = KO, give = GI }

local EFT, NM = "weapons/eft/pills/item_pillsbottle_", "weapons/nmrih/items/"
local CLOTH = "npc/footsteps/softshoe_generic6.wav"
local PILL, OPEN, GIVE = S.med_pills or {}, S.kit_open or {}, S.med_give or {}
S.med_pills, S.kit_open, S.med_give = PILL, OPEN, GIVE
PILL.len, PILL.always, PILL.holds = P.len, true, { weapon_painkillers = true, weapon_thiamine = true, weapon_betablock = true, weapon_medkit_sh = true }
OPEN.len, OPEN.always, OPEN.holds = KO.len, true, { weapon_medkit_sh = true }
GIVE.len, GIVE.always, GIVE.holds = GI.len, true, { weapon_painkillers = true, weapon_thiamine = true, weapon_betablock = true, weapon_medkit_sh = true, weapon_needle = true, weapon_fury13 = true }
PILL.sounds = { { 0.05, EFT .. "00_draw.wav", 55, 100 }, { P.shake, NM .. "medkit/medpills_shake_01.wav", 58, 104 }, { P.twist, EFT .. "01_open.wav", 58, 100 }, { P.tip, EFT .. "02_pilltake.wav", 58, 100 },
	{ P.take - 0.06, NM .. "phalanx/pills_enter_mouth_01.wav", 60, 100 }, { P.take + 0.12, "snd_jack_hmcd_pillsuse.wav", 60, 100 }, { P.put - 0.22, NM .. "medkit/medpills_shake_02.wav", 52, 116 } }
OPEN.sounds = { { 0.04, CLOTH, 54, 96 }, { KO.zip, NM .. "medkit/medkit_unzip_01.wav", 60, 104 }, { KO.dig + 0.1, CLOTH, 54, 120 }, { KO.dig + 0.34, "snd_jack_hmcd_bandage.wav", 48, 134 }, { KO.hang + 0.1, CLOTH, 54, 90 } }
GIVE.sounds = { { 0.04, CLOTH, 54, 100 } }

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	local anims
	local function Anims() anims = anims or GetConVar("hg_healanims") return anims and anims:GetBool() end

	local function Empty(wep)
		local list = wep.modeValues or {}
		for i = 1, 5 do if (list[i] or 0) > 0 then return false end end
		return true
	end

	-- something came out of the kit: thrown away once there is nothing left in it
	function KIT.Used(wep, ply)
		if not IsValid(wep) then return end
		wep:SetNetVar("modeValues", wep.modeValues)
		if not Empty(wep) or not wep.ShouldDeleteOnFullUse then return end
		if IsValid(ply) and ply:Alive() and ply:GetActiveWeapon() == wep then ply:SelectWeapon("weapon_hands_sh") end
		wep:Remove()
	end

	-- the bottle -----------------------------------------------------------
	PILL.think = function(ply, c, t)
		local wep = c.wep
		local kind = PillOf(c, wep:GetClass())
		local org = ply.organism
		if not org or not kind or not wep.modeValues then return end
		local slot = kind.slot or 1
		if not c.taken and t >= P.take then
			c.taken = true
			kind.dose(org, wep.modeValues[slot] or 0)
			wep.modeValues[slot] = 0
			wep:SetNetVar("modeValues", wep.modeValues)
			if kind.post and wep.PostHeal then wep:PostHeal(ply, wep.mode) end
			if not ply:Alive() then return end
		end
		if not c.put and t >= P.put then
			c.put = true
			if not kind.kit then wep:SpawnGarbage(nil, nil, kind.garbage) end
		end
		if c.put and c.tap and c.tap > c.at + P.put + 0.1 then C.Stop(ply, true) end
	end

	function G.Swallow(wep, from)
		local ply = wep:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() then return false end
		if C.Is(ply) or ply.hgCraft then return true end
		local kind = PILLS[from or wep:GetClass()]
		if not kind or not Anims() or not ply.organism or not C.Fit(ply, wep) then return false end
		if (wep.modeValues and wep.modeValues[kind.slot or 1] or 0) <= 0 then return false end
		if (wep.hgInjectNext or 0) > CurTime() then return true end
		local run
		local function Over()
			if not IsValid(wep) then return end
			wep.hgInjectNext = CurTime() + 0.7
			if not run or not run.taken then return end
			if kind.kit then KIT.Used(wep, ply) return end
			if not run.put then wep:SpawnGarbage(nil, nil, kind.garbage) end
			if IsValid(ply) and ply:Alive() and ply:GetActiveWeapon() == wep then ply:SelectWeapon("weapon_hands_sh") end
			wep:Remove()
		end
		local ok = C.Start(ply, "med_pills", Over, Over, wep, from)
		run = ok and ply.hgCraft or nil
		return ok
	end

	-- the kit --------------------------------------------------------------
	local function Say(ply, text)
		if (ply.hgDressTold or 0) > CurTime() then return end
		ply.hgDressTold = CurTime() + 1.6
		ply:Notify(text, 2.5)
	end

	function KIT.Begin(wep)
		local ply = wep:GetOwner()
		if not IsValid(ply) or not ply:IsPlayer() or not Anims() or not ply.organism or not C.Fit(ply, wep) then return false end
		if C.Is(ply) or ply.hgCraft or ply.hgDress then return true end
		if (wep.hgInjectNext or 0) > CurTime() then return true end
		local org, mode, v = ply.organism, wep.mode or 1, wep.modeValues or {}
		if (v[mode] or 0) <= 0 then return true end
		if mode == 1 and not next(hg.Dress.Load(org, ply)) then return true end
		if mode == 3 and org.internalBleed - org.internalBleedHeal <= 0 then return true end
		if mode == 4 and not next(org.arterialwounds or {}) then Say(ply, "I'm not bleeding badly enough for a tourniquet.") return true end
		local fast = hg.occs and hg.occs.Active and hg.occs.Active(ply, "doctor")
		local ok = C.Start(ply, "kit_open", function()
			if not IsValid(wep) or not IsValid(ply) then return end
			if mode == 1 or mode == 4 then hg.Dress.Begin(wep, ply, ply, mode)
			elseif mode == 2 then G.Swallow(wep, "kit_pills")
			elseif mode == 3 then I.Begin(wep, "kit_txa")
			else I.Begin(wep, "kit_needle") end
		end, function() if IsValid(wep) then wep.hgInjectNext = CurTime() + 0.5 end end, wep, tostring(mode))
		-- (a doctor knows where everything is)
		if ok and fast then C.Jump(ply, 0.25) end
		return ok
	end

	-- somebody else ----------------------------------------------------------
	local ONCE = { weapon_painkillers = true, weapon_thiamine = true, weapon_betablock = true, weapon_needle = true, weapon_fury13 = true }
	local function Body(ent) return ent:IsPlayer() and IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent end
	local function Near(ply, ent) return IsValid(ent) and ent:WorldSpaceCenter():DistToSqr(ply:WorldSpaceCenter()) < 100 * 100 end

	-- what is done in one go gets the time to do it. true: taken care of
	function G.Once(wep, ent)
		local ply = wep:GetOwner()
		local class = wep:GetClass()
		if not IsValid(ply) or not ply:IsPlayer() or not Anims() or not IsValid(ent) then return false end
		if ply.hgCraft then return true end
		local kit = class == "weapon_medkit_sh" and (wep.mode == 2 or wep.mode == 5)
		if not ONCE[class] and not kit then return false end
		if ent:IsNPC() or not ent.organism or not C.Fit(ply, wep) or (wep.modeValues and wep.modeValues[kit and wep.mode or 1] or 0) <= 0 then return false end
		if kit and wep.mode == 2 and not ent.organism.otrub then return false end
		if class == "weapon_painkillers" and not IsValid(ent.organism.owner and ent.organism.owner.FakeRagdoll) then return false end
		if (wep.hgInjectNext or 0) > CurTime() then return true end
		ply:SetNW2Entity("hgGive", ent)
		local ok = C.Start(ply, "med_give", nil, nil, wep, kit and (wep.mode == 2 and "kit_pills" or "kit_needle") or class)
		if ok then ply.hgCraft.target = ent end
		return ok
	end
	GIVE.think = function(ply, c, t)
		local wep, ent = c.wep, c.target
		if not Near(ply, ent) or not ent.organism then C.Stop(ply) return end
		if c.done2 or t < GI.act then return end
		c.done2 = true
		-- (the rest of it goes on without the thing in the hand, if that is gone now)
		wep.hgInjectNext = CurTime() + GI.len
		wep.hgGiving = true
		if XP and XP.Helped and wep:GetClass() == "weapon_medkit_sh" then XP.Helped(ply, ent) end
		local done = wep:Heal(Body(ent), wep.mode)
		if IsValid(wep) then
			wep.hgGiving = nil
			if done and wep.PostHeal then wep:PostHeal(Body(ent), wep.mode) end
			wep:SetNetVar("modeValues", wep.modeValues)
		end
	end

	local giving = {}
	function G.Mark(ply, ent)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		if not giving[ply] then
			ply:SetNW2Entity("hgGive", ent)
			ply:SetNW2Bool("hgGiving", true)
		end
		giving[ply] = CurTime() + 0.2
	end
	hook.Add("Think", "hg_give", function()
		if next(giving) == nil then return end
		for ply, till in pairs(giving) do
			if not IsValid(ply) then giving[ply] = nil
			elseif CurTime() > till then
				giving[ply] = nil
				ply:SetNW2Bool("hgGiving", false)
			end
		end
	end)
end

---------------------------------------------------------------------------
-- the weapons
---------------------------------------------------------------------------
function G.Patch(SWEP, class)
	if SWEP.hgMed then return end
	local pills, kit = PILLS[class] and not PILLS[class].kit, class == "weapon_medkit_sh"
	if not pills and not kit then return end
	SWEP.hgMed = true
	local function Base(name)
		local own = SWEP[name]
		return function(self, ...) return (own or weapons.GetStored("weapon_bandage_sh")[name])(self, ...) end
	end
	local attack, draw, draw2, second = Base("PrimaryAttack"), Base("DrawWorldModel"), Base("DrawWorldModel2"), Base("SecondaryAttack")
	function SWEP:PrimaryAttack()
		if SERVER then
			if pills and G.Swallow(self) then return end
			if kit and KIT.Begin(self) then return end
		end
		if self.hgInjectNext and self.hgInjectNext > CurTime() then return end
		return attack(self)
	end
	if kit then
		-- (bandages and tourniquets go on somebody else the same way they go on yourself)
		function SWEP:SecondaryAttack()
			local owner = self:GetOwner()
			if SERVER and (self.mode == 1 or self.mode == 4) and IsValid(owner) and owner:IsPlayer() and not IsValid(self:GetNWEntity("fakeGun")) then
				local ent = hg.eyeTrace(owner).Entity
				if IsValid(ent) and ent.organism and not ent:IsNPC() then
					if owner:KeyPressed(IN_ATTACK2) and hg.GetCurrentCharacter(ent) ~= hg.GetCurrentCharacter(owner) and (self.modeValues[self.mode] or 0) > 0 then hg.Dress.Begin(self, owner, ent, self.mode) end
					return
				end
			end
			return second(self)
		end
	end
	if SERVER then return end
	local function Busy(self)
		local owner = self:GetOwner()
		if not IsValid(owner) then return false end
		if kit and owner.hgDress then return true end
		local c = owner.hgCraft
		return c and S[c.name] and S[c.name].holds and S[c.name].holds[class] and (c.w or 0) > 0
	end
	local hud = Base("DrawHUD")
	function SWEP:DrawHUD() if not Busy(self) or kit and self:GetOwner().hgDress then return hud(self) end end
	function SWEP:DrawWorldModel() if not Busy(self) and not (pills and IsValid(self:GetOwner()) and G.Carries(self:GetOwner())) then return draw(self) end end
	if kit then
		-- the whole body helps to carry it (cl_medkit_hold.lua)
		function SWEP:FracBody() if KIT.Body then return KIT.Body(self:GetOwner()) end end
	end
	function SWEP:DrawWorldModel2(hidden)
		local owner = self:GetOwner()
		if kit and not hidden and IsValid(owner) and KIT.DrawCarried and KIT.DrawCarried(owner, self) then return end
		if hidden or not Busy(self) then
			if not kit then return draw2(self, hidden) end
			-- (lying down it hangs from the hand by its strap)
			local down = IsValid(owner) and (owner:IsRagdoll() or owner:IsPlayer() and IsValid(owner.FakeRagdoll))
			self.ModelScale = IsValid(owner) and 0.84 or 1
			self.offsetVec, self.offsetAng = down and self.hangVec or self.heldVec, down and self.hangAng or self.heldAng
			return draw2(self, hidden)
		end
		if kit then
			if owner.hgDress and hg.Dress.DrawRoll then hg.Dress.DrawRoll(owner, self) end
			if not (owner.hgCraft and owner.hgCraft.name == "kit_open") then KIT.Hang(owner) end
		end
	end
end
hook.Add("PreRegisterSWEP", "hg_medscenes", function(swep, class) G.Patch(swep, class) end)
for _, class in ipairs({ "weapon_painkillers", "weapon_thiamine", "weapon_betablock", "weapon_medkit_sh" }) do
	local stored = weapons.GetStored(class)
	if stored then G.Patch(stored, class) end
end

-- lean, knees, where the eyes go ------------------------------------------
PILL.look = function(t)
	return 14 * E(t / 0.35) + 12 * E((t - P.twist + 0.2) / 0.3) + 10 * E((t - P.tip + 0.2) / 0.3)
		- 58 * E((t - P.toss) / 0.24) * (1 - E((t - P.take - 0.55) / 0.35)) - 36 * E((t - P.take - 0.4) / 0.4)
end
PILL.body = function(t) return 3 * E(t / 0.4) * (1 - E((t - P.toss) / 0.3)), 0.3 end
OPEN.look = function(t) return 40 * E(t / 0.35) * (1 - E((t - KO.hang) / 0.35)) end
OPEN.body = function(t) return 6 * E(t / 0.35) * (1 - E((t - KO.hang) / 0.4)), 0.6 * E(t / 0.35) * (1 - E((t - KO.hang) / 0.4)) end
GIVE.body = function(t) return 0, 0 end

if SERVER then return end

---------------------------------------------------------------------------
-- client: the hands
---------------------------------------------------------------------------
local X = I.Hands
local Right, Left, Pose, Mix, Dir, At, Tip, MouthOf, Lit, Rod, Clipped = X.Right, X.Left, X.Pose, X.Mix, X.Dir, X.At, X.Tip, X.MouthOf, X.Lit, X.Rod, X.Clipped
local BOTTLE, BAG, KITMDL = "models/bloocobalt/l4d/items/w_eq_pills.mdl", "models/zcity/other/bloodbag.mdl", "models/w_models/weapons/w_eq_medkit.mdl"
local BS = 0.72 -- how big the bottle is
local mien = {}
local function Mien() for n in pairs(mien) do mien[n] = nil end return mien end
local function Hand(ply, side)
	local b = ply:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local m = b and ply:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end
local function Bone(ent, name)
	local b = ent:LookupBone("ValveBiped.Bip01_" .. name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
	if b then return ent:GetBonePosition(b) end
end

-- held upright in the fist: b is where its top points
local function Upright(g, b, f) return Pose(g, -b, f) end

PILL.hands = function(ply, wpn, c, t, fr, H)
	c.n, c.wpn, c.class = FrameNumber(), wpn, wpn:GetClass()
	local kind = PillOf(c)
	local w = E(t / 0.36) * (1 - E((t - P.len + 0.42) / 0.4))
	c.w = w
	local breath = 0.15 * sin(t * 2.1)
	-- the right one: looks at it, rattles it, holds it for the other hand, tips it over
	local rattle = E((t - P.shake) / 0.08) * (1 - E((t - P.shake - 0.34) / 0.1))
	local read = Upright(At(fr, 13.2, 1.4, -2.6 + breath + 0.55 * sin(t * 44) * rattle), Dir(fr, 0.46, -0.04 + 0.12 * sin(t * 44) * rattle, 0.88), Dir(fr, 0.82, -0.58, -0.4))
	local push = Bump(t, P.twist - 0.04, 0.24) + Bump(t, P.twist + 0.2, 0.26)
	local held = Upright(At(fr, 12.8, 1.5, -7.6 - 0.35 * push + breath), Dir(fr, 0.16, -0.1, 1), Dir(fr, 0.74, -0.66, 0.05))
	local cup = At(fr, 14, -2.4, -8.8 + breath)
	local tap = Bump(t, P.tip + 0.14, 0.16) + Bump(t, P.tip + 0.36, 0.16)
	local b2 = Dir(fr, 0.3, -0.8, -0.52):GetNormalized()
	local tipped = Upright(cup + Dir(fr, 0, 0.8, 1.7) - b2 * (2.7 + 0.8 * tap) + fr.up * (0.4 * tap), b2, Dir(fr, 0.8, -0.1, 0.35))
	local low = Upright(At(fr, 11.6, 6.8, -11 + breath), Dir(fr, 0.15, -0.12, 1), Dir(fr, 0.9, -0.42, 0))
	local pose = Mix(E(t / 0.3), low, read)
	pose = Mix(E((t - P.twist + 0.28) / 0.26), pose, held)
	pose = Mix(E((t - P.tip + 0.24) / 0.26), pose, tipped)
	pose = Mix(E((t - P.toss + 0.06) / 0.3), pose, low)
	local fling
	if kind and kind.kit then
		-- back into the kit on the hip
		pose = Mix(E((t - P.put + 0.4) / 0.34), pose, Upright(At(fr, 8.4, -5.4, -16.5), Dir(fr, 0.3, 0.3, 0.9), Dir(fr, 0.1, -0.86, -0.5)))
		fling = 0
	else
		-- nothing in it any more: one look, and it is thrown over the side
		local empty = Upright(At(fr, 12.4, 4.2, -5.4 + 0.5 * sin(t * 46) * Bump(t, P.put - 0.34, 0.22)), Dir(fr, 0.3, -0.1, 0.94), Dir(fr, 0.84, -0.5, -0.2))
		pose = Mix(E((t - P.put + 0.56) / 0.26), pose, empty)
		pose = Mix(E((t - P.put + 0.12) / 0.14), pose, Pose(At(fr, 8.5, 19, -5.5), Dir(fr, 0.25, 0.62, -0.74), Dir(fr, 0.7, 0.62, 0.22)))
		fling = E((t - P.put + 0.03) / 0.08)
	end
	pose = Mix(E((t - P.len + 0.44) / 0.4), pose, Pose(At(fr, 11, 8.5, -14), Dir(fr, 0.3, 0.2, -0.9), Dir(fr, 0.85, -0.3, -0.35)))

	-- the left one: on the cap, pressed down and turned twice, then a bowl, then to the mouth
	local bu = -held.u
	local top = held.g + bu * (3.25 * BS)
	local onCap = E((t - P.twist + 0.3) / 0.26)
	local turn = -34 + 62 * (E((t - P.twist) / 0.18) - E((t - P.twist - 0.18) / 0.08) + E((t - P.twist - 0.26) / 0.2))
	local cf = Dir(fr, 0.62, 0.78, 0)
	local ca = cf:AngleEx(bu)
	ca:RotateAroundAxis(bu, turn)
	local off = E((t - P.open) / 0.12)
	local lp = LerpVector(onCap, At(fr, 10.5, -7.4, -10.5), top + bu * (1.15 - 0.2 * push + 2.6 * off) - fr.right * (1.6 * off))
	local lf, ln = LerpVector(onCap, Dir(fr, 0.8, 0.3, 0.1), ca:Forward()), LerpVector(onCap, Dir(fr, 0.1, 0.9, -0.4), -bu)
	local bowl = E((t - P.open - 0.1) / 0.24)
	lp = LerpVector(bowl, lp, cup - fr.up * (0.25 * tap))
	lf, ln = LerpVector(bowl, lf, Dir(fr, 0.6, 0.78, 0.06)), LerpVector(bowl, ln, Dir(fr, -0.18, 0.12, 1))
	local mouth = MouthOf(ply, fr)
	local toss = E((t - P.toss) / 0.2)
	local slap = Out((t - P.take + 0.1) / 0.09) * (1 - E((t - P.take - 0.08) / 0.2))
	lp = LerpVector(toss, lp, mouth + Dir(fr, 2.6 - 1.7 * slap, -0.5, -1.2 + 0.7 * slap))
	lf, ln = LerpVector(toss, lf, Dir(fr, -0.3, 0.9, 0.3)), LerpVector(toss, ln, Dir(fr, -0.8, -0.1, 0.6))
	-- flat on the chest while it goes down, and away
	local rest = E((t - P.take - 0.16) / 0.3)
	lp = LerpVector(rest, lp, At(fr, 7.4, -1.2, -4.6))
	lf, ln = LerpVector(rest, lf, Dir(fr, 0.12, 0.9, 0.28)), LerpVector(rest, ln, Dir(fr, -1, 0.05, 0.05))
	local down = E((t - P.take - 0.92) / 0.4)
	lp, lf, ln = LerpVector(down, lp, At(fr, 9.5, -8.6, -13.5)), LerpVector(down, lf, Dir(fr, 0.85, 0.25, -0.4)), LerpVector(down, ln, Dir(fr, 0, 0.95, -0.2))
	local curl = Lerp(onCap, 0.35, 0.62)
	curl = Lerp(bowl, curl, 0.34)
	curl = Lerp(toss, curl, 0.62)
	curl = Lerp(rest, curl, 0.3)
	c.mouthAt = mouth
	Left(ply, wpn, fr, H, lp, lf, ln, w, curl)
	C.Fx(c, t, P.take + 0.02, "dust", mouth, fr.fwd)
	C.Watch(c, fr, pose.g, lp)
	local over = E((t - P.tip + 0.24) / 0.26) * (1 - E((t - P.toss + 0.06) / 0.3))
	c.grip2 = 1 - fling
	Right(ply, wpn, fr, H, pose, w, Lerp(fling, 0.72, 0.12), nil, nil, 0.9 * over)
end

PILL.whole = function(t, c)
	local x = {}
	local read = E(t / 0.3) * (1 - E((t - P.twist + 0.2) / 0.25))
	local rattle = E((t - P.shake) / 0.1) * (1 - E((t - P.shake - 0.36) / 0.14))
	local push = Bump(t, P.twist - 0.04, 0.24) + Bump(t, P.twist + 0.2, 0.26)
	local back = E((t - P.toss - 0.02) / 0.22) * (1 - E((t - P.take - 0.72) / 0.3)) -- the head goes back
	local gulp = Bump(t, P.take + 0.22, 0.2) + 0.7 * Bump(t, P.take + 0.48, 0.18)
	local after = E((t - P.take - 0.8) / 0.3) * (1 - E((t - P.len + 0.4) / 0.35))
	local shiver = Bump(t, P.take + 0.86, 0.5) * sin(t * 26) -- (they taste of it)
	local throw = Bump(t, P.put - 0.14, 0.34)
	x.lean = 2 * read + 4 * push - 10 * back + 3.5 * gulp + 3 * after
	x.drop = 0.4 * push + 0.5 * gulp + 0.5 * after
	x.twist = 5 * rattle + 5 * push - 13 * throw
	x.roll = -3 * rattle + 3 * throw
	x.nod = 4 * read + 3 * push - 46 * back + 11 * gulp + 8 * after
	x.look = 9 * rattle + 7 * shiver - 14 * throw
	x.step = -1.6 * back
	return x
end
PILL.face = function(t, c)
	local f, w = Mien(), c.w or 0
	local open = E((t - P.toss - 0.02) / 0.16) * (1 - E((t - P.take - 0.02) / 0.08))
	local swallow = E((t - P.take - 0.02) / 0.1) * (1 - E((t - P.take - 0.7) / 0.2))
	local bitter = E((t - P.take - 0.62) / 0.2) * (1 - E((t - P.len + 0.5) / 0.4))
	local push = Bump(t, P.twist - 0.04, 0.24) + Bump(t, P.twist + 0.2, 0.26)
	f.probe = 0.45 * w * (1 - swallow) * (1 - bitter)
	f.grimace = max(0.35 * push, 0.55 * bitter) * w
	f.squint = max(0.7 * swallow, 0.55 * bitter) * w
	return f, 0.62 * open * w, max(0.9 * swallow, 0.3 * bitter) * w
end
PILL.after = function(ply, c, t, H)
	local pos, ang = Hand(ply, "R")
	if not pos then return end
	c.grip, c.u, c.side, c.f = pos + ang:Forward() * 3.5 + ang:Right() * 1.25, ang:Up(), ang:Right(), ang:Forward()
	-- (the thumb lies round it)
	if c.grip2 and H then H.ThumbTo(ply, "R", c.grip + c.side * 0.75 - c.f * 0.95 - c.u * 1.2, 0.9 * c.grip2 * (c.w or 0), 1.0) end
end

-- one pill: two halves of a ball with a rim
local function Pill(pos, n, col, lit)
	render.SetColorMaterial()
	local s = n:Cross(Vector(0.3, 0.8, 0.5)):GetNormalized()
	render.DrawSphere(pos - s * 0.13, 0.17, 8, 8, lit) render.DrawSphere(pos + s * 0.13, 0.17, 8, 8, lit)
	render.DrawSphere(pos, 0.18, 8, 8, lit)
end

function G.Bottle(c, grip, b, f, capped, only)
	local m = C.Model(c, "bottle", BOTTLE)
	if not m then return end
	local ang = f:AngleEx(b)
	local o = grip - b * (3 * BS)
	m:SetModelScale(BS)
	m:SetAngles(ang) m:SetPos(o)
	m:SetSkin(0)
	m:SetBodygroup(1, (capped or only) and 0 or 1)
	m:SetupBones()
	if only then Clipped(m, b, o + b * (5.05 * BS), function() m:DrawModel() end) else m:DrawModel() end
	return o + b * (5.6 * BS)
end

PILL.draw = function(ply, c, t)
	if not c.grip or (c.w or 0) <= 0 then return end
	local kind = PillOf(c)
	if not kind then return end
	local b = -c.u
	local lp, la = Hand(ply, "L")
	local mouthOf
	if t < P.put then mouthOf = G.Bottle(c, c.grip, b, c.f, t < P.open) end
	if not lp then return end
	local ln = la:Right()
	local palm = lp + la:Forward() * 3.9 + ln * 0.95
	-- the cap: flicked away to the side
	if t >= P.open and t < P.open + 1.3 then
		if not c.capPos then
			local fr = hg.FracHands.Frame(ply)
			c.capPos, c.capB, c.capF = palm + ln * 0.4, -ln, la:Forward()
			c.capV = ply:GetVelocity() + (fr and fr.fwd * 26 - fr.right * 62 + fr.up * 30 or vector_origin)
			c.capFloor = ply:GetPos().z + 0.4
		end
		local x = max(t - P.open - 0.05, 0)
		local at = c.capPos + c.capV * x - Vector(0, 0, 300 * x * x)
		local a = c.capF:AngleEx(c.capB)
		a:RotateAroundAxis(a:Right(), 760 * min(x, 0.5))
		if at.z < c.capFloor then at.z = c.capFloor c.capV = c.capV * 0.9 a = Angle(0, c.capF:Angle().y, 0) end
		G.Bottle(c, at - a:Up() * (2.6 * BS), a:Up(), a:Forward(), true, true)
	end
	-- two of them: out of the neck, down into the palm, and into the mouth
	if t >= P.tip + 0.2 and t < P.take then
		local lit = Lit(palm, kind.col[1], kind.col[2], kind.col[3])
		for i = 1, 2 do
			local x = (t - P.tip - 0.2 - (i - 1) * 0.22) / 0.13
			if x > 0 then
				local rest = palm + la:Forward() * (i == 1 and -0.5 or 0.35) + la:Up() * (i == 1 and 0.4 or -0.25)
				local from = (c.pillFrom and c.pillFrom[i]) or mouthOf or rest
				if x < 1 and mouthOf then
					c.pillFrom = c.pillFrom or {}
					c.pillFrom[i] = c.pillFrom[i] or Vector(mouthOf)
				end
				local at = x < 1 and LerpVector(x, from, rest) + ln * (0.8 * sin(x * pi)) or rest + ln * (0.5 * max(0, 1 - (x - 1) * 1.2) * abs(sin(x * 5)))
				local fly = E((t - P.take + 0.08) / 0.08)
				if fly > 0 and c.mouthAt then at = LerpVector(fly, at, c.mouthAt) end
				Pill(at, ln + la:Forward() * (i - 1.5), kind.col, lit)
			end
		end
	end
end

---------------------------------------------------------------------------
-- the kit
---------------------------------------------------------------------------
local kits = setmetatable({}, { __mode = "k" })
local function KitModel(ply, pos, ang, scale, open, v, out)
	local c = kits[ply]
	if not IsValid(c) then
		c = ClientsideModel(KITMDL, RENDERGROUP_OPAQUE)
		if not IsValid(c) then return end
		c:SetNoDraw(true)
		kits[ply] = c
	end
	c.used = CurTime()
	c:SetModelScale(scale)
	local lies = KIT.Lies and KIT.Lies(ang) or ang
		c:SetPos(pos) c:SetAngles(lies) c:SetRenderOrigin(pos) c:SetRenderAngles(lies)
	c:SetupBones()
	if (open or 0) > 0.01 and KIT.Open then KIT.Open(c, pos, ang, scale, open, v, out) else c:DrawModel() end
end
KIT.Draw = KitModel
timer.Create("hg_medkit_models", 5, 0, function()
	for ply, m in pairs(kits) do
		if not IsValid(ply) or not IsValid(m) or CurTime() - (m.used or 0) > 5 then SafeRemoveEntity(m) kits[ply] = nil end
	end
end)

-- where it hangs while the hands are busy with something out of it: on the left hip
local function HipOf(ply, fr)
	local p = Bone(ply, "L_Thigh")
	local q = Bone(ply, "Pelvis")
	if not p or not q then return end
	local side = -fr.right
	-- (flat against the hip, the cross to the outside)
	local up = (Vector(0, 0, 1) + side * 0.1):GetNormalized()
	return p + side * 5.6 + fr.fwd * 1.4 + Vector(0, 0, -2.4 + 0.25 * sin(CurTime() * 2.2)), (fr.fwd - up * fr.fwd:Dot(up)):AngleEx(up)
end
KIT.HipOf = HipOf
function KIT.Hang(ply)
	local fr = hg.FracHands and hg.FracHands.Frame(ply)
	if not fr then return end
	local pos, ang = HipOf(ply, fr)
	if pos then KitModel(ply, pos - ang:Up() * 2.8, ang, KIT.HipSize or 0.7) end
end

OPEN.hands = function(ply, wpn, c, t, fr, H)
	c.n, c.wpn, c.class = FrameNumber(), wpn, wpn:GetClass()
	local w = E(t / 0.32) * (1 - E((t - KO.len + 0.34) / 0.32))
	c.w = w
	local dig = E((t - KO.dig) / 0.14) * (1 - E((t - KO.out) / 0.16))
	local zip = E((t - KO.zip) / 0.26)
	local root = dig * sin((t - KO.dig) * 17)
	local hang = E((t - KO.hang) / 0.34)
	-- the bag against the belly, the opening up
	local mid = At(fr, 11.2 + 0.25 * root, -0.8 + 0.3 * sin(t * 13) * dig, -12.4 + 0.3 * root)
	local hip = HipOf(ply, fr) or mid
	c.bag, c.hang, c.dig = mid, hang, dig
	mid = LerpVector(hang, mid, hip + fr.right * 1)
	-- the left hand carries it from below, and takes it to the hip
	local lp = mid + Dir(fr, 0.2, -2.4, -3.9)
	lp = LerpVector(hang, lp, hip + Dir(fr, 2.6, -0.6, 1.8))
	Left(ply, wpn, fr, H, lp, LerpVector(hang, Dir(fr, 0.62, 0.75, 0.12), Dir(fr, 0.55, 0.1, -0.8)), LerpVector(hang, Dir(fr, -0.1, 0.05, 1), Dir(fr, -0.2, 1, 0)), w, 0.42)
	-- the right one: the zip along the top, then in up to the wrist, turning things over
	local zf = Dir(fr, 0.35, -0.55, -0.76)
	local pull = Pose(mid + Dir(fr, -1.7, -3.9 + 7.8 * zip, 3.5), Dir(fr, 0.75, 0.55, -0.1), zf)
	local inside = Pose(mid + Dir(fr, 0.3 + 0.9 * sin(t * 11), 0.6 + 1.8 * sin(t * 15.5), 3.3 - 0.8 * root), Dir(fr, 0.8, 0.5 + 0.3 * root, 0.1), Dir(fr, 0.12, -0.38, -0.92))
	local out = Pose(At(fr, 13, 3.4, -5.4), Dir(fr, 0.3, -0.3, -0.9), Dir(fr, 0.75, -0.62, 0.1))
	local pose = Mix(E((t - KO.dig + 0.12) / 0.16), pull, inside)
	pose = Mix(E((t - KO.out) / 0.2), pose, out)
	C.Watch(c, fr, pose.g, lp)
	Right(ply, wpn, fr, H, pose, w, Lerp(E((t - KO.out + 0.12) / 0.1), 0.62 - 0.3 * dig + 0.25 * root * dig, 0.8), nil, 0.85)
end
OPEN.after = PILL.after
OPEN.whole = function(t, c)
	local x = {}
	local dig = E((t - KO.dig) / 0.16) * (1 - E((t - KO.out) / 0.16))
	local zip = Bump(t, KO.zip, 0.3)
	local hang = Bump(t, KO.hang, 0.42)
	x.lean = 3 * dig + 2 * hang
	x.drop = 0.7 * dig + 0.5 * hang
	x.twist = -7 * zip + 4 * dig * sin(t * 9) + 11 * hang
	x.roll = 3 * dig - 3 * hang
	x.nod = 7 * dig
	x.look = 9 * dig * sin(t * 6.5) + 10 * hang
	return x
end
OPEN.face = function(t, c)
	local f, w = Mien(), c.w or 0
	f.probe = 0.55 * w
	f.grimace = 0.3 * Bump(t, KO.zip, 0.3) * w
	f.squint = 0.3 * E((t - KO.dig) / 0.2) * (1 - E((t - KO.out) / 0.2)) * w
	return f, 0, 0.08 * w
end
OPEN.draw = function(ply, c, t)
	local fr = hg.FracHands and hg.FracHands.Frame(ply)
	if not fr or not c.bag then return end
	local hip, ha = HipOf(ply, fr)
	if not hip then return end
	local k = c.hang or 0
	-- (it comes from where the hand had it)
	local w = c.w or 1
	-- the cross to the front, the top open to the one who looks in (cl_medkit_hold.lua)
	local front = (fr.right - fr.fwd * (0.05 * sin(t * 13) * (c.dig or 0))):AngleEx(fr.up - fr.fwd * 0.12)
	local size, small = KIT.Size or 0.84, KIT.HipSize or 0.7
	local pos = LerpVector(k, c.bag - front:Up() * (4.1 * size), hip - ha:Up() * 2.8)
	local ang = LerpAngle(k, front, ha)
	local st = KIT.State and KIT.State(ply)
	if t < 0.36 and st and st.bag then
		-- (from where it was carried)
		local x = E(t / 0.32)
		pos, ang = LerpVector(x, st.bag.p, pos), LerpAngle(x, KIT.Angles(st.bag), ang)
	end
	local mode, wpn = tonumber(c.info) or 1, c.wpn
	KitModel(ply, pos, ang, Lerp(k, size, small), E((t - KO.zip - 0.12) / 0.26) * (1 - E((t - KO.hang + 0.06) / 0.24)), IsValid(wpn) and (wpn.modeValues or wpn:GetNetVar("modeValues")), t > KO.out - 0.22 and mode or nil)
	-- what came out of it
	if t < KO.out - 0.08 or not c.grip then return end
	KIT.Item(c, mode, wpn)
end
function KIT.Item(c, mode, wpn)
	if mode == 2 then G.Bottle(c, c.grip, -c.u, c.f, true)
	elseif mode == 3 or mode == 5 then
		local kind = I.Kinds[mode == 3 and "kit_txa" or "kit_needle"]
		c.draw = 0
		X.DRAW[kind.tool](c, X.TOOLS[kind.tool], c.u, c.side, c.grip, 0, true, false, nil, wpn)
	else
		local m = C.Model(c, mode == 1 and "roll" or "band", mode == 1 and "models/fractured/bandage.mdl" or "models/fractured/tourniquet_roll.mdl")
		if not m then return end
		m:SetModelScale(mode == 1 and 0.9 or 1.05)
		m:SetPos(c.grip) m:SetAngles(c.f:AngleEx(c.u))
		m:SetupBones()
		m:DrawModel()
	end
end

---------------------------------------------------------------------------
-- somebody else: where it goes in, which way, and the hand that holds them
---------------------------------------------------------------------------
local LIMBS = { { "L_UpperArm", "L_Forearm", 2.0 }, { "R_UpperArm", "R_Forearm", 2.0 }, { "L_Thigh", "L_Calf", 3.5 }, { "R_Thigh", "R_Calf", 3.5 } }
local function Char(ent)
	if not IsValid(ent) then return end
	return ent:IsPlayer() and IsValid(ent.FakeRagdoll) and ent.FakeRagdoll or ent
end

-- point, needle's way, palm of the left hand, where that looks, its fingers
local function Where(c, ent, fr, what)
	if what == "mouth" then
		local hp, ha = Bone(ent, "Head1")
		if not hp then return end
		local front, up = ha:Right(), ha:Forward()
		local mouth = hp + front * 5.2 + up * 0.8
		local side = (fr.mid - hp):Dot(ha:Up()) > 0 and ha:Up() or -ha:Up()
		return mouth, (-front - up * 0.2):GetNormalized(), hp + front * 2.6 - up * 1.6 + side * 2.6, (-side + up * 0.3):GetNormalized(), (front * 0.5 + up * 0.8):GetNormalized()
	elseif what == "chest" then
		local sp, sa = Bone(ent, "Spine4")
		if not sp then sp, sa = Bone(ent, "Spine2") end
		if not sp then return end
		local front, up = sa:Right() * -1, sa:Forward()
		local side = sa:Up()
		if (fr.mid - sp):Dot(side) < 0 then side = -side end
		local spot = sp + front * 6.4 + side * 2.4 - up * 1.5
		return spot, -front, sp + front * 6.6 - side * 3 - up * 3.5, -front, (up * 0.6 - side * 0.7):GetNormalized()
	end
	if not c.limb then
		local best
		for i, l in ipairs(LIMBS) do
			local a, b = Bone(ent, l[1]), Bone(ent, l[2])
			if a and b then
				local d = ((a + b) / 2):DistToSqr(fr.R)
				if not best or d < best then best, c.limb = d, i end
			end
		end
	end
	local l = LIMBS[c.limb or 1]
	local a, b = Bone(ent, l[1]), Bone(ent, l[2])
	if not a or not b then return end
	local axis = (b - a):GetNormalized()
	local mid = (a + b) / 2
	local out = fr.R - mid
	out = (out - axis * out:Dot(axis)):GetNormalized()
	return mid + out * l[3], -out, mid - axis * 5.4 + out * (l[3] + 0.7), -out, (axis:Cross(out) * (axis:Cross(out):Dot(fr.right) < 0 and -1 or 1) + axis * 0.3):GetNormalized()
end

-- k: how far the hands are there, press: how far the thumb goes (0..1)
local function GiveHands(ply, wpn, c, fr, H, ent, what, w, k, press, tool)
	local spot, u, lp, ln, lf = Where(c, ent, fr, what)
	if not spot then return false end
	c.spot = spot
	local rest = Pose(At(fr, 13, 5, -7), Dir(fr, 0.3, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
	local f = (spot - fr.R):GetNormalized() * 0.4 + fr.up * 0.7 - fr.right * 0.25
	local goal
	if what == "mouth" then
		goal = Pose(spot - u * (3.2 - 1.2 * press), Dir(fr, 0.2, 0.75, -0.6), u)
	else
		goal = Tip(tool, spot, u, f, 3.4 - 4.6 * E((k - 0.6) / 0.4))
	end
	-- too far for the arm: you go in after it, until it is there
	if c.gapN ~= FrameNumber() then
		c.gapN = FrameNumber()
		local gap = goal.g:Distance(fr.R) - 21.5
		c.gap = clamp((c.gap or 0) + gap * min(FrameTime(), 0.05) * (k > 0.15 and 3.5 or 0), 0, 1 * 14)
	end
	local pose = Mix(E(k / 0.7), rest, goal)
	Left(ply, wpn, fr, H, LerpVector(E(k / 0.5), At(fr, 13, -6, -7), lp), LerpVector(E(k / 0.5), Dir(fr, 0.9, 0.2, 0), lf), LerpVector(E(k / 0.5), Dir(fr, 0, 0.5, -0.8), ln), w, 0.4)
	C.Watch(c, fr, pose.g, lp)
	Right(ply, wpn, fr, H, pose, w, what == "mouth" and 0.5 or 1)
	return true
end

-- down to them, as far as they lie: the back, the knees, the head to the spot
local function GiveBody(c, ply, press)
	local w = c.w or 0
	local at = c.spot
	if not at then return 0, 0 end
	local low = clamp((ply:EyePos().z - 20 - at.z) / 26, 0, 1)
	c.lowK = Lerp(1 - math.exp(-FrameTime() * 7), c.lowK or 0, low)
	low = c.lowK
	local lean, drop, tw, ro, sh, nod, look = C.Follow(c, 0, 0)
	local far = (c.gap or 0) * E((c.k or 1) / 0.6)
	return (4 + 24 * low + 3 * press + 0.9 * far) * w + lean * 0.5, (0.6 + 10 * low) * w + (drop or 0) * 0.4, (tw or 0) - 5 * press * w, ro or 0, sh or 0, (nod or 0) * 0.8, look or 0, (5 * low + 0.62 * far) * w, 0
end

GIVE.hands = function(ply, wpn, c, t, fr, H)
	local ent = Char(ply:GetNW2Entity("hgGive"))
	if not ent then return end
	c.n, c.wpn, c.class = FrameNumber(), wpn, wpn:GetClass()
	local w = E(t / 0.3) * (1 - E((t - GI.len + 0.36) / 0.34))
	c.w = w
	local pills = PILLS[c.info]
	c.p, c.draw, c.p0 = clamp((t - GI.act + 0.1) / 0.3, 0, 1), 1, 0
	local kind = not pills and I.Kinds[c.info]
	c.tool = kind and X.TOOLS[kind.tool]
	c.kind = kind
	c.press = Bump(t, GI.act - 0.16, 0.4)
	GiveHands(ply, wpn, c, fr, H, ent, pills and "mouth" or c.info == "weapon_fury13" and "limb" or "chest", w, E(t / (GI.act - 0.12)), c.press, c.tool)
end
GIVE.after = PILL.after
G.GripOf = PILL.after
GIVE.face = function(t, c)
	local f, w = Mien(), c.w or 0
	f.probe = 0.6 * w
	f.grimace = 0.45 * (c.press or 0) * w
	return f, 0, 0.1 * w
end
GIVE.draw = function(ply, c, t)
	if not c.grip then return end
	local pills = PILLS[c.info]
	if pills then
		if t < GI.act + 0.05 then
			local fin = Bone(ply, "R_Finger12") or c.grip
			Pill(fin + c.f * 0.5, c.side, pills.col, Lit(fin, pills.col[1], pills.col[2], pills.col[3]))
		end
	elseif c.tool and c.kind then
		X.DRAW[c.kind.tool](c, c.tool, c.u, c.side, c.grip, c.p or 0, t < GI.act - 0.34, false, IsValid(c.wpn) and c.wpn.Color or nil, c.wpn)
	end
end

local cbody = C.Body
C.BodyOld = C.BodyOld or cbody
function C.Body(ply)
	local c = ply.hgCraft
	if c and c.name == "med_give" then return GiveBody(c, ply, c.press or 0) end
	return C.BodyOld(ply)
end

---------------------------------------------------------------------------
-- as long as the key is held: into somebody else (needles), and the blood bag
---------------------------------------------------------------------------
local held = setmetatable({}, { __mode = "k" })
local function State(ply)
	local c = held[ply]
	if not c then c = { models = {}, w = 0, k = 0, at = CurTime() } held[ply] = c end
	return c
end
local function Drop(ply)
	local c = held[ply]
	if c then for _, m in pairs(c.models) do SafeRemoveEntity(m) end end
	held[ply] = nil
	ply.hgGive = nil
end
hook.Add("Think", "hg_give", function()
	for ply, c in pairs(held) do
		if not IsValid(ply) then for _, m in pairs(c.models) do SafeRemoveEntity(m) end held[ply] = nil
		elseif c.n and FrameNumber() - c.n > 30 or CurTime() - (c.seen or CurTime()) > 1 then Drop(ply) end
	end
end)

-- carried in the right hand, up where you see it and not at the end of an arm that hangs down:
-- needles and pens in the fist with the thumb on top, bottles by the neck
local carried = setmetatable({}, { __mode = "k" })
local function Empty(ply)
	local c = carried[ply]
	if c then for _, m in pairs(c.models) do SafeRemoveEntity(m) end end
	carried[ply] = nil
end
local function Carry(ply, wpn, kind, pills)
	local H, class, now = hg.FracHands, wpn:GetClass(), CurTime()
	local fr = H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return end
	local c = carried[ply]
	if c and (c.class ~= class or now - c.at > 0.4) then Empty(ply) c = nil end
	if not c then c = { models = {}, w = 0, at = now, draw = 1 } carried[ply] = c end
	local dt = clamp(now - c.at, 0, 0.1)
	c.at, c.n, c.class, c.wpn, c.kind, c.pills = now, FrameNumber(), class, wpn, kind, pills
	c.w = math.Approach(c.w, 1, dt / 0.4)
	local own = ply == LocalPlayer() and (not hg.ThroughOwnEyes or hg.ThroughOwnEyes())
	-- (lower while running, and it goes along with the steps a little)
	local v = ply:GetVelocity():Length2D()
	c.run = Lerp(1 - math.exp(-dt * 5), c.run or 0, clamp((v - 170) / 90, 0, 1))
	c.walk = Lerp(1 - math.exp(-dt * 5), c.walk or 0, clamp(v / 150, 0, 1))
	local x = own and 18 or 13.5
	local at = At(fr, x - 3 * c.run, 6.4 + 0.18 * sin(now * 0.9) + 0.3 * c.walk * sin(now * 5), (own and -0.8 or -5.8) + 0.16 * sin(now * 1.7) + 0.25 * c.walk * sin(now * 10) - 5 * c.run)
	local up = pills or kind.vial
	local pose = up and Pose(at, Dir(fr, -0.12, 0.2, -0.95), Dir(fr, 0.8, -0.58, 0.05)) or Pose(at, Dir(fr, 0.42, -0.42, -0.8), Dir(fr, 0.82, -0.5, 0.2))
	Right(ply, wpn, fr, H, pose, E(c.w), up and (pills and 0.6 or 0.68) or 0.86, nil, nil, nil, true)
	local o = ply.fracFingers and ply.fracFingers.R
	if o then o.localw, o.local_ = 0.9, up and Vector(3.3, pills and 2.6 or 2.1, 1.2) or Vector(3.1, 1.5, 2.2) end
end
-- is it drawn like that now?
function G.Carries(ply)
	local c = carried[ply]
	return c ~= nil and FrameNumber() - c.n <= 1
end

-- called by the medical weapons before their arms are set (FracHold). true: these are the hands now
function G.Hold(ply, wpn, ent)
	if ent ~= ply or ply.hgDress then return end
	if KIT.Carry and wpn:GetClass() == "weapon_medkit_sh" then KIT.Carry(ply, wpn) end
	local bag = wpn:GetClass() == "weapon_bloodbag"
	local kind = I.Kinds[wpn:GetClass()]
	local pills = PILLS[wpn:GetClass()]
	if kind or pills then Carry(ply, wpn, kind, pills) end
	if ply.hgCraft then return end
	if not bag and not kind and wpn:GetClass() ~= "weapon_medkit_sh" then return end
	local giving = ply:GetNW2Bool("hgGiving", false)
	local want = giving and 1 or bag and (wpn:GetHolding() or 0) > 0 and 1 or 0
	local c = held[ply]
	if want == 0 and not c then return end
	c = c or State(ply)
	local now = CurTime()
	local dt = clamp(now - c.at, 0, 0.1)
	c.at, c.seen = now, now
	c.k = math.Approach(c.k, want, dt / (bag and (want == 1 and 0.95 or 0.6) or (want == 1 and 0.42 or 0.35)))
	c.w = E(c.k / 0.3)
	if c.k <= 0 then
		if want == 0 then Drop(ply) end
		return
	end
	local H = hg.FracHands
	local fr = H.Frame(ply)
	if not fr then return end
	ply.hgGive = c
	c.n, c.wpn, c.class = FrameNumber(), wpn, wpn:GetClass()
	if giving then c.other = Char(ply:GetNW2Entity("hgGive")) end
	if bag then return G.BagHands(ply, wpn, c, fr, H, giving) end
	local other = c.other
	if not IsValid(other) then return end
	kind = kind or I.Kinds.kit_txa
	c.kind, c.tool = kind, X.TOOLS[kind.tool]
	local v = wpn.modeValues or wpn:GetNetVar("modeValues")
	c.draw, c.p = 1, 1 - clamp((istable(v) and tonumber(v[kind.slot or 1]) or 1) / (kind.full or 1), 0, 1)
	c.press = want * (0.5 + 0.12 * sin(now * 5))
	return GiveHands(ply, wpn, c, fr, H, other, "limb", c.w, c.k, c.press, c.tool)
end

-- the crook of an arm, seen by the one who needs it
local function Crook(ent, side)
	local e, ea = Bone(ent, side .. "_Forearm")
	local h = Bone(ent, side .. "_Hand")
	if not e or not h then return end
	return e, (h - e):GetNormalized(), ea
end

-- the bag hangs from the right hand with the tubes down: high to give, low to take
function G.BagHands(ply, wpn, c, fr, H, giving)
	local now = CurTime()
	local give = wpn:GetNetVar("mode", 2) ~= 2
	c.give = give
	c.k2 = math.Approach(c.k2 or (give and 1 or 0), give and 1 or 0, FrameTime() * 2.4)
	local hi = E(c.k2)
	local k, w = c.k, c.w
	local needle = E((k - 0.18) / 0.24) -- at the arm
	local lift = E((k - 0.55) / 0.4) -- and up, or down
	c.stuck = max(c.stuck or 0, E((k - 0.42) / 0.06)) * (k > 0.3 and 1 or 0)
	c.prick = (c.prickAt and now - c.prickAt < 0.6) and 1 - (now - c.prickAt) / 0.6 or 0
	if c.stuck > 0.5 and not c.was then c.was, c.prickAt = true, now ply:EmitSound("snd_jack_hmcd_needleprick.wav", 45, 120, 0.5) end
	if c.stuck < 0.5 then c.was = nil end
	local sway = sin(now * 1.7)
	local spot
	if giving and IsValid(c.other) then
		-- the other hand on their arm, thumb on the needle
		local e, along = Crook(c.other, (function()
			local l, r = Bone(c.other, "L_Forearm"), Bone(c.other, "R_Forearm")
			return l and r and l:DistToSqr(fr.L) < r:DistToSqr(fr.L) and "L" or "R"
		end)())
		if not e then return end
		local out = fr.mid - e
		out = (out - along * out:Dot(along)):GetNormalized()
		spot = e + along * 1.6 + out * 1.7
		c.spot = spot
		Left(ply, wpn, fr, H, LerpVector(needle, At(fr, 13, -6, -8), spot + out * 0.9), LerpVector(needle, Dir(fr, 0.9, 0.2, 0), (along:Cross(out) * (along:Cross(out):Dot(fr.right) < 0 and -1 or 1) + fr.fwd * 0.4):GetNormalized()), LerpVector(needle, Dir(fr, 0, 0.5, -0.8), -out), w, 0.45)
	else
		-- the own arm: across the front, the crook turned up; the fist works while it is let out
		local pump = (1 - hi) * lift * (0.5 + 0.5 * sin(now * 3.4))
		local palm = At(fr, 14.5, -3.4 + 0.3 * sway, -9.4 + 0.25 * sway - 1.6 * lift * (1 - hi))
		local wrist, elbow, ang = Left(ply, wpn, fr, H, palm, Dir(fr, 0.55, 0.82, 0.05), Dir(fr, -0.35, 0.15, 0.95), w, 0.35 + 0.55 * max(pump, c.prick, needle * (1 - lift)))
		local along = (wrist - elbow):GetNormalized()
		local up = (fr.up - along * fr.up:Dot(along)):GetNormalized()
		spot = elbow + along * 2.4 + up * 1.55
		c.spot = nil
	end
	c.at2 = spot
	-- the right one: brings the needle, then takes the bag where it has to be
	local stick = Pose(spot + Dir(fr, 1.4, 3.0, 1.5), Dir(fr, -0.35, -0.65, -0.6), Dir(fr, 0.55, -0.75, -0.1))
	local rest = Pose(At(fr, 12, 5, -8), Dir(fr, 0.1, 0.2, -1), Dir(fr, 0.8, -0.6, 0))
	-- (your own eyes have to see it: over the head or down at the hip it was out of the picture)
	local own = ply == LocalPlayer() and (not hg.ThroughOwnEyes or hg.ThroughOwnEyes())
	local high = Pose(own and At(fr, 17.5 + 0.3 * sway, 7.5, 4.5 + 0.3 * sin(now * 1.1)) or At(fr, 11.5 + 0.3 * sway, 13.5, 13.5 + 0.3 * sin(now * 1.1)), Dir(fr, -0.1, 0.95, -0.12), Dir(fr, 0.35, 0.05, 0.92))
	local low = Pose(own and At(fr, 16.5, 8 + 0.3 * sway, -6.5) or At(fr, 8.5, 11.5 + 0.3 * sway, -17.5), Dir(fr, 0.15, 0.9, -0.2), Dir(fr, 0.55, 0.05, -0.8))
	local pose = Mix(needle, rest, stick)
	pose = Mix(lift, pose, Mix(hi, low, high))
	-- (out to the side on the way, not past the own eyes)
	local arc = sin(lift * pi)
	pose = Pose(pose.g + Dir(fr, 3.5 * arc, 6 * arc, 0), pose.u, pose.f)
	c.lift, c.hi, c.needle = lift, hi, needle
	c.press = needle * (1 - lift)
	C.Watch(c, fr, At(fr, 13, 2, -8), At(fr, 14, -2, -9))
	Right(ply, wpn, fr, H, pose, w, 0.82, nil, nil, 0.85 * needle * (1 - lift))
	return true
end

local function BagBody(c, ply)
	local w, hi, lift = c.w or 0, c.hi or 0, c.lift or 0
	local now = CurTime()
	local l, d, tw, ro, sh, nod, look = 0, 0, 0, 0, 0, 0, 0
	if c.spot then l, d, tw, ro, sh, nod, look = GiveBody(c, ply, c.press or 0) end
	local glance = E((sin(now * 0.55) - 0.2) / 0.35) * lift -- (now and then up at the bag)
	local up, down = lift * hi, lift * (1 - hi)
	return l + (4 * (1 - lift) - 3 * up + 5 * down + 5 * (c.prick or 0) + 0.7 * sin(now * 1.6)) * w,
		d + (0.5 + 1.6 * down + 0.8 * (c.prick or 0)) * w,
		tw + (6 * (1 - lift) + 5 * up - 6 * down) * w,
		ro + (-3.5 * up + 4 * down) * w,
		sh + (-0.8 * up + 0.9 * down) * w,
		nod + ((c.spot and 0 or 16) * (1 - glance * hi) - 26 * glance * hi + 5 * glance * (1 - hi)) * w,
		look + ((c.spot and 0 or 6) - 20 * glance) * w, 0, 0
end

-- the own eyes go to the needle, and up at the bag now and then
local function LookAtIt(ply, view)
	local c = ply.hgGive
	if not c or c.class ~= "weapon_bloodbag" or c.spot or not view.angles then return end
	if hg.ThroughOwnEyes and not hg.ThroughOwnEyes() then return end
	local lift, hi = c.lift or 0, c.hi or 0
	c.view = Lerp(1 - math.exp(-FrameTime() * 9), c.view or 0, 30 * (1 - lift) + lift * Lerp(hi, 20, 5) - 9 * (c.prick or 0))
	view.angles.p = clamp(view.angles.p + c.view * (c.w or 0), -89, 89)
end
hook.Add("PostHGCalcView", "hg_give", LookAtIt)
hook.Add("PostPostHGCalcView", "hg_give", LookAtIt)

function G.Body(ply)
	local c = ply.hgGive
	if not c then return end
	if c.class == "weapon_bloodbag" then return BagBody(c, ply) end
	return GiveBody(c, ply, c.press or 0)
end

function G.Face(ply)
	local c = ply.hgGive
	if not c then return end
	local f, w = Mien(), c.w or 0
	f.probe = 0.5 * w
	f.grimace = max(0.85 * (c.prick or 0), 0.3 * (c.press or 0)) * w
	f.squint = (c.prick or 0) * w
	-- (blood going out of you is felt)
	if c.class == "weapon_bloodbag" and not c.give and not c.spot then f.dead = 0.35 * (c.lift or 0) * w end
	return f, 0, 0.6 * (c.prick or 0) * w
end

-- as soon as the arms are solved: later on the bones are back where the animation has them
function G.AfterIK(ply)
	local a, b, n = carried[ply], held[ply], FrameNumber()
	if a and a.n == n then PILL.after(ply, a) end
	if b and b.n == n then PILL.after(ply, b) end
	if KIT.AfterIK then KIT.AfterIK(ply) end
end
hook.Add("PostDrawOpaqueRenderables", "hg_give", function(depth, sky)
	if depth or sky then return end
	for ply, c in pairs(carried) do
		if not IsValid(ply) or not IsValid(c.wpn) or FrameNumber() - c.n > 60 then Empty(ply)
		elseif G.Carries(ply) and not G.Gives(ply) and not (ply.hgCraft and (ply.hgCraft.w or 0) > 0) then
			if c.pills then
				if c.grip then G.Bottle(c, c.grip, -c.u, c.f, true) end
			elseif c.grip and c.kind.vial then
				X.Vial(c, c.kind.vial, c.grip - c.u * 1.0, -c.u, c.f)
			elseif c.grip then
				local v = c.wpn:GetNetVar("modeValues") or c.wpn.modeValues
				c.p = 1 - clamp(istable(v) and tonumber(v[1]) or 1, 0, 1)
				X.DRAW[c.kind.tool](c, X.TOOLS[c.kind.tool], c.u, c.side, c.grip, c.p, c.p < 0.01, false, c.wpn.Color, c.wpn)
			end
		end
	end
	if next(held) == nil then return end
	for ply, c in pairs(held) do
		if IsValid(ply) and c.n and FrameNumber() - c.n <= 1 and IsValid(c.wpn) and (c.w or 0) > 0 then
			if c.class == "weapon_bloodbag" then G.DrawBag(ply, c)
			elseif c.tool and c.kind and c.grip then
				-- (until it has got there it is drawn on its way: cl_medkit_hold.lua)
				local st = KIT.State and KIT.State(ply)
				if c.class == "weapon_medkit_sh" and not (st and st.bag) then KIT.Hang(ply) end
				X.DRAW[c.kind.tool](c, c.tool, c.u, c.side, c.grip, c.p or 0, (c.k or 0) < 0.45, false, c.wpn.Color, c.wpn)
			end
		end
	end
end)

-- is the thing drawn by this now, and not by itself?
function G.Gives(ply) local c = ply.hgGive return c ~= nil and c.n ~= nil and FrameNumber() - c.n <= 1 and (c.w or 0) > 0 end
function G.Draws(ply) return G.Gives(ply) or G.Carries(ply) end

function G.DrawBag(ply, c)
	local m = C.Model(c, "bag", BAG)
	if not m or not c.grip then return end
	local v = c.wpn:GetNetVar("modeValues")
	local full = clamp(istable(v) and tonumber(v[1]) or c.wpn:GetHasBlood() and 1 or 0, 0, 1)
	c.level = Lerp(1 - math.exp(-FrameTime() * 5), c.level or full, full)
	if abs(full - (c.fullWas or full)) > 0.0005 then c.flowAt = CurTime() end
	c.fullWas = full
	-- it hangs from the fist: the flat end up, the tubes down. It swings a little
	local swing = 0.10 * sin(CurTime() * 2.3) + clamp(ply:GetVelocity():Length2D() / 900, 0, 0.3) * sin(CurTime() * 6)
	local hang = Vector(0, 0, -1) + c.side * swing
	hang:Normalize()
	local face = c.side - hang * c.side:Dot(hang)
	if face:LengthSqr() < 0.05 then face = c.f - hang * c.f:Dot(hang) end
	face:Normalize()
	local s = 0.92
	local pos = c.grip + hang * (4.6 * s)
	local ang = face:AngleEx(hang)
	m:SetModelScale(s)
	m:SetPos(pos) m:SetAngles(ang)
	-- as much of it is full as there is in it
	local surf = pos + hang * Lerp(c.level, 5.4 * s, -5.2 * s)
	if c.level > 0.01 then
		m:SetBodygroup(0, 0) m:SetupBones()
		Clipped(m, hang, surf, function() m:DrawModel() end)
	end
	if c.level < 0.99 then
		m:SetBodygroup(0, 1) m:SetupBones()
		Clipped(m, -hang, surf, function() m:DrawModel() end)
	end
	-- the tube: down from the bag and into the arm, red once it runs
	local to = c.at2
	if not to then return end
	local from = pos + hang * (6.2 * s)
	local stuck = (c.stuck or 0) > 0.5
	local tip = to
	if not stuck then tip = LerpVector(c.needle or 0, from + hang * 7 + c.side * 1.5, to + Vector(0, 0, 1.4)) end
	local runs = stuck and CurTime() - (c.flowAt or 0) < 0.5
	c.run = math.Approach(c.run or 0, runs and 1 or 0, FrameTime() * 1.6)
	local len = from:Distance(tip)
	local slack = max(3, 9 - len * 0.18)
	local lit, red = Lit(tip, 205, 198, 190), Lit(tip, 128, 12, 12)
	render.SetColorMaterial()
	local n, last = 14, from
	for i = 1, n do
		local x = i / n
		local p = LerpVector(x, from, tip) - Vector(0, 0, slack * sin(x * pi) * (0.4 + 0.6 * x))
		local on = c.give and x <= c.run or not c.give and 1 - x <= c.run
		render.DrawBeam(last, p, 0.34, 0, 1, on and c.run > 0 and red or lit)
		last = p
	end
	-- the needle and its wings
	local dir = (ply == LocalPlayer() and -c.side or -c.side)
	Rod(tip - hang * 0.9, tip + hang * 0.25, 0.09, 0.03, 196, 200, 206)
	Rod(tip - hang * 0.9 + dir * 0.5, tip - hang * 0.9 - dir * 0.5, 0.12, 0.12, 60, 120, 200)
	if stuck then
		render.SetColorMaterial()
		render.DrawSphere(tip, 0.12, 6, 6, Lit(tip, 120, 8, 8))
	end
end