WWE = WWE or {}
WWE.moves = WWE.moves or {}
WWE.Config = WWE.Config or {}
WWE.Config.Reach = 100
WWE.Config.Hull = 16

-- Fallback durations for the supplied okd_anim.mdl animation descriptors.
-- These are used when SequenceDuration cannot derive a duration from the
-- player model after DynaBase has merged the animation extension.
WWE.SequenceDurations = {
	["okada_rainmaker_one.smd"] = 4.3,
	["okada_rainmaker_zero.smd"] = 4.3,
	["powerbomb_one"] = 4.9,
	["powerbomb_zero"] = 4.9,
	["dragonsuplex_one"] = 6.567,
	["dragonsuplex_zero"] = 6.567,
	["tacklecounter_zero"] = 8.7,
	["tacklecounter_one"] = 8.7,
	["possum_zero"] = 6.7,
	["possum_one"] = 6.7,
	["giantswing_zero"] = 5.85,
	["giantswing_one"] = 5.85,
	["blackmass_zero"] = 2.85,
	["blackmass_one"] = 2.85,
	["fencechokeslam_zero"] = 3.517,
	["fencechokeslam_one"] = 3.517,
}

local ENTITY = FindMetaTable("Entity")
ENTITY.RealGetVelocity = ENTITY.RealGetVelocity or ENTITY.GetVelocity
function ENTITY:GetVelocity()
	return self.WWE_FakeVel or ENTITY.RealGetVelocity(self)
end

