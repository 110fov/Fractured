local MODE = MODE
local Blocks = MODE.Blocks

--[[ What there is to fight over: a corner between every two blocks. Stand on it to take it, more people
	take it faster, and nobody takes it while two blocks are on it. Whoever holds one gets a point for it
	every now and then. Also here: the ammo crate at home, what a run of kills brings, the last minute
	and what happens when two blocks are level at the end. ]]

MODE.TurfSize = 170 -- how far from the middle still counts
MODE.TurfTake = 9 -- seconds it takes one person
MODE.TurfPay = 15 -- seconds a held corner needs for a point
MODE.OverTime = 60 -- seconds more when two blocks are level at the top
MODE.Runs = { -- kills in a row, and what they bring
	[3] = { "Your ammo is full again.", function(ply) MODE.Refill(ply) end },
	[5] = { "A vest and a helmet.", function(ply) if hg.AddArmor then hg.AddArmor(ply, "vest1") hg.AddArmor(ply, "helmet1") end end },
	[8] = { "A machine gun.", function(ply)
		local gun = ply:Give("weapon_m249")
		if IsValid(gun) and gun.GetMaxClip1 then ply:GiveAmmo(math.max(gun:GetMaxClip1(), 100), gun:GetPrimaryAmmoType(), true) end
	end },
}

util.AddNetworkString("nwar_call")
util.AddNetworkString("nwar_you")

local function Playing()
	local r = CurrentRound()
	return r and r.name == "nwar"
end

