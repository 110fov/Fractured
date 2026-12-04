local BAN_SOUND = "homicideisagamemode.mp3"

local BAN_ENVELOPE_STEP = 0.025
local BAN_ENVELOPE = {
	0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00,
	0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.00, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01,
	0.01, 0.01, 0.01, 0.01, 0.01, 0.00, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01,
	0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01,
	0.01, 0.01, 0.02, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01,
	0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.01, 0.02, 0.05, 0.31, 0.77, 1.00, 0.90, 0.71, 0.67,
	0.80, 0.84, 0.59, 0.32, 0.26, 0.25, 0.33, 0.58, 0.77, 0.80, 0.75, 0.60, 0.32, 0.15, 0.17, 0.18, 0.08, 0.02,
	0.02, 0.02, 0.05, 0.12, 0.16, 0.34, 0.74, 0.95, 0.85, 0.69, 0.70, 0.82, 0.85, 0.71, 0.49, 0.33, 0.34, 0.56,
	0.85, 0.99, 0.95, 0.77, 0.48, 0.19, 0.11, 0.36, 0.77, 0.95, 0.77, 0.44, 0.28, 0.35, 0.60, 0.89, 0.81, 0.42,
	0.31, 0.51, 0.72, 0.86, 0.88, 0.73, 0.48, 0.28, 0.29, 0.52, 0.67, 0.67, 0.70, 0.73, 0.71, 0.79, 0.93, 0.99,
	0.88, 0.58, 0.31, 0.19, 0.21, 0.28, 0.31, 0.27, 0.17, 0.08, 0.06, 0.05, 0.03, 0.02, 0.01, 0.01, 0.01, 0.01,
	0.06, 0.28, 0.64, 0.84, 0.85, 0.78, 0.60, 0.33, 0.14, 0.22, 0.56, 0.85, 0.90, 0.81, 0.80, 0.92, 0.94, 0.72,
	0.38, 0.37, 0.72, 0.91, 0.71, 0.44, 0.44, 0.66, 0.73, 0.47, 0.17, 0.22, 0.51, 0.59, 0.38, 0.22, 0.21, 0.26,
	0.38, 0.37, 0.20, 0.11, 0.28, 0.58, 0.68, 0.54, 0.40, 0.40, 0.46, 0.50, 0.55, 0.52, 0.37, 0.26, 0.24, 0.28,
	0.42, 0.56, 0.57, 0.49, 0.42, 0.35, 0.24, 0.14, 0.07, 0.05, 0.16, 0.28, 0.39, 0.62, 0.86, 0.97, 0.98, 0.86,
	0.73, 0.68, 0.66, 0.62, 0.49, 0.31, 0.24, 0.19, 0.13, 0.28, 0.60, 0.68, 0.53, 0.37, 0.24, 0.17, 0.21, 0.41,
	0.61, 0.70, 0.65, 0.44, 0.26, 0.20, 0.17, 0.24, 0.45, 0.60, 0.60, 0.52, 0.43, 0.32, 0.20, 0.11, 0.05, 0.02,
	0.06, 0.27, 0.63, 0.91, 0.94, 0.81, 0.68, 0.60, 0.55, 0.59, 0.78, 0.90, 0.73, 0.40, 0.16, 0.09, 0.19, 0.38,
	0.42, 0.31, 0.28, 0.30, 0.24, 0.24, 0.48, 0.66, 0.56, 0.30, 0.13, 0.14, 0.24, 0.42, 0.63, 0.65, 0.55, 0.39,
	0.23, 0.13, 0.13, 0.14, 0.09, 0.05, 0.08, 0.12, 0.11, 0.09, 0.08, 0.06, 0.05, 0.05, 0.04, 0.02, 0.01, 0.01,
}
local banFaces = {}

local function PrecacheBanSound()
	if util.PrecacheSound then
		util.PrecacheSound(BAN_SOUND)
	end
end

PrecacheBanSound()
hook.Add("Initialize", "hg_funban_precache", PrecacheBanSound)

-- Exact mouth flexes used by both reference Homigrad builds.
local MOUTH_FLEX_NAMES = {
	"jaw_drop",
	"left_part",
	"right_part",
	"left_mouth_drop",
	"right_mouth_drop",
}

