
local MODE = MODE

-- Sub-homicide mode: karma is never deducted here (same rule as fear).
MODE.GuiltDisabled = true

resource.AddSingleFile("sound/confusion.mp3")

---------------------------------------------------------------------------
-- every 30 seconds everybody gets a small hint about the traitor (cl_confusion.lua shows it)
---------------------------------------------------------------------------
util.AddNetworkString("hg_confusion_hint")

local EVERY = 30

local VOWEL, LETTER = {}, {}
for _, c in utf8.codes("aeiouAEIOUаеёиоуыэюяАЕЁИОУЫЭЮЯ") do VOWEL[c] = true end
for _, c in utf8.codes("bcdfghjklmnpqrstvwxyzBCDFGHJKLMNPQRSTVWXYZбвгджзйклмнпрстфхцчшщъьБВГДЖЗЙКЛМНПРСТФХЦЧШЩЪЬ") do LETTER[c] = true end
for c in pairs(VOWEL) do LETTER[c] = true end

-- the letters of the name everybody can read on them
local function Name(ply)
	local s = ply:GetNWString("PlayerName", "")
	local t = {}
	if not utf8.len(s) then return t end
	for _, c in utf8.codes(s) do
		if LETTER[c] then
			if c >= 97 and c <= 122 then c = c - 32 end
			t[#t + 1] = c
		end
	end
	return t
end

local function Has(name, c)
	for i = 1, #name do if name[i] == c then return true end end
	return false
end

-- what they wear in one place ("head", "face", "torso", "spine", "ears")
local function Worn(look, place)
	for _, key in pairs(istable(look.AAttachments) and look.AAttachments or {}) do
		local a = key ~= "none" and hg.Accessories[key]
		if a and a.placement == place then return true end
	end
	return false
end

local KINDS = {
	{ "glasses", "They wear glasses" }, { "aviators", "They wear glasses" }, { "glassis", "They wear glasses" },
	{ "bandana", "They wear a bandana" }, { "balaclava", "They wear a balaclava" },
	{ "scarf", "They wear a scarf" }, { "backpack", "They carry a backpack" }, { "earmuffs", "They wear earmuffs" },
	{ "headphone", "They wear headphones" }, { "fedora", "They wear a fedora" }, { "beanie", "They wear a beanie" },
	{ "vest_", "They wear a vest" }, { "keffiyeh", "They wear a keffiyeh" },
}
local CLOTHES = {
	formal = "They are dressed formally", plaid = "Their shirt is plaid", striped = "Their clothes have stripes",
	cold = "They are dressed for the cold", sweater_xmas = "They wear a Christmas sweater", worker = "They are dressed for work",
}
local PLAIN = { sweater_xmas = true, worker = true } -- (these do not take your colour)

local function Colour(ply)
	local v = ply:GetPlayerColor()
	local h, s, b = ColorToHSV(Color(math.Clamp(v.x, 0, 1) * 255, math.Clamp(v.y, 0, 1) * 255, math.Clamp(v.z, 0, 1) * 255))
	if b < 0.16 then return "There is black in their clothes" end
	if s < 0.16 then return b > 0.8 and "There is white in their clothes" or "There is grey in their clothes" end
	if h < 15 or h >= 340 then return "There is red in their clothes" end
	if h < 42 then return b < 0.6 and "There is brown in their clothes" or "There is orange in their clothes" end
	if h < 70 then return "There is yellow in their clothes" end
	if h < 165 then return "There is green in their clothes" end
	if h < 255 then return "There is blue in their clothes" end
	if h < 295 then return "There is purple in their clothes" end
	return "There is pink in their clothes"
end

local function Body(ply)
	return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
end

-- each says one thing about somebody, or nothing if it cannot be told. Two people
-- with the same sentence cannot be told apart by it
local FACTS = {
	start = function(p, n) return n[1] and (VOWEL[n[1]] and "Their name starts with a vowel" or "Their name starts with a consonant") end,
	stop = function(p, n) return n[1] and (VOWEL[n[#n]] and "Their name ends with a vowel" or "Their name ends with a consonant") end,
	half = function(p, n)
		if not n[1] or n[1] < 65 or n[1] > 90 then return end
		return n[1] <= 77 and "Their name starts with a letter from A to M" or "Their name starts with a letter from N to Z"
	end,
	size = function(p, n) return n[1] and (#n > 5 and "Their name has more than five letters" or "Their name has five letters or less") end,
	letters = function(p, n) return n[1] and "Letters in their name: " .. #n end,
	twice = function(p, n)
		for i = 2, #n do if n[i] == n[i - 1] then return "Their name has the same letter twice in a row" end end
	end,
	sex = function(p, n, look)
		if hg.Appearance.PlayerModels[2][look.AModel] then return "It is a woman" end
		if hg.Appearance.PlayerModels[1][look.AModel] then return "It is a man" end
	end,
	clothes = function(p, n, look) return istable(look.AClothes) and CLOTHES[look.AClothes.main] end,
	colour = function(p, n, look) return istable(look.AClothes) and not PLAIN[look.AClothes.main] and Colour(p) end,
	head = function(p, n, look) return Worn(look, "head") and "They have something on their head" or "They have nothing on their head" end,
	face = function(p, n, look) return Worn(look, "face") and "They have something on their face" or "They have nothing on their face" end,
	back = function(p, n, look) return Worn(look, "spine") and "They have something on their back" or "They have nothing on their back" end,
	gloves = function(p, n, look)
		local b = istable(look.ABodygroups) and look.ABodygroups.HANDS
		return b and b ~= "None" and b ~= "" and "They wear gloves" or "They wear no gloves"
	end,
	kind = function(p, n, look)
		for _, key in pairs(istable(look.AAttachments) and look.AAttachments or {}) do
			for _, k in ipairs(KINDS) do if string.find(tostring(key), k[1], 1, true) then return k[2] end end
		end
	end,
	blood = function(p)
		local org = p.organism
		return org and istable(org.wounds) and (#org.wounds > 0 and "They are bleeding right now" or "They are not bleeding right now")
	end,
	near = function(p)
		local at = Body(p):GetPos()
		for _, o in player.Iterator() do
			if o ~= p and o:Alive() and o:Team() ~= TEAM_SPECTATOR and Body(o):GetPos():DistToSqr(at) < 500 * 500 then return "Somebody is close to them right now" end
		end
		return "They are on their own right now"
	end,
	sky = function(p)
		local at = Body(p):WorldSpaceCenter()
		local tr = util.TraceLine({ start = at, endpos = at + Vector(0, 0, 20000), mask = MASK_SOLID_BRUSHONLY })
		return tr.Hit and (tr.HitSky and "They are outside right now" or "They have a roof over their head right now")
	end,
}

local hint = {}

local function Alive(ply) return IsValid(ply) and ply:Alive() and ply:Team() ~= TEAM_SPECTATOR end

-- about whom: the same one as long as they live
local function Subject()
	local count, first = 0, nil
	for _, ply in player.Iterator() do
		if ply.isTraitor and Alive(ply) then
			count = count + 1
			if not first or ply.MainTraitor and not first.MainTraitor then first = ply end
		end
	end
	if not (Alive(hint.who) and hint.who.isTraitor) then
		hint.who, hint.told, hint.last = first, {}, nil
	end
	return hint.who, count
end

local function Pick(who)
	local name = Name(who)
	local others = {}
	for _, ply in player.Iterator() do
		if ply ~= who and Alive(ply) then others[#others + 1] = { ply, Name(ply), ply.CurAppearance or {} } end
	end

	local list = {}
	local function Add(key, text, same)
		if hint.told[key] or hint.last == key then return end
		list[#list + 1] = { key = key, text = text, same = same, r = math.random() }
	end
	for key, fact in pairs(FACTS) do
		local text = fact(who, name, who.CurAppearance or {})
		if text then
			local same = 0
			for _, o in ipairs(others) do if fact(o[1], o[2], o[3]) == text then same = same + 1 end end
			Add(key, text, same)
		end
	end
	local seen = {}
	for _, c in ipairs(name) do
		if not seen[c] then
			seen[c] = true
			local same = 0
			for _, o in ipairs(others) do if Has(o[2], c) then same = same + 1 end end
			Add("letter" .. c, "A letter in their name: " .. utf8.char(c), same)
		end
	end
	if #list == 0 then return end

	-- what fits many comes first, what gives them away comes late. What fits
	-- everybody says nothing, so it waits until there is nothing else
	local all = #others
	table.sort(list, function(a, b)
		local x, y = a.same == all and -1 or a.same, b.same == all and -1 or b.same
		if x ~= y then return x > y end
		return a.r < b.r
	end)
	local top = 1
	while top < 4 and list[top + 1] and (list[top + 1].same == all) == (list[1].same == all) do top = top + 1 end
	return list[math.random(top)]
end

local function Hint()
	local who, count = Subject()
	if not who then return end
	local h = Pick(who)
	if not h then
		-- everything has been said: from the start again
		hint.told = {}
		h = Pick(who)
		if not h then return end
	end
	hint.told[h.key], hint.last = true, h.key
	net.Start("hg_confusion_hint")
		net.WriteString(h.text)
		net.WriteBool(count > 1)
	net.Broadcast()
end

function MODE:RoundThink()
	local now = CurTime()
	if hint.round ~= zb.ROUND_BEGIN then hint = { round = zb.ROUND_BEGIN, told = {}, at = now + EVERY } end
	if now >= hint.at then
		hint.at = now + EVERY
		Hint()
	end
	return self.BaseClass.RoundThink(self)
end