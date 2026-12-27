-- Fingers of someone whose throat is open, while they are down.
-- The server only says what each hand is doing (fake/sv_neck_anim.lua); the
-- fingers are moved here every frame, so they are smooth and cost no traffic.
local JOINTS = {
	-- bone, how much of the curl it takes, which finger (0 = thumb)
	{ "Finger0", 0.5, 0 }, { "Finger01", 0.6, 0 }, { "Finger02", 0.5, 0 },
	{ "Finger1", 0.8, 1 }, { "Finger11", 1.0, 1 }, { "Finger12", 0.7, 1 },
	{ "Finger2", 0.8, 2 }, { "Finger21", 1.0, 2 }, { "Finger22", 0.7, 2 },
	{ "Finger3", 0.8, 3 }, { "Finger31", 1.0, 3 }, { "Finger32", 0.7, 3 },
	{ "Finger4", 0.8, 4 }, { "Finger41", 1.0, 4 }, { "Finger42", 0.7, 4 },
}
local CURL, THUMB = Angle(0, -72, 0), Angle(-24, 22, 0)
local LOOSE, NECK, GRASP, FIST, SPLAY, LIMP = 0, 1, 2, 3, 4, 5
local RANGE = 1100 * 1100

local hands = setmetatable({}, { __mode = "k" }) -- [ragdoll] = state

local function Ease(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function Setup(rag)
	local st = { list = {}, cur = {}, at = CurTime(), seed = math.Rand(0, 50),
		again = { R = CurTime() + math.Rand(1, 3), L = CurTime() + math.Rand(1.5, 4) } }
	for _, side in ipairs({ "R", "L" }) do
		for _, j in ipairs(JOINTS) do
			local bone = rag:LookupBone("ValveBiped.Bip01_" .. side .. "_" .. j[1])
			if bone then st.list[#st.list + 1] = { bone = bone, side = side, part = j[2], finger = j[3] } end
		end
		for f = 0, 4 do st.cur[side .. f] = 0.25 end
	end
	return st
end

-- how far each finger is closed: 0 open, 1 closed
local function Want(st, side, f, mode, pain, now)
	local s = st.seed + (side == "L" and 2.4 or 0)
	local lag = f * 0.07 -- one finger after another
	if mode == NECK then
		-- squeezing, slackening, squeezing; and now and then the whole hand opens,
		-- slides and takes hold again
		local squeeze = 0.5 + 0.5 * math.sin((now - lag) * (2.4 + 2.2 * pain) + s)
		local open = 0
		local t = now - lag * 0.6 - st.again[side]
		if t > 0 then open = Ease(t / 0.2) * (1 - Ease((t - 0.3) / 0.35)) end
		return (0.58 + 0.34 * squeeze) * (1 - 0.85 * open)
	elseif mode == GRASP then
		local wave = 0.5 + 0.5 * math.sin((now - lag * 1.6) * (1.6 + 2.6 * pain) + s)
		return 0.05 + 1.0 * Ease(wave)
	elseif mode == FIST then
		return 1.12 + 0.05 * math.sin(now * 31 + f + s)
	elseif mode == SPLAY then
		return -0.12 + 0.07 * math.sin(now * 13 + f * 1.7 + s) + 0.1 * math.max(math.sin(now * 1.3 + s), 0)
	elseif mode == LIMP then
		return 0.34 + 0.04 * f + 0.22 * math.max(math.sin(now * 0.9 + s + f), 0) ^ 24
	end
	return 0.3
end

local function Update(ply, rag, now)
	local st = hands[rag]
	if not st then
		st = Setup(rag)
		hands[rag] = st
	end
	if st.at == now then return end
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now

	local v, pain = ply:GetNWInt("ZC_NeckHands", 0), ply:GetNWFloat("ZC_NeckPain", 0)
	local dead = not ply:Alive()
	local mode = { R = dead and LIMP or math.floor(v / 8), L = dead and LIMP or v % 8 }
	for _, side in ipairs({ "R", "L" }) do
		if now - st.again[side] > 0.9 then st.again[side] = now + math.Rand(1.4, 4.2) / (0.6 + 0.6 * pain) end
		local rate = mode[side] == LIMP and 2.2 or mode[side] == FIST and 16 or 11
		for f = 0, 4 do
			local id = side .. f
			st.cur[id] = Lerp(1 - math.exp(-dt * rate), st.cur[id], Want(st, side, f, mode[side], pain, now))
		end
	end
	for _, j in ipairs(st.list) do
		rag:ManipulateBoneAngles(j.bone, (j.finger == 0 and THUMB or CURL) * (st.cur[j.side .. j.finger] * j.part), false)
	end
end

local function Release(rag)
	local st = hands[rag]
	hands[rag] = nil
	if not st or not IsValid(rag) then return end
	for _, j in ipairs(st.list) do rag:ManipulateBoneAngles(j.bone, angle_zero, false) end
end

hook.Add("Think", "HG_NeckFingers", function()
	local now, eye = CurTime(), EyePos()
	for _, ply in player.Iterator() do
		if ply:GetNWBool("ZC_NeckActive", false) and not ply:IsDormant() then
			local rag = ply.FakeRagdoll
			if not IsValid(rag) then rag = ply:GetNWEntity("RagdollDeath") end
			if IsValid(rag) and not rag:IsDormant() and rag:GetPos():DistToSqr(eye) < RANGE then
				ply.hgNeckRag = rag
				Update(ply, rag, now)
			end
		elseif ply.hgNeckRag then
			-- healed: the hands are theirs again. Dead: they stay as they fell
			if ply:Alive() then Release(ply.hgNeckRag) end
			ply.hgNeckRag = nil
		end
	end
end)