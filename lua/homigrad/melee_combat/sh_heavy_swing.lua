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
-- only swords: the point straight at them, and slanting down from the left shoulder
local STAB, CHOPL = 6, 7
V.STAB, V.CHOPL = STAB, CHOPL

-- ang: the way it goes (0 from right to left, -90 down, 90 up), rads: how far round.
-- punch: what the swing does to your view. (LOW as a short one comes up from the left hip)
local WAY = {
	[RIGHT] = { ang = -12, rads = 95, full = 125, punch = Angle(1, 2.6, -1.2) },
	[LEFT] = { ang = -168, rads = 95, full = 125, punch = Angle(1, -2.6, 1.2) },
	[OVER] = { ang = -88, rads = 80, full = 100, punch = Angle(3.2, 0.3, 0) },
	[LOW] = { ang = 80, rads = 90, full = 105, punch = Angle(-3.4, 0.8, 0), short = 142, shortPunch = Angle(-1.6, -2.2, 1) },
	[CHOP] = { ang = -42, rads = 90, full = 110, punch = Angle(2.4, 1.8, -0.8) },
	[STAB] = { ang = -90, rads = 45, full = 50, punch = Angle(1.2, 0.5, 0) },
	[CHOPL] = { ang = -138, rads = 90, full = 110, punch = Angle(2.4, -1.8, 0.8) },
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
	if not IsValid(wep) or not wep.ismelee2 then return end
	local k = ply.hgSwingLook
	if not k then k = { n = 0, sum = 0, left = 0, side = 0 } ply.hgSwingLook = k end
	-- (run again to correct a prediction: it has been counted)
	local n = cmd:CommandNumber()
	if n ~= 0 and n <= k.n and k.n - n < 1000 then return end
	k.n = n
	local a = cmd:GetViewAngles()
	local d = k.yaw and math.AngleDifference(a.y, k.yaw) or 0
	local up = k.pitch and k.pitch - math.NormalizeAngle(a.p) or 0
	k.yaw, k.pitch = a.y, math.NormalizeAngle(a.p)
	k.sum = k.sum * FADE + math.Clamp(d, -30, 30)
	k.rise = (k.rise or 0) * FADE + math.Clamp(up, -30, 30)
	if math.abs(k.sum) > TURNED then k.side, k.left = k.sum > 0 and RIGHT or LEFT, KEPT
	elseif k.left > 0 then k.left = k.left - 1 end
end)

-- Swinging into the blow: the body turned the way the weapon goes, at the moment it lands. What was
-- turned earlier fades within a tenth of a second or two, so it has to be timed. -1 (turned away from
-- it) .. 0 (stood still) .. 1 (all the way round with it)
local CALM, WHOLE = 7, 46 -- degrees, faded
function V.Momentum(wep, ply, second)
	local k = ply.hgSwingLook
	if not k then return 0 end
	local a = math.rad((second and wep.SwingAng2 or wep.SwingAng) or -90)
	local with = k.sum * math.cos(a) + (k.rise or 0) * math.sin(a)
	-- a thrust: the step that is behind it counts
	if hg.MeleeHit and hg.MeleeHit.IsThrust(wep, second and 2 or 1) or wep.HeavyGeo and wep.HeavyGeo.sword and wep:GetSwingDir() == STAB then
		with = ply:GetVelocity():Dot(ply:GetAimVector()) * 0.17
	end
	if with < 0 then return -math.Clamp((-with - CALM) / WHOLE, 0, 1) end
	return math.Clamp((with - CALM) / (WHOLE - CALM), 0, 1)
end

-- (knives have two ways to be held: every way with each of them, cl_melee_swap.lua)
V.KNIVES = {
	weapon_melee = true, weapon_kabar = true, weapon_bayonet = true, weapon_buck200knife = true, weapon_sogknife = true,
	weapon_kitchenknife = true, weapon_pocketknife = true, weapon_scalpel = true, weapon_tridagger = true, weapon_hg_scissors = true,
	weapon_hg_boxcutter = true, weapon_hg_swissknife = true, weapon_hg_pushdagger = true,
}

