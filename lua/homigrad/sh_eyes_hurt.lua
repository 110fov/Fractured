-- Something in the eyes: gas from a gas pistol (acid uses the same). They stumble about with
-- both hands over their eyes. Where to is still theirs, but they can't see where that is.
--
--   how bad it is        E.K(ply) 0..1, the same on server and client, so walking is not corrected
--   the body and feet    cl_overdose_pose.lua (feet that are flung after the body)
--   the hands            gesture "hurteyes" (sh_gestures.lua)
--   what they see        cl_eyes_hurt.lua
--
-- hg.HurtEyes(ply, kind, k, seconds)   server
-- With acid (sh_acid.lua) it does not get better, and afterwards the eyes stay gone:
--   E.Blind(ply)         until they respawn
--   E.Sight(ply) 0..1    how bad what they see is
-- eyes_test [gas|acid|off] [0-1] [player]   (admin)

hg = hg or {}
hg.EyesHurt = hg.EyesHurt or {}
local E = hg.EyesHurt
E.GAS, E.ACID = 1, 2

local IsValid, CurTime = IsValid, CurTime
local clamp, min, max, sin = math.Clamp, math.min, math.max, math.sin
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

function E.Kind(ply) return ply:GetNWInt("hgEyesKind", 1) end
-- at once, stays, and then lets go bit by bit
function E.K(ply)
	local len = ply:GetNWFloat("hgEyesLen", 0)
	if len <= 0 then return 0 end
	local u = (CurTime() - ply:GetNWFloat("hgEyesAt", 0)) / len
	if u < 0 or u >= 1 then return 0 end
	local ends = E.Kind(ply) == E.ACID and 0.9 or 0.38
	return ply:GetNWFloat("hgEyesK", 0) * Smooth(u * len / 0.12) * (1 - Smooth((u - ends) / (1 - ends)))
end
function E.Blind(ply) return ply:GetNWBool("hgBlind", false) end
function E.Sight(ply) return max(E.K(ply), E.Blind(ply) and 1 or 0) end
-- the hands are over the eyes and good for nothing else
-- (gas: for as long as they stumble about)
function E.Holds(kind) return kind == E.GAS and 0.16 or 0.42 end
function E.Holding(ply) local k = E.K(ply) return k > 0 and k > E.Holds(E.Kind(ply)) end

local function Standing(ply)
	return ply:Alive() and not ply:InVehicle() and ply:GetMoveType() == MOVETYPE_WALK
		and not IsValid(ply:GetNWEntity("FakeRagdoll")) and not (SERVER and IsValid(ply.FakeRagdoll))
end

hook.Add("Move", "hg_eyes_hurt", function(ply, mv)
	local k = E.K(ply)
	if k < 0.05 or ply:GetNWFloat("hgOD", 0) > 0.06 or not ply:IsOnGround() or not Standing(ply) or ply:WaterLevel() > 1 then return end
	local O = hg.Overdose
	if not O or not O.Stagger then return end
	local yaw = Angle(0, mv:GetMoveAngles().y, 0)
	local own = yaw:Forward() * mv:GetForwardSpeed() + yaw:Right() * mv:GetSideSpeed()
	local top = min(mv:GetMaxClientSpeed(), Lerp(k, 400, 125))
	local l = own:Length()
	-- acid: it drives them on, whatever the pain does to their walking otherwise
	if l > 15 and E.Kind(ply) == E.ACID and k > 0.3 then
		own:Mul(155 / l) l = 155
	elseif l > top and l > 0 then own:Mul(top / l) l = top end
	local push, much, turn = O.Stagger(ply, CurTime() * 1.15, 0.25 + 0.6 * k, l > 15 and own or nil)
	local w = Smooth(k * 2)
	own:Rotate(Angle(0, turn * w, 0))
	own:Mul(Lerp(w, 1, much))
	own:Add(push * (w * 0.9))
	-- gas: they hardly decide any more where the feet go. Something pulls them one way, then another,
	-- also when they would rather stand still (the same on server and client: only time and who it is)
	if E.Kind(ply) == E.GAS then
		local t, id = CurTime(), ply:EntIndex()
		own:Mul(Lerp(w, 1, 0.62))
		local a = sin(t * 0.83 + id * 1.7) * 2.6 + sin(t * 0.31 + id * 4.1) * 3.4
		own:Add(Vector(math.cos(a), sin(a), 0) * (64 * w * (0.62 + 0.38 * sin(t * 1.9 + id))))
	end
	local n = own:Length()
	if n < 2 and l < 2 then return end
	mv:SetForwardSpeed(own:Dot(yaw:Forward()))
	mv:SetSideSpeed(own:Dot(yaw:Right()))
	mv:SetMaxSpeed(max(n, 1))
	mv:SetMaxClientSpeed(max(n, 1))
end)

