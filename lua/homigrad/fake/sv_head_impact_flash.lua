-- Fractured: head-impact flash while ragdolled (ported from MeleeCity's
-- sv_ragdoll_fall_sounds "RagdollHeadFlashImpact", which Fractured's trimmed
-- fall-sound file no longer has).
--
-- A faked player whose head hits a wall, the floor or a prop hard gets the
-- same thing as a hard hit to the head: the yellowish headtrauma_flash, the
-- headhit.mp3 ring, and the dazed rapid blinking (cl_utility.lua receiver
-- sets hg.dazedUntil, cl_eyes.lua blinks).
--
-- "Hard" is the speed INTO the surface (along the hit normal), so dragging or
-- sliding the head along the ground does not count. Shares the melee flash
-- cooldown (HeadDisorientFlashCooldown, sv_bone.lua) so one blow never
-- flashes twice.
--
-- cvars: hg_headimpact_flash 0/1, hg_headimpact_speed (u/s, default 260)
-- test:  headimpact_test [0-1]  (admin / singleplayer)

local hg_headimpact_flash = CreateConVar("hg_headimpact_flash", "1", FCVAR_ARCHIVE, "Flash + daze when a ragdolled player's head hits something hard", 0, 1)
local hg_headimpact_speed = CreateConVar("hg_headimpact_speed", "260", FCVAR_ARCHIVE, "Impact speed into a surface (u/s) needed for the head-impact flash", 80, 2000)

local HEAD = "ValveBiped.Bip01_Head1"

local function Send(ply, rag, hitPos, k, speed)
	-- place the flash on the side the blow came from, near the middle of the
	-- view (same layout as the melee flash in sv_bone.lua)
	local head = rag:LookupBone(HEAD)
	local eye = head and rag:GetBonePosition(head) or ply:EyePos()
	local ang = ply:EyeAngles()
	local dir = isvector(hitPos) and (hitPos - eye) or ang:Forward()
	if dir:LengthSqr() < 0.01 then dir = ang:Forward() end
	dir:Normalize()
	local worldPos = eye + ang:Right() * (ang:Right():Dot(dir) * 160) + ang:Forward() * 16

	net.Start("headtrauma_flash")
		net.WriteVector(worldPos)
		net.WriteFloat(Lerp(k, 0.35, 0.9))
		net.WriteInt(math.Round(Lerp(k, 1600, 2800)), 20)
	net.Send(ply)
	ply:PlayCustomTinnitus("headhit.mp3")
	if hg.ImpactFrames then
		local hard = (hg.InBeatdown() or not speed) and 0.55 + 0.45 * k or hg.HardHeadHit(speed)
		if hard then hg.ImpactFrames(ply, hard, dir) end
	end
	ply.HeadDisorientFlashCooldown = CurTime() + 0.8
end
hg.HeadImpactFlash = Send

-- getting up: the animation itself drags the head along the floor and knocks it down there
local function GettingUp(ply)
	return hg.InGetup and hg.InGetup(ply) or ply:GetNWFloat("InGetup", 0) > CurTime()
end

hook.Add("Ragdoll Collide", "FRAC_HeadImpactFlash", function(rag, data)
	if not hg_headimpact_flash:GetBool() then return end
	if not IsValid(rag) or not rag:IsRagdoll() or data.HitEntity == rag then return end
	local ply = hg.RagdollOwner and hg.RagdollOwner(rag)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	local org = ply.organism
	if org and (org.otrub or org.alive == false) then return end
	if (ply.HeadDisorientFlashCooldown or 0) > CurTime() then return end
	if GettingUp(ply) then return end

	local phys = data.PhysObject
	if not IsValid(phys) then return end
	-- PhysObj has no GetID: compare against the head's physics object
	-- (cached per ragdoll; the bone layout never changes for one body).
	local headIdx = rag.hgHeadPhysIdx
	if headIdx == nil then
		local hb = rag:LookupBone(HEAD)
		headIdx = hb and rag:TranslateBoneToPhysBone(hb) or -1
		rag.hgHeadPhysIdx = headIdx
	end
	if headIdx < 0 or rag:GetPhysicsObjectNum(headIdx) ~= phys then return end

	-- speed into the surface, not along it
	local rel = (data.OurOldVelocity or vector_origin) - (data.TheirOldVelocity or vector_origin)
	local n = data.HitNormal
	local speed = (isvector(n) and not n:IsZero()) and math.abs(rel:Dot(n)) or rel:Length()
	local need = hg_headimpact_speed:GetFloat()
	if speed < need then
		-- not enough to ring, enough to see it
		if speed > need * 0.55 and hg.ImpactFrames and hg.InBeatdown() and (ply.hgFramesSoft or 0) < CurTime() then
			ply.hgFramesSoft = CurTime() + 0.6
			hg.ImpactFrames(ply, 0.2 + 0.35 * (speed / need - 0.55) / 0.45, data.HitPos - phys:GetPos())
		end
		return
	end

	local k = math.Clamp((speed - need) / (need * 1.5), 0, 1)
	Send(ply, rag, data.HitPos, k, speed)
end)

concommand.Add("headimpact_test", function(ply, _, args)
	if not IsValid(ply) or not ply:Alive() then return end
	if not game.SinglePlayer() and not ply:IsAdmin() then return end
	local body = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	local k = math.Clamp(tonumber(args[1]) or 0.6, 0, 1)
	Send(ply, body, ply:EyePos() + ply:EyeAngles():Right() * 20, k)
end)