function WWE.ResolvePlayer(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	local owner = hg.RagdollOwner(ent)
	if IsValid(owner) and owner:IsPlayer() then return owner end
	return nil
end

function WWE.GetSequence(ent, sequenceName)
	if not IsValid(ent) or not isstring(sequenceName) then return nil, 0 end

	local id = ent:LookupSequence(sequenceName)
	if not id or id < 0 then return nil, 0 end

	local duration = ent:SequenceDuration(id)
	if not duration or duration <= 0 then
		duration = WWE.SequenceDurations[sequenceName] or 0
	end

	return id, duration
end

function WWE.CanGrapple(ply)
	return IsValid(ply) and ply:IsPlayer() and ply:Alive()
end

function WWE.IsGrounded(ply)
	if not IsValid(ply) or not ply:Alive() then return false end
	local character = hg.GetCurrentCharacter(ply)
	return IsValid(character) and character:IsRagdoll() and not WWE.OverVoid(ply)
end

function WWE.IsStanding(ply)
	if not IsValid(ply) or not ply:Alive() then return false end
	local character = hg.GetCurrentCharacter(ply)
	return IsValid(character) and not character:IsRagdoll()
end

function WWE.OverVoid(ply)
	if not IsValid(ply) then return false end

	local character = hg.GetCurrentCharacter(ply)
	if not IsValid(character) then return false end

	local pelvis = character:LookupBone("ValveBiped.Bip01_Pelvis") or 0
	local bp = character:GetBonePosition(pelvis)
	if not bp then return false end

	local plyz = ply:GetPos().z
	local tr = util.TraceLine({
		start = Vector(bp.x, bp.y, plyz + 24),
		endpos = Vector(bp.x, bp.y, plyz - 24),
		mask = MASK_SOLID,
		filter = function(ent)
			if not IsValid(ent) then return false end
			return not ent:IsPlayer() and ent:GetClass() ~= "prop_ragdoll"
		end,
	})

	return not tr.Hit
end

function WWE.FindTarget(ply, reach, hull)
	if not IsValid(ply) then return nil end

	reach = reach or WWE.Config.Reach
	hull = hull or WWE.Config.Hull

	local eyePos = ply:EyePos()
	local rad = Vector(hull, hull, hull)
	local tr = util.TraceHull({
		start = eyePos,
		endpos = eyePos + ply:GetAimVector() * reach,
		filter = { ply, hg.GetCurrentCharacter(ply) },
		mins = -rad,
		maxs = rad,
		mask = MASK_SHOT,
	})

	return WWE.ResolvePlayer(tr.Entity)
end

function WWE.AnimateRagdoll(rag, model, seq, opts)
	if not IsValid(rag) then return nil end

	local anm = ents.Create("wwe_ragdoll_anim")
	if not IsValid(anm) then return nil end

	anm:Spawn()
	local ok = anm.Setup and anm:Setup(rag, model, seq, opts)
	if not ok then
		if IsValid(anm) then anm:Remove() end
		return nil
	end

	rag.AnimModule = anm
	return anm
end

hook.Add("Should Fake Up", "WWE-HoldDown", function(ply)
	if (ply.WWE_HoldDownUntil or 0) > CurTime() then return false end
end)

hook.Add("PlayerSpawn", "WWE-Reset", function(ply)
	ply.WWE_HoldDownUntil = nil
	ply.WWE_Cooldowns = nil
	ply:SetNWFloat("WWE_AnimUntil", 0)
end)

hook.Add("PlayerDeath", "WWE-Reset", function(ply)
	ply.WWE_HoldDownUntil = nil
	ply:SetNWFloat("WWE_AnimUntil", 0)
end)

hook.Add("Player Getup", "WWE-Reset", function(ply)
	ply.WWE_HoldDownUntil = nil
	ply:SetNWFloat("WWE_AnimUntil", 0)
end)

function WWE.RagdollDown(ply, model, seq, duration, opts)
	if not IsValid(ply) or not ply:Alive() then return nil end
	if (ply.WWE_HoldDownUntil or 0) > CurTime() then return nil end

	local _, sequenceDuration = WWE.GetSequence(ply, seq)
	if not sequenceDuration or sequenceDuration <= 0 then return nil end

	duration = duration or sequenceDuration
	if duration <= 0 then duration = sequenceDuration end

	if IsValid(ply.GetupAnim) and hg.CancelGetup then
		hg.CancelGetup(ply)
	end

	local rag = ply.FakeRagdoll
	if not IsValid(rag) then
		hg.Fake(ply)
		rag = ply.FakeRagdoll
	end
	if not IsValid(rag) then return nil end

	if IsValid(rag.AnimModule) then
		rag.AnimModule:Remove()
		rag.AnimModule = nil
	end

	opts = opts or {}
	opts.cycleEnd = opts.cycleEnd or math.Clamp(duration / sequenceDuration, 0.01, 1)

	ply.WWE_HoldDownUntil = CurTime() + duration
	ply:SetNWFloat("WWE_AnimUntil", ply.WWE_HoldDownUntil)
	rag.WWE_FakeVel = nil

	local anm = WWE.AnimateRagdoll(rag, model, seq, opts)
	if not IsValid(anm) then
		ply.WWE_HoldDownUntil = nil
		ply:SetNWFloat("WWE_AnimUntil", 0)
		return nil
	end

	return rag
end

function WWE.StandUp(ply)
	if not IsValid(ply) then return end

	if hg.CancelGetup and IsValid(ply.GetupAnim) then
		hg.CancelGetup(ply)
	end

	ply.WWE_HoldDownUntil = nil
	ply:SetNWFloat("WWE_AnimUntil", 0)

	local rag = ply.FakeRagdoll
	if IsValid(rag) then
		if IsValid(rag.AnimModule) then rag.AnimModule:Remove() end
		rag.AnimModule = nil
		rag.WWE_FakeVel = nil
	end

	if not IsValid(rag) or not ply:Alive() then return end

	-- Stand up with the get-up animation (sv_getup.lua) when the body is
	-- lying on the ground; otherwise fall back to the normal fake exit.
	if hg.PlayGetupAnim then
		local ok, started = pcall(hg.PlayGetupAnim, ply, true, true)
		if ok and started then return end
	end

	if not hg.FakeUp(ply, true) then
		hg.FakeUp(ply, true, true)
	end
end

function WWE.RegisterMove(name, def)
	def = def or {}
	def.name = name
	WWE.moves[name] = def
end

function WWE.RunMove(ply, name)
	local move = WWE.moves[name]
	if not move then return false end
	if not WWE.CanGrapple(ply) then return false end
	if move.Condition and not move.Condition(ply) then return false end

	ply.WWE_Cooldowns = ply.WWE_Cooldowns or {}
	if (ply.WWE_Cooldowns[name] or 0) > CurTime() then return false end

	local finder = move.FindTarget or WWE.FindTarget
	local target = finder(ply)
	if not IsValid(target) or target == ply then return false end
	if hg.GetCurrentCharacter(target):IsRagdoll() then return false end
	if not WWE.CanGrapple(target) then return false end
	if not move.Execute then return false end

	if move.Execute(ply, target) == false then return false end

	ply.WWE_Cooldowns[name] = CurTime() + (move.Cooldown or 1)
	return true
end

function WWE.PlayRandom(ply)
	if not IsValid(ply) then return false end

	local valid = {}
	for name, move in pairs(WWE.moves) do
		if move and WWE.CanGrapple(ply) and (not move.Condition or move.Condition(ply)) then
			table.insert(valid, name)
		end
	end

	if #valid == 0 then return false end
	return WWE.RunMove(ply, valid[math.random(#valid)])
end

local function InWWEAllowedRound()
	return (zb and zb.CROUND == "event") or engine.ActiveGamemode() == "sandbox"
end

concommand.Add("wwe_move", function(ply, cmd, args)
	if not IsValid(ply) then return end
	if not InWWEAllowedRound() and not ply:IsAdmin() then
		ply:ChatPrint("Not in an event round | Not in sandbox")
		return
	end

	local name = args[1]
	if not name or name == "" then
		WWE.PlayRandom(ply)
		return
	end

	if not WWE.moves[name] then
		ply:ChatPrint("[WWE] Unknown move: " .. name)
		return
	end

	WWE.RunMove(ply, name)
end)

concommand.Add("wwe_taunt", function(ply, cmd, args)
	if not IsValid(ply) then return end

	local eventRound = zb and zb.CROUND == "event"
	if not eventRound and not ply:IsAdmin() then
		ply:ChatPrint("damn something's wrong")
		return
	end

	local name = args[1]
	if not name or name == "" then
		ply:ChatPrint("[WWE] Usage: wwe_taunt <taunt>")
		return
	end

	local sequence = ply:LookupSequence(name)
	if not sequence or sequence < 0 then
		ply:ChatPrint("[WWE] Unknown sequence: " .. name)
		return
	end

	if hg.GetCurrentCharacter(ply):IsRagdoll() then return end
	if not ply:IsOnGround() then return end

	ply:PlayCustomAnims(name, true, nil, true)
end)

local mods = file.Find("wwe_matchup/modules/*.lua", "LUA")
for _, module in ipairs(mods) do
	include("wwe_matchup/modules/" .. module)
	print("[WWE Matchup] loaded move module: " .. module)
end
