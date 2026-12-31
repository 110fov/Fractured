--[[ Charged melee attacks: hold LMB to wind up, let go to hit harder.

	A short tap is the weapon's normal swing. Holding winds the weapon up; the longer it is held (up to
	the full wind-up) the more damage, penetration and stamina the swing uses. RMB, R, E, falling over
	and putting the weapon away cancel the wind-up.

	Two kinds of animation:
	  * native - NMRiH view models have their own charge begin / idle / end sequences
	  * held   - every other model: its normal attack sequence is pulled back slowly, held just before
	             the strike and let go from there

	A weapon can pick its own values with SWEP.MeleeCharge = {...} (see the profiles below for the
	fields) or opt out with SWEP.MeleeCharge = false.

	weapon_melee.lua calls: Busy / Begin (attack input), Think, Swing (when a swing starts), AnimCycle
	and Pose (drawing), Clear (holster, deploy, owner change).

	Based on the workshop addon "Z City Charged Attack".
]]

hg = hg or {}
hg.MeleeCharge = hg.MeleeCharge or {}
local CH = hg.MeleeCharge

CH.Enabled = CreateConVar("hg_melee_charge", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Hold LMB with a melee weapon to charge the attack", 0, 1)

-- ── profiles ────────────────────────────────────────────────────────────────────
-- wind: seconds to a full charge            min: share of the wind-up from which it counts as charged
-- delay: seconds held before it winds up    dmg / pen / stam / bleed: multipliers at a full charge
-- native: len (seconds of the strike), hit (share of it at which the weapon lands),
--         upTo (share of the wind-up clip that is used), from (share of the strike it starts at)
-- held:   hold / hit (cycle of the attack sequence it is held at / lands at), slow (sequence length multiplier)
-- slash: also charges the slash mode of knives

local function native(wind, len, hit, suffix)
	return {
		native = true, delay = 0.18, wind = wind, min = 0.45,
		len = len, hit = hit, suffix = suffix or "",
		dmg = 2, pen = 1.8, stam = 2,
	}
end

-- lengths and hit times are the ones authored in the models
local NATIVE = {
	["models/weapons/tfa_nmrih/v_me_bat_metal.mdl"] = native(0.8, 1.6, 0.16),
	["models/weapons/tfa_nmrih/v_me_hatchet.mdl"] = native(0.85, 1.3, 0.18, "_flashlight"),
	["models/weapons/tfa_nmrih/v_me_fubar.mdl"] = native(1.1, 1.8, 0.25),
	["models/weapons/tfa_nmrih/v_me_wrench.mdl"] = native(0.85, 1.5, 0.215),
	["models/weapons/tfa_nmrih/v_me_sledge.mdl"] = native(1.05, 1.8, 0.165),
	["models/weapons/tfa_nmrih/v_me_pipe_lead.mdl"] = native(0.9, 1.35, 0.21),
	["models/weapons/tfa_nmrih/v_me_machete.mdl"] = native(0.8, 1.5, 0.2),
	["models/weapons/tfa_nmrih/v_me_cleaver.mdl"] = native(0.7, 1.4, 0.21),
	["models/weapons/tfa_nmrih/v_tool_extinguisher.mdl"] = native(0.85, 1.35, 0.13),
	["models/weapons/tfa_nmrih/tool_extinguisher/v_tool_extinguisherwile.mdl"] = native(0.85, 1.35, 0.13), -- buckets
}

-- The wrench's own wind-up goes on until the arm is far behind the head, out of sight. It is held
-- raised over the shoulder instead and comes down from there.
NATIVE["models/weapons/tfa_nmrih/v_me_wrench.mdl"].upTo = 0.4
NATIVE["models/weapons/tfa_nmrih/v_me_wrench.mdl"].from = 0.155

-- thrusts (spears, pitchfork, ram) on NMRiH models: the charge sequences are swings, so the thrust is held
local THRUST = {delay = 0.12, wind = 0.75, min = 0.4, hold = 0.2, hit = 0.35, slow = 1.05, dmg = 1.4, pen = 1.4, stam = 2, bleed = 1.8}

local KNIFE = {delay = 0.1, wind = 0.45, min = 0.35, hold = 0.24, hit = 0.38, slow = 1.7, dmg = 1.9, pen = 1.5, stam = 1.5, slash = true, eyes = 0.25}
local FAST_KNIFE = {delay = 0.1, wind = 0.45, min = 0.35, hold = 0.18, hit = 0.32, slow = 1.3, dmg = 1.85, pen = 1.45, stam = 1.4, slash = true}
local SHARD = {delay = 0.1, wind = 0.45, min = 0.35, hold = 0.1, hit = 0.24, slow = 1.3, dmg = 1.8, pen = 1.3, stam = 1.35}

local HELD = {
	["models/weapons/combatknife/tactical_knife_iw7_vm.mdl"] = KNIFE,
	["models/zac/c_kitchenknife.mdl"] = KNIFE,
	["models/weapons/gleb/c_knife_t.mdl"] = FAST_KNIFE,
	["models/weapons/salat/reanim/c_s&wch0014.mdl"] = FAST_KNIFE,
	["models/wm/razor/v.mdl"] = FAST_KNIFE,
}

-- big swings on other models; hold / hit come from the weapon's own attack timing
local function heavy(wind, dmg, stam)
	return {delay = 0.15, wind = wind, min = 0.45, slow = 1.1, dmg = dmg, pen = 1.5, stam = stam or 1.8}
end

local CLASSES = {
	weapon_golfclub = heavy(0.7, 1.9),
	weapon_hg_katana = heavy(0.65, 1.7),
	weapon_hg_zweihander = heavy(1.1, 1.7),
	weapon_hg_dragonslayer = heavy(1.2, 1.35),
	weapon_hg_crowbar_gordon = heavy(0.6, 1.8),
	weapon_hg_cinderblock = heavy(0.9, 1.8),

	weapon_hg_glassshard = SHARD,
	weapon_hg_glassshard_taped = SHARD,

	-- these have their own attack logic, are thrown, or make no sense wound up
	weapon_drill = false,
	weapon_kabar = false,
	weapon_fiberwire = false, weapon_hg_chain = false,
	weapon_hg_faultywiring = false,
	weapon_ballistic_shield = false,
	weapon_hg_shuriken = false,
	weapon_hg_throwingknife = false,
	weapon_thaumaturgic_arm = false,
}

-- The weapon's profile, or nil when it doesn't charge.
function CH.GetProfile(wep)
	local own = wep.MeleeCharge
	if own == false then return end
	if istable(own) then return own end

	local class = CLASSES[wep.hgTwinOf or wep:GetClass()]
	if class == false and hg.Dual and hg.Dual.IsBlades(wep) then class = nil end
	if class ~= nil then return class or nil end

	local model = wep.WorldModelReal
	if not isstring(model) then return end
	model = string.lower(model)

	local prof = NATIVE[model]
	if prof then
		return wep.AnimList and wep.AnimList["attack"] == "Shove" and THRUST or prof
	end

	return HELD[model]
end

-- ── state ───────────────────────────────────────────────────────────────────────
-- wep.hgCharge      {kind, prof, start, wound}: on the server and on the owner's client
-- wep.hgChargeLock  a wind-up was cancelled and LMB is still held: nothing happens until it is let go
-- wep.hgSwing       multipliers of the running charged swing, nil for a normal one
-- The wind-up is networked (ChargeKind, ChargeStart) so everybody else sees it.

local function publish(wep, kind, start)
	if SERVER and wep.SetChargeKind then
		wep:SetChargeKind(kind)
		wep:SetChargeStart(start)
	end
end

function CH.Clear(wep)
	if SERVER and wep.hgCharge and wep.hgCharge.wound then publish(wep, 0, 0) end
	wep.hgCharge = nil
	wep.hgChargeLock = nil
	wep.hgChargeRelease = nil
end

-- Attack input is taken by a wind-up (or by one that was just cancelled).
function CH.Busy(wep)
	return wep.hgCharge ~= nil or wep.hgChargeLock == true
end

-- Called where a swing would start. True: it is a wind-up now, don't swing yet.
function CH.Begin(wep, ply, kind)
	if wep.hgChargeRelease ~= nil or not CH.Enabled:GetBool() then return false end
	-- bots keep the button pressed; scripted attacks don't press it at all: both swing at once
	if not ply:IsPlayer() or ply:IsBot() then return false end
	-- a blade in each hand: every arm winds up with its own button (homigrad/sh_dual_wield.lua)
	local dual = hg.Dual and hg.Dual.IsBlades(wep) or false
	local key = dual and hg.Dual.BladeKey(wep) or IN_ATTACK
	if not hg.KeyDown(ply, key) then return false end
	if IsValid(ply.FakeRagdoll) or not dual and hg.KeyDown(ply, IN_ATTACK2) then return false end

	local prof = CH.GetProfile(wep)
	if not prof or (kind == 2 and not prof.slash) then return false end

	wep.hgCharge = {kind = kind, prof = prof, start = CurTime() + (prof.delay or 0.15), key = key, dual = dual}

	return true
end

local function canHold(wep, ply)
	if not ply:Alive() or IsValid(ply.FakeRagdoll) or ply:GetActiveWeapon() ~= wep then return false end
	if ply.suiciding or not wep:InUse() or wep:GetBlocking() then return false end
	if not wep.hgCharge.dual and hg.KeyDown(ply, IN_ATTACK2) or hg.KeyDown(ply, IN_RELOAD) then return false end

	local org = ply.organism
	if org and (org.otrub or (org.larmamputated and wep.TwoHanded)) then return false end

	return true
end

local function cancel(wep, ply)
	local wound, key = wep.hgCharge.wound, wep.hgCharge.key
	CH.Clear(wep)
	wep.hgChargeLock, wep.hgChargeKey = hg.KeyDown(ply, key) or nil, key
	if wound then wep:PlayAnim("idle", 10, true, nil, false, false) end
end

local function release(wep, charge)
	local prof = charge.prof
	local frac = charge.wound and math.Clamp((CurTime() - charge.start) / prof.wind, 0, 1) or 0

	CH.Clear(wep)
	-- false: a normal swing. The attack code picks it up in CH.Swing.
	wep.hgChargeRelease = frac >= prof.min and {frac = frac, prof = prof} or false
	wep.hgDualBlade = charge.dual and charge.key == IN_ATTACK2 or nil
	wep:PrimaryAttack()
	wep.hgDualBlade = nil
	wep.hgChargeRelease = nil
end

function CH.Think(wep, ply)
	if not wep.hgCharge and not wep.hgChargeLock then return end
	if not ply:IsPlayer() then return CH.Clear(wep) end
	if CLIENT and (ply ~= LocalPlayer() or not (game.SinglePlayer() or IsFirstTimePredicted())) then return end

	local charge = wep.hgCharge
	local down = hg.KeyDown(ply, charge and charge.key or wep.hgChargeKey or IN_ATTACK)
	if not down then wep.hgChargeLock = nil end
	if not charge then return end

	if not canHold(wep, ply) then return cancel(wep, ply) end
	if not down then return release(wep, charge) end

	if not charge.wound and CurTime() >= charge.start then
		charge.wound = true
		publish(wep, charge.kind, charge.start)
	end
	-- (the two-handed ones ask for this themselves)
	local V = hg.HeavySwing
	if V and (V.KNIVES[wep:GetClass()] or V.ClipWays(wep)) then V.Choose(wep) end
end

-- ── the swing ───────────────────────────────────────────────────────────────────

local function ease(frac)
	return math.ease.InOutSine(frac)
end

-- where in the attack sequence a held weapon waits, and where it lands
local function holdCycles(wep, prof, kind)
	if prof.hold then return prof.hold, prof.hit end

	local time = kind == 2 and wep.Attack2Time or wep.AttackTime
	local anim = kind == 2 and wep.AnimTime2 or wep.AnimTime1
	local hit = math.Clamp((time or 0.3) / math.max(anim or 1, 0.1), 0.15, 0.5)
	-- the frame the weapon is on its target, less the half of the blow that comes before it
	local on = hg.MeleeHit and hg.MeleeHit.HitCycle(wep, kind)
	if on then hit = math.Clamp(on - hg.MeleeHit.HalfWindow(wep, kind) / math.max((anim or 1) * (prof.slow or 1.1), 0.1), 0.12, 0.5) end

	return hit * 0.5, hit
end

--[[ Called by the weapon when a swing starts (kind 1 primary, 2 secondary). Nil for a normal swing.
	For a charged one: its timing and animation, and wep.hgSwing holds the multipliers. ]]
function CH.Swing(wep, kind)
	wep.hgSwing = nil

	local rel = wep.hgChargeRelease
	if not rel then return end

	local prof = rel.prof
	-- half of the bonus at the earliest release, all of it at a full charge
	local power = 0.5 + 0.5 * (rel.frac - prof.min) / math.max(1 - prof.min, 0.01)
	local function scale(mul) return 1 + ((mul or 1) - 1) * power end

	wep.hgSwing = {
		dmg = scale(prof.dmg),
		pen = scale(prof.pen),
		stam = scale(prof.stam),
		bleed = prof.bleed and scale(prof.bleed) or nil,
		punch = 1 + power,
		power = power,
	}

	local wait = (kind == 2 and wep.WaitTime2 or wep.WaitTime1) or 0.5

	if prof.native and kind == 1 then
		return {
			anim = prof.len,
			time = prof.len * (prof.hit - (prof.from or 0)),
			from = prof.from,
			wait = wait,
			seq = "Attack_Charge_End" .. prof.suffix,
		}
	end

	local hold, hit = holdCycles(wep, prof, kind)
	local len = ((kind == 2 and wep.AnimTime2 or wep.AnimTime1) or 0.7) * (prof.slow or 1.1)
	local from = ease(rel.frac) * hold
	local time = math.max((hit - from) * len, 0.05)

	return {
		anim = len,
		from = from,
		time = time,
		wait = math.max(wait, (1 - from) * len - time),
	}
end

-- ── drawing ─────────────────────────────────────────────────────────────────────
if SERVER then return end

-- kind (0 = not winding up) and start time, for the owner and for everybody watching
local function read(wep)
	if wep:GetOwner() == LocalPlayer() and not game.SinglePlayer() then
		local charge = wep.hgCharge
		if charge and charge.wound then return charge.kind, charge.start end
		return 0, 0
	end

	if not wep.GetChargeKind then return 0, 0 end
	local kind, start = wep:GetChargeKind(), wep:GetChargeStart()
	-- the swing (or the cancel) has been told already, the networked state is late
	if kind ~= 0 and wep.hgChargeDone == start then return 0, 0 end
	return kind, start
end

CH.Read = read

-- another animation starts on the weapon: the wind-up is over
function CH.AnimStarted(wep, forceSeq, anim)
	-- let go: from where the arm is now, through the blow (cancelled: it only sinks back)
	local arm = wep.hgArm
	if arm and arm.wind and arm.wind > 0.01 then
		arm.from, arm.at, arm.wind = arm.wind, CurTime(), nil
		arm.hit = anim ~= "idle"
	end
	wep.hgChargePosed = nil
	-- the weapon's own charged swing is playing: it has to be brought back to idle
	wep.hgChargeEnd = isstring(forceSeq) and string.StartWith(forceSeq, "Attack_Charge_End") or nil
	if wep.GetChargeStart then wep.hgChargeDone = wep:GetChargeStart() end
end

local function setSequence(model, name)
	local seq = model:LookupSequence(name)
	if not seq or seq < 0 then return false end
	if model:GetSequence() ~= seq then model:SetSequence(seq) end
	return true
end

local function toIdle(wep, model)
	wep.hgChargeEnd = nil
	if wep.AnimList and setSequence(model, wep.AnimList["idle"] or "idle") then
		wep.animtime, wep.animspeed = CurTime() + 10, 10
		wep.cycling, wep.reverseanim = true, false
	end
end

-- The cycle to draw the weapon at while it winds up (its sequence is set here), else nil.
function CH.AnimCycle(wep, model)
	local kind, start = read(wep)

	if kind == 0 then
		-- no swing or cancel animation followed (out of range when it was sent): back to idle
		local posed = wep.hgChargePosed
		if posed and RealTime() - posed > 0.25 then
			wep.hgChargePosed = nil
			toIdle(wep, model)
		elseif wep.hgChargeEnd and not wep.stopanim and CurTime() >= wep.animtime then
			-- the charged swing has played out
			toIdle(wep, model)
		end
		return
	end

	local prof = CH.GetProfile(wep)
	if not prof then return end

	wep.hgChargePosed = RealTime()

	local held = math.max(CurTime() - start, 0)

	if prof.native and kind == 1 then
		if prof.upTo then
			if not setSequence(model, "Attack_Charge_Begin" .. prof.suffix) then return end
			return ease(math.min(held / prof.wind, 1)) * prof.upTo
		end
		if held < prof.wind then
			if setSequence(model, "Attack_Charge_Begin" .. prof.suffix) then return math.min(held / prof.wind, 0.99) end
		elseif setSequence(model, "Attack_Charge_Idle" .. prof.suffix) then
			return ((held - prof.wind) * 0.5) % 1
		end
		return
	end

	local name = wep.AnimList and wep.AnimList[kind == 2 and "attack2" or "attack"]
	if not name or not setSequence(model, name) then return end

	return ease(math.min(held / prof.wind, 1)) * (holdCycles(wep, prof, kind))
end

-- What the arm of a knife does on top of its own animation: {forward, right, up, pitch, yaw,
-- roll} drawn back, and after the blow. The body's part of it is in CH.Body.
local ARM = {
	-- a slash: out to the side and up behind the shoulder, right across and down
	slash = { back = { -4.2, 3.6, 2.4, -9, -15, 17 }, past = { 4.6, -4.4, -2.8, 9, 17, -15 }, twist = 17, lean = 6 },
	-- the pocket knife: the arm is drawn across the body to the left and cuts out to the right
	cross = { back = { 0.5, -6.5, 1.8, 3, 12, -24 }, past = { 1, 1, -1, -3, -10, 14 }, twist = -20, lean = 6, eyes = 1 },
	-- a stab: elbow back, low at the ribs, then the whole arm behind the point
	stab = { back = { -5.6, 1.4, -1.6, -5, -4, 9 }, past = { 6, -1.2, 0.6, 4, 3, -6 }, twist = 14, lean = 11 },
}
local OVER = 0.62 -- seconds until the arm is home again after the blow

local function smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- how far it is drawn back (1) and how far past the blow (1), now
local function Phase(wep)
	local arm = wep.hgArm
	if not arm then return 0, 0 end
	if arm.wind then return arm.wind, 0, arm end
	local t = CurTime() - (arm.at or 0)
	if t > OVER or t < 0 then wep.hgArm = nil return 0, 0 end
	if not arm.hit then return arm.from * (1 - smooth(t / 0.3)), 0, arm end
	return arm.from * (1 - smooth(t / 0.13)), arm.from * smooth((t - 0.04) / 0.15) * (1 - smooth((t - 0.2) / (OVER - 0.2))), arm
end

local function ArmPose(wep, kind, start, pos, ang)
	-- knives move by themselves (cl_melee_swap.lua)
	if wep.hgStance then wep.hgArm = nil return pos, ang end
	local prof = kind ~= 0 and CH.GetProfile(wep)
	if prof and prof.slash then
		local arm = wep.hgArm
		if not arm or not arm.wind then
			arm = { wind = 0, base = arm and select(1, Phase(wep)) or 0 }
			wep.hgArm = arm
		end
		local slash = kind == 2 or wep:GetNetVar("mode")
		arm.def = slash and (wep.ChargeCross and ARM.cross or ARM.slash) or ARM.stab
		-- (its own animation goes far up already: in your own eyes it would be out of sight)
		arm.eyes = arm.def.eyes or prof.eyes or 1
		-- most of it quickly, the last bit slowly
		local x = math.Clamp((CurTime() - start) / prof.wind, 0, 1)
		arm.wind = math.max(arm.base * (1 - smooth(x * 3)), smooth(math.min(x * 1.25, 1)) * 0.88 + 0.12 * smooth(x))
	elseif wep.hgArm and wep.hgArm.wind then
		-- the wind-up is over and no swing was heard of: it sinks back
		local arm = wep.hgArm
		arm.gone = arm.gone or CurTime()
		if CurTime() - arm.gone > 0.2 then arm.from, arm.at, arm.wind, arm.hit = arm.wind, CurTime(), nil, false end
	end
	if prof and wep.hgArm then wep.hgArm.gone = nil end

	local back, past, arm = Phase(wep)
	if not arm or not arm.def then return pos, ang end
	local owner = wep:GetOwner()
	if not IsValid(owner) then return pos, ang end
	local b, p = arm.def.back, arm.def.past
	if hg.InOwnEyes and hg.InOwnEyes(owner) then
		back = back * (arm.eyes or 1)
		-- held lower, in the corner of the eye
		if arm.eyes < 1 then pos = pos - owner:EyeAngles():Up() * (5 * back / arm.eyes) end
	end
	local eye = owner:EyeAngles()
	local f, r, u = eye:Forward(), eye:Right(), eye:Up()
	pos = pos + f * (b[1] * back + p[1] * past) + r * (b[2] * back + p[2] * past) + u * (b[3] * back + p[3] * past)
	ang:RotateAroundAxis(r, -(b[4] * back + p[4] * past))
	ang:RotateAroundAxis(u, b[5] * back + p[5] * past)
	ang:RotateAroundAxis(f, b[6] * back + p[6] * past)
	return pos, ang
end

-- the weight behind it, for hg.BodyDip (cl_item_hands.lua): lean, twist, knees
function CH.Body(wep)
	if not wep.hgArm then return end
	local back, past, arm = Phase(wep)
	if not arm or not arm.def then return end
	local d = arm.def
	return d.lean * (past - 0.55 * back), d.twist * (past * 0.9 - back), 1.4 * back + 1.8 * past
end

-- A slight tremble that grows while the weapon is held back.
function CH.Pose(wep, pos, ang)
	local kind, start = read(wep)
	local target = 0
	pos, ang = ArmPose(wep, kind, start, pos, ang)

	if kind ~= 0 then
		local prof = CH.GetProfile(wep)
		if prof then target = math.Clamp((CurTime() - start) / prof.wind - 0.5, 0, 1) end
	end

	local s = math.Approach(wep.hgChargeShake or 0, target, FrameTime() * 5)
	wep.hgChargeShake = s
	if s < 0.01 then return pos, ang end

	local t = CurTime()
	pos = pos + ang:Forward() * (math.sin(t * 34) * 0.015 * s)
		+ ang:Right() * (math.cos(t * 42) * 0.018 * s)
		+ ang:Up() * (math.sin(t * 30) * 0.015 * s)
	ang:RotateAroundAxis(ang:Right(), math.sin(t * 38) * 0.14 * s)
	ang:RotateAroundAxis(ang:Up(), math.cos(t * 33) * 0.14 * s)
	ang:RotateAroundAxis(ang:Forward(), math.sin(t * 43) * 0.16 * s)

	return pos, ang
end

concommand.Add("hg_melee_charge_info", function()
	local wep = LocalPlayer():GetActiveWeapon()
	if not IsValid(wep) then print("[melee charge] no weapon in hand") return end

	local prof = wep.GetChargeKind and CH.GetProfile(wep)
	print("[melee charge] " .. wep:GetClass() .. ": " .. (not CH.Enabled:GetBool() and "switched off (hg_melee_charge 0)"
		or prof and "can charge" or "does not charge"))
	if not prof then return end

	print(string.format("  %s animation, full after %.2f s, counts from %.2f s, x%.2f damage, x%.2f penetration, x%.2f stamina",
		prof.native and "own charge" or "held attack", prof.delay + prof.wind, prof.delay + prof.wind * prof.min, prof.dmg, prof.pen or 1, prof.stam or 1))

	local model = wep.GetWM and wep:GetWM()
	if prof.native and IsValid(model) then
		for _, part in ipairs({"Begin", "Idle", "End"}) do
			local name = "Attack_Charge_" .. part .. prof.suffix
			print("  " .. name .. ": " .. ((model:LookupSequence(name) or -1) >= 0 and "found" or "MISSING"))
		end
	end

	local swing = wep.hgSwing
	print("  last swing: " .. (swing and string.format("charged, power %.0f%%, x%.2f damage", swing.power * 100, swing.dmg) or "normal"))
end)
