-- Injections, as movements instead of a bar that fills up.
--
--   wrist   the left arm comes up in front of you, the sleeve is rolled up in one go, the cap is
--           bitten off, the needle goes into the arm, the fist closes
--   vial    the same, but what is injected is drawn out of a little bottle in the left hand first
--   chest   the left hand feels for the spot over the heart, the needle goes in there
--   neck    into the right side of the neck, the head leans away from it
--
-- One press of the attack key starts it, walking is allowed. In the arm it is up to you how much:
-- the plunger only goes down while the attack key is held (I.Full seconds for all of it). Let go
-- and it stops, hold again and it goes on, wait a moment (or press the other one) and the needle
-- comes out with the rest still in it. In a ragdoll, without the left hand or with hg_healanims 0
-- it goes in the same way, only without the hands.
--
-- The hands run on the clock of sh_craft_hands.lua, the sleeve is drawn by cl_sleeve.lua.

hg = hg or {}
hg.Inject = hg.Inject or {}
local I = hg.Inject
local C = hg.Craft
if not C then return end
local S = C.Scenes

local IsValid, CurTime, FrameNumber = IsValid, CurTime, FrameNumber
local sin, cos, clamp, pi, min, max = math.sin, math.cos, math.Clamp, math.pi, math.min, math.max
local function E(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end
local function Out(x) x = clamp(x, 0, 1) return 1 - (1 - x) * (1 - x) end

---------------------------------------------------------------------------
-- what is injected where. tool: how it looks and is held (TOOLS below)
-- dose(org, k, wep, owner): k of a full one, called while the thumb goes down
-- once: everything at the first drop
---------------------------------------------------------------------------
local function Opioid(kind, much, cap)
	return function(org, k, wep, owner)
		org.opioidType = kind
		org.analgesiaAdd = min(org.analgesiaAdd + k * much, cap)
		if hg.DrugMix then hg.DrugMix.Opioid(org, kind, k * much) end
		owner.injectedinto = owner.injectedinto or {}
		owner.injectedinto[org.owner] = (owner.injectedinto[org.owner] or 0) + k * much
	end
end

I.Kinds = {
	weapon_morphine = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("morphine", 1, 4) },
	weapon_fentanyl = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("fentanyl", 1, 4) },
	weapon_heroin = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("heroin", 15, 10) },
	weapon_thebaine = { scene = "inject_vial", vial = "models/fractured/vial_thebaine.mdl", tool = "syringe", feel = "warm", dose = function(org, k) hg.Drugs.Give(org.owner, "thebaine", k) end },
	weapon_oxymorphone = { scene = "inject_vial", vial = "models/fractured/vial_oxymorphone.mdl", tool = "syringe", feel = "warm", dose = function(org, k) hg.Drugs.Give(org.owner, "oxymorphone", k) end },
	weapon_ketamine = { scene = "inject_vial", vial = "models/fractured/vial_ketamine.mdl", tool = "syringe", feel = "clear", dose = function(org, k) hg.Drugs.Give(org.owner, "ketamine", k) end },
	weapon_adrenaline = { scene = "inject_wrist", tool = "syringe", feel = "rush", dose = function(org, k) org.adrenalineAdd = math.Approach(org.adrenalineAdd, 4, k * 4) org.hgEpi = (org.hgEpi or 0) + k end },
	weapon_naloxone = { scene = "inject_wrist", tool = "syringe", feel = "clear", dose = function(org, k) org.naloxoneadd = min(org.naloxoneadd + k, 1) end },
	weapon_mannitol = { scene = "inject_wrist", tool = "syringe", feel = "clear", dose = function(org, k) org.mannitol = math.Approach(org.mannitol, 4, k * 2) end },
	weapon_fury16 = { scene = "inject_wrist", tool = "pen", feel = "rush", first = function(org, ent) if org.berserk >= 0.4 then hg.ExplodeHead(ent) end end,
		dose = function(org, k) org.noradrenaline = org.noradrenaline + 1.25 * k end },
	weapon_fury13 = { scene = "inject_neck", tool = "pen", feel = "fury", once = true, first = function(org, ent) if org.noradrenaline >= 0.4 then hg.ExplodeHead(ent) end end,
		dose = function(org, _, _, _, ent)
			if ent.PlayerClassName ~= "furry" then
				org.berserk = org.berserk + 2
			else
				org.o2["curregen"] = 0
				org.o2["regen"] = 0
				org.poison4 = CurTime()
				org.internalBleed = org.internalBleed + 10
			end
		end },
	weapon_needle = { scene = "inject_chest", tool = "pen", feel = "air", once = true, dose = function(org)
			org.needle = 1
			if not (org.lungsR[2] == 1 or org.lungsL[2] == 1) then org[math.random(2) == 1 and "lungsR" or "lungsL"][2] = 1 end
		end },
}
-- out of a first aid kit (sh_medscenes.lua). slot: which of its supplies, full: how much is a whole one
I.Kinds.kit_txa = { scene = "inject_wrist", tool = "syringe", feel = "clear", slot = 3, full = 10, kit = true, dose = function(org, k)
	org.internalBleedHeal = org.internalBleedHeal + min(k * 10, max(org.internalBleed - org.internalBleedHeal, 0))
end, enough = function(org) return org.internalBleed - org.internalBleedHeal <= 0.001 end, cost = function(ply) return hg.occs and hg.occs.DoctorMedCost and hg.occs.DoctorMedCost(ply) or 1 end }
I.Kinds.kit_needle = { scene = "inject_chest", tool = "pen", feel = "air", slot = 5, kit = true, once = true, dose = I.Kinds.weapon_needle.dose }
local KINDS = I.Kinds

local HOLDS = { weapon_medkit_sh = true }
for class, k in pairs(KINDS) do if not k.kit then HOLDS[class] = true end end

-- which one a scene is about: the weapon itself, or what was taken out of the kit
local function KindOf(c, class) return c and c.info and KINDS[c.info] or KINDS[class or c.class] end
local function Has(wep, kind) return (wep.modeValues and tonumber(wep.modeValues[kind.slot or 1]) or 0) / (kind.full or 1) end
local function Keep(wep, kind, k) wep.modeValues[kind.slot or 1] = k * (kind.full or 1) end

-- how long it takes until everything is in, with the key held down all the time
I.Full = 4.5

-- the moments of each one, in seconds
local T = {
	-- up, rolled: the sleeve. hold: here it waits for you. put: the tool is out of the hand, down: the sleeve is rolled
	-- down again. fill, filled: the needle in the bottle
	inject_wrist = { up = 0.4, rolled = 1.36, cap = 1.9, stab = 2.95, press = 3.22, hold = 3.7, done = 3.74, pull = 3.9, put = 4.34, down = 4.6, len = 6.6 },
	inject_vial = { up = 0.4, rolled = 1.36, cap = 1.9, fill = 2.3, filled = 3.6, stab = 4.65, press = 4.92, hold = 5.4, done = 5.44, pull = 5.6, put = 6.04, down = 6.3, len = 8.3 },
	inject_chest = { cap = 1.12, stab = 2.02, press = 2.32, done = 3.42, pull = 3.56, put = 3.98, len = 5.1 },
	inject_neck = { cap = 1.12, stab = 1.86, press = 2.02, done = 2.72, pull = 2.86, put = 3.06, len = 5.0 },
}
I.Times = T