-- the way the eyes ask for; nil: they look straight ahead
function V.Look(ply)
	local k = ply.hgSwingLook
	if not k or not k.pitch then return end
	if k.pitch > DOWN then return OVER end
	if k.pitch < UP then return LOW end
	if k.left > 0 then return k.side end
end
function V.Asked(ply)
	local dir = ply:IsPlayer() and V.Look(ply) or nil
	-- (a blade in the left hand: its outside is the other side)
	if dir and dir <= LEFT and hg.Dual then
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep.hgSwingLeft and hg.Dual.IsBlades(wep) then return dir == RIGHT and LEFT or RIGHT end
	end
	return dir
end

-- one after the other; after a pause from the right again
local NEXT = { [RIGHT] = LEFT, [LEFT] = CHOP, [CHOP] = LOW, [LOW] = OVER, [OVER] = RIGHT }
-- a sword goes on from where the last cut ended: shoulder to hip, up again the same way, across, back
-- across, straight down, the point after it while the arms are out, and from the other shoulder
local NEXTCUT = { [CHOP] = LOW, [LOW] = RIGHT, [RIGHT] = LEFT, [LEFT] = OVER, [OVER] = STAB, [STAB] = CHOPL, [CHOPL] = CHOP }
function V.Pick(wep, full)
	local last = wep.GetSwingDir and wep:GetSwingDir() or 0
	local sword = wep.HeavyGeo and wep.HeavyGeo.sword
	if full then return last >= RIGHT and last <= (sword and CHOPL or wep.HeavyGeo and CHOP or LOW) and last or OVER end
	local ply = wep:GetOwner()
	-- the guard held up and then the left button: straight at them with the point
	if sword and IsValid(ply) and ply:IsPlayer() and hg.KeyDown(ply, IN_ATTACK2) then return STAB end
	local dir = IsValid(ply) and V.Asked(ply)
	-- (the same side twice running: the other blow from that side)
	if dir == RIGHT and last == RIGHT then return CHOP end
	if dir == LEFT and last == LEFT then return sword and CHOPL or LOW end
	if sword and dir == OVER and last == OVER then return STAB end
	if dir then return dir end
	return CurTime() - wep:GetLastAttack() < 3 and (sword and NEXTCUT or NEXT)[last] or sword and CHOP or RIGHT
end

-- a blade in each hand: the backhanded blow starts from in front of the other arm and the face. It goes
-- up from below instead
function V.Free(wep, dir)
	if dir == LEFT and hg.Dual and hg.Dual.IsBlades(wep) then return LOW end
	return dir
end

-- a knife, looking straight ahead: slashes to and fro, stabs from above
function V.Usual(wep, slash)
	local last = CurTime() - wep:GetLastAttack() < 1.4 and wep:GetSwingDir() or 0
	if hg.Dual and hg.Dual.IsBlades(wep) then
		local ways = wep.hgDualWays
		return V.Free(wep, CurTime() - wep:GetLastAttack() < 1.4 and ways and (slash and V.NextSlash or V.NextStab)[ways[wep.hgSwingLeft == true]] or slash and RIGHT or OVER)
	end
	if not slash then return V.NextStab[last] or OVER end
	return V.NextSlash[last] or (wep.ChargeCross and LEFT or RIGHT)
end
-- a blow with one starts (weapon_melee.lua, on the server and on the client that swings it): which way,
-- and that it is looked for where the blade goes
local CUT, POINT = { -12, -168, -68, 66 }, { -25, -155, -90, 50 }
function V.Knife(wep, slash, charged)
	if not V.KNIVES[wep:GetClass()] or not wep.SetSwingDir then return end
	local ply = wep:GetOwner()
	local dir = wep:GetSwingDir()
	if not charged or dir < RIGHT or dir > LOW then dir = IsValid(ply) and V.Asked(ply) or V.Usual(wep, slash) end
	dir = V.Free(wep, dir)
	if hg.Dual and hg.Dual.IsBlades(wep) then
		wep.hgDualWays = wep.hgDualWays or {}
		wep.hgDualWays[wep.hgSwingLeft == true] = dir
	end
	wep:SetSwingDir(dir)
	if slash then wep.SwingAng2 = CUT[dir] else wep.SwingAng = POINT[dir] end