hook.Add("StartCommand", "hg_eyes_hurt", function(ply, cmd)
	if not E.Holding(ply) or not ply:Alive() or not Standing(ply) then return end
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:RemoveKey(IN_RELOAD)
	cmd:RemoveKey(IN_SPEED)
end)

hook.Add("PlayerSwitchWeapon", "hg_eyes_hurt", function(ply, _, new)
	if IsValid(new) and new:GetClass() ~= "weapon_hands_sh" and ply:Alive() and E.Holding(ply) and Standing(ply) then return true end
end)

if CLIENT then return end

local rand, random = math.Rand, math.random
local SAY = {
	{ "MY EYES!", "I can't see! I can't see anything!", "It burns... it burns...", "Gas... get it out of my eyes!", "I can't open them..." },
	{ "MY EYES! MY FACE!", "IT'S EATING MY SKIN!", "I CAN'T SEE! SOMEBODY HELP ME!" },
}
local BETTER = { "I can almost open them again...", "Everything's blurry... but it's coming back.", "Still stings like hell..." }

-- a scream when it gets them, then they sob and cry for as long as it burns (recorded voices; the
-- mouth moves with them)
local CRIES = {
	male = { "armartery/male/sob_1.mp3", "armartery/male/sob_2.mp3", "armartery/male/sob_3.mp3" },
	female = { "armartery/female/femalecry.mp3", "armartery/female/sob_1.mp3", "armartery/female/sob_2.mp3", "armartery/female/sob_3.mp3" },
}
local function Hush(ply)
	local s = ply.hgEyesVoice
	ply.hgEyesVoice = nil
	if s and IsValid(s[1]) then s[1]:StopSound(s[2]) end
