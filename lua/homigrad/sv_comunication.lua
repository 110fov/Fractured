local chat_dist_normal = 3000
local chat_dist_whisper = 100

--\\Whisper
	util.AddNetworkString("ChatWhisper")
	
	net.Receive("ChatWhisper", function(len, ply)
		ply.ChatWhisper = net.ReadBool()
	end)
--//

-- The round is over: whatever happened to them in it, everybody can talk to everybody
function hg.RoundOver() return zb ~= nil and zb.ROUND_STATE == 3 end

local function ChatLogic(output, input, isChat, teamonly, text)
	if not IsValid(output) then return true, true end
	if not IsValid(input) then return false end
	local result, is3D = hook.Run("CanListenOthers",output,input,isChat,teamonly,text)
	
	if result ~= nil then return result,is3D end

	local chat_dist = chat_dist_normal

	if(IsValid(output) and output.ChatWhisper)then
		chat_dist = chat_dist_whisper
	end

	-- fractured: this runs for every pair of players several times a second, so
	-- the cheap checks come first and the visibility test last (same answers)
	local outAlive, inAlive = output:Alive(), input:Alive()
	if outAlive and inAlive then
		if teamonly or input:GetPos():DistToSqr(output:GetPos()) >= chat_dist * chat_dist then return false end
		local outOrg, inOrg = output.organism, input.organism
		if outOrg.otrub or inOrg.otrub or outOrg.o2[1] < 15 or outOrg.holdingbreath then return false end
		if input:TestPVS( output ) then return true, true end
		return false
	elseif not outAlive and not inAlive then
		return true
	else
		if not input:Alive() and output:Alive() then 
			if input:GetPos():Distance(output:GetPos()) < chat_dist and input:TestPVS( output ) and not teamonly then
				return true, true
			else
				return false
			end 
		end
		if not output:Alive() and input:Team() == 1002 and input:Alive() then return true end

		return false
	end
end

hook.Add("PlayerCanSeePlayersChat", "RealiticChar", function(text, teamOnly, listener, speaker)
	if not IsValid(speaker) then return end
	if hg.RoundOver() then return true end
    local result = ChatLogic(speaker,listener,true,false,text)

    if not IsValid(speaker) then speaker = Entity(0) end

	local Hook = hook.Run("HG_PlayerCanSeePlayersChat", listener, speaker )
	if Hook then
		return Hook
	end

    return result
end)

-- Broken / dislocated jaw: the mouth barely opens, so the words come out
-- through clenched teeth - hissing s's, mushy stops, r/l sliding into w,
-- breathy h's, little pauses and groans. Only some sounds change each time
-- (severity 1 = broken, ~0.6 = dislocated), so it stays just about readable.
-- Plain ASCII letters are changed; anything else is left as typed.
local JAW_SUB = {
	s = { "sh", "sh", "th" }, z = { "zh" }, c = { "sh", "hh" }, j = { "zh", "sh" },
	t = { "th", "h" }, d = { "dh", "nh" }, p = { "hp", "f", "ph" }, b = { "bh", "mh" },
	m = { "mh", "mm" }, k = { "hh", "gh" }, g = { "gh", "nh" }, q = { "hh" },
	r = { "w", "wh" }, l = { "w", "wh" }, f = { "fh" }, v = { "bh" },
	x = { "hsh" }, w = { "hw" }, y = { "yh" },
	o = { "oh", "uh" }, a = { "ah", "uh" }, e = { "eh" }, i = { "ih" }, u = { "uh" },
}
local JAW_DIGRAPH = { ch = "sh", sh = "hsh", th = "hh", ck = "hh", ph = "fh" }
local JAW_GROAN = { "nngh", "hhn", "mmh", "ngh", "hhgh" }

