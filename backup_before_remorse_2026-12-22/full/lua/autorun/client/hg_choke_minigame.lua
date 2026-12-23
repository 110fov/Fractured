-- Choke minigame (client side).
--
-- Both the attacker and the victim see one variant icon in the top left and
-- must perform the matching mouse gesture while holding LMB:
--   circle : rotate the mouse
--   saw    : up/down strokes
--   shake  : left/right strokes
-- Holding LMB blocks camera movement; releasing it lets you look again and
-- stops counting progress. One completed gesture is one "cycle" for the server.

if not CLIENT then return end

local S
local osc = { dir = 0, dist = 0, strokes = 0 }
local circ = 0
local lastAngle
local heldLast

local VARIANTS = {
	[1] = {
		kind = "circle",
		base = "pc_mouse_button_b",
		frames = {
			"pc_mouse_circle_1", "pc_mouse_circle_2", "pc_mouse_circle_3",
			"pc_mouse_circle_4", "pc_mouse_circle_5",
		},
	},
	[2] = {
		kind = "saw",
		base = "pc_mouse_grab_b",
		frames = { "pc_mouse_saw_1", "pc_mouse_saw_2" },
	},
	[3] = {
		kind = "shake",
		base = "pc_mouse_grab_b",
		frames = { "pc_mouse_shake1", "pc_mouse_shake2" },
	},
}

local mats = {}

local function Mat(name)
	if not mats[name] then
		mats[name] = Material("hg_choke/" .. name .. ".png", "smooth")
	end
	return mats[name]
end

for _, spec in pairs(VARIANTS) do
	Mat(spec.base)
	for _, frame in ipairs(spec.frames) do Mat(frame) end
end

-- Exact pressed-button target rectangles per frame, measured from the pixel
-- components of each image (512-space x, y, w, h).
local FRAME_BUTTONS = {
	[1] = {
		{ 36, 149, 63, 70 },
		{ 143, 15, 62, 70 },
		{ 292, 15, 63, 70 },
		{ 343, 234, 62, 70 },
		{ 163, 272, 62, 70 },
	},
	[2] = {
		{ 48, 55, 173, 94 },
		{ 48, 155, 173, 94 },
	},
	[3] = {
		{ 137, 111, 173, 94 },
		{ 202, 111, 173, 94 },
	},
}

-- Pressed-button glyphs, cropped to their blue area (512-space UVs).
local GLYPH = {
	[1] = { name = "pc_mouse_button_b", u0 = 177 / 512, v0 = 111 / 512, u1 = 259 / 512, v1 = 204 / 512 },
	[2] = { name = "pc_mouse_grab_b", u0 = 45 / 512, v0 = 111 / 512, u1 = 218 / 512, v1 = 203 / 512 },
	[3] = { name = "pc_mouse_grab_b", u0 = 45 / 512, v0 = 111 / 512, u1 = 218 / 512, v1 = 203 / 512 },
}

local function ResetGesture()
	osc.dir = 0
	osc.dist = 0
	osc.strokes = 0
	circ = 0
	lastAngle = nil
end

net.Receive("hg_choke_begin", function()
	local id = net.ReadUInt(16)
	local variant = net.ReadUInt(2)
	local role = net.ReadUInt(2)
	local needsHold = net.ReadBool()

	S = {
		id = id,
		variant = variant,
		role = role,
		needsHold = needsHold,
		startAt = CurTime(),
		stab = false,
	}
	heldLast = nil
	ResetGesture()
end)

net.Receive("hg_choke_update", function()
	local id = net.ReadUInt(16)
	if not S or S.id ~= id then return end

	S.stab = net.ReadBool()
	net.ReadUInt(8)
	net.ReadUInt(8)
end)

net.Receive("hg_choke_end", function()
	net.ReadUInt(16)
	net.ReadString()
	S = nil
	heldLast = nil
	ResetGesture()
end)

local function SendHold(held)
	if not S or held == heldLast then return end
	heldLast = held

	net.Start("hg_choke_hold")
		net.WriteUInt(S.id, 16)
		net.WriteBool(held)
	net.SendToServer()
end

local function CompleteCycle()
	net.Start("hg_choke_cycle")
		net.WriteUInt(S.id, 16)
	net.SendToServer()
end

local function TrackCircle(x, y)
	local angle = math.atan2(y, x)

	if lastAngle then
		local delta = angle - lastAngle
		while delta > math.pi do delta = delta - math.pi * 2 end
		while delta < -math.pi do delta = delta + math.pi * 2 end

		-- Signed accumulation: clockwise and counter-clockwise both count.
		-- Reversing subtracts progress instead of wiping it, so either
		-- direction completes a full circle.
		circ = circ + delta

		if math.abs(circ) >= math.pi * 2 then
			circ = 0
			lastAngle = angle
			return true
		end
	end

	lastAngle = angle
	return false
end

-- One completion = two strokes of at least `need` pixels, alternating.
local function TrackOsc(axis, need)
	local dir = axis > 0 and 1 or (axis < 0 and -1 or 0)
	if dir == 0 then return false end

	if osc.dir == 0 then
		osc.dir = dir
		osc.dist = math.abs(axis)
		return false
	end

	if dir ~= osc.dir then
		if osc.dist >= need then
			osc.strokes = osc.strokes + 1
		end
		osc.dist = 0
		osc.dir = dir

		if osc.strokes >= 2 then
			osc.strokes = 0
			return true
		end
	else
		osc.dist = osc.dist + math.abs(axis)
	end

	return false
end

