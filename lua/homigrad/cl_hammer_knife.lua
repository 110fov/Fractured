-- The same small contextual prompt as the forced inhaler interaction.
local look = {}

local function KeyName(command, fallback)
	local key = input.LookupBinding(command)
	if not key or key == "" then return fallback end
	key = string.upper(key)
	return ({ MOUSE1 = "LMB", MOUSE2 = "RMB", LALT = "ALT", RALT = "ALT" })[key] or key
end

hook.Add("HUDPaint", "hg_hammer_knife", function()
	local ply, K, C = LocalPlayer(), hg.Kit, hg.HammerKnife
	if not K or not C or not C.Can or not C.Of or not IsValid(ply) then return end
	local now = CurTime()
	local text, part
	if ply:Alive() then
		local body, started = C.Of(ply)
		if IsValid(body) and started then
			local hits, need = ply:GetNWInt("hgHKHits", 0), math.max(ply:GetNWInt("hgHKNeed", 3), 1)
			part = math.Clamp(hits / need, 0, 1)
			local striking = now < ply:GetNWFloat("hgHKStrike", 0) + C.LEN
			text = hits >= need and "Knife driven in" or string.format("%s (%d/%d)", striking and "Hammering" or "Strike again", hits, need)
		else
			if (look.next or 0) < now then
				look.next, look.body = now + 0.1, C.Can(ply)
			end
			if IsValid(look.body) then text = "Brace knife and hammer (3–5 strikes)" end
		end
	end
	if text and not hg.Tip("people") then text = nil end
	if text then
		look.text = text
		look.key = KeyName("+walk", "ALT") .. " + " .. KeyName("+attack", "LMB")
	end
	look.a = math.Approach(look.a or 0, text and 1 or 0, FrameTime() * 6)
	look.part = part
	if look.a <= 0 or not look.text then return end
	local U, a = K.U, look.a * 255
	local tw, kw = K.TextW(look.text, "FracK_Text"), K.TextW(look.key, "FracK_Text")
	local all = tw + kw + U(12)
	local x, y = ScrW() / 2 - all / 2, ScrH() * 0.7 + U(10) * (1 - look.a)
	K.Text(look.key, "FracK_Text", x, y, Color(204, 66, 50, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	K.Text(look.text, "FracK_Text", x + kw + U(12), y, Color(234, 226, 212, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, true)
	if look.part then
		surface.SetDrawColor(20, 16, 14, a * 0.6)
		surface.DrawRect(x, y + U(30), all, U(3))
		surface.SetDrawColor(204, 66, 50, a)
		surface.DrawRect(x, y + U(30), all * look.part, U(3))
	end
end)
