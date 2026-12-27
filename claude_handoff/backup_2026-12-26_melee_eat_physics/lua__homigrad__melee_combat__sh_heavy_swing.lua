-- The big ones, held in both hands: sledgehammer, pickaxe, fubar, crowbar, shovels, bats, axes.
-- They are carried the way their own model has it, but every blow with them is posed
-- (cl_heavy_swing.lua). Which way it goes is up to the one who swings:
--
--   LMB        right with D, left with A, overhead with S, or each in turn
--   LMB held   wound up overhead, with D from the right, with A from the left, with S from the
--              hip: an uppercut that hits hardest of all and takes them off their feet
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

-- the way the keys ask for; nil: none of them
function V.Asked(ply, charging)
	if not ply:IsPlayer() then return end
	local l, r = hg.KeyDown(ply, IN_MOVELEFT), hg.KeyDown(ply, IN_MOVERIGHT)
	if hg.KeyDown(ply, IN_BACK) and not hg.KeyDown(ply, IN_FORWARD) then return charging and LOW or OVER end
	if r and not l then return RIGHT end
	if l and not r then return LEFT end
	if charging and hg.KeyDown(ply, IN_FORWARD) then return OVER end
end

-- one after the other; after a pause from the right again
local NEXT = { [RIGHT] = LEFT, [LEFT] = CHOP, [CHOP] = LOW, [LOW] = OVER, [OVER] = RIGHT }
function V.Pick(wep, full)
	local last = wep.GetSwingDir and wep:GetSwingDir() or 0
	if full then return last >= RIGHT and last <= LOW and last or OVER end
	local ply = wep:GetOwner()
	local dir = IsValid(ply) and V.Asked(ply, false)
	-- (the same key twice running: the other blow from that side)
	if dir == RIGHT and last == RIGHT then return CHOP end
	if dir == LEFT and last == LEFT then return LOW end
	if dir then return dir end
	return CurTime() - wep:GetLastAttack() < 3 and NEXT[last] or RIGHT
end

-- winding up, it can still be brought over to another side (SWEP:ThinkAdd)
function V.Choose(wep)
	local charge, ply = wep.hgCharge, wep:GetOwner()
	if not charge or not charge.wound or not IsValid(ply) or not wep.SetSwingDir then return end
	if CLIENT and ply ~= LocalPlayer() then return end
	charge.dir = V.Asked(ply, true) or charge.dir or OVER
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
local TEXT = "\n\nLMB: swing. Right with D, left with A, overhead with S, or each in turn.\nHold LMB: wind up. Overhead, or with D from the right, with A from the left, with S an uppercut that sends them up in the air."

function hg.HeavyMelee(SWEP, o)
	-- What this weapon file itself is built on. Never self.BaseClass here: for a weapon built on
	-- this one (the tree branch, on the bat) that is this one again, and it calls itself forever:
	-- the game freezes as soon as somebody has it
	local under = SWEP.Base or "weapon_melee"
	local function Under() return baseclass.Get(under) end

	SWEP.HeavyGeo = o.geo
	SWEP.MeleeCharge = {
		delay = 0.15, wind = o.wind, min = 0.45, hold = 0, slow = 1.1, hit = o.hit / (SWEP.AnimTime1 * 1.1),
		dmg = o.dmg or 2, pen = o.pen or 1.8, stam = o.stam or 2,
	}
	SWEP.Instructions = string.gsub(string.gsub(SWEP.Instructions or "", "\n*LMB to attack%.", ""), "\n*RMB to block%.", "") .. TEXT .. "\nRMB: block."

	function SWEP:SetupDataTables()
		Under().SetupDataTables(self)
		self:NetworkVar("Int", 11, "SwingDir")
	end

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
