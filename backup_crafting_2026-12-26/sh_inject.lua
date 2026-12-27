-- Injections, as movements instead of a bar that fills up.
--
--   wrist   the left arm comes up in front of you, the sleeve is pushed up, the cap is
--           bitten off, the needle goes into the wrist and the thumb presses it down
--   chest   the left hand feels for the spot over the heart, the needle goes in there
--   neck    into the right side of the neck, the head leans away from it
--
-- One press of the attack key does all of it, walking is allowed. Pressing again while
-- the thumb is down pulls the needle out early and keeps the rest. In a ragdoll, without
-- the left hand or with hg_healanims 0 it works as it always did.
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
		owner.injectedinto = owner.injectedinto or {}
		owner.injectedinto[org.owner] = (owner.injectedinto[org.owner] or 0) + k * much
	end
end

I.Kinds = {
	weapon_morphine = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("morphine", 1, 4) },
	weapon_fentanyl = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("fentanyl", 1, 4) },
	weapon_heroin = { scene = "inject_wrist", tool = "syrette", feel = "warm", dose = Opioid("heroin", 15, 10) },
	weapon_adrenaline = { scene = "inject_wrist", tool = "syringe", feel = "rush", dose = function(org, k) org.adrenalineAdd = math.Approach(org.adrenalineAdd, 4, k * 4) end },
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
local KINDS = I.Kinds

local HOLDS = {}
for class in pairs(KINDS) do HOLDS[class] = true end

-- the moments of each one, in seconds
local T = {
	inject_wrist = { cap = 1.86, stab = 2.62, press = 2.98, done = 4.55, pull = 4.66, len = 5.5 },
	inject_chest = { cap = 1.12, stab = 2.02, press = 2.32, done = 3.42, pull = 3.52, len = 4.3 },
	inject_neck = { cap = 0.72, stab = 1.42, press = 1.62, done = 2.42, pull = 2.52, len = 3.2 },
}
I.Times = T

local CLOTH, CLOTH2 = "npc/footsteps/softshoe_generic6.wav", "snd_jack_hmcd_bandage.wav"
local BITE, PRICK, HISS = "physics/plastic/plastic_box_impact_soft2.wav", "snd_jack_hmcd_needleprick.wav", "snd_jack_sss.wav"

