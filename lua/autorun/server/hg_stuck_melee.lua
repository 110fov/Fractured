-- Stuck melee weapons + pull-out minigame.
--
-- A stab/chop from a bladed melee weapon has a weapon-size based chance to
-- lodge in the victim. The lodged model is stored through the exact same
-- organism.LodgedEntities system used by thrown knives/shuriken/spears, so it
-- follows the body (fake ragdoll or corpse) and survives the attacker dropping
-- the weapon or going down.
--
-- The victim is forced into fake and kept there until every lodged weapon is
-- pulled out. Pulling uses the same E-press minigame pattern as the
-- Overstimulated "resist the urges" game: the server owns the presses, every
-- press has a 10% chance to free the weapon, and every press jiggles the body,
-- plays a random pull sound and adds bleeding.

if not SERVER then return end

hg = hg or {}

util.AddNetworkString("HG_StuckMeleeMinigame")
util.AddNetworkString("HG_StuckMeleePull")
util.AddNetworkString("HG_StuckMeleeSound")
util.AddNetworkString("HG_PulloutEnabled")

local PULL_SOUNDS = {
	"stuckmelee/pull_out_1.ogg",
	"stuckmelee/pull_out_2.wav",
	"stuckmelee/pull_out_3.wav",
	"stuckmelee/pull_out_5.ogg",
}

for _, path in ipairs(PULL_SOUNDS) do
	resource.AddSingleFile("sound/" .. path)
	util.PrecacheSound(path)
end

local PULL_TIME = 3600
local PULL_CHANCE = 0.10
local cvPullChance = CreateConVar("hg_stuckmelee_pull_chance", tostring(PULL_CHANCE),
	FCVAR_ARCHIVE, "Chance per E press that a lodged melee weapon comes free.", 0, 1)
local cvDebug = CreateConVar("hg_stuckmelee_debug", "0", FCVAR_ARCHIVE,
	"Print stuck-melee hit candidates and chance rolls.")
local cvChanceMul = CreateConVar("hg_stuckmelee_chance_mul", "1", FCVAR_ARCHIVE,
	"Multiplier for the initial lodged-melee chance (1 = normal).", 0, 100)
local function SDebug(text)
	if cvDebug:GetBool() then print("[stuck melee] " .. tostring(text)) end
end
-- The pull is a frozen contact-frame attack, so the player must already be
-- within arm's reach of the body. That is what keeps the knife hand on the
-- victim without pinning or stretching the arm.
local PULL_START_RANGE = 50
local PULL_MAX_DIST = 55
local MAX_STUCK_PER_BODY = 4
local PULL_RETRY_DELAY = 0.4

local STUCK_DATA = {}
local STUCK_BY_RAG = {}
local PULLS = {}
local LAST_TRY = {}
local EndPull
local StartPull

-- Per-player opt-in. The pull-out minigame is off unless the player runs
-- `pullout_enabled 1` in their own console. Clients send this on spawn and
-- whenever the convar changes.
net.Receive("HG_PulloutEnabled", function(_, ply)
	if not IsValid(ply) then return end
	local enabled = net.ReadBool()
	ply.HG_PulloutEnabled = enabled

	-- Turning it off ends a pull that player is currently in.
	if not enabled and PULLS[ply] and EndPull then
		EndPull(ply, false, 0)
	end
end)

local ATTACKER_START_THOUGHTS = {
	"There it is. Buried deep.",
	"Hold still, this is coming out.",
	"Just need a good grip...",
	"Stay down. This won't be quick.",
	"I can feel it caught on something.",
}

local ATTACKER_PULL_THOUGHTS = {
	"Come on...",
	"It's stuck fast.",
	"Almost...",
	"Pull, damn it.",
	"Just a little more.",
	"Don't come loose on me now.",
	"This is going to hurt both of us.",
	"I can hear it grinding.",
}

local BONE_FOR_HITGROUP = {
	[HITGROUP_HEAD] = "ValveBiped.Bip01_Head1",
	[HITGROUP_CHEST] = "ValveBiped.Bip01_Spine2",
	[HITGROUP_STOMACH] = "ValveBiped.Bip01_Spine",
	[HITGROUP_LEFTARM] = "ValveBiped.Bip01_L_UpperArm",
	[HITGROUP_RIGHTARM] = "ValveBiped.Bip01_R_UpperArm",
	[HITGROUP_LEFTLEG] = "ValveBiped.Bip01_L_Thigh",
	[HITGROUP_RIGHTLEG] = "ValveBiped.Bip01_R_Thigh",
	[HITGROUP_GEAR] = "ValveBiped.Bip01_Spine2",
}

local function IsPlayerVictim(ent)
	return IsValid(ent) and ent:IsPlayer()
end

local function RagOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end

	local ply = hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsPlayerVictim(ply) then return ply end

	if ent.GetNWEntity then
		ply = ent:GetNWEntity("ply")
		if IsPlayerVictim(ply) then return ply end
	end

	-- Death ragdolls are not fake ragdolls any more, so hg.RagdollOwner stops
	-- matching them. Resolve them through the owners' RagdollDeath link.
	for _, other in ipairs(player.GetAll()) do
		if IsValid(other) then
			if other:GetNWEntity("RagdollDeath") == ent then return other end
			if IsValid(other.FakeRagdoll) and other.FakeRagdoll == ent then return other end
		end
	end
end

local function RegisterStuck(rag, entry)
	if not IsValid(rag) or not entry then return end
	local list = STUCK_BY_RAG[rag]
	if not list then
		list = {}
		STUCK_BY_RAG[rag] = list
	end
	list[entry] = true
end

local function UnregisterStuck(rag, entry)
	if not IsValid(rag) or not entry then return end
	local list = STUCK_BY_RAG[rag]
	if not list then return end
	list[entry] = nil
	if not next(list) then STUCK_BY_RAG[rag] = nil end
end

local function EntryWorldPos(entry, rag)
	if not entry or not IsValid(rag) then return end

	local boneName = entry.LodgedBone
	local boneId = boneName and rag.LookupBone and rag:LookupBone(boneName)
	local mat = boneId and boneId >= 0 and rag:GetBoneMatrix(boneId)
	if mat then
		local pos = LocalToWorld(entry.OffsetPos, entry.OffsetAng, mat:GetTranslation(), mat:GetAngles())
		return pos
	end

	return rag:WorldSpaceCenter()
end

local function StuckCount(org)
	if not org or not org.LodgedEntities then return 0 end
	local count = 0
	for _, settings in ipairs(org.LodgedEntities) do
		if istable(settings) and settings.StuckMelee then count = count + 1 end
	end
	return count
end

-- Bigger blades, heavier choppers and thick thrusting weapons lodge more
-- easily. Pocket knives stay at 5%, a normal knife is 1/50 and axes are 1/10.
function hg.StuckMeleeChance(wep)
	if not IsValid(wep) then return 0 end

	local class = string.lower(tostring(wep:GetClass() or ""))
	local name = string.lower(tostring(wep.PrintName or ""))
	local model = string.lower(tostring(wep.WorldModel or ""))
	local id = class .. " " .. name .. " " .. model

	-- The homicide traitor knife is the base weapon_melee; the concept's
	-- "Traitor Knife 1/50" applies to it directly.
	if class == "weapon_melee" then return 0.02 end

	if string.find(id, "pocket", 1, true)
		or string.find(id, "penknife", 1, true)
		or string.find(id, "scalpel", 1, true)
		or string.find(id, "razor", 1, true)
		or string.find(id, "screwdriver", 1, true)
		or string.find(id, "needle", 1, true)
		or string.find(id, "glass", 1, true)
		or string.find(id, "shard", 1, true) then
		return 0.05
	end

	if string.find(id, "axe", 1, true)
		or string.find(id, "hatchet", 1, true)
		or string.find(id, "cleaver", 1, true)
		or string.find(id, "pickaxe", 1, true)
		or string.find(id, "tomahawk", 1, true) then
		return 0.10
	end

	if string.find(id, "spear", 1, true)
		or string.find(id, "harpoon", 1, true)
		or string.find(id, "pitchfork", 1, true)
		or string.find(id, "trident", 1, true) then
		return 0.12
	end

	-- Large single-edged/chopping blades: still below axes, above a dagger.
	if string.find(id, "longsword", 1, true)
		or string.find(id, "broadsword", 1, true)
		or string.find(id, "claymore", 1, true)
		or string.find(id, "machete", 1, true)
		or string.find(id, "kukri", 1, true)
		or string.find(id, "falchion", 1, true)
		or string.find(id, "cutlass", 1, true)
		or string.find(id, "sabre", 1, true)
		or string.find(id, "saber", 1, true) then
		return 0.08
	end

	-- Large fixed-blade hunting/combat knives are bigger than the traitor
	-- knife and should lodge more easily than a 1/50 pocket-sized blade.
	if string.find(id, "buck", 1, true)
		or string.find(id, "sog", 1, true)
		or string.find(id, "kabar", 1, true)
		or string.find(id, "bowie", 1, true)
		or string.find(id, "hunting", 1, true)
		or string.find(id, "survival", 1, true) then
		return 0.06
	end

	if string.find(id, "knife", 1, true)
		or string.find(id, "dagger", 1, true)
		or string.find(id, "bayonet", 1, true)
		or string.find(id, "kabar", 1, true)
		or string.find(id, "shiv", 1, true) then
		return 0.02
	end

	local weight = tonumber(wep.weight) or 0.5
	if weight >= 2.0 then return 0.10 end
	if weight >= 1.0 then return 0.06 end
	return 0.03
