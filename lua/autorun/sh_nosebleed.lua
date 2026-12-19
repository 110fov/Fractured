-- ============================================================================
-- Nosebleeds
--
-- A blunt hit to the face (fists, bats, kicks, crowbars, props, a bad fall on
-- the head) can start the nose bleeding. Blood drips from the nose for a while,
-- harder the harder the hit, and slowly costs a little blood. It stops on its
-- own, on death and on respawn. Drips come from the face on the player and on
-- their ragdoll while they're down.
-- ============================================================================

local NW_END, NW_SEV = "hg_nosebleed_end", "hg_nosebleed_sev"
local NW_WIPE = "hg_nosewipe_at" -- CurTime the left-hand nose wipe started
local WIPE_LEN = 1.7

local function OwnerOf(ent)
	if not IsValid(ent) then return nil end
	if ent:IsPlayer() then return ent end
	if hg and hg.RagdollOwner then
		local o = hg.RagdollOwner(ent)
		if IsValid(o) and o:IsPlayer() then return o end
	end
	return nil
end

if SERVER then
	local MIN_DAMAGE = 4      -- lighter taps don't do anything
	local BLUNT = bit.bor(DMG_CLUB, DMG_CRUSH, DMG_GENERIC, DMG_FALL, DMG_PHYSGUN)
	local BLOOD_PER_SEC = 1.2 -- blood lost per second per severity level (out of 5000)

	function hg.StartNosebleed(ply, severity, duration)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		severity = math.Clamp(math.floor(severity or 1), 1, 3)
		local now = CurTime()
		local left = math.max(ply:GetNWFloat(NW_END, 0) - now, 0)
		-- another hit keeps it going longer and can make it worse, never weaker
		ply:SetNWFloat(NW_END, now + math.min(left + (duration or 30), 150))
		ply:SetNWInt(NW_SEV, math.max(ply:GetNWInt(NW_SEV, 0), severity))
	end

	function hg.StopNosebleed(ply)
		if not IsValid(ply) then return end
		ply:SetNWFloat(NW_END, 0)
		ply:SetNWInt(NW_SEV, 0)
		ply:SetNWFloat(NW_WIPE, 0)
		ply.hgNextWipe = nil
	end

	hook.Add("HomigradDamage", "HG_Nosebleed", function(victim, dmgInfo, hitgroup)
		if hitgroup ~= HITGROUP_HEAD or not dmgInfo then return end
		if dmgInfo:IsBulletDamage() or dmgInfo:IsDamageType(DMG_SLASH) or dmgInfo:IsDamageType(DMG_BLAST) then return end
		local dt = dmgInfo:GetDamageType()
		if dt ~= 0 and bit.band(dt, BLUNT) == 0 then return end
		local dmg = dmgInfo:GetDamage() or 0
		if dmg < MIN_DAMAGE then return end
		local ply = OwnerOf(victim)
		if not ply or not ply:Alive() then return end
		-- a solid punch usually does it, a heavy blow always does
		if math.random() > math.Clamp(dmg / 25, 0.35, 1) then return end
		local sev = dmg >= 35 and 3 or (dmg >= 15 and 2 or 1)
		hg.StartNosebleed(ply, sev, 20 + dmg * 1.5)
	end)

	-- the left hand is free: bare hands with the fists down, or a one-handed
	-- weapon (knives, one-handed melee, small items). Pistols and rifles are
	-- held with both hands.
	local ONE_HANDED = { knife = true, melee = true, normal = true, slam = true, grenade = true, fist = false }
	local function LeftHandFree(ply)
		local org = ply.organism
		-- a broken, dislocated or missing left arm can't do it
		if istable(org) and ((org.larm or 0) >= 1 or org.larmamputated or org.larmdislocation == true) then return false end
		if IsValid(ply.FakeRagdoll) or ply:GetNWBool("ZC_AA_Hold", false) then return false end
		if ply:GetNetVar("handcuffed", false) then return false end
		local wep = ply:GetActiveWeapon()
		if not IsValid(wep) then return true end
		if wep:GetClass() == "weapon_hands_sh" then
			return not (wep.GetFists and wep:GetFists())
		end
		if wep.IsPistolHoldType and wep:IsPistolHoldType() then return false end
		local ht = wep.GetHoldType and wep:GetHoldType() or ""
		return ONE_HANDED[ht] == true
	end

	local WIPE_CHANCE = 0.35 -- per check (every 6-12 s while bleeding): not every time

	local nextTick = 0
	hook.Add("Think", "HG_Nosebleed_Drain", function()
		local now = CurTime()
		if now < nextTick then return end
		nextTick = now + 1
		for _, ply in player.Iterator() do
			local sev = ply:GetNWInt(NW_SEV, 0)
			if sev > 0 then
				if not ply:Alive() or ply:GetNWFloat(NW_END, 0) <= now then
					hg.StopNosebleed(ply)
				else
					local org = ply.organism
					if istable(org) and isnumber(org.blood) then
						org.blood = math.max(org.blood - BLOOD_PER_SEC * sev, 1)
					end

					-- now and then wipe it with the left hand, if that hand is free
					if not ply.hgNextWipe then ply.hgNextWipe = now + math.Rand(3, 6) end
					if now >= ply.hgNextWipe then
						ply.hgNextWipe = now + math.Rand(6, 12)
						if math.random() < WIPE_CHANCE and LeftHandFree(ply) then
							ply:SetNWFloat(NW_WIPE, now)
						end
					end
				end
			end
		end
	end)

	-- console test: start a nosebleed on yourself and wipe right away
	concommand.Add("nosebleed_test", function(ply, _, args)
		if not IsValid(ply) or not (ply:IsAdmin() or game.SinglePlayer()) then return end
		hg.StartNosebleed(ply, tonumber(args[1]) or 2, 40)
		if args[2] == "wipe" then ply:SetNWFloat(NW_WIPE, CurTime()) end
		ply:ChatPrint("Nosebleed started (severity " .. math.Clamp(tonumber(args[1]) or 2, 1, 3) .. "). Left hand free: " .. tostring(LeftHandFree(ply)))
	end)

	hook.Add("PlayerSpawn", "HG_Nosebleed_Reset", hg.StopNosebleed)
	hook.Add("PlayerDeath", "HG_Nosebleed_Reset", hg.StopNosebleed)
	return