---------------------------------------------------------------------------
-- server
---------------------------------------------------------------------------
if SERVER then
	local function Think(ply, c, t, dt)
		local wep, tm = c.wep, T[c.name]
		local kind = KINDS[wep:GetClass()]
		local org = ply.organism
		if not org or not wep.modeValues then return end
		if not c.pricked and t >= tm.stab then
			c.pricked = true
			ply:ViewPunch(Angle(1.4, 0, c.name == "inject_neck" and -2.6 or 0.8))
		end
		if c.over or t < tm.press or t >= tm.done then return end
		local left = wep.modeValues[1] or 0
		if not c.first then
			c.first = true
			if kind.first then kind.first(org, ply) end
			if wep.poisoned2 then
				org.poison4 = CurTime()
				wep.poisoned2 = nil
			end
			if not ply:Alive() then return end
			if kind.once then
				kind.dose(org, 1, wep, ply, ply)
				wep.modeValues[1] = 0
				c.over = true
				return
			end
		end
		local k = min(dt / (tm.done - tm.press), left)
		kind.dose(org, k, wep, ply, ply)
		-- (what is said about somebody who injects others, for himself it adds up the same)
		if (ply.injectedinto and ply.injectedinto[ply] or 0) > 1 and kind.feel == "warm" then
			local dmg = DamageInfo()
			dmg:SetAttacker(ply)
			hook.Run("HomigradDamage", ply, dmg, HITGROUP_LEFTARM, ply, k * (zb and zb.MaximumHarm or 1))
		end
		wep.modeValues[1] = left - k
		if (c.told or 0) < CurTime() then
			c.told = CurTime() + 0.15
			wep:SetNetVar("modeValues", wep.modeValues)
		end
		local early = c.tap and c.tap > c.at + tm.press + 0.12
		if early or wep.modeValues[1] <= 0.001 then
			if not early then wep.modeValues[1] = 0 end
			c.over = true
			wep:SetNetVar("modeValues", wep.modeValues)
			if t < tm.done - 0.1 then C.Jump(ply, tm.done) end
		end
	end
	for name in pairs(T) do S[name] = S[name] or {} S[name].think = Think end

	function I.Begin(wep)
		local ply = wep:GetOwner()
		local kind = KINDS[wep:GetClass()]
		if not kind or not IsValid(ply) or not ply:IsPlayer() then return false end
		if C.Is(ply) then return true end
		if not GetConVar("hg_healanims"):GetBool() or not ply.organism or not C.Fit(ply, wep) then return false end
		if (wep.modeValues and wep.modeValues[1] or 0) <= 0 then return false end
		if (wep.hgInjectNext or 0) > CurTime() then return true end
		if ply.hgCraft then return true end
		return C.Start(ply, kind.scene, function()
			if not IsValid(wep) then return end
			wep.hgInjectNext = CurTime() + 0.7
			if (wep.modeValues[1] or 0) > 0 then return end
			-- empty: thrown away
			if kind.tool == "pen" then wep:SpawnGarbage(nil, nil, nil, wep.Color, "2211")
			elseif kind.tool == "syrette" then wep:SpawnGarbage(nil, nil, nil, wep.Color) end
			ply:SelectWeapon("weapon_hands_sh")
			wep:Remove()
		end, function()
			if IsValid(wep) then
				wep.hgInjectNext = CurTime() + 0.7
				wep:SetNetVar("modeValues", wep.modeValues)
			end
		end, wep)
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
	if SERVER then return end
	local function Busy(self)
		local owner = self:GetOwner()
		local c = IsValid(owner) and owner.hgCraft
		return c and T[c.name] and (c.w or 0) > 0
	end
	-- (the bar with what is left would lie across the hands)
	local hud = Base("DrawHUD")
	function SWEP:DrawHUD() if not Busy(self) then return hud(self) end end
	function SWEP:DrawWorldModel() if not Busy(self) then return draw(self) end end
	function SWEP:DrawWorldModel2(hidden) if hidden or not Busy(self) then return draw2(self, hidden) end end
end
hook.Add("PreRegisterSWEP", "hg_inject", function(swep, class) I.Patch(swep, class) end)
for class in pairs(KINDS) do
	local stored = weapons.GetStored(class)
	if stored then I.Patch(stored, class) end
end

local WRIST, CHEST, NECK = S.inject_wrist or {}, S.inject_chest or {}, S.inject_neck or {}
S.inject_wrist, S.inject_chest, S.inject_neck = WRIST, CHEST, NECK
for name, tm in pairs(T) do S[name].len, S[name].holds, S[name].always = tm.len, HOLDS, true end
WRIST.sounds = { { 0.05, CLOTH, 50, 110 }, { 0.62, CLOTH2, 52, 128 }, { 1.06, CLOTH2, 52, 140 }, { T.inject_wrist.cap, BITE, 56, 150 }, { T.inject_wrist.stab + 0.04, PRICK, 60, 100 },
	{ T.inject_wrist.press, HISS, 42, 190 }, { T.inject_wrist.pull, PRICK, 50, 125 }, { 4.95, CLOTH, 50, 100 } }
CHEST.sounds = { { 0.05, CLOTH, 50, 110 }, { T.inject_chest.cap, BITE, 56, 150 }, { T.inject_chest.stab + 0.04, PRICK, 64, 84 }, { T.inject_chest.press + 0.25, HISS, 62, 78 }, { T.inject_chest.pull, PRICK, 54, 110 } }
NECK.sounds = { { 0.05, CLOTH, 50, 110 }, { T.inject_neck.cap, BITE, 56, 150 }, { T.inject_neck.stab + 0.04, PRICK, 66, 82 }, { T.inject_neck.press, HISS, 50, 170 }, { T.inject_neck.pull, PRICK, 54, 110 } }

