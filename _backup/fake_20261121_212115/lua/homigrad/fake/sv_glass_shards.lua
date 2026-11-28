if SERVER then
	util.AddNetworkString("hg_glass_shards_stuck")
else
	return
end

--\\ Glass shards stuck in the body.
-- Shards are real lodged entities: they stick to a bone and are rendered on the
-- body the same way as lodged arrows, they cause pain and slow bleeding while
-- stuck, and they can be pulled out through the Q menu - by yourself or by
-- another player (or by pressing use on them). Pulling a shard out rips the
-- wound open (bleeding + pain) and gives back the weapon_hg_glassshard.
-- Only a faked (ragdolled) body falling or crashing through glass sticks
-- shards in you - standing players never get glass from windows.

local shardsCvar = ConVarExists("hg_window_shards")
	and GetConVar("hg_window_shards")
	or CreateConVar(
		"hg_window_shards", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED},
		"Falling into glass while faked can stick glass shards in you", 0, 1
	)

local SHARD_MODEL = "models/z_city/wep_glass_shard.mdl"
local SHARD_SCALE = 0.5
local SHARD_TAKEENT = "weapon_hg_glassshard"

-- Bone candidates that a window vault would realistically cut (front of body,
-- spread over head, chest, arms, legs). Any humanoid ragdoll bone is acceptable
-- for wounds, so keep to well-known ValveBiped bones for predictable visuals.
local GLASS_BONES = {
	"ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_Neck1",
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_Spine1",
	"ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_R_UpperArm",
	"ValveBiped.Bip01_L_UpperArm",
	"ValveBiped.Bip01_R_Forearm",
	"ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Hand",
	"ValveBiped.Bip01_L_Hand",
	"ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Foot",
}

local MIN_SHARD_SPEED = 130		-- horizontal speed needed to cut yourself
local CHECK_INTERVAL = 0.1		-- seconds between checks per ragdoll
local EVENT_COOLDOWN = 2.5		-- after a shard hit, ignore this body for a bit
local CONTACT_REACH = 32		-- how close the body must get to the glass
local CONTACT_HEIGHT = 16		-- vertical slack, so sliding under a window is safe
local REMEMBER_TIME = 4			-- how long a shattered window still cuts
local PAIN_TICK = 3.5			-- seconds between pain ticks while shards stuck
local TAKE_RANGE = 100			-- how close you have to be to pull a shard out
local TAKE_COOLDOWN = 0.75		-- seconds between shard removals

