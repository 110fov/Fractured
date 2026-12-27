-- Picked up with the physgun: whoever it is goes limp-legged off the floor and
-- hangs there kicking, clawing at the air and screaming like they are on fire
-- (autorun/server/hg_burn_scream.lua) until they are let go of.
--
-- hg_physgun_panic 0/1
-- hg_physgun_panic_test [player]   admins: lifts them up without a physgun, 6 s

hg = hg or {}
local cvOn = CreateConVar("hg_physgun_panic", "1", FCVAR_ARCHIVE, "People picked up with the physgun panic", 0, 1)
local held = {} -- [ragdoll] = who holds it

local M = hg.Motor
if not M or not M.Programs then return end
local T, sin, cos, rand = M.Tools, math.sin, math.cos, math.Rand

-- both arms and both legs at once and never in step; every now and then they look
-- down, grab at whatever has them, or kick out with both legs together
M.Prio.panic = 5
M.Programs.panic = function(m, t, now, dt, w, add)
	m.rate, m.gain, m.top = 13, 13, 900
	if now >= (m.moodEnds or 0) then
		m.mood = math.random(3) == 1 and "kick" or math.random(3) == 1 and "claw" or "swim"
		m.moodEnds = now + rand(0.7, 1.8)
		m.armRate, m.legRate = rand(9, 13), rand(10, 15)
		m.look = rand(-50, 50)
	end
	m.armAt = (m.armAt or 0) + dt * m.armRate
	m.legAt = (m.legAt or 0) + dt * m.legRate
	T.Tone(w, 0.85)
	w.kH = 0.6
	w.sf = 6 + 24 * sin(now * 3.1 + m.seed)
	w.sl = 20 * sin(now * 4.3 + m.seed * 2)
	w.st = 26 * sin(now * 3.7 + m.seed)
	w.hf = m.mood == "claw" and -30 or 34 * sin(now * 2.2 + m.seed)
	w.ht = m.look + 22 * sin(now * 6.1)
	for i = 1, 2 do
		local side = i == 1 and "R" or "L"
		local a = m.armAt * (i == 1 and 1 or 0.88) + i * 2.5 + m.seed
		if m.mood == "claw" then
			w["a" .. side], w["o" .. side] = 158 + 16 * sin(a * 1.4), 16
			w["e" .. side], w["w" .. side] = 48 + 42 * sin(a * 1.4 + 1), 24
		else
			w["a" .. side] = 96 + 62 * sin(a)
			w["o" .. side] = 46 + 34 * cos(a)
			w["e" .. side] = 40 + 34 * sin(a * 1.2 + 0.8)
			w["w" .. side] = 20 * sin(a * 1.7)
		end
		local b = m.legAt + (i == 1 and 0 or math.pi) * (m.mood == "kick" and 0.12 or 1) + m.seed
		w["h" .. side] = 42 + 46 * sin(b)
		w["b" .. side] = 58 + 46 * cos(b + 0.5)
		w["q" .. side] = 12 + 12 * sin(b * 0.7 + i)
		w["t" .. side] = 26
	end
	-- stays as long as somebody has them
	if held[m.rag] ~= nil then m.ends = now + 0.6 end
end

local function Aware(ply)
	local org = ply.organism
	return ply:Alive() and org and not org.otrub and not org.incapacitated and org.canmove ~= false
end

local function Begin(rag, by)
	local ply = hg.RagdollOwner(rag)
	if not cvOn:GetBool() or not IsValid(ply) or not Aware(ply) then return end
	if hg.StopRagdollStumble then hg.StopRagdollStumble(rag, "physgun") end
	if held[rag] == nil and not M.Start(rag, "panic", { ease = 0.25 }) then return end
	held[rag] = by or false
end

local function Finish(rag)
	if held[rag] == nil then return end
	held[rag] = nil
	if IsValid(rag) then
		local m = M.Get(rag)
		if m and m.name == "panic" then M.Stop(rag, 0.5) end
	end
end

hook.Add("Think", "hg_physgun_panic", function()
	if next(held) == nil then return end
	local now = CurTime()
	for rag in pairs(held) do
		local ply = IsValid(rag) and hg.RagdollOwner(rag)
		if not IsValid(ply) or not Aware(ply) then
			Finish(rag)
		else
			ply.hgTerror, ply.hgTerrorScream = now + 2.5, now + 0.3
			-- something stronger had the body for a moment
			if not M.Busy(rag, 5) then M.Start(rag, "panic", { ease = 0.25 }) end
		end
	end
end)