end

-- ---------------------------------------------------------------------------
-- client: the drips
-- ---------------------------------------------------------------------------
local nextDrip = setmetatable({}, { __mode = "k" })
local told = setmetatable({}, { __mode = "k" })

-- by severity: 1 a bleed, 2 busted, 3 broken
local THOUGHTS = {
	{ "My nose is bleeding.", "I can taste blood. My nose is bleeding." },
	{ "My nose is busted.", "That busted my nose. It's pouring." },
	{ "My nose is broken.", "I felt it crunch. My nose is broken." },
}

-- the tip of the nose, from the "eyes" attachment (falls back to the head bone)
local function NosePos(ent)
	local att = ent:LookupAttachment("eyes")
	if att and att > 0 then
		local a = ent:GetAttachment(att)
		if a then
			return a.Pos + a.Ang:Forward() * 1.2 - a.Ang:Up() * 2.4, a.Ang
		end
	end
	local bone = ent:LookupBone("ValveBiped.Bip01_Head1")
	if bone then
		local m = ent:GetBoneMatrix(bone)
		if m then
			local ang = m:GetAngles()
			return m:GetTranslation() + ang:Forward() * 3 + ang:Right() * -5, ang
		end
	end
end

-- ---------------------------------------------------------------------------
-- client: blood running from the nostrils over the lip, drawn on the face.
-- It grows while the nose bleeds and dries/fades out ~20s after it stops.
-- ---------------------------------------------------------------------------
local streakMat = CreateMaterial("hg_nosebleed_streak", "UnlitGeneric", {
	["$basetexture"] = "color/white",
	["$vertexcolor"] = 1,
	["$vertexalpha"] = 1,
})
local streak = setmetatable({}, { __mode = "k" }) -- ply -> { len, last, sev }
local STREAK_MAX = 3.2  -- units, nostril down to the chin
local STREAK_FADE = 20