end

-- a knife goes on as well. Slashes: across, back, up from below, down; stabs: from above, from the
-- right, backhanded, up from below
V.NextSlash = { [RIGHT] = LEFT, [LEFT] = LOW, [LOW] = OVER, [OVER] = RIGHT }
V.NextStab = { [OVER] = RIGHT, [RIGHT] = LEFT, [LEFT] = LOW, [LOW] = OVER }

---------------------------------------------------------------------------
-- everything else (hatchets, hammers, pipes, pans, machetes, chairs...): one clip of its own model.
-- The whole swing is turned round the shoulder, so one after the other it comes from the side,
-- slanting down, up from below and from overhead
---------------------------------------------------------------------------
local TURNS = { [RIGHT] = -12, [CHOP] = -44, [OVER] = -86, [LOW] = 52 }
local NEXTCLIP = { [RIGHT] = CHOP, [CHOP] = LOW, [LOW] = OVER, [OVER] = RIGHT }
local NOWAYS = { weapon_ballistic_shield = true, weapon_fiberwire = true, weapon_hg_chain = true, weapon_ram = true, weapon_drill = true, weapon_hg_mace = true, weapon_hg_beartrap = true, weapon_hg_extinguisher = true, weapon_hg_wheelbarrow = true }
function V.ClipWays(wep)
	local yes = wep.hgClipWays
	if yes == nil then
		yes = wep.ismelee and wep.SetSwingDir and not wep.HeavyGeo and not wep.ModePoses and not V.KNIVES[wep:GetClass()] and not NOWAYS[wep:GetClass()]
			and (tonumber(wep.AttackRads) or 65) >= 30 and hg.MeleeHit ~= nil and not hg.MeleeHit.IsThrust(wep, 1) and wep.AnimList ~= nil and true or false
		wep.hgClipWays = yes
	end
	return yes
end
-- the way its clip goes by itself
function V.ClipBase(wep)
	if not wep.hgWayBase then wep.hgWayBase = math.NormalizeAngle(tonumber(wep.SwingAng) or -90) end
	return wep.hgWayBase
end
function V.ClipFirst(wep)
	local base, best, off = V.ClipBase(wep), RIGHT, 999
	for dir, ang in pairs(TURNS) do
		local d = math.abs(math.AngleDifference(ang, base))
		if d < off then best, off = dir, d end
	end
	return best
end
function V.ClipTurn(wep, dir) return TURNS[dir] and math.Clamp(math.AngleDifference(TURNS[dir], V.ClipBase(wep)), -95, 95) or 0 end
-- an attack starts (weapon_melee.lua, server and the client that swings it)
function V.Clip(wep, charged)
	if not V.ClipWays(wep) then return end
	V.ClipBase(wep)
	local ply = wep:GetOwner()
	local last = wep:GetSwingDir()
	local dir
	if charged then dir = TURNS[last] and last or V.ClipFirst(wep)
	else
		dir = IsValid(ply) and V.Asked(ply)
		if dir == LEFT then dir = CHOP end
		if not dir or dir == last then
			dir = CurTime() - wep:GetLastAttack() < 2 and NEXTCLIP[last] or V.ClipFirst(wep)
		end
	end
	wep:SetSwingDir(dir)
	wep.SwingAng = V.ClipBase(wep) + V.ClipTurn(wep, dir)
end

