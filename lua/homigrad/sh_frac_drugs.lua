-- Drink and drugs that are not in organism/tier_1/modules/sv_opioid.lua, and putting them into
-- something somebody else is going to swallow or smoke.
--
--   alcohol       org.hgBooze: 1 = one bottle. A little takes pain and fear away, from about one
--                 and a half on they are drunk (sh_drunk.lua): they stumble with some control, can
--                 be led by the arm, are sick, and far beyond that they pass out. Nobody dies of it
--   thebaine      org.hgTheb: half a vial kills pain and slows the heart. More than that and the
--                 muscles start to jerk by themselves, down to cramps that throw them to the floor.
--                 The body gets used to it (ply.hgThebTol)
--   oxymorphone   an opioid that stays in the blood for minutes (org.hgOxy). One vial is a great
--                 deal of pain relief, two make them cold, weak and faint, three stop the heart
--   ketamine      org.hgKet: nothing hurts and the floor is far away. A lot of it and they lie
--                 there with open eyes and watch themselves from above; they keep breathing
--
-- hg.Drugs.Lace(ent, name, doses, by)   into food, a bottle or a packet of cigarettes
-- hg.Drugs.Pass(ent, ply, part)         part (0..1) of what is in it goes into them

hg = hg or {}
hg.Drugs = hg.Drugs or {}
local D = hg.Drugs

local clamp, min, max, sin, rand, random = math.Clamp, math.min, math.max, math.sin, math.Rand, math.random

D.NAMES = { thebaine = "Thebaine", oxymorphone = "Oxymorphone", ketamine = "Ketamine" }
D.VIALS = { weapon_thebaine = "thebaine", weapon_oxymorphone = "oxymorphone", weapon_ketamine = "ketamine" }
-- what they can be put into
D.INTO = { weapon_bigconsumable = true, weapon_smallconsumable = true, weapon_hg_beer = true, weapon_hg_cigs = true, weapon_painkillers = true }

function D.CanLace(ent) return IsValid(ent) and D.INTO[ent:GetClass()] or false end

---------------------------------------------------------------------------
-- a syringe or a vial held over it: the wrist turns over and shakes it in (also cyanide and VX)
---------------------------------------------------------------------------
D.POUR = 1.25

hook.Add("SetupMove", "hg_ketamine", function(ply, mv)
	local k = ply:GetNWFloat("hgKet", 0)
	if k < 0.05 then return end
	mv:SetMaxClientSpeed(mv:GetMaxClientSpeed() * (1 - 0.42 * clamp(k, 0, 1)))
end)

