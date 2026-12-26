--[[ Fists while ragdolled, client side (server: sv_fakefists.lua)
	The same guard, punches, hooks, block and push as standing (homigrad/cl_fist_pose.lua),
	put on the ragdoll's own arms. In a stumble they sway with the body and one of them
	leaves the guard for a moment when the balance needs it.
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

local clamp, sin = math.Clamp, math.sin

local function Knuckles(ent, wep)
	local inv = wep:GetOwner():GetNetVar("Inventory", {})
	if not (inv["Weapons"] and inv["Weapons"]["hg_brassknuckles"]) or not wep.KnuckleModel then return end
	if not IsValid(wep.model) then
		wep.model = ClientsideModel(wep.KnuckleModel)
		if not IsValid(wep.model) then return end
		wep.model:SetNoDraw(true)
	end
	local b = ent:LookupBone("ValveBiped.Bip01_R_Hand")
	local m = b and ent:GetBoneMatrix(b)
	if not m then return end
	local pos, ang = LocalToWorld(wep.offsetVec, wep.offsetAng, m:GetTranslation(), m:GetAngles())
	wep.model:SetPos(pos)
	wep.model:SetAngles(ang)
	wep.model:SetupBones()
	wep.model:DrawModel()
	wep.model:SetModelScale(0.9)
end

local function Fists(ent, ply)
	local F = hg.FistPose
	local wep = F and hg.FistsOf(ply)
	local st = ply.hgFF
	local up = wep and wep:GetFists()
	if not up and not st then return end
	if not wep then ply.hgFF = nil return end
	if not st then
		st = { w = 0 }
		ply.hgFF = st
	end

	local now, frame = CurTime(), FrameNumber()
	if st.wFrame ~= frame then
		st.wFrame = frame
		-- claws have no poses of their own here: every swipe is a punch with an open hand
		if wep:HasClaws() and wep.animserial ~= st.serial then
			st.serial = wep.animserial
			if string.find(string.lower(wep.animseq or ""), "attack", 1, true) then
				wep.jabRight = not wep.jabRight
				wep.jabAt, wep.jabKind = now, wep.jabRight and 2 or 1
			end
		end
		st.w = math.Approach(st.w, up and 1 or 0, FrameTime() * (up and 4.5 or 3.2))
		local SA = hg.StumbleArm
		local wild = SA and SA.Strength(ply) or 0
		st.wild = wild
		-- the hand that is not punching goes out for balance now and then
		local busy = wep.jabAt and now - wep.jabAt < 0.5 or wep.upAt and now - wep.upAt < 0.7 or wep:GetBlocking()
		local much = busy and 0 or clamp((wild - 0.5) * 1.6, 0, 0.75)
		local swing = sin(now * 2.7 + ply:EntIndex() * 1.7) * 1.6
		local k = math.min(FrameTime() * 9, 1)
		st.awayL = Lerp(k, st.awayL or 0, much * clamp(swing, 0, 1))
		st.awayR = Lerp(k, st.awayR or 0, much * clamp(-swing, 0, 1))
	end
	if st.w <= 0 then ply.hgFF = nil return end
	local w = math.ease.InOutSine(st.w)

	local eye = hg.eye(ply)
	if not eye then return end
	local own = F.OwnEyes(wep)
	-- level and steady: no roll, nothing extreme, and not every knock of the head
	local want = ply:EyeAngles()
	want = Angle(clamp(math.NormalizeAngle(want.p), -45, 45), want.y, 0)
	if not st.apos or st.apos:DistToSqr(eye) > 1600 then
		st.apos, st.aang = eye, want
	elseif st.posFrame ~= frame then
		local k = math.min(FrameTime() * (own and 30 or 16), 1)
		st.apos, st.aang = LerpVector(k, st.apos, eye), LerpAngle(k, st.aang, want)
	end
	st.posFrame = frame
	local ang, at = Angle(st.aang.p, st.aang.y, 0), st.apos
	local SA = hg.StumbleArm
	if SA and st.wild > 0 then
		ang = SA.Turn(ply, ang, 0.8)
		at = at + SA.Shift(ply, ang) * 0.7
	end

	-- (a mirror sees other hands than you do, in the same frame: F.State in cl_fist_pose.lua)
	local hands = st
	if hg.OtherEye and wep:IsLocal() then
		st.other = st.other or { ready = 1 }
		hands = st.other
	end
	F.Step(wep, ply, hands, own, ent)
	if not own then F.TwistOn(ent, hands, at, ang, w) end
	if wep:HasClaws() then hands.open = math.max(hands.open, 0.45) end
	at = at + ang:Right() * hands.sx + ang:Up() * hands.sz
	if hg.CanUseRightHand(ply) then F.PutOn(ent, hands, "R", at, ang, w * (1 - st.awayR)) end
	if hg.CanUseLeftHand(ply) then F.PutOn(ent, hands, "L", at, ang, w * (1 - st.awayL)) end
	Knuckles(ent, wep)
end

-- one shared wrapper around Z-City's TPIK pass, anything can hook "ZC_PostTPIK" to pose the body after it
-- Run the post-TPIK hooks at most once for a draw. Some other systems replace
-- or wrap MainTPIKFunction, and before this guard a replaced wrapper silently
-- stopped fake fists and wound grabbing from ever running.
function hg.RunPostTPIK(ent, ply, wpn)
	local now = CurTime()
	if ent.zc_lastposttpik == now and ent.zc_lastpostother == hg.OtherEye then return end
	ent.zc_lastposttpik, ent.zc_lastpostother = now, hg.OtherEye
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

	if hg.ShouldTPIK and not hg.ShouldTPIK(ply) then return end

	Fists(ent, ply)
	if clench then HeadAmpClench(ent, true) end
end)