hook.Add("InputMouseApply", "hg_choke_input", function(cmd, x, y)
	if not S then return end

	local spec = VARIANTS[S.variant]
	local completed = false

	local function track()
		if spec.kind == "circle" then
			completed = TrackCircle(x, y)
		elseif spec.kind == "saw" then
			completed = TrackOsc(y, 120)
		else
			completed = TrackOsc(x, 120)
		end
	end

	-- Fiberwire: no mouse button is required, so the gesture always counts.
	-- Camera is still held while choking so the mouse drives the gesture.
	if not S.needsHold then
		track()
		if completed then CompleteCycle() end
		return true
	end

	local held = input.IsMouseDown(MOUSE_LEFT)
	SendHold(held)

	if not held then
		ResetGesture()
		return false
	end

	track()
	if completed then CompleteCycle() end

	-- Block the camera while the gesture is being performed.
	return true
end)

-- Fractured look: dark glass plate, hairline, light accent, serif prompts.
-- Fonts are made on first draw so hg.settingsUI.FontFace is loaded by then.
local CF = { made = false }
function CF.Fonts()
	if CF.made then return end
	CF.made = true
	local face = (hg and hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local s = ScrH() / 1080
	surface.CreateFont("FracChoke_Prompt", { font = face, size = math.max(12, math.Round(17 * s)), weight = 500, antialias = true, extended = true })
	surface.CreateFont("FracChoke_Stab", { font = face, size = math.max(16, math.Round(26 * s)), weight = 600, antialias = true, extended = true })
end
hook.Add("OnScreenSizeChanged", "hg_choke_fonts", function() CF.made = false end)

function CF.Plate(x, y, w, h)
	surface.SetDrawColor(8, 8, 9, 210)
	surface.DrawRect(x, y, w, h)
	surface.SetDrawColor(255, 255, 255, 28)
	surface.DrawOutlinedRect(x, y, w, h, 1)
	surface.SetDrawColor(235, 235, 235, 190)
	surface.DrawRect(x, y + 4, 2, h - 8)
	local t = 8
	surface.SetDrawColor(235, 235, 235, 120)
	surface.DrawRect(x + w - t, y, t, 1) surface.DrawRect(x + w - 1, y, 1, t)
	surface.DrawRect(x, y + h - 1, t, 1) surface.DrawRect(x, y + h - t, 1, t)
end

hook.Add("HUDPaint", "hg_choke_hud", function()
	if not S then return end
	CF.Fonts()

	local spec = VARIANTS[S.variant]
	if not spec then return end

	local now = CurTime()
	-- 12 fps so the frames read as motion instead of slow stills.
	local frame = (math.floor((now - S.startAt) * 12) % #spec.frames) + 1
	local shakeX = math.sin(now * 43) * 2.2
	local shakeY = math.sin(now * 31) * 1.6

	local size = 128
	local x, y = 26 + shakeX, 26 + shakeY

	-- plate stays still; only the mouse icon shakes
	CF.Plate(18, 18, size + 16, size + 40)

	local frameMat = Mat(spec.frames[frame])
	if frameMat and not frameMat:IsError() then
		surface.SetMaterial(frameMat)
		surface.SetDrawColor(255, 255, 255, 240)
		surface.DrawTexturedRect(x, y, size, size)
	end

	-- Blue pressed-button glyph over the mouse's buttons, using the exact
	-- per-frame button rectangle measured from the image.
	local rect = FRAME_BUTTONS[S.variant] and FRAME_BUTTONS[S.variant][frame]
	local glyph = GLYPH[S.variant]

	if rect and glyph and S.needsHold then
		local glyphMat = Mat(glyph.name)
		if glyphMat and not glyphMat:IsError() then
			local gx = x + rect[1] / 512 * size
			local gy = y + rect[2] / 512 * size
			local gw = rect[3] / 512 * size
			local gh = rect[4] / 512 * size

			surface.SetMaterial(glyphMat)
			surface.SetDrawColor(255, 255, 255, 245)
			surface.DrawTexturedRectUV(gx, gy, gw, gh, glyph.u0, glyph.v0, glyph.u1, glyph.v1)
		end
	end

	draw.SimpleText(S.needsHold and "HOLD LMB" or "MOVE MOUSE", "FracChoke_Prompt",
		18 + (size + 16) / 2, 18 + size + 22, Color(225, 225, 225, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("HUDPaint", "hg_choke_stab", function()
	if not S or S.role ~= 2 or not S.stab then return end
	CF.Fonts()

	local txt = "ALT+R  TO STAB"
	surface.SetFont("FracChoke_Stab")
	local tw, th = surface.GetTextSize(txt)
	local w, h = tw + 44, th + 18
	local x, y = math.floor(ScrW() / 2 - w / 2), math.floor(ScrH() * 0.72 - h / 2)
	CF.Plate(x, y, w, h)
	-- slow pulse so it still catches the eye without the red
	local pulse = 0.5 + 0.5 * math.sin(CurTime() * 5)
	surface.SetDrawColor(235, 235, 235, 40 + 60 * pulse)
	surface.DrawRect(x + 10, y + h - 4, w - 20, 1)
	draw.SimpleText(txt, "FracChoke_Stab", x + w / 2 + 2, y + h / 2, Color(240, 240, 240, 200 + 55 * pulse), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

hook.Add("Think", "hg_choke_stabkey", function()
	if not S or S.role ~= 2 or not S.stab then return end
	if not input.IsKeyDown(KEY_LALT) or not input.IsKeyDown(KEY_R) then return end

	if S.stabSent and CurTime() < S.stabSent + 1 then return end
	S.stabSent = CurTime()

	net.Start("hg_choke_stab")
		net.WriteUInt(S.id, 16)
	net.SendToServer()
end)