if SERVER then
	function D.Lace(ent, name, doses, by)
		if not D.CanLace(ent) or not D.NAMES[name] then return false end
		ent.hgLaced = ent.hgLaced or {}
		ent.hgLaced[name] = (ent.hgLaced[name] or 0) + doses
		if hg.PoisonDone and IsValid(by) then hg.PoisonDone(by, ent, D.NAMES[name] .. " in it") end
		return true
	end

	function D.Give(ply, name, k)
		local org = IsValid(ply) and ply.organism
		if not org then return end
		if name == "thebaine" then org.hgTheb = (org.hgTheb or 0) + k
		elseif name == "ketamine" then org.hgKet = (org.hgKet or 0) + k
		elseif name == "oxymorphone" then
			org.opioidType = "oxymorphone"
			org.hgOxy = (org.hgOxy or 0) + k * 1.15
		end
	end

	function D.Pass(ent, ply, part)
		local org = IsValid(ply) and ply.organism
		if not IsValid(ent) or not org then return end
		if ent.hgLaced then
			for name, k in pairs(ent.hgLaced) do D.Give(ply, name, k * part) end
		end
		-- cyanide: the first mouthful has it all, it lies on top
		if (ent.ConsumePoisoned_KCN or 0) > 0 and ent.PoisonKCNOrganism then ent:PoisonKCNOrganism(org) end
	end
	-- food and pills are swallowed at once (weapon_bandage_sh.lua, PostHeal)
	function D.Swallowed(ent, org)
		if not ent.hgLaced or not IsValid(org.owner) then return end
		D.Pass(ent, org.owner, 1)
		ent.hgLaced = nil
	end

	-- wep is held over ent for a moment, then fn
	function D.PourStart(wep, ent, fn)
		local ply = wep:GetOwner()
		if not IsValid(ply) or (wep.hgPourNext or 0) > CurTime() then return false end
		wep.hgPourNext = CurTime() + D.POUR + 0.15
		wep:SetNWEntity("hgPourOn", ent)
		wep:SetNWFloat("hgPourAt", CurTime())
		timer.Simple(D.POUR * 0.62, function()
			if not IsValid(wep) or not IsValid(ply) or not ply:Alive() or wep:GetOwner() ~= ply or ply:GetActiveWeapon() ~= wep then return end
			if not IsValid(ent) or ent:GetOwner() ~= ply and ent:GetPos():DistToSqr(ply:GetShootPos()) > 130 * 130 then return end
			sound.Play("physics/plastic/plastic_box_impact_soft" .. random(1, 4) .. ".wav", ent:GetPos(), 48, random(130, 150), 0.35)
			fn()
		end)
		return true
	end

	local BLOCK = {}
	local function Tell(ply, id, every, list)
		if not ply.Notify or ply.organism and ply.organism.otrub then return end
		BLOCK[ply] = BLOCK[ply] or {}
		if (BLOCK[ply][id] or 0) > CurTime() then return end
		BLOCK[ply][id] = CurTime() + every
		ply:Notify(list[random(#list)], 6, id, 0)
	end
	local function NW(ply, key, v)
		v = math.Round(v, 2)
		if ply[key .. "Sent"] ~= v then ply[key .. "Sent"] = v ply:SetNWFloat(key, v) end
	end
	local function Calm(org, k)
		for _, n in ipairs({ "fear", "anxiety", "anger", "despair" }) do if org[n] then org[n] = max(org[n] - k, 0) end end
	end

	local WARM = { "That's warm all the way down.", "Better. Much better.", "It doesn't hurt as much now." }
	local DRUNK = { "The floor keeps moving.", "I'm fine. I'm totally fine.", "How many of those did I have?", "Whoa... easy... easy...", "Everybody here is so nice." }
	local JERK = { "My arm moved by itself.", "Stop... twitching...", "My jaw is locking up.", "Every sound makes me jump." }
	local COLD = { "I'm so cold...", "My heart is going so slow.", "My legs are water.", "I just need to lie down." }
	local FLOAT = { "My hands are very far away.", "I can't feel my face.", "Am I moving, or is the room?", "None of this is happening to me." }

	hook.Add("Org Clear", "hg_frac_drugs", function(org)
		org.hgBooze, org.hgTheb, org.hgOxy, org.hgKet, org.hgNic = nil, nil, nil, nil, nil
		org.hgJerk, org.hgKHole = nil, nil
		local ply = org.owner
		if IsValid(ply) and ply:IsPlayer() then NW(ply, "hgKet", 0) NW(ply, "hgNic", 0) end
	end)

	hook.Add("Org Think", "hg_frac_drugs", function(ply, org, dt)
		if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
		local now = CurTime()
		dt = clamp(dt or 0, 0, 0.5)

		local b = org.hgBooze or 0
		if b > 0 then
			org.hgBooze = max(b - dt / 210, 0)
			org.analgesia = max(org.analgesia or 0, min(b * 0.34, 0.8))
			Calm(org, dt * 0.05 * min(b, 1.5))
			if b > 0.25 then Tell(ply, "booze_warm", 120, WARM) end
			local k = clamp((b - 1.1) / 1.5, 0, 1)
			if k > 0.02 then
				ply:SetNWFloat("hgDrunkFade", 1)
				ply:SetNWFloat("hgDrunkTill", now + 3)
				NW(ply, "hgDrunkK", 0.3 + 0.7 * k)
				org.slur = max(org.slur or 0, 0.25 + 0.55 * k)
				if k > 0.15 then Tell(ply, "booze_drunk", 26, DRUNK) end
				if k > 0.5 then
					org.hgBoozeSick = org.hgBoozeSick or now + rand(14, 30)
					if now > org.hgBoozeSick then
						org.hgBoozeSick = now + rand(28, 60)
						org.hgBooze = b - 0.22
						if hg.QueueVomit then hg.QueueVomit(ply, rand(0.2, 1), hg.PUKE_FOOD, rand(0.4, 0.8), { "Oh no... it's coming back up..." }) end
					end
				end
				-- (out cold, but the breath goes on)
				if b > 3.2 then
					org.hgBoozeOut = org.hgBoozeOut or now + rand(4, 10)
					if now > org.hgBoozeOut then org.unconUntil = max(org.unconUntil or 0, now + 1.5) end
				else org.hgBoozeOut = nil end
			end
		end

		local t = org.hgTheb or 0
		if t > 0 then
			org.hgTheb = max(t - dt / 260, 0)
			org.analgesia = max(org.analgesia or 0, min(t, 0.7) * 1.15)
			if org.pulse then org.pulse = math.Approach(org.pulse, 58, dt * 2.4 * min(t, 1)) end
			local tol = ply.hgThebTol or 0
			local over = t - 0.62 - tol * 0.5
			if over > 0 then
				org.disorientation = max(org.disorientation or 0, 0.7 * min(over, 1.5))
				org.anger = min((org.anger or 0) + dt * 0.02, 1)
				org.hgJerk = org.hgJerk or now + rand(3, 7)
				if now >= org.hgJerk then
					org.hgJerk = now + rand(2.2, 7) / (0.6 + over)
					ply.hgThebTol = min(tol + 0.03, 1)
					local rag = ply.FakeRagdoll
					ply:ViewPunch(Angle(rand(-9, 5), rand(-9, 9), rand(-12, 12)) * min(0.5 + over, 1.6))
					org.painadd = (org.painadd or 0) + 2.5 * over
					Tell(ply, "theb", 14, JERK)
					if IsValid(rag) then
						for i = 0, rag:GetPhysicsObjectCount() - 1 do
							local p = rag:GetPhysicsObjectNum(i)
							if IsValid(p) then p:AddVelocity(VectorRand() * 90 * min(over + 0.4, 1.6)) end
						end
					elseif over > 0.95 and not org.seizureActive then
						-- a cramp of the whole body, the back bent like a bow: awake through all of it
						hg.StartSeizure(ply, rand(4, 7))
					elseif over > 0.35 and random() < 0.5 and hg.LightStunPlayer then
						if hg.NoteKnock then hg.NoteKnock(ply, VectorRand(), 30, "body", "shove", 0.3) end
						pcall(hg.LightStunPlayer, ply, 1)
					end
				end
			end
		end

		local o = org.hgOxy or 0
		if o > 0 then
			org.hgOxy = max(o - dt * ((org.naloxone or 0) > 0 and 0.12 or 1 / 330), 0)
			org.opioidType = org.opioidType or "oxymorphone"
			org.analgesia = max(org.analgesia or 0, min(o, 3.9))
			local od = org.opioidOverdose or 0
			if od > 0.04 then
				Tell(ply, "oxy", 22, COLD)
				if org.temperature then org.temperature = math.Approach(org.temperature, 33.4, dt * 0.05 * od) end
				if org.pulse then org.pulse = math.Approach(org.pulse, 38, dt * 3 * od) end
				if org.stamina then org.stamina[1] = min(org.stamina[1], 180 - 110 * od) end
				-- the lights go out for a second or two
				org.hgFaint = org.hgFaint or now + rand(12, 25)
				if now > org.hgFaint then org.hgFaint = now + rand(14, 34) * (1.2 - od * 0.6) org.unconUntil = max(org.unconUntil or 0, now + rand(1.2, 3)) end
				if od > 0.92 then
					org.hgOxyStop = org.hgOxyStop or now + rand(25, 45)
					if now > org.hgOxyStop then org.heartstop = true end
				else org.hgOxyStop = nil end
			end
		end

		local k = org.hgKet or 0
		if k > 0 or (ply.hgKetSent or 0) > 0 then
			org.hgKet = max(k - dt / 120, 0)
			NW(ply, "hgKet", k)
			org.analgesia = max(org.analgesia or 0, min(k * 1.5, 1.3))
			if org.despair then org.despair = max(org.despair - dt * 0.05, 0) end
			org.slur = max(org.slur or 0, min(k, 1) * 0.6)
			org.disorientation = max(org.disorientation or 0, min(k, 1) * 0.5)
			if k > 0.15 then Tell(ply, "ket", 18, FLOAT) end
			-- too far out to stand
			if k > 0.95 then
				org.hgKHole = org.hgKHole or now + 3
				if now > org.hgKHole then
					if not IsValid(ply.FakeRagdoll) and not ply:InVehicle() then hg.Fake(ply) end
					org.lightstun = max(org.lightstun or 0, now + 1.5)
				end
			else org.hgKHole = nil end
		end

		local n = org.hgNic or 0
		if n > 0 or (ply.hgNicSent or 0) > 0 then
			org.hgNic = max(n - dt / 170, 0)
			NW(ply, "hgNic", n)
		end
	end)

	-- (admin) hg_dose <alcohol|thebaine|oxymorphone|ketamine|heroin|fentanyl|morphine> [amount] [part of a name]
	function D.Force(ply, what, much)
		local org = IsValid(ply) and ply.organism
		if not org then return false end
		if what == "alcohol" then org.hgBooze = (org.hgBooze or 0) + much
		elseif D.NAMES[what] then D.Give(ply, what, much)
		elseif what == "heroin" or what == "fentanyl" or what == "morphine" then org.opioidType = what org.analgesiaAdd = min((org.analgesiaAdd or 0) + much, 4)
		elseif what == "sober" then
			for _, key in ipairs({ "hgBooze", "hgTheb", "hgOxy", "hgKet", "hgNic" }) do org[key] = nil end
			org.analgesia, org.analgesiaAdd, org.opioidOverdose, org.opioidOdSince = 0, 0, 0, nil
			ply:SetNWFloat("hgDrunkTill", 0)
			NW(ply, "hgKet", 0) NW(ply, "hgNic", 0)
		else return false end
		return true
	end
	concommand.Add("hg_dose", function(ply, _, a)
		if IsValid(ply) and not ply:IsAdmin() then return end
		local who = ply
		if a[3] then for _, p in player.Iterator() do if p:Nick():lower():find(a[3]:lower(), 1, true) then who = p end end end
		D.Force(who, a[1] or "", tonumber(a[2]) or 1)
	end)
	return
end

---------------------------------------------------------------------------
-- the hand over it. Weapons of other bases get it as FracHold (cl_tpik.lua)
---------------------------------------------------------------------------
function D.Pour(wep, ply, ent)
	local at = wep:GetNWFloat("hgPourAt", 0)
	local t = CurTime() - at
	if at <= 0 or t > D.POUR or ent ~= ply then return false end
	local H = hg.FracHands
	local fr = H and H.Frame(ply)
	if not fr or not hg.CanUseRightHand(ply) then return false end
	local on = wep:GetNWEntity("hgPourOn")
	local E = H.Ease
	local own = IsValid(on) and on:GetOwner() == ply
	local held = own or not IsValid(on)
	local mark = held and fr.mid + fr.fwd * 15 - fr.up * 7 - fr.right * 2 or on:WorldSpaceCenter()
	local w = E(t / 0.34) * (1 - E((t - D.POUR + 0.3) / 0.3))
	local tip = E((t - 0.3) / 0.22) * (1 - E((t - 0.95) / 0.2))
	local shake = sin(t * 46) * tip
	local over = mark + fr.up * (6.5 + 0.7 * shake) + fr.right * 1.5
	-- the palm turns down and tips it out
	local fingers = LerpVector(tip, fr.fwd - fr.right * 0.25, fr.fwd * 0.7 - fr.right * 0.7 - fr.up * 0.25)
	local normal = LerpVector(tip, -fr.right, -fr.up - fr.right * 0.35)
	local ang = H.PalmAngle(fingers, normal)
	local wrist, a, pole = H.Settle(ply, fr, "R", over, ang, 24)
	ply.lerp_rh = 1
	H.Pole(ply, "R", pole, w)
	H.Place(ply, wep, "R", wrist, a, w)
	H.Fingers(ply, "R", { -30, -40, -26, w = w })
	if held and hg.CanUseLeftHand(ply) then
		local la = H.PalmAngle(fr.right * 0.8 + fr.fwd * 0.5, fr.up * 0.9 - fr.right * 0.1)
		ply.lerp_lh = 1
		H.ElbowOut(ply, fr, "L", 10, 11, 0)
		H.Place(ply, wep, "L", H.Reach(fr, "L", H.WristFor(mark - fr.up * 1.5, la), 22), la, w)
		H.Fingers(ply, "L", { -20, -28, -18, w = w })
	end
	wep.hgPourBody = w
	if tip > 0.6 and (wep.hgPourDust or 0) < CurTime() then
		wep.hgPourDust = CurTime() + 0.05
		local em = ParticleEmitter(over)
		local p = em and em:Add("particle/smokesprites_0001", over - fr.up * 1.5)
		if p then
			p:SetVelocity(Vector(0, 0, -16) + VectorRand(-3, 3)) p:SetGravity(Vector(0, 0, -90)) p:SetDieTime(0.3)
			p:SetStartAlpha(150) p:SetEndAlpha(0) p:SetStartSize(0.25) p:SetEndSize(0.7) p:SetColor(226, 222, 210)
		end
		if em then em:Finish() end
	end
	return true
end
-- bent over it, looking at the fingers
function D.PourBody(wep)
	local w = wep.hgPourBody or 0
	if w <= 0 or CurTime() - wep:GetNWFloat("hgPourAt", 0) > D.POUR then return end
	return 7 * w, -6 * w, 1.4 * w, 0, 0, 12 * w
end
hook.Add("OnEntityCreated", "hg_pour_hands", function(ent)
	timer.Simple(0, function()
		if not IsValid(ent) or not ent:IsWeapon() then return end
		local c = ent:GetClass()
		if (c:find("weapon_traitor_poison", 1, true) or D.VIALS[c]) and not ent.hgPours then
			ent.hgPours = true
			local hold, body = ent.FracHold, ent.FracBody
			ent.FracHold = function(self, ply, e) if D.Pour(self, ply, e) then return end if hold then return hold(self, ply, e) end end
			ent.FracBody = function(self) local a, b2, c2, d, e2, f = D.PourBody(self) if a then return a, b2, c2, d, e2, f end if body then return body(self) end end
		end
	end)
end)

-- where food can be laced: what it says at the crosshair
function D.LookHUD(wep)
	if not hg.PoisonLook or LocalPlayer():InVehicle() then return end
	local tr = hg.eyeTrace(LocalPlayer())
	local ent = tr and tr.Entity
	if not D.CanLace(ent) then return end
	hg.PoisonLook(wep, { ent = ent, tag = D.NAMES[D.VIALS[wep:GetClass()]] or "", verb = "Right mouse: put it in", note = "Food, drink, pills and cigarettes take it" })
end

---------------------------------------------------------------------------
-- what ketamine looks like from inside: far away, slow, and at last from above
---------------------------------------------------------------------------
local ket, hole = 0, 0
hook.Add("RenderScreenspaceEffects", "hg_ketamine", function()
	local me = LocalPlayer()
	ket = math.Approach(ket, me:Alive() and clamp(me:GetNWFloat("hgKet", 0), 0, 1.4) or 0, FrameTime() * 0.4)
	if ket < 0.03 then return end
	local k, now = min(ket, 1), RealTime()
	DrawMotionBlur(0.09, 0.62 * k, 0.02)
	DrawSharpen(-0.6 * k, 2 + 1.4 * sin(now * 0.7))
	DrawColorModify({ ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0.012 * k, ["$pp_colour_addb"] = 0.05 * k, ["$pp_colour_brightness"] = -0.05 * k,
		["$pp_colour_contrast"] = 1 - 0.12 * k + 0.05 * k * sin(now * 0.9), ["$pp_colour_colour"] = 1 - 0.55 * k + 0.35 * k * sin(now * 0.37), ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 })
end)
hook.Add("PostHGCalcView", "hg_ketamine", function(ply, view)
	if not view or ply ~= LocalPlayer() then return end
	local want = ply:Alive() and ply:GetNWFloat("hgKet", 0) > 0.95 and IsValid(ply:GetNWEntity("FakeRagdoll")) and 1 or 0
	hole = math.Approach(hole, want, FrameTime() / 5)
	local now = RealTime()
	if ket > 0.05 then
		local k = min(ket, 1)
		view.angles = view.angles + Angle(sin(now * 0.51) * 2.4, sin(now * 0.37) * 3, sin(now * 0.43) * 5) * k
		view.fov = (view.fov or 90) + (6 + 6 * sin(now * 0.6)) * k
	end
	if hole > 0 then
		-- out of the body and up under the ceiling
		local e = hole * hole * (3 - 2 * hole)
		local rag = ply:GetNWEntity("FakeRagdoll")
		local from = view.origin
		local over = (IsValid(rag) and rag:WorldSpaceCenter() or from)
		local up = util.TraceHull({ start = over, endpos = over + Vector(sin(now * 0.2) * 24, math.cos(now * 0.17) * 24, 130), mins = Vector(-5, -5, -5), maxs = Vector(5, 5, 5), mask = MASK_SOLID_BRUSHONLY }).HitPos
		view.origin = LerpVector(e, from, up)
		view.angles = LerpAngle(e, view.angles, Angle(86, now * 5 % 360, 0))
		view.drawviewer = view.drawviewer or e > 0.15
	end
end)