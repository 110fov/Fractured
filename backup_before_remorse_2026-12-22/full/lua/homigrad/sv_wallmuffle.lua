--[[ Sound occlusion (server side)
	Sounds from people and objects that are behind a wall for a listener get muffled (DSP low-pass,
	quieter, slightly lower pitch) for that listener only. Everyone with a clear line keeps the normal sound.
	The server re-emits the sound twice with two recipient filters, client side sounds are handled in cl_wallmuffle.lua.
	hg_muffle 0 to disable, hg_muffle_dsp to pick the DSP preset used for the muffle.
]]

local hg_muffle = ConVarExists("hg_muffle") and GetConVar("hg_muffle") or CreateConVar("hg_muffle", "1", {FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY}, "Muffle sounds that come from behind walls", 0, 1)
local hg_muffle_dsp = ConVarExists("hg_muffle_dsp") and GetConVar("hg_muffle_dsp") or CreateConVar("hg_muffle_dsp", "14", {FCVAR_ARCHIVE, FCVAR_REPLICATED}, "DSP preset used for muffled sounds", 0, 255)

hg = hg or {}

local rerouting = false
local skipFlags = bit.bor(SND_STOP, SND_CHANGE_VOL, SND_CHANGE_PITCH, SND_STOP_LOOPING)
local occMask = MASK_SOLID_BRUSHONLY
local trace = {mask = occMask}

-- 0 = clear, otherwise how much wall is between us (1 = thin, 2 = thick)
function hg.SoundOcclusion(from, to, filter)
	trace.start = from
	trace.endpos = to
	trace.filter = filter
	local tr = util.TraceLine(trace)
	if not tr.Hit or tr.Fraction > 0.97 then return 0 end
	if tr.HitPos:DistToSqr(to) < 12 * 12 then return 0 end -- source is just touching a wall

	-- measure the wall thickness from the other side
	trace.start = to
	trace.endpos = from
	local back = util.TraceLine(trace)
	if back.StartSolid then return 2 end
	local thickness = tr.HitPos:Distance(back.HitPos)

	return thickness > 24 and 2 or 1
end

--\\ remember when a sound was sent with its own recipient filter (private sounds), we must not rebroadcast those
hg.ZC_EmitWrappers = hg.ZC_EmitWrappers or {}
local wrappers = hg.ZC_EmitWrappers
local filtered = false

local entMeta = FindMetaTable("Entity")
if entMeta.EmitSound ~= wrappers.ent then
	local inner = entMeta.EmitSound
	wrappers.ent = function(self, soundName, soundLevel, pitch, volume, channel, soundFlags, dsp, filter)
		local old = filtered
		filtered = filter ~= nil
		inner(self, soundName, soundLevel, pitch, volume, channel, soundFlags, dsp, filter)
		filtered = old
	end
	entMeta.EmitSound = wrappers.ent
end

if EmitSound ~= wrappers.glob then
	local inner = EmitSound
	wrappers.glob = function(soundName, position, entity, channel, volume, soundLevel, soundFlags, pitch, dsp, filter)
		local old = filtered
		filtered = filter ~= nil
		inner(soundName, position, entity, channel, volume, soundLevel, soundFlags, pitch, dsp, filter)
		filtered = old
	end
	EmitSound = wrappers.glob
end

-- raw engine emit (zcity's wrapper would scale the pitch by timescale a second time)
local function RawEmit(...)
	return (oldEmitSound or EmitSound)(...)
end

local function EarPos(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then
		local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
		if bone then
			local pos = rag:GetBonePosition(bone)
			if pos then return pos end
		end
	end
	return ply:EyePos()
end

local function SourceOwner(ent)
	if not IsValid(ent) then return end
	if ent:IsPlayer() then return ent end
	local owner = ent:GetOwner()
	if IsValid(owner) and owner:IsPlayer() then return owner end
	local ragowner = hg.RagdollOwner and hg.RagdollOwner(ent)
	if IsValid(ragowner) then return ragowner end
end

hook.Add("EntityEmitSound", "zc_muffle", function(data)
	if rerouting or filtered or not hg_muffle:GetBool() then return end
	if not data.SoundName or data.SoundName == "" then return end
	if (data.SoundLevel or 75) <= 0 then return end -- 2D / UI sounds
	if bit.band(data.Flags or 0, skipFlags) ~= 0 then return end
	if string.sub(data.SoundName, 1, 1) == "!" then return end -- sentences

	local ent = data.Entity
	-- entity origins sit on the floor, use the middle of the thing making the noise
	local pos = (IsValid(ent) and ent:WorldSpaceCenter()) or data.Pos
	if not pos then return end

	local owner = SourceOwner(ent)
	-- predicted sounds are already played locally by the player who made them
	local predicted = GetPredictionPlayer and GetPredictionPlayer()
	if not IsValid(predicted) then predicted = nil end

	local maxdist = math.Clamp((data.SoundLevel or 75) * 40, 600, 6000)
	maxdist = maxdist * maxdist

	local clear, muffled, thick = RecipientFilter(), RecipientFilter(), RecipientFilter()
	local anyMuffled = false
	local filter = {}
	if IsValid(ent) then filter[#filter + 1] = ent end
	if IsValid(owner) then
		filter[#filter + 1] = owner
		if IsValid(owner.FakeRagdoll) then filter[#filter + 1] = owner.FakeRagdoll end
	end

	for _, ply in player.Iterator() do
		if ply == owner then
			clear:AddPlayer(ply)
			continue
		end
		if ply == predicted then
			clear:AddPlayer(ply)
			continue
		end

		local ear = EarPos(ply)
		if ear:DistToSqr(pos) > maxdist then
			clear:AddPlayer(ply)
			continue
		end

		local occ = hg.SoundOcclusion(ear, pos, filter)
		if occ == 0 then
			clear:AddPlayer(ply)
		elseif occ == 1 then
			muffled:AddPlayer(ply)
			anyMuffled = true
		else
			thick:AddPlayer(ply)
			anyMuffled = true
		end
	end

	if not anyMuffled then return end

	local entIndex = IsValid(ent) and ent:EntIndex() or 0
	local name, chan, vol, lvl, flags, pitch = data.SoundName, data.Channel or CHAN_AUTO, data.Volume or 1, data.SoundLevel or 75, data.Flags or 0, data.Pitch or 100
	local dsp = hg_muffle_dsp:GetInt()

	rerouting = true
	if clear:GetCount() > 0 then
		RawEmit(name, pos, entIndex, chan, vol, lvl, flags, pitch, data.DSP or 0, clear)
	end
	if muffled:GetCount() > 0 then
		RawEmit(name, pos, entIndex, chan, vol * 0.55, lvl, flags, math.max(pitch - 6, 1), dsp, muffled)
	end
	if thick:GetCount() > 0 then
		RawEmit(name, pos, entIndex, chan, vol * 0.3, math.max(lvl - 6, 40), flags, math.max(pitch - 10, 1), dsp, thick)
	end
	rerouting = false

	return false
end)
