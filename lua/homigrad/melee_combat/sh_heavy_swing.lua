-- The big ones, held in both hands: sledgehammer, pickaxe, fubar, crowbar, shovels, bats, axes.
-- They are carried the way their own model has it, but every blow with them is posed
-- (cl_heavy_swing.lua). Which way it goes is up to where the one who swings looks (V.Look), not
-- to where they walk:
--
--   LMB        turning to the left it goes from the right to the left, turning to the right the other
--              way, looking down it comes from above, looking up it comes from below. Looking
--              straight ahead: each in turn
--   LMB held   wound up overhead, or by the same rule. From below: an uppercut that hits hardest of
--              all and takes them off their feet
--
-- Here: the way of the blow, what it does to who is hit, and hg.HeavyMelee(SWEP, ...), called at
-- the end of each of those weapon files. The mace (weapon_hg_mace.lua) uses the same ways.

hg = hg or {}
hg.HeavySwing = hg.HeavySwing or {}
local V = hg.HeavySwing

local RIGHT, LEFT, OVER, LOW, CHOP = 1, 2, 3, 4, 5
V.RIGHT, V.LEFT, V.OVER, V.LOW, V.CHOP = RIGHT, LEFT, OVER, LOW, CHOP

-- ang: the way it goes (0 from right to left, -90 down, 90 up), rads: how far round.
-- punch: what the swing does to your view. (LOW as a short one comes up from the left hip)
local WAY = {
	[RIGHT] = { ang = -12, rads = 95, full = 125, punch = Angle(1, 2.6, -1.2) },
	[LEFT] = { ang = -168, rads = 95, full = 125, punch = Angle(1, -2.6, 1.2) },
	[OVER] = { ang = -88, rads = 80, full = 100, punch = Angle(3.2, 0.3, 0) },
	[LOW] = { ang = 80, rads = 90, full = 105, punch = Angle(-3.4, 0.8, 0), short = 142, shortPunch = Angle(-1.6, -2.2, 1) },
	[CHOP] = { ang = -42, rads = 90, full = 110, punch = Angle(2.4, 1.8, -0.8) },
}
V.WAY = WAY
V.WHOOSH = {
	short = { "weapons/tfa_l4d_mw2019/bat/bat_swing_miss1.wav", "weapons/tfa_l4d_mw2019/bat/bat_swing_miss2.wav" },
	full = { "weapons/tfa_l4d_mw2019/sledgehammer/guitar_swing_miss1.wav", "weapons/tfa_l4d_mw2019/sledgehammer/guitar_swing_miss2.wav" },
}
V.UPPERCUT = 1.35 -- times the damage of any other charged blow

-- Where the eyes have been going, counted in commands and not in seconds: the server and the client
-- that swings run the same commands, so both come to the same way.
local FADE = 0.93 -- how much of a turn is left one command later
local TURNED = 6 -- degrees that count as looking to a side
local KEPT = 34 -- commands (half a second) it is remembered for
local UP, DOWN = -17, 24 -- degrees
hook.Add("SetupMove", "hg_swing_look", function(ply, _, cmd)
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not (wep.hgLookSwing or V.KNIVES[wep:GetClass()]) then return end
	local k = ply.hgSwingLook
	if not k then k = { n = 0, sum = 0, left = 0, side = 0 } ply.hgSwingLook = k end
	-- (run again to correct a prediction: it has been counted)
	local n = cmd:CommandNumber()
	if n ~= 0 and n <= k.n and k.n - n < 1000 then return end
	k.n = n
	local a = cmd:GetViewAngles()
	local d = k.yaw and math.AngleDifference(a.y, k.yaw) or 0
	k.yaw, k.pitch = a.y, math.NormalizeAngle(a.p)
	k.sum = k.sum * FADE + math.Clamp(d, -30, 30)
	if math.abs(k.sum) > TURNED then k.side, k.left = k.sum > 0 and RIGHT or LEFT, KEPT
	elseif k.left > 0 then k.left = k.left - 1 end
end)

-- (knives have two ways to be held: every way with each of them, cl_melee_swap.lua)
V.KNIVES = {
	weapon_melee = true, weapon_kabar = true, weapon_bayonet = true, weapon_buck200knife = true, weapon_sogknife = true,
	weapon_kitchenknife = true, weapon_pocketknife = true, weapon_scalpel = true, weapon_tridagger = true, weapon_hg_scissors = true,
	weapon_hg_boxcutter = true, weapon_hg_swissknife = true,
}

