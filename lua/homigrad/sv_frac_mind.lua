-- What only one person sees and hears: the mode Strange, and people who are schizophrenic.
--   Strange (modes/strange): everybody, now and then, quietly. Three dead bodies seen, and the
--   mind goes: from then on it is a lot more, and it can touch you
--   Homicide: with 15 karma or less you may start the round like that. They cry a lot, and
--   killing them costs no karma (guilt/sv_guilt.lua)
-- The figures are the ones of Homicide Fractured (hg.FracGhost, cl_frac_ghosts.lua), the rest is
-- in cl_frac_mind.lua.
-- (admin) hg_mind schizo|<one of WHAT or a figure> [part of a name]

util.AddNetworkString("frac_mind")

local rand, random = math.Rand, math.random
local KARMA, CHANCE = 15, 0.4 -- so little, this likely
local BODIES = 3              -- seen in Strange until it starts

local WHAT = { crawl = 1, allseer = 2, song = 3, laugh = 4, cry = 5, phrase = 6, stop = 7 }

local function Family()
	local r = CurrentRound and CurrentRound()
	return istable(r) and (r.name == "hmcd" or zb.IsHomicideFamily and zb.IsHomicideFamily(r.name, r.base)) and r or nil
end
local function Strange()
	local r = CurrentRound and CurrentRound()
	return istable(r) and r.name == "strange"
end

local function Tell(ply, what, ent)
	net.Start("frac_mind")
	net.WriteUInt(WHAT[what], 4)
	if what == "crawl" then net.WriteEntity(ent) end
	net.Send(ply)
end

