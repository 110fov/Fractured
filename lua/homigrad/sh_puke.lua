-- Throwing up. What comes up is what was in there: food, food with blood in it when something
-- inside is torn, or thin bile once the stomach is empty.
--   a hard blow to the liver              food; a sledgehammer, a mace or a bullet: blood and food
--   a bad head wound                      only in a fit, while posturing or out cold, and seldom
--   a beheaded body                       a small chance (sv_emotion.lua)
--   heat, morphine, TZP                   (sv_util.lua, sv_opioid.lua, sh_tzp.lua)
-- Blood from inside alone is hg.organism.Vomit (sv_blood.lua), as before.
--
-- hg.Puke(ply, kind, amount)               now. kind: hg.PUKE_FOOD, _BLOOD, _BILE. amount 0..1
-- hg.QueueVomit(ply, delay, kind, amount)  in a moment, sick until then
-- puke_test [food|blood|bile] [amount]     (admin) you
-- liver_test [damage] [gun]                (admin) what a blow of that weight does

hg = hg or {}
hg.PUKE_FOOD, hg.PUKE_BLOOD, hg.PUKE_BILE = 0, 1, 2
local FOOD, BLOOD, BILE = 0, 1, 2
local IsValid, CurTime = IsValid, CurTime
local clamp, max, min, sin, pi, rand, random = math.Clamp, math.max, math.min, math.sin, math.pi, math.Rand, math.random
local B = "ValveBiped.Bip01_"

-- the heaves: when each one starts, how long it goes on
local FIRST, EVERY, LONG = 0.6, 1.2, 0.72
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

