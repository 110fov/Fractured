--[[ Fists while ragdolled, client side (server: sv_fakefists.lua)
	Plays the real fists animations (models/weapons/c_arms.mdl, same as weapon_hands_sh) and puts them on the
	ragdoll's hands, then bends the ragdoll's arms to reach them with its own two-bone IK (no stretching).
	So in fake you see the same fists and punches as when you're standing.
	RMB shoves: both fists pull back and then thrust forward instead of pulling up a block
	(Ctrl while ragdolled turns the mouse buttons into the leg kicks, like melee weapons).
]]

-- Stock gmod_hands are parented to the player's viewmodel with MOVETYPE_FOLLOW,
-- but ZCity weapons strip the viewmodel model, so the engine spams
-- "MOVETYPE_FOLLOW entity (gmod_hands#0l) is parented to entity (viewmodel#628)
-- with no model." every render pass. ZCity never renders the stock hands
-- (fists are c_arms via TPIK).
--
-- Do NOT Remove() them here: gmod_hands is a server entity, and removing it
-- from the client throws "Trying to remove server entity gmod_hands#N on
-- client!". Hiding it client-side is enough and legal.
hook.Add("OnEntityCreated", "ZC_StripModellessHands", function(ent)
	if ent:GetClass() ~= "gmod_hands" then return end
	timer.Simple(0, function()
		if not IsValid(ent) then return end
		local vm = ent:GetParent()
		if IsValid(vm) and vm:GetClass() == "viewmodel" and (not vm:GetModel() or vm:GetModel() == "") then
			ent:SetNoDraw(true)
		end
	end)
end)

local ACT_LOWER, ACT_RAISE, ACT_LEFT, ACT_RIGHT, ACT_UPPER, ACT_PUSH = 0, 1, 2, 3, 4, 5