local CLOTH, CLOTH2 = "npc/footsteps/softshoe_generic6.wav", "snd_jack_hmcd_bandage.wav"
local BITE, PRICK, HISS, GLASS = "physics/plastic/plastic_box_impact_soft2.wav", "snd_jack_hmcd_needleprick.wav", "snd_jack_sss.wav", "physics/glass/glass_impact_soft2.wav"

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	-- what one drop too many of these does to somebody is counted for whoever gave it
	local function Harm(kind, by, to, ent, k, group)
		if kind.feel ~= "warm" or (by.injectedinto and by.injectedinto[to] or 0) <= 1 then return end
		local dmg = DamageInfo()
		dmg:SetAttacker(by)
		hook.Run("HomigradDamage", to, dmg, group, ent, k * (zb and zb.MaximumHarm or 1))
	end
	local function First(wep, kind, org, ent)
		if kind.first then kind.first(org, ent) end
		if wep.poisoned2 then
			org.poison4 = CurTime()
			wep.poisoned2 = nil
		end
	end

	-- as much as you want of it: only while the key is held
	local function Flow(ply, c, wep, kind, org, dt, tm)
		local held = c.held or ply:IsBot()
		local left = Has(wep, kind)
		c.flow = math.Approach(c.flow or 0, held and 1 or 0, dt * (held and 2.6 or 9))
		if held then c.idle, c.used = 0, true else c.idle = (c.idle or 0) + dt end
		local out = c.held2 or c.idle > (c.used and 1.1 or 3.5) or kind.enough and kind.enough(org)
		local k = min(dt / I.Full * c.flow, left)
		if k > 0 then
			if not c.first then
				c.first = true
				First(wep, kind, org, ply)
				if not ply:Alive() then return end
			end
			kind.dose(org, k, wep, ply, ply)
			Harm(kind, ply, ply, ply, k, HITGROUP_LEFTARM)
			if (c.hiss or 0) < CurTime() then
				c.hiss = CurTime() + 0.7
				ply:EmitSound(HISS, 40, math.random(196, 206), 0.25)
			end
			if kind.cost then k = k * kind.cost(ply) end
			left = max(left - k, 0)
			if left <= 0.001 then left, out = 0, true ply:EmitSound(BITE, 42, 205, 0.4) end
			Keep(wep, kind, left)
			if (c.told or 0) < CurTime() then
				c.told = CurTime() + 0.1
				wep:SetNetVar("modeValues", wep.modeValues)
			end
		end
		if not out then return end
		c.over = true
		wep:SetNetVar("modeValues", wep.modeValues)
		C.Jump(ply, tm.done)
	end

	-- the same without the hands, and into somebody else: every tick the key is held
	function I.Into(wep, ent)
		local by, kind = wep:GetOwner(), KINDS[wep:GetClass()]
		local org = ent.organism
		local left = Has(wep, kind)
		if not org or not IsValid(org.owner) or left <= 0 then return end
		local now = CurTime()
		local dt = now - (wep.hgInto or 0)
		wep.hgInto = now
		local body = hg.GetCurrentCharacter(org.owner)
		local self = IsValid(by) and hg.GetCurrentCharacter(by) == body
		if self then wep:SetHolding(min(wep:GetHolding() + 5, 50)) end
		if dt > 0.25 or wep.hgIntoWho ~= org.owner then
			wep.hgIntoWho, wep.hgIntoAt, wep.hgIntoIn = org.owner, now, nil
			return
		end
		-- (the hand has to get there first)
		local x = now - wep.hgIntoAt - 0.5
		if x <= 0 then return end
		if not wep.hgIntoIn then
			wep.hgIntoIn = true
			body:EmitSound(PRICK, 60, math.random(95, 105))
			First(wep, kind, org, ent)
			if not IsValid(org.owner) or not org.owner:Alive() then return end
		end
		local k = min(dt / I.Full * min(x / 0.5, 1), left)
		kind.dose(org, k, wep, by, ent)
		Harm(kind, by, org.owner, body, k, HITGROUP_RIGHTARM)
		left = left - k
		if left <= 0.001 then left = 0 end
		Keep(wep, kind, left)
		if left > 0 then return end
		if kind.tool == "pen" then wep:SpawnGarbage(nil, nil, nil, wep.Color, "2211")
		elseif kind.tool == "syrette" then wep:SpawnGarbage(nil, nil, nil, wep.Color) end
		if by:IsPlayer() and by:Alive() and by:GetActiveWeapon() == wep then by:SelectWeapon("weapon_hands_sh") end
		wep:Remove()
	end

	local function Think(ply, c, t, dt)
		local wep, tm = c.wep, T[c.name]
		local kind = KindOf(c, wep:GetClass())
		local org = ply.organism
		if not org or not wep.modeValues then return end
		if not c.pricked and t >= tm.stab then
			c.pricked = true
			ply:ViewPunch(Angle(1.4, 0, c.name == "inject_neck" and -2.6 or 0.8))
		end
		-- out of the hand: an empty one is thrown away there and then
		if not c.put and t >= tm.put then
			c.put = true
			if Has(wep, kind) <= 0 and not kind.kit then
				if kind.tool == "pen" then wep:SpawnGarbage(nil, nil, nil, wep.Color, "2211")
				elseif kind.tool == "syrette" then wep:SpawnGarbage(nil, nil, nil, wep.Color) end
			end
		end
		-- (the rest is only for show: attack once more and you are done)
		if c.put and c.tap and c.tap > c.at + tm.put + 0.1 then C.Stop(ply, true) return end
		if c.over or t < tm.press then return end
		if tm.hold and not kind.once then return Flow(ply, c, wep, kind, org, dt, tm) end
		if t >= tm.done then return end
		local left = Has(wep, kind)
		if not c.first then
			c.first = true
			First(wep, kind, org, ply)
			if not ply:Alive() then return end
		end
		kind.dose(org, 1, wep, ply, ply)
		Keep(wep, kind, 0)
		c.over = true
		if tm.hold then C.Jump(ply, tm.done) end
	end
	for name in pairs(T) do S[name] = S[name] or {} S[name].think = Think end

	function I.Begin(wep, from)
		local ply = wep:GetOwner()
		local kind = KINDS[from or wep:GetClass()]
		if not kind or not IsValid(ply) or not ply:IsPlayer() then return false end
		if C.Is(ply) then return true end
		if not GetConVar("hg_healanims"):GetBool() or not ply.organism or not C.Fit(ply, wep) then return false end
		if Has(wep, kind) <= 0 then return false end
		if (wep.hgInjectNext or 0) > CurTime() then return true end
		if ply.hgCraft then return true end
		local function Over(owner)
			if not IsValid(wep) then return end
			wep.hgInjectNext = CurTime() + 0.7
			wep:SetNetVar("modeValues", wep.modeValues)
			local c = ply.hgInjectRun
			if kind.kit then
				if hg.MedKit then hg.MedKit.Used(wep, owner) end
				return
			end
			if Has(wep, kind) > 0 then return end
			if not (c and c.put) then
				if kind.tool == "pen" then wep:SpawnGarbage(nil, nil, nil, wep.Color, "2211")
				elseif kind.tool == "syrette" then wep:SpawnGarbage(nil, nil, nil, wep.Color) end
			end
			if IsValid(ply) and ply:Alive() and ply:GetActiveWeapon() == wep then ply:SelectWeapon("weapon_hands_sh") end
			wep:Remove()
		end
		local ok = C.Start(ply, kind.scene, Over, Over, wep, from)
		ply.hgInjectRun = ok and ply.hgCraft or nil
		return ok
	end
end

---------------------------------------------------------------------------
-- the weapons: attack starts it, and while it runs they are not drawn by themselves
---------------------------------------------------------------------------
function I.Patch(SWEP, class)
	if not KINDS[class] or SWEP.hgInject then return end
	SWEP.hgInject = true
	local function Base(name)
		local own = SWEP[name]
		return function(self, ...)
			local f = own or weapons.GetStored("weapon_bandage_sh")[name]
			return f(self, ...)
		end
	end
	local attack, draw, draw2 = Base("PrimaryAttack"), Base("DrawWorldModel"), Base("DrawWorldModel2")
	function SWEP:PrimaryAttack()
		if SERVER and I.Begin(self) then return end
		if self.hgInjectNext and self.hgInjectNext > CurTime() then return end
		return attack(self)
	end
	if SERVER then
		-- into somebody else, or lying down: as slowly as into the own arm
		if not KINDS[class].once then
			local heal = Base("Heal")
			function SWEP:Heal(ent, mode)
				if not IsValid(ent) or ent:IsNPC() or not ent.organism then return heal(self, ent, mode) end
				return I.Into(self, ent)
			end
		end
		return
	end
	local function Busy(self)
		local owner = self:GetOwner()
		local c = IsValid(owner) and owner.hgCraft
		return c and T[c.name] and (c.w or 0) > 0
	end
	-- (the bar with what is left would lie across the hands)
	local hud = Base("DrawHUD")
	function SWEP:DrawHUD() if not Busy(self) then return hud(self) end end
	-- (in the hand it is drawn by sh_medscenes.lua)
	local function Drawn(self)
		local owner = self:GetOwner()
		return Busy(self) or IsValid(owner) and hg.Give and hg.Give.Draws and hg.Give.Draws(owner)
	end
	function SWEP:DrawWorldModel() if not Drawn(self) then return draw(self) end end
	function SWEP:DrawWorldModel2(hidden) if hidden or not Drawn(self) then return draw2(self, hidden) end end
end
hook.Add("PreRegisterSWEP", "hg_inject", function(swep, class) I.Patch(swep, class) end)
for class in pairs(KINDS) do
	local stored = weapons.GetStored(class)
	if stored then I.Patch(stored, class) end
end

local CHEST, NECK = S.inject_chest or {}, S.inject_neck or {}
S.inject_chest, S.inject_neck = CHEST, NECK
S.inject_wrist, S.inject_vial = S.inject_wrist or {}, S.inject_vial or {}
for name, tm in pairs(T) do S[name].len, S[name].holds, S[name].always, S[name].freeze = tm.len, HOLDS, true, tm.hold end
-- into the arm: with and without the little bottle
local ARMS = { S.inject_wrist, S.inject_vial }
ARMS[1].tm, ARMS[2].tm = T.inject_wrist, T.inject_vial
-- starts and stops without a jerk
local function Smooth(x) x = clamp(x, 0, 1) return x * x * x * (x * (6 * x - 15) + 10) end
local ROLL, UNROLL = 0.96, 1.3 -- how long the sleeve takes, up and down
for _, W in ipairs(ARMS) do
	local tm = W.tm
	W.sounds = { { 0.05, CLOTH, 50, 110 }, { tm.up + 0.04, CLOTH2, 52, 88 }, { tm.cap, BITE, 56, 150 } }
	if tm.fill then
		table.insert(W.sounds, { tm.fill, GLASS, 48, 160 })
		table.insert(W.sounds, { tm.fill + 0.2, HISS, 42, 120 })
	end
	table.Add(W.sounds, { { tm.stab + 0.04, PRICK, 60, 100 }, { tm.pull, PRICK, 50, 125 }, { tm.put - 0.08, CLOTH, 50, 100 }, { tm.down + 0.16, CLOTH2, 48, 74 } })
end
CHEST.sounds = { { 0.05, CLOTH, 50, 110 }, { T.inject_chest.cap, BITE, 56, 150 }, { T.inject_chest.stab + 0.04, PRICK, 64, 84 }, { T.inject_chest.press + 0.25, HISS, 62, 78 }, { T.inject_chest.pull, PRICK, 54, 110 } }
NECK.sounds = { { 0.05, CLOTH, 50, 110 }, { T.inject_neck.cap, BITE, 56, 150 }, { T.inject_neck.stab + 0.04, PRICK, 66, 82 }, { T.inject_neck.press, HISS, 50, 170 }, { T.inject_neck.pull, PRICK, 54, 110 },
	{ 3.42, "npc/footsteps/hardboot_generic2.wav", 58, 84 }, { 3.98, "npc/footsteps/hardboot_generic4.wav", 62, 76 } }

