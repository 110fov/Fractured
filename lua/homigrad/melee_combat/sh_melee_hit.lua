--[[ What a melee weapon does on screen when it lands.

	Every attack clip has one frame where the weapon is in front of the player, on what it hits. The
	blow itself lands AttackTime seconds in, and for a lot of weapons that was a different frame: the
	mace, the katana and the bats were still wound up behind the shoulder, so the hit stop froze an
	empty screen. HitCycle knows that frame, Warp plays the clip so that it is reached when the blow lands.

	After the blow:
	  * swings bite for a moment, then follow through (SWEP:HitStop)
	  * thrusts, and anything that struck something hard, are pulled back the way they came
	  * a charged swing with a clip of its own always stays in that clip

	Used by weapon_melee.lua, sh_melee_charge.lua and cl_melee_combat.lua.
]]

hg = hg or {}
hg.MeleeHit = hg.MeleeHit or {}
local MH = hg.MeleeHit

-- share of the clip at which the weapon is on its target
local CLIP = {
	attack_quick = 0.3,
	slash3 = 0.248,
	slash2 = 0.27,
	swing_l = 0.35,
	swing_e_w = 0.2,
	stab = 0.3,
	stab_miss = 0.29,
	attack_stab = 0.35,
	midslash1 = 0.24,
	vm_knifeonly_stab = 0.38,
	shove = 0.4,
}
-- the same names on models that are timed differently
local MODEL = {
	["models/weapons/gleb/c_knife_t.mdl"] = {midslash1 = 0.36},
}
local CLASS = {
	weapon_hg_sledgehammer = {attack_quick = 0.34, shove = 0.4},
	weapon_hg_pickaxe = {attack_quick = 0.34, shove = 0.4},
	weapon_kabar = {stab = 0.42, midslash1 = 0.34},
	weapon_bayonet = {midslash1 = 0.34},
	weapon_tridagger = {midslash1 = 0.34},
	-- one-handed shoves are over sooner than the two-handed ones
	weapon_hammer = {shove = 0.32},
	weapon_leadpipe = {shove = 0.32},
	weapon_pan = {shove = 0.32},
	weapon_mpl50 = {shove = 0.32},
	weapon_hg_tonfa = {shove = 0.33},
	weapon_hg_cleaver = {shove = 0.31},
	weapon_hg_sickle = {shove = 0.31},
	weapon_hg_rollingpin = {shove = 0.32},
	weapon_hg_hookedwrench = {shove = 0.32},
	weapon_hg_taiga = {shove = 0.31},
	weapon_hg_kukri = {shove = 0.31},
}

local function clipName(wep, kind)
	local name = wep.AnimList and wep.AnimList[kind == 2 and "attack2" or "attack"]
	if istable(name) then name = name[1] end
	return isstring(name) and string.lower(name) or nil
end

-- A stab goes in and comes out again; a swing carries on.
function MH.IsThrust(wep, kind)
	local name = clipName(wep, kind)
	return name ~= nil and (string.find(name, "stab", 1, true) ~= nil or string.find(name, "shove", 1, true) ~= nil)
end

function MH.HitCycle(wep, kind)
	local name = clipName(wep, kind)
	if not name then return end
	local own = CLASS[wep:GetClass()]
	if own and own[name] then return own[name] end
	local model = isstring(wep.WorldModelReal) and MODEL[string.lower(wep.WorldModelReal)]
	return model and model[name] or CLIP[name]
end

-- seconds from the first moment a blow can land to the middle of it
function MH.HalfWindow(wep, kind)
	if MH.IsThrust(wep, kind) then return 0 end
	return (tonumber(kind == 2 and wep.Attack2TimeLength or wep.AttackTimeLength) or 0) * 0.5
end

if SERVER then return end

local cvNoStop = nil
local function noStop()
	cvNoStop = cvNoStop or GetConVar("hg_nomeleestop")
	return cvNoStop and cvNoStop:GetBool()
end

--[[ A clip starts on the weapon (SWEP:PlayAnim). Whatever the last blow was still doing is over: a
	quick second stab used to be cut off by the first one being pulled out. ]]
function MH.Started(wep, anim, length, plain)
	wep.hgHitBack = nil
	wep.hgStruck = nil
	wep.stopanim = nil
	wep.hgWarpFrom, wep.hgWarpTo = nil, nil
	wep.hgSnapAt, wep.hgLand, wep.hgLanded = nil, nil, nil
	if not plain then return end

	local kind = anim == "attack" and 1 or anim == "attack2" and 2 or nil
	local to = kind and MH.HitCycle(wep, kind)
	if not to then return end

	-- the clip may be slowed down by a tired owner: the weapon's own numbers give the share
	local own = tonumber(kind == 2 and wep.AnimTime2 or wep.AnimTime1) or length
	local hit = tonumber(kind == 2 and wep.Attack2Time or wep.AttackTime) or own * to
	local from = (hit + MH.HalfWindow(wep, kind)) / math.max(own, 0.05)
	if from < 0.02 or from > 0.95 then return end
	wep.hgWarpFrom, wep.hgWarpTo = from, to