-- lean, knees
WRIST.body = function(t)
	local tm = T.inject_wrist
	local jolt = sin(clamp((t - tm.stab) / 0.4, 0, 1) * pi)
	return 7 * E(t / 0.5) * (1 - E((t - tm.pull) / 0.6)) + 3 * jolt, 0.5 * jolt
end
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
	syringe = { fist = -3.1, tip = 3.25, top = -7.3, travel = 1.5, scale = 0.8 },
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
	local m = C.Model(c, "syr", IsValid(wep) and wep.Model or "models/weapons/w_models/w_jyringe_jroj.mdl")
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

local function Right(ply, wpn, fr, H, pose, w, grip)
	local u = pose.u
	local f = (pose.f - u * pose.f:Dot(u)):GetNormalized()
	local ang = f:AngleEx(u)
	local pos = H.Reach(fr, "R", pose.g - f * 3.5 - ang:Right() * 1.25, 21.5)
	local pole = H.ElbowFor(fr, "R", pos, ang)
	ang = H.Bend((pos - H.Elbow(ply, fr.R, pole, pos)):GetNormalized(), ang, 62, 40)
	ply.lerp_rh = 1
	H.Pole(ply, "R", pole, w)
	H.Place(ply, wpn, "R", pos, ang, w)
	H.Fingers(ply, "R", { -10 - 52 * grip, -14 - 64 * grip, -8 - 38 * grip, w = w, thumb = Angle(0, -8, 0) })
end

-- palm: where it is, f: fingers, n: where it looks. Gives back the wrist and the elbow
local function Left(ply, wpn, fr, H, palm, f, n, w, curl)
	local ang = H.PalmAngle(f, n)
	local pos = H.Reach(fr, "L", H.WristFor(palm, ang), 21.5)
	local pole = H.ElbowFor(fr, "L", pos, ang)
	local elbow = H.Elbow(ply, fr.L, pole, pos)
	ang = H.Bend((pos - elbow):GetNormalized(), ang)
	ply.lerp_lh = 1
	H.Pole(ply, "L", pole, w)
	H.Place(ply, wpn, "L", pos, ang, w)
	H.Fingers(ply, "L", { -6 - 34 * curl, -9 - 42 * curl, -5 - 30 * curl, w = w, thumb = Angle(0, -10 * (1 - curl), 0) })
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

-- how much is left when the thumb goes down, and where the thumb is
local function Press(ply, wpn, c, t, tm)
	if not c.p0 then
		local v = wpn.modeValues or wpn.GetNetVar and wpn:GetNetVar("modeValues")
		c.p0 = 1 - clamp(istable(v) and tonumber(v[1]) or 1, 0, 1)
		c.p = c.p0
	end
	local x = clamp((t - tm.press) / (tm.done - tm.press), 0, 1)
	if not c.jumped then c.p = max(c.p, c.p0 + x) end
	c.p = min(c.p, 1)
	c.draw = E(t / 0.7)
	c.thumb = E((t - tm.press + 0.26) / 0.2) * (1 - E((t - tm.pull) / 0.25))
	return c.p
end

local function Common(ply, wpn, c, t, tm)
	c.n = FrameNumber()
	c.class = wpn:GetClass()
	c.wpn = wpn
	c.tool = TOOLS[KINDS[c.class].tool]
	local w = E(t / 0.38) * (1 - E((t - tm.len + 0.5) / 0.46))
	c.w = w
	Press(ply, wpn, c, t, tm)
	return w, c.tool
end