for _, W in ipairs(ARMS) do
	local tm = W.tm
	W.look = function(t)
		local prick = Out((t - tm.stab) / 0.08) * (1 - E((t - tm.press) / 0.5))
		local air = E((t - tm.stab + 1.0) / 0.3) * (1 - E((t - tm.stab + 0.45) / 0.35))
		local fill = tm.fill and E((t - tm.fill + 0.3) / 0.4) * (1 - E((t - tm.filled) / 0.4)) or 0
		return 26 - 15 * air - 13 * fill - 6 * prick
	end
	W.body = function(t)
		local jolt = sin(clamp((t - tm.stab) / 0.5, 0, 1) * pi)
		return 7 * Smooth(t / 0.7) * (1 - Smooth((t - tm.pull) / 0.8)) + 2.4 * jolt, 0.4 * jolt
	end
end
CHEST.look = function(t)
	local tm = T.inject_chest
	return 42 * E(t / 0.6) * (1 - E((t - tm.press - 0.45) / 0.6)) - 12 * E((t - tm.press - 0.45) / 0.7) * (1 - E((t - 4.2) / 0.6))
end
NECK.look = function(t)
	local tm = T.inject_neck
	local coil = E((t - tm.put) / 0.34) * (1 - Out((t - 3.94) / 0.14))
	return 24 * E(t / 0.3) * (1 - E((t - 0.56) / 0.3)) + 30 * coil - 24 * Out((t - 3.94) / 0.16) * (1 - E((t - tm.len + 0.5) / 0.45)) + (sin(t * 43) * 0.7) * coil
end

-- lean, knees
CHEST.body = function(t)
	local tm = T.inject_chest
	local hurt = Out((t - tm.stab) / 0.12) * (1 - E((t - tm.pull) / 0.6))
	return -4 * E((t - 1.4) / 0.4) * (1 - E((t - tm.stab) / 0.1)) + 13 * hurt, 1.6 * hurt
end
NECK.body = function(t)
	local tm = T.inject_neck
	local hurt = Out((t - tm.stab) / 0.1) * (1 - E((t - tm.pull) / 0.4))
	return 4 * E(t / 0.4) * (1 - E((t - tm.pull) / 0.5)) + 6 * hurt, 0.9 * hurt
end

if SERVER then return end

---------------------------------------------------------------------------
-- the tools. Along the needle's axis, in the model's own units: where the middle of the
-- fist is, the tip, the end the thumb goes to and how far that travels
---------------------------------------------------------------------------
local PEN, SYRETTE = "models/bloocobalt/l4d/items/w_eq_adrenaline.mdl", "models/morphine_syrette/morphine.mdl"
local TOOLS = {
	pen = { fist = -0.4, tip = 7.0, top = -4.4, travel = 1.0, scale = 0.62 },
	syringe = { fist = -3.1, tip = 3.25, top = -7.3, travel = 1.7, scale = 0.8 },
	syrette = { fist = -1.15, tip = 3.65, top = -1.9, travel = 0.55, scale = 1.12 },
}
local white = CreateMaterial("hg_inject_solid", "VertexLitGeneric", { ["$basetexture"] = "vgui/white", ["$model"] = 1 })

local function Lit(pos, r, g, b)
	local l = render.ComputeLighting(pos, vector_up) + render.GetAmbientLightColor() * 0.6
	local k = max(l.x, l.y, l.z, 0.001)
	l = l * (min(k, 1) * 0.85 / k)
	return Color(clamp(r * l.x, 0, 255), clamp(g * l.y, 0, 255), clamp(b * l.z, 0, 255))
end

-- a small round rod between two points (a stem, a cap)
local rodMat = Material("vgui/white")
local flat = CreateMaterial("hg_inject_flat", "UnlitGeneric", { ["$basetexture"] = "vgui/white", ["$vertexcolor"] = 1, ["$nocull"] = 1 })
local function Rod(a, b, r1, r2, r, g, bl)
	local d = b - a
	local ang = d:Angle()
	local x, y = ang:Right(), ang:Up()
	local base = Lit(a, r, g, bl)
	render.SetMaterial(flat)
	local n = 9
	mesh.Begin(MATERIAL_TRIANGLES, n * 4)
	local function V(p, k) mesh.Position(p) mesh.Color(base.r * k, base.g * k, base.b * k, 255) mesh.AdvanceVertex() end
	for i = 1, n do
		local a1, a2 = (i - 1) / n * 2 * pi, i / n * 2 * pi
		local n1, n2 = x * cos(a1) + y * sin(a1), x * cos(a2) + y * sin(a2)
		local k1, k2 = 0.72 + 0.28 * n1.z, 0.72 + 0.28 * n2.z
		V(a + n1 * r1, k1) V(b + n1 * r2, k1) V(b + n2 * r2, k2)
		V(a + n1 * r1, k1) V(b + n2 * r2, k2) V(a + n2 * r1, k2)
		V(a, 0.8) V(a + n1 * r1, k1) V(a + n2 * r1, k2)
		V(b, 0.8) V(b + n1 * r2, k1) V(b + n2 * r2, k2)
	end
	mesh.End()
end

local function Clipped(m, normal, at, fn)
	local old = render.EnableClipping(true)
	render.PushCustomClipPlane(normal, normal:Dot(at))
	fn()
	render.PopCustomClipPlane()
	render.EnableClipping(old)
end

-- c: the scene (its models), u: where the needle points, n: a side of it, grip: middle of
-- the fist. p: how far it is pressed. part: "body" (with cap?) or "cap"
local DRAW = {}
local function Put(m, tool, u, n, grip, ang, side)
	local s = tool.scale
	m:SetModelScale(s)
	m:SetAngles(ang)
	m:SetPos(grip - u * (tool.fist * s) - (side or vector_origin) * s)
	m:SetupBones()
	return m:GetPos()
end

function DRAW.pen(c, tool, u, n, grip, p, cap, only, col)
	local m = C.Model(c, "pen", PEN)
	if not m then return end
	-- the needle is the model's left, the middle of the barrel 0.76 over its origin
	local ang = n:AngleEx((-u):Cross(n))
	local o = Put(m, tool, u, n, grip, ang, ang:Up() * 0.76)
	local s = tool.scale
	if col then render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255) end
	if only then
		m:SetBodygroup(1, 0) m:SetBodygroup(2, 0)
		m:SetupBones()
		Clipped(m, u, o + u * (2.15 * s), function() m:DrawModel() end)
	else
		m:SetBodygroup(1, cap and 0 or 1) m:SetBodygroup(2, 0)
		m:SetupBones()
		local split = o - u * (2.9 * s)
		Clipped(m, u, split, function() m:DrawModel() end)
		-- the button and its stem slide into the barrel
		local move = u * (tool.travel * s * p)
		m:SetPos(o + move)
		m:SetupBones()
		Clipped(m, -u, split, function() m:DrawModel() end)
	end
	if col then render.SetColorModulation(1, 1, 1) end
end

function DRAW.syringe(c, tool, u, n, grip, p, cap, only, col, wep)
	local s = tool.scale
	local function At(a) return grip + u * ((a - tool.fist) * s) end
	if cap or only then Rod(At(-1.0), At(3.5), 0.26 * s, 0.15 * s, 236, 118, 36) end
	if only then return end
	local m = C.Model(c, "syr", IsValid(wep) and wep:GetClass() ~= "weapon_medkit_sh" and not (KINDS[wep:GetClass()] or {}).vial and wep.Model or "models/weapons/w_models/w_jyringe_jroj.mdl")
	if not m then return end
	local o = Put(m, tool, u, n, grip, u:AngleEx(n))
	Clipped(m, u, At(-5.35), function() m:DrawModel() end)
	-- the plunger is pulled out while the arm gets ready, and pressed back in
	local out = tool.travel * (c.draw or 1) * (1 - p)
	Rod(At(-5.75 - out), At(-4.6), 0.15 * s, 0.15 * s, 60, 62, 66)
	m:SetPos(o - u * (out * s))
	m:SetupBones()
	Clipped(m, -u, At(-5.72 - out), function() m:DrawModel() end)
end

function DRAW.syrette(c, tool, u, n, grip, p, cap, only, col)
	local m = C.Model(c, "tube", SYRETTE)
	if not m then return end
	local ang = n:AngleEx(u)
	local o = Put(m, tool, u, n, grip, ang)
	local none = "engine/occlusionproxy"
	-- 0 metal, 1 rubber, 2 the clear cap, 3 the label
	m:SetSubMaterial(0, only and none or nil)
	m:SetSubMaterial(1, (only or not cap) and none or nil)
	m:SetSubMaterial(2, (only or cap) and "" or none)
	m:SetSubMaterial(3, only and none or nil)
	if not only and p > 0 then
		-- squeezed flat from the end on
		local mat = Matrix()
		mat:Scale(Vector(1 + 0.24 * p, 1 - 0.55 * p, 1) * tool.scale)
		m:SetModelScale(1)
		m:EnableMatrix("RenderMultiply", mat)
		-- the needle keeps its shape
		Clipped(m, -u, o + u * (0.45 * tool.scale), function() m:DrawModel() end)
		m:DisableMatrix("RenderMultiply")
		m:SetModelScale(tool.scale)
		m:SetupBones()
		Clipped(m, u, o + u * (0.45 * tool.scale), function() m:DrawModel() end)
	else
		m:DrawModel()
	end
end

---------------------------------------------------------------------------
-- where the hands go. A pose is the middle of the right fist, where the needle points and
-- where the fingers point; the palm follows from the two
---------------------------------------------------------------------------
local function Dir(fr, x, y, z) return fr.fwd * x + fr.right * y + fr.up * z end
local function At(fr, x, y, z) return fr.mid + Dir(fr, x, y, z) end