-- Whatever is done to somebody's words: links and :emoji: in them are not words. change(text)
-- gets the pieces in between
function hg.AroundEmoji(txt, change)
	local out, at = {}, 1
	while at <= #txt do
		local a, b = string.find(txt, "https?://%S+", at)
		local c, d = string.find(txt, ":[%a][%w_]*:", at)
		if c and (not a or c < a) then a, b = c, d end
		local piece = string.sub(txt, at, (a or #txt + 1) - 1)
		out[#out + 1] = string.find(piece, "%S") and change(piece) or piece
		if not a then break end
		-- (they stay apart from the words, or they are not found any more)
		if #out > 0 and out[#out] ~= "" and not string.find(out[#out], "%s$") then out[#out + 1] = " " end
		out[#out + 1] = string.sub(txt, a, b)
		at = b + 1
		if at <= #txt and not string.find(txt, "^%s", at) then out[#out + 1] = " " end
	end
	return table.concat(out)
end

function hg.BrokenJawSpeech(txt, severity)
	severity = math.Clamp(severity or 1, 0, 1)
	if not isstring(txt) or txt == "" then return txt end
	local pCons = 0.35 + 0.3 * severity -- chance a consonant gets mangled
	local pVow = 0.15 + 0.15 * severity -- chance a vowel goes breathy
	local pPause = 0.12 + 0.18 * severity

	local s = string.lower(txt)
	local out, n, i, len = {}, 0, 1, #s
	local function put(x) n = n + 1 out[n] = x end

	while i <= len do
		local ch = string.sub(s, i, i)
		local two = string.sub(s, i, i + 1)
		if JAW_DIGRAPH[two] and math.random() < pCons then
			put(JAW_DIGRAPH[two])
			i = i + 2
		elseif ch == " " then
			-- a breath / pause between words, now and then a groan
			if math.random() < pPause then
				put(math.random() < 0.25 * severity and ("... " .. JAW_GROAN[math.random(#JAW_GROAN)] .. "... ") or "... ")
			else
				put(" ")
			end
			i = i + 1
		else
			local sub = JAW_SUB[ch]
			local vowel = ch == "a" or ch == "e" or ch == "i" or ch == "o" or ch == "u"
			if sub and math.random() < (vowel and pVow or pCons) then
				put(sub[math.random(#sub)])
			else
				put(ch)
			end
			i = i + 1
		end
	end

	local res = table.concat(out)
	-- no stacked pauses (Lua patterns can't repeat a group, so loop)
	local c
	repeat res, c = string.gsub(res, "%.%.%.%s*%.%.%.", "...") until c == 0
	res = string.gsub(res, "^%s*%.%.%.%s*", "")
	if math.random() < 0.3 * severity then
		res = res .. "... " .. JAW_GROAN[math.random(#JAW_GROAN)]
	end
	return res
end

concommand.Add("jaw_chat_test", function(ply, _, _, argStr)
	if IsValid(ply) and not ply:IsAdmin() and not game.SinglePlayer() then return end
	local text = (argStr and argStr ~= "") and argStr or "my jaw is broken, somebody please help me get to a doctor"
	local function out(line) if IsValid(ply) then ply:ChatPrint(line) else print(line) end end
	out("broken:     " .. hg.BrokenJawSpeech(text, 1))
	out("dislocated: " .. hg.BrokenJawSpeech(text, 0.6))
end)

local function funca(ply, txt)
	if !ply:Alive() or !ply.organism or hg.RoundOver() then return end
	local starttxt = txt

	if ply.organism.pain > 80 then
		txt = table.Random(hg.sharp_pain)
	end

	local bJawBroken = ply.organism.jaw == 1 or ply.organism.jawdislocation
	local bUnintelligeble = ply.organism.brain > 0.05
	local bHasMassiveBrainDamage = ply.organism.brain > 0.14

	txt = utf8.force(txt)

	if bJawBroken then
		-- Fractured: speech through a jaw that can't move (was: random letters -> "-")
		local bad = ply.organism.jaw == 1 and 1 or 0.6
		txt = hg.AroundEmoji(txt, function(t) return hg.BrokenJawSpeech(t, bad) end)
	end
	
	if bUnintelligeble then txt = hg.AroundEmoji(txt, function(txt)
		local iter = utf8.codes(txt)
		local len = 0
		local chars = {}

		for i, code in iter do
			len = len + 1
			chars[len] = utf8.char(code)
		end

		for i, code in ipairs(chars) do
			if i > 1 and math.random(bHasMassiveBrainDamage and 2 or 3) == 1 then
				local old = chars[i]
				chars[i] = chars[i - 1]
				chars[i - 1] = old
			end

			if bHasMassiveBrainDamage then
				if math.random(3) == 1 then
					chars[i] = math.random(1, 2) == 1 and "m" or "b"
				end
			end
		end

		txt = table.concat(chars)

		if bHasMassiveBrainDamage and math.random(2) == 1 then txt = hg.utf8_reverse(utf8.codes(txt), utf8.len(txt)) end
		return txt
	end) end

	if ply.organism.o2[1] < 15 or (ply.organism.brain > 0.15 and math.random(4) == 1) then return "..." end

	return txt
end

local hg_furcity = ConVarExists("hg_furcity") and GetConVar("hg_furcity") or CreateConVar("hg_furcity", 0, bit.bor(FCVAR_REPLICATED, FCVAR_ARCHIVE, FCVAR_LUA_SERVER), "Toggle phrase furryfier :3", 0, 1)

hook.Add("HG_PlayerSay", "huy", function(ply, txt)
	local text = txt[1]

	txt[1] = funca(ply, text) or text
end)

hook.Add("HG_PlayerSay", "furrifyPhraseOwO", function(ply, txt)
	local text = txt[1]
	if not isstring(text) then return end
	
	-- hg_furcity_cl: the player's own Furcity setting (userinfo) furrifies their chat for everyone
	if hg_furcity:GetBool() or ply.PlayerClassName == "furry" or ply:GetInfoNum("hg_furcity_cl", 0) == 1 then
		text = hg.AroundEmoji(text, hg.FurrifyPhrase)
	end

	txt[1] = text
end)

hook.Add("HG_PlayerCanHearPlayersVoice","BrainDamage", function(listener, speaker)
	if speaker.organism.brain > 0.05 then return false, false end
end)

local braindeadphrase_male = {
	"vo/episode_1/npc/male01/cit_behindyousfx01.wav",
	"vo/episode_1/npc/male01/cit_behindyousfx02.wav",
}
local braindeadphrase_female = {
	"vo/episode_1/npc/female01/cit_behindyousfx01.wav",
	"vo/episode_1/npc/female01/cit_behindyousfx02.wav",
}
hook.Add("HG_ReplacePhrase", "BraindeadPhrase", function(ply, phrase, muffed, pitch)
	if IsValid(ply) and ply.organism and ply.organism.brain >= 0.1 then
		local phr = ThatPlyIsFemale(ply) and braindeadphrase_female[math.random(#braindeadphrase_female)] or braindeadphrase_male[math.random(#braindeadphrase_male)]
		return ply, phr, muffed, pitch
	end
end)

hook.Add("PlayerCanHearPlayersVoice", "RealisticVoice", function(listener,speaker)
	-- a hidden owner is heard by nobody (adminlog/sv_undercover.lua)
	if hg.IsHidden and listener ~= speaker and hg.IsHidden(speaker) then return false, false end

	-- a radio that carries it says so in here (sv_voice_fx.lua)
	local V = hg.VoiceFx
	if V then V.route = nil end

	local over = hg.RoundOver()
	local result,is3D = true,false
	if not over then result,is3D = ChatLogic(speaker,listener,false,false) end
	local speak
	if V then speak = V.Talks(speaker) else speak = speaker:IsSpeaking() end
	speaker.IsSpeak = speak
	
	if speaker.IsOldSpeak ~= speaker.IsSpeak then
		speaker.IsOldSpeak = speak
		--print("huy")
		if speak then hook.Run( "StartVoice", speaker, listener ) else hook.Run( "EndVoice", speaker, listener )  end
	end

	local Hook
	if not over then Hook = hook.Run("HG_PlayerCanHearPlayersVoice", listener, speaker )
	elseif speaker.zcAbuseMuted then Hook = false end -- (muted by an admin stays muted)
	if V and listener ~= speaker then
		local hears = result
		if Hook ~= nil then hears = Hook end
		V.Route(speaker, listener, hears and V.route or 0)
	end

	if Hook ~= nil then
		return Hook
	end

	return result,is3D
end)