local function BuildMouthFlexes(ent)
	local ids = {}
	if not IsValid(ent) or not ent.GetFlexIDByName then return ids end

	for _, name in ipairs(MOUTH_FLEX_NAMES) do
		local id = ent:GetFlexIDByName(name)
		if id and id >= 0 then ids[#ids + 1] = id end
	end

	return ids
end

local function ResetFace(ent, data)
	if not IsValid(ent) or not data then return end

	for _, id in ipairs(data.flexes or {}) do
		pcall(ent.SetFlexWeight, ent, id, 0)
	end
	pcall(ent.SetFlexScale, ent, data.scale or 1)
end

local function CurrentFaceCharacter(ply, data)
	local ent = (hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
	if not IsValid(ent) then ent = ply end
	if not IsValid(ent) then return end

	if ent ~= data.ent then
		ResetFace(data.ent, data)

		data.ent = ent
		data.flexes = BuildMouthFlexes(ent)
		local scale = ent.GetFlexScale and ent:GetFlexScale()
		data.scale = tonumber(scale) or 1
		if data.scale <= 0 then data.scale = 1 end
	end
end

local function ClearFace(ply)
	local data = banFaces[ply]
	if not data then return end

	ResetFace(data.ent, data)
	banFaces[ply] = nil
end

net.Receive("hg_funban_sound", function()
	local ply = net.ReadEntity()
	local sound = net.ReadString()
	net.ReadUInt(16)
	local duration = net.ReadFloat()
	local phase = net.ReadFloat()

	if not IsValid(ply) then
		surface.PlaySound(sound)
		return
	end

	ClearFace(ply)

	local data = {
		startTime = CurTime(),
		untilTime = CurTime() + math.max(tonumber(duration) or 0, 0.5) + 0.2,
		phase = phase or 0,
		flexes = {},
		scale = 1,
	}
	CurrentFaceCharacter(ply, data)
	banFaces[ply] = data

	-- CHAN_STATIC keeps a long mp3 from being stolen by another sound.
	ply:EmitSound(sound, 180, 100, 1, CHAN_STATIC)

	-- Some builds silently fail to start mp3s on entities. If it did not start,
	-- use the UI player so the punishment is never mute.
	timer.Simple(0.25, function()
		if not IsValid(ply) then return end
		local playing = ply.IsSoundPlaying and ply:IsSoundPlaying(sound)
		if not playing then surface.PlaySound(sound) end
	end)
end)

net.Receive("hg_funban_sound_stop", function()
	local ply = net.ReadEntity()
	local sound = net.ReadString()

	if IsValid(ply) then
		ply:StopSound(sound)
		ClearFace(ply)
		return
	end

	for target in pairs(banFaces) do
		ClearFace(target)
	end
end)

local function ApplyFaces()
	local now = CurTime()

	for ply, data in pairs(banFaces) do
		if not IsValid(ply) or now >= data.untilTime then
			ResetFace(data.ent, data)
			banFaces[ply] = nil
		else
			CurrentFaceCharacter(ply, data)

			local ent = data.ent
			if IsValid(ent) and #data.flexes > 0 then
				-- Mouth opens with the actual loudness of the ban mp3. The table
				-- is a precomputed RMS envelope, one value per 25 ms.
				local elapsed = math.max(now - (data.startTime or now), 0)
				local index = math.floor(elapsed / BAN_ENVELOPE_STEP) + 1
				local envelope = BAN_ENVELOPE[index] or 0
				local mouth = envelope * 6

				for _, id in ipairs(data.flexes) do
					pcall(ent.SetFlexWeight, ent, id, mouth)
				end
				pcall(ent.SetFlexScale, ent, data.scale or 1)
			end
		end
	end
end

hook.Add("Think", "hg_funban_face", ApplyFaces)

-- Apply after Player Think/mouthmove so the stretched mouth wins for the frame.
hook.Add("PreDrawOpaqueRenderables", "hg_funban_face_draw", function()
	if next(banFaces) ~= nil then ApplyFaces() end
end)