-- length of the two-handed shove (matches v1's Shove sequence)
local PUSH_TIME = 0.9

-- These are the same punch animations the standing meleecity fists use
-- (weapon_hg_coolhands: attack_quick_1/2, attack_charge_*; legacy
-- weapon_hands_sh / tfa fists: fists_left/right/uppercut). The actual sequence
-- is picked from the fists weapon's world model, so fake and standing fists
-- always play the same clip instead of the old c_arms stand-ins.
local ACTION_TIME = {
	[ACT_RAISE] = 0.5,
	[ACT_LEFT] = 0.55,
	[ACT_RIGHT] = 0.55,
	[ACT_UPPER] = 0.9,
	[ACT_PUSH] = PUSH_TIME,
}

local ACTION_SEQUENCES = {
	[ACT_RAISE] = { "fists_draw", "draw", "fists_idle_01", "Idle", "idle" },
	[ACT_LEFT] = { "attack_quick_2", "fists_left", "Attack_Quick2", "fists_right", "attack_quick_1", "Idle" },
	[ACT_RIGHT] = { "attack_quick_1", "fists_right", "Attack_Quick", "fists_left", "attack_quick_2", "Idle" },
	[ACT_UPPER] = { "fists_right", "attack_charge_end", "Attack_Charge_End", "attack_quick_1", "Idle" }, -- the heavy one: a right
	[ACT_PUSH] = { "Shove", "attack_quick_1", "fists_right", "Idle" },
}

local FIST_CLASSES = { "weapon_hg_coolhands", "weapon_hands_sh" }

local function GetFistsWeapon(ply)
	local active = ply:GetActiveWeapon()
	if IsValid(active) then
		local activeClass = active:GetClass()
		for _, class in ipairs(FIST_CLASSES) do
			if activeClass == class then return active end
		end
	end

	for _, class in ipairs(FIST_CLASSES) do
		local wep = ply:GetWeapon(class)
		if IsValid(wep) then return wep end
	end
end

local function FistsModel(ply, action)
	local wep = GetFistsWeapon(ply)

	-- weapon_hands_sh plays punches from c_arms (added fists animations) and the shove from its original model
	if IsValid(wep) and wep.GetAnimModelFor and ply.PlayerClassName ~= "furry" then
		return wep:GetAnimModelFor(action == ACT_PUSH and "Shove" or "Idle")
	end

	if IsValid(wep) then
		local wm = wep.GetWM and wep:GetWM()
		if IsValid(wm) then
			local model = wm:GetModel()
			if model and model ~= "" then return model end
		end

		local model = wep.WorldModel
		if isstring(model) and model ~= "" and file.Exists(model, "GAME") then
			return model
		end
	end

	if ply.PlayerClassName == "furry" then
		return "models/weapons/salat/anims/furry_fists.mdl"
	end

	local fallback = "models/weapons/tfa_nmrih/v_me_fists.mdl"
	if file.Exists(fallback, "GAME") then return fallback end
	return "models/weapons/c_arms_citizen.mdl"
end

local function PickSequence(wm, action)
	local candidates = ACTION_SEQUENCES[action]
	if not candidates then return nil, nil end

	for _, name in ipairs(candidates) do
		local id = wm:LookupSequence(name)
		if id and id >= 0 then return id, name end
	end
end

local function GetState(ply, create)
	local st = ply.zc_ff
	if not st and create then
		st = {lr = 0, ll = 0, seq = "fists_draw", animtime = 0, animlen = 1}
		ply.zc_ff = st
	end
	return st
end

net.Receive("zc_fakefists", function()
	local ply = net.ReadPlayer()
	local action = net.ReadUInt(3)
	if not IsValid(ply) then return end

	local st = GetState(ply, action ~= ACT_LOWER)
	if not st then return end

	local animTime = ACTION_TIME[action]
	if action == ACT_LOWER then
		st.action = nil
		st.seq = nil
	elseif animTime then
		st.action = action
		st.animlen = animTime
		st.animtime = CurTime() + animTime
		if action == ACT_PUSH then
			-- two-handed shove: the animation drives both hands back and then
			-- thrusts them forward together.
			st.pushUntil = CurTime() + PUSH_TIME
		end
	end

	if ply ~= LocalPlayer() or not ViewPunch then return end

	if action == ACT_LEFT or action == ACT_RIGHT then
		local r = action == ACT_RIGHT
		ViewPunch(Angle(-1, -(r and 2 or -2), r and 8 or -8))
	elseif action == ACT_UPPER then
		timer.Simple(0.06, function()
			if ViewPunch then ViewPunch(Angle(-15, 2, 2)) end
		end)
	elseif action == ACT_PUSH then
		timer.Simple(0.12, function()
			if ViewPunch then ViewPunch(Angle(-4, 0, 0)) end
		end)
	end
end)

local clamp = math.Clamp
local TPIKBonesRH, TPIKBonesLH

--[[ Own two-bone arm IK for the ragdoll.
	Z-City's DoTPIK measures the arm on the (hidden) player entity while you're ragdolled and never moves the
	forearm twist bones (ulna / wrist), which is what made the arms stretch. Here every length is measured
	on the ragdoll itself, the elbow is bent down and out like the standing guard, and the twist bones are
	carried along with the forearm, so nothing can stretch. ]]

local function Bone(ent, side, name)
	local id = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. name)
	return id, id and ent:GetBoneMatrix(id)
end

-- angle whose forward is `fwd`, keeping the roll of the original bone (no twisting of the mesh)
local function AimAngle(fwd, refUp, fallbackUp)
	local upv = refUp - fwd * refUp:Dot(fwd)
	if upv:LengthSqr() < 0.001 then upv = fallbackUp - fwd * fallbackUp:Dot(fwd) end
	return fwd:AngleEx(upv:GetNormalized())
end

local function Slerp(a, b, t)
	if t >= 0.999 then return b end
	if not Quaternion then return LerpAngle(t, a, b) end
	local m1, m2 = Matrix(), Matrix()
	m1:SetAngles(a)
	m2:SetAngles(b)
	local q1, q2 = Quaternion(), Quaternion()
	q1:SetMatrix(m1)
	q2:SetMatrix(m2)
	return q1:SLerp(q2, t):Angle()
end

-- set a bone, blended with what the ragdoll had
local function SetBone(ent, id, mat, pos, ang, w)
	local oldpos, oldang = mat:GetTranslation(), mat:GetAngles()
	mat:SetTranslation(LerpVector(w, oldpos, pos))
	mat:SetAngles(Slerp(oldang, ang, w))
	ent:SetBoneMatrix(id, mat)
end

local helperBones = {"Ulna", "Wrist"}