if SERVER then
	util.AddNetworkString("hg_puke")

	local function Owner(ent)
		if not IsValid(ent) then return end
		if ent:IsPlayer() then return ent end
		local o = hg.RagdollOwner and hg.RagdollOwner(ent)
		return IsValid(o) and o:IsPlayer() and o or nil
	end

	-- (vomit6.mp3 is a piece of music that somebody saved under that name: not in here)
	-- each has nothing on it at first: how long until it is heard coming up (measured). It is started
	-- that much earlier, so that it is heard as it is seen.
	local SOUNDS = { { "vomit/vomit1.mp3", 0.5 }, { "vomit/vomit3.mp3", 0.55 }, { "vomit/vomit4.mp3", 0.43 }, { "vomit/vomit2.mp3", 0.95 } }
	-- (the last one needs longer than there is before the first heave)
	local function Pick(first) return SOUNDS[random(first and #SOUNDS - 1 or #SOUNDS)] end

	-- what is left in there
	local function Contents(ply, kind)
		local org = ply.organism
		if org.hgPukedAt and CurTime() - org.hgPukedAt > 150 then org.hgPuked = 0 end
		if kind == FOOD and (org.hgPuked or 0) >= 2 then return BILE end
		return kind
	end

	local function Send(ent, ply, kind, amount, heaves, masked)
		net.Start("hg_puke")
		net.WriteEntity(ply)
		net.WriteUInt(kind, 2)
		net.WriteFloat(amount)
		net.WriteUInt(heaves, 2)
		net.WriteBool(masked)
		net.SendPVS(ent:GetPos())
	end

	function hg.Puke(ply, kind, amount)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return false end
		local org = ply.organism
		if not org or org.headamputated or (org.hgPukeBusy or 0) > CurTime() then return false end
		if ply:GetNWBool("ZC_NeckActive", false) or org.trachea and org.trachea >= 0.9 then return false end
		local ent = hg.GetCurrentCharacter(ply)
		if not IsValid(ent) then return false end
		amount = clamp(tonumber(amount) or 0.7, 0.1, 1)
		kind = Contents(ply, kind or FOOD)
		local heaves = org.otrub and 1 or amount > 0.75 and 3 or amount > 0.4 and 2 or 1
		org.hgPukeBusy = CurTime() + FIRST + EVERY * heaves + 1.2
		org.hgPuked, org.hgPukedAt = (org.hgPuked or 0) + 1, CurTime()
		ply.hgBloodVomitNext = max(ply.hgBloodVomitNext or 0, CurTime() + 6)

		-- (flat on the back it does not get out: they choke on it until they are turned over)
		local bone = ent:LookupBone(B .. "Head1")
		local mat = bone and ent:GetBoneMatrix(bone)
		if mat and mat:GetAngles():Right().z > 0.25 then
			org.vomitInThroat, org.hgThroatKind, org.hgThroatMuch = true, kind, amount
			ent:EmitSound("zcitysnd/real_sonar/" .. (ThatPlyIsFemale(ent) and "female" or "male") .. "_cough" .. random(4) .. ".mp3")
			-- (only the froth gets out, and runs down both cheeks: sh_foam.lua)
			if hg.Foam then hg.Foam.Start(ply, 6 + 7 * amount, 0.6 + 0.4 * amount, kind == BLOOD and 0.7 or 0) end
			return true
		end

		local face = ply.armors and ply.armors.face and hg.armor and hg.armor.face and hg.armor.face[ply.armors.face]
		local masked = face and face.voice_change and true or false
		if masked then ply:SetNetVar("zableval_masku", true) end
		ply:SetNetVar("vomiting", CurTime() + FIRST + EVERY * heaves)
		Send(ent, ply, kind, amount, heaves, masked)
		-- (what comes up takes the froth with it)
		if hg.Foam then timer.Simple(FIRST, function() hg.Foam.Stop(ply) end) end

		if org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + 7 * amount * heaves end
		if isnumber(org.satiety) then org.satiety = max(org.satiety - 14 * amount * heaves, 0) end
		if kind == BLOOD then org.blood = max((org.blood or 5000) - 90 * amount * heaves, 0) end
		for i = 0, heaves - 1 do
			if i == 0 or random(2) == 1 then
				local snd, pitch = Pick(i == 0), random(94, 106)
				timer.Simple(FIRST + EVERY * i - snd[2] * 100 / pitch, function()
					if not IsValid(ply) or not ply:Alive() or ply.organism ~= org then return end
					local body = hg.GetCurrentCharacter(ply)
					if IsValid(body) then body:EmitSound(snd[1], masked and 60 or 72, pitch, 0.55 + 0.45 * amount) end
				end)
			end
			timer.Simple(FIRST + EVERY * i - 0.1, function()
				if not IsValid(ply) or not ply:Alive() or ply.organism ~= org then return end
				local body = hg.GetCurrentCharacter(ply)
				if not IsValid(body) then return end
				if body == ply or org.otrub and amount < 0.3 then return end
				-- on the floor the whole body folds with it
				for _, part in ipairs({ { "Spine2", 34 }, { "Head1", 48 }, { "Pelvis", -14 } }) do
					local b = body:LookupBone(B .. part[1])
					local id = b and body:TranslateBoneToPhysBone(b)
					local phys = id and id >= 0 and body:GetPhysicsObjectNum(id)
					local hm = body:GetBoneMatrix(body:LookupBone(B .. "Head1") or 0)
					if IsValid(phys) and hm then phys:AddVelocity(hm:GetAngles():Right() * part[2] * amount) end
				end
			end)
		end
		hook.Run("HG_Puked", ply, kind, amount)
		return true
	end

	-- turned over: out it comes (sv_blood.lua)
	function hg.PukeThroat(ply, org)
		local kind = org.hgThroatKind
		if not kind then return false end
		org.hgThroatKind = nil
		local ent = hg.GetCurrentCharacter(ply)
		if not IsValid(ent) then return false end
		Send(ent, ply, kind, (org.hgThroatMuch or 0.5) * 0.8, 1, false)
		local snd, pitch = Pick(true), random(94, 106)
		timer.Simple(FIRST - snd[2] * 100 / pitch, function()
			if IsValid(ent) then ent:EmitSound(snd[1], 68, pitch, 0.7) end
		end)
		return true
	end

	function hg.QueueVomit(ply, delay, kind, amount, say)
		if not IsValid(ply) or not ply:Alive() or not ply.organism then return end
		local org = ply.organism
		if (org.hgPukeQueued or 0) > CurTime() then return end
		-- it foams first: always with TZP in them, otherwise now and then (sh_foam.lua)
		local gas = hg.TZP and hg.TZP.on and hg.TZP.on[ply]
		if hg.Foam and not org.headamputated and (gas or delay > 1 and random() < 0.3) then
			delay = max(delay, 2.4)
			hg.Foam.Start(ply, delay + FIRST, gas and rand(0.8, 1) or rand(0.45, 0.85), kind == BLOOD and 0.5 or 0)
		end
		org.hgPukeQueued = CurTime() + delay + 1
		local life = ply:GetNWFloat("hg_spawned", 0)
		timer.Simple(delay, function()
			if not IsValid(ply) or not ply:Alive() or ply.organism ~= org or ply:GetNWFloat("hg_spawned", 0) ~= life then return end
			if hg.Puke(ply, kind or FOOD, amount or 0.7) and say and not org.otrub and ply.Notify then ply:Notify(istable(say) and say[random(#say)] or say, 6, "puke", 1.2) end
		end)
	end

	---------------------------------------------------------------------------
	-- the liver
	---------------------------------------------------------------------------
	local LIVER = Vector(4, 3, -2.5) -- up, front, left of the lowest bone of the back
	local HEAVY = { weapon_hg_sledgehammer = true, weapon_hg_mace = true }
	local hurt = { "Right in the liver... I can't... breathe...", "My side... I'm going to be sick...", "Something in my side just gave. I couldn't hold it." }
	local torn = { "That's blood... and what I ate...", "Something is torn in there. There's blood in it.", "It tastes of iron..." }

	-- weight: what the hit came in with. open: something went into it
	local function Hit(ply, weight, open, heavy)
		local org = ply.organism
		if not org or not org.alive or org.otrub and not open then return end
		if (org.hgLiverNext or 0) > CurTime() then return end
		local bad = open and 0.55 + weight / 160 or heavy and 0.5 + weight / 90 or (weight - 26) / 26
		local sick = open and 0.3 or heavy and 0.5 or 0.35 * clamp((weight - 14) / 20, 0, 1) ^ 1.3
		if weight < 9 and not open then return end
		org.hgLiverNext = CurTime() + 3
		-- it folds you up: no air, legs like water, even before it hurts
		if not open then
			org.painadd = (org.painadd or 0) + clamp(weight * 0.55, 4, 30)
			if org.stamina then org.stamina.subadd = (org.stamina.subadd or 0) + clamp(weight * 0.7, 5, 30) end
			if weight >= 17 and hg.LightStunPlayer then hg.LightStunPlayer(ply, clamp(weight / 20, 0.8, 2)) end
			if heavy or weight > 30 then
				org.liver = min((org.liver or 0) + clamp(weight / 170, 0.06, 0.3), 1)
				org.internalBleed = (org.internalBleed or 0) + clamp(weight / 60, 0.2, 1)
			end
		end
		if rand(0, 1) > sick then return end
		local blood = rand(0, 1) < clamp(bad, 0, 1)
		hg.QueueVomit(ply, open and rand(1.2, 3.5) or rand(0.5, 1.4), blood and BLOOD or FOOD, clamp(0.45 + weight / 60, 0.5, 1), blood and torn or hurt)
	end
	hg.LiverBlow = Hit

	hook.Add("HomigradDamage", "hg_liver", function(victim, dmgInfo, hitgroup, ent)
		local arm = hitgroup == HITGROUP_RIGHTARM
		if not dmgInfo or hitgroup ~= HITGROUP_STOMACH and hitgroup ~= HITGROUP_CHEST and not arm then return end
		if not dmgInfo:IsDamageType(DMG_CLUB + DMG_CRUSH) or dmgInfo:IsDamageType(DMG_FALL + DMG_VEHICLE) then return end
		local ply = Owner(victim)
		if not ply then return end
		local body = IsValid(ent) and ent or hg.GetCurrentCharacter(ply)
		local bone = IsValid(body) and body:LookupBone(B .. "Spine")
		local m = bone and body:GetBoneMatrix(bone)
		local at = dmgInfo:GetDamagePosition()
		if not m or not at or at:IsZero() then return end
		local rel = WorldToLocal(at, angle_zero, m:GetTranslation(), m:GetAngles()) - LIVER
		-- under the ribs on the right, from the front or the side
		local far = arm and 12 or 9
		if rel.z > 3 or rel.y < -5 or math.abs(rel.x) > 6 or rel:LengthSqr() > far * far then return end
		local wep = dmgInfo:GetInflictor()
		if IsValid(wep) and wep:IsPlayer() then wep = wep:GetActiveWeapon() end
		local raw = hg.RawHitDamage and hg.RawHitDamage(dmgInfo) or dmgInfo:GetDamage()
		if hg.LiverDebug then print("[liver] " .. ply:Nick() .. " " .. math.Round(raw, 1) .. " " .. tostring(wep)) end
		local heavy = IsValid(wep) and HEAVY[wep:GetClass()] and raw > 14
		if arm then
			-- (the arm hangs in front of it: a sledgehammer goes on through that, a fist does not)
			if not heavy then return end
			raw = raw * 0.8
		end
		Hit(ply, raw, false, heavy)
	end)

	-- went into it (modules_input/sv_organs.lua)
	function hg.LiverTorn(org, harmed, dmgInfo)
		local ply = IsValid(org.owner) and Owner(org.owner)
		if not ply or harmed < 0.05 or not dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_SLASH) then return end
		Hit(ply, harmed * 90, true)
	end

	---------------------------------------------------------------------------
	-- the head
	---------------------------------------------------------------------------
	local dizzy = { "The room won't stop turning. I couldn't keep it down.", "My head... it just came up.", "I didn't even feel it coming." }
	-- (a blow to the head alone makes nobody sick any more: only a fit or being out cold does)
	hook.Remove("HomigradDamage", "hg_puke_head")

	timer.Create("hg_puke_brain", 2, 0, function()
		local now = CurTime()
		for _, ply in player.Iterator() do
			local org = ply:Alive() and ply.organism
			if not org or org.headamputated or (org.hgSickNext or 0) > now then continue end
			local trauma = max((org.brainHemorrhage or 0) * 1.4, ((org.hgHeadTraumaUntil or 0) > now or (org.skull or 0) >= 0.5) and (org.brain or 0) or 0)
			local every
			if org.seizureActive then every = 70
			elseif org.hgPostureVariant then every = 110
			elseif org.otrub and trauma > 0.2 then every = 190 - 70 * clamp(trauma, 0, 1) end
			if every and random() < 2 / every then
				org.hgSickNext = now + rand(45, 80)
				-- (out cold it only runs out of them)
				local much = org.otrub and rand(0.3, 0.5) or org.seizureActive and rand(0.35, 0.6) or rand(0.6, 1)
				if hg.Puke(ply, FOOD, much) and not org.otrub and not org.seizureActive and ply.Notify then ply:Notify(dizzy[random(#dizzy)], 8, "puke", 1.2) end
			end
		end
	end)

	---------------------------------------------------------------------------
	-- a body without a head (sv_emotion.lua)
	---------------------------------------------------------------------------
	local cvSick = CreateConVar("hg_disgust_vomit", "0.12", FCVAR_ARCHIVE, "Chance to throw up at the first sight of a beheaded body", 0, 1)
	local seen = { "I threw up. I couldn't look at it any longer.", "The head is just... gone. I vomited in disgust.", "I was sick all over the floor. God, the smell of it." }
	function hg.DisgustVomit(ply)
		if random() >= cvSick:GetFloat() then return false end
		hg.QueueVomit(ply, rand(0.9, 2.2), FOOD, rand(0.6, 0.95), seen)
		return true
	end

	hook.Add("PlayerSpawn", "hg_puke", function(ply)
		if OverrideSpawn then return end
		ply:SetNWFloat("hg_spawned", CurTime())
		ply.hgHeadSickNext = nil
		local org = ply.organism
		if org then org.hgPuked, org.hgPukeBusy, org.hgPukeQueued, org.hgThroatKind, org.hgLiverNext, org.hgSickNext = 0, nil, nil, nil, nil, nil end
	end)

	local function Admin(ply) return IsValid(ply) and (game.SinglePlayer() or ply:IsAdmin()) end
	concommand.Add("puke_test", function(ply, _, args)
		if not Admin(ply) or not ply.organism then return end
		ply.organism.hgPukeBusy, ply.organism.hgPuked = nil, 0
		hg.Puke(ply, ({ food = FOOD, blood = BLOOD, bile = BILE })[args[1] or "food"] or FOOD, tonumber(args[2] or "") or 0.8)
	end)
	concommand.Add("liver_test", function(ply, _, args)
		if not Admin(ply) or not ply.organism then return end
		local org = ply.organism
		org.hgLiverNext, org.hgPukeQueued, org.hgPukeBusy = nil, nil, nil
		Hit(ply, tonumber(args[1] or "") or 25, args[2] == "gun", args[2] == "heavy")
	end)
	return
end

---------------------------------------------------------------------------
-- client
---------------------------------------------------------------------------
hg.PukeDrop = function(...) return hg.PukeDropReal and hg.PukeDropReal(...) end
local cvOn = CreateClientConVar("hg_puke_effects", "1", true, false, "Vomit is drawn (0 = only heard)", 0, 1)
-- on the floor it is the small splats of the blood (lua/zcblood, the same shapes and sizes, no
-- puddles), without their colour: that is put on when one is laid down
local drops = {}
-- (how big each shape is in its picture: sh_zcblood_decals.lua)
for i, fit in pairs({ 0.1289, 0.1875, 0.1836, 0.2305, [6] = 0.1289, [7] = 0.3203, [8] = 0.1406, [9] = 0.1211, [10] = 0.1016, [11] = 0.1875, [12] = 0.17, [13] = 0.15 }) do
	drops[#drops + 1] = { Material("fractured/puke/drop" .. i), fit }
end
local PAINT = {
	[0] = { Color(206, 176, 58), Color(160, 126, 44) },
	{ Color(158, 74, 30), Color(118, 24, 14) },
	{ Color(206, 198, 84), Color(170, 160, 56) },
}
-- what it is made of, light and dark
local TONE = {
	[0] = { Color(214, 194, 62), Color(168, 146, 30) },
	{ Color(206, 160, 48), Color(150, 26, 12) },
	{ Color(222, 212, 104), Color(186, 176, 60) },
}
local FALL = Vector(0, 0, -620)
local going = {}

local function BodyOf(ply)
	local rag = ply:GetNWEntity("FakeRagdoll")
	return IsValid(rag) and rag or ply
end

local function Own(ply) return ply == LocalPlayer() and hg.InOwnEyes and hg.InOwnEyes(ply) end

net.Receive("hg_puke", function()
	local ply, kind, amount, heaves, masked = net.ReadEntity(), net.ReadUInt(2), net.ReadFloat(), net.ReadUInt(2), net.ReadBool()
	if not IsValid(ply) or not TONE[kind] then return end
	local o = { at = CurTime(), kind = kind, much = amount, heaves = max(heaves, 1), masked = masked, owed = 0, marks = 0, spots = {}, skip = { ply, BodyOf(ply) }, done = -1 }
	ply.hgPuke = o
	ply.hgSickFace = CurTime() -- (what there is to wipe off is round the mouth: cl_screen_blood.lua)
	going[ply] = o
end)

-- mouth, the way it goes
local function Mouth(ply)
	local body = BodyOf(ply)
	if body == ply and Own(ply) then
		local a = ply:EyeAngles()
		return (isvector(hg.viewAt) and hg.viewAt or ply:EyePos()) + a:Forward() * 5 - a:Up() * 3.6, (a:Forward() - a:Up() * 0.35):GetNormalized(), body
	end
	-- (where it was last drawn, bent over and all: that is put on after this)
	local o = ply.hgPuke
	if body == ply and o and o.mouth and FrameNumber() - o.mouthN < 4 then
		return ply:LocalToWorld(o.mouth), o.mouthDir, body
	end
	local b = body:LookupBone(B .. "Head1")
	local m = b and body:GetBoneMatrix(b)
	if not m then return end
	local a = m:GetAngles()
	return m:GetTranslation() + a:Right() * 5.6 + a:Forward() * 0.8, (a:Right() - a:Forward() * 0.25):GetNormalized(), body
end

-- (no more at once than the blood does)
local laid, laidAt = 0, 0
local function Mark(o, pos, normal)
	local now = CurTime()
	if laidAt < now or laidAt > now + 1 then laidAt, laid = now + 0.1, 0 end
	if laid >= 4 or o.marks > 60 then return end
	laid = laid + 1
	o.marks = o.marks + 1
	-- where it keeps falling on the same spot the drops get bigger, up to the fifth size
	local key = math.Round(pos.x / 3) .. " " .. math.Round(pos.y / 3)
	local n = (o.spots[key] or 0) + 1
	o.spots[key] = n
	if n > 5 then return end
	local d = drops[random(#drops)]
	local s = clamp(n + random(0, 2), 1, 5) * d[2]
	local col = PAINT[o.kind][1]:Lerp(PAINT[o.kind][2], math.random())
	pcall(util.HG_RawDecalEx or util.DecalEx, d[1], game.GetWorld(), pos, normal, col, s, s)
end

---------------------------------------------------------------------------
-- in the air it is drawn the way the drops of blood are (zcblood/cl_zcblood_physics.lua): each a
-- thin streak along the way it goes, strung together with the one before, and a wet shine on it
---------------------------------------------------------------------------
local core = Material("fractured/puke/blob1")
local air, tr = {}, { mask = MASK_SOLID }
local shade, shine = Color(0, 0, 0), Color(0, 0, 0)

local function Light(pos)
	-- (of the mouth, one for the whole stream: a drop just over the floor would be black)
	local l = render.GetLightColor(pos) + render.ComputeLighting(pos, vector_up) + render.ComputeDynamicLighting(pos, vector_up)
	return Vector(clamp(l.x, 0.05, 1), clamp(l.y, 0.05, 1), clamp(l.z, 0.05, 1))
end

local function Drop(o, pos, vel, size, linked)
	if #air > 260 then return end
	local tone = TONE[o.kind]
	air[#air + 1] = { o = o, pos = pos, vel = vel, w = size, c = tone[1]:Lerp(tone[2], math.random()), t = CurTime(), link = linked }
end

-- (a drop off a string in the mouth: cl_mouth_drips.lua)
hg.PukeDropReal = function(o, pos, vel, size)
	o.light, o.skip, o.spots, o.marks = Light(pos), o.skip or {}, o.spots or {}, o.marks or 0
	Drop(o, pos, vel, size, false)
end

local function Fly(dt)
	local now, n = CurTime(), 0
	for i = 1, #air do
		local p = air[i]
		local to = p.pos + p.vel * dt + FALL * (0.5 * dt * dt)
		tr.start, tr.endpos, tr.filter = p.pos, to, p.o.skip
		local hit = util.TraceLine(tr)
		if hit.Hit then
			if hit.HitWorld and not hit.HitSky then Mark(p.o, hit.HitPos, hit.HitNormal) end
		elseif now - p.t < 4 and now >= p.t then
			p.pos = to
			p.vel = p.vel + FALL * dt
			n = n + 1
			air[n] = p
		end
	end
	for i = #air, n + 1, -1 do air[i] = nil end
end

hook.Add("PostDrawTranslucentRenderables", "hg_puke", function(depth, sky, sky3)
	if depth or sky or sky3 or #air == 0 then return end
	render.SetMaterial(core)
	local eye = EyePos()
	local last
	for i = 1, #air do
		local p = air[i]
		if p.pos:DistToSqr(eye) > 1800 * 1800 then last = nil continue end
		local l, c = p.o.light, p.c
		shade.r, shade.g, shade.b = min(c.r * l.x, 255), min(c.g * l.y, 255), min(c.b * l.z, 255)
		shine.r, shine.g, shine.b, shine.a = min(255 * l.x, 255), min(246 * l.y, 255), min(170 * l.z, 255), 90
		local streak = p.vel * 0.011
		local tail, head = p.pos - streak, p.pos + streak
		render.DrawBeam(tail, head, p.w, 0, 1, shade)
		if last and last.o == p.o and p.link and last.pos:DistToSqr(p.pos) < 81 then
			render.DrawBeam(last.pos, p.pos, (last.w + p.w) * 0.45, 0, 1, shade)
			render.DrawBeam(last.pos, p.pos, (last.w + p.w) * 0.12, 0, 1, shine)
		end
		render.DrawBeam(tail, head, p.w * 0.3, 0, 1, shine)
		last = p
	end
end)

-- how hard it comes, 0..1, t seconds into it, and which heave it is
local function Flow(o, t)
	local i = math.floor((t - FIRST) / EVERY)
	if t < FIRST or i >= o.heaves then return 0, i end
	local u = (t - FIRST - i * EVERY) / LONG
	if u > 1 then return 0, i end
	return Smooth(u / 0.12) * (1 - u) ^ 0.7 * (i == 0 and 1 or 0.72), i
end

hook.Add("Think", "hg_puke", function()
	local dt = min(FrameTime(), 0.05)
	if #air > 0 then Fly(dt) end
	if next(going) == nil then return end
	local now = CurTime()
	for ply, o in pairs(going) do
		local t = now - o.at
		if not IsValid(ply) or ply.hgPuke ~= o or t > FIRST + EVERY * o.heaves + 1.6 then
			going[ply] = nil
			if IsValid(ply) and ply.hgPuke == o then ply.hgPuke = nil end
			continue
		end
		local flow, i = Flow(o, t)
		if flow > 0 and i > o.done then
			o.done = i
			if ply == LocalPlayer() then
				if ViewPunch then ViewPunch(Angle(9 * o.much, rand(-1.5, 1.5), 0)) end
				if hg.ScreenPuke then hg.ScreenPuke(o.kind, (o.masked and 1 or 0.75) * o.much * (i == 0 and 1 or 0.55)) end
			end
		end
		if o.masked or not cvOn:GetBool() then continue end
		local pos, dir, body = Mouth(ply)
		if not pos or pos:DistToSqr(EyePos()) > 1800 * 1800 then continue end
		if flow > 0 and hg.MouthDrips then hg.MouthDrips(ply, o.kind, 0.45 + 0.55 * o.much) end
		-- a stream, and strings of it for a moment after
		local rate = flow * (120 + 130 * o.much)
		if flow <= 0 and i >= 0 and t > FIRST then rate = 5 end
		o.owed = min(o.owed + rate * dt, 16)
		if o.owed < 1 then continue end
		o.light = Light(pos)
		local carry = body:GetVelocity() * 0.8
		while o.owed >= 1 do
			o.owed = o.owed - 1
			local v = dir * (flow > 0 and rand(70, 100) + 95 * flow * o.much or rand(4, 14)) + VectorRand(-7, 7) + carry
			-- (spread over the whole frame: a stream, not a lump every time)
			local ago = rand(0, max(dt, FrameTime()))
			Drop(o, pos + v * ago + FALL * (0.5 * ago * ago) + VectorRand(-0.4, 0.4), v + FALL * ago, flow > 0 and rand(0.6, 1.35) or rand(0.35, 0.6), flow > 0)
		end
	end
end)

-- doubled over: lean, drop for hg.BodyDip (cl_item_hands.lua)
local P = {}
hg.PukePose = P
local function Way(ply)
	local o = ply.hgPuke
	if not o then return end
	local t, last = CurTime() - o.at, FIRST + EVERY * o.heaves
	local w = Smooth(t / 0.35) * (1 - Smooth((t - last) / 0.9))
	return o, w, Flow(o, t)
end
function P.Body(ply)
	local o, w, flow = Way(ply)
	if not o then return end
	local dt = FrameTime()
	o.jerk = Lerp(1 - math.exp(-dt * 13), o.jerk or 0, flow)
	-- (crouched they are most of the way down already)
	local down = (ply:Crouching() or ply:GetNetVar("vomiting", 0) > CurTime()) and 1 or 0
	o.low = math.Approach(o.low or down, down, dt * 4)
	return Lerp(o.low, 27 + 13 * o.jerk, 11 + 11 * o.jerk) * w, Lerp(o.low, 3.5 + 2.5 * o.jerk, -2.5 + 1.5 * o.jerk) * w
end

-- one arm across the belly, the other hand on the knee (cl_tpik.lua)
function P.Hands(ply, ent, wpn)
	if ent ~= ply then return end
	local o, w = Way(ply)
	if o then
		local m = ply:GetBoneMatrix(ply:LookupBone(B .. "Head1") or 0)
		if m then
			local a = m:GetAngles()
			o.mouth = ply:WorldToLocal(m:GetTranslation() + a:Right() * 5.6 + a:Forward() * 0.8)
			o.mouthDir, o.mouthN = (a:Right() - a:Forward() * 0.25):GetNormalized(), FrameNumber()
		end
	end
	local H = hg.FracHands
	local fr = o and w > 0.01 and H and H.Frame(ply)
	if not fr then return end
	local bare = not IsValid(wpn) or H.EMPTY[wpn:GetClass()]
	local function Put(side, palm, fingers, normal, c)
		ply[side == "R" and "lerp_rh" or "lerp_lh"] = 1
		local ang = H.PalmAngle(fingers, normal)
		H.ElbowOut(ply, fr, side, 12, 6, -3)
		H.Place(ply, wpn, side, H.Reach(fr, side, H.WristFor(palm, ang), 22), ang, w)
		H.Fingers(ply, side, { -c, -c * 1.3, -c * 0.8, w = w })
	end
	local squeeze = o.jerk or 0
	if hg.CanUseLeftHand(ply) then
		Put("L", fr.mid + fr.fwd * (5.2 - 1.1 * squeeze) - fr.up * 12.5 - fr.right * 0.5, (fr.right * 0.9 - fr.up * 0.15 + fr.fwd * 0.12):GetNormalized(), (-fr.fwd + fr.up * 0.1):GetNormalized(), 16 + 14 * squeeze)
	end
	if bare and hg.CanUseRightHand(ply) then
		local knee = H.BoneMat(ply, B .. "R_Calf")
		if knee then Put("R", knee:GetTranslation() + fr.up * 2.8 - fr.fwd * 0.8, (fr.fwd * 0.7 - fr.right * 0.5 - fr.up * 0.45):GetNormalized(), (-fr.up - fr.fwd * 0.3):GetNormalized(), 14) end
	end
end