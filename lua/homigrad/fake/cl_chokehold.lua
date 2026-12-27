-- The chokehold on the client: the holder's arm round the neck, the struggle on
-- screen for both of them, and the sound of it. (Server: sv_chokehold.lua)

local H -- hg.FracHands, loaded by the time anything is drawn

---------------------------------------------------------------------------
-- arms: the right forearm goes across the throat with the elbow under the chin,
-- the left hand presses the back of the head into it
---------------------------------------------------------------------------
local function Bone(ent, name)
	local b = ent:LookupBone("ValveBiped.Bip01_" .. name)
	local m = b and ent:GetBoneMatrix(b)
	if m then return m:GetTranslation(), m:GetAngles() end
end

function hg.ChokeHands(ply, ent, wpn)
	if ent ~= ply or not IsValid(wpn) then return end
	local st = ply.fracChoke
	local rag = wpn.GetIsChoking and wpn:GetIsChoking() and wpn:GetChokeTarget() or nil
	local on = IsValid(rag) and ply:Alive()
	if not on and not st then return end
	H = H or hg.FracHands
	if not st then st = { w = 0, at = CurTime(), tight = 0 } ply.fracChoke = st end
	local now = CurTime()
	local dt = math.Clamp(now - st.at, 0, 0.1)
	st.at = now
	st.w = math.Approach(st.w, on and 1 or 0, dt / (on and 0.6 or 0.35))
	if st.w <= 0 and not on then ply.fracChoke = nil return end
	if on then st.rag = rag end
	rag = st.rag
	if not IsValid(rag) then ply.fracChoke = nil return end

	local head = Bone(rag, "Head1")
	local neck = Bone(rag, "Neck1") or head
	local _, chest = Bone(rag, "Spine2")
	local fr = H.Frame(ply)
	if not head or not chest or not fr then return end
	-- the neck of the one being held, not the holder's: up, front, left
	local up = head - neck
	if up:LengthSqr() < 0.1 then up = chest:Forward() end
	up:Normalize()
	local front = -chest:Right()
	front = front - up * front:Dot(up)
	if front:LengthSqr() < 0.05 then front = fr.fwd - up * fr.fwd:Dot(up) end
	front:Normalize()
	local left = up:Cross(front)

	-- squeezing shakes the arms
	local want = on and ply == LocalPlayer() and input.IsMouseDown(MOUSE_LEFT) and 1 or 0
	st.tight = Lerp(1 - math.exp(-dt * 10), st.tight, want)
	local pull = 0.5 + 0.5 * math.sin(now * 2.6) + st.tight
	local shiver = left * (math.sin(now * 23) * 0.08 * (1 + st.tight)) + up * (math.sin(now * 19 + 1) * 0.08)

	local w = H.Ease(st.w)
	if hg.CanUseRightHand(ply) then
		-- the hand ends up past the far side of the neck, on the other arm
		local fingers = (left * 0.72 - front * 0.62 + up * 0.18):GetNormalized()
		local ang = H.PalmAngle(fingers, -left * 0.62 - front * 0.72)
		local pos = neck + left * 5.2 + front * (2.6 - 0.5 * pull) + up * 0.6 + shiver
		-- over the shoulder and round, never through the head
		pos = pos + front * (7 * math.sin(math.min(st.w, 1) * math.pi) * (1 - w * 0.4))
		H.Pole(ply, "R", neck + front * (15 - pull) - left * 5 - up * 6)
		H.Place(ply, wpn, "R", H.Reach(fr, "R", pos, 22), ang, w)
		H.Fingers(ply, "R", { -38, -46, -28, w = w, amp = 0.05, rate = 7 })
	end
	if hg.CanUseLeftHand(ply) then
		local w2 = H.Ease((st.w - 0.35) / 0.65)
		if w2 > 0.01 then
			local fingers = (up * 0.75 - left * 0.6):GetNormalized()
			local ang = H.PalmAngle(fingers, front)
			local palm = head + up * 1.6 - front * (4.4 - 0.3 * pull) + left * 1.2 - shiver
			H.ElbowOut(ply, fr, "L", 11, 9, 3)
			H.Place(ply, wpn, "L", H.Reach(fr, "L", H.WristFor(palm, ang), 22), ang, w2)
			H.Fingers(ply, "L", { -16, -24, -14, w = w2, amp = 0.05, rate = 6 })
		end
	end
end

---------------------------------------------------------------------------
-- screen
---------------------------------------------------------------------------
hg.Kit.Fonts("choke", function(mk)
	mk("FracChokeKey", 36, 400, hg.Kit.HEAD)
	mk("FracChokeLine", 22, 400)
end)

local function Ball(x, y, r, col) draw.RoundedBox(r, x - r, y - r, r * 2, r * 2, col) end

-- little balls in a circle that light up one after another (the same ring the
-- kick from the floor has)
local BALLS = 16
local function Ring(x, y, radius, r, frac, col, a, spread)
	for i = 0, BALLS - 1 do
		local fill = math.Clamp(frac * BALLS - i, 0, 1)
		local t = math.rad(-90 + i / BALLS * 360)
		local d = radius + (spread or 0) * fill
		local rr = math.max(r * (0.75 + 0.45 * fill), 2)
		local bx, by = x + math.cos(t) * d, y + math.sin(t) * d
		Ball(bx, by, rr + 1, Color(0, 0, 0, 120 * a))
		Ball(bx, by, rr, Color(Lerp(fill, 255, col.r), Lerp(fill, 255, col.g), Lerp(fill, 255, col.b), (45 + 195 * fill) * a))
	end
end

local RED, WARM = Color(226, 74, 62), Color(240, 236, 226)
local shown, alpha, press, pressed, freeAt = 0, 0, 0, false, -10
local lastFree