-- the wheel, while something is held back: from below, from the side, from above, from the other side
-- (all that there are, one after the other)
local ROUND, ROUNDCLIP, ROUNDBIG = { LOW, RIGHT, OVER, LEFT }, { LOW, RIGHT, CHOP, OVER }, { LOW, RIGHT, CHOP, OVER, LEFT }
local ROUNDSWORD = { LOW, RIGHT, CHOP, OVER, CHOPL, LEFT, STAB }
local function Turned(wep, step, to)
	local charge = wep.hgCharge
	if not charge or not charge.wound or not wep.SetSwingDir then return end
	local clip = V.ClipWays(wep)
	if not clip and not wep.hgLookSwing and not V.KNIVES[wep:GetClass()] then return end
	local list = clip and ROUNDCLIP or wep.HeavyGeo and (wep.HeavyGeo.sword and ROUNDSWORD or ROUNDBIG) or ROUND
	if to then
		if not table.HasValue(list, to) then return end
		charge.wheel = to
		return true
	end
	local at = 1
	for i, dir in ipairs(list) do if dir == (charge.wheel or wep:GetSwingDir()) then at = i end end
	charge.wheel = list[(at - 1 + step) % #list + 1]
	return true
end
if SERVER then
	util.AddNetworkString("hg_swing_wheel")
	net.Receive("hg_swing_wheel", function(_, ply)
		-- (which one it is, not how far on: the two never drift apart)
		local to = net.ReadUInt(3)
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and wep.ismelee and Turned(wep, 0, to) then V.Choose(wep) end
	end)
else
	function V.Wheel(ply, key, down)
		if key ~= "invprev" and key ~= "invnext" then return end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) or not wep.ismelee or not wep.hgCharge or not wep.hgCharge.wound then return end
		-- a notch of the wheel is pressed and let go of: that is one step, not two
		if down == false then return true end
		local up = key == "invprev"
		if Turned(wep, up and 1 or -1) then
			net.Start("hg_swing_wheel") net.WriteUInt(wep.hgCharge.wheel, 3) net.SendToServer()
			V.Choose(wep)
			ply:EmitSound("player/clothes_generic_foley_0" .. math.random(5) .. ".wav", 45, math.random(105, 120), 0.35)
		end
		return true
	end

	local function Smooth(x) x = math.Clamp(x, 0, 1) return x * x * (3 - 2 * x) end
	-- forward, right, up; the head of it up, to the left, over to the right
	local HELD = { [RIGHT] = { -1, 11, -2, 0, -20, 22 }, [CHOP] = { -1, 8, 4, 8, -8, 12 }, [OVER] = { 0, 2, 7, 14, 0, 0 }, [LOW] = { -2, 8, -9, -45, -10, 12 } }
	-- where the model is held, turned round the right shoulder (weapon_melee.lua, DrawWorldModel2)
	function V.ClipPose(wep, owner, pos, ang)
		if not V.ClipWays(wep) then return pos, ang end
		local st = wep.hgWaySt
		local now = CurTime()
		local hit = wep:GetLastAttack()
		if not st then st = { at = now, w = 0, roll = 0, hit = hit, began = -9 } wep.hgWaySt = st end
		if st.frame ~= FrameNumber() then
			st.frame = FrameNumber()
			local dt = math.Clamp(now - st.at, 0, 0.1)
			st.at = now
			if st.hit ~= hit then st.hit, st.began = hit, now end
			local want = 0
			local kind = hg.MeleeCharge and hg.MeleeCharge.Read and hg.MeleeCharge.Read(wep) or 0
			local swing = now < hit + 0.6 and st.began > hit - 3 and wep:GetAttackType() == 1
			-- held back it is only carried over to that side: the clips are drawn back in all sorts of ways
			local ck = kind == 1 and Smooth((now - select(2, hg.MeleeCharge.Read(wep))) / 0.35) or 0
			local def = HELD[wep:GetSwingDir()] or HELD[RIGHT]
			st.held = st.held or { 0, 0, 0, 0, 0, 0 }
			local e = 1 - math.exp(-dt * (kind == 1 and 10 or 14))
			for i = 1, 6 do st.held[i] = st.held[i] + (def[i] * ck - st.held[i]) * e end
			if kind == 1 then want = 0
			elseif swing then want = Smooth((now - st.began) / math.max((hit - st.began) * 0.55, 0.05)) * (1 - Smooth((now - hit - 0.14) / 0.42)) end
			if kind == 1 and owner ~= LocalPlayer() then wep.SwingAng = V.ClipBase(wep) + V.ClipTurn(wep, wep:GetSwingDir()) end
			if want > 0 and swing then
				local turn = V.ClipTurn(wep, wep:GetSwingDir())
				-- (what the body does behind it goes by this as well)
				if owner ~= LocalPlayer() then wep.SwingAng = V.ClipBase(wep) + turn end
				st.roll = st.w < 0.05 and turn or st.roll + (turn - st.roll) * (1 - math.exp(-dt * 11))
			end
			st.w = st.w + (want - st.w) * (1 - math.exp(-dt * 26))
		end
		local eye = owner:EyeAngles()
		local h = st.held
		if h and math.abs(h[1]) + math.abs(h[2]) + math.abs(h[3]) > 0.05 then
			ang = Angle(ang)
			pos = pos + eye:Forward() * h[1] + eye:Right() * h[2] + eye:Up() * h[3]
			-- turned about the hand, not about where the model begins
			local model = wep:GetWM()
			local b = IsValid(model) and model:LookupBone("ValveBiped.Bip01_R_Hand")
			local m = b and model:GetBoneMatrix(b)
			local grip = m and (WorldToLocal(m:GetTranslation(), angle_zero, model:GetPos(), model:GetAngles()))
			local was = grip and LocalToWorld(grip, angle_zero, pos, ang)
			ang:RotateAroundAxis(eye:Right(), h[4])
			ang:RotateAroundAxis(eye:Up(), h[5])
			ang:RotateAroundAxis(eye:Forward(), h[6])
			if was then pos = pos + was - LocalToWorld(grip, angle_zero, pos, ang) end
		end
		local deg = st.roll * st.w
		if math.abs(deg) < 0.3 then return pos, ang end
		local f = eye:Forward()
		local own = hg.InOwnEyes and hg.InOwnEyes(owner)
		-- (in your own eyes it is turned nearer to the middle: it stays in sight)
		local pivot = (owner:EyePos()) + eye:Right() * (own and 4.5 or 6) - eye:Up() * (own and 4 or 7)
		local off = pos - pivot
		local turn = Angle(0, 0, 0)
		turn:RotateAroundAxis(f, deg)
		off:Rotate(turn)
		ang = Angle(ang)
		ang:RotateAroundAxis(f, deg)
		return pivot + off, ang
	end