end

-- 0..1 through the time of the attack -> 0..1 through its clip
--[[ A swing can land from the first moment of its window, when the weapon is not in front of the
	player yet (the mace was still behind the shoulder: the hit stop held an empty picture). Then the
	rest of the way goes by in a blink (SNAP), so that what is held is the weapon on its target, and
	the clip carries on from there. The blow is predicted ahead of the picture, so it only leaves a
	note (hgLand) and the next picture drawn does the rest, on its own clock. ]]
local SNAP = 0.04
function MH.Warp(wep, timing)
	local from = wep.hgWarpFrom
	if not from then wep.hgLand = nil return timing end
	local to = wep.hgWarpTo
	if wep.hgLand then
		wep.hgLand = nil
		if timing > 0.02 and timing < from then
			wep.hgSnapFrom, wep.hgSnapAt = timing / from * to, RealTime()
			wep.hgWarpFrom, from = timing, timing
			wep.hgLanded = true
		end
	end
	local cycle = timing <= from and timing / from * to or to + (timing - from) / (1 - from) * (1 - to)
	-- it has touched: never back to before that
	if wep.hgLanded then cycle = math.max(cycle, to) end
	local at = wep.hgSnapAt
	if at then
		local f = (RealTime() - at) / SNAP
		if f < 1 then return Lerp(f, wep.hgSnapFrom, cycle) end
		wep.hgSnapAt = nil
	end
	return cycle
end
local function shudder(wep, pow, hold)
	wep.hgStopAt, wep.hgStopPow = CurTime(), pow
	return hold
end

-- Back the way it came. False when the clip can't be run backwards.
function MH.Back(wep, hold, pow)
	if wep.cycling or not (wep.animtime and wep.animspeed) then return false end
	local model = wep:GetWM()
	if not IsValid(model) then return false end
	-- the first frame of a charged clip is the wound-up pose, not the way back to idle
	if wep.hgChargeEnd then return false end
	-- thrown back from where it touches, even if the blow came a little before that
	local from = math.max(model:GetCycle(), wep.hgWarpFrom and wep.hgWarpTo or 0)
	if from <= 0.01 then return false end
	shudder(wep, pow, hold)
	wep.stopanim = nil
	wep.hgHitBack = {at = CurTime() + hold, from = from, len = math.Clamp(from * wep.animspeed * 1.5, 0.24, 0.5)}
	return true
end

-- The cycle to draw while the weapon is held at, or pulled back from, what it struck.
function MH.BackCycle(wep)
	local back = wep.hgHitBack
	if not back then return end
	local f = math.Clamp((CurTime() - back.at) / back.len, 0, 1)
	return back.from * (1 - math.ease.InOutSine(f))
end

--[[ A blow landed (own client, once per attack). soft: flesh ]]
function MH.Struck(wep, soft, kind)
	if wep.hgStruck or noStop() then return end
	wep.hgStruck, wep.hgStruckHard = true, not soft
	-- posed, not played from a clip: it does this itself (the mace)
	if wep.OnStruck and wep:OnStruck(soft, kind) then return end

	local heavy = math.Clamp(wep.weight or 1, 0.3, 2)
	if soft then
		if MH.IsThrust(wep, kind) and MH.Back(wep, 0.06 + 0.03 * heavy, math.Clamp(0.35 + heavy * 0.35, 0.4, 1.2)) then
			util.ScreenShake(wep:GetPos(), 1.5 + heavy, 25, 0.16, 60)
			return
		end
		wep:HitStop()
		wep.hgLand = true
		if wep.stopanim then wep.stopanim = wep.stopanim + SNAP end
		return
	end

	local pow = math.Clamp(0.6 + heavy * 0.35, 0.7, 1.6)
	util.ScreenShake(wep:GetPos(), 2 + pow * 4, 22, 0.28, 60)
	if MH.Back(wep, 0.12, pow) then return end
	wep.hgLand = true
	wep.stopanim = 0.15
	shudder(wep, pow + 0.3)
end

-- Parried, or two weapons met: thrown back harder than a wall does.
function MH.Thrown(wep)
	if not noStop() and wep.OnThrown and wep:OnThrown() then return end
	if noStop() then
		shudder(wep, 1.4)
		return
	end
	if MH.Back(wep, 0.07, 1.4) then return end
	wep.stopanim = 0.12
	shudder(wep, 1.8)
end