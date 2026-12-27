local MODE = MODE

for _, n in ipairs({ "rival_start", "rival_score", "rival_clue", "rival_down", "rival_show", "rival_pos", "rival_end" }) do util.AddNetworkString(n) end

local S = {} -- this round

local function Active()
	local round = CurrentRound()
	return round and round.name == "rivals" and zb.ROUND_STATE == 1
end

-- the name other people see
local function ShownName(ply)
	local n = ply.CurAppearance and ply.CurAppearance.AName
	if not isstring(n) or string.Trim(n) == "" then n = ply:Name() end
	return n
end

local function In(ply) return IsValid(ply) and ply:Alive() and not ply:GetNetVar("handcuffed", false) end

local function Rivals()
	local out = {}
	for _, r in ipairs(S.rivals or {}) do if IsValid(r) then out[#out + 1] = r end end
	return out
end

local function OtherOf(ply)
	for _, r in ipairs(S.rivals or {}) do if r ~= ply and IsValid(r) then return r end end
end

---------------------------------------------------------------------------
-- clues: what can be seen of somebody from the outside
---------------------------------------------------------------------------
local CLOTHES = {
	normal = "plain, everyday clothes", formal = "formal clothes", plaid = "a plaid shirt", striped = "something striped", young = "a young person's clothes",
	cold = "warm clothes", casual = "casual clothes", sweater_xmas = "a Christmas sweater", worker = "work clothes",
}
local function Colour(c)
	local h, s, v = ColorToHSV(Color(c.r or 255, c.g or 255, c.b or 255))
	if v < 0.2 then return "black" end
	if s < 0.16 then return v > 0.78 and "white" or "grey" end
	if h < 18 or h >= 340 then return v < 0.5 and "brown" or "red" end
	if h < 45 then return v < 0.6 and "brown" or "orange" end
	if h < 70 then return "yellow" end
	if h < 165 then return "green" end
	if h < 200 then return "light blue" end
	if h < 258 then return "blue" end
	if h < 300 then return "purple" end
	return "pink"
end

local FACTS = {
	{ "sex", function(p) return ThatPlyIsFemale(p) and true or false end, function(v) return v and "It is a woman." or "It is a man." end },
	{ "clothes", function(p)
		local a = p.CurAppearance
		return a and istable(a.AClothes) and CLOTHES[a.AClothes.main] or nil
	end, function(v) return "They are wearing " .. v .. "." end },
	{ "colour", function(p)
		local a = p.CurAppearance
		if not a or not a.AColor then return end
		-- (the men's plain clothes do not take on a colour)
		if istable(a.AClothes) and a.AClothes.main == "normal" and not ThatPlyIsFemale(p) then return end
		return Colour(a.AColor)
	end, function(v) return "Their clothes are " .. v .. "." end },
	{ "head", function(p) return p.rivalWorn.head end, function(v) return v and "They have something on their head." or "There is nothing on their head." end },
	{ "face", function(p) return p.rivalWorn.face end, function(v) return v and "They are wearing something on their face." or "Nothing on their face, not even glasses." end },
	{ "back", function(p) return p.rivalWorn.spine end, function(v) return v and "They are carrying something on their back." or "They are not carrying anything on their back." end },
	{ "long", function(p)
		local n = 0
		for _ in utf8.gmatch and utf8.gmatch(ShownName(p), "[^ ]") or string.gmatch(ShownName(p), "%a") do n = n + 1 end
		return n > 0 and n or nil
	end, function(v) return "There are " .. v .. " letters in their name." end },
	{ "first", function(p)
		local c = string.upper(string.sub(ShownName(p), 1, 1))
		if not string.match(c, "%a") then return end
		return c <= "M"
	end, function(v) return v and "Their name begins with a letter from A to M." or "Their name begins with a letter from N to Z." end },
}

local function LookAt(p)
	p.rivalWorn = { head = false, face = false, spine = false }
	local worn = p:GetNetVar("Accessories")
	if isstring(worn) then worn = { worn } end
	for _, n in pairs(istable(worn) and worn or {}) do
		local d = hg.Accessories and hg.Accessories[n]
		if d and p.rivalWorn[d.placement] ~= nil then p.rivalWorn[d.placement] = true end
	end
	local f = {}
	for _, fact in ipairs(FACTS) do
		local ok, v = pcall(fact[2], p)
		if ok then f[fact[1]] = v end
	end
	return f
end

local function Floor(from, to)
	local dz = to.z - from.z
	return dz > 90 and "above you" or dz < -90 and "below you" or "on your level"
end

-- text, and who it rules out
local function NextClue(ply)
	local B = S.book[ply]
	local other = OtherOf(ply)
	if not B or not In(other) then return end
	B.n = B.n + 1
	local left = {}
	for _, p in ipairs(B.suspects) do if IsValid(p) and not B.out[p] then left[#left + 1] = p end end

	local function Where()
		local d = math.Round(ply:GetPos():Distance(other:GetPos()) * 0.01905)
		return "Right now they are " .. d .. (d == 1 and " metre" or " metres") .. " from you, " .. Floor(ply:GetPos(), other:GetPos()) .. ".", {}
	end
	if B.n % 3 == 0 then return Where() end

	-- what they look like, as long as it rules somebody out and two are left. Weak ones first
	local about = LookAt(other)
	local best
	for _, fact in ipairs(FACTS) do
		local key, v = fact[1], about[fact[1]]
		if v ~= nil and not B.used[key] then
			local gone, keep = {}, 0
			for _, p in ipairs(left) do
				local pv = p ~= other and LookAt(p)[key]
				if p ~= other and pv ~= nil and pv ~= v then gone[#gone + 1] = p else keep = keep + 1 end
			end
			if #gone > 0 and keep >= 2 then
				local rank = #gone + math.random() * 2.5
				if not best or rank < best.rank then best = { rank = rank, key = key, text = fact[3](v), gone = gone } end
			end
		end
	end
	if best then
		B.used[best.key] = true
		return best.text, best.gone
	end
	if #left > 2 then
		local pool = {}
		for _, p in ipairs(left) do if p ~= other then pool[#pool + 1] = p end end
		local p = pool[math.random(#pool)]
		return "It is not " .. ShownName(p) .. ".", { p }
	end
	return Where()
end

local function GiveClue(ply, careless)
	if not Active() or not In(ply) or S.show then return end
	local text, gone = NextClue(ply)
	if not text then return end
	local B = S.book[ply]
	for _, p in ipairs(gone) do B.out[p] = true end
	net.Start("rival_clue")
	net.WriteString(text)
	net.WriteUInt(#gone, 7)
	for _, p in ipairs(gone) do net.WriteEntity(p) end
	net.WriteBool(careless or false)
	net.WriteFloat(B.at)
	net.Send(ply)
end

---------------------------------------------------------------------------
-- the score
---------------------------------------------------------------------------
local function SendScore(ply, text, pts, victim)
	local other = OtherOf(ply)
	net.Start("rival_score")
	net.WriteUInt(S.score[ply] or 0, 8)
	net.WriteUInt(other and S.score[other] or 0, 8)
	net.WriteString(text or "")
	net.WriteUInt(pts or 0, 3)
	net.WriteEntity(IsValid(victim) and victim or NULL)
	net.Send(ply)
end

local function KillerOf(victim, fallback)
	local most, who = 0, nil
	for a, harm in pairs(zb.HarmDone and zb.HarmDone[victim] or {}) do
		if IsValid(a) and a ~= victim and harm > most then most, who = harm, a end
	end
	if not who and IsValid(fallback) and fallback:IsPlayer() and fallback ~= victim then who = fallback end
	return who
end

local function Died(victim, attacker)
	if not S.ready or S.over then return end
	local who = KillerOf(victim, attacker)
	local wasRival = S.score[victim] ~= nil
	if who and S.score[who] then
		local pts = wasRival and MODE.RIVAL_WORTH or 1
		S.score[who] = S.score[who] + pts
		local list = S.kills[who]
		list[#list + 1] = { ShownName(victim), pts }
		SendScore(who, ShownName(victim), pts, victim)
		local other = OtherOf(who)
		if IsValid(other) and other ~= victim then
			SendScore(other)
			-- somebody saw something: every kill gives the other one a clue
			if CurTime() > (S.slip[who] or 0) then
				S.slip[who] = CurTime() + 12
				timer.Simple(math.Rand(3, 6), function() if S.ready and IsValid(other) then GiveClue(other, true) end end)
			end
		end
	end
	if wasRival then
		local other = OtherOf(victim)
		if IsValid(other) and other:Alive() then
			net.Start("rival_down")
			net.WriteEntity(victim)
			net.WriteString(ShownName(victim))
			net.WriteUInt(S.score[victim] or 0, 8)
			net.WriteBool(who == other)
			net.Send(other)
		end
	end
end
hook.Add("PlayerDeath", "HMCD_Rivals", function(victim, _, attacker)
	if not Active() then return end
	-- (who hurt them how much is added up a moment later)
	timer.Simple(0.12, function() if IsValid(victim) and Active() then Died(victim, attacker) end end)
end)
hook.Add("PlayerDisconnected", "HMCD_Rivals", function(ply)
	if not Active() or not S.ready or not S.score[ply] then return end
	local other = OtherOf(ply)
	if not IsValid(other) then return end
	net.Start("rival_down")
	net.WriteEntity(NULL)
	net.WriteString(ShownName(ply))
	net.WriteUInt(S.score[ply], 8)
	net.WriteBool(false)
	net.Send(other)
end)

---------------------------------------------------------------------------
-- the round
---------------------------------------------------------------------------
local function Clear()
	S = {}
	timer.Remove("HMCD_RivalsSetup")
	timer.Remove("HMCD_RivalsTick")
end
hook.Add("ZB_PreRoundStart", "HMCD_Rivals", Clear)

function MODE:Intermission()
	self.BaseClass.Intermission(self)
	-- nobody's assistant: both of them get their loadout
	for _, ply in player.Iterator() do if ply.isTraitor then ply.MainTraitor = true end end
end

local function Lookout(ply)
	if not IsValid(ply) or not ply:Alive() then return end
	local had = ply:HasWeapon("weapon_px4beretta")
	ply.noSound = true
	ply:SetSuppressPickupNotices(true)
	local gun = had and ply:GetWeapon("weapon_px4beretta") or ply:Give("weapon_px4beretta")
	if IsValid(gun) and gun.GetMaxClip1 then ply:GiveAmmo(gun:GetMaxClip1() * (had and 2 or 1), gun:GetPrimaryAmmoType(), true) end
	ply:SetSuppressPickupNotices(false)
	timer.Simple(0.1, function() if IsValid(ply) then ply.noSound = false end end)
end

local function Tick()
	if not Active() or not S.ready then return end
	local now = CurTime()
	for _, ply in ipairs(Rivals()) do
		local B = S.book[ply]
		if B and now >= B.at then
			B.at = now + MODE.RIVAL_EVERY
			GiveClue(ply)
		end
	end
	if S.show then
		for _, ply in ipairs(Rivals()) do
			local other = OtherOf(ply)
			if In(ply) and In(other) then
				net.Start("rival_pos", true)
				net.WriteVector(hg.GetCurrentCharacter(other):WorldSpaceCenter())
				net.Send(ply)
			end
		end
	end
end

local function Setup(tries)
	if not Active() then return end
	local list, others = {}, 0
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR and ply:Alive() then
			if ply.isTraitor then list[#list + 1] = ply else others = others + 1 end
		end
	end
	-- the base round may still be spawning people
	if (#list < 2 or others == 0) and tries < 12 then
		timer.Create("HMCD_RivalsSetup", 1, 1, function() Setup(tries + 1) end)
		return
	end
	S = { rivals = list, score = {}, kills = {}, book = {}, slip = {}, began = CurTime() }
	for _, ply in ipairs(list) do S.score[ply], S.kills[ply] = 0, {} end
	for _, ply in ipairs(list) do
		local B = { suspects = {}, out = {}, used = {}, n = 0, at = CurTime() + MODE.RIVAL_FIRST }
		for _, p in RandomPairs(player.GetAll()) do
			if p ~= ply and p:Team() ~= TEAM_SPECTATOR and p:Alive() then B.suspects[#B.suspects + 1] = p end
		end
		S.book[ply] = B
		net.Start("rival_start")
		net.WriteUInt(#B.suspects, 7)
		for _, p in ipairs(B.suspects) do
			net.WriteEntity(p)
			net.WriteString(ShownName(p))
		end
		net.WriteFloat(B.at)
		net.Send(ply)
	end
	S.ready = true
	timer.Create("HMCD_RivalsTick", 0.4, 0, Tick)
end

function MODE:RoundStart()
	Clear()
	local ok, err = pcall(self.BaseClass.RoundStart, self)
	if not ok then ErrorNoHalt("[rivals] base RoundStart failed: " .. tostring(err) .. "\n") end
	-- (their loadout is handed out first)
	timer.Simple(1.2, function()
		if not Active() then return end
		for _, ply in player.Iterator() do if ply.isGunner then Lookout(ply) end end
	end)
	timer.Create("HMCD_RivalsSetup", 1.6, 1, function() Setup(0) end)
end

local function Showdown()
	S.show = CurTime() + MODE.RIVAL_SHOWDOWN
	for _, ply in ipairs(Rivals()) do
		local other = OtherOf(ply)
		net.Start("rival_show")
		net.WriteEntity(other)
		net.WriteString(ShownName(other))
		net.WriteFloat(S.show)
		net.Send(ply)
	end
end

function MODE:ShouldRoundEnd()
	if S.over then return true end
	if not S.ready then
		-- nobody to count: do not hang here for the whole round
		return CurTime() > (zb.ROUND_START or CurTime()) + 30
	end
	local inside = {}
	for _, r in ipairs(Rivals()) do if In(r) then inside[#inside + 1] = r end end
	if #inside == 0 then S.why = 1 return true end

	local alive, up = 0, 0
	for _, p in player.Iterator() do
		if p:Alive() and p:Team() ~= TEAM_SPECTATOR and not p.isTraitor and not p.isPolice then
			alive = alive + 1
			if not (p.organism and p.organism.incapacitated) then up = up + 1 end
		end
	end
	-- the last ones are on the floor and will not get up: a moment to finish it, then it is over
	if alive > 0 and up == 0 then
		S.downAt = S.downAt or CurTime()
		if CurTime() - S.downAt > 25 then alive = 0 end
	else
		S.downAt = nil
	end
	if alive > 0 then return nil end

	if #inside > 1 and S.score[inside[1]] == S.score[inside[2]] then
		if not S.show then Showdown() end
		if CurTime() > S.show then S.why = 3 return true end
		return false
	end
	S.why = 2
	return true
end

-- who won: more kills; the same number and only one of them lives, that one
local function Winner()
	local list = Rivals()
	if #list == 0 then return end
	local inside = {}
	for _, r in ipairs(list) do if In(r) then inside[#inside + 1] = r end end
	if #inside == 0 then return end
	local best, tie
	for _, r in ipairs(list) do
		local s = S.score[r] or 0
		if not best or s > S.score[best] then best, tie = r, false
		elseif s == S.score[best] then
			if In(r) and not In(best) then best = r
			elseif In(r) == In(best) then tie = true end
		end
	end
	if tie or (S.score[best] or 0) == 0 then return end
	return best
end

function MODE:EndRound()
	if S.ready and not S.over then
		S.over = true
		local best = Winner()
		net.Start("rival_end")
		local list = Rivals()
		net.WriteUInt(#list, 3)
		for _, r in ipairs(list) do
			net.WriteEntity(r)
			net.WriteString(ShownName(r))
			net.WriteUInt(S.score[r] or 0, 8)
			net.WriteBool(r:Alive())
			local kills = S.kills[r] or {}
			net.WriteUInt(math.min(#kills, 31), 5)
			for i = 1, math.min(#kills, 31) do
				net.WriteString(kills[i][1])
				net.WriteUInt(kills[i][2], 3)
			end
		end
		net.WriteEntity(IsValid(best) and best or NULL)
		net.WriteUInt(S.why or 0, 3)
		net.Broadcast()
		if IsValid(best) then
			best:GiveExp(math.random(30, 45))
			best:GiveSkill(math.Rand(0.15, 0.3))
			best:SetPData("zb_hmcd_t_wins", best:GetPData("zb_hmcd_t_wins", 0) + 1)
		end
	end
	timer.Remove("HMCD_RivalsTick")
	timer.Remove("HMCD_RivalsSetup")
	self.BaseClass.EndRound(self)
end

-- the two of them owe nobody anything, and nobody owes them
function MODE.GuiltCheck(Attacker, Victim)
	if Attacker.isTraitor or Victim.isTraitor then return 0, false end
	return 1, false
end

-- for testing (admins): what the server knows
concommand.Add("rivals_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local out = IsValid(ply) and function(s) ply:PrintMessage(HUD_PRINTCONSOLE, s) end or print
	if args[1] == "clue" and Active() then for _, r in ipairs(Rivals()) do GiveClue(r) end end
	out("[rivals] active " .. tostring(Active()) .. ", ready " .. tostring(S.ready))
	for _, r in ipairs(Rivals()) do
		local n = 0
		for _ in pairs(S.book[r].out) do n = n + 1 end
		out(("  %s  score %d  suspects %d, ruled out %d"):format(ShownName(r), S.score[r], #S.book[r].suspects, n))
	end
end)