end

-- winding up, it can still be brought over to another side (SWEP:ThinkAdd)
function V.Choose(wep)
	local charge, ply = wep.hgCharge, wep:GetOwner()
	if not charge or not charge.wound or not IsValid(ply) or not wep.SetSwingDir then return end
	if CLIENT and ply ~= LocalPlayer() then return end
	charge.dir = charge.wheel or V.Asked(ply) or charge.dir or V.ClipWays(wep) and V.ClipFirst(wep) or V.KNIVES[wep:GetClass()] and V.Usual(wep, charge.kind == 2) or OVER
	charge.dir = V.Free(wep, charge.dir)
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
	local whoosh = wep.HeavyWhoosh or V.WHOOSH
	wep.AttackSwing = table.Random(full and whoosh.full or whoosh.short)
	if full and dir == LOW and not (wep.HeavyGeo and wep.HeavyGeo.sword) then
		swing.dmg, swing.launch = swing.dmg * V.UPPERCUT, swing.power or 1
	end
	return name .. "_" .. dir .. (full and "_full" or "")
end

---------------------------------------------------------------------------
-- an uppercut lands: off their feet, up a little and away
---------------------------------------------------------------------------
if SERVER then
	-- only what was hit is knocked up: the head flies back, an arm or a leg is thrown up. The rest of
	-- them is dragged along by it as far as it hangs together, and no further
	local PARTS = { "Head1", "Spine2", "Spine1", "Pelvis", "L_UpperArm", "R_UpperArm", "L_Forearm", "R_Forearm", "L_Hand", "R_Hand", "L_Thigh", "R_Thigh", "L_Calf", "R_Calf", "L_Foot", "R_Foot" }
	local function PartHit(ent, trace)
		if trace and trace.HitGroup == HITGROUP_HEAD then return "ValveBiped.Bip01_Head1" end
		local at = trace and trace.HitPos
		local best, off
		for _, n in ipairs(PARTS) do
			local b = at and ent:LookupBone("ValveBiped.Bip01_" .. n)
			local pos = b and ent:GetBonePosition(b)
			if pos then
				local d = pos:DistToSqr(at)
				if not off or d < off then best, off = "ValveBiped.Bip01_" .. n, d end
			end
		end
		return best or "ValveBiped.Bip01_Spine2"
	end
	local function Throw(rag, push, part)
		local bone = rag:LookupBone(part)
		local num = bone and rag:TranslateBoneToPhysBone(bone) or 0
		local phys = num >= 0 and rag:GetPhysicsObjectNum(num)
		if not IsValid(phys) then return end
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local o = rag:GetPhysicsObjectNum(i)
			if IsValid(o) then o:Wake() end
		end
		phys:SetVelocity(phys:GetVelocity() * 0.4 + push)
		phys:AddAngleVelocity(VectorRand(-90, 90))
	end

	function V.Landed(wep, ent, trace)
		local swing, owner = wep.hgSwing, wep:GetOwner()
		if not swing or not swing.launch or swing.launched or not IsValid(ent) or not IsValid(owner) then return end
		local ply = hg.RagdollOwner(ent) or ent
		local body = ply:IsPlayer() or ent:IsRagdoll() or ent:IsNPC() or ent:IsNextBot()
		if not body then return end
		swing.launched = true
		local part = PartHit(ent, trace)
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
				Throw(rag, push, part)
			else rag:SetVelocity(push) end
		end)
	end