local function SolveArm(ent, wm, side, eyeang, w, extra, openRight)
	local upId, upM = Bone(ent, side, "UpperArm")
	local foId, foM = Bone(ent, side, "Forearm")
	local haId, haM = Bone(ent, side, "Hand")
	if not upM or not foM or not haM then return end

	local whId = wm:LookupBone("ValveBiped.Bip01_" .. side .. "_Hand")
	local whM = whId and wm:GetBoneMatrix(whId)
	if not whM then return end

	local S = upM:GetTranslation()
	local E0 = foM:GetTranslation()
	local H0 = haM:GetTranslation()

	-- the model's own reference lengths (physics can pull the ragdoll's joints apart a bit, don't copy that)
	local L1 = ent:BoneLength(foId)
	local L2 = ent:BoneLength(haId)
	if not L1 or L1 < 1 then L1 = S:Distance(E0) end
	if not L2 or L2 < 1 then L2 = E0:Distance(H0) end
	if L1 < 1 or L2 < 1 then return end

	-- snapshot the hand + finger pose before we touch anything (for the rigid finger offsets)
	local bones = side == "R" and hg.TPIKBonesRH or hg.TPIKBonesLH or {}
	local old = {}
	for _, bone in ipairs(bones) do
		local id = ent:LookupBone(bone)
		local m = id and ent:GetBoneMatrix(id)
		if m then old[id] = {m:GetTranslation(), m:GetAngles()} end
	end

	-- where the fist wants to be (anim), pulled into reach
	local animHand = whM:GetTranslation() + extra
	local toT = animHand - S
	local d = toT:Length()
	if d < 0.01 then return end
	local dir = toT / d
	d = math.Clamp(d, math.abs(L1 - L2) + 0.5, (L1 + L2) * 0.97)
	local H = S + dir * d
	local handShift = H - animHand

	-- elbow: down and out, like a boxing guard
	local sideSign = side == "R" and 1 or -1
	local pole = -eyeang:Up() * 1 + eyeang:Right() * 0.55 * sideSign - eyeang:Forward() * 0.25
	pole = pole - dir * pole:Dot(dir)
	if pole:LengthSqr() < 0.001 then pole = -eyeang:Up() end
	pole:Normalize()

	local a = (L1 * L1 - L2 * L2 + d * d) / (2 * d)
	local h = math.sqrt(math.max(L1 * L1 - a * a, 0))
	local E = S + dir * a + pole * h

	-- remember helper bones relative to the old forearm before we move it
	local helpers = {}
	for _, name in ipairs(helperBones) do
		local hid, hm = Bone(ent, side, name)
		if hm then
			local lp, la = WorldToLocal(hm:GetTranslation(), hm:GetAngles(), E0, foM:GetAngles())
			helpers[#helpers + 1] = {hid, hm, lp, la}
		end
	end

	-- Roll the arm bones from the ragdoll's own orientation instead of the
	-- fists model: the fists model sits at the eye, so its roll projected
	-- onto the ragdoll arm flipped mid-punch and made the upper arms look
	-- broken. The ragdoll bone's up is already the roll the mesh wants; just
	-- project it onto the new direction. The forearm inherits the upper arm's
	-- roll so the elbow stays a clean hinge.
	local upFwd = (E - S):GetNormalized()
	local foFwd = (H - E):GetNormalized()

	local upRef = upM:GetAngles():Up()
	if math.abs(upRef:Dot(upFwd)) > 0.98 then upRef = -pole end
	local upAng = AimAngle(upFwd, upRef, -pole)

	local foRef = upAng:Up()
	if math.abs(foRef:Dot(foFwd)) > 0.98 then foRef = upAng:Right() end
	local foAng = AimAngle(foFwd, foRef, -pole)

	SetBone(ent, upId, upM, S, upAng, w)
	SetBone(ent, foId, foM, E, foAng, w)

	for _, hb in ipairs(helpers) do
		local p, a2 = LocalToWorld(hb[3], hb[4], E, foAng)
		SetBone(ent, hb[1], hb[2], p, a2, w)
	end

	-- hand: sits exactly at the end of our forearm, bent at the wrist the same way the fists anim bends it
	local wfoId = wm:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
	local wfoM = wfoId and wm:GetBoneMatrix(wfoId)
	local handAng
	if wfoM then
		local _, rel = WorldToLocal(vector_origin, whM:GetAngles(), vector_origin, wfoM:GetAngles())
		_, handAng = LocalToWorld(vector_origin, rel, vector_origin, foAng)
	else
		handAng = whM:GetAngles()
	end

	local placed = {[haId] = {H, handAng}}
	SetBone(ent, haId, haM, H, handAng, w)

	-- fingers: our own joint offsets (no c_arms finger lengths), the fist curl from the anim
	for _, bone in ipairs(bones) do
		if openRight and side == "R" and string.find(bone, "Finger", 1, true) then continue end
		local pbi = ent:LookupBone(bone)
		if not pbi or pbi == haId or not old[pbi] then continue end

		local parent = ent:GetBoneParent(pbi)
		local pnew, pold = placed[parent], old[parent]
		local wbi = wm:LookupBone(bone)
		local wpar = wm:LookupBone(ent:GetBoneName(parent) or "")
		if not pnew or not pold or not wbi or not wpar then continue end

		local wm1, wm2 = wm:GetBoneMatrix(wbi), wm:GetBoneMatrix(wpar)
		local pmat = ent:GetBoneMatrix(pbi)
		if not wm1 or not wm2 or not pmat then continue end

		local offset = WorldToLocal(old[pbi][1], angle_zero, pold[1], pold[2])
		local _, rel = WorldToLocal(vector_origin, wm1:GetAngles(), vector_origin, wm2:GetAngles())
		local pos, ang = LocalToWorld(offset, rel, pnew[1], pnew[2])

		placed[pbi] = {pos, ang}
		SetBone(ent, pbi, pmat, pos, ang, w)
	end
end

local function ApplyFakeFists(ent, ply, st)
	local up = ply:GetNWBool("zc_fakefists", false)

	-- blend the guard in / out
	st.w = math.Approach(st.w or 0, up and 1 or 0, FrameTime() * 5)
	local w = math.ease.InOutSine(st.w)

	if not up and st.w <= 0 then
		if IsValid(st.mdl) then st.mdl:Remove() end
		ply.zc_ff = nil
		return
	end

	-- Use the exact world model and punch sequences the player's standing fists
	-- are using. weapon_hg_coolhands (meleecity fists) uses attack_quick_1/2;
	-- the older v1/tfa fists use fists_left/right/uppercut. Pick whichever the
	-- loaded model actually has.
	local mdlpath = FistsModel(ply, (st.pushUntil or 0) > CurTime() and ACT_PUSH or st.action)
	if IsValid(st.mdl) and st.mdl:GetModel() ~= mdlpath then st.mdl:Remove() end

	if not IsValid(st.mdl) then
		st.mdl = ClientsideModel(mdlpath, RENDERGROUP_OPAQUE)
		if not IsValid(st.mdl) then return end
		st.mdl:SetNoDraw(true)
		local mdl = st.mdl
		ply:CallOnRemove("zc_fakefists_mdl", function() if IsValid(mdl) then mdl:Remove() end end)
	end

	local wm = st.mdl
	local seq, seqName = PickSequence(wm, st.action or ACT_RAISE)
	if seq and seq >= 0 then
		if wm:GetSequence() ~= seq then wm:SetSequence(seq) end
		st.seq = seqName
	end
	wm:SetCycle(1 - clamp((st.animtime - CurTime()) / math.max(st.animlen, 0.01), 0, 1))

	local eye = hg.eye(ply)
	if not eye then return end

	-- keep the guard level and steady: no roll, no extreme pitch, and smooth out the ragdoll head wobble
	local want = ply:EyeAngles()
	want = Angle(math.Clamp(math.NormalizeAngle(want.p), -40, 40), want.y, 0)

	if not st.apos or st.apos:DistToSqr(eye) > 40 * 40 then
		st.apos, st.aang = eye, want
	else
		st.apos = LerpVector(math.min(FrameTime() * 18, 1), st.apos, eye)
		st.aang = LerpAngle(math.min(FrameTime() * 14, 1), st.aang, want)
	end
	local ang = Angle(st.aang.p, st.aang.y, 0)

	-- same placement as weapon_hands_sh (HoldPos -12 forward from the eyes)
	wm:SetRenderOrigin(st.apos - ang:Forward() * 12)
	wm:SetRenderAngles(ang)
	wm:SetupBones()

	if st.pushUntil and st.pushUntil <= CurTime() then st.pushUntil = nil end

	-- Let the fists sequence (Shove for the v1 model) drive both hands. Do not
	-- add independent hand offsets here: those separated the hand from the
	-- forearm in the custom slap experiment.
	if hg.CanUseRightHand(ply) then
		SolveArm(ent, wm, "R", ang, w, ang:Right() * 2, false)
	end
	if hg.CanUseLeftHand(ply) then
		SolveArm(ent, wm, "L", ang, w, ang:Right() * 2, false)
	end
end

-- one shared wrapper around Z-City's TPIK pass, anything can hook "ZC_PostTPIK" to pose the body after it
hg.ZC_SolveArm = SolveArm

-- Run the post-TPIK hooks at most once for a draw. Some other systems replace
-- or wrap MainTPIKFunction, and before this guard a replaced wrapper silently
-- stopped fake fists and wound grabbing from ever running.
function hg.RunPostTPIK(ent, ply, wpn)
	local now = CurTime()
	if ent.zc_lastposttpik == now then return end
	ent.zc_lastposttpik = now
	hook.Run("ZC_PostTPIK", ent, ply, wpn)
end

function hg.ZC_WrapTPIK()
	if not hg.MainTPIKFunction or hg.MainTPIKFunction == hg.ZC_TPIKDispatch then return end
	local orig = hg.MainTPIKFunction
	hg.ZC_TPIKDispatch = function(ent, ply, wpn)
		orig(ent, ply, wpn)
		hg.RunPostTPIK(ent, ply, wpn)
	end
	hg.MainTPIKFunction = hg.ZC_TPIKDispatch
end
hg.ZC_WrapTPIK()
hook.Add("InitPostEntity", "zc_tpik_wrap", hg.ZC_WrapTPIK)
timer.Simple(1, hg.ZC_WrapTPIK)

-- Full-fist clench used during the head-amputation seizure. The server also
-- sets the bones, but the fake-fist IK can overwrite the finger bones every
-- frame; this client pass runs after it and makes the faked player's hands
-- actually close.
local HEADAMP_FINGERS = {
	{ "Finger0", 0.5, true }, { "Finger01", 0.6, true }, { "Finger02", 0.5, true },
	{ "Finger1", 1.0 }, { "Finger11", 1.1 }, { "Finger12", 0.55 },
	{ "Finger2", 1.0 }, { "Finger21", 1.1 }, { "Finger22", 0.55 },
	{ "Finger3", 0.95 }, { "Finger31", 1.05 }, { "Finger32", 0.55 },
	{ "Finger4", 0.9 }, { "Finger41", 1.0 }, { "Finger42", 0.5 },
}
local HEADAMP_CURL = Angle(0, -72, 0)
local HEADAMP_THUMB = { R = Angle(0, 0, 80), L = Angle(0, 0, -80) }

local function HeadAmpClench(ent, on)
	if not IsValid(ent) then return end
	for _, side in ipairs({ "L", "R" }) do
		for _, f in ipairs(HEADAMP_FINGERS) do
			local id = ent:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. f[1])
			if id then
				local curl = f[3] and HEADAMP_THUMB[side] or HEADAMP_CURL
				ent:ManipulateBoneAngles(id, on and (curl * f[2]) or Angle(0, 0, 0))
			end
		end
	end