local function DrawStreak(ent, s, a)
	local pos, ang = NosePos(ent)
	if not pos then return end
	local fwd, right, up = ang:Forward(), ang:Right(), ang:Up()
	local base = pos - fwd * 0.55 -- pull back onto the skin under the nose
	local w = 0.28 + s.sev * 0.08
	render.SetMaterial(streakMat)
	for side = -1, 1, 2 do
		local top = base + right * (0.32 * side)
		local len = s.len * (side == 1 and 1 or 0.85)
		-- a few segments so it follows the lip outward a little
		local p1 = top
		local p2 = top - up * len * 0.45 + fwd * 0.12
		local p3 = top - up * len + fwd * 0.05 + right * (0.08 * side)
		local col = Color(95, 6, 6, 235 * a)
		render.StartBeam(3)
			render.AddBeam(p1, w * 1.15, 0, col)
			render.AddBeam(p2, w, 0.5, col)
			render.AddBeam(p3, w * 0.7, 1, col)
		render.EndBeam()
	end
end

hook.Add("PostDrawTranslucentRenderables", "HG_Nosebleed_Face", function(depth, sky)
	if sky then return end
	local now = CurTime()
	local lp = LocalPlayer()
	for _, ply in player.Iterator() do
		local sev = ply:GetNWInt(NW_SEV, 0)
		local active = sev > 0 and ply:Alive() and ply:GetNWFloat(NW_END, 0) > now
		local s = streak[ply]
		if active then
			if not s then s = { len = 0, last = now, sev = sev } streak[ply] = s end
			s.sev = math.max(s.sev, sev)
			s.len = math.min(s.len + FrameTime() * (0.5 + sev * 0.35), STREAK_MAX)
			s.last = now
		elseif s and (not ply:Alive() or now - s.last > STREAK_FADE) then
			streak[ply] = nil
			s = nil
		end
		if not s or s.len <= 0.05 then continue end
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		if ent:IsDormant() or ent:GetPos():DistToSqr(EyePos()) > 800 * 800 then continue end
		if ply == lp and ent == ply and not ply:ShouldDrawLocalPlayer() then continue end
		local a = active and 1 or math.Clamp(1 - (now - s.last) / STREAK_FADE, 0, 1)
		DrawStreak(ent, s, a)
	end
end)

-- ---------------------------------------------------------------------------
-- client: what the bleeder sees. Blood at the bottom edge of sight, right
-- under the nose: a dark red haze there plus a few drops that run down and
-- off the bottom of the screen. Stronger for worse bleeds, fades when it stops.
-- ---------------------------------------------------------------------------
local gradUp = Material("vgui/gradient-u")
local screenA, drops, nextScreenDrop = 0, {}, 0

