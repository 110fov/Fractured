-- Drink. What is in the stomach (org.hgBoozeIn) goes over into the blood (org.hgBooze, 1 = a bottle of
-- beer) in the course of a minute, so it comes on by degrees:
--   a few gulps    warm, soft light, less pain and fear
--   a bottle       the edges go soft, what moves leaves a trail, the talking slurs
--   two or more    everything twice, the floor swims, the legs do steps of their own (sh_overdose.lua:
--                  O.Stagger, cl_overdose_pose.lua), and anybody can take them by the arm and lead them off
-- It is a good time: they laugh, they like everybody. Nobody is sick, passes out or dies of it.
-- The bottles: weapon_hg_beer, weapon_hg_wine, weapon_hg_whiskey.  hg_dose alcohol [bottles] (admin)

hg = hg or {}
hg.Booze = hg.Booze or {}
local B = hg.Booze
B.MOST = 3.2
local clamp, min, max, sin, cos, exp, floor = math.Clamp, math.min, math.max, math.sin, math.cos, math.exp, math.floor
local function Smooth(x) x = clamp(x, 0, 1) return x * x * (3 - 2 * x) end

-- 0 sober .. 1 as drunk as it gets
function B.Level(ply) return clamp(ply:GetNWFloat("hgBooze", 0) / 2.2, 0, 1) end
-- how much of that is in the legs (hg.Drunk, sh_drunk.lua)
function B.Legs(ply) return clamp((ply:GetNWFloat("hgBooze", 0) - 0.65) / 1.5, 0, 1) end

