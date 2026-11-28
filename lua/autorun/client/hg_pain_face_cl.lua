-- Client half of the pain face. The server networks a short window when a
-- player emits a pain line; we move the jaw (and a little brow/eye tension)
-- for exactly that window, on the same body the player is currently rendered
-- as (standing model or fake ragdoll).

local flexCache = {}
local wasActive = setmetatable({}, { __mode = "k" })
local lastCharacter = setmetatable({}, { __mode = "k" })

local function BuildFlexList(ent)
	local model = ent:GetModel()
	if not model or model == "" then return end

	local cached = flexCache[model]
	if cached then return cached end

	local list = {}
	if not ent.GetFlexNum or not ent.GetFlexName or not ent.SetFlexWeight then return end
	local count = (ent.GetFlexNum and ent:GetFlexNum()) or 0
	for i = 0, count - 1 do
		local name = ent:GetFlexName(i)
		if name then
			name = string.lower(name)
			local scale
			if name:find("jaw", 1, true) or name:find("mouth_open", 1, true)
				or name:find("mouthopen", 1, true) then
				scale = 1
			elseif name:find("brow", 1, true) or name:find("squint", 1, true)
				or name:find("eye_close", 1, true) or name:find("eyes_close", 1, true)
				or name:find("pain", 1, true) then
				scale = 0.45
			end

			if scale then list[i] = scale end
		end
	end

	flexCache[model] = list
	return list
end

local function ApplyFace(ent, amount)
	if not IsValid(ent) then return end

	local list = BuildFlexList(ent)
	if not list then return end

	if amount <= 0.001 then
		if wasActive[ent] then
			for id in pairs(list) do
				ent:SetFlexWeight(id, 0)
			end
			wasActive[ent] = nil
		end
		return
	end

	for id, scale in pairs(list) do
		ent:SetFlexWeight(id, math.Clamp(amount * scale, 0, 1))
	end
	wasActive[ent] = true
end

hook.Add("Think", "HG_PainFace", function()
	local now = CurTime()

	for _, ply in ipairs(player.GetAll()) do
		if not IsValid(ply) then continue end

		local ent = (hg and hg.GetCurrentCharacter and hg.GetCurrentCharacter(ply)) or ply
		if not IsValid(ent) then ent = ply end

		local old = lastCharacter[ply]
		if IsValid(old) and old ~= ent then
			ApplyFace(old, 0)
		end
		lastCharacter[ply] = ent

		local org = ply.organism
		local active = ent and (ply:GetNWFloat("HG_PainFaceUntil", 0) > now)
			and ply:Alive() and not (org and (org.otrub or org.incapacitated or org.alive == false))

		if active then
			ApplyFace(ent, ply:GetNWFloat("HG_PainFaceAmount", 0.7))
		else
			ApplyFace(ent, 0)
		end
	end
end)

hook.Add("PlayerDeath", "HG_PainFaceClear", function(ply)
	local ent = lastCharacter[ply]
	if IsValid(ent) then ApplyFace(ent, 0) end
	lastCharacter[ply] = nil
end)
