-- Evaluate, client side (server: sv_evaluate.lua).
-- Radial option for traitors. When the server answers, the character looks
-- down at their hands (eye pitch is steered in CreateMove, so it reads the same
-- in first and third person and needs no extra networking) and a small card
-- rises out of them: kills this round and the closest living bystander / hero,
-- with an arrow that keeps pointing where they were standing when you looked.
--
-- Console: hg_evaluate       (same as the radial option)
--          hg_evaluate_test  (admin / singleplayer, skips role/time/cooldown)

local UNLOCK_AFTER, COOLDOWN = 300, 30
local LOOK_IN, HOLD, LOOK_OUT = 0.45, 4.2, 0.6
local LOOK_PITCH = 58
local UNIT_TO_M = 0.01905

local ev = { active = false } -- current readout
local nextAllowed = 0          -- client-side copy of the cooldown, for the radial label

local function U(n) return math.floor(n * ScrH() / 1080) end

local fontsMade
local function Fonts()
	if fontsMade == ScrH() then return end
	fontsMade = ScrH()
	local face = hg and hg.settingsUI and hg.settingsUI.FontFace or "Georgia"
	surface.CreateFont("HG_Eval_Title", { font = face, size = U(15), weight = 600, extended = true })
	surface.CreateFont("HG_Eval_Body", { font = face, size = U(21), weight = 500, extended = true })
	surface.CreateFont("HG_Eval_Big", { font = face, size = U(40), weight = 700, extended = true })
end

local function Ask()
	net.Start("hg_evaluate")
	net.SendToServer()
end
concommand.Add("hg_evaluate", Ask)

local function Say(msg)
	local lply = LocalPlayer()
	if IsValid(lply) and lply.Notify then lply:Notify(msg, 3) else chat.AddText(color_white, msg) end
end

net.Receive("hg_evaluate_result", function()
	local ok = net.ReadBool()
	local reason = net.ReadString()
	local kills = net.ReadUInt(8)
	local target = net.ReadBool() and net.ReadVector() or nil
	local label = net.ReadString()
	local nextAt = net.ReadFloat()
	if nextAt > 0 then nextAllowed = nextAt end
	if not ok then
		if reason ~= "" then Say(reason) end
		return
	end
	local lply = LocalPlayer()
	ev.active = true
	ev.start = CurTime()
	ev.kills = kills
	ev.target = target
	ev.label = label ~= "" and label or nil
	ev.dist = target and IsValid(lply) and math.Round(lply:GetPos():Distance(target) * UNIT_TO_M) or nil
	ev.basePitch = nil -- captured on the first CreateMove
	ev.lookLocked = IsValid(lply) and lply:GetNWBool("FakeRagdoll", false) -- ragdolled: just the card
	ev.sc = hg and hg.FracScramble and hg.FracScramble("EVALUATE") or nil
	if ev.sc and hg.FracScrambleStart then hg.FracScrambleStart(ev.sc, 0.1, 0.5) end
	surface.PlaySound("physics/cardboard/cardboard_box_impact_soft2.wav")
end)

-- 0..1 how far the head is down
local function LookAmount(t)
	if t < LOOK_IN then return math.ease and math.ease.OutCubic(t / LOOK_IN) or t / LOOK_IN end
	if t < LOOK_IN + HOLD then return 1 end
	local o = (t - LOOK_IN - HOLD) / LOOK_OUT
	if o >= 1 then return 0 end
	return 1 - (math.ease and math.ease.InOutSine(o) or o)
end

hook.Add("CreateMove", "hg_evaluate_look", function(cmd)
	if not ev.active then return end
	local t = CurTime() - ev.start
	if t > LOOK_IN + HOLD + LOOK_OUT then
		ev.active = false
		return
	end
	if ev.lookLocked then return end
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() or lply:GetNWBool("FakeRagdoll", false) then
		ev.lookLocked = true
		return
	end
	local ang = cmd:GetViewAngles()
	if not ev.basePitch then ev.basePitch = ang.p end
	-- yaw stays free; pitch is pulled down and handed back afterwards
	local a = LookAmount(t)
	ang.p = Lerp(a, ev.basePitch, math.max(ev.basePitch, LOOK_PITCH))
	cmd:SetViewAngles(ang)
end)

local arrowPoly = {}
local function Arrow(cx, cy, size, rad)
	local s, c = math.sin(rad), math.cos(rad)
	local pts = { { 0, -size }, { size * 0.62, size * 0.7 }, { 0, size * 0.32 }, { -size * 0.62, size * 0.7 } }
	for i, p in ipairs(pts) do
		local v = arrowPoly[i] or {}
		v.x = cx + p[1] * c - p[2] * s
		v.y = cy + p[1] * s + p[2] * c
		arrowPoly[i] = v
	end
	draw.NoTexture()
	surface.DrawPoly(arrowPoly)