if SERVER then
	local rand, random = math.Rand, math.random
	local WARM = { "That's warm all the way down.", "Better. Much better.", "Oh, that's good.", "It doesn't hurt as much now." }
	local TIPSY = { "I feel great.", "Everybody here is so nice.", "Why was I so worried?", "This is a good night." }
	local DRUNK = { "The floor keeps moving. Heh.", "I'm fine. I'm totally fine.", "How many of those did I have?", "Whoa... easy... easy...", "I love you guys. I really do.",
		"There's two of everybody. Twice as many friends.", "Heheh... what was I doing?", "I could walk straight if I wanted to.", "Somebody should sing something." }
	local told = {}
	local function Tell(ply, every, list)
		if not ply.Notify or ply.organism.otrub or (told[ply] or 0) > CurTime() then return end
		told[ply] = CurTime() + every
		ply:Notify(list[random(#list)], 6, "booze", 0)
	end
	local function Send(ply, b)
		b = b <= 0 and 0 or max(math.Round(b * 25) / 25, 0.04)
		if ply.hgBoozeSent ~= b then ply.hgBoozeSent = b ply:SetNWFloat("hgBooze", b) end
	end

	function B.Swallow(ply, much)
		local org = IsValid(ply) and ply.organism
		if org then org.hgBoozeIn = min((org.hgBoozeIn or 0) + much, B.MOST) end
	end

	hook.Add("Org Clear", "hg_alcohol", function(org)
		org.hgBooze, org.hgBoozeIn, org.hgBoozeFun = nil, nil, nil
		local ply = org.owner
		if IsValid(ply) and ply:IsPlayer() then Send(ply, 0) end
	end)
	hook.Add("PlayerDisconnected", "hg_alcohol", function(ply) told[ply] = nil end)

	hook.Add("Org Think", "hg_alcohol", function(ply, org, dt)
		if not IsValid(ply) or not ply:IsPlayer() then return end
		local b, inn = org.hgBooze or 0, org.hgBoozeIn or 0
		if not ply:Alive() then b, inn = 0, 0 end
		if b <= 0 and inn <= 0 then
			if (ply.hgBoozeSent or 0) ~= 0 then Send(ply, 0) end
			return
		end
		local now = CurTime()
		dt = clamp(dt or 0, 0, 0.5)
		local over = min(inn, dt * (0.012 + inn / 24))
		org.hgBoozeIn = inn - over
		b = clamp(b + over - dt / 200, 0, B.MOST)
		org.hgBooze = b
		Send(ply, b)
		org.analgesia = max(org.analgesia or 0, min(b * 0.34, 0.8))
		local calm = dt * 0.09 * min(b, 1.5)
		for _, n in ipairs({ "fear", "anxiety", "anger", "despair", "sorrow" }) do if isnumber(org[n]) then org[n] = max(org[n] - calm, 0) end end
		local k = clamp(b / 2.2, 0, 1)
		-- (it shows in the face: sh_mood_show.lua)
		if isnumber(org.happiness) then org.happiness = max(org.happiness, min(0.4 + 1.9 * k, 1.8) * Smooth(b / 0.3)) end
		if k < 0.35 then
			if b > 0.2 then Tell(ply, 90, WARM) end
			return
		end
		org.slur = max(org.slur or 0, 0.12 + 0.62 * (k - 0.35) / 0.65)
		Tell(ply, 34, k > 0.6 and DRUNK or TIPSY)
		-- a laugh at nothing, a burp
		org.hgBoozeFun = org.hgBoozeFun or now + rand(12, 30)
		if now > org.hgBoozeFun then
			org.hgBoozeFun = now + rand(24, 60) * (1.4 - 0.6 * k)
			if org.otrub then return end
			local body = hg.GetCurrentCharacter(ply)
			if not IsValid(body) then return end
			local f = ThatPlyIsFemale and ThatPlyIsFemale(ply)
			if random(4) == 1 then body:EmitSound("snd_jack_hmcd_burp.wav", 62, random(92, 108) + (f and 14 or 0), 0.6)
			else body:EmitSound(f and "zbattle/laugh/f_laugh" .. random(6) .. ".ogg" or "zbattle/laugh/laugh" .. random(7) .. ".ogg", 68, hg.VoicePitch and hg.VoicePitch(ply) or 100, 0.6) end
		end
	end)
	return
end

---------------------------------------------------------------------------
-- what it is like from inside
---------------------------------------------------------------------------
local COPY = CreateMaterial("hg_booze_copy", "UnlitGeneric", { ["$basetexture"] = "_rt_FullFrameFB", ["$vertexcolor"] = 1, ["$vertexalpha"] = 1, ["$translucent"] = 1, ["$ignorez"] = 1 })
local LID = Material("fractured/od/lid")
local MOD = { ["$pp_colour_addr"] = 0, ["$pp_colour_addg"] = 0, ["$pp_colour_addb"] = 0, ["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1, ["$pp_colour_colour"] = 1, ["$pp_colour_mulr"] = 0, ["$pp_colour_mulg"] = 0, ["$pp_colour_mulb"] = 0 }
local K, lids, cvFx, test, testUntil = 0, 0, nil, nil, 0
B.SelfK = 0

local function Rect(x, y, w, h, a, turn)
	surface.SetMaterial(COPY)
	surface.SetDrawColor(255, 255, 255, a)
	surface.DrawTexturedRectRotated(x + w / 2, y + h / 2, w, h, turn)
end

hook.Add("RenderScreenspaceEffects", "hg_alcohol", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local want = 0
	if ply:Alive() then want = max(B.Level(ply), 0.75 * (hg.Drunk and hg.Drunk(ply) or 0)) else K = 0 end
	if test then if CurTime() > testUntil then test = nil else want = test end end
	local ft = min(FrameTime(), 0.1)
	K = K + (want - K) * (1 - exp(-ft * 0.55))
	cvFx = cvFx or GetConVar("hg_overdose_fx")
	local k = K * (cvFx and cvFx:GetFloat() or 1)
	B.SelfK = k
	if hg.DrugMix then k = k * hg.DrugMix.Tame() end
	local org = ply.new_organism or ply.organism
	if k < 0.01 or istable(org) and org.otrub then return end
	local t, w, h = CurTime(), ScrW(), ScrH()
	local warm, soft, two, far = Smooth(k / 0.4), Smooth((k - 0.12) / 0.55), Smooth((k - 0.34) / 0.5), Smooth((k - 0.68) / 0.32)
	-- now and then they pull themselves together and it is almost clear for a moment
	local sharp = Smooth(sin(t * 0.37 + 1) * 4 - 2.9)

	MOD["$pp_colour_addr"] = 0.034 * warm
	MOD["$pp_colour_addg"] = 0.015 * warm
	MOD["$pp_colour_colour"] = 1 + 0.3 * warm - 0.1 * far
	MOD["$pp_colour_contrast"] = 1 + 0.05 * warm + 0.04 * far
	MOD["$pp_colour_brightness"] = -0.012 * warm - 0.03 * soft
	DrawColorModify(MOD)
	-- (lamps get a halo. In daylight it must not all go white)
	DrawBloom(0.74 - 0.06 * soft, 0.2 * warm + 0.26 * soft, 5 + 7 * soft, 5 + 7 * soft, 1, 1, 1, 0.86, 0.62)
	local float = B.SelfK >= 0.15 and clamp(ply:GetNWFloat("hgKet", 0), 0, 1) or 0 -- (sh_frac_drugs.lua)
	if soft > 0.03 or float > 0.03 then
		DrawMotionBlur(min(Lerp(soft, 0.85, 0.2 + 0.25 * sharp), 1 - 0.91 * float), max(0.88 * soft, 0.62 * float), 0.01)
		DrawToyTown(2 + floor(2.5 * soft), h * (0.14 + 0.36 * soft) * (1 - 0.6 * sharp))
	end
	if two < 0.02 and far < 0.02 then return end

	-- everything twice: the two pictures drift apart, round each other and together again
	render.UpdateScreenEffectTexture()
	cam.Start2D()
	local off = w * (0.008 + 0.03 * two) * two * (0.62 + 0.38 * sin(t * 0.53)) * (1 - 0.8 * sharp)
	local ox, oy, turn = cos(t * 0.41) * off, sin(t * 0.63) * off * 0.45, 2.4 * two * sin(t * 0.47)
	local z = off + 8 + w * 0.024 * two
	Rect(ox - z, oy - z, w + 2 * z, h + 2 * z, 118 * two, turn)
	if far > 0.02 then Rect(-ox * 0.8 - z, -oy - z, w + 2 * z, h + 2 * z, 66 * far, -turn * 0.7) end
	-- heavy lids
	local blink = sin(clamp(((t * 0.17) % 1) / 0.1, 0, 1) * math.pi) ^ 2
	-- (an opioid has lids of its own)
	local far = far * (1 - clamp((hg.Overdose and hg.Overdose.SelfK or 0) * 3, 0, 1))
	lids = lids + (far * (0.16 + 0.1 * sin(t * 0.6)) + 0.72 * blink * far - lids) * (1 - exp(-ft * 6))
	if lids > 0.01 and not LID:IsError() then
		local lh = h * 0.95
		local y = -0.78 * lh + lids * 0.74 * h
		local rim = math.ceil(lh / 128) + 1
		surface.SetMaterial(LID)
		surface.SetDrawColor(12, 4, 3, 255)
		render.SetScissorRect(0, 0, w, max(y + lh - rim, 0), true)
		surface.DrawTexturedRect(-w * 0.04, y, w * 1.08, lh)
		render.SetScissorRect(0, 0, 0, 0, false)
		local y2 = h - 0.22 * lh - lids * 0.36 * h
		render.SetScissorRect(0, y2 + rim, w, h, true)
		surface.DrawTexturedRectRotated(w / 2, y2 + lh / 2, w * 1.08, lh, 180)
		render.SetScissorRect(0, 0, 0, 0, false)
	end
	cam.End2D()
end)

-- the view swims, and goes back with the head for a drink (down to the top of the bottle to open it)
hook.Add("PostHGCalcView", "hg_alcohol", function(ply, view)
	if ply ~= LocalPlayer() or not view or not view.angles then return end
	local wep = ply:GetActiveWeapon()
	local st = IsValid(wep) and wep.Bottle and wep.hgT
	local b = st and st.body and CurTime() - st.at < 0.2 and st.body
	local up, work = b and b.up or 0, b and b.work or 0
	local k = Smooth((B.SelfK - 0.06) / 0.9)
	if k < 0.005 and up < 0.005 and work < 0.005 then return end
	if not (hg.ThroughOwnEyes and hg.ThroughOwnEyes()) then return end
	local a, t = view.angles, CurTime()
	local p = k * (1.6 * sin(t * 0.71) + 0.9 * sin(t * 1.63 + 1)) - up * (3 + 5 * (b and b.back or 0)) + 9 * work
	local y = k * (2.6 * sin(t * 0.57 + 2) + 1.1 * sin(t * 1.37))
	local r = k * (4.6 * sin(t * 0.49) + 2.2 * sin(t * 1.13 + 0.7))
	view.angles = Angle(clamp(a.p + p, -89, 89), a.y + y, a.r + r)
	if view.fov then view.fov = view.fov * (1 + k * (0.045 * sin(t * 0.83) - 0.03)) end
end)

-- alcohol_screen_test [0-1|off] [seconds]   only on your own screen
concommand.Add("alcohol_screen_test", function(_, _, args)
	if args[1] == "off" then test = nil return end
	test, testUntil = clamp(tonumber(args[1]) or 0.8, 0, 1), CurTime() + (tonumber(args[2]) or 20)
end)