-- the way the eyes ask for; nil: they look straight ahead
function V.Look(ply)
	local k = ply.hgSwingLook
	if not k or not k.pitch then return end
	if k.pitch > DOWN then return OVER end
	if k.pitch < UP then return LOW end
	if k.left > 0 then return k.side end
end
function V.Asked(ply) return ply:IsPlayer() and V.Look(ply) or nil end

-- one after the other; after a pause from the right again
local NEXT = { [RIGHT] = LEFT, [LEFT] = CHOP, [CHOP] = LOW, [LOW] = OVER, [OVER] = RIGHT }
function V.Pick(wep, full)
	local last = wep.GetSwingDir and wep:GetSwingDir() or 0
	if full then return last >= RIGHT and last <= LOW and last or OVER end
	local ply = wep:GetOwner()
	local dir = IsValid(ply) and V.Asked(ply)
	-- (the same side twice running: the other blow from that side)
	if dir == RIGHT and last == RIGHT then return CHOP end
	if dir == LEFT and last == LEFT then return LOW end
	if dir then return dir end
	return CurTime() - wep:GetLastAttack() < 3 and NEXT[last] or RIGHT
end

-- a knife, looking straight ahead: slashes to and fro, stabs from above
function V.Usual(wep, slash)
	if not slash then return OVER end
	local first = wep.ChargeCross and LEFT or RIGHT
	if CurTime() - wep:GetLastAttack() < 1.4 and wep:GetSwingDir() == first then return first == LEFT and RIGHT or LEFT end
	return first
end
-- a blow with one starts (weapon_melee.lua, on the server and on the client that swings it): which way,
-- and that it is looked for where the blade goes
local CUT, POINT = { -12, -168, -68, 66 }, { -25, -155, -90, 50 }
function V.Knife(wep, slash, charged)
	if not V.KNIVES[wep:GetClass()] or not wep.SetSwingDir then return end
	local ply = wep:GetOwner()
	local dir = wep:GetSwingDir()
	if not charged or dir < RIGHT or dir > LOW then dir = IsValid(ply) and V.Asked(ply) or V.Usual(wep, slash) end
	wep:SetSwingDir(dir)
	if slash then wep.SwingAng2 = CUT[dir] else wep.SwingAng = POINT[dir] end
end

-- winding up, it can still be brought over to another side (SWEP:ThinkAdd)
function V.Choose(wep)
	local charge, ply = wep.hgCharge, wep:GetOwner()
	if not charge or not charge.wound or not IsValid(ply) or not wep.SetSwingDir then return end
	if CLIENT and ply ~= LocalPlayer() then return end
	charge.dir = V.Asked(ply) or charge.dir or V.KNIVES[wep:GetClass()] and V.Usual(wep, charge.kind == 2) or OVER
	if wep:GetSwingDir() ~= charge.dir then wep:SetSwingDir(charge.dir) end
end

-- an attack starts, on the server and on the client that swings it: the way of it, in a name that
-- goes to everybody who sees it
function V.Begin(wep, name)
	local swing = wep.hgSwing
	local full = swing ~= nil
	local dir = V.Pick(wep, full)
	wep:SetSwingDir(dir)
	local way = WAY[dir]
	wep.SwingAng = not full and way.short or way.ang
	wep.AttackRads = full and way.full or way.rads
	wep.ViewPunch1 = not full and way.shortPunch or way.punch
	wep.AttackSwing = table.Random(full and V.WHOOSH.full or V.WHOOSH.short)
	if full and dir == LOW then
		swing.dmg, swing.launch = swing.dmg * V.UPPERCUT, swing.power or 1
	end
	return name .. "_" .. dir .. (full and "_full" or "")
end

---------------------------------------------------------------------------
-- an uppercut lands: off their feet, up a little and away
---------------------------------------------------------------------------
if SERVER then
	local function Throw(rag, push)
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				phys:Wake()
				local v = phys:GetVelocity()
				phys:SetVelocity(Vector(v.x * 0.4 + push.x, v.y * 0.4 + push.y, math.max(v.z, 0) * 0.3 + push.z))
				phys:AddAngleVelocity(VectorRand(-60, 60))
			end
		end
	end

	function V.Landed(wep, ent)
		local swing, owner = wep.hgSwing, wep:GetOwner()
		if not swing or not swing.launch or swing.launched or not IsValid(ent) or not IsValid(owner) then return end
		local ply = hg.RagdollOwner(ent) or ent
		local body = ply:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() or ent:IsNextBot()
		if not body then return end
		swing.launched = true
		local heavy = math.Clamp(((wep.weight or 1) - 1) / 2.5, 0, 1)
		local up = Lerp(heavy, 190, 255) * (0.7 + 0.3 * swing.launch)
		local push = owner:GetAimVector()
		push.z = 0
		push:Normalize()
		push = push * (up * 0.42) + Vector(0, 0, up)
		owner:EmitSound("physics/body/body_medium_break" .. math.random(2, 4) .. ".wav", 68, math.random(78, 88), 0.9)
		-- (killed or knocked over by the blow itself, there is another body to throw a moment later)
		if ply:IsPlayer() and ply:Alive() and not IsValid(ply.FakeRagdoll) then hg.ForceDown(ply, 1.6, "uppercut") end
		timer.Simple(0.02, function()
			local rag = IsValid(ply) and ply:IsPlayer() and (IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetNWEntity("RagdollDeath")) or ent
			if not IsValid(rag) then return end
			if rag:IsRagdoll() then
				-- (no catching themselves on their feet from this)
				rag.hgStumbleTest = true
				if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "uppercut") end
				if hg.Motor and hg.Motor.Stop then hg.Motor.Stop(rag, 0) end
				Throw(rag, push)
			else rag:SetVelocity(push) end
		end)
	end