hook.Add("HUDPaint", "HG_Nosebleed_Screen", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	local now = CurTime()
	local sev = lp:GetNWInt(NW_SEV, 0)
	local active = sev > 0 and lp:Alive() and lp:GetNWFloat(NW_END, 0) > now
	local target = active and (0.35 + sev * 0.2) or 0
	screenA = Lerp(FrameTime() * (active and 0.6 or 0.35), screenA, target)
	if not lp:Alive() then screenA, drops = 0, {} end
	if screenA < 0.01 and #drops == 0 then return end

	local w, h = ScrW(), ScrH()
	-- haze rising from the bottom centre, where the nose would be
	local hh = h * (0.16 + 0.06 * sev)
	surface.SetMaterial(gradUp)
	surface.SetDrawColor(90, 0, 0, 170 * screenA)
	surface.DrawTexturedRectRotated(w / 2, h - hh / 2, w * 0.7, hh, 180)
	surface.SetDrawColor(60, 0, 0, 120 * screenA)
	surface.DrawTexturedRectRotated(w / 2, h - hh * 0.3, w * 0.35, hh * 0.6, 180)

	-- drops sliding down the bottom of the view
	if active and now > nextScreenDrop then
		nextScreenDrop = now + math.Rand(1.2, 2.6) / sev
		drops[#drops + 1] = {
			x = w / 2 + math.Rand(-0.08, 0.08) * w, y = h - hh * math.Rand(0.5, 0.9),
			v = h * math.Rand(0.03, 0.07), r = math.Rand(3, 6) * (h / 1080) * (0.8 + sev * 0.2), born = now,
		}
	end
	draw.NoTexture()
	for i = #drops, 1, -1 do
		local d = drops[i]
		d.y = d.y + d.v * FrameTime()
		local age = now - d.born
		local a = math.Clamp(1 - age / 4, 0, 1) * 220
		if d.y > h + d.r * 4 or a <= 0 then
			table.remove(drops, i)
		else
			surface.SetDrawColor(110, 4, 4, a)
			surface.DrawRect(d.x - d.r / 2, d.y - d.r * 3, d.r, d.r * 3) -- the streak behind it
			draw.RoundedBox(d.r / 2, d.x - d.r * 0.7, d.y - d.r * 0.2, d.r * 1.4, d.r * 1.4, Color(130, 6, 6, a))
		end
	end
end)