hook.Add("OnPhysgunPickup", "hg_physgun_panic", function(ply, ent)
	if IsValid(ent) and ent:IsRagdoll() then Begin(ent, ply) end
end)
hook.Add("PhysgunDrop", "hg_physgun_panic", function(_, ent) Finish(ent) end)
hook.Add("EntityRemoved", "hg_physgun_panic", function(ent) held[ent] = nil end)

-- Whoever may pick people up: they fall over first, and the beam, still on, takes
-- the body instead of a figure standing stiff in the air
local function MayLift(ply, who)
	if ply == who or not ply:IsPlayer() then return false end
	if ULib and ULib.ucl and ULib.ucl.query then return ULib.ucl.query(ply, "ulx physgunplayer") == true end
	return ply:IsAdmin()
end
-- the beam only takes hold on a fresh press, so the button is let go of for them for a
-- blink, and the falling body is kept in the beam meanwhile
local function KeepInBeam(ply, who, far)
	local name, ends = "hg_physgun_catch" .. ply:EntIndex(), CurTime() + 0.8
	local press = CurTime() + 0.09
	hook.Add("StartCommand", name, function(p, cmd)
		if p ~= ply then return end
		if CurTime() < press then cmd:RemoveKey(IN_ATTACK) return end
		hook.Remove("StartCommand", name)
	end)
	hook.Add("Think", name, function()
		local rag = IsValid(who) and who.FakeRagdoll
		local gun = IsValid(ply) and ply:GetActiveWeapon()
		if not IsValid(rag) or held[rag] ~= nil or CurTime() > ends
			or not IsValid(gun) or gun:GetClass() ~= "weapon_physgun" or (CurTime() > press + 0.1 and not ply:KeyDown(IN_ATTACK)) then
			hook.Remove("Think", name)
			hook.Remove("StartCommand", name)
			return
		end
		local bone = rag:LookupBone("ValveBiped.Bip01_Spine2")
		local phys = bone and rag:GetPhysicsObjectNum(math.max(rag:TranslateBoneToPhysBone(bone), 0))
		if not IsValid(phys) then return end
		local want = (ply:GetShootPos() + ply:GetAimVector() * far - phys:LocalToWorld(phys:GetMassCenter())) * 16
		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local p = rag:GetPhysicsObjectNum(i)
			if p == phys then p:SetVelocity(want) else p:SetVelocity(p:GetVelocity() * 0.7 + want * 0.3) end
		end
	end)
end

local function Lift(ply, ent)
	if not cvOn:GetBool() or not ent:IsPlayer() or not ent:Alive() or ent:InVehicle() then return end
	if ent:GetMoveType() ~= MOVETYPE_WALK or IsValid(ent.FakeRagdoll) or not MayLift(ply, ent) then return end
	if (ent.hgLiftFakeAt or 0) < CurTime() then
		ent.hgLiftFakeAt = CurTime() + 0.5
		ent.hgVoluntaryFakeAt = CurTime() -- no stumbling about first
		timer.Simple(0, function()
			if not IsValid(ply) or not IsValid(ent) or not ent:Alive() or IsValid(ent.FakeRagdoll) then return end
			local far = ply:GetShootPos():Distance(ent:WorldSpaceCenter())
			hg.Fake(ent, nil, nil, true)
			KeepInBeam(ply, ent, far)
		end)
	end
	return false
end
-- before ULX says yes. ULib brings its own hook library, and what was there before it comes
-- (Fractured often is) loses its place in the line: so once more when everything is loaded
local function Hook() hook.Remove("PhysgunPickup", "hg_physgun_panic") hook.Add("PhysgunPickup", "hg_physgun_panic", Lift, -2) end
Hook()
hook.Add("InitPostEntity", "hg_physgun_panic", function() timer.Simple(0, Hook) end)

concommand.Add("hg_physgun_panic_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local who = ply
	for _, p in player.Iterator() do
		if args[1] and string.find(string.lower(p:Nick()), string.lower(args[1]), 1, true) then who = p break end
	end
	if not IsValid(who) or not who:Alive() then return end
	who.hgVoluntaryFakeAt = CurTime()
	if not IsValid(who.FakeRagdoll) then hg.Fake(who, nil, nil, true) end
	local rag = who.FakeRagdoll
	if not IsValid(rag) then return end
	Begin(rag)
	local spine = rag:GetPhysicsObjectNum(1) or rag:GetPhysicsObject()
	local goal, name = spine:GetPos() + Vector(0, 0, 90), "hg_physgun_panic_test" .. who:EntIndex()
	local ends = CurTime() + 6
	hook.Add("Think", name, function()
		if not IsValid(rag) or not IsValid(spine) or CurTime() > ends then
			hook.Remove("Think", name)
			Finish(rag)
			return
		end
		spine:SetVelocity((goal - spine:GetPos()) * 6)
	end)
end)
