-- Fractured: a fatal shot to the head leaves the bullet hole pouring.
--
-- sv_input notes every head shot that got through to the skull or brain. When
-- the victim dies from it, the corpse gets one arterial wound of the kind
-- "headpour" at the bullet hole. It travels in the normal arterialwounds
-- netvar, so nothing extra is networked; cl_headpour.lua draws it (it runs
-- out, it never sprays) and lets it dry up.
--
-- Once per life: the note belongs to the organism and "Org Clear" (death and
-- respawn) drops it, and a body can only be given the wound once.
--
-- Test: headpour_test (admin / singleplayer) - look at a body

hg.organism = hg.organism or {}

local KIND = "headpour"
local HEAD = "ValveBiped.Bip01_Head1"
local QUICK_WINDOW = 1  -- dead this soon after the shot: the shot did it
local BRAIN_WINDOW = 20 -- a shot through the brain may take a while to kill
local SEVERITY = 4      -- blood loss of the corpse (a carotid is 14)

-- org: the victim's organism, ent: the body that was hit
function hg.organism.NoteHeadShot(org, ent, pos, dir, brainHit)
	if not org or not org.alive or not IsValid(ent) then return end
	local now = CurTime()
	local old = org.hgHeadShot
	if old and old.time == now then -- pellets of one blast: one hole
		old.brain = old.brain or brainHit
		return
	end

	local bone = ent:LookupBone(HEAD)
	local bpos, bang
	if bone then bpos, bang = ent:GetBonePosition(bone) end
	if not bpos then return end
	local lpos = WorldToLocal(pos, angle_zero, bpos, bang)
	if lpos:Length() > 11 then lpos = lpos:GetNormalized() * 11 end
	-- out of the hole, back towards the shooter, in the head's own space
	local out = WorldToLocal(-dir, angle_zero, vector_origin, bang)

	org.hgHeadShot = {
		time = now,
		lpos = lpos,
		out = out,
		-- an earlier shot through the brain still counts
		brain = brainHit or (old and old.brain and now - old.time < BRAIN_WINDOW) or false,
	}
end

local function HeadGone(rag, org)
	return org.headamputated or rag.headexploded or rag.noHead
end

local function AddPour(rag, shot)
	local org = IsValid(rag) and rag.organism
	if not org or org.hgHeadPoured or HeadGone(rag, org) then return false end
	org.hgHeadPoured = true
	org.arterialwounds = org.arterialwounds or {}
	local now = CurTime()
	table.insert(org.arterialwounds, { SEVERITY, shot.lpos, Angle(0, 0, 0), HEAD, now, shot.out, KIND, now })
	rag:SetNetVar("arterialwounds", org.arterialwounds)
	return true
end

hook.Add("RagdollDeath", "hg_headpour", function(_, rag)
	local org = IsValid(rag) and rag.organism
	local shot = org and org.hgHeadShot
	if not shot then return end
	org.hgHeadShot = nil
	if CurTime() - shot.time > (shot.brain and BRAIN_WINDOW or QUICK_WINDOW) then return end
	-- a moment later: the death code is still merging netvars into the body,
	-- and clients have to know a freshly made ragdoll first
	timer.Simple(0.15, function() AddPour(rag, shot) end)
end)

hook.Add("Org Clear", "hg_headpour", function(org)
	org.hgHeadShot = nil
	org.hgHeadPoured = nil
end)

concommand.Add("headpour_test", function(ply)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	local rag = ply:GetEyeTrace().Entity
	if not IsValid(rag) or not rag:IsRagdoll() or not rag.organism or rag.organism.alive then
		ply:ChatPrint("[headpour_test] look at a dead body")
		return
	end
	-- the middle of the forehead
	local ok = AddPour(rag, { lpos = Vector(5, -5, 0), out = Vector(0, -1, 0) })
	ply:ChatPrint(ok and "[headpour_test] pouring" or "[headpour_test] this body already poured, or has no head")
end)