local function PickShardBone(ent)
	local count = ent:GetBoneCount() or 0
	if count <= 0 then return end
	for _ = 1, 6 do
		local name = GLASS_BONES[math.random(#GLASS_BONES)]
		local bone = ent:LookupBone(name)
		if bone and bone >= 0 and bone < count then
			return bone, name
		end
	end
end

local function IsWindowGlass(ent)
	if not IsValid(ent) then return false end

	local class = ent:GetClass()

	-- window that can be shot/broken out (the classic HL2 window)
	if class == "func_breakable_surf" then return true end

	local model = ent:GetModel()
	local modelIsGlass = isstring(model) and string.find(model, "glass", 1, true) != nil

	if class == "func_breakable" then
		if ent.GetMaterialType and ent:GetMaterialType() == MAT_GLASS then return true end
		return modelIsGlass
	end

	-- physical glass props (bottles, panes, shards on the floor) cut as well
	if modelIsGlass then
		return IsValid(ent:GetPhysicsObject())
	end

	return false
end

local function GetPelvis(rag)
	local bone = rag:LookupBone("ValveBiped.Bip01_Pelvis")
	if not bone or bone < 0 then return end
	return rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(bone))
end

--\\ Lodged glass shard entries.
-- Thrown shards (stock ent_throwable lodging) and window vault shards both end
-- up in org.LodgedEntities, rendered client-side like lodged arrows.

local function IsGlassShardEntry(settings)
	if not istable(settings) then return false end
	if settings.GlassShard then return true end
	if settings.takeent == SHARD_TAKEENT then return true end
	return isstring(settings.model) and string.find(settings.model, "glass", 1, true) != nil
end

local function CountGlassShards(org)
	local lodged = org and org.LodgedEntities
	if not lodged then return 0 end
	local count = 0
	for i = 1, #lodged do
		if IsGlassShardEntry(lodged[i]) then count = count + 1 end
	end
	return count
end

-- broadcast the lodged entities so clients render/remove them
local function SendLodged(org)
	net.Start("organism_send")

	local tbl = {}
	tbl.LodgedEntities = org.LodgedEntities
	tbl.owner = org.owner

	net.WriteTable(tbl)
	net.WriteBool(true)
	net.WriteBool(false)
	net.WriteBool(false)
	net.WriteBool(true)
	net.Broadcast()
end

-- Remember the last few windows that were destroyed: by the time the body
-- actually passes through, the brush is often already gone, so the trace alone
-- would miss it. The whole box is remembered (not just the origin) so a body
-- only gets cut when it is really at the glass, not somewhere near it.
local recentBreaks = {}

-- smallest box that still counts as a window pane - broken bottles and shards
-- on the ground must not cut bodies that merely slide past them
local function IsPaneSized(mins, maxs)
	local size = maxs - mins
	local dims = {size.x, size.y, size.z}
	table.sort(dims)
	return dims[3] >= 32 and dims[2] >= 8
end

local function GlassBox(ent)
	local ok, mins, maxs = pcall(ent.WorldSpaceAABB, ent)
	if ok and isvector(mins) and isvector(maxs) then return mins, maxs end
	local p = ent:GetPos()
	return p - Vector(8, 8, 8), p + Vector(8, 8, 8)
end

local lastShatter = { mins = nil, maxs = nil, time = 0 }

-- A window or glass pane just shattered here: remember its box for a few
-- seconds so the faked-body vault check (OnFakeTick) can catch bodies that
-- pass through right after the brush is already gone. Shattering alone never
-- sticks shards - only bodies actually reaching the glass do.
local function ShatterAt(mins, maxs)
	if not mins or not maxs then return end
	if not IsPaneSized(mins, maxs) then return end

	if lastShatter.mins and lastShatter.mins:DistToSqr(mins) < 1
		and lastShatter.maxs:DistToSqr(maxs) < 1
		and (CurTime() - lastShatter.time) < 1 then
		return
	end

	lastShatter.mins, lastShatter.maxs = mins, maxs
	lastShatter.time = CurTime()

	recentBreaks[#recentBreaks + 1] = { mins = mins, maxs = maxs, time = CurTime() }
	if #recentBreaks > 32 then table.remove(recentBreaks, 1) end
end

hook.Add("EntityRemoved", "HG_WindowGlassShards_RememberBreak", function(ent)
	if not isentity(ent) then return end

	-- only window brushes are remembered here. Physical glass props (bottles,
	-- panes, molotovs, thrown shards) have glass models too, but removing one
	-- - cleanup, despawn, a molotov burning out - is not a shattered window,
	-- and registering it cut bodies nowhere near any glass. Real prop breaks
	-- are caught by the PropBreak hook below instead.
	local ok, class = pcall(ent.GetClass, ent)
	if not ok then return end
	if class != "func_breakable_surf" and class != "func_breakable" then return end

	-- func_breakable is also used for wood and metal - only glass cuts
	if class == "func_breakable" then
		local okGlass, isGlass = pcall(IsWindowGlass, ent)
		if not okGlass or not isGlass then return end
	end

	local boxOk, mins, maxs = pcall(ent.WorldSpaceAABB, ent)
	if not boxOk or not isvector(mins) or not isvector(maxs) then return end

	ShatterAt(mins, maxs)
end)

-- fired for props and breakables that just broke
hook.Add("PropBreak", "HG_WindowGlassShards", function(attacker, ent)
	if not IsValid(ent) then return end

	local ok, isGlass = pcall(IsWindowGlass, ent)
	if not ok or not isGlass then return end

	local mins, maxs = GlassBox(ent)
	ShatterAt(mins, maxs)
end)

-- func_breakable_surf windows usually stay after shattering (they only change
-- state), so watch for the killing damage instead of waiting for removal.
hook.Add("PostEntityTakeDamage", "HG_WindowGlassShards_Break", function(ent, dmginfo, wasTaken)
	if not wasTaken or not IsValid(ent) then return end

	local class = ent:GetClass()
	if class != "func_breakable_surf" and class != "func_breakable" then return end
	if ent:Health() > 0 then return end

	local mins, maxs = GlassBox(ent)
	ShatterAt(mins, maxs)
end)

local CONTACT_REACH_SQR = CONTACT_REACH * CONTACT_REACH

-- Is the point at the glass box: horizontally within reach and not far above
-- or below it. A body sliding on the floor under a window does not count.
local function PointHitsBox(p, mins, maxs)
	local dx = math.max(mins.x - p.x, 0, p.x - maxs.x)
	local dy = math.max(mins.y - p.y, 0, p.y - maxs.y)
	local dz = math.max(mins.z - p.z, 0, p.z - maxs.z)
	return dx * dx + dy * dy <= CONTACT_REACH_SQR and dz <= CONTACT_HEIGHT
end

-- Sweep the pelvis from its previous position to its current one so a fast
-- body cannot skip over a thin pane between two checks. The body only counts
-- as cut once it is really at the glass - not when it merely passes nearby.
local function BodyTouchesBox(from, to, mins, maxs)
	if PointHitsBox(from, mins, maxs) then return true end
	if PointHitsBox(to, mins, maxs) then return true end

	local steps = math.Clamp(math.ceil(from:Distance(to) / (CONTACT_REACH * 0.5)), 1, 12)
	for i = 1, steps - 1 do
		local p = from + (to - from) * (i / steps)
		if PointHitsBox(p, mins, maxs) then return true end
	end

	return false
end

local function GlassAhead(rag, ply, pos, dir, prevPos)
	local from = prevPos or pos

	-- An intact window right in the path. Keep the trace short: the body only
	-- counts once it is on top of the glass, otherwise a pane meters ahead
	-- would cut a body that has not reached it yet.
	local tr = util.TraceLine({
		start = from,
		endpos = pos + dir * CONTACT_REACH,
		filter = { rag, ply },
		mask = MASK_SOLID,
	})

	if tr.Hit and IsWindowGlass(tr.Entity) then
		local mins, maxs = GlassBox(tr.Entity)
		if BodyTouchesBox(from, pos, mins, maxs) then return true, tr end
	end

	-- Windows that already shattered: cut only inside (or brushing) the box
	-- that was remembered when the pane broke.
	for i = #recentBreaks, 1, -1 do
		local spot = recentBreaks[i]
		if CurTime() - spot.time > REMEMBER_TIME then
			table.remove(recentBreaks, i)
			continue
		end

		if BodyTouchesBox(from, pos, spot.mins, spot.maxs) then return true end
	end

	return false
end

--\\ Small chance that crashing through glass severs an artery.
-- Uses the arm artery wound format from sh_arm_artery.lua: an entry in
-- org.arterialwounds tagged "larmartery"/"rarmartery" plus the numeric flag,
-- so the existing artery system (holding the wound, pain, thoughts, music)
-- activates by itself. 3.5 is the limb artery bleed cap that system uses.
local LIMB_ARTERY_BLEED = 3.5

local function SeverArtery(victim, ent)
	if not IsValid(victim) or not victim:IsPlayer() or not victim:Alive() then return end

	local org = victim.organism
	if not org then return end

	-- pick a side that still has its arm
	local sides = {}
	for _, side in ipairs({"L", "R"}) do
		if not org[string.lower(side) .. "armamputated"] then
			sides[#sides + 1] = side
		end
	end
	if #sides == 0 then return end

	local side = sides[math.random(#sides)]
	local kind = string.lower(side) .. "armartery"

	-- the wound lives on the character (fake ragdoll or the player itself)
	local character = IsValid(victim.FakeRagdoll) and victim.FakeRagdoll or victim
	local bone = character:LookupBone("ValveBiped.Bip01_" .. side .. "_Forearm")
	if not bone or bone < 0 then return end

	org[kind] = 1
	org.arterialwounds = org.arterialwounds or {}
	table.insert(org.arterialwounds, {
		LIMB_ARTERY_BLEED, Vector(0, 0, 0), Angle(0, 0, 0), bone, CurTime(),
		Vector(0, 0, 1), kind,
	})

	pcall(victim.SetNetVar, victim, "arterialwounds", org.arterialwounds)
end

--\\ Sticking shards into a body.
-- ent: the entity with bones (player, ragdoll or npc); org: its organism.
-- Adds hg wounds (blood), fresh bleeding + pain, and the physical lodged shard.
function hg.CutGlassShards(ent, org)
	if not IsValid(ent) or not org then return 0 end
	if not hg.organism or not hg.organism.AddWoundManual then return 0 end

	-- Random 1..15 shards, decreasing odds for each additional one:
	-- first always lands, then each next has a chance relative to the previous.
	-- Players under 40 karma are unluckier: the falloff is softer, so bigger
	-- shard counts (up to all 15) land on them far more often. Getting all 15
	-- is a ~1-in-10 roll at low karma, vs ~1-in-1300 for everyone else.
	local owner = org.owner
	local lowKarma = IsValid(owner) and owner:IsPlayer() and (owner.Karma or 100) < 40
	local decay = lowKarma and 0.85 or 0.6

	local chance = 1
	local count = 0
	for i = 1, 15 do
		if i == 1 or math.random() < chance then
			count = count + 1
			chance = chance * decay
		else
			break
		end
	end

	for i = 1, count do
		local bone = PickShardBone(ent)
		if not bone then break end

		-- the hg wound: draws blood, hurts on movement
		hg.organism.AddWoundManual(
			org.owner,
			math.Rand(0.8, 3),                    -- severity
			VectorRand(-1.5, 1.5),                -- local offset on the bone
			AngleRand(-60, 60),                   -- local angle
			bone,
			CurTime() + math.Rand(40, 90)
		)

		-- fresh-cut bleeding + pain so glass feels dangerous, not just cosmetic
		if org.bleed then
			org.bleed = org.bleed + math.Rand(0.5, 1.6)
		end
		if org.painadd then
			org.painadd = org.painadd + math.Rand(3, 8)
		end

		-- the physical shard: a lodged entity on the bone, rendered like lodged
		-- arrows, hurts while stuck and gives the weapon back when pulled out
		if ent:GetBoneMatrix(bone) then
			org.LodgedEntities = org.LodgedEntities or {}
			org.LodgedEntities[#org.LodgedEntities + 1] = {
				PhysBoneID = ent:TranslateBoneToPhysBone(bone),
				OffsetPos = VectorRand(-1.5, 1.5),
				OffsetAng = AngleRand(-180, 180),
				model = SHARD_MODEL,
				scale = SHARD_SCALE,
				takeent = SHARD_TAKEENT,
				GlassShard = true,
			}
		end
	end

	if count <= 0 then return 0 end

	-- small chance the glass severing an artery on the way through
	if math.random(10) == 1 then
		SeverArtery(org.owner, ent)
	end

	-- one event, no double cutting from the shatter hooks
	ent.hgShardCooldownEnd = CurTime() + EVENT_COOLDOWN
	if IsValid(org.owner) and org.owner != ent then
		org.owner.hgShardCooldownEnd = CurTime() + EVENT_COOLDOWN
	end

	-- the player is hidden while ragdolled, so mirror the fresh wounds onto the
	-- fake ragdoll or the blood would not show up until the player dies
	if ent:GetClass() == "prop_ragdoll" then
		ent:SetNetVar("wounds", org.wounds)
	end

	SendLodged(org)

	ent:EmitSound("physics/glass/glass_impact_bullet" .. math.random(1, 4) .. ".wav", 70, math.random(95, 110))

	local victim = org.owner
	if IsValid(victim) and victim:IsPlayer() then
		net.Start("hg_glass_shards_stuck")
			net.WriteUInt(0, 2)
			net.WriteUInt(math.min(count, 15), 4)
		net.Send(victim)
	end

	return count
end

--\\ Pulling a shard out.
-- fixer: whoever pulls it out (gets the shard); ent: the body it is pulled from.
function hg.RemoveGlassShard(fixer, ent)
	if not IsValid(ent) then return false end

	local org = ent.organism
	if not org or not org.LodgedEntities or #org.LodgedEntities == 0 then return false end

	local i
	for j = #org.LodgedEntities, 1, -1 do
		if IsGlassShardEntry(org.LodgedEntities[j]) then
			i = j
			break
		end
	end
	if not i then return false end

	local tbl = table.remove(org.LodgedEntities, i)
	local victim = org.owner

	-- pulling the shard out rips the wound open: bleeding + pain
	local bonename
	local boneIdx = ent:TranslatePhysBoneToBone(tbl.PhysBoneID or 0)
	if boneIdx and boneIdx >= 0 then bonename = ent:GetBoneName(boneIdx) end
	if not bonename or bonename == "" then bonename = "ValveBiped.Bip01_Spine2" end

	hg.organism.AddWoundManual(
		victim,
		math.Rand(8, 16),                     -- severity, worse than the fresh cut
		VectorRand(-1.5, 1.5),
		AngleRand(-90, 90),
		bonename,
		CurTime() + math.Rand(20, 50)
	)

	if org.bleed then
		org.bleed = org.bleed + math.Rand(0.8, 1.8)
	end
	if org.painadd then
		org.painadd = org.painadd + math.Rand(4, 10)
	end

	-- mirror the fresh wound onto the ragdoll if the shard was pulled from one
	if ent:GetClass() == "prop_ragdoll" then
		ent:SetNetVar("wounds", org.wounds)
	end

	-- the shard is intact: give it back to whoever pulled it out
	if IsValid(fixer) and fixer:IsPlayer() and fixer:Alive() then
		local giveent = tbl.takeent or SHARD_TAKEENT

		if fixer:HasWeapon(giveent) then
			local shard = ents.Create(giveent)
			shard:SetPos(fixer:EyePos() + fixer:GetAimVector() * 8)
			shard:SetAngles(AngleRand(-180, 180))
			shard.IsSpawned = true
			shard:Spawn()
		else
			fixer:Give(giveent)
		end

		fixer:EmitSound("snd_jack_hmcd_knifehit.wav", 55, math.random(90, 110))
	end

	SendLodged(org)

	-- let the victim know
	if IsValid(victim) and victim:IsPlayer() then
		net.Start("hg_glass_shards_stuck")
			net.WriteUInt(1, 2)
			net.WriteUInt(1, 4)
		net.Send(victim)
	end

	return true
end

concommand.Add("hg_removeglassshard", function(ply, cmd, args)
	if not IsValid(ply) or not ply:Alive() then return end
	if (ply.hgShardTakeTime or 0) > CurTime() then return end

	local target = ply

	-- arg 2 == 1: pull the shard out of whoever we are looking at
	if args and args[2] and math.Round(tonumber(args[2]) or 0) == 1 then
		local tr = hg.eyeTrace(ply)
		if not tr or not IsValid(tr.Entity) then return end
		target = tr.Entity
	end

	if not IsValid(target) or not target.organism then return end
	if target != ply and target:GetPos():DistToSqr(ply:GetPos()) > (TAKE_RANGE * TAKE_RANGE) then return end

	if hg.RemoveGlassShard(ply, target) then
		ply.hgShardTakeTime = CurTime() + TAKE_COOLDOWN
	end
end)

-- pressing use on a body with glass shards pulls one out (like lodged arrows)
hook.Add("Player Think", "HG_GlassShards_Take", function(ply)
	if not shardsCvar:GetBool() then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if not ply:KeyPressed(IN_USE) then return end
	if (ply.hgShardTakeTime or 0) > CurTime() then return end

	local tr = hg.eyeTrace(ply)
	local ent = tr and tr.Entity
	if not IsValid(ent) or not ent.organism or ent == ply then return end
	if ent:GetPos():DistToSqr(ply:GetPos()) > (TAKE_RANGE * TAKE_RANGE) then return end

	if hg.RemoveGlassShard(ply, ent) then
		ply.hgShardTakeTime = CurTime() + TAKE_COOLDOWN
	end
end)

-- shards hurt while they are stuck in you
hook.Add("Player Think", "HG_GlassShards_Pain", function(ply)
	if not shardsCvar:GetBool() then return end
	if not IsValid(ply) or not ply:Alive() then return end

	local org = ply.organism
	if not org then return end

	local count = CountGlassShards(org)
	if count <= 0 then return end
	if (ply.hgShardPainTime or 0) > CurTime() then return end
	ply.hgShardPainTime = CurTime() + PAIN_TICK

	if org.painadd then
		org.painadd = org.painadd + math.Rand(0.5, 1.5) * count
	end
	if org.bleed then
		org.bleed = org.bleed + math.Rand(0.03, 0.1) * count
	end
end)

--\\ Window vaults (ragdolled bodies crashing through glass).
local function OnFakeTick(ply, rag)
	if not shardsCvar:GetBool() then return end
	if not IsValid(ply) or not ply:Alive() then return end
	if (rag.hgShardCheckTime or 0) > CurTime() then return end
	rag.hgShardCheckTime = CurTime() + CHECK_INTERVAL

	if (rag.hgShardCooldownEnd or 0) > CurTime() then return end

	local org = ply.organism
	if not org then return end

	local pelvis = GetPelvis(rag)
	if not IsValid(pelvis) then return end

	local pos = pelvis:GetPos()
	local prevPos = rag.hgShardLastPos
	rag.hgShardLastPos = pos

	-- if the body jumped (teleport, respawn, a long cooldown gap) do not sweep
	-- the whole distance between the two positions
	if prevPos and prevPos:DistToSqr(pos) > 128 * 128 then prevPos = nil end

	local velocity = pelvis:GetVelocity()
	local flatVel = Vector(velocity.x, velocity.y, 0)
	local speed = flatVel:Length()

	-- Falling straight down does not send anyone through a window.
	if speed < MIN_SHARD_SPEED then return end

	local dir = flatVel:GetNormalized()
	if not GlassAhead(rag, ply, pos, dir, prevPos) then return end

	hg.CutGlassShards(rag, org)
end

hook.Add("Think", "HG_WindowGlassShards", function()
	for ply, rag in pairs(hg.ragdollFake or {}) do
		if IsValid(rag) then
			OnFakeTick(ply, rag)
		end
	end
end)

--\\ Nil-safe override of the stock ent_throwable lodging.
-- The stock PhysicsCollide errors when the bone matrix can not be resolved from
-- its trace (PhysicsBone can be -1 on a miss), which spams errors every time a
-- thrown shard hits something it can not lodge into. Same logic, just guarded,
-- with a closest-bone fallback so shards still lodge on messy hits.
local function PatchThrowable()
	local stored = scripted_ents.GetStored("ent_throwable")
	if not stored or not stored.t then return end
	if stored.t.hgGlassPatch then return end
	stored.t.hgGlassPatch = true

	stored.t.PhysicsCollide = function(self, data, phys)
		if data.Speed < 400 then return end
		if self.removed then return end

		local pos = LocalToWorld(self.localshit or vector_origin, angle_zero, self:GetPos(), self:GetAngles())
		local tr = {}
		tr.start = pos
		tr.endpos = pos + data.OurOldVelocity:GetNormalized() * 32
		tr.filter = self

		self.Penetration = self.penetration or 1
		local dmginfo = DamageInfo()
		dmginfo:SetAttacker(self.owner)
		dmginfo:SetInflictor(self)
		dmginfo:SetDamage((self.damage or 20) * math.Clamp((data.Speed / self.MaxSpeed), 0, 1))
		dmginfo:SetDamageForce(data.OurOldVelocity)
		dmginfo:SetDamageType(self.DamageType or DMG_SLASH)
		dmginfo:SetDamagePosition(data.HitPos)
		data.HitEntity:TakeDamageInfo(dmginfo)

		if data.HitEntity.organism then
			self:EmitSound(self.AttackHitFlesh, 65)
		end

		if data.HitEntity.organism and ((self.DamageType or DMG_SLASH) == DMG_SLASH) and !self.shouldntlodge then
			local hitent = data.HitEntity
			local ang = self:GetAngles()

			local ltr = {}
			ltr.start = self:GetPos()
			ltr.endpos = self:GetPos() + data.OurOldVelocity
			ltr.filter = self
			ltr = util.TraceLine(ltr)

			local bone = ltr.PhysicsBone
			local mat
			if bone and bone >= 0 then
				mat = hitent:GetBoneMatrix(hitent:TranslatePhysBoneToBone(bone))
			end

			-- the trace missed the body (or gave an unusable bone): fall back to
			-- the bone closest to the impact point so the shard still lodges
			if not mat then
				local count = hitent:GetBoneCount() or 0
				local bestBone, bestDist
				for i = 0, count - 1 do
					local bmat = hitent:GetBoneMatrix(i)
					if bmat then
						local d = bmat:GetTranslation():DistToSqr(data.HitPos)
						if not bestDist or d < bestDist then
							bestDist = d
							bestBone = i
						end
					end
				end

				if bestBone then
					bone = hitent:TranslateBoneToPhysBone(bestBone)
					mat = hitent:GetBoneMatrix(bestBone)
				end
			end

			if not mat or not bone or bone < 0 then return end

			local hitpos = ltr.Hit and ltr.HitPos or data.HitPos
			local lpos, lang = WorldToLocal(hitpos, ang, mat:GetTranslation(), mat:GetAngles())

			local org = hitent.organism
			org.LodgedEntities = org.LodgedEntities or {}
			org.LodgedEntities[#org.LodgedEntities + 1] = {
				PhysBoneID = bone,
				OffsetPos = lpos,
				OffsetAng = lang,
				model = self:GetModel(),
				scale = self.modelscale,
				takeent = self.wep,
			}

			net.Start("organism_send")

			local tbl = {}
			tbl.LodgedEntities = org.LodgedEntities
			tbl.owner = org.owner

			net.WriteTable(tbl)
			net.WriteBool(true)
			net.WriteBool(false)
			net.WriteBool(false)
			net.WriteBool(true)
			net.Broadcast()

			self:Remove()
			self.removed = true
		end
	end
end

PatchThrowable()
hook.Add("InitPostEntity", "HG_GlassShards_PatchThrowable", PatchThrowable)