end

---------------------------------------------------------------------------
-- for the weapon files. geo: the thing in the right hand (cl_heavy_swing.lua), wind: seconds to
-- wind it up all the way, hit: seconds from letting go until it lands
---------------------------------------------------------------------------
local TEXT = "\n\nLMB: swing. It goes the way you look: turn left or right for a swing to that side, look down for one from above, up for one from below.\nHold LMB: wind up, the same way. Looking up it is an uppercut that sends them up in the air."

local SWORDTEXT = "\n\nLMB: cut. One cut runs into the next, or goes the way you look: turn left or right, look down or up.\nHold LMB: drawn back for a cut with all of the body in it. The mouse wheel changes from where.\nHold RMB, then LMB: a thrust with the point."
V.CUT = {
	short = { "weapons/tfa_l4d_mw2019/katana/katana_swing_miss1.wav", "weapons/tfa_l4d_mw2019/katana/katana_swing_miss2.wav" },
	full = { "weapons/awoi/melee/sword_swing.wav", "weapons/tfa_l4d_mw2019/katana/katana_swing_miss2.wav" },
}

function hg.HeavyMelee(SWEP, o)
	-- What this weapon file itself is built on. Never self.BaseClass here: for a weapon built on
	-- this one (the tree branch, on the bat) that is this one again, and it calls itself forever:
	-- the game freezes as soon as somebody has it
	local under = SWEP.Base or "weapon_melee"
	local function Under() return baseclass.Get(under) end

	SWEP.HeavyGeo, SWEP.HeavyWhoosh = o.geo, o.whoosh
	SWEP.hgLookSwing = true
	SWEP.MeleeCharge = {
		delay = 0.15, wind = o.wind, min = 0.45, hold = 0, slow = 1.1, hit = o.hit / (SWEP.AnimTime1 * 1.1),
		dmg = o.dmg or 2, pen = o.pen or 1.8, stam = o.stam or 2,
	}
	SWEP.Instructions = string.gsub(string.gsub(SWEP.Instructions or "", "\n*LMB to attack%.", ""), "\n*RMB to block%.", "") .. (o.geo.sword and SWORDTEXT or TEXT) .. "\nRMB: block."

	function SWEP:ThinkAdd() V.Choose(self) end

	local add = SWEP.PrimaryAttackAdd
	function SWEP:PrimaryAttackAdd(ent, trace)
		if add then add(self, ent, trace) end
		if SERVER then V.Landed(self, ent, trace) end
		-- there is blood on it: flicked off when it is over (cl_heavy_swing.lua)
		if SERVER and o.geo.sword and IsValid(ent) and self:IsEntSoft(ent) then self:SetNWFloat("hgWet", CurTime()) end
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
