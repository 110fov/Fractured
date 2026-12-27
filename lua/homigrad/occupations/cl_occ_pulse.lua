-- Doctor (tier 2+): the pulse readout while you hold someone's head after checking
-- it, and at tier 3 their heartbeat in your ears. Server: sv_occ_pulse.lua
local cur -- { ent, bpm, full, bleed, wounds, pain, at, seen }
local show, nextBeat, lastBeat = 0, 0, -10

net.Receive("frac_occ_pulse", function()
	if not net.ReadBool() then
		if cur then cur.over = true end
		return
	end
	local ent = net.ReadEntity()
	local new = { ent = ent, bpm = net.ReadUInt(10), full = net.ReadBool() }
	if new.full then
		new.bleed, new.wounds, new.pain = net.ReadUInt(8), net.ReadUInt(8), net.ReadUInt(10)
	end
	local same = cur and not cur.over and cur.ent == ent
	new.at = same and cur.at or RealTime()
	new.shown = same and cur.shown or new.bpm
	new.seen = RealTime()
	if not same then nextBeat = 0 end
	cur = new
end)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end
local function U(n) return math.floor(n * ScrH() / 1080) end

-- one heartbeat on the trace, p = 0..1
local function Beat(p)
	if p < 0.06 then return math.sin(p / 0.06 * math.pi) * 0.12 end
	if p < 0.10 then return 0 end
	if p < 0.13 then return -(p - 0.10) / 0.03 * 0.18 end
	if p < 0.17 then return -0.18 + (p - 0.13) / 0.04 * 1.18 end
	if p < 0.21 then return 1 - (p - 0.17) / 0.04 * 1.35 end
	if p < 0.25 then return -0.35 + (p - 0.21) / 0.04 * 0.35 end
	if p > 0.34 and p < 0.50 then return math.sin((p - 0.34) / 0.16 * math.pi) * 0.22 end
	return 0
end

hook.Add("Think", "frac_occ_pulse", function()
	if not cur or cur.over then return end
	-- nothing from the server for a while: treat it as let go
	if RealTime() - cur.seen > 2 then cur.over = true return end
	if cur.bpm < 1 or RealTime() < nextBeat then return end
	nextBeat = RealTime() + 60 / math.Clamp(cur.bpm, 20, 300)
	lastBeat = RealTime()
	local lply = LocalPlayer()
	if cur.full and IsValid(lply) and lply:Alive() then
		EmitSound("heartbeat/heartbeat_single.wav", lply:EyePos(), lply:EntIndex(), CHAN_AUTO, 0.85, 60, nil, 60)
	end
end)

hook.Add("HUDPaint", "hg_occ_doctor_readout", function()
	if not cur then return end
	local lply = LocalPlayer()
	if not IsValid(lply) or not lply:Alive() then cur, show = nil, 0 return end
	show = math.Approach(show, cur.over and 0 or 1, FrameTime() * (cur.over and 5 or 6))
	if show <= 0 and cur.over then cur = nil return end
	local ui = hg.InspectUI
	if not ui then return end

	local k = 1 - (1 - show) ^ 3
	local a = 255 * k
	local w, h = U(330), cur.full and U(136) or U(88)
	local x, y = math.floor((ScrW() - w) / 2), math.floor(ScrH() * 0.64 + U(14) * (1 - k))
	ui.Box(x, y, w, h, 245 * k)

	cur.shown = Lerp(1 - math.exp(-FrameTime() * 5), cur.shown, cur.bpm)
	local bpm = math.Round(cur.shown)
	local kick = math.Clamp(1 - (RealTime() - lastBeat) / 0.35, 0, 1)
	local bad = cur.bpm < 1 or cur.bpm < 45 or cur.bpm > 140
	local r, gb = 235, bad and 90 or 235

	draw.SimpleText(ui.Upper(T("Pulse")), "FracLook_Tag", x + U(16), y + U(10), Color(150, 150, 150, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	draw.SimpleText(cur.bpm < 1 and T("None") or bpm, "FracLook_Head", x + U(16), y + U(28), Color(r, gb, gb, a * (0.75 + 0.25 * kick)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- the trace runs right to left, one spike per beat
	local gx, gw = x + U(122), w - U(138)
	local my, amp = y + U(52), U(24)
	local bps = cur.bpm / 60
	local px, py
	for i = 0, 60 do
		local f = i / 60
		local ago = (1 - f) * 2.2 -- seconds shown
		local v = 0
		if bps > 0 then
			local ph = (RealTime() - lastBeat - ago) * bps
			v = Beat(ph % 1)
		end
		local cx, cy = gx + gw * f, my - v * amp
		if px then
			surface.SetDrawColor(r, gb, gb, a * (0.15 + 0.85 * f))
			surface.DrawLine(px, py, cx, cy)
			surface.DrawLine(px, py + 1, cx, cy + 1)
		end
		px, py = cx, cy
	end

	if cur.full then
		surface.SetDrawColor(255, 255, 255, 26 * k)
		surface.DrawRect(x + U(16), y + U(86), w - U(32), 1)
		local cols = { { "Bleeding", cur.bleed, cur.bleed > 0 }, { "Wounds", cur.wounds, cur.wounds > 0 }, { "Pain", cur.pain, cur.pain > 60 } }
		local cw = (w - U(32)) / 3
		for i, c in ipairs(cols) do
			local cx = x + U(16) + cw * (i - 1)
			local q = c[3] and 110 or 225
			draw.SimpleText(ui.Upper(T(c[1])), "FracLook_Tag", cx, y + U(92), Color(150, 150, 150, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(c[2], "FracLook_Body", cx, y + U(108), Color(225, q, q, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	end
end)