end

local gradDown = Material("gui/gradient_down")

hook.Add("HUDPaint", "hg_evaluate_card", function()
	if not ev.active then return end
	local lply = LocalPlayer()
	if not IsValid(lply) then return end
	Fonts()
	local t = CurTime() - ev.start
	local a = LookAmount(t)
	if a <= 0.01 then return end

	local sw, sh = ScrW(), ScrH()
	local w, h = U(380), U(212)
	local x = sw / 2 - w / 2
	-- rises out of the bottom of the screen, where the hands are
	local y = Lerp(a, sh + U(10), sh - h - U(120))
	local alpha = math.Clamp(a * 1.4, 0, 1)

	surface.SetDrawColor(6, 6, 6, 225 * alpha)
	surface.DrawRect(x, y, w, h)
	surface.SetMaterial(gradDown)
	surface.SetDrawColor(255, 255, 255, 8 * alpha)
	surface.DrawTexturedRect(x, y, w, h * 0.5)
	draw.NoTexture()
	surface.SetDrawColor(255, 255, 255, 34 * alpha)
	surface.DrawOutlinedRect(x, y, w, h, 1)
	local k = U(14)
	surface.SetDrawColor(235, 235, 235, 190 * alpha)
	surface.DrawRect(x, y, k, 2) surface.DrawRect(x, y, 2, k)
	surface.DrawRect(x + w - k, y + h - 2, k, 2) surface.DrawRect(x + w - 2, y + h - k, 2, k)

	local pad = U(18)
	local title = ev.sc and hg.FracScrambleText and hg.FracScrambleText(ev.sc) or "EVALUATE"
	draw.SimpleText(title, "HG_Eval_Title", x + pad, y + U(14), Color(130, 130, 130, 255 * alpha))
	surface.SetDrawColor(255, 255, 255, 22 * alpha)
	surface.DrawRect(x + pad, y + U(38), w - pad * 2, 1)

	-- kills
	draw.SimpleText(tostring(ev.kills or 0), "HG_Eval_Big", x + pad, y + U(48), Color(235, 235, 235, 255 * alpha))
	draw.SimpleText((ev.kills == 1) and "kill this round" or "kills this round", "HG_Eval_Body", x + pad + U(46), y + U(64), Color(170, 170, 170, 255 * alpha))

	-- closest
	local ry = y + U(112)
	if ev.target then
		local eye = lply:EyeAngles().y
		local dir = (ev.target - lply:GetPos()):Angle().y
		local diff = math.rad(-math.AngleDifference(dir, eye))
		surface.SetDrawColor(235, 235, 235, 230 * alpha)
		Arrow(x + pad + U(18), ry + U(26), U(15), diff)
		draw.SimpleText("closest " .. string.lower(ev.label or "person"), "HG_Eval_Body", x + pad + U(50), ry + U(6), Color(215, 215, 215, 255 * alpha))
		draw.SimpleText((ev.dist or 0) .. " m, where they stood when you looked", "HG_Eval_Title", x + pad + U(50), ry + U(34), Color(120, 120, 120, 255 * alpha))
	else
		draw.SimpleText("no one else left standing", "HG_Eval_Body", x + pad, ry + U(14), Color(170, 170, 170, 255 * alpha))
	end

	-- cooldown
	local left = math.max(0, nextAllowed - CurTime())
	local frac = 1 - left / COOLDOWN
	local by = y + h - U(14)
	surface.SetDrawColor(255, 255, 255, 16 * alpha)
	surface.DrawRect(x + pad, by, w - pad * 2, U(3))
	surface.SetDrawColor(235, 235, 235, 170 * alpha)
	surface.DrawRect(x + pad, by, (w - pad * 2) * math.Clamp(frac, 0, 1), U(3))
end)

-- radial option, traitors only
hook.Add("radialOptions", "hg_evaluate", function()
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply.isTraitor or not lply:Alive() then return end
	if lply.organism and lply.organism.otrub then return end
	if not hg or not hg.radialOptions then return end
	local now = CurTime()
	local since = now - (zb and zb.ROUND_START or now)
	local label = "Evaluate"
	if since < UNLOCK_AFTER then
		local r = math.ceil(UNLOCK_AFTER - since)
		label = string.format("Evaluate (in %d:%02d)", math.floor(r / 60), r % 60)
	elseif nextAllowed > now then
		label = "Evaluate (" .. math.ceil(nextAllowed - now) .. "s)"
	end
	hg.radialOptions[#hg.radialOptions + 1] = { Ask, label }
end)

-- a new round clears the client cooldown copy and any open card
hook.Add("InitPostEntity", "hg_evaluate_reset", function() nextAllowed = 0 end)
net.Receive("hg_evaluate_reset", function() nextAllowed = 0 ev.active = false end)
