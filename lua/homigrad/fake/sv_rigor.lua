-- Rigor mortis, joint by joint.
--
-- What a body really does (Nysten's rule): limp at first. After about three hours the jaw and
-- the neck set, then the trunk and the arms, the legs, and last of all fingers and toes; all
-- of it is stiff after twelve. It stays like that for a day and a half and passes off in the
-- same order. Warmth makes it quicker and shorter, cold slower and longer, and somebody who
-- died worn out, choking or in a fit is stiff much sooner, because there was nothing left in
-- the muscles.
--
--   - the joints set the way the body lies there, a raised arm stays raised
--   - a joint that is bent by force gives way with a creak. Early on it sets once more, a
--     little weaker; later it stays loose
--   - fingers curl a little while they set
--
-- One hour of it takes hg_rigor_time / 12 seconds. The holding is done by the muscles of
-- sv_body_motor.lua, which leave a body that lies still alone.
--
-- rigor_test <hours>       superadmin: the body you look at has been dead for that long
-- rigor_test <hours> all   every body there is

hg = hg or {}
local M = hg.Motor
if not M then return end
hg.Rigor = hg.Rigor or {}
local R = hg.Rigor
R.list = R.list or {}
local list = R.list

local IsValid, CurTime = IsValid, CurTime
local rand, clamp = math.Rand, math.Clamp
local Smooth = M.Tools.Smooth

local cvTime = CreateConVar("hg_rigor_time", "600", FCVAR_ARCHIVE + FCVAR_NOTIFY, "Seconds after death until a body is stiff all over (it starts at a quarter of that, with the neck)", 30, 7200)
local cvOn -- made in autorun/server/hg_euphoria.lua

-- hours after death: begins, is there; how long after its beginning it goes away; how strong
local LASTS, FADES = 33, 9
local JOINTS = {
	head = { 2.8, 6, 0.95 },
	spine = { 4, 8, 1 },
	upR = { 4.6, 8, 1 }, upL = { 4.8, 8.2, 1 },
	foR = { 5.2, 9, 1 }, foL = { 5.4, 9.2, 1 },
	haR = { 7, 11, 0.9 }, haL = { 7.2, 11.2, 0.9 },
	thR = { 6.6, 10.5, 1 }, thL = { 6.8, 10.7, 1 },
	caR = { 7.6, 11.5, 1 }, caL = { 7.8, 11.7, 1 },
	ftR = { 9, 12, 0.9 }, ftL = { 9.2, 12.2, 0.9 },
}
local HAND = { 8.5, 12.5 }

local function Course(h, from, full)
	return Smooth((h - from) / (full - from)) * (1 - Smooth((h - from - LASTS) / FADES))
end

function R.On()
	cvOn = cvOn or GetConVar("hg_euphoria_rigor")
	return (not cvOn or cvOn:GetBool()) and (not hg.CorpseStiffeningEnabled or hg.CorpseStiffeningEnabled())
end

local function Outside()
	local sf = StormFox2 and StormFox2.Temperature and StormFox2.Temperature.Get
	local ok, t = pcall(function() return sf and sf() end)
	return ok and tonumber(t) or hg.MapTemps and hg.MapTemps[game.GetMap()] or 20
end

-- how quickly it goes with this one
local function Pace(org)
	local k = rand(0.85, 1.18)
	if not org then return k end
	local st = istable(org.stamina) and org.stamina or nil
	if st and tonumber(st[1]) then k = k * Lerp(clamp(st[1] / 120, 0, 1), 1.6, 1) end
	if org.seizureActive or (tonumber(org.tasered) or -1e9) > CurTime() - 30 then k = k * 1.5 end
	local t = tonumber(org.temperature) or 36.7
	return k * clamp(1 + (t - 36.7) * 0.12, 0.6, 1.5)
end

function R.Add(rag, org)
	if not IsValid(rag) or not rag:IsRagdoll() or list[rag] then return list[rag] end
	list[rag] = { hours = 0, at = CurTime(), pace = Pace(org), tones = {}, loose = {} }
	return list[rag]
end

local function Forget(rag, s)
	list[rag] = nil
	if not IsValid(rag) then return end
	local m = M.Get(rag)
	if m and m.data.rigor then M.Release(rag, 1.5) end
	if s.hand then rag:SetNWFloat("hgRigorHand", 0) end
end

-- hours it has been dead, in body time; nil when nothing is known about it
function R.Hours(rag)
	local s = list[rag]
	return s and s.hours or nil
end

-- what it feels like to somebody who takes hold of it
function R.Feel(rag)
	local s = list[rag]
	if not s or not R.On() then return end
	local t = s.tones
	local function v(key) return t[key] or 0 end
	local arms, legs = math.max(v("upR"), v("upL")), math.max(v("thR"), v("thL"))
	if next(s.loose) and arms + legs > 0.3 then return "Stiff, but somebody has bent it loose in places." end
	if s.hours > LASTS and v("head") < 0.6 then return "The stiffness is going out of it again." end
	if v("head") < 0.12 then return "Everything still moves freely." end
	if arms < 0.25 then return "The jaw and the neck are stiff, the arms still move." end
	if legs < 0.25 then return "The arms are stiff, the legs still bend." end
	if (s.hand or 0) < 0.6 then return "Stiff down to the legs, the fingers still give." end
	return "Stiff all over, like a board."
end

-- called by the muscles when a joint is bent further than it can take
function R.Broke(rag, key)
	local s = list[rag]
	if not s or (s.tones[key] or 0) < 0.25 then return end
	local early = s.hours < 8
	s.loose[key] = early and 0.6 or 0.12
	s.tones[key] = 0
	s.setAgain = s.setAgain or {}
	s.setAgain[key] = early and s.hours or nil
	if (s.creak or 0) < CurTime() then
		s.creak = CurTime() + 0.35
		rag:EmitSound("physics/body/body_medium_strain" .. math.random(3) .. ".wav", 58, math.random(72, 88), 0.55)
	end
end

local function Update(rag, s, now, warm, hour)
	local dt = now - s.at
	s.at = now
	local org = rag.organism
	local owner = rag.ply
	if IsValid(owner) and owner:IsPlayer() and owner:Alive() and owner.FakeRagdoll == rag then Forget(rag, s) return end -- brought back
	s.hours = s.hours + dt / hour * s.pace * warm
	local h, any = s.hours, false
	for key, j in pairs(JOINTS) do
		local v = Course(h, j[1], j[2]) * j[3]
		local loose = s.loose[key]
		if loose then
			local since = s.setAgain and s.setAgain[key]
			-- sets once more, slowly
			v = since and v * loose * Smooth((h - since) / 3) or v * loose
		end
		s.tones[key] = v
		if v > 0.03 then any = true end
	end
	local hand = math.Round(Course(h, HAND[1], HAND[2]), 1)
	if hand ~= (s.hand or 0) then
		s.hand = hand
		rag:SetNWFloat("hgRigorHand", hand)
	end
	local m = M.Get(rag)
	if any and not m then
		M.Hold(rag, { rigor = true, corpse = true, tones = s.tones, tone = 1, ease = 0.4, broke = R.Broke })
	elseif m and m.data.rigor and not any then
		M.Release(rag, 1)
	end
	if h > LASTS + FADES + 14 then Forget(rag, s) end
end

local nextLook, off = 0, false
hook.Add("Think", "hg_rigor", function()
	local now = CurTime()
	if now < nextLook then return end
	nextLook = now + 1
	if next(list) == nil then return end
	if not R.On() then
		-- (time goes on, only nothing is held)
		for rag, s in pairs(list) do
			s.at = now
			local m = IsValid(rag) and M.Get(rag)
			if m and m.data.rigor then M.Release(rag, 1) end
		end
		return
	end
	local warm = clamp(2 ^ ((Outside() - 20) / 12), 0.3, 2)
	local hour = cvTime:GetFloat() / 12
	for rag, s in pairs(list) do
		if not IsValid(rag) then list[rag] = nil else Update(rag, s, now, warm, hour) end
	end
end)

hook.Add("RagdollDeath", "hg_rigor", function(ply, rag)
	local org = IsValid(ply) and ply.organism
	timer.Simple(0, function()
		local body = IsValid(rag) and rag or IsValid(ply) and not ply:Alive() and (IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply:GetRagdollEntity())
		if IsValid(body) then R.Add(body, org or body.organism) end
	end)
end)
hook.Add("EntityRemoved", "hg_rigor", function(ent) list[ent] = nil end)
hook.Add("PostCleanupMap", "hg_rigor", function() for rag in pairs(list) do if not IsValid(rag) then list[rag] = nil end end end)

concommand.Add("rigor_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	local hours = tonumber(args[1])
	if not hours then
		for rag, s in pairs(list) do
			local msg = string.format("[rigor] %s: %.1f h, pace %.2f, %s", tostring(rag), s.hours, s.pace, R.Feel(rag) or "off")
			if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
		end
		return
	end
	local function One(rag)
		local s = R.Add(rag, rag.organism)
		if not s then return end
		s.hours, s.loose, s.setAgain = math.max(hours, 0), {}, nil
	end
	if args[2] == "all" or not IsValid(ply) then
		for _, rag in ipairs(ents.FindByClass("prop_ragdoll")) do
			local o = rag.ply
			if not (IsValid(o) and o:IsPlayer() and o:Alive() and o.FakeRagdoll == rag) then One(rag) end
		end
	else
		local tr = util.TraceHull({ start = ply:EyePos(), endpos = ply:EyePos() + ply:GetAimVector() * 200, filter = ply, mins = Vector(-8, -8, -8), maxs = Vector(8, 8, 8), mask = MASK_SHOT })
		if IsValid(tr.Entity) and tr.Entity:IsRagdoll() then One(tr.Entity) end
	end
end)