local function Pose(grip, u, f) return { g = grip, u = u:GetNormalized(), f = f } end
local function Mix(k, a, b)
	if k <= 0 then return a elseif k >= 1 then return b end
	return { g = LerpVector(k, a.g, b.g), u = LerpVector(k, a.u, b.u):GetNormalized(), f = LerpVector(k, a.f:GetNormalized(), b.f:GetNormalized()) }
end
-- the needle's tip on a point
local function Tip(tool, spot, u, f, off)
	u = u:GetNormalized()
	return Pose(spot - u * ((tool.tip - tool.fist) * tool.scale + (off or 0)), u, f)
end

-- one movement runs over into the next: the hand follows where it should be like something with a
-- weight, instead of being set there. (Kept from the chest, so it does not lag behind while you walk.)
-- The arm scenes do without: they are smooth by themselves and the needle has to sit on its spot.
local SOFT = { inject_chest = 24, inject_neck = 26, med_pills = 20, kit_open = 20, med_give = 22 }
local function Soft(ply, side, fr, p, a, b)
	local c = ply.hgCraft
	local rate = c and SOFT[c.name]
	if not rate then return p, a, b end
	c.soft = c.soft or {}
	local s, n = c.soft[side], FrameNumber()
	local function In(v) return Vector(v:Dot(fr.fwd), v:Dot(fr.right), v:Dot(fr.up)) end
	if not s then
		s = { p = In(p - fr.mid), a = In(a), b = In(b), n = n }
		c.soft[side] = s
	elseif s.n ~= n then
		s.n = n
		local k = 1 - math.exp(-min(FrameTime(), 0.1) * rate)
		s.p, s.a, s.b = LerpVector(k, s.p, In(p - fr.mid)), LerpVector(k, s.a, In(a)), LerpVector(k, s.b, In(b))
	end
	if s.a:LengthSqr() < 0.01 or s.b:LengthSqr() < 0.01 then s.a, s.b = In(a), In(b) end
	return At(fr, s.p.x, s.p.y, s.p.z), Dir(fr, s.a.x, s.a.y, s.a.z):GetNormalized(), Dir(fr, s.b.x, s.b.y, s.b.z):GetNormalized()
end

-- low: the elbow hangs, wide: it is held out to the side
-- hard: right there, and the easing of a scene does not hear of it (the thing in the hand before it starts)
local function Right(ply, wpn, fr, H, pose, w, grip, fist, low, wide, hard)
	if not hard then
		local g, u2, f2 = Soft(ply, "R", fr, pose.g, pose.u, pose.f:GetNormalized())
		pose = Pose(g, u2, f2)
	end
	local u = pose.u
	local f = (pose.f - u * pose.f:Dot(u)):GetNormalized()
	local ang = f:AngleEx(u)
	local want, pos, pole = ang, nil, nil
	for _ = 1, 3 do
		pos = H.Reach(fr, "R", pose.g - ang:Forward() * 3.5 - ang:Right() * 1.25, 22.5)
		pole = H.ElbowFor(fr, "R", pos, ang)
		if low then pole = pole - fr.up * (9 * low) - fr.fwd * (2.5 * low) end
		if wide then pole = LerpVector(wide, pole, fr.R + fr.right * 14 + fr.fwd * 3 - fr.up * 5) end
		ang = H.Bend((pos - H.Elbow(ply, fr.R, pole, pos)):GetNormalized(), want, 62, 40)
	end
	pos = H.Reach(fr, "R", pose.g - ang:Forward() * 3.5 - ang:Right() * 1.25, 22.5)
	ply.lerp_rh = 1
	H.Pole(ply, "R", pole, w)
	H.Place(ply, wpn, "R", pos, ang, w)
	local f2 = fist or 0 -- (nothing in it any more: closed all the way, the thumb over it)
	H.Fingers(ply, "R", { -10 - 52 * grip - 14 * f2, -14 - 64 * grip - 20 * f2, -8 - 38 * grip - 22 * f2, w = w, thumb = Angle(0, -8, 0), tuck = f2 > 0.05 and f2 or nil })
end

-- palm: where it is, f: fingers, n: where it looks. Gives back the wrist and the elbow
local function Left(ply, wpn, fr, H, palm, f, n, w, curl)
	palm, f, n = Soft(ply, "L", fr, palm, f:GetNormalized(), n:GetNormalized())
	local ang = H.PalmAngle(f, n)
	local pos, pole
	pos, ang, pole = H.Settle(ply, fr, "L", palm, ang, 22)
	local elbow = H.Elbow(ply, fr.L, pole, pos)
	ply.lerp_lh = 1
	H.Pole(ply, "L", pole, w)
	H.Place(ply, wpn, "L", pos, ang, w)
	-- over 1: a fist, up to 2
	local f2 = max(curl - 1, 0)
	curl = min(curl, 1)
	H.Fingers(ply, "L", { -6 - 34 * curl - 34 * f2, -9 - 42 * curl - 46 * f2, -5 - 30 * curl - 32 * f2, w = w, thumb = Angle(0, -10 * (1 - curl), 0), tuck = f2 > 0.05 and f2 or nil })
	return pos, elbow, ang
end

local function MouthOf(ply, fr)
	local h = ply:LookupBone("ValveBiped.Bip01_Head1")
	local m = h and ply:GetBoneMatrix(h)
	if not m then return At(fr, 5.6, 0, 5) end
	return m:GetTranslation() + fr.fwd * 5.4 - fr.up * 0.7
end

-- cap to the teeth, a jerk away from them
local function Bite(ply, fr, tool)
	local mouth = MouthOf(ply, fr)
	local u = Dir(fr, -0.86, -0.34, 0.34)
	return Tip(tool, mouth, u, Dir(fr, -0.15, -0.55, 0.8), 0.1)
end

-- how far it is pressed (c.p), how fast that goes just now (c.flow, 0..1), and where the thumb is
local function Left01(wpn, kind)
	local v = wpn.GetNetVar and wpn:GetNetVar("modeValues") or wpn.modeValues
	return clamp((istable(v) and tonumber(v[kind.slot or 1]) or 0) / (kind.full or 1), 0, 1)
end
local function Press(ply, wpn, c, t, tm)
	local kind = KindOf(c, wpn:GetClass())
	if not c.p0 then
		c.p0 = 1 - Left01(wpn, kind)
		c.p, c.flow, c.draw = c.p0, 0, 1
	end
	if tm.hold and not kind.once then
		-- (what the server says comes in steps)
		if c.pn ~= FrameNumber() then
			c.pn = FrameNumber()
			local ft = FrameTime()
			local goal = max(1 - Left01(wpn, kind), c.p)
			c.flow = Lerp(1 - math.exp(-ft * 11), c.flow, clamp((goal - c.p) * 42, 0, 1))
			c.p = Lerp(1 - math.exp(-ft * 9), c.p, goal)
		end
	else
		local x = clamp((t - tm.press) / (tm.done - tm.press), 0, 1)
		if not c.jumped then c.p = min(max(c.p, c.p0 + x), 1) end
		c.flow = x > 0 and x < 1 and 1 or 0
	end
	if tm.fill then c.draw = Smooth((t - tm.fill - 0.25) / (tm.filled - tm.fill - 0.35)) end
	c.thumb = max(E((t - tm.press + 0.3) / 0.26) * (1 - E((t - tm.pull) / 0.3)), tm.hold and E((t - tm.stab + 0.95) / 0.2) * (1 - E((t - tm.stab + 0.5) / 0.2)) or 0)
	return c.p
end

local function Common(ply, wpn, c, t, tm)
	c.n = FrameNumber()
	c.class = wpn:GetClass()
	c.wpn = wpn
	c.tool = TOOLS[KindOf(c).tool]
	local w = E(t / 0.38) * (1 - E((t - tm.len + 0.42) / 0.4))
	c.w = w
	Press(ply, wpn, c, t, tm)
	return w, c.tool
end

-- (the other healing things use the same hands: sh_medscenes.lua)
I.Hands = { Right = Right, Left = Left, Pose = Pose, Mix = Mix, Dir = Dir, At = At, Tip = Tip, MouthOf = MouthOf, Lit = Lit, Rod = Rod, Clipped = Clipped, TOOLS = TOOLS, DRAW = DRAW, KindOf = KindOf }

---------------------------------------------------------------------------
local Mien
-- where the bottle is in the left hand: its middle and the way its neck points
local VIAL = 1.3 -- its size
function I.Hands.Vial(c, mdl, pos, up, f)
	local m = C.Model(c, "vial", mdl)
	if not m then return end
	m:SetModelScale(VIAL)
	m:SetPos(pos)
	m:SetAngles(f:AngleEx(up))
	m:SetupBones()
	m:DrawModel()
end
local function VialAt(pos, ang) return pos + ang:Forward() * 3.5 + ang:Right() * 1.35 + ang:Up() * 1.0, ang:Up() end