hook.Add("Think", "HG_Nosebleed_Drips", function()
	if not hg or not hg.addBloodPart then return end
	local now = CurTime()
	local lp = LocalPlayer()
	for _, ply in player.Iterator() do
		local sev = ply:GetNWInt(NW_SEV, 0)
		local active = sev > 0 and ply:Alive() and ply:GetNWFloat(NW_END, 0) > now
		if not active then
			told[ply] = nil
			continue
		end
		if ply == lp and not told[ply] then
			told[ply] = true
			-- a thought, only with the "New thoughts" setting on
			local cv = GetConVar("hg_newthoughts")
			if ply.Notify and (not cv or cv:GetBool()) then
				local pool = THOUGHTS[math.Clamp(sev, 1, 3)]
				ply:Notify(pool[math.random(#pool)], 3)
			end
		end
		if (nextDrip[ply] or 0) > now then continue end
		local ent = IsValid(ply.FakeRagdoll) and ply.FakeRagdoll or ply
		if ent:IsDormant() or ent:GetPos():DistToSqr(EyePos()) > 1500 * 1500 then
			nextDrip[ply] = now + 0.5
			continue
		end
		-- worse bleeds drip faster, and the flow eases off as it runs out
		local left = ply:GetNWFloat(NW_END, 0) - now
		local ease = math.Clamp(left / 10, 0.35, 1)
		-- kept sparse: a nosebleed leaves a few spots, not a pool
		nextDrip[ply] = now + math.Rand(3.5, 6) / (math.sqrt(sev) * ease)
		local pos, ang = NosePos(ent)
		if not pos then continue end
		-- in first person, keep your own drips just out of the camera
		if ply == lp and ent == ply and not ply:ShouldDrawLocalPlayer() then
			pos = pos + ang:Forward() * 2.5
		end
		local n = 1
		for i = 1, n do
			local vel = Vector(math.Rand(-4, 4), math.Rand(-4, 4), math.Rand(-15, -5)) + ang:Forward() * math.Rand(2, 8)
			local size = math.Rand(0.5, 0.8) * (0.8 + sev * 0.1)
			hg.addBloodPart(pos + VectorRand(-0.3, 0.3), vel, nil, size, size, false, false, ent)
		end
	end
end)

-- ---------------------------------------------------------------------------
-- client: wiping the nose with the left hand. The server picks when (NW_WIPE,
-- only with a free left hand, not every time). Same approach as the cut-wrist
-- hold (sh_arm_artery.lua): TPIK is off for the moment of the wipe and the left
-- arm is solved onto the nose with hg.PoseArmC.
-- ---------------------------------------------------------------------------
local function Wiping(ply)
	local at = ply:GetNWFloat(NW_WIPE, 0)
	return at > 0 and CurTime() - at < WIPE_LEN, at
end

timer.Simple(0, function()
	if not hg or not hg.ShouldTPIK or hg.HG_NoseWipeTPIK then return end
	hg.HG_NoseWipeTPIK = true
	local old = hg.ShouldTPIK
	hg.ShouldTPIK = function(ply, ...)
		if IsValid(ply) and not IsValid(ply.FakeRagdoll) and Wiping(ply) then
			-- keep the TPIK cache in step (same as the execution wrapper)
			ply.cachedval = false
			ply.cachedtpik = CurTime() + 0.1
			ply.HG_WipeTPIKOff = true
			return false
		end
		if IsValid(ply) and ply.HG_WipeTPIKOff then
			ply.HG_WipeTPIKOff = nil
			ply.cachedtpik = 0
		end
		return old(ply, ...)
	end
end)

local L_FINGERS = { "Finger0", "Finger01", "Finger02", "Finger1", "Finger11", "Finger12", "Finger2", "Finger21", "Finger22",
	"Finger3", "Finger31", "Finger32", "Finger4", "Finger41", "Finger42" }
local wipePosed = setmetatable({}, { __mode = "k" })

local function ResetLeftArm(ply)
	local b = hg.ArmBonesC and hg.ArmBonesC(ply, "L")
	if b then for i = 1, 3 do ply:ManipulateBoneAngles(b[i], angle_zero) end end
	for _, name in ipairs(L_FINGERS) do
		local bone = ply:LookupBone("ValveBiped.Bip01_L_" .. name)
		if bone then ply:ManipulateBoneAngles(bone, angle_zero) end
	end
end

local function Smooth(x)
	x = math.Clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

hook.Add("Think", "HG_NoseWipePose", function()
	if not hg or not hg.PoseArmC or not hg.ArmBonesC or not hg.ReadArmC then return end
	local now = CurTime()
	for _, ply in player.Iterator() do
		local on, at = Wiping(ply)
		if on and ply:Alive() and not IsValid(ply.FakeRagdoll) and not ply:IsDormant()
			and ply:GetPos():DistToSqr(EyePos()) < 2000 * 2000 then
			local b = hg.ArmBonesC(ply, "L")
			if not b then continue end
			for i = 1, 3 do ply:ManipulateBoneAngles(b[i], angle_zero) end
			ply:SetupBones()
			local m = hg.ReadArmC(ply, b)
			local nose = NosePos(ply)
			if not (m and nose) then continue end

			-- up (0-0.3), the wrist sweeps across under the nose (0.3-0.75), down (0.75-1)
			local f = (now - at) / WIPE_LEN
			local w = f < 0.3 and Smooth(f / 0.3) or (f > 0.75 and Smooth((1 - f) / 0.25) or 1)
			local sweep = (f >= 0.3 and f <= 0.75) and math.sin((f - 0.3) / 0.45 * math.pi * 2) or 0
			local ra = ply.GetRenderAngles and ply:GetRenderAngles() or ply:GetAngles()
			local yaw = Angle(0, ra.y, 0)
			local fwd, right = yaw:Forward(), yaw:Right()
			local target = nose + fwd * 2.5 - right * (1.5 - sweep * 3) - Vector(0, 0, 2)
			local pole = (-right + Vector(0, 0, -1)):GetNormalized() -- elbow out and down
			hg.PoseArmC(ply, b, m, target, pole, w)
			if hg.ClenchHandC then hg.ClenchHandC(ply, "L", 0.35 * w, false, true) end
			wipePosed[ply] = true

			-- the wipe smears some of the streak off the lip
			local s = streak[ply]
			if s and f > 0.35 and f < 0.7 then s.len = math.max(s.len - FrameTime() * 2, 0.4) end
		elseif wipePosed[ply] then
			wipePosed[ply] = nil
			ResetLeftArm(ply)
		end
	end
end)