end

hook.Add("ZC_PostTPIK", "zc_fakefists", function(ent, ply)
	if not IsValid(ent) or not IsValid(ply) or ent == ply or not ply:IsPlayer() then return end
	if ply:GetNWFloat("InGetup", 0) > CurTime() then return end
	if ply:GetNWFloat("WWE_AnimUntil", 0) > CurTime() then return end
	if ply:GetNWFloat("HG_FallAnimUntil", 0) > CurTime() then return end

	local untilT = ply:GetNWFloat("ZC_HeadAmpUntil", 0) or 0
	local clench = CurTime() < untilT
	if clench then
		HeadAmpClench(ent, true)
	elseif ent.ZC_HeadAmpFist then
		HeadAmpClench(ent, false)
	end
	ent.ZC_HeadAmpFist = clench or nil

	local st = ply.zc_ff
	if not st then
		if not ply:GetNWBool("zc_fakefists", false) then return end
		st = GetState(ply, true)
	end
	if hg.ShouldTPIK and not hg.ShouldTPIK(ply) then return end

	-- Ctrl while ragdolled extends / poses the legs. The fists target sits at
	-- the eye, so dragging the arms there stretches them straight up; leave
	-- the ragdoll arms to physics while the leg control is held.
	if IsValid(ply.FakeRagdoll) and ply:KeyDown(IN_DUCK) then return end

	ApplyFakeFists(ent, ply, st)
	if clench then HeadAmpClench(ent, true) end
end)