local function Arm(W)
	local tm = W.tm
	W.hands = function(ply, wpn, c, t, fr, H)
		local w, tool = Common(ply, wpn, c, t, tm)
		local now = CurTime() -- (the scene's own clock stands still while the needle is in)
		if c.sleeve == nil then c.sleeve = hg.Sleeve and hg.Sleeve.Has and hg.Sleeve.Has(ply) or false end
		local flow = c.flow or 0

		-- the sleeve: up in one go, and down again in one go, slower
		local x1, x2 = clamp((t - tm.up) / ROLL, 0, 1), clamp((t - tm.down - 0.12) / UNROLL, 0, 1)
		local roll = Smooth(x1) * (1 - Smooth(x2))
		local up1, down1 = sin(x1 * pi) ^ 2, sin(x2 * pi) ^ 2 -- how fast it goes just then
		c.roll, c.tug = roll, c.sleeve and up1 or 0
		c.twist, c.drag = -13 * up1 + 9 * down1 - 5 * roll, up1 + 0.35 * down1

		-- the arm: up in front of the chest, the inside to the sky. It is held against the pull, and gives when
		-- the needle goes in
		local jolt = Out((t - tm.stab) / 0.06) * math.exp(-max(t - tm.stab, 0) * 4.5)
		local rise = Smooth(t / 0.6)
		local breath = sin(now * 1.6)
		local open = E((t - tm.down - 0.12 - UNROLL + 0.1) / 0.25) * (1 - E((t - tm.len + 0.3) / 0.25))
		local palm = At(fr, 16.2 - 0.8 * up1 + 0.35 * down1, 0.4 + jolt * sin(t * 50) * 0.16, -3.6 - 1.6 * (1 - rise) - 0.9 * jolt + 0.14 * breath - 1.6 * open)
		local lf, ln = Dir(fr, 0.66, 0.66, 0.3), Dir(fr, -0.45, -0.12, 0.88)
		-- the bottle is held upright for the needle
		local fill = tm.fill and Smooth((t - tm.fill + 0.45) / 0.5) * (1 - Smooth((t - tm.filled - 0.05) / 0.6)) or 0
		if fill > 0 then
			palm = LerpVector(fill, palm, At(fr, 15.4, -1.4, -4.4 + 0.12 * breath))
			lf, ln = LerpVector(fill, lf, Dir(fr, 0.35, 0.92, 0.1)), LerpVector(fill, ln, Dir(fr, -0.92, 0.35, 0.1))
		end
		-- the hand: loose, half closed while the cloth is pulled, and a fist before the needle comes. It
		-- closes tighter while something runs in, and lets go slowly afterwards
		local fist = Smooth((t - tm.stab + 0.75) / 0.6) * (1 - Smooth((t - tm.pull - 0.05) / 0.7))
		local curl = Lerp(fist, 0.34 + 0.26 * max(up1, 0.6 * down1), 1.12 + 0.3 * flow + 0.25 * jolt + 0.03 * breath)
		curl = max(curl * (1 - 0.6 * open), tm.fill and Lerp(fist, 0.86, 1) or 0)
		local wrist, elbow, lang = Left(ply, wpn, fr, H, palm, lf, ln, w, curl)

		-- the arm as it lies there: along it, and up out of the inside of it
		local along = (wrist - elbow):GetNormalized()
		local up = ln - along * ln:Dot(along)
		up:Normalize()
		if not c.deep then c.deep = c.sleeve and hg.Sleeve.Inside and hg.Sleeve.Inside(ply, 3) or 0.95 end
		c.spot = wrist - along * 3 + up * c.deep
		c.up, c.along = up, along
		local across = along:Cross(up)
		if across:Dot(fr.right) < 0 then across = -across end

		-- the right hand lies over the cuff and goes wherever that goes
		local far = wrist:Distance(elbow)
		if not c.thick then c.thick = c.sleeve and hg.Sleeve.Width and clamp(hg.Sleeve.Width(ply) - 2.1, 0, 1.4) or 0 end
		local ta = math.rad(9 * up1 - 7 * down1)
		local up2, across2 = up * cos(ta) + across * sin(ta), across * cos(ta) - up * sin(ta)
		local function OnSleeve(k, high)
			return Pose(wrist - along * Lerp(k, -0.2, far * 0.73 - 1.3) + up2 * (2.35 + 0.35 * k + (c.thick or 0) + (high or 0)) - across2 * 0.35, along * 0.95 + up2 * 0.16, across2)
		end
		local rest = Pose(At(fr, 13, 6, -9), Dir(fr, 0.2, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
		local u = -up * 0.74 - along * 0.58 - fr.right * 0.22
		local fing = Dir(fr, 0.55, -0.8, 0.05)
		local over = Tip(tool, c.spot, u, fing, 1.5 + 0.08 * sin(now * 5))
		local into = Tip(tool, c.spot, u, fing, -1.1 + 0.02 * flow * sin(now * 21))

		local pose = Mix(Smooth(t / (tm.up + 0.06)), rest, OnSleeve(roll))
		-- (off the cloth in an arc, up to the teeth)
		local go = Smooth((t - tm.rolled + 0.02) / 0.5)
		pose = Mix(go, pose, Bite(ply, fr, tool))
		if go > 0 and go < 1 then pose = Pose(pose.g + up * (1.1 * sin(go * pi)), pose.u, pose.f) end
		local after = t - tm.cap
		if tm.fill then
			local v, vu = VialAt(wrist, lang)
			local top = v + vu * (1.61 * VIAL)
			local vf = Dir(fr, 0.62, -0.75, 0.1)
			local deep = Smooth((t - tm.fill + 0.12) / 0.32) * (1 - Smooth((t - tm.filled + 0.05) / 0.3))
			pose = Mix(Out(after / 0.18) * 0.25 + 0.75 * Smooth((after - 0.04) / 0.4), pose, Tip(tool, top, -vu, vf, Lerp(deep, 2.4, -1.5)))
			after = t - tm.filled - 0.2
		end
		-- the air is pushed out before the eyes
		local high = Pose(At(fr, 13.5, 4.2, 1.4 + 0.12 * sin(now * 3)), Dir(fr, 0.12, -0.22, 0.97), Dir(fr, 0.25, -0.95, 0.1))
		pose = Mix(tm.fill and Smooth(after / 0.45) or Out(after / 0.18) * 0.25 + 0.75 * Smooth((after - 0.04) / 0.4), pose, high)
		if KindOf(c).tool ~= "pen" and c.u and c.grip then C.Fx(c, t, tm.stab - 0.62, "squirt", c.grip + c.u * ((tool.tip - tool.fist) * tool.scale), c.u) end
		pose = Mix(Smooth((t - tm.stab + 0.55) / 0.46), pose, over)
		pose = Mix(E((t - tm.stab + 0.02) / 0.13), pose, into)
		pose = Mix(E((t - tm.pull) / 0.24), pose, Tip(tool, c.spot, u, fing, 3.2))
		-- away with it: down past the hip, and the hand comes back for the sleeve
		pose = Mix(Smooth((t - tm.pull - 0.16) / 0.34), pose, Pose(At(fr, 6, 12, -17), Dir(fr, 0.1, 0.5, -0.86), Dir(fr, 0.5, -0.2, -0.85)))
		local cuff = c.sleeve and OnSleeve(roll) or Pose(c.spot + up * 1.2 - along * (0.7 * sin((t - tm.down) * 9)), along * 0.8 + up * 0.5, across) -- (no sleeve: the spot is rubbed)
		pose = Mix(Smooth((t - tm.put - 0.02) / 0.38), pose, cuff)
		pose = Mix(Smooth((t - tm.down - 0.12 - UNROLL) / 0.5), pose, Pose(At(fr, 11, 9, -14), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
		C.Fx(c, t, tm.stab + 0.06, "blood", c.spot, up) C.Fx(c, t, tm.pull + 0.06, "bead", c.spot, up)
		C.Watch(c, fr, pose.g, palm)
		local gone = E((t - tm.put) / 0.14)
		Right(ply, wpn, fr, H, pose, w, 1 - 0.3 * gone - 0.3 * E((t - tm.down - UNROLL) / 0.3), nil, 1 - 0.55 * E((t - tm.stab + 0.4) / 0.3) * (1 - E((t - tm.pull) / 0.3)))
	end

	-- the rest of the body: it settles down to it, holds its breath, turns away from the prick,
	-- and then shows what was in the needle
	W.whole = function(t, c)
		local x = {}
		local now = CurTime()
		local k = clamp(((c.p or 0) - (c.p0 or 0)) * 1.4, 0, 1) * (1 - E((t - tm.len + 0.5) / 0.45)) -- it works
		local hold = E((t - tm.stab + 0.42) / 0.3) * (1 - E((t - tm.press) / 0.5)) -- breath held
		local prick = Out((t - tm.stab) / 0.1) * (1 - E((t - tm.press) / 0.5))
		local bite = E((t - tm.cap + 0.3) / 0.24) * (1 - Out((t - tm.cap) / 0.2))
		local jerk = sin(clamp((t - tm.cap) / 0.3, 0, 1) * pi)
		local feel = c.class and KindOf(c).feel
		-- the shoulders help: the pulling one goes back, the arm with the sleeve is held against it
		local tug = c.tug or 0
		x.lean = -3 * hold + 4.5 * prick - 2.5 * jerk + 2.5 * bite + 1.8 * tug + 0.5 * (c.flow or 0)
		x.drop = 0.9 * Smooth(t / 0.7) - 0.5 * hold + 1.4 * prick + 0.4 * tug
		x.nod = -5 * hold - 11 * prick + 8 * bite - 10 * jerk + 3 * tug
		x.look = -20 * prick + 8 * jerk
		x.roll = 2.5 * prick - 2.5 * Smooth(t / 0.7) - 1.6 * tug
		x.twist = 4 * prick + 5 * tug
		x.step = 2.6 * E((t - 0.1) / 0.45)
		x.lift = 1.1 * sin(clamp((t - 0.1) / 0.45, 0, 1) * pi)
		if feel == "warm" then -- the knees go soft, the head sinks back and rolls
			x.drop = x.drop + 2.2 * k + 0.6 * k * sin(now * 1.9)
			x.lean = x.lean - 5 * k + 2 * k * sin(now * 1.3)
			x.nod = x.nod - 20 * k * (1 - 0.6 * E((t - tm.down + 0.2) / 0.4))
			x.roll = x.roll + 5 * k * sin(now * 1.55)
			x.look = x.look + 9 * k * sin(now * 1.1 + 1)
		elseif feel == "rush" then -- chest out, wide awake, trembling
			x.lean = x.lean - 8 * k + 0.5 * k * sin(now * 31)
			x.nod = x.nod - 12 * k
			x.twist = x.twist + 0.6 * k * sin(now * 27)
			x.drop = x.drop - 0.8 * k + 0.18 * k * sin(now * 25)
		else -- the head is shaken clear, once it is out
			local s = k * E((t - tm.pull) / 0.2) * (1 - E((t - tm.pull - 0.9) / 0.5))
			x.look = x.look + 13 * s * sin(now * 12)
			x.roll = x.roll + 2.5 * s * sin(now * 12 + 1)
		end
		return x
	end
	W.face = function(t, c)
		local f, w = Mien(), c.w or 0
		local now = CurTime()
		local prick = Out((t - tm.stab + 0.08) / 0.12) * (1 - E((t - tm.press - 0.1) / 0.5))
		local bite = E((t - tm.cap + 0.34) / 0.2) * (1 - E((t - tm.cap - 0.12) / 0.15))
		local k = clamp(((c.p or 0) - (c.p0 or 0)) * 1.4, 0, 1)
		f.probe = 0.45 * w * (1 - prick) * (1 - k)
		f.grimace = max(0.8 * bite, 0.75 * prick, 0.2 * (c.flow or 0)) * w
		f.pain, f.squint = 0.7 * prick * w, prick * w
		local feel = c.class and KindOf(c).feel
		if feel == "warm" then f.dead = 0.9 * k * w return f, 0.12 * k * w + 0.1 * bite, max(0.85 * prick, (0.55 + 0.25 * sin(now * 1.4)) * k) * w end
		if feel == "rush" then f.startle = 0.75 * k * w f.breath = 0.5 * k * w return f, (0.14 + 0.1 * sin(now * 9)) * k * w + 0.1 * bite, 0.85 * prick * w end
		return f, 0.1 * bite * w, max(0.85 * prick, 0.7 * k * E((t - tm.pull) / 0.2) * (1 - E((t - tm.pull - 0.9) / 0.4))) * w
	end
end
local mien = {}
function Mien() for n in pairs(mien) do mien[n] = nil end return mien end
for _, W in ipairs(ARMS) do Arm(W) end
---------------------------------------------------------------------------
CHEST.hands = function(ply, wpn, c, t, fr, H)
	local tm = T.inject_chest
	local w, tool = Common(ply, wpn, c, t, tm)
	local b = ply:LookupBone("ValveBiped.Bip01_Spine2")
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	local heart = m:GetTranslation()
	heart = heart + fr.fwd * (6.1 - (heart - fr.mid):Dot(fr.fwd) - 1.2) + fr.right * (-2.9 - (heart - fr.mid):Dot(fr.right)) + fr.up * (-4.6 - (heart - fr.mid):Dot(fr.up))
	c.spot, c.up = heart, fr.fwd
	local hurt = Out((t - tm.stab) / 0.05) * math.exp(-max(t - tm.stab, 0) * 3)

	-- fingertips over the ribs until they have the spot, then flat beside it
	local feel = E((t - 0.35) / 0.2) * (1 - E((t - 1.25) / 0.3))
	local palm = heart + fr.fwd * (0.1 + 0.3 * sin(t * 8) * feel) - fr.right * Lerp(E((t - 1.3) / 0.3), 1.6, 3.4) - fr.up * Lerp(E((t - 1.3) / 0.3), 1.2 + 1.1 * sin(t * 5.4) * feel, 3.6)
	Left(ply, wpn, fr, H, palm, Dir(fr, -0.1, 0.72, 0.62), Dir(fr, -1, 0.12, 0), w, 0.12 + 0.25 * hurt)

	local rest = Pose(At(fr, 13, 6, -8), Dir(fr, 0.2, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
	local u = Dir(fr, -0.96, -0.12, -0.2)
	local fing = Dir(fr, 0.1, -0.86, -0.5)
	local pose = Mix(E(t / 0.5), rest, Pose(At(fr, 12, 4, -4), Dir(fr, -0.5, -0.5, 0.1), Dir(fr, 0.2, -0.7, 0.6)))
	pose = Mix(E((t - tm.cap + 0.5) / 0.36), pose, Bite(ply, fr, tool))
	pose = Mix(Out((t - tm.cap) / 0.16) * 0.3 + 0.7 * E((t - tm.cap - 0.05) / 0.4), pose, Tip(tool, heart, u, fing, 1.6))
	pose = Mix(E((t - tm.stab + 0.3) / 0.2), pose, Tip(tool, heart, u, fing, 6))
	pose = Mix(clamp((t - tm.stab) / 0.065, 0, 1) ^ 2, pose, Tip(tool, heart, u, fing, -1.9 + 0.08 * sin(t * 26) * c.thumb))
	pose = Mix(Out((t - tm.pull) / 0.18), pose, Tip(tool, heart, u, fing, 3.6))
	pose = Mix(E((t - tm.pull - 0.16) / 0.26), pose, Pose(At(fr, 6, 12, -17), Dir(fr, 0.1, 0.5, -0.86), Dir(fr, 0.5, -0.2, -0.85)))
	pose = Mix(E((t - tm.put - 0.05) / 0.4), pose, Pose(At(fr, 12, 9, -13), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
	C.Fx(c, t, tm.stab + 0.02, "blood", heart, fr.fwd) C.Fx(c, t, tm.press + 0.25, "breath", heart, fr.fwd) C.Fx(c, t, tm.pull + 0.03, "bead", heart, fr.fwd)
	C.Fx(c, t, 4.42, "breath", MouthOf(ply, fr), fr.fwd)
	C.Watch(c, fr, pose.g, palm)
	Right(ply, wpn, fr, H, pose, w, 1 - 0.4 * E((t - tm.put) / 0.12), nil, 0.65)
end

CHEST.whole = function(t, c)
	local tm = T.inject_chest
	local x = {}
	-- short of air: small quick breaths until the needle lets it out, then one deep one
	local short = (1 - E((t - tm.press - 0.2) / 0.4)) * E(t / 0.4)
	local gasp = math.max(sin(t * 7.4), 0) ^ 2
	local hurt = Out((t - tm.stab) / 0.06) * (1 - E((t - tm.press - 0.1) / 0.6))
	local deep = E((t - tm.press - 0.45) / 0.7) * (1 - E((t - 4.25) / 0.55))
	x.lean = 5 * short - 3.2 * gasp * short + 9 * hurt - 13 * deep
	x.drop = 2.4 * short - 1.1 * gasp * short + 3.4 * hurt - 0.6 * deep
	x.nod = 6 * short - 5 * gasp * short - 22 * deep + 9 * hurt
	x.twist = 6 * hurt
	x.look = -6 * hurt + 3 * sin(t * 2.1) * short
	x.roll = -3 * hurt
	x.step = 3 * E((t - 0.1) / 0.4)
	x.lift = 1.1 * sin(clamp((t - 0.1) / 0.4, 0, 1) * pi)
	return x
end
CHEST.face = function(t, c)
	local tm = T.inject_chest
	local f, w = Mien(), c.w or 0
	local short = 1 - E((t - tm.press - 0.2) / 0.4)
	local gasp = math.max(sin(t * 7.4), 0) ^ 2
	local hurt = Out((t - tm.stab + 0.05) / 0.08) * (1 - E((t - tm.press - 0.1) / 0.5))
	local deep = E((t - tm.press - 0.45) / 0.5) * (1 - E((t - 4.25) / 0.5))
	f.fear, f.breath = 0.7 * short * w, max(0.8 * gasp * short, deep) * w
	f.pain, f.grimace, f.squint = hurt * w, 0.9 * hurt * w, hurt * w
	return f, (0.26 * gasp * short + 0.5 * deep) * w, max(0.8 * hurt, 0.35 * deep) * w
end

---------------------------------------------------------------------------
NECK.hands = function(ply, wpn, c, t, fr, H)
	local tm = T.inject_neck
	local w, tool = Common(ply, wpn, c, t, tm)
	-- the head goes over to the left to bare the neck, and snaps back up when the rage comes
	local lean = E((t - 1.2) / 0.36) * (1 - E((t - tm.pull) / 0.35))
	local hurt = Out((t - tm.stab) / 0.06) * (1 - E((t - tm.pull) / 0.5))
	for i, name in ipairs({ "Neck1", "Head1" }) do
		local b = ply:LookupBone("ValveBiped.Bip01_" .. name)
		local m = b and ply:GetBoneMatrix(b)
		if m and lean > 0 then
			local a = m:GetAngles()
			a:RotateAroundAxis(fr.fwd, -(i == 1 and 11 or 17) * lean + (3 * hurt * sin(t * 31)) * 0.4)
			a:RotateAroundAxis(fr.right, (i == 1 and 2 or 7) * hurt)
			m:SetAngles(a)
			hg.bone_apply_matrix(ply, b, m)
		end
	end
	local b = ply:LookupBone("ValveBiped.Bip01_Neck1")
	local m = b and ply:GetBoneMatrix(b)
	if not m then return end
	local spot = m:GetTranslation() + fr.right * 2.5 + fr.up * 1.4 + fr.fwd * 0.9
	c.spot, c.up = spot, fr.right

	-- curl: it is in and works its way through him, burst: arms thrown out
	local coil = E((t - tm.put) / 0.34) * (1 - Out((t - 3.94) / 0.16))
	local burst = Out((t - 3.94) / 0.17) * (1 - E((t - tm.len + 0.42) / 0.38))
	local tremble = (coil + 0.8 * burst) * 0.32
	local function Shake(n) return tremble * sin(t * (47 + n * 9) + n * 2.3) end

	-- the left hand pulls the collar open, grabs at the chest when it burns, then a fist
	local collar = E((t - 1.0) / 0.34)
	local grab = Out((t - tm.stab - 0.03) / 0.12)
	local lp = LerpVector(collar, At(fr, 11, -8.5, -13), At(fr, 6.4, -0.6, -0.6))
	lp = LerpVector(grab, lp, At(fr, 7.0 + 0.2 * sin(t * 39) * hurt, -1.4, -5.2))
	lp = LerpVector(coil, lp, At(fr, 11.5 + Shake(1), -5.2 + Shake(2), -6.4 + Shake(3)))
	lp = LerpVector(burst, lp, At(fr, 4.5 + Shake(1), -19.5 + Shake(2), -11.5 + Shake(3)))
	local lf = LerpVector(collar, Dir(fr, 0.8, 0.3, -0.5), Dir(fr, -0.25, 0.85, 0.45))
	lf = LerpVector(coil, lf, Dir(fr, 0.55, 0.45, 0.7))
	lf = LerpVector(burst, lf, Dir(fr, 0.62, -0.45, -0.64))
	local ln = LerpVector(collar, Dir(fr, 0, 1, -0.3), Dir(fr, -1, 0.05, -0.1))
	ln = LerpVector(coil, ln, Dir(fr, -0.8, 0.45, 0.35))
	ln = LerpVector(burst, ln, Dir(fr, 0.55, 0.75, 0.3))
	local lcurl = max(0.55 * collar, 0.95 * grab, 2 * coil, 2 * burst)
	Left(ply, wpn, fr, H, lp, lf, ln, w * E((t - 0.72) / 0.3), lcurl)

	local rest = Pose(At(fr, 13, 6, -8), Dir(fr, 0.2, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
	-- a last look at what it says on it
	local read = Pose(At(fr, 13.2, 2.4, -2.6 + 0.2 * sin(t * 5)), Dir(fr, 0.1, -0.75, 0.62), Dir(fr, 0.3, -0.5, 0.8))
	local u = Dir(fr, -0.28, -0.93, -0.2)
	local fing = Dir(fr, -0.5, 0.1, 0.86)
	local pose = Mix(E(t / 0.34), rest, read)
	pose = Mix(E((t - tm.cap + 0.5) / 0.36), pose, Bite(ply, fr, tool))
	pose = Mix(Out((t - tm.cap) / 0.14) * 0.3 + 0.7 * E((t - tm.cap - 0.05) / 0.34), pose, Tip(tool, spot, u, fing, 1.6))
	-- wound up, and driven in
	pose = Mix(E((t - tm.stab + 0.3) / 0.2), pose, Tip(tool, spot, Dir(fr, -0.2, -0.93, -0.32), fing, 8.2))
	pose = Mix(clamp((t - tm.stab + 0.03) / 0.075, 0, 1) ^ 2, pose, Tip(tool, spot, u, fing, -1.5 + 0.09 * sin(t * 34) * c.thumb))
	pose = Mix(Out((t - tm.pull) / 0.11), pose, Tip(tool, spot, u, fing, 4.4))
	-- flung away
	pose = Mix(Out((t - tm.pull - 0.1) / 0.16), pose, Pose(At(fr, 9, 19, -5), Dir(fr, 0.2, 0.7, -0.65), Dir(fr, 0.7, 0.6, 0.2)))
	pose = Mix(coil, pose, Pose(At(fr, 11.5 + Shake(4), 5.2 + Shake(5), -6.4 + Shake(6)), Dir(fr, -0.35, -0.3, 0.85), Dir(fr, 0.5, -0.6, 0.62)))
	pose = Mix(burst, pose, Pose(At(fr, 4.5 + Shake(4), 19.5 + Shake(5), -11.5 + Shake(6)), Dir(fr, 0.75, -0.1, 0.62), Dir(fr, 0.6, 0.5, -0.62)))
	pose = Mix(E((t - tm.len + 0.42) / 0.38), pose, Pose(At(fr, 12, 9, -13), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
	C.Fx(c, t, tm.stab + 0.03, "blood", spot, fr.right) C.Fx(c, t, tm.stab + 0.05, "bead", spot, fr.right)
	C.Fx(c, t, tm.pull + 0.03, "bead", spot, fr.right) C.Fx(c, t, tm.pull + 0.05, "blood", spot, fr.right)
	local mouth = MouthOf(ply, fr)
	C.Fx(c, t, tm.stab + 0.12, "spit", mouth, fr.fwd) C.Fx(c, t, 3.44, "breath", mouth, fr.fwd)
	C.Fx(c, t, 3.98, "spit", mouth, Dir(fr, 0.9, 0, 0.4)) C.Fx(c, t, 4.02, "breath", mouth, Dir(fr, 0.9, 0, 0.4)) C.Fx(c, t, 4.22, "breath", mouth, Dir(fr, 0.9, 0, 0.4))
	C.Watch(c, fr, pose.g, lp)
	Right(ply, wpn, fr, H, pose, w, 1, max(coil, burst))
end

-- all of him: braced, thrown sideways by it, folded up over his fists, and then it breaks out
NECK.whole = function(t, c)
	local tm = T.inject_neck
	local x = {}
	local read = E(t / 0.3) * (1 - E((t - 0.56) / 0.3))
	local brace = E((t - tm.stab + 0.5) / 0.34) * (1 - Out((t - tm.stab) / 0.08))
	local slam = Out((t - tm.stab) / 0.07) * (1 - E((t - tm.press - 0.2) / 0.5))
	local burn = E((t - tm.press) / 0.3) * (1 - E((t - tm.pull) / 0.3))
	local coil = E((t - tm.put) / 0.34) * (1 - Out((t - 3.94) / 0.14))
	local burst = Out((t - 3.94) / 0.16) * (1 - E((t - tm.len + 0.5) / 0.45))
	local shake = sin(t * 43) * (0.7 * burn + coil + 1.3 * burst)
	local stamp = sin(clamp((t - 3.22) / 0.24, 0, 1) * pi) -- the foot comes down
	x.lean = -4 * brace + 15 * slam + 7 * burn + 25 * coil - 17 * burst + 1.1 * shake
	x.drop = 1.2 * brace + 4.6 * slam + 2 * burn + 6.5 * coil + 3.4 * burst + 0.25 * math.abs(shake)
	x.twist = 10 * brace - 17 * slam + 5 * coil + 0.9 * shake
	x.roll = -4 * brace - 9 * slam - 4 * burn
	x.shift = -1.4 * slam
	x.nod = 9 * read + 10 * slam + 9 * coil - 44 * burst + 1.6 * shake
	x.look = -8 * brace + (8 * sin(t * 9)) * coil + 5 * sin(t * 21) * burst
	x.step = -3 * brace + 5.5 * E((t - 3.22) / 0.24) * (1 - E((t - tm.len + 0.45) / 0.4))
	x.lift = 3.4 * stamp
	return x
end
NECK.face = function(t, c)
	local tm = T.inject_neck
	local f, w = Mien(), c.w or 0
	local slam = Out((t - tm.stab + 0.04) / 0.08) * (1 - E((t - tm.pull - 0.1) / 0.4))
	local bite = E((t - tm.cap + 0.3) / 0.2) * (1 - E((t - tm.cap - 0.12) / 0.15))
	local coil = E((t - tm.put) / 0.34) * (1 - Out((t - 3.94) / 0.12))
	local burst = Out((t - 3.94) / 0.14) * (1 - E((t - tm.len + 0.4) / 0.35))
	f.probe = 0.5 * w * (1 - slam) * (1 - coil) * (1 - burst)
	f.grimace = max(0.8 * bite, slam, coil) * w
	f.pain = max(0.9 * slam, 0.8 * coil) * w
	f.squint = max(slam, 0.6 * coil) * w
	f.scream = burst * w
	return f, (0.1 * bite + 0.12 * slam + 0.06 * coil + 0.95 * burst) * w, max(0.75 * slam, 0.45 * coil) * (1 - burst) * w
end

---------------------------------------------------------------------------
-- after the arms are solved: the thumb on the end of it, and where the tool really is
---------------------------------------------------------------------------
local function After(ply, c, t, H)
	local rb = ply:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = rb and ply:GetBoneMatrix(rb)
	if not m or not c.tool then return end
	local ang = m:GetAngles()
	local f, n, u = ang:Forward(), ang:Right(), ang:Up()
	local grip = m:GetTranslation() + f * 3.5 + n * 1.25
	c.grip, c.u, c.side = grip, u, n
	local tool = c.tool
	-- the end the thumb goes to
	local out = tool == TOOLS.syringe and tool.travel * (c.draw or 1) * (1 - c.p) or tool.travel * (1 - c.p)
	local top = tool == TOOLS.syringe and -5.9 - out or tool.top + tool.travel - out
	local cap = grip + u * ((top - tool.fist) * tool.scale - 0.22)
	-- (beside it before it goes on top)
	H.ThumbTo(ply, "R", cap - u * (0.9 * (1 - c.thumb)), 0.35 * (c.w or 0) + 0.65 * c.thumb, 1.0)
	if not T[c.name].hold then return end
	if KindOf(c).vial then
		local lb = ply:LookupBone("ValveBiped.Bip01_L_Hand")
		local lm = lb and ply:GetBoneMatrix(lb)
		if lm then
			local la = lm:GetAngles()
			c.vialPos, c.vialUp = VialAt(lm:GetTranslation(), la)
			c.vialF = la:Forward()
			H.ThumbTo(ply, "L", c.vialPos + la:Right() * 0.9 + c.vialUp * 0.9, 0.8 * (c.w or 0), 1.0)
		end
	end
	if hg.Sleeve then hg.Sleeve.AfterIK(ply, c.roll or 0) end
end
ARMS[1].after, ARMS[2].after, CHEST.after, NECK.after = After, After, After, After

---------------------------------------------------------------------------
-- drawing it
---------------------------------------------------------------------------
-- which way a drop runs: along the arm, or down
local function fr_down(c) return c.along and (c.along * 0.8 + c.up:Cross(c.along) * 0.6) or vector_up end

local function Draw(ply, c, t)
	local tm = T[c.name]
	local tool = c.tool
	if not tool or not c.grip or not c.class then return end
	local kind = KindOf(c)
	local draw = DRAW[kind.tool]
	local col = IsValid(c.wpn) and c.wpn.Color or nil
	local w = c.w or 0
	if c.roll and c.roll > 0.01 and hg.Sleeve then hg.Sleeve.Draw(ply, c.roll, c.twist, c.drag) end

	if kind.vial and c.vialPos and w > 0.02 then
		I.Hands.Vial(c, kind.vial, c.vialPos, c.vialUp, c.vialF)
	end
	if t < tm.put then
		draw(c, tool, c.u, c.side, c.grip, c.p or 0, t < tm.cap, false, col, c.wpn)
	end

	-- the cap: spat out to the side
	if t >= tm.cap and t < tm.cap + 1.4 then
		local fr = hg.FracHands.Frame(ply)
		if not c.capPos and fr then
			c.capPos, c.capU, c.capN = Vector(c.grip), Vector(c.u), Vector(c.side)
			c.capV = ply:GetVelocity() + fr.fwd * 34 - fr.right * 58 + fr.up * 34
			c.capFloor = ply:GetPos().z + 0.6
		end
		if c.capPos then
			local x = t - tm.cap - 0.1
			local pos = Vector(c.capPos)
			local u, n = c.capU, c.capN
			if x > 0 then
				pos = pos + c.capV * x - Vector(0, 0, 300 * x * x)
				local a = u:AngleEx(n)
				a:RotateAroundAxis(n, 620 * min(x, 0.55))
				u, n = a:Forward(), a:Up()
				local mid = (0.5 * (tool.tip) + 0.5) * tool.scale
				local low = c.capFloor - (pos.z + u.z * mid)
				if low > 0 then pos.z = pos.z + low c.capV = c.capV * 0.9 end
			end
			draw(c, tool, u, n, pos, 0, true, true, col, c.wpn)
		end
	end

	-- a drop where the needle was
	if t >= tm.pull and c.spot and w > 0.97 and not (tm.down and c.sleeve and t > tm.down + 0.75) then
		local k = Out((t - tm.pull) / 0.7)
		local lit = Lit(c.spot, 118, 6, 6)
		render.SetColorMaterial()
		-- (it swells, then runs off a little)
		for i = 0, 2 do render.DrawSphere(c.spot - fr_down(c) * (0.2 * i * k), (0.09 + 0.1 * k) * (1 - i * 0.2), 8, 8, lit) end
	end
end
ARMS[1].draw, ARMS[2].draw, CHEST.draw, NECK.draw = Draw, Draw, Draw, Draw

-- how much of it is in, while it is up to you
local shown, shownP, shownFlow = 0, 0, 0
hook.Add("HUDPaint", "hg_inject_hold", function()
	local ply = LocalPlayer()
	local c = IsValid(ply) and ply.hgCraft
	local tm = c and T[c.name]
	local on = tm and tm.hold and c.p and c.class and not KindOf(c).once and not c.go and CurTime() - c.at > tm.stab
	shown = math.Approach(shown, on and 1 or 0, FrameTime() * (on and 4 or 5))
	if shown <= 0 then return end
	if on then shownP, shownFlow = c.p, c.flow or 0 end
	local W, H = ScrW(), ScrH()
	local bw, a = math.floor(W * 0.16), 255 * E(shown)
	local x, y = math.floor(W / 2 - bw / 2), math.floor(H * 0.92)
	local p = clamp(shownP or 0, 0, 1)
	local function Text(s, font, px, py, al, ax)
		draw.SimpleText(s, font, px + 1, py + 1, Color(0, 0, 0, al * 0.8), ax, TEXT_ALIGN_BOTTOM)
		draw.SimpleText(s, font, px, py, Color(238, 238, 238, al), ax, TEXT_ALIGN_BOTTOM)
	end
	local tip = hg.Tip("medical")
	if tip then Text("HOLD LMB TO INJECT", "FracMed_Label", x, y, a * (0.8 + 0.2 * (1 - shownFlow)), TEXT_ALIGN_LEFT) end
	Text(math.Round(p * 100) .. "%", "FracMed_Val", x + bw, y + 1, a, TEXT_ALIGN_RIGHT)
	local ly = y + math.floor(H * 0.006)
	surface.SetDrawColor(0, 0, 0, a * 0.5)
	surface.DrawRect(x, ly + 1, bw, 2)
	surface.SetDrawColor(255, 255, 255, a * 0.18)
	surface.DrawRect(x, ly, bw, 1)
	surface.SetDrawColor(255, 255, 255, a)
	surface.DrawRect(x, ly - 1, math.floor(bw * p), 2)
	surface.DrawRect(x + math.floor(bw * p) - 1, ly - 4, 1, 8)
	if tip then Text("RMB TO TAKE IT OUT", "FracMed_Label", x, ly + math.floor(H * 0.024), a * 0.78, TEXT_ALIGN_LEFT) end
end)

---------------------------------------------------------------------------
-- what you see of it yourself: it comes on with the thumb and wears off slowly
---------------------------------------------------------------------------
local FEEL = {
	--        colour added r g b           bright contrast colour  sharp blur  beat
	warm = { 0.030, 0.014, -0.010, 0.020, 1.02, 0.86, 0, 0.55, 0.55 },
	rush = { 0.014, 0.004, -0.004, -0.030, 1.20, 1.18, 0.4, 0, 2.3 },
	clear = { -0.010, 0.004, 0.022, 0.012, 1.10, 1.06, 0.9, 0, 0.9 },
	fury = { 0.085, -0.012, -0.018, -0.055, 1.34, 1.25, 1.8, 0.2, 2.9 },
	air = { 0.0, 0.010, 0.018, 0.018, 1.10, 0.92, 0.5, 0.15, 1.1 },
}
local LAST = { warm = 9, rush = 7, clear = 5, fury = 4, air = 4 }
local feel = { w = 0, prick = 0 }
local cm = { ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
local edge = Material("vgui/gradient-u")

hook.Add("Think", "hg_inject_feel", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local dt = FrameTime()
	local c = ply.hgCraft
	local tm = c and T[c.name]
	local want
	if tm and c.class then
		local t = CurTime() - c.at
		if t >= tm.press then
			feel.kind = KindOf(c).feel
			local much = clamp((c.p or 0) - (c.p0 or 0), 0, 1)
			want = tm.hold and much or clamp((t - tm.press) / (tm.done - tm.press), 0, 1) * max(much, 0.25)
		end
		if t >= tm.stab and not c.felt then
			c.felt = true
			feel.prick = 1
			if ViewPunch then ViewPunch(Angle(1.1, 0, c.name == "inject_neck" and -1.6 or 0.6)) end
		end
	end
	if not ply:Alive() then feel.w, feel.prick = 0, 0 return end
	feel.prick = max(feel.prick - dt * 3.4, 0)
	if want then feel.w = max(feel.w, want) else feel.w = max(feel.w - dt / (LAST[feel.kind] or 5), 0) end
end)

hook.Add("RenderScreenspaceEffects", "hg_inject_feel", function()
	local w, prick = feel.w, feel.prick
	if w <= 0.002 and prick <= 0 then return end
	local F = FEEL[feel.kind or "clear"] or FEEL.clear
	w = E(w)
	local now = CurTime()
	-- a heartbeat: two short ones and a pause
	local b = (now * F[9]) % 1
	local beat = (max(1 - math.abs(b - 0.08) / 0.09, 0) + 0.6 * max(1 - math.abs(b - 0.3) / 0.1, 0)) * w
	local slow = 0.5 + 0.5 * sin(now * 1.1)
	cm["$pp_colour_addr"], cm["$pp_colour_addg"], cm["$pp_colour_addb"] = F[1] * w * (0.7 + 0.5 * beat) + 0.05 * prick, F[2] * w, F[3] * w
	cm["$pp_colour_brightness"] = F[4] * w * (0.7 + 0.3 * slow) + 0.03 * beat * (F[9] > 2 and 1 or 0)
	cm["$pp_colour_contrast"] = 1 + (F[5] - 1) * w * (0.8 + 0.4 * beat) + 0.10 * prick
	cm["$pp_colour_colour"] = 1 + (F[6] - 1) * w
	DrawColorModify(cm)
	if F[7] > 0 then DrawSharpen(F[7] * (0.5 + 0.7 * beat) * w + prick, 0.9) end
	if F[8] > 0 and w > 0.05 then DrawMotionBlur(1 - F[8] * 0.62 * w, 0.92, 0.008) end
end)

-- the edges close in with every beat
hook.Add("HUDPaintBackground", "hg_inject_feel", function()
	local w = E(feel.w)
	if w <= 0.01 then return end
	local F = FEEL[feel.kind or "clear"] or FEEL.clear
	local b = (CurTime() * F[9]) % 1
	local beat = max(1 - math.abs(b - 0.08) / 0.12, 0)
	local a = (F[9] > 2 and 120 or 60) * w * (0.55 + 0.45 * beat)
	local W, H = ScrW(), ScrH()
	surface.SetMaterial(edge)
	surface.SetDrawColor(feel.kind == "fury" and 70 or feel.kind == "warm" and 30 or 0, feel.kind == "warm" and 14 or 0, 0, a)
	local d = H * (0.20 + 0.05 * beat)
	surface.DrawTexturedRect(0, 0, W, d)
	surface.DrawTexturedRectRotated(W / 2, H - d / 2, W, d, 180)
	surface.DrawTexturedRectRotated(d / 2, H / 2, H, d, 90)
	surface.DrawTexturedRectRotated(W - d / 2, H / 2, H, d, -90)
end)