---------------------------------------------------------------------------
WRIST.hands = function(ply, wpn, c, t, fr, H)
	local tm = T.inject_wrist
	local w, tool = Common(ply, wpn, c, t, tm)

	-- the arm: up in front of the face, wrist to the sky. It gives when the needle goes in
	local jolt = Out((t - tm.stab) / 0.05) * math.exp(-max(t - tm.stab, 0) * 5)
	local shake = jolt * sin(t * 62) * 0.22
	local tug = sin(clamp((t - 0.58) / 0.34, 0, 1) * pi) + sin(clamp((t - 1.02) / 0.34, 0, 1) * pi)
	local curl = 0.18 + 0.62 * Out((t - tm.stab) / 0.06) * (1 - 0.5 * E((t - tm.stab - 0.3) / 0.5)) + 0.25 * E(t / 0.4) * (1 - E((t - 1.5) / 0.3))
	curl = Lerp(E((t - tm.pull) / 0.3), curl, 0.35)
	local palm = At(fr, 16.8 - 0.7 * tug, 0.6 + shake, -2.2 - 1.1 * jolt + 0.25 * sin(t * 1.7))
	local wrist, elbow = Left(ply, wpn, fr, H, palm, Dir(fr, 0.66, 0.66, 0.3), Dir(fr, -0.45, -0.12, 0.88), w, curl)

	-- the arm as it lies there: along it, and up out of the inside of the wrist
	local along = (wrist - elbow):GetNormalized()
	local up = Dir(fr, -0.45, -0.12, 0.88)
	up = (up - along * up:Dot(along)):GetNormalized()
	c.spot = wrist - along * 1.9 + up * 0.85
	c.up, c.along = up, along

	-- the sleeve: two tugs, and down again when the arm drops
	local roll = 0.42 * E((t - 0.6) / 0.3) + 0.58 * E((t - 1.04) / 0.32)
	c.roll = roll * (1 - E((t - tm.len + 0.42) / 0.36))

	local across = along:Cross(up)
	-- the hand on the sleeve, pushing it towards the elbow
	local function OnSleeve(back) return Pose(wrist - along * back + up * 2.7, along * 0.9 + up * 0.35, across:Dot(fr.right) < 0 and across or -across) end
	local rest = Pose(At(fr, 13, 6, -9), Dir(fr, 0.2, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
	local bite = Bite(ply, fr, tool)
	local u = -up * 0.86 - along * 0.42 - fr.right * 0.26
	local fing = Dir(fr, 0.55, -0.8, 0.05)
	local over = Tip(tool, c.spot, u, fing, 1.3 + 0.12 * sin(t * 9))
	local back = Tip(tool, c.spot, u, fing, 4.6)
	local into = Tip(tool, c.spot, u, fing, -1.15 + 0.12 * c.thumb * sin(t * 23) * 0.4)

	local pose = Mix(E(t / 0.42), rest, OnSleeve(0.4))
	pose = Mix(E((t - 0.6) / 0.3), pose, OnSleeve(3.2))
	pose = Mix(E((t - 0.9) / 0.13), pose, OnSleeve(2.2))
	pose = Mix(E((t - 1.04) / 0.32), pose, OnSleeve(6.6))
	pose = Mix(E((t - 1.38) / 0.36), pose, bite)
	-- (the teeth hold the cap: a jerk, then on to the arm)
	pose = Mix(Out((t - tm.cap) / 0.16) * 0.3 + 0.7 * E((t - tm.cap - 0.05) / 0.38), pose, over)
	pose = Mix(E((t - tm.stab + 0.26) / 0.18), pose, back)
	pose = Mix(clamp((t - tm.stab) / 0.065, 0, 1) ^ 2, pose, into)
	pose = Mix(Out((t - tm.pull) / 0.16), pose, Tip(tool, c.spot, u, fing, 3.4))
	pose = Mix(E((t - tm.pull - 0.22) / 0.5), pose, Pose(At(fr, 12, 9, -13), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
	Right(ply, wpn, fr, H, pose, w, 1)
end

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
	pose = Mix(E((t - tm.pull - 0.24) / 0.5), pose, Pose(At(fr, 12, 9, -13), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
	Right(ply, wpn, fr, H, pose, w, 1)
end

---------------------------------------------------------------------------
NECK.hands = function(ply, wpn, c, t, fr, H)
	local tm = T.inject_neck
	local w, tool = Common(ply, wpn, c, t, tm)
	-- the head goes over to the left and back when it is in
	local lean = E((t - 0.95) / 0.35) * (1 - E((t - tm.pull) / 0.45))
	local hurt = Out((t - tm.stab) / 0.06) * (1 - E((t - tm.pull) / 0.5))
	for i, name in ipairs({ "Neck1", "Head1" }) do
		local b = ply:LookupBone("ValveBiped.Bip01_" .. name)
		local m = b and ply:GetBoneMatrix(b)
		if m and lean > 0 then
			local a = m:GetAngles()
			a:RotateAroundAxis(fr.fwd, -(i == 1 and 9 or 15) * lean + (3 * hurt * sin(t * 31)) * 0.4)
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

	local rest = Pose(At(fr, 13, 6, -8), Dir(fr, 0.2, -0.3, -0.9), Dir(fr, 0.7, -0.7, 0.1))
	local u = Dir(fr, -0.28, -0.93, -0.2)
	local fing = Dir(fr, -0.5, 0.1, 0.86)
	local pose = Mix(E((t - tm.cap + 0.66) / 0.45), rest, Bite(ply, fr, tool))
	pose = Mix(Out((t - tm.cap) / 0.14) * 0.3 + 0.7 * E((t - tm.cap - 0.05) / 0.34), pose, Tip(tool, spot, u, fing, 1.6))
	pose = Mix(E((t - tm.stab + 0.24) / 0.16), pose, Tip(tool, spot, u, fing, 4.4))
	pose = Mix(clamp((t - tm.stab) / 0.06, 0, 1) ^ 2, pose, Tip(tool, spot, u, fing, -1.5 + 0.07 * sin(t * 30) * c.thumb))
	pose = Mix(Out((t - tm.pull) / 0.14), pose, Tip(tool, spot, u, fing, 3.2))
	pose = Mix(E((t - tm.pull - 0.18) / 0.45), pose, Pose(At(fr, 12, 9, -13), Dir(fr, 0.4, 0.5, -0.8), Dir(fr, 0.8, -0.2, -0.4)))
	Right(ply, wpn, fr, H, pose, w, 1)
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
	if c.name == "inject_wrist" and hg.Sleeve then hg.Sleeve.AfterIK(ply, c.roll or 0) end
end
WRIST.after, CHEST.after, NECK.after = After, After, After

---------------------------------------------------------------------------
-- drawing it
---------------------------------------------------------------------------
-- which way a drop runs: along the arm, or down
local function fr_down(c) return c.along and (c.along * 0.8 + c.up:Cross(c.along) * 0.6) or vector_up end

local function Draw(ply, c, t)
	local tm = T[c.name]
	local tool = c.tool
	if not tool or not c.grip or not c.class then return end
	local kind = KINDS[c.class]
	local draw = DRAW[kind.tool]
	local col = IsValid(c.wpn) and c.wpn.Color or nil
	local w = c.w or 0
	if c.roll and c.roll > 0.01 and hg.Sleeve then hg.Sleeve.Draw(ply, c.roll) end

	if t < tm.len - 0.2 then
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
	if t >= tm.pull and c.spot and w > 0.97 then
		local k = Out((t - tm.pull) / 0.7)
		local lit = Lit(c.spot, 118, 6, 6)
		render.SetColorMaterial()
		-- (it swells, then runs off a little)
		for i = 0, 2 do render.DrawSphere(c.spot - fr_down(c) * (0.2 * i * k), (0.09 + 0.1 * k) * (1 - i * 0.2), 8, 8, lit) end
	end
end
WRIST.draw, CHEST.draw, NECK.draw = Draw, Draw, Draw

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
			feel.kind = KINDS[c.class].feel
			feel.amount = clamp((c.p or 0) - (c.p0 or 0), 0.25, 1)
			want = clamp((t - tm.press) / (tm.done - tm.press), 0, 1) * feel.amount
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