local DOUBT = {
	"Was that really them?",
	"Did anybody else hear that?",
	"They were standing right there.",
	"Is this one real?",
	"That was my own face.",
	"Nobody said anything. Nobody said anything.",
	"Count them again. There is one too many.",
	"They only move when I don't look.",
	"I know that voice. They're dead.",
}
local function Doubt(ply)
	if ply.Notify and not (ply.organism and ply.organism.otrub) then pcall(ply.Notify, ply, DOUBT[random(#DOUBT)], 0, nil, 1, nil, Color(190, 186, 178, 255)) end
end

-- a body lying about that nobody holds, not too near
local function Corpse(ply)
	local list = {}
	for _, e in ipairs(ents.FindInSphere(ply:GetPos(), 1000)) do
		if e:GetClass() == "prop_ragdoll" and e:GetPos():DistToSqr(ply:GetPos()) > 300 * 300 and not e:GetNoDraw() and not e:IsPlayerHolding() then
			local o = hg.RagdollOwner and hg.RagdollOwner(e)
			if not (IsValid(o) and o:Alive() and o.FakeRagdoll == e) then list[#list + 1] = e end
		end
	end
	return list[random(math.max(#list, 1))]
end

-- somebody says "behind you". Turn round (cl_frac_ghosts.lua, blackbehind)
local function Behind(ply)
	if not hg.FracGhost(ply, "blackbehind") then return false end
	net.Start("ZC_WeirdSound")
	net.WriteString("behind.ogg")
	net.WriteVector(ply:EyePos() - ply:GetForward() * 34)
	net.WriteUInt(70, 8) net.WriteUInt(random(94, 100), 8) net.WriteFloat(0.75)
	net.Send(ply)
end

-- weight without, weight with it
local EVENTS = {
	{ "self", 5, 5 }, { "watch", 4, 5 }, { "cry", 5, 4 }, { "laugh", 2.5, 3 }, { "phrase", 2, 7 }, { "crawl", 2.5, 3 },
	{ "behind", 1.6, 2 }, { "allseer", 0.5, 0.7 }, { "doubt", 0, 4 },
	{ "pass", 0.4, 6 }, { "peek", 0.8, 4 }, { "follow", 0, 3 }, { "crowd", 0, 2.5 }, { "blackcharge", 0, 2.4 },
}
local function Do(ply, what)
	if what == "behind" then return Behind(ply) ~= false end
	if what == "doubt" then Doubt(ply) return true end
	if what == "crawl" then
		local e = Corpse(ply)
		if not IsValid(e) then return false end
		Tell(ply, "crawl", e)
		return true
	end
	if what == "allseer" then
		-- once a round is enough of it
		if ply.hgSeen then return false end
		ply.hgSeen = true
	end
	if WHAT[what] then Tell(ply, what) return true end
	return hg.FracGhost(ply, what)
end
-- Homicide Fractured has its own figures (sh_weirdevents.lua); these come on top of them there,
-- the more of them the further the round has come apart
local FRACTURED = { "crawl", "crawl", "phrase", "phrase", "cry", "laugh", "self", "watch", "allseer" }
local function Fractured()
	return zb.CROUND == "fractured" and (hg.FracDecay and hg.FracDecay() or 0) or 0
end
local function Any(ply)
	local col, total = ply.hgSchizo and 3 or 2, 0
	for _, e in ipairs(EVENTS) do total = total + e[col] end
	for _ = 1, 4 do
		local r = rand(0, total)
		for _, e in ipairs(EVENTS) do
			r = r - e[col]
			if r <= 0 then if Do(ply, e[1]) then return e[1] end break end
		end
	end
end

function hg.SetSchizo(ply, on, why)
	if not IsValid(ply) or (ply.hgSchizo and true or false) == (on and true or false) then return end
	ply.hgSchizo = on and (why or "test") or nil
	ply:SetNWBool("frac_schizo", on and true or false)
	if on then
		ply.hgNextMind, ply.hgNextCry, ply.hgNextSong = CurTime() + rand(5, 10), CurTime() + rand(12, 30), CurTime() + rand(110, 170)
		if not ply:IsBot() then
			timer.Simple(1.5, function() if IsValid(ply) and ply:Alive() and ply.hgSchizo then Tell(ply, "song") end end)
		end
	elseif not ply:IsBot() then Tell(ply, "stop") end
end

-- they cry, and everybody hears it
local SOBS = {
	{ "armartery/male/sob_1.mp3", "armartery/male/sob_2.mp3", "armartery/male/sob_3.mp3" },
	{ "armartery/female/femalecry.mp3", "armartery/female/sob_1.mp3", "armartery/female/sob_2.mp3" },
}
local function Weep(ply)
	local org = ply.organism
	if org and (org.otrub or (org.o2 and org.o2[1] or 30) < 6) then return end
	local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
	local set = SOBS[ThatPlyIsFemale and ThatPlyIsFemale(ply) and 2 or 1]
	ent:EmitSound(set[random(#set)], 66, random(94, 104), 0.8, CHAN_VOICE)
end

local function Seen(ply)
	ply.hgBodies = ply.hgBodies or {}
	local eye, aim = ply:EyePos(), ply:GetAimVector()
	for _, e in ipairs(ents.FindInSphere(eye, 650)) do
		if e:GetClass() == "prop_ragdoll" and not ply.hgBodies[e] then
			local o = hg.RagdollOwner and hg.RagdollOwner(e)
			local to = e:WorldSpaceCenter() - eye
			if not (IsValid(o) and o:Alive() and o.FakeRagdoll == e) and to:GetNormalized():Dot(aim) > 0.7 and not util.TraceLine({ start = eye, endpos = e:WorldSpaceCenter(), mask = MASK_OPAQUE }).Hit then ply.hgBodies[e] = true end
		end
	end
	return table.Count(ply.hgBodies)
end

timer.Create("frac_mind", 1, 0, function()
	if not zb or zb.ROUND_STATE ~= 1 then return end
	local now, strange = CurTime(), Strange()
	for _, ply in player.Iterator() do
		if not ply:Alive() then continue end
		if strange and not ply.hgSchizo and Seen(ply) >= BODIES then hg.SetSchizo(ply, true, "strange") end
		if ply.hgSchizo and now >= (ply.hgNextCry or 0) then
			ply.hgNextCry = now + (ply.hgSchizo == "karma" and rand(16, 38) or rand(50, 110))
			Weep(ply)
		end
		local decay = Fractured()
		if decay > 0.12 and not ply.hgSchizo and not ply:IsBot() then
			if now >= (ply.hgNextMind or now + 1) then Do(ply, FRACTURED[random(#FRACTURED)]) end
			if now >= (ply.hgNextMind or 0) then ply.hgNextMind = now + rand(38, 80) * (1.25 - decay * 0.6) end
			continue
		end
		if ply:IsBot() or not (strange or ply.hgSchizo) then continue end
		if not ply.hgNextMind then ply.hgNextMind = now + rand(25, 45) end
		if now >= ply.hgNextMind then
			local did = Any(ply)
			ply.hgNextMind = now + (not did and 4 or ply.hgSchizo and rand(12, 27) or rand(26, 58))
		end
		if ply.hgSchizo and now >= (ply.hgNextSong or 0) then
			ply.hgNextSong = now + rand(130, 220)
			Tell(ply, "song")
		end
	end
end)

local function Clear()
	for _, p in player.Iterator() do
		hg.SetSchizo(p, false)
		p.hgBodies, p.hgNextMind, p.hgSeen = nil, nil, nil
	end
end
hook.Add("ZB_EndRound", "frac_mind", Clear)
hook.Add("ZB_StartRound", "frac_mind", function()
	Clear()
	timer.Create("frac_mind_karma", 4, 1, function()
		if not Family() or zb.ROUND_STATE ~= 1 then return end
		for _, p in player.Iterator() do
			if p:Alive() and p:Team() ~= TEAM_SPECTATOR and (p.Karma or 100) <= KARMA and random() < CHANCE then hg.SetSchizo(p, true, "karma") end
		end
	end)
end)
hook.Add("PlayerDeath", "frac_mind", function(ply) timer.Simple(0, function() if IsValid(ply) then hg.SetSchizo(ply, false) end end) end)

concommand.Add("hg_mind", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local who = ply
	if args[2] then for _, p in player.Iterator() do if p:Nick():lower():find(args[2]:lower(), 1, true) then who = p end end end
	if not IsValid(who) then return end
	if args[1] == "schizo" then hg.SetSchizo(who, not who.hgSchizo) return end
	who.ZC_GhostUntil, who.hgSeen = 0, nil
	if not Do(who, args[1] or "self") and IsValid(ply) then ply:ChatPrint("[mind] not here, not now") end
end)
hg.MindDo = Do