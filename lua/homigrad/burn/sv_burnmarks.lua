-- Small burn marks where burn damage lands (flare / incendiary hits, molotov
-- splash, flashbang burns, brushing a fire). Separate from the heat system in
-- sv_burn.lua, which covers whole bodies that stay on fire.
--
-- The server picks the bone nearest the hit and sends the mark bone-local;
-- cl_burnmarks.lua paints it on whatever body the player currently has and
-- repaints it on their fake ragdoll / corpse and after a decal wipe.
--
-- hg_burnmark: entity player, uint5 bone slot (31 = a new life: clear all),
--              vector local offset, uint4 size step

util.AddNetworkString("hg_burnmark")

local MARK_BONES = {
	"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_R_UpperArm", "ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Forearm", "ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Thigh", "ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Calf", "ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot",
}
-- (cl_burnmarks.lua has the same list in the same order)

local MAX_MARKS = 12
local MIN_GAP = 0.8 -- seconds between marks on one player (fire ticks fast)

local cvEnabled = CreateConVar("hg_burnmarks", "1", FCVAR_ARCHIVE, "Small burn marks where burn damage hits a player.", 0, 1)

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if ent:IsRagdoll() and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		-- (the body of an earlier life burns on by itself: no marks for who has spawned since)
		if IsValid(o) and o:IsPlayer() and (ent.hgFakeStartTime or math.huge) >= (o.hgBurnBorn or 0) then return o end
	end
end

-- to everyone (tiny, at most one per player per 0.8s, 12 per life), so a
-- player who walks up later still sees the marks
local function SendMark(ply, slot, lpos, sizeStep)
	net.Start("hg_burnmark")
		net.WriteEntity(ply)
		net.WriteUInt(slot, 5)
		net.WriteVector(lpos)
		net.WriteUInt(sizeStep, 4)
	net.Broadcast()
end

-- mark the player at world position pos (nil = a random spot)
function hg.AddBurnMark(ply, pos)
	if not IsValid(ply) or not ply:Alive() then return false end
	local body = hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply) or ply
	if not IsValid(body) then return false end

	local best, bestDist, bestPos, bestAng
	for slot, name in ipairs(MARK_BONES) do
		local b = body:LookupBone(name)
		if b then
			local bp, ba = body:GetBonePosition(b)
			if bp then
				local d = pos and bp:DistToSqr(pos) or math.random()
				if not bestDist or d < bestDist then best, bestDist, bestPos, bestAng = slot, d, bp, ba end
			end
		end
	end
	if not best then return false end

	local lpos
	if pos and bestDist < 30 * 30 then
		lpos = WorldToLocal(pos, angle_zero, bestPos, bestAng)
	else
		lpos = VectorRand() * 3
	end

	ply.hgBurnMarkCount = (ply.hgBurnMarkCount or 0) + 1
	ply.hgBurnMarked = true
	body.hgBurnMarked = true
	SendMark(ply, best, lpos, math.random(0, 15))
	return true
end

hook.Add("EntityTakeDamage", "hg_burnmarks", function(target, dmg)
	if not cvEnabled:GetBool() then return end
	if not dmg:IsDamageType(DMG_BURN) and not dmg:IsDamageType(DMG_SLOWBURN) then return end
	local ply = OwnerOf(target)
	if not ply or not ply:Alive() then return end
	if dmg:GetDamage() < 1 then return end
	local now = CurTime()
	if (ply.hgBurnMarkNext or 0) > now then return end
	if (ply.hgBurnMarkCount or 0) >= MAX_MARKS then return end
	ply.hgBurnMarkNext = now + MIN_GAP

	local pos = dmg:GetDamagePosition()
	if not pos or pos:IsZero() then pos = nil end
	hg.AddBurnMark(ply, pos)
end)

-- the death corpse inherits the marks (the client repaints them on it)
hook.Add("Ragdoll_Create", "hg_burnmarks", function(ply, ragdoll)
	if IsValid(ply) and ply.hgBurnMarked and IsValid(ragdoll) then ragdoll.hgBurnMarked = true end
end)

hook.Add("PlayerSpawn", "hg_burnmarks", function(ply)
	if OverrideSpawn then return end -- only got up
	ply.hgBurnMarkCount, ply.hgBurnMarked, ply.hgBurnMarkNext = 0, nil, 0
	SendMark(ply, 31, vector_origin, 0)
end)

-- burnmark_test [n]: put n burn marks on yourself (admin / singleplayer)
concommand.Add("burnmark_test", function(ply, _, args)
	if not IsValid(ply) or (not game.SinglePlayer() and not ply:IsAdmin()) then return end
	local n = math.Clamp(tonumber(args[1]) or 3, 1, MAX_MARKS)
	local made = 0
	for _ = 1, n do
		if hg.AddBurnMark(ply, nil) then made = made + 1 end
	end
	ply:ChatPrint("[burnmark_test] placed " .. made .. " burn mark(s)")
end)