end
local function Cry(ply, scream)
	local now = CurTime()
	ply.hgEyesCry = now + (scream and rand(2.6, 3.6) or rand(4.4, 6.2))
	if not scream and (ply.hgVoiceBusy or 0) > now then ply.hgEyesCry = now + 1 return end
	local sex = ThatPlyIsFemale and ThatPlyIsFemale(ply) and "female" or "male"
	local ent = hg.GetCurrentCharacter(ply)
	if not IsValid(ent) then return end
	Hush(ply)
	local snd = scream and "zcitysnd/" .. sex .. "/pain_" .. random(8) .. ".mp3" or CRIES[sex][random(#CRIES[sex])]
	ply.hgEyesVoice = { ent, snd }
	ent:EmitSound(snd, scream and 82 or 72, random(96, 104), 1, CHAN_VOICE)
end

function hg.HurtEyes(ply, kind, k, len)
	if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
	local org = ply.organism
	if not org then return end
	kind, k = kind or E.GAS, clamp(k or 1, 0, 1)
	local left = E.K(ply)
	if left > k then k = left end
	ply:SetNWInt("hgEyesKind", kind)
	ply:SetNWFloat("hgEyesK", k)
	-- (more of it while the hands are there already: they stay where they are, it only lasts longer)
	ply:SetNWFloat("hgEyesAt", CurTime() - (left > 0.3 and 0.13 or 0))
	ply:SetNWFloat("hgEyesLen", len or 12)
	ply.hgEyesTold, ply.hgEyesCough = nil, CurTime() + rand(0.6, 1.4)
	ply.suiciding = false
	if org.otrub then return end
	if IsValid(ply.hgEyesNoSwitch) then ply.hgEyesNoSwitch = nil end
	local wep = ply:GetActiveWeapon()
	if k > E.Holds(kind) and Standing(ply) and IsValid(wep) and wep:GetClass() ~= "weapon_hands_sh" and ply:HasWeapon("weapon_hands_sh") then
		ply:SelectWeapon("weapon_hands_sh")
	end
	if kind == E.GAS and left < 0.3 then
		Cry(ply, true)
		ply.hgEyesCough = CurTime() + rand(2.4, 3.4)
	end
	if ply.Notify and left < 0.3 then ply:Notify(SAY[kind][random(#SAY[kind])], 6, "eyes_hurt", 0) end
end

function E.Clear(ply)
	ply:SetNWFloat("hgEyesLen", 0)
	Hush(ply)
	local s = hg.Gestures and hg.Gestures.on and hg.Gestures.on[ply]
	if s and s.o.name == "hurteyes" then hg.Gestures.Stop(ply) end
end

timer.Create("hg_eyes_hurt", 0.1, 0, function()
	local G, now = hg.Gestures, CurTime()
	for _, ply in player.Iterator() do
		local len = ply:GetNWFloat("hgEyesLen", 0)
		if len <= 0 then continue end
		local k = E.K(ply)
		if not ply:Alive() or now - ply:GetNWFloat("hgEyesAt", 0) > len then E.Clear(ply) continue end
		local org = ply.organism
		local out = org and org.otrub
		local s = G and G.on and G.on[ply]
		local mine = s and s.o.name == "hurteyes"
		if E.Holding(ply) and Standing(ply) and not out then
			if not mine and G and G.Start then G.Start(ply, "hurteyes") end
			-- running into the dark: now and then the feet find something
			if ply:GetVelocity():Length2D() > 90 and random() < (E.Kind(ply) == E.ACID and 0.004 or 0.012) * k and ply:IsOnGround() then
				hg.Fake(ply)
				org.lightstun = now + 1.2
			end
		elseif mine then
			G.Stop(ply)
		end
		if out then Hush(ply)
		elseif k > 0.14 and E.Kind(ply) == E.GAS and now > (ply.hgEyesCry or 0) then
			-- (as long as it is at its worst also another scream)
			Cry(ply, k > 0.6 and random() < 0.35)
			ply.hgEyesCough = max(ply.hgEyesCough or 0, now + rand(2.6, 4))
		end
		if not out and k > 0.2 and E.Kind(ply) == E.GAS and now > (ply.hgEyesCough or 0) then
			ply.hgEyesCough = now + rand(1.6, 4)
			hg.GetCurrentCharacter(ply):EmitSound("ambient/voices/cough" .. random(4) .. ".wav", 68, (ThatPlyIsFemale and ThatPlyIsFemale(ply) and 128 or 100) + random(-5, 5), 0.8)
		end
		if not out and k < 0.4 and not ply.hgEyesTold and E.Kind(ply) == E.GAS then
			ply.hgEyesTold = true
			if ply.Notify then ply:Notify(BETTER[random(#BETTER)], 6, "eyes_hurt", 0) end
		end
	end
end)

for _, name in ipairs({ "PlayerSpawn", "PlayerDeath" }) do hook.Add(name, "hg_eyes_hurt", function(ply) if not OverrideSpawn then E.Clear(ply) end end) end

---------------------------------------------------------------------------
-- gas pistols: a cloud comes out of the barrel. Whoever has it in the face can't see, with
-- anywhere else it only hurts
---------------------------------------------------------------------------
-- how bad, and for how long
hg.GasAmmo = {
	["9mm PAK Blank"] = { 0.72, 9 },
	["9mm PAK Flash Defense"] = { 1, 15 },
	["18x45mm Flash Defense"] = { 1, 14 },
}
local LEGS = { [HITGROUP_LEFTLEG] = true, [HITGROUP_RIGHTLEG] = true }
local HURT = { "Ow! My leg!", "That stung!", "My leg burns..." }

local function EyesOf(ply)
	local body = hg.GetCurrentCharacter(ply)
	local id = IsValid(body) and body:LookupAttachment("eyes")
	local a = id and id > 0 and body:GetAttachment(id)
	if a then return a.Pos, a.Ang:Forward() end
	return ply:EyePos(), ply:GetAimVector()
end

function E.Protected(ply)
	local worn = ply:GetNetVar("Armor", {})
	return worn.face ~= nil and worn.face ~= "" and worn.face ~= false
end

local function Give(ply, k, len)
	local org = ply.organism
	if not org then return end
	org.painadd = (org.painadd or 0) + 11 * k
	org.disorientation = max(org.disorientation or 0, 1.6 * k)
	hg.HurtEyes(ply, E.GAS, k, len * (0.6 + 0.4 * k))
end

hook.Add("PostEntityFireBullets", "hg_gas_pistol", function(ent, bullet)
	local gas = hg.GasAmmo[bullet.AmmoType or ""]
	if not gas or not IsValid(ent) or ent.hgGasTick == engine.TickCount() then return end
	ent.hgGasTick = engine.TickCount()
	local by = IsValid(bullet.Attacker) and bullet.Attacker or ent:GetOwner()
	local tr = bullet.Trace
	if IsValid(by) and by:IsPlayer() and by.suiciding then
		-- (after the bullet itself has been dealt with)
		timer.Simple(0, function() if IsValid(by) and by:Alive() then Give(by, gas[1], gas[2]) end end)
		return
	end
	local src, dir = tr.StartPos, tr.Normal
	-- (the bullet itself does not get far, the cloud goes on where it was pointed)
	local on = util.TraceLine({ start = src, endpos = src + dir * 165, mask = MASK_SHOT, filter = { ent, by, IsValid(by) and by.FakeRagdoll or nil } })
	local hit = on.Entity
	local who = IsValid(hit) and (hit:IsPlayer() and hit or hg.RagdollOwner and hg.RagdollOwner(hit))
	local legs
	if IsValid(who) and who:IsPlayer() and who:Alive() and LEGS[on.HitGroup or 0] then
		legs = who
		if who.organism then who.organism.painadd = (who.organism.painadd or 0) + 9 end
		if who.Notify and who.organism and not who.organism.otrub then who:Notify(HURT[random(#HURT)], 4, "gas_leg", 0) end
	end
	for _, ply in player.Iterator() do
		if not ply:Alive() or ply == legs then continue end
		local eye, look = EyesOf(ply)
		if ply == by and eye:DistToSqr(src) > 14 * 14 then continue end
		local to = eye - src
		local far = to:Length()
		if far > 165 then continue end
		local along = to:Dot(dir)
		if ply ~= by and (along < 0 or (to - dir * along):Length() > 6 + along * 0.19) then continue end
		if util.TraceLine({ start = src, endpos = eye, mask = MASK_SOLID_BRUSHONLY }).Hit then continue end
		-- full in the face, from the side, not at all from behind
		local face = ply == by and 1 or clamp((0.4 - look:Dot(dir)) / 0.9, 0, 1)
		local k = gas[1] * face * (1 - 0.65 * clamp((far - 55) / 110, 0, 1))
		if E.Protected(ply) then k = k * 0.12 end
		if k > 0.14 then Give(ply, k, gas[2]) end
	end
end)

concommand.Add("eyes_test", function(ply, _, args)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local target = ply
	if args[3] then
		for _, v in player.Iterator() do if string.find(string.lower(v:Nick()), string.lower(args[3]), 1, true) then target = v break end end
	end
	if not IsValid(target) then return end
	if args[1] == "off" then E.Clear(target) return end
	hg.HurtEyes(target, args[1] == "acid" and E.ACID or E.GAS, tonumber(args[2]) or 1, 15)
end)