end

local function IsSlashAnimation(wep)
	local anim = wep.AnimList and wep.AnimList["attack"]
	if istable(anim) then anim = anim[1] end
	anim = string.lower(tostring(anim or ""))

	if string.find(anim, "swing", 1, true)
		or string.find(anim, "slash", 1, true)
		or string.find(anim, "swipe", 1, true)
		or string.find(anim, "midslash", 1, true) then
		return true
	end

	return false
end

local function StickWeaponTo(org, entry, victim, rag, data)
	org.LodgedEntities = org.LodgedEntities or {}
	org.LodgedEntities[#org.LodgedEntities + 1] = entry

	STUCK_DATA[entry] = data
	data.victim = victim
	data.rag = rag

	RegisterStuck(rag, entry)

	if IsValid(victim) then
		victim.HG_StuckMeleeEntries = victim.HG_StuckMeleeEntries or {}
		victim.HG_StuckMeleeEntries[#victim.HG_StuckMeleeEntries + 1] = entry
		victim.HG_StuckMeleeCount = (victim.HG_StuckMeleeCount or 0) + 1
		if victim.HG_StuckOldStun == nil and org then
			victim.HG_StuckOldStun = org.stun or 0
		end
	end

	if hg.send_organism then
		if IsValid(org.owner) then org.owner.fullsend = true end
		pcall(hg.send_organism, org)
	end
end

local function ConsumeStuckWeapon(wep)
	timer.Simple(0, function()
		if not IsValid(wep) then return end
		if isfunction(SafeRemoveEntity) then
			SafeRemoveEntity(wep)
		else
			wep:Remove()
		end
	end)
end

-- The weapon only stops being "held" when the attacker drops it or is
-- knocked down; until then it stays in their hands as the pull viewmodel.
local function ConvertStuckEntry(entry, data, removeWeapon)
	if not data or data.converted then return end

	data.converted = true
	local held = data.heldWeapon
	data.heldBy = nil
	data.heldWeapon = nil

	-- While the weapon was still gripped it was hidden in the victim. Now it
	-- becomes a real lodged model, so make it appear for everyone.
	if data.entry then data.entry.Held = nil end
	local org = (IsValid(data.rag) and data.rag.organism) or (IsValid(data.victim) and data.victim.organism)
	if org then
		if IsValid(org.owner) then org.owner.fullsend = true end
		if hg.send_organism then pcall(hg.send_organism, org) end

		-- Make sure the client drops its cached Held=true entry immediately;
		-- otherwise a weapon dropped mid-minigame can vanish for a frame.
		timer.Simple(0.1, function()
			if not org or not IsValid(org.owner) then return end
			org.owner.fullsend = true
			if hg.send_organism then pcall(hg.send_organism, org) end
		end)
	end

	if removeWeapon and IsValid(held) then
		ConsumeStuckWeapon(held)
	end

	for puller, state in pairs(PULLS) do
		if state.entry == entry then
			EndPull(puller, false, 0)
		end
	end
end

-- Use the same Z-City contextual-thought path as the injury/context system.
-- Do not fall back to a plain notification when Thought exists but is disabled;
-- that is what made these lines appear outside the normal thought queue.
local function StuckContextThought(ply, text, key, clr)
	if not IsValid(ply) or not isstring(text) then return false end

	if isfunction(ply.Thought) then
		local ok, result = pcall(ply.Thought, ply, text, 0, "fracctx_stuck_" .. tostring(key), 0, clr)
		return ok and result ~= false
	end

	if isfunction(ply.Notify) then
		pcall(ply.Notify, ply, text, 0, "fracctx_stuck_" .. tostring(key), 3, nil, clr)
		return true
	end

	return false
end

function hg.TryStickMelee(owner, target, wep, trace, attacktype, damage)
	if not SERVER then return end

	if cvDebug:GetBool() then
		print(string.format("[stuck melee] hit owner=%s target=%s wep=%s attacktype=%s damage=%s",
			IsValid(owner) and owner:Nick() or "?",
			IsValid(target) and (target:IsPlayer() and target:Nick() or target:GetClass()) or "?",
			IsValid(wep) and wep:GetClass() or "?",
			tostring(attacktype), tostring(damage)))
	end

	if attacktype then return end -- secondary/slash attacks never lodge.
	if not IsValid(owner) or not owner:IsPlayer() or not owner:Alive() then return end
	if not IsValid(target) or not IsValid(wep) then return end
	if wep.NoStuckMelee or wep.StuckMelee == false then return end
	if wep.DamageType ~= DMG_SLASH then return end
	if wep.GetNetVar and wep:GetNetVar("mode") then return end
	if IsSlashAnimation(wep) then return end
	if not damage or damage <= 0 then return end

	-- Cheap rejection before the player scan below: props/world brushes can
	-- never hold a lodged melee weapon.
	if not target:IsPlayer() and not target:IsRagdoll() then return end
	if target:IsRagdoll() and not target.organism then return end

	local victim = target:IsPlayer() and target or RagOwner(target)
	if not IsValid(victim) or not victim:IsPlayer() or victim == owner then return end
	if victim:InVehicle() then return end

	-- The feature does not exist for players who have not opted in.
	if not owner.HG_PulloutEnabled then
		if cvDebug:GetBool() then print("[stuck melee] owner has pullout disabled") end
		return
	end

	local org = target.organism or victim.organism
	if not org then return end

	-- Alive means the thing we stabbed is the victim's current body. A stale
	-- corpse whose owner already respawned must be treated as a corpse, not as
	-- the new player's body.
	local alive = victim:Alive()
		and (target == victim or (IsValid(victim.FakeRagdoll) and victim.FakeRagdoll == target))
	local corpse = (target:IsRagdoll() and target)
		or victim:GetNWEntity("RagdollDeath")
		or (IsValid(victim.FakeRagdoll) and victim.FakeRagdoll) or nil
	local countOrg = (not alive and IsValid(corpse) and corpse.organism) or org
	if StuckCount(countOrg) >= MAX_STUCK_PER_BODY then return end

	-- A single weapon entity cannot be lodged in two bodies at once. While it
	-- is still held by the attacker, do not create a second entry for it.
	for _, existing in pairs(STUCK_DATA) do
		if existing.heldWeapon == wep and not existing.converted then
			if cvDebug:GetBool() then
				print("[stuck melee] skipped: this weapon is already held in another body")
			end
			return
		end
	end

	-- One roll per swing, even when the attack applies damage over several
	-- ticks or hits the same victim more than once.
	local attackTime = wep.GetAttackTime and wep:GetAttackTime() or 0
	local token = attackTime ~= 0 and tostring(attackTime) or tostring(CurTime())
	if wep.HG_StuckRollToken == token then return end
	wep.HG_StuckRollToken = token

	local chance = (tonumber(wep.StuckChance) or hg.StuckMeleeChance(wep)) * cvChanceMul:GetFloat()
	if chance > 1 then chance = 1 end
	local roll = math.random()
	if cvDebug:GetBool() then
		print(string.format("[stuck melee] %s chance=%.3f roll=%.3f -> %s",
			wep:GetClass(), chance, roll, roll < chance and "STICK" or "miss"))
	end
	if chance <= 0 or roll >= chance then return end

	-- A lethal stab still lodges in the body. If the player died inside
	-- TakeDamageInfo the corpse already exists; use its skeleton for the
	-- local bone offset. If it has not been created yet, the standing player's
	-- skeleton has the same bone names, so the offset is still valid.
	local bodyEnt = target
	if not alive and IsValid(corpse) then bodyEnt = corpse end

	local boneId
	local physBone = trace.PhysicsBone
	if bodyEnt == target and target:IsRagdoll() and physBone and physBone >= 0 and target.TranslatePhysBoneToBone then
		local translated = target:TranslatePhysBoneToBone(physBone)
		if translated and translated >= 0 then boneId = translated end
	end
	if not boneId then
		local boneName = BONE_FOR_HITGROUP[trace.HitGroup] or "ValveBiped.Bip01_Spine2"
		boneId = bodyEnt:LookupBone(boneName)
	end
	if not boneId or boneId < 0 then return end

	local boneMatrix = bodyEnt:GetBoneMatrix(boneId)
	if not boneMatrix then return end

	local normal = trace.Normal
	if not isvector(normal) or normal:LengthSqr() < 0.01 then
		normal = -owner:GetAimVector()
	end
	normal:Normalize()

	local hitPos = trace.HitPos
	if not isvector(hitPos) then hitPos = target:WorldSpaceCenter() end

	-- The world model is authored with its grip at the origin and the blade
	-- along forward. Put the grip just outside the skin and bury the blade.
	local worldAng = (-normal):Angle()
	worldAng:RotateAroundAxis(worldAng:Forward(), math.Rand(-28, 28))
	worldAng:RotateAroundAxis(worldAng:Up(), math.Rand(-8, 8))
	local worldPos = hitPos + normal * 1.5

	local localPos, localAng = WorldToLocal(worldPos, worldAng, boneMatrix:GetTranslation(), boneMatrix:GetAngles())

	-- Use the same visual model the player sees in hand. WorldModelExchange is
	-- the actual weapon for custom knives (the Buck 120's WorldModel is the
	-- generic combat knife), so prefer it when it exists. Fall back to the
	-- regular dropped-world-model resolution for weapons without one.
	local model = wep.ResolveLodgedModel and wep:ResolveLodgedModel()
		or (wep.ResolveWorldModel and wep:ResolveWorldModel(false))
		or nil
	if not isstring(model) or model == "" or not file.Exists(model, "GAME") then
		model = wep.WorldModel
	end
	if not isstring(model) or model == "" or not file.Exists(model, "GAME") then
		model = wep.WorldModelReal
	end
	if not isstring(model) or model == "" or not file.Exists(model, "GAME") then
		return
	end

	local entry = {
		PhysBoneID = (physBone and physBone >= 0) and physBone or 0,
		LodgedBone = bodyEnt:GetBoneName(boneId),
		OffsetPos = localPos,
		OffsetAng = localAng,
		model = model,
		scale = tonumber(wep.LodgedScale) or tonumber(wep.modelscale2) or tonumber(wep.modelscale) or 1,
		takeent = wep:GetClass(),
		StuckMelee = true,
		Held = true,
	}

	local data = {
		entry = entry,
		attacker = owner,
		heldBy = owner,
		heldWeapon = wep,
		converted = false,
		wepClass = wep:GetClass(),
		wepName = isstring(wep.PrintName) and wep.PrintName or wep:GetClass(),
		bone = entry.LodgedBone,
		normal = normal,
		hitPos = hitPos,
		oldStun = org.stun or 0,
	}

	-- A lethal stab still lodges in the body. If the player died inside
	-- TakeDamageInfo the corpse already exists, so use the corpse organism;
	-- otherwise the organism is the player's and will be shared with the new
	-- fake ragdoll.
	if not alive then
		if not IsValid(corpse) then
			-- Death ragdoll creation is deferred for a frame in some paths.
			timer.Simple(0.1, function()
				if not IsValid(victim) or victim:Alive() then return end
				local lateCorpse = victim:GetNWEntity("RagdollDeath") or (IsValid(victim.FakeRagdoll) and victim.FakeRagdoll)
				if not IsValid(lateCorpse) or not lateCorpse.organism then return end
				StickWeaponTo(lateCorpse.organism, entry, victim, lateCorpse, data)
			end)
		elseif corpse.organism then
			StickWeaponTo(corpse.organism, entry, victim, corpse, data)
			data.dead = true
		end
	else
		StickWeaponTo(org, entry, victim, target, data)

		victim.HG_StuckMeleeBlock = true
		if org then org.stun = math.max(org.stun or 0, CurTime() + 2) end

		-- Fake after the current weapon Think returns. Removing the SWEP or
		-- swapping the victim's body in the middle of the damage block would
		-- leave the attacker's SWEP methods running on a half-changed target.
		timer.Simple(0, function()
			if IsValid(victim) and victim:Alive() and (victim.HG_StuckMeleeCount or 0) > 0 then
				if not IsValid(victim.FakeRagdoll) and hg.Fake then
					pcall(hg.Fake, victim, nil, nil, true)
				end
				local rag = IsValid(victim.FakeRagdoll) and victim.FakeRagdoll or victim
				if rag ~= data.rag then
					UnregisterStuck(data.rag, entry)
					data.rag = rag
					RegisterStuck(rag, entry)
				end
				if victim.organism then
					victim.organism.stun = math.max(victim.organism.stun or 0, CurTime() + 2)
					if hg.send_organism then pcall(hg.send_organism, victim.organism) end
				end
			elseif IsValid(victim) then
				-- The victim died between the damage and this tick. Make sure
				-- the corpse organism owns the entry even if PlayerDeath had
				-- already built its merged copy.
				local corpse = victim:GetNWEntity("RagdollDeath")
					or (IsValid(victim.FakeRagdoll) and victim.FakeRagdoll)
				local corpseOrg = IsValid(corpse) and corpse.organism
				if corpseOrg then
					corpseOrg.LodgedEntities = corpseOrg.LodgedEntities or {}
					local found = false
					for _, existing in ipairs(corpseOrg.LodgedEntities) do
						if existing == entry then found = true break end
					end
					if not found then corpseOrg.LodgedEntities[#corpseOrg.LodgedEntities + 1] = entry end

					UnregisterStuck(data.rag, entry)
					data.rag = corpse
					RegisterStuck(corpse, entry)

					if hg.send_organism then
						if IsValid(corpseOrg.owner) then corpseOrg.owner.fullsend = true end
						pcall(hg.send_organism, corpseOrg)
					end
				end
			end
		end)
	end

	if IsValid(victim) and alive then
		StuckContextThought(victim, "A blade is buried in you. You can't get up until it is pulled out.",
			"victim_" .. victim:EntIndex(), Color(255, 90, 90))
	end

	if IsValid(owner) then
		local key = IsValid(victim) and victim:EntIndex() or 0
		StuckContextThought(owner, "It's stuck. Pull it free.",
			"hint_" .. key, Color(255, 190, 150))
	end

	-- Force the attacker straight into the pull minigame. The old E prompt was
	-- only a hint; waiting for another key press made the weapon look stuck but
	-- did not start the tug-of-war.
	if IsValid(owner) and data.heldBy == owner and not data.converted then
		timer.Simple(0.1, function()
			if not IsValid(owner) or not owner:Alive() or IsValid(owner.FakeRagdoll) then return end
			if not STUCK_DATA[entry] then return end
			StartPull(owner, entry)
		end)
	end
end

local function StuckThought(ply, kind)
	if not IsValid(ply) or not ply:Alive() then return end

	local pool = kind == "start" and ATTACKER_START_THOUGHTS or ATTACKER_PULL_THOUGHTS
	local text = pool[math.random(#pool)]
	local key = tostring(kind) .. "_" .. tostring(math.random(1, 65535))
	StuckContextThought(ply, text, key, Color(255, 130, 130))
end

local function GivePulledWeapon(puller, class)
	if not IsValid(puller) or not isstring(class) or class == "" then return end

	if puller:HasWeapon(class) then
		local dropped = ents.Create(class)
		if IsValid(dropped) then
			dropped:SetPos(puller:EyePos())
			dropped:Spawn()
			return
		end
	end

	local wep = puller:Give(class)
	if IsValid(wep) then
		puller:SelectWeapon(class)
	end
end

local function PullSuccess(puller, state)
	local data = STUCK_DATA[state.entry]
	if not data then EndPull(puller, false, 0) return end

	local victim, rag = data.victim, data.rag
	if not IsValid(rag) then EndPull(puller, false, 0) return end

	local owned = state.owned and IsValid(state.weapon) and state.weapon:GetOwner() == puller
	local org = rag.organism or (IsValid(victim) and victim.organism)
	local pos = EntryWorldPos(data.entry, rag) or rag:WorldSpaceCenter()

	if org and org.LodgedEntities then
		table.RemoveByValue(org.LodgedEntities, data.entry)
	end
	STUCK_DATA[data.entry] = nil
	UnregisterStuck(rag, data.entry)

	data.heldBy = nil
	data.heldWeapon = nil
	data.converted = true

	if IsValid(victim) then
		local list = victim.HG_StuckMeleeEntries
		local removedFromList = false
		if list then
			removedFromList = table.RemoveByValue(list, data.entry) and true or false
			if removedFromList and #list == 0 then victim.HG_StuckMeleeEntries = nil end
		end

		if removedFromList then
			victim.HG_StuckMeleeCount = math.max((victim.HG_StuckMeleeCount or 1) - 1, 0)
		end

		-- If the entry was still in this player's list, it belongs to their
		-- current life even if a forced getup briefly stood them up. A corpse
		-- whose owner has already respawned has no entry in the new list and
		-- must not touch the new player's block/stun.
		if removedFromList and victim.HG_StuckMeleeCount == 0 then
			victim.HG_StuckMeleeBlock = nil
			local oldStun = victim.HG_StuckOldStun
			victim.HG_StuckOldStun = nil

			if victim:Alive() and victim.organism and (victim.organism.stun or 0) <= CurTime() + 1.5 then
				victim.organism.stun = oldStun or 0
			end

			if victim:Alive() then
				StuckContextThought(victim, "The blade came free. You can get up.",
					"free_" .. victim:EntIndex(), Color(180, 255, 180))
			end
		end
	end

	-- Same cloud as a cracked skull, emitted at the lodged blade itself.
	if hg.SpawnBloodCloud then
		pcall(hg.SpawnBloodCloud, pos + VectorRand(-4, 4), (data.normal or vector_up))
	end

	-- If this is a thrown weapon (shuriken/knife/spear) pull it with the same
	-- minigame instead of handing it back instantly.
	local tempHeld = state.tempHeld and true or false
	local genericWep = data.generic
	if tempHeld then
		-- The puller was handed the weapon for the minigame; they keep it.
	elseif genericWep then
		if isstring(data.wepClass) and data.wepClass ~= "" then
			GivePulledWeapon(puller, data.wepClass)
		else
			puller:GiveAmmo(1, "Arrow", true)
			puller:EmitSound("arrow_tear.wav", 55)
		end
	elseif owned then
		-- The attacker never lost the weapon; it stays in their hands.
		if IsValid(state.weapon) then
			puller:SelectWeapon(data.wepClass)
			if puller:GetActiveWeapon() ~= state.weapon then puller:SetActiveWeapon(state.weapon) end
		end
	else
		-- If this was a converted body, any stale held weapon must be gone
		-- before handing out a replacement.
		if IsValid(data.heldWeapon) and data.heldWeapon ~= state.weapon then
			ConsumeStuckWeapon(data.heldWeapon)
		end
		GivePulledWeapon(puller, data.wepClass)
	end

	if hg.send_organism and org then
		if IsValid(org.owner) then org.owner.fullsend = true end
		pcall(hg.send_organism, org)

		-- A second pass makes the fake ragdoll's cached organism pick up the
		-- removal too; otherwise a living victim's body can keep the model for
		-- one more network update.
		timer.Simple(0.1, function()
			if not org or not IsValid(org.owner) then return end
			org.owner.fullsend = true
			pcall(hg.send_organism, org)
		end)
	end
	EndPull(puller, true, 1)
end

EndPull = function(puller, success, code)
	local state = PULLS[puller]
	if not state then return end
	PULLS[puller] = nil

	if IsValid(state.weapon) then
		state.weapon:SetNWFloat("HG_StuckPullUntil", 0)
		state.weapon:SetNWEntity("HG_StuckPullTarget", NULL)
		state.weapon:SetNWString("HG_StuckPullBone", "")
		state.weapon:SetNWFloat("HG_StuckPullTug", 0)
		state.weapon:SetNWVector("HG_StuckPullOffsetPos", vector_origin)
		state.weapon:SetNWAngle("HG_StuckPullOffsetAng", angle_zero)
		state.weapon:SetNWVector("HG_StuckPullNormal", vector_up)
	end

	local data = STUCK_DATA[state.entry]

	-- A cancelled pull lets go of the weapon: it stays planted in the victim
	-- (the lodged render comes back, exactly like a thrown-in blade) and can
	-- be pulled again later. Successful pulls hand the weapon over instead
	-- (PullSuccess removes the entry and skips this branch).
	if not success and IsValid(state.weapon) and (state.owned or state.tempHeld) then
		pcall(puller.StripWeapon, puller, state.weapon:GetClass())
	end

	if not success and data and data.entry then
		data.entry.Held = nil
		data.heldBy = nil
		data.heldWeapon = nil
		data.converted = true

		local org = (IsValid(data.rag) and data.rag.organism)
			or (IsValid(data.victim) and data.victim.organism)
		if org then
			if IsValid(org.owner) then org.owner.fullsend = true end
			if hg.send_organism then pcall(hg.send_organism, org) end
			timer.Simple(0.1, function()
				if not org or not IsValid(org.owner) then return end
				org.owner.fullsend = true
				if hg.send_organism then pcall(hg.send_organism, org) end
			end)
		end
	end

	if IsValid(puller) then
		puller:SetNWEntity("HG_StuckPullTarget", NULL)
		puller:SetNWFloat("HG_StuckPullUntil", 0)
		puller:SetNWString("HG_StuckPullBone", "")
		puller:SetNWVector("HG_StuckPullOffsetPos", vector_origin)
		puller:SetNWAngle("HG_StuckPullOffsetAng", angle_zero)
		puller:SetNWVector("HG_StuckPullNormal", vector_up)
		puller:SetNWFloat("HG_StuckPullTug", 0)
		puller:SetNWString("HG_StuckPullWepClass", "")

		if state.forcedDuck then pcall(puller.ConCommand, puller, "-duck") end

		if state.owned then
			if IsValid(state.weapon) and state.weapon:GetOwner() == puller then
				puller:SelectWeapon(state.weapon:GetClass())
				if puller:GetActiveWeapon() ~= state.weapon then puller:SetActiveWeapon(state.weapon) end
			end
		elseif state.tempHeld then
			-- The pull slot was taken by the pulled weapon; hand the old one
			-- back unless the pull succeeded (then the pulled weapon is kept).
			if not success and IsValid(state.oldWep) and state.oldWep:GetOwner() == puller then
				puller:SelectWeapon(state.oldWep:GetClass())
			end
		elseif not success and IsValid(state.oldWep) and state.oldWep:GetOwner() == puller then
			puller:SelectWeapon(state.oldWep:GetClass())
		end

		net.Start("HG_StuckMeleeMinigame")
			net.WriteBool(false)
			net.WriteUInt(code or 0, 2)
		net.Send(puller)
	end
end

-- A pull is only valid on a body that is actually down. Standing players
-- (and ragdolls currently getting up or standing in ragdoll-combat mode) keep
-- their knife until they are knocked down or dead.
function hg.IsStandingBody(ent)
	if not IsValid(ent) then return false end

	local function gettingUp(ply)
		local start = tonumber(ply.gettingup)
		if start and start + 1.5 > CurTime() then return true end
		if ply.GetNWFloat and ((ply:GetNWFloat("InGetup", 0) or 0) > CurTime()
			or (ply:GetNWFloat("GetupBlend", 0) or 0) > CurTime()) then
			return true
		end
		return false
	end

	if ent:IsPlayer() then
		if not ent:Alive() then return false end
		if IsValid(ent.FakeRagdoll) then
			if gettingUp(ent) or (hg.RagdollCombatInUse and hg.RagdollCombatInUse(ent)) then return true end
			return false
		end
		return true
	end

	if ent:IsRagdoll() then
		local owner = hg.RagdollOwner and hg.RagdollOwner(ent) or nil
		if IsValid(owner) then
			if not owner:Alive() then return false end

			if gettingUp(owner) then return true end
			if hg.RagdollCombatInUse and hg.RagdollCombatInUse(owner) then return true end

			local org = owner.organism
			if org and (org.otrub or org.incapacitated) then return false end
			if IsValid(owner.FakeRagdoll) and owner.FakeRagdoll == ent then return false end
			return true
		end

		local org = ent.organism
		if org and org.alive == false then return false end
	end

	return false
end

StartPull = function(puller, entry)
	if not IsValid(puller) or not puller:Alive() or IsValid(puller.FakeRagdoll) then SDebug("StartPull blocked: invalid/fake puller") return end
	if not puller.HG_PulloutEnabled then SDebug("StartPull blocked: pullout disabled") return end
	if puller:InVehicle() then SDebug("StartPull blocked: in vehicle") return end
	if PULLS[puller] then SDebug("StartPull blocked: already pulling") return end
	if (LAST_TRY[puller] or 0) > CurTime() then SDebug("StartPull blocked: retry delay") return end

	local data = STUCK_DATA[entry]
	if not data then SDebug("StartPull blocked: no data") return end

	local victim = data.victim
	local rag = data.rag
	if not IsValid(rag) then SDebug("StartPull blocked: no rag") return end
	if hg.IsStandingBody and hg.IsStandingBody(rag) then
		SDebug("StartPull blocked: victim is standing")
		return
	end
	if puller:GetPos():DistToSqr(rag:WorldSpaceCenter()) > PULL_MAX_DIST * PULL_MAX_DIST then SDebug("StartPull blocked: too far") return end

	local held = data.heldBy
	local owned = false

	if IsValid(held) and not data.converted then
		if not held:Alive() or IsValid(held.FakeRagdoll) then
			-- The attacker has been knocked down; the weapon is now truly
			-- lodged and anyone can retrieve it.
			SDebug("StartPull converting: attacker down")
			ConvertStuckEntry(entry, data, true)
			held = nil
		elseif not IsValid(data.heldWeapon) or data.heldWeapon:GetOwner() ~= held
			or not held:HasWeapon(data.wepClass) then
			SDebug("StartPull converting: held weapon lost")
			ConvertStuckEntry(entry, data, true)
			held = nil
		elseif held ~= puller then
			SDebug("StartPull blocked: another player holds it")
			StuckContextThought(puller, "They still have a grip on it.", "held_by_other_" .. entry, Color(255, 210, 150))
			return
		else
			owned = true
			SDebug("StartPull owned weapon path")
		end
	elseif not IsValid(held) and not data.converted then
		ConvertStuckEntry(entry, data, true)
	end

	local oldWep = puller:GetActiveWeapon()
	local wasDucked = puller:Crouching()
	local token = (puller.HG_StuckPullToken or 0) + 1
	puller.HG_StuckPullToken = token

	-- Crouch in place. The old code teleported the puller to a spot near the
	-- wound (and re-aimed their body) to shorten the hand-IK reach. That snap
	-- moved the player and made the arms stretch while the render/camera caught
	-- up, so never change their position here. Stopping momentum is enough;
	-- SetupMove keeps them from walking and +duck below plays the normal crouch
	-- transition.
	puller:SetVelocity(vector_origin)

	PULLS[puller] = {
		token = token,
		entry = entry,
		victim = victim,
		rag = rag,
		endAt = CurTime() + PULL_TIME,
		oldWep = IsValid(oldWep) and oldWep or nil,
		weapon = owned and data.heldWeapon or nil,
		owned = owned,
		forcedDuck = not wasDucked,
		presses = 0,
	}

	LAST_TRY[puller] = CurTime() + PULL_RETRY_DELAY

	puller:SetNWEntity("HG_StuckPullTarget", rag)
	puller:SetNWString("HG_StuckPullBone", data.bone or "ValveBiped.Bip01_Spine2")
	puller:SetNWVector("HG_StuckPullOffsetPos", (data.entry and data.entry.OffsetPos) or vector_origin)
	puller:SetNWAngle("HG_StuckPullOffsetAng", (data.entry and data.entry.OffsetAng) or angle_zero)
	puller:SetNWVector("HG_StuckPullNormal", data.normal or vector_up)
	puller:SetNWString("HG_StuckPullWepClass", tostring(data.wepClass or ""))
	puller:SetNWFloat("HG_StuckPullTug", 0)
	-- Set the activation time last so a client never sees an active pull
	-- before the target/bone/offset data has replicated.
	puller:SetNWFloat("HG_StuckPullUntil", CurTime() + PULL_TIME)

	-- Regular crouch, held for the whole pull. This goes through +duck instead
	-- of forcing the crouched state directly so the entering-crouch animation
	-- plays normally.
	if not wasDucked then pcall(puller.ConCommand, puller, "+duck") end

	local heldVisualWep
	local storedPullWep = isstring(data.wepClass) and data.wepClass ~= ""
		and weapons.GetStored(data.wepClass) or nil
	local canGivePullCopy = storedPullWep and (storedPullWep.ismelee2 == true
		or tostring(storedPullWep.Base or "") == "weapon_melee")

	if owned and IsValid(data.heldWeapon) then
		local wep = data.heldWeapon
		heldVisualWep = wep
		wep:SetNWEntity("HG_StuckPullTarget", rag)
		wep:SetNWString("HG_StuckPullBone", data.bone or "ValveBiped.Bip01_Spine2")
		wep:SetNWFloat("HG_StuckPullTug", 0)
		wep:SetNWVector("HG_StuckPullOffsetPos", (data.entry and data.entry.OffsetPos) or vector_origin)
		wep:SetNWAngle("HG_StuckPullOffsetAng", (data.entry and data.entry.OffsetAng) or angle_zero)
		wep:SetNWVector("HG_StuckPullNormal", data.normal or vector_up)
		wep:SetNWFloat("HG_StuckPullUntil", CurTime() + PULL_TIME)
		puller:SelectWeapon(data.wepClass)
		if puller:GetActiveWeapon() ~= wep then puller:SetActiveWeapon(wep) end
	elseif canGivePullCopy then
		-- The puller was not holding the melee weapon. Give them a temporary pull
		-- copy so their active weapon/gesture state is correct; client-side it
		-- is drawn as the actual weapon held at the lodged transform while the
		-- separate lodged render is hidden. The weapon only becomes a physical
		-- object if the pull is cancelled. Covers stuck melee weapons and
		-- thrown weapons alike.
		local reuse = IsValid(puller:GetWeapon(data.wepClass))
		local wep = reuse and puller:GetWeapon(data.wepClass) or puller:Give(data.wepClass)
		if IsValid(wep) then
			heldVisualWep = wep
			wep:SetNWEntity("HG_StuckPullTarget", rag)
			wep:SetNWString("HG_StuckPullBone", data.bone or "ValveBiped.Bip01_Spine2")
			wep:SetNWFloat("HG_StuckPullTug", 0)
			wep:SetNWVector("HG_StuckPullOffsetPos", (data.entry and data.entry.OffsetPos) or vector_origin)
			wep:SetNWAngle("HG_StuckPullOffsetAng", (data.entry and data.entry.OffsetAng) or angle_zero)
			wep:SetNWVector("HG_StuckPullNormal", data.normal or vector_up)
			wep:SetNWFloat("HG_StuckPullUntil", CurTime() + PULL_TIME)

			PULLS[puller].tempHeld = true
			PULLS[puller].heldOwnCopy = reuse and true or nil
			PULLS[puller].weapon = wep

			puller:SelectWeapon(data.wepClass)
			if puller:GetActiveWeapon() ~= wep then puller:SetActiveWeapon(wep) end
		else
			local hands = puller:GetWeapon("weapon_hands_sh")
			if IsValid(hands) then puller:SelectWeapon("weapon_hands_sh") end
		end
	else
		local hands = puller:GetWeapon("weapon_hands_sh")
		if IsValid(hands) then puller:SelectWeapon("weapon_hands_sh") end
	end

	-- Draw the held melee copy at the lodged transform (weapon_melee uses
	-- ismelee2 for that base). Generic thrown pulls with no held weapon keep
	-- their lodged model visible instead, and the body does the tug gesture.
	local useHeldPullVisual = IsValid(heldVisualWep)
		and (heldVisualWep.ismelee2 == true or canGivePullCopy)

	if data.entry then
		-- Refresh the lodged model to the weapon's real visual model (for
		-- example Buck 120 -> WorldModelExchange instead of its generic
		-- WorldModel combat knife). This matters if the pull is cancelled and
		-- the blade stays lodged in the body.
		local wepDef = isstring(data.wepClass) and data.wepClass ~= "" and weapons.GetStored(data.wepClass) or nil
		local modelSource = IsValid(heldVisualWep) and heldVisualWep or wepDef
		if modelSource and modelSource.ResolveLodgedModel then
			local lodgedModel = modelSource:ResolveLodgedModel()
			if isstring(lodgedModel) and lodgedModel ~= "" and file.Exists(lodgedModel, "GAME") then
				data.entry.model = lodgedModel
			end
		end

		data.entry.Held = useHeldPullVisual

		local org = (IsValid(rag) and rag.organism) or (IsValid(victim) and victim.organism)
		if org then
			if IsValid(org.owner) then org.owner.fullsend = true end
			if hg.send_organism then pcall(hg.send_organism, org) end
			timer.Simple(0.1, function()
				if not org or not IsValid(org.owner) then return end
				org.owner.fullsend = true
				if hg.send_organism then pcall(hg.send_organism, org) end
			end)
		end
	end

	-- Generic thrown-weapon pulls have no held weapon to animate; give the
	-- body a one-shot tug gesture. Held-weapon pulls own their gesture
	-- client-side (held on the attack's impact frame).
	if data.generic then
		pcall(puller.AnimRestartGesture, puller, GESTURE_SLOT_ATTACK_AND_RELOAD, ACT_HL2MP_GESTURE_RANGE_ATTACK_SLAM, true)
	end

	net.Start("HG_StuckMeleeMinigame")
		net.WriteBool(true)
		net.WriteFloat(PULL_TIME)
		net.WriteEntity(IsValid(victim) and victim or rag)
		net.WriteString(data.wepName or "weapon")
	net.Send(puller)

	StuckThought(puller, "start")
end

-- Turn a thrown weapon (shuriken, throwing knife, spear, etc.) into the same
-- E-press pull minigame. The projectile itself stays in organism.LodgedEntities
-- and is removed on success.
function hg.TryStartLodgedPull(puller, ent)
	if not IsValid(puller) or not IsValid(ent) then return false end
	if not puller.HG_PulloutEnabled then return false end
	if PULLS[puller] then return false end
	if hg.IsStandingBody and hg.IsStandingBody(ent) then return false end

	local rag = ent
	if ent:IsPlayer() and IsValid(ent.FakeRagdoll) then rag = ent.FakeRagdoll end
	local org = rag.organism or ent.organism
	if not org or not org.LodgedEntities then return false end

	local settings
	for i = #org.LodgedEntities, 1, -1 do
		local s = org.LodgedEntities[i]
		if istable(s) and not s.StuckMelee and not s.CrossbowBolt and not s.GlassShard then
			local glass = (isstring(s.takeent) and string.find(s.takeent, "glass", 1, true))
				or (isstring(s.model) and string.find(s.model, "glass", 1, true))
			if not glass then
				settings = s
				break
			end
		end
	end
	if not settings then return false end

	local boneName = settings.LodgedBone or "ValveBiped.Bip01_Spine2"
	if not settings.LodgedBone and settings.PhysBoneID and rag.TranslatePhysBoneToBone then
		local bone = rag:TranslatePhysBoneToBone(settings.PhysBoneID)
		if bone and bone >= 0 then boneName = rag:GetBoneName(bone) end
	end
	settings.LodgedBone = boneName

	local victim = (hg.RagdollOwner and hg.RagdollOwner(rag)) or (rag:IsPlayer() and rag) or nil
	local class = settings.takeent
	local stored = isstring(class) and weapons.GetStored(class) or nil
	local normal = settings.OffsetAng and settings.OffsetAng:Forward() or vector_up

	local data = {
		entry = settings,
		victim = victim,
		rag = rag,
		heldBy = nil,
		heldWeapon = nil,
		converted = true,
		generic = true,
		wepClass = class,
		wepName = stored and stored.PrintName or (class or "thrown weapon"),
		bone = boneName,
		normal = normal,
		hitPos = EntryWorldPos(settings, rag),
	}

	STUCK_DATA[settings] = data
	RegisterStuck(rag, settings)
	StartPull(puller, settings)

	return PULLS[puller] ~= nil
end

net.Receive("HG_StuckMeleePull", function(_, ply)
	local state = PULLS[ply]
	if not state then return end
	if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then EndPull(ply, false, 0) return end
	if CurTime() > state.endAt then EndPull(ply, false, 2) return end

	-- 0.4 s between counted pulls, matching the tug animation and the
	-- minigame's forced rhythm.
	local now = CurTime()
	if (state.lastPress or 0) + 0.4 > now then return end
	state.lastPress = now

	local data = STUCK_DATA[state.entry]
	if not data then EndPull(ply, false, 0) return end
	if state.owned or state.tempHeld then
		if not IsValid(state.weapon) or state.weapon:GetOwner() ~= ply then
			if state.owned then
				ConvertStuckEntry(state.entry, data, true)
			end
			EndPull(ply, false, 0)
			return
		end
		state.weapon:SetNWFloat("HG_StuckPullTug", now + 0.4)
	end
	-- Also mirror the tug onto the puller. Generic thrown-weapon pulls have no
	-- held weapon, and the client pose reads the player's value in that case.
	ply:SetNWFloat("HG_StuckPullTug", now + 0.4)

	local rag = data.rag
	if not IsValid(rag) then EndPull(ply, false, 0) return end
	if ply:GetPos():DistToSqr(rag:WorldSpaceCenter()) > PULL_MAX_DIST * PULL_MAX_DIST then
		EndPull(ply, false, 0)
		return
	end

	state.presses = state.presses + 1

	local pos = EntryWorldPos(data.entry, rag) or rag:WorldSpaceCenter()

	if #PULL_SOUNDS > 0 then
		net.Start("HG_StuckMeleeSound")
			net.WriteString(PULL_SOUNDS[math.random(#PULL_SOUNDS)])
			net.WriteVector(pos)
		net.Broadcast()
	end

	-- Visual jiggle on the lodged model (consumed by ProjectilesDraw).
	rag:SetNWFloat("HG_StuckJiggle", CurTime() + 0.4)

	local physBone = data.entry.PhysBoneID
	if (not physBone or physBone <= 0) and data.bone and rag.LookupBone then
		local bone = rag:LookupBone(data.bone)
		if bone then physBone = rag:TranslateBoneToPhysBone(bone) end
	end
	local phys = physBone and rag:GetPhysicsObjectNum(physBone)
	if IsValid(phys) then
		phys:Wake()
		phys:ApplyForceCenter((data.normal or vector_up) * 45 + vector_up * 8)
		phys:AddAngleVelocity(VectorRand(-35, 35))
	end

	-- The wound bleeds more with every tug. If the victim has already
	-- respawned, the old corpse is still the thing being pulled, not the new
	-- player body.
	local livingBody = IsValid(state.victim) and state.victim:Alive()
		and (state.victim.FakeRagdoll == rag or state.victim == rag)
	local woundEnt = livingBody and state.victim or rag
	local org = woundEnt.organism
	if org and hg.organism and hg.organism.AddWoundManual then
		pcall(hg.organism.AddWoundManual, woundEnt, 30, vector_origin, AngleRand(-180, 180),
			data.bone, CurTime() + math.Rand(0, 2))
		org.bleed = (org.bleed or 0) + 4
	end

	if IsValid(ply) then
		-- The client pull pose owns this gesture slot and holds it at the late
		-- attack stage for the whole minigame. Restarting it here snapped the
		-- torso back to the start of the clip on every E press; the tug itself
		-- is already carried by HG_StuckPullTug.
		ply:ViewPunch(Angle(math.Rand(-3, 3), math.Rand(-3, 3), 0))
	end

	if state.presses == 1 or state.presses % 3 == 0 then
		StuckThought(ply, "pull")
	end

	if math.random() < cvPullChance:GetFloat() then
		PullSuccess(ply, state)
	end
end)

-- Start the minigame by looking at a body with a lodged weapon and pressing E.
hook.Add("Player Think", "HG_StuckMeleeStart", function(ply)
	if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return end
	local stale = PULLS[ply]
	if stale and (stale.endAt or 0) < CurTime() then EndPull(ply, false, 0) end
	if PULLS[ply] then return end
	if (LAST_TRY[ply] or 0) > CurTime() then return end
	if not ply:KeyPressed(IN_USE) then return end

	local trace = hg.eyeTrace(ply, PULL_START_RANGE)
	if not trace then return end

	local traceEnt = (trace.Hit and IsValid(trace.Entity)) and trace.Entity or nil
	if cvDebug:GetBool() then
		print(string.format("[stuck melee] E start trace entity=%s class=%s hit=%s",
			tostring(trace.Entity), traceEnt and traceEnt:GetClass() or "?", tostring(trace.Hit)))
	end

	local entries = traceEnt and STUCK_BY_RAG[traceEnt] or nil
	if traceEnt and (not entries or not next(entries)) then
		local owner = RagOwner(traceEnt)
		if IsValid(owner) then
			local rag = owner:GetNWEntity("RagdollDeath")
			if not IsValid(rag) then rag = owner.FakeRagdoll end
			if IsValid(rag) then entries = STUCK_BY_RAG[rag] end
		end
	end

	-- If the trace landed on a player entity or a hitbox that is not the
	-- registered ragdoll key, find the nearest stuck body in front instead of
	-- silently doing nothing.
	if not entries or not next(entries) then
		local hitPos = trace.HitPos or ((trace.StartPos or ply:EyePos()) + ply:GetAimVector() * PULL_START_RANGE)
		local aim = ply:GetAimVector()
		local best, bestDist
		for entry, data in pairs(STUCK_DATA) do
			if IsValid(data.rag) and (data.heldBy == ply or data.converted or not IsValid(data.heldBy)) then
				local pos = EntryWorldPos(entry, data.rag) or data.rag:WorldSpaceCenter()
				local to = pos - ply:EyePos()
				local dist = to:LengthSqr()
				if dist < PULL_MAX_DIST * PULL_MAX_DIST and to:GetNormalized():Dot(aim) > 0.35 then
					local d = pos:DistToSqr(hitPos)
					if not bestDist or d < bestDist then
						best = entry
						bestDist = d
					end
				end
			end
		end
		if best then
			if cvDebug:GetBool() then print("[stuck melee] E start fallback entry=" .. tostring(best)) end
			StartPull(ply, best)
		elseif cvDebug:GetBool() then
			print("[stuck melee] E start: no stuck entry in front")
		end
		return
	end

	local bestEntry, bestDist
	for entry in pairs(entries) do
		local data = STUCK_DATA[entry]
		if data and IsValid(data.rag) then
			local pos = EntryWorldPos(entry, data.rag) or data.rag:WorldSpaceCenter()
			local dist = pos:DistToSqr(trace.HitPos)
			if not bestDist or dist < bestDist then
				bestEntry = entry
				bestDist = dist
			end
		end
	end

	if bestEntry then StartPull(ply, bestEntry) end
end)

-- Keep the victim down and keep corpse/fake-ragdoll links up to date.
hook.Add("Think", "HG_StuckMeleeThink", function()
	local now = CurTime()

	for puller, state in pairs(PULLS) do
		if not IsValid(puller) or not puller:Alive() or IsValid(puller.FakeRagdoll) then
			EndPull(puller, false, 0)
		elseif puller:InVehicle() then
			EndPull(puller, false, 0)
		elseif now > state.endAt then
			EndPull(puller, false, 2)
		else
			if not puller:Crouching() then
				pcall(puller.ConCommand, puller, "+duck")
			end

			local data = STUCK_DATA[state.entry]
			if (state.owned or state.tempHeld)
				and (not IsValid(state.weapon) or state.weapon:GetOwner() ~= puller) then
				if state.owned then
					ConvertStuckEntry(state.entry, data, true)
				end
				EndPull(puller, false, 0)
			else
				-- Keep the pulled weapon in the puller's hands for the whole
				-- minigame; switching slots must not turn the pull into a
				-- bare-handed animation.
				if (state.owned or state.tempHeld) and IsValid(state.weapon) then
					if puller:GetActiveWeapon() ~= state.weapon then
						puller:SelectWeapon(state.weapon:GetClass())
						if puller:GetActiveWeapon() ~= state.weapon then
							puller:SetActiveWeapon(state.weapon)
						end
					end
				else
					local hands = puller:GetWeapon("weapon_hands_sh")
					if IsValid(hands) and puller:GetActiveWeapon() ~= hands then
						puller:SelectWeapon("weapon_hands_sh")
					end
				end

				local rag = data and data.rag
				if not IsValid(rag) then
					EndPull(puller, false, 0)
				else
					if state.rag ~= rag then
						state.rag = rag
						puller:SetNWEntity("HG_StuckPullTarget", rag)
					end

					if IsValid(rag) then
						if puller:GetPos():DistToSqr(rag:WorldSpaceCenter()) > PULL_MAX_DIST * PULL_MAX_DIST then
							EndPull(puller, false, 0)
						else
							-- Keep the pull alive but never rotate the puller; the
							-- player crouches in place and keeps their view/body
							-- orientation. The hand IK targets the wound in world
							-- space, so forcing yaw here only snapped the camera and
							-- contributed to the stretched arms.
							puller:SetNWFloat("HG_StuckPullUntil", now + 0.6)
						end
					end
				end
			end
		end
	end

	-- Safety net: if an EndPull path errored after clearing PULLS but before
	-- clearing the puller's network vars, the client HUD (and movement lock)
	-- would keep acting like a pull is active. No PULLS entry means no pull.
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and not PULLS[ply] then
			local untilT = ply.GetNWFloat and (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) or 0
			if untilT > now then
				ply:SetNWEntity("HG_StuckPullTarget", NULL)
				ply:SetNWFloat("HG_StuckPullUntil", 0)
				ply:SetNWString("HG_StuckPullBone", "")
				ply:SetNWVector("HG_StuckPullOffsetPos", vector_origin)
				ply:SetNWAngle("HG_StuckPullOffsetAng", angle_zero)
				ply:SetNWVector("HG_StuckPullNormal", vector_up)
				ply:SetNWFloat("HG_StuckPullTug", 0)
				ply:SetNWString("HG_StuckPullWepClass", "")

				for _, wep in ipairs(ply:GetWeapons()) do
					if IsValid(wep) and wep.GetNWFloat
						and (wep:GetNWFloat("HG_StuckPullUntil", 0) or 0) > now then
						wep:SetNWEntity("HG_StuckPullTarget", NULL)
						wep:SetNWFloat("HG_StuckPullUntil", 0)
						wep:SetNWString("HG_StuckPullBone", "")
						wep:SetNWFloat("HG_StuckPullTug", 0)
						wep:SetNWVector("HG_StuckPullOffsetPos", vector_origin)
						wep:SetNWAngle("HG_StuckPullOffsetAng", angle_zero)
						wep:SetNWVector("HG_StuckPullNormal", vector_up)
					end
				end

				net.Start("HG_StuckMeleeMinigame")
					net.WriteBool(false)
					net.WriteUInt(0, 2)
				net.Send(ply)
			end
		end
	end

	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply.HG_StuckMeleeBlock then
			if not ply:Alive() or (ply.HG_StuckMeleeCount or 0) <= 0 then
				ply.HG_StuckMeleeBlock = nil
			else
				local org = ply.organism
				if org then org.stun = math.max(org.stun or 0, now + 1) end

				if not IsValid(ply.FakeRagdoll) and hg.Fake and (ply.HG_StuckRefake or 0) < now then
					ply.HG_StuckRefake = now + 0.5
					pcall(hg.Fake, ply, nil, nil, true)
				end

				local rag = ply.FakeRagdoll
				if IsValid(rag) then
					for _, entry in ipairs(ply.HG_StuckMeleeEntries or {}) do
						local data = STUCK_DATA[entry]
						if data and data.rag ~= rag then
							UnregisterStuck(data.rag, entry)
							data.rag = rag
							RegisterStuck(rag, entry)
						end
					end
				end
			end
		end
	end

	-- A held weapon is only converted into a body-lodged weapon when its
	-- attacker drops it or is knocked down. Keep the held body in sync even if
	-- a drop/fake path misses its dedicated hook.
	for entry, data in pairs(STUCK_DATA) do
		if not data.converted and IsValid(data.heldBy) then
			local held = data.heldBy
			local wep = data.heldWeapon
			if not held:Alive() or IsValid(held.FakeRagdoll)
				or not IsValid(wep) or wep:GetOwner() ~= held
				or not held:HasWeapon(data.wepClass) then
				ConvertStuckEntry(entry, data, true)
			end
		elseif not data.converted then
			ConvertStuckEntry(entry, data, true)
		end

		-- A converted (free lodged) blade is only hidden while an active pull
		-- is drawing the held copy. If a pull ended through an error path and
		-- left Held set, restore the lodged model instead of leaving the body
		-- with an invisible weapon.
		if data.converted and data.entry and data.entry.Held then
			local activePull = false
			for _, pullState in pairs(PULLS) do
				if pullState.entry == entry then
					activePull = true
					break
				end
			end
			if not activePull then
				data.entry.Held = nil
				local org = (IsValid(data.rag) and data.rag.organism)
					or (IsValid(data.victim) and data.victim.organism)
				if org then
					if IsValid(org.owner) then org.owner.fullsend = true end
					if hg.send_organism then pcall(hg.send_organism, org) end
				end
			end
		end
	end
end)

-- Lock the puller in place and crouched for the whole minigame. Prediction is
-- also locked client-side in cl_stuck_melee.lua.
hook.Add("SetupMove", "HG_StuckPullMoveLock", function(ply, mv, cmd)
	if not IsValid(ply) or not PULLS[ply] then return end

	mv:SetForwardSpeed(0)
	mv:SetSideSpeed(0)
	mv:SetUpSpeed(0)
	mv:SetMaxClientSpeed(0)
	mv:SetMaxSpeed(0)

	local buttons = bit.band(mv:GetButtons(),
		bit.bnot(bit.bor(IN_JUMP, IN_ATTACK, IN_ATTACK2)))
	buttons = bit.bor(buttons, IN_DUCK)
	mv:SetButtons(buttons)
end)

-- Block every normal getup route while a weapon is still buried in the body.
hook.Add("Should Fake Up", "HG_StuckMeleeBlock", function(ply)
	if IsValid(ply) and ply.HG_StuckMeleeBlock then return false end
end)

hook.Add("CanControlFake", "HG_StuckMeleeBlock", function(ply)
	if IsValid(ply) and ply.HG_StuckMeleeBlock then return false end
end)

-- Any damage interrupts the pull. The weapon stays in the victim.
hook.Add("EntityTakeDamage", "HG_StuckMeleeInterrupt", function(target, dmginfo)
	if not IsValid(target) or not dmginfo or dmginfo:GetDamage() <= 0 then return end

	local puller = target:IsPlayer() and target or (hg.RagdollOwner and hg.RagdollOwner(target))
	if IsValid(puller) and PULLS[puller] then
		EndPull(puller, false, 0)
	end
end)

-- If the attacker is knocked down, the held weapon becomes a lodged weapon.
hook.Add("Fake", "HG_StuckMeleeHeldConvert", function(ply)
	if not IsValid(ply) then return end
	for entry, data in pairs(STUCK_DATA) do
		if data.heldBy == ply and not data.converted then
			ConvertStuckEntry(entry, data, true)
		end
	end
end)

-- Dropping the stuck weapon converts it too; remove the dropped world weapon
-- so it cannot be picked up as a duplicate while the body still holds it.
hook.Add("PlayerDroppedWeapon", "HG_StuckMeleeDropConvert", function(ply, wep)
	if not IsValid(ply) then return end
	for entry, data in pairs(STUCK_DATA) do
		if data.heldBy == ply and not data.converted
			and (data.heldWeapon == wep
				or (not IsValid(data.heldWeapon) and IsValid(wep) and data.wepClass == wep:GetClass())) then
			ConvertStuckEntry(entry, data, true)
			if IsValid(wep) then ConsumeStuckWeapon(wep) end
		end
	end
end)

hook.Add("PlayerDeath", "HG_StuckMeleeCorpse", function(ply)
	if not IsValid(ply) then return end

	for entry, data in pairs(STUCK_DATA) do
		if data.heldBy == ply and not data.converted then
			ConvertStuckEntry(entry, data, true)
		end
	end

	local entries = ply.HG_StuckMeleeEntries
	if not entries or #entries == 0 then return end

	local corpse = ply:GetNWEntity("RagdollDeath")
	if not IsValid(corpse) then corpse = ply.FakeRagdoll end
	if not IsValid(corpse) then return end

	for _, entry in ipairs(entries) do
		local data = STUCK_DATA[entry]
		if data then
			UnregisterStuck(data.rag, entry)
			data.rag = corpse
			data.dead = true
			RegisterStuck(corpse, entry)
		end
	end

	corpse.HG_StuckMeleeEntries = entries

	for puller, state in pairs(PULLS) do
		if state.victim == ply then
			state.rag = corpse
			puller:SetNWEntity("HG_StuckPullTarget", corpse)
		end
	end
end)

hook.Add("PlayerSpawn", "HG_StuckMeleeSpawn", function(ply)
	if not IsValid(ply) then return end
	-- hg.FakeUp uses the normal Spawn path. A forced getup must not wipe the
	-- lodged-weapon state; the next Think puts the victim straight back down.
	if OverrideSpawn or ply.hg_fake_exiting then return end

	if PULLS[ply] then EndPull(ply, false, 0) end

	ply.HG_StuckMeleeBlock = nil
	ply.HG_StuckMeleeEntries = nil
	ply.HG_StuckMeleeCount = 0
	ply.HG_StuckOldStun = nil
	ply.HG_StuckRefake = nil
end)

hook.Add("PlayerDisconnected", "HG_StuckMeleeDisconnect", function(ply)
	for entry, data in pairs(STUCK_DATA) do
		if data.heldBy == ply and not data.converted then
			ConvertStuckEntry(entry, data, true)
		end
	end

	if PULLS[ply] then EndPull(ply, false, 0) end
	LAST_TRY[ply] = nil
end)

hook.Add("ZB_PreRoundStart", "HG_StuckMeleeCleanup", function()
	for puller in pairs(PULLS) do
		EndPull(puller, false, 0)
	end

	STUCK_DATA = {}
	STUCK_BY_RAG = {}
	LAST_TRY = {}
end)

-- Debug helper: look at a player/ragdoll and force the next stab to lodge.
-- The real roll stays at the weapon-based chances above.
concommand.Add("hg_stuckmelee_test", function(ply)
	if not IsValid(ply) or not ply:Alive() or not ply:IsPlayer() then return end

	local trace = hg.eyeTrace(ply, 200)
	if not trace or not trace.Hit or not IsValid(trace.Entity) then
		ply:ChatPrint("[stuck melee] look at a player or ragdoll first.")
		return
	end

	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) or not wep.ismelee then
		wep = ply:GetWeapon("weapon_melee")
		if not IsValid(wep) then wep = ply:Give("weapon_melee") end
	end
	if not IsValid(wep) then return end

	wep.DamageType = DMG_SLASH
	wep.AnimList = table.Copy(wep.AnimList or {})
	wep.AnimList["attack"] = "stab"
	wep.StuckChance = 1
	wep.HG_StuckRollToken = nil

	local ok, err = pcall(hg.TryStickMelee, ply, trace.Entity, wep, {
		HitPos = trace.HitPos,
		HitGroup = trace.HitGroup,
		Normal = trace.Normal,
		PhysicsBone = trace.PhysicsBone,
	}, false, 10)

	if not ok then
		ply:ChatPrint("[stuck melee] test failed: " .. tostring(err))
		return
	end

	ply:ChatPrint("[stuck melee] test stick attempted.")
end)

-- Debug helper: force the nearest stuck body in front into the pull minigame.
concommand.Add("hg_stuckmelee_pull", function(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	local aim = ply:GetAimVector()
	local best, bestDist
	for entry, data in pairs(STUCK_DATA) do
		if IsValid(data.rag) and (data.heldBy == ply or data.converted or not IsValid(data.heldBy)) then
			local pos = EntryWorldPos(entry, data.rag) or data.rag:WorldSpaceCenter()
			local to = pos - ply:EyePos()
			local d = to:LengthSqr()
			if d < PULL_MAX_DIST * PULL_MAX_DIST and to:GetNormalized():Dot(aim) > 0.2 then
				if not bestDist or d < bestDist then best = entry bestDist = d end
			end
		end
	end
	if best then StartPull(ply, best) else ply:ChatPrint("[stuck melee] no stuck body in range") end
end)

concommand.Add("hg_stuckmelee_info", function(ply)
	if not IsValid(ply) then return end
	local n = 0
	for entry, data in pairs(STUCK_DATA) do
		if data.heldBy == ply or data.victim == ply then
			n = n + 1
			ply:ChatPrint(string.format("[stuck melee] entry %s heldBy=%s heldWeapon=%s converted=%s rag=%s",
				tostring(entry), tostring(data.heldBy), tostring(data.heldWeapon), tostring(data.converted), tostring(data.rag)))
		end
	end
	ply:ChatPrint("[stuck melee] entries for you: " .. n .. " pulling=" .. tostring(PULLS[ply] ~= nil))
end)

print("[stuck melee] lodged melee + pull minigame loaded")

timer.Create("HG_StuckMeleeHousekeeping", 60, 0, function()
	for entry, data in pairs(STUCK_DATA) do
		if not IsValid(data.victim) and not IsValid(data.rag) then
			UnregisterStuck(data.rag, entry)
			STUCK_DATA[entry] = nil
		end
	end

	for rag in pairs(STUCK_BY_RAG) do
		if not IsValid(rag) then STUCK_BY_RAG[rag] = nil end
	end
end)