local function Line(text, font, x, y, col, a)
	draw.SimpleText(text, font, x + 1, y + 1, Color(0, 0, 0, 170 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText(text, font, x, y, Color(col.r, col.g, col.b, 235 * a), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

local function Choking(ply)
	local wep = ply:GetActiveWeapon()
	return IsValid(wep) and wep.GetIsChoking and wep:GetIsChoking() and IsValid(wep:GetChokeTarget())
end

local mode, blade
hook.Add("HUDPaint", "hg_chokehold", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local ft = FrameTime()
	local s = ScrH() / 1080
	local x, y = ScrW() / 2, ScrH() * 0.68

	-- holding Alt+E on a head: the ring under the crosshair fills
	local aim = ply:GetNWFloat("ChokeAim", 0)
	if aim > 0 and ply:Alive() then
		Ring(ScrW() / 2, ScrH() / 2, 20 * s, 2.6 * s, math.Clamp((CurTime() - aim) / 0.45, 0, 1), WARM, 0.9)
	end

	local victim = ply:GetNWBool("BeingChoked", false) and ply:Alive() and not (ply.organism and ply.organism.otrub)
	local holder = not victim and ply:Alive() and Choking(ply)
	if victim then mode = "victim" elseif holder then mode = "holder" end
	alpha = math.Approach(alpha, (victim or holder) and 1 or 0, ft * 5)

	local free = ply:GetNWFloat("ChokeEscapedAt", 0)
	if free ~= lastFree then
		if lastFree and free > CurTime() - 1 then freeAt = RealTime() end
		lastFree = free
	end
	local t = (RealTime() - freeAt) / 0.5
	if t < 1 then
		-- the ring bursts
		local k = 1 - t
		for i = 0, BALLS - 1 do
			local a = math.rad(-90 + i / BALLS * 360)
			local d = (44 + 90 * (1 - k * k)) * s
			Ball(x + math.cos(a) * d, y + math.sin(a) * d, math.max(5 * s * k, 1), Color(240, 236, 226, 230 * k))
		end
	end
	if alpha <= 0 then shown = 0 return end

	shown = Lerp(1 - math.exp(-ft * 14), shown, ply:GetNWFloat("ChokeMeter", 0))
	if mode == "victim" then
		local down = input.IsKeyDown(input.GetKeyCode(input.LookupBinding("+use") or "e") or KEY_E)
		if down and not pressed then press = 1 end
		pressed = down
		press = math.Approach(press, 0, ft * 6)
		local shake = press * 3 * s
		local px, py = x + math.Rand(-shake, shake), y + math.Rand(-shake, shake)
		Ring(px, py, 44 * s, 4.4 * s, shown, RED, alpha, 5 * s * press)
		Ball(px, py, (25 - 3 * press) * s, Color(12, 12, 13, 190 * alpha))
		Line((input.LookupBinding("+use") or "e"):upper(), "FracChokeKey", px, py + press * 2 * s, press > 0.3 and RED or WARM, alpha)
		Line("Break free", "FracChokeLine", x, y + 74 * s, WARM, alpha * 0.85)
		if blade then Line("Left click to use the blade", "FracChokeLine", x, y + 98 * s, RED, alpha * (0.7 + 0.3 * math.sin(RealTime() * 6))) end
	else
		Ring(x, y, 30 * s, 3.2 * s, shown, RED, alpha)
		Line("Hold left click to squeeze", "FracChokeLine", x, y + 58 * s, WARM, alpha * 0.8)
		Line("Alt + " .. (input.LookupBinding("+use") or "e"):upper() .. " to let go", "FracChokeLine", x, y + 80 * s, WARM, alpha * 0.6)
	end
end)

local SHARP = { "knife", "shard", "glass", "scalpel", "switchblade", "razor" }
timer.Create("hg_chokehold_blade", 0.3, 0, function()
	local ply = LocalPlayer()
	blade = nil
	if not IsValid(ply) or not ply:GetNWBool("BeingChoked", false) then return end
	local wep = ply:GetActiveWeapon()
	if not IsValid(wep) then return end
	for _, name in ipairs(SHARP) do
		if wep:GetClass():lower():find(name, 1, true) then blade = true end
	end
end)

---------------------------------------------------------------------------
-- the music only the one being held hears
---------------------------------------------------------------------------
local music, vol
hook.Add("Think", "hg_chokehold_music", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local on = ply:GetNWBool("BeingChoked", false) and ply:Alive()
	-- caught in the middle of a sentence
	if on and not music and ply:IsSpeaking() then permissions.EnableVoiceChat(false) end
	if on and not music then
		music, vol = CreateSound(ply, "neckslash/victimmusic/selfstrangulation.mp3"), 0
		if music then music:PlayEx(0, 100) end
	end
	if not music then return end
	local to = math.Approach(vol, on and 1 or 0, FrameTime() / (on and 1.5 or 2))
	if to ~= vol then
		vol = to
		music:ChangeVolume(math.max(vol * 0.85, 0.001), 0)
	end
	if vol <= 0 and not on then music:Stop() music = nil end
end)

-- no air, no voice: the key does nothing, the server says why (sv_chokehold.lua) and lets
-- the others hear the gagging
local asked = 0
hook.Add("PlayerBindPress", "hg_chokehold", function(ply, bind, down)
	if not down or not bind:lower():find("voicerecord", 1, true) then return end
	if not IsValid(ply) or not ply:GetNWBool("BeingChoked", false) then return end
	if asked < CurTime() then
		asked = CurTime() + 2
		net.Start("hg_choke_voice")
		net.SendToServer()
	end
	return true
end)