end

---------------------------------------------------------------------------
-- for the weapon files. geo: the thing in the right hand (cl_heavy_swing.lua), wind: seconds to
-- wind it up all the way, hit: seconds from letting go until it lands
---------------------------------------------------------------------------
local TEXT = "\n\nLMB: swing. It goes the way you look: turn left or right for a swing to that side, look down for one from above, up for one from below.\nHold LMB: wind up, the same way. Looking up it is an uppercut that sends them up in the air."

function hg.HeavyMelee(SWEP, o)
	-- What this weapon file itself is built on. Never self.BaseClass here: for a weapon built on
	-- this one (the tree branch, on the bat) that is this one again, and it calls itself forever:
	-- the game freezes as soon as somebody has it
	local under = SWEP.Base or "weapon_melee"
	local function Under() return baseclass.Get(under) end

	SWEP.HeavyGeo = o.geo
	SWEP.hgLookSwing = true
	SWEP.MeleeCharge = {
		delay = 0.15, wind = o.wind, min = 0.45, hold = 0, slow = 1.1, hit = o.hit / (SWEP.AnimTime1 * 1.1),
		dmg = o.dmg or 2, pen = o.pen or 1.8, stam = o.stam or 2,
	}
	SWEP.Instructions = string.gsub(string.gsub(SWEP.Instructions or "", "\n*LMB to attack%.", ""), "\n*RMB to block%.", "") .. TEXT .. "\nRMB: block."

	function SWEP:ThinkAdd() V.Choose(self) end

	local add = SWEP.PrimaryAttackAdd
	function SWEP:PrimaryAttackAdd(ent, trace)
		if add then add(self, ent, trace) end
		if SERVER then V.Landed(self, ent) end
	end

	function SWEP:PlayAnim(anim, time, cycling, callback, reverse, sendtoclient, forceSeq, from)
		if anim == "attack" and not forceSeq and self.SetSwingDir then forceSeq = V.Begin(self, "heavy") end
		if CLIENT and V.Can and V.Can(self) then
			if GetPredictionPlayer and IsValid(GetPredictionPlayer()) and not IsFirstTimePredicted() then return end
			local dir, full = string.match(forceSeq or "", "^heavy_(%d)(_?%a*)$")
			if dir then
				full = full == "_full"
				-- slowed down with the clip when they are tired; the middle of the blow
				local part = full and self.MeleeCharge.hit or self.AttackTime / self.AnimTime1
				V.Swing(self, tonumber(dir), full, time * part + self.AttackTimeLength * 0.5 * (time / self.AnimTime1), time)
				-- (its own clip only holds it)
				return Under().PlayAnim(self, "idle", 10, true)
			end
			V.Stop(self)
		end
		return Under().PlayAnim(self, anim, time, cycling, callback, reverse, sendtoclient, forceSeq, from)
	end

	if SERVER then return end

	local hold, body, camera = SWEP.FracHold, SWEP.FracBody, SWEP.Camera
	function SWEP:FracHold(ply, ent)
		if hold then hold(self, ply, ent) end
		V.Hands(self, ply, ent)
	end
	function SWEP:FracBody()
		if V.On(self) then return V.Body(self) end
		if body then return body(self) end
	end
	function SWEP:Camera(eyePos, eyeAng, view, vellen)
		if self.hvSt then V.View(self) end
		return (camera or Under().Camera)(self, eyePos, eyeAng, view, vellen)
	end
	function SWEP:OnStruck(soft) return V.Struck(self, soft) end
	function SWEP:OnThrown() return V.Struck(self, false, true) end
end