-- everybody hears it. t: the block it is about (3 = nobody's)
function MODE.Call(text, t, kind)
	net.Start("nwar_call")
		net.WriteString(text)
		net.WriteUInt(t or 3, 2)
		net.WriteUInt(kind or 0, 2)
	net.Broadcast()
end

---------------------------------------------------------------------------
-- where the corners are: placed with the point editor (NWAR_CORNER), or found
---------------------------------------------------------------------------
-- room to stand and level enough to paint on
local function Good(p, W)
	if #W.Reach(p, 56, 24) < 24 then return false end
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		local q = p + Vector(math.cos(a) * 120, math.sin(a) * 120, 0)
		local tr = util.TraceLine({ start = q + Vector(0, 0, 40), endpos = q - Vector(0, 0, 40), mask = MASK_SOLID_BRUSHONLY })
		if not tr.Hit or tr.StartSolid or math.abs(tr.HitPos.z - p.z) > 10 then return false end
	end
	return true
end

local PAIRS = { { 0, 2, 1 }, { 2, 1, 0 }, { 0, 1, 2 } } -- between the first two, away from the third
function MODE:FindTurf()
	local W, b = self.Walk, self.BlockBase
	if not (b[0] and b[1] and b[2]) then return {} end
	local own = self.BlockSpawns("NWAR_CORNER")
	if own then
		local out = {}
		for i = 1, math.min(#own, 3) do out[i] = own[i] end
		return out
	end

	W.Filter()
	if not zb.NWarArea or #zb.NWarArea < 200 then zb.NWarArea = W.Reach(b[0], 88, 2600) end
	local out = {}
	for i, pair in ipairs(PAIRS) do
		local A, B, C = b[pair[1]], b[pair[2]], b[pair[3]]
		local best, bs
		local apart = A:Distance(B)
		for _, p in ipairs(zb.NWarArea) do
			local da, db, dc = p:Distance(A), p:Distance(B), p:Distance(C)
			if da > 500 and db > 500 and dc > 500 then
				local s = -math.abs(da - db) - 0.4 * (da + db - apart) + 0.1 * math.min(dc, 2000)
				for _, o in ipairs(out) do s = s - math.max(1000 - p:Distance(o), 0) * 2 end
				if (not bs or s > bs) and Good(p, W) then best, bs = p, s end
			end
		end
		if best then
			local close = false
			for _, o in ipairs(out) do if best:Distance(o) < 420 then close = true end end
			if not close then out[#out + 1] = best end
		end
	end
	return out
end

local function Clear()
	for _, e in ipairs(MODE.TurfProps or {}) do if IsValid(e) then e:Remove() end end
	MODE.TurfProps, MODE.Turf = {}, {}
	SetGlobalInt("NWar_Corners", 0)
	SetGlobalBool("NWar_Double", false)
	SetGlobalBool("NWar_Over", false)
end

local function Prop(model, pos, ang)
	local e = ents.Create("prop_dynamic")
	if not IsValid(e) then return end
	e:SetModel(model)
	e:SetPos(pos)
	e:SetAngles(ang)
	e:SetKeyValue("solid", "6")
	e:Spawn()
	MODE.TurfProps[#MODE.TurfProps + 1] = e
	return e
end

function MODE:SetupTurf()
	Clear()
	local mid = (self.BlockBase[0] or vector_origin) + (self.BlockBase[1] or vector_origin) + (self.BlockBase[2] or vector_origin)
	mid = mid / 3
	for i, pos in ipairs(self:FindTurf()) do
		self.Turf[i] = { pos = pos, owner = 3, by = 3, k = 0, pay = 0 }
		local out = pos - mid
		out.z = 0
		out = out:LengthSqr() > 1 and out:GetNormalized() or Vector(1, 0, 0)
		local bar = pos + out * 128
		local tr = util.TraceLine({ start = bar + Vector(0, 0, 40), endpos = bar - Vector(0, 0, 60), mask = MASK_SOLID_BRUSHONLY })
		if tr.Hit and not tr.StartSolid then bar = tr.HitPos end
		Prop("models/props_c17/oildrum001.mdl", bar, Angle(0, math.random(0, 359), 0))
		SetGlobalVector("NWar_CPos" .. i, pos)
		SetGlobalVector("NWar_CBar" .. i, bar)
		SetGlobalInt("NWar_CO" .. i, 3)
		SetGlobalInt("NWar_CT" .. i, 3)
		SetGlobalFloat("NWar_CK" .. i, 0)
		SetGlobalBool("NWar_CF" .. i, false)
	end
	SetGlobalInt("NWar_Corners", #self.Turf)

	-- the ammo at home, a few steps from the middle so that nobody comes back inside it
	for t = 0, 2 do
		local spots, base = self.BlockSpots[t], self.BlockBase[t]
		if spots and #spots > 12 then
			local at = spots[8]
			for i = #spots, 1, -1 do
				if spots[i]:DistToSqr(at) < 52 * 52 then table.remove(spots, i) end
			end
			local crate = Prop("models/items/ammocrate_smg1.mdl", at + Vector(0, 0, 15), Angle(0, (at - base):Angle().y + 180, 0))
			if IsValid(crate) then crate:SetColor(ColorAlpha(Blocks[t].color, 255)) end
			SetGlobalVector("NWar_Crate" .. t, at)
		else
			SetGlobalVector("NWar_Crate" .. t, vector_origin)
		end
	end
end

---------------------------------------------------------------------------
-- taking and holding them
---------------------------------------------------------------------------
local TICK = 0.25
local function Where(ply) return IsValid(ply.FakeRagdoll) and ply.FakeRagdoll:GetPos() or ply:GetPos() end

local function Taken(i, c, t, who)
	c.owner, c.by, c.k, c.pay = t, 3, 0, CurTime() + MODE.TurfPay
	MODE.AddScore(t, 1)
	MODE.Call("The " .. Blocks[t].name .. " block took corner " .. string.char(64 + i) .. ".", t, 1)
	sound.Play("player/sprayer.wav", c.pos + Vector(0, 0, 30), 80, 96, 1)
	for _, ply in ipairs(who) do
		ply.NWarTurf = (ply.NWarTurf or 0) + 1
		if ply.GiveExp then ply:GiveExp(4) end
	end
end

local function Corner(i, c)
	local on, n, who = {}, 0, {}
	local size = MODE.TurfSize * MODE.TurfSize
	for _, ply in player.Iterator() do
		local t = ply.NWarTeam
		if t and Blocks[t] and ply:Alive() and not (ply.organism and ply.organism.otrub) then
			local p = Where(ply)
			local dx, dy = p.x - c.pos.x, p.y - c.pos.y
			if dx * dx + dy * dy < size and math.abs(p.z - c.pos.z) < 90 then
				if not on[t] then on[t] = 0 n = n + 1 end
				on[t] = on[t] + 1
				who[#who + 1] = ply
			end
		end
	end

	local step = TICK / MODE.TurfTake
	if n == 1 then
		local t = next(on)
		if t == c.owner then
			c.k = math.max(c.k - step * 2.5, 0)
		elseif c.by ~= t and c.k > 0 then
			c.k = math.max(c.k - step * 2, 0) -- first undo what the others did
		else
			c.by = t
			c.k = c.k + step * (1 + 0.45 * (on[t] - 1))
			if c.k >= 1 then Taken(i, c, t, who) end
		end
	elseif n == 0 then
		c.k = math.max(c.k - step * 0.6, 0)
	end
	if c.k <= 0 then c.by = 3 end

	if c.owner < 3 and CurTime() >= c.pay then
		c.pay = CurTime() + MODE.TurfPay
		MODE.AddScore(c.owner, 1)
	end

	SetGlobalInt("NWar_CO" .. i, c.owner)
	SetGlobalInt("NWar_CT" .. i, c.by)
	SetGlobalFloat("NWar_CK" .. i, math.Round(c.k, 3))
	SetGlobalBool("NWar_CF" .. i, n > 1)
end

---------------------------------------------------------------------------
-- the last minute, and a draw
---------------------------------------------------------------------------
-- the block ahead, or nil when two are level; and by how much
local function Leader()
	local best, who, second = -1, nil, -1
	for t = 0, 2 do
		local s = GetGlobalInt("NWar_Score" .. t, 0)
		if s > best then second, best, who = best, s, t elseif s > second then second = s end
	end
	if best == second or best <= 0 then return nil, 0 end
	return who, best - second
end
MODE.Leader = Leader

local function Clock()
	local left = (zb.ROUND_START or CurTime()) + (zb.ROUND_TIME or 0) - CurTime()
	if left < 60 and not MODE.LastMinute then
		MODE.LastMinute = true
		SetGlobalBool("NWar_Double", true)
		MODE.Call("Last minute. Every kill counts double.", 3, 2)
	end
	if left < 1.2 and not MODE.InOver and not Leader() then
		MODE.InOver = true
		SetGlobalBool("NWar_Over", true)
		hg.UpdateRoundTime((zb.ROUND_TIME or 0) + MODE.OverTime)
		MODE.Call("Level at the top. The next block to lead wins.", 3, 2)
	end

	local who, by = Leader()
	if who and who ~= MODE.WasAhead and by >= 2 and CurTime() > (MODE.NextAhead or 0) then
		if MODE.WasAhead then MODE.Call("The " .. Blocks[who].name .. " block takes the lead.", who, 0) end
		MODE.WasAhead, MODE.NextAhead = who, CurTime() + 8
	end
end

timer.Create("NWar_Turf", TICK, 0, function()
	if zb.ROUND_STATE ~= 1 or not Playing() or not MODE.Turf then return end
	for i, c in ipairs(MODE.Turf) do Corner(i, c) end
	Clock()
end)

function MODE.TurfReset()
	MODE.LastMinute, MODE.InOver, MODE.WasAhead, MODE.NextAhead = nil, nil, nil, nil
	for _, ply in player.Iterator() do ply.NWarTurf = 0 end
end

hook.Add("ZB_PreRoundStart", "NWar_Turf", function() if MODE.TurfProps and #MODE.TurfProps > 0 then Clear() end end)

---------------------------------------------------------------------------
-- the crate at home
---------------------------------------------------------------------------
timer.Create("NWar_Crate", 1.5, 0, function()
	if zb.ROUND_STATE ~= 1 or not Playing() then return end
	for _, ply in player.Iterator() do
		local t = ply.NWarTeam
		if not t or not ply:Alive() or IsValid(ply.FakeRagdoll) then continue end
		local at = GetGlobalVector("NWar_Crate" .. t, vector_origin)
		if at == vector_origin or ply:GetPos():DistToSqr(at) > 130 * 130 then continue end
		if CurTime() - (ply.NWarLastHit or 0) < 5 then continue end
		if MODE.Refill(ply) then
			ply:EmitSound("items/ammo_pickup.wav", 65, 100, 0.7)
			MODE.Note(ply, "Ammo filled up.", t)
		end
	end
end)

---------------------------------------------------------------------------
-- a kill: what it is worth, and what a run of them brings
---------------------------------------------------------------------------
function MODE.Killed(killer, victim, run, dist)
	local pts, extra = 1, nil
	if run >= 5 then pts, extra = 3, "You ended a run of " .. run
	elseif run >= 3 then pts, extra = 2, "You ended a run of " .. run end
	if GetGlobalBool("NWar_Double", false) then pts = pts * 2 end
	if not extra then
		if killer.NWarNemesis == victim then extra = "Paid back"
		elseif dist >= 45 then extra = "From " .. dist .. " metres" end
	end
	if killer.NWarNemesis == victim then killer.NWarNemesis = nil end
	victim.NWarNemesis = killer
	MODE.AddScore(killer.NWarTeam, pts)

	net.Start("nwar_you")
		net.WriteEntity(victim)
		net.WriteUInt(math.min(pts, 15), 4)
		net.WriteString(extra or "")
	net.Send(killer)

	local s = killer.NWarStreak or 0
	local r = MODE.Runs[s]
	if r and killer:Alive() then
		timer.Simple(0.4, function()
			if not IsValid(killer) or not killer:Alive() or not Playing() then return end
			r[2](killer)
			MODE.Note(killer, s .. " in a row. " .. r[1], killer.NWarTeam)
		end)
	end
	if s == 5 or s > 5 and s % 5 == 0 then
		MODE.Call(MODE.NameOf(killer) .. " has " .. s .. " in a row. Ending it is worth 3.", killer.NWarTeam, 0)
	elseif run >= 5 then
		MODE.Call(MODE.NameOf(killer) .. " stopped " .. MODE.NameOf(victim) .. ".", killer.NWarTeam, 0)
	end
end

function MODE.NameOf(ply)
	local name = ply.GetPlayerName and ply:GetPlayerName()
	if not isstring(name) or name == "" then name = ply:Name() end
	return name
end