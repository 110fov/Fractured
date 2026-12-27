-- What voice chat sounds like on its way to somebody else's ears: through a gas mask, from under
-- water, over a radio. The sound itself is made by the server module (lua/bin, gmsv_eightbit),
-- nobody has to download anything. Here it is only decided who sounds how, and to whom.

hg = hg or {}
hg.VoiceFx = hg.VoiceFx or {}
local V = hg.VoiceFx

V.NEAR = 775 -- this close the voice itself is heard, not the radio (the radio's chat rule has the same)
V.NEAR_WHISPER = 100

local WET = bit.bor(CONTENTS_WATER, CONTENTS_SLIME)
local up = Vector(0, 0, 16000)
local trace = { mask = MASK_SOLID_BRUSHONLY }

local function Head(ply)
	local rag = ply.FakeRagdoll
	if IsValid(rag) then
		local bone = rag:LookupBone("ValveBiped.Bip01_Head1")
		local pos = bone and rag:GetBonePosition(bone)
		if pos then return pos, true end
	end
	return ply:EyePos(), false
end

function V.HeadUnderWater(ply)
	if not ply:Alive() then return false end
	local pos, lying = Head(ply)
	if not lying and ply:WaterLevel() >= 3 then return true end
	return bit.band(util.PointContents(pos), WET) ~= 0
end

-- What is in front of the mouth. A gas mask closes it in, a visor or a face plate only stands before it
function V.Effect(ply)
	if not ply:Alive() then return 0 end
	local class = ply.PlayerClassName
	local plate = false
	for place, name in pairs(ply.armors or {}) do
		local item = hg.armor and hg.armor[place] and hg.armor[place][name]
		if item and item.voice_change then
			if item.gasmask or name == "mask2" then return eightbit.EFF_MASKVOICE end
			plate = true
		end
	end
	if class == "Combine" or class == "Metrocop" then return eightbit.EFF_MASKVOICE end
	if plate then return eightbit.EFF_FACEPLATE or eightbit.EFF_MASKVOICE end
	return class == "furry" and eightbit.EFF_PROOT or 0
end

-- close enough to hear them without any radio
function V.Near(speaker, listener)
	local d = speaker.ChatWhisper and V.NEAR_WHISPER or V.NEAR
	return listener:GetPos():DistToSqr(speaker:GetPos()) < d * d and listener:TestPVS(speaker)
end

local function Roof(pos)
	trace.start, trace.endpos = pos, pos + up
	local tr = util.TraceLine(trace)
	return tr.Hit and not tr.HitSky
end

-- How well the one radio reaches the other: 1 good .. 4 hardly at all. Distance, walls and a roof
-- over the head cost signal, and next to nothing gets out of water
function V.Signal(speaker, listener)
	local t = speaker.zcSignal
	if not t then t = {} speaker.zcSignal = t end
	local s, now = t[listener], CurTime()
	if s and s.till > now then return s.level end
	local a, b = Head(speaker), Head(listener)
	local wall = hg.SoundOcclusion and hg.SoundOcclusion(a, b, { speaker, listener, speaker.FakeRagdoll, listener.FakeRagdoll }) or 0
	local loss = a:Distance(b) / 12000 + wall * 0.5 + (Roof(a) and 0.25 or 0) + (Roof(b) and 0.25 or 0)
	if V.HeadUnderWater(speaker) or V.HeadUnderWater(listener) then loss = loss + 3 end
	local level = math.Clamp(1 + math.floor(loss), 1, 4)
	t[listener] = { level = level, till = now + 0.6 }
	return level
end

-- sv_comunication.lua: this is how the listener gets this voice now (0: by ear)
function V.Route(speaker, listener, level)
	-- between the rounds everybody hears everybody, radio or not
	if zb and (zb.ROUND_STATE == 0 or zb.ROUND_STATE == 3) then level = 0 end
	local t = speaker.zcRadioTo
	if (t and t[listener] or 0) == level then return end
	if not t then t = {} speaker.zcRadioTo = t end
	t[listener] = level > 0 and level or nil
	if eightbit and eightbit.SetRadio then eightbit.SetRadio(speaker:UserID(), listener:UserID(), level) end
end

-- The game asks who hears whom only every 5 seconds. So the module asks here: at the first word and
-- 5 times a second after that, for the one who talks. The rules are the same hooks as always
local talking = {}
V.talking = talking

local function Rules(speaker)
	V.asking = true
	for _, listener in player.Iterator() do
		if listener ~= speaker and (not listener:IsBot() or V.askBots) then
			local hears, room = hook.Run("PlayerCanHearPlayersVoice", listener, speaker)
			eightbit.SetHears(speaker:UserID(), listener:UserID(), hears and true or false, room and true or false)
		end
	end
	V.asking = nil
end

function V.Ask(id)
	local speaker = Player(id)
	if not IsValid(speaker) then return end
	talking[speaker] = CurTime()
	local ok, err = pcall(Rules, speaker)
	V.asking = nil
	if not ok then ErrorNoHalt("[voice] ", err, "\n") end
end

-- is their voice coming in right now
function V.Talks(speaker)
	if V.told and eightbit and eightbit.Working then return talking[speaker] ~= nil end
	return speaker:IsSpeaking()
end

timer.Create("hg_voicefx", 0.1, 0, function()
	if not eightbit then return end
	if not V.told and eightbit.SetAsk then
		V.told = true
		eightbit.SetAsk(function(id) V.Ask(id) end)
	end
	-- they stopped: once more, so the radio beeps now and not in 5 seconds
	for speaker, last in pairs(talking) do
		if not IsValid(speaker) then
			talking[speaker] = nil
		elseif CurTime() - last > 0.45 then
			talking[speaker] = nil
			pcall(Rules, speaker)
			V.asking = nil
		end
	end
	for _, ply in player.Iterator() do
		if eightbit.EnableEffect then
			local e = V.Effect(ply)
			if ply.zcVoiceEffect ~= e then
				ply.zcVoiceEffect = e
				eightbit.EnableEffect(ply:UserID(), e)
			end
		end
		if eightbit.SetUnderwater then
			local under = V.HeadUnderWater(ply)
			if (ply.zcVoiceUnder or false) ~= under then
				ply.zcVoiceUnder = under
				eightbit.SetUnderwater(ply:UserID(), under)
			end
		end
	end
end)

hook.Add("PlayerDisconnected", "hg_voicefx", function(ply)
	if eightbit and eightbit.Forget then eightbit.Forget(ply:UserID()) end
	for _, other in player.Iterator() do
		if other.zcSignal then other.zcSignal[ply] = nil end
		if other.zcRadioTo then other.zcRadioTo[ply] = nil end
	end
end)
