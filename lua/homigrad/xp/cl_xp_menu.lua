-- Player stats: who you are, how far you have come, and the record so far.
--   hg.DrawPlayerStats(parent)  -- fills `parent` (the main menu uses this)
--   hg_xp / !xp / !stats        -- opens it on its own over the game

local K = hg.Kit
local U = K.U
local PALE, SOFT, FAINT = Color(232, 229, 221), Color(160, 156, 149), Color(118, 115, 109)
local INK, INKSOFT = Color(26, 23, 21), Color(92, 84, 76)

K.Fonts("FracStats", function(mk)
	mk("FracSt_Level", 190, 400, K.HEAD)
	mk("FracSt_Value", 30, 400, K.HEAD)
	mk("FracSt_Italic", 21, 400, nil, true)
end)

local function Stat(ply, fn, nw)
	if ply[fn] then return ply[fn](ply) or 0 end
	return ply:GetNWInt(nw or fn, 0)
end

-- the server only sends the weapon's name; find the weapon it belongs to
local classOf = {}
local function ModelByName(name)
	if name == "" then return end
	if classOf[name] == nil then
		classOf[name] = false
		for _, swep in ipairs(weapons.GetList()) do
			local pn = swep.PrintName
			if isstring(pn) and (pn == name or language.GetPhrase(pn) == name) then classOf[name] = swep.ClassName break end
		end
	end
	local class = classOf[name]
	if not class then return end
	return K.WeaponModel(class)
end

local function Collect()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local level = Stat(ply, "GetXPLevel")
	local kills, deaths = Stat(ply, "GetXPKills"), Stat(ply, "GetXPDeaths")
	local heads = ply:GetNWInt("hg_xp_headshots", 0)
	local karma = tonumber(ply:GetNetVar("Karma")) or tonumber(ply.Karma) or 100
	local last = ply:GetNWBool("hg_karma_round_set", false) and math.Round(ply:GetNWFloat("hg_karma_round", 0), 1) or nil
	local top = ply:GetNWString("hg_xp_topweapon", "")
	return {
		name = ply:Nick(),
		rank = (XP and XP.GetRank) and XP.GetRank(level) or "",
		level = level,
		into = ply:GetNWInt("hg_xp_into", 0),
		need = ply:GetNWInt("hg_xp_need", 0),
		kills = kills, deaths = deaths,
		top = top, model = ModelByName(top),
		-- { label, number, how to write it, small note after the label }
		rows = {
			{ "Kills", kills },
			{ "Deaths", deaths },
			{ "Kills per death", kills / math.max(deaths, 1), "%.2f" },
			{ "Headshots", heads, nil, kills > 0 and heads > 0 and math.min(100, math.Round(heads / kills * 100)) .. " in 100 kills" or nil },
			{ "Streak right now", Stat(ply, "GetXPStreak") },
			{ "Best streak", Stat(ply, "GetXPBestStreak") },
			{ "Karma", math.Round(karma), nil, last and ((last > 0 and "+" or "") .. last .. " last round") or nil },
			{ "Discoveries", ply:GetNWInt("hg_xp_discoveries", 0) },
			{ "Experience in all", Stat(ply, "GetXP") },
			{ "Money", ply.GetFracture and ply:GetFracture() or ply:GetNWInt("hg_xp_fracture", 0), "$" },
		},
	}
end

local function Written(v, how, k)
	v = v * k
	if how == "%.2f" then return string.format("%.2f", v) end
	return (how == "$" and "$" or "") .. string.Comma(math.Round(v))
end

local PANEL = {}
function PANEL:Init()
	self.at = RealTime()
	self:SetMouseInputEnabled(false)
end

function PANEL:Paint(w, h)
	-- numbers are read twice a second, not every frame
	if not self.d or RealTime() > (self.nextRead or 0) then
		self.d, self.nextRead = Collect(), RealTime() + 0.5
	end
	local d = self.d
	if not d then return end
	local t = RealTime() - self.at
	local cw = math.min(w - U(86) - U(70), U(1130))
	local x0 = self.centred and (w - cw) / 2 or U(86)
	local a = K.Out(t / 0.3)

	-- who
	K.Text(K.Say("stats name", K.Fit(d.name, "FracK_Title", cw), 0.05, 0.55), "FracK_Title", x0, U(62), PALE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP, 0.6)
	draw.SimpleText(K.Say("stats rank", d.rank ~= "" and d.rank or "Nobody yet", 0.25), "FracK_Text", x0 + U(2), U(146), SOFT, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- the level, big, and the road to the next one painted beside it
	local ly = U(284)
	local count = K.Out((t - 0.1) / 0.7)
	local num = tostring(math.Round(d.level * count))
	local nw = K.TextW(tostring(d.level), "FracSt_Level")
	K.Glow(x0 + nw / 2, ly, nw * 0.9 + U(60), U(150), 120, 112, 100, 46 * a)
	K.Text(num, "FracSt_Level", x0, ly, Color(238, 234, 226, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER, 0.6)
	local bx = x0 + nw + U(44)
	local bw = x0 + cw - bx
	draw.SimpleText(K.Say("stats lvl", "Level", 0.2), "FracK_Head", bx, ly - U(62), Color(226, 222, 213, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	local frac = d.need > 0 and math.Clamp(d.into / d.need, 0, 1) or 1
	local by, bh = ly - U(20), U(34)
	K.Stroke(bx - U(12), by, bw + U(12), bh, K.Out((t - 0.1) / 0.5), 236, 230, 218, 34)
	K.Stroke(bx - U(12), by, bw + U(12), bh, math.max(frac, 0.03) * K.InOut((t - 0.35) / 0.9), 172, 32, 27, 255)
	if d.need > 0 then
		draw.SimpleText(string.Comma(math.Round(d.into * count)) .. " of " .. string.Comma(d.need) .. " xp", "FracK_Text", bx, ly + U(28), Color(206, 202, 194, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		draw.SimpleText(string.Comma(d.need - d.into) .. " to go until level " .. (d.level + 1), "FracK_Text", x0 + cw, ly + U(28), Color(150, 146, 139, 255 * a), TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	else
		draw.SimpleText("There is nothing above this.", "FracK_Text", bx, ly + U(28), Color(206, 202, 194, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end

	-- the record, on paper
	local top = U(398)
	local rowH = math.min(U(46), math.floor((h - top - U(130)) / #d.rows))
	local pw, ph = math.floor(cw * 0.53), rowH * #d.rows + U(56)
	local pk = K.Out((t - 0.12) / 0.4)
	local old = DisableClipping(true)
	K.Tilt(self, x0 + pw / 2, top + ph / 2, -0.7 - (1 - pk) * 2.4, 1 + (1 - pk) * 0.03)
	K.Paper(x0, top + (1 - pk) * U(40), pw, ph, 221, 216, 203, 255 * pk, 3, 1.5)
	local pad = U(38)
	for i, r in ipairs(d.rows) do
		local k = K.Out((t - 0.25 - i * 0.045) / 0.5)
		if k > 0 then
			local y = top + U(28) + (i - 0.5) * rowH
			local value = Written(r[2], r[3], k)
			draw.SimpleText(r[1], "FracK_Text", x0 + pad, y, Color(INK.r, INK.g, INK.b, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			if r[4] then
				draw.SimpleText(r[4], "FracSt_Italic", x0 + pad + K.TextW(r[1], "FracK_Text") + U(14), y + U(1), Color(150, 30, 26, 255 * k), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end
			draw.SimpleText(value, "FracSt_Value", x0 + pw - pad, y, Color(INK.r, INK.g, INK.b, 255 * k), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
			if i < #d.rows then
				surface.SetDrawColor(INKSOFT.r, INKSOFT.g, INKSOFT.b, 60 * k)
				surface.DrawRect(x0 + pad, y + rowH / 2, (pw - pad * 2) * k, 1)
			end
		end
	end
	K.TiltEnd()

	-- what you reach for, turning slowly under its own light
	local rx = x0 + pw + U(56)
	local rw = x0 + cw - rx
	local gh = math.floor(ph * 0.56)
	local wk = K.Out((t - 0.3) / 0.6)
	draw.SimpleText("What you reach for", "FracK_Text", rx, top + U(6), Color(150, 146, 139, 255 * wk), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	K.Glow(rx + rw / 2, top + gh * 0.56, rw * 0.56, gh * 0.6, 128, 120, 108, 78 * wk)
	if d.model then
		local sx, sy = self:LocalToScreen(rx, top + U(34))
		K.Model(d.model, sx, sy, rw, gh - U(78), { yaw = math.sin(t * 0.55) * 24, tilt = -4, light = wk })
	end
	local wname = d.top ~= "" and d.top or "Nothing yet"
	K.Painted(K.Say("stats gun", K.Fit(wname, "FracK_Sub", rw - U(40)), 0.4), "FracK_Sub", rx + rw / 2, top + gh - U(14), 1, K.InOut((t - 0.5) / 0.5), wk)

	-- kills against deaths: one stroke, shared out between them
	local all = d.kills + d.deaths
	local ky = top + gh + U(64)
	local share = all > 0 and d.kills / all or 0.5
	local sk = K.InOut((t - 0.55) / 0.8)
	draw.SimpleText("You", "FracK_Text", rx, ky, Color(214, 210, 201, 255 * wk), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
	draw.SimpleText("Them", "FracK_Text", rx + rw, ky, Color(200, 76, 68, 255 * wk), TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
	local sh = U(40)
	K.Stroke(rx - U(8), ky + U(6), rw + U(16), sh, sk, 164, 30, 26, 255)
	K.Stroke(rx - U(8), ky + U(6), (rw + U(16)) * share, sh, sk, 222, 217, 206, 255)
	local verdict = all == 0 and "Nobody has died yet."
		or share > 0.75 and "Most people who meet you do not get to talk about it."
		or share > 0.5 and "You come out ahead more often than not."
		or "They get you more often than you get them."
	for i, line in ipairs(K.Wrap(verdict, "FracSt_Italic", rw)) do
		draw.SimpleText(line, "FracSt_Italic", rx, ky + sh + U(16) + (i - 1) * U(27), Color(150, 146, 139, 255 * K.Out((t - 0.9) / 0.5)), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	end
	DisableClipping(old)
end
vgui.Register("FracStatsCard", PANEL, "DPanel")

-- fills a parent panel (used by the main menu)
function hg.DrawPlayerStats(parent)
	local card = vgui.Create("FracStatsCard", parent)
	card:SetSize(parent:GetSize())
	card:SetPos(0, 0)
	return card
end

-- Standalone (!xp) ----------------------------------------------------------------

local overlay

local function OpenMenu()
	if IsValid(overlay) then overlay:Remove() overlay = nil return end

	local host = vgui.Create("EditablePanel")
	overlay = host
	host:SetSize(ScrW(), ScrH())
	host:MakePopup() -- fades in by itself (cl_frac_menu_transitions)
	function host:Paint(w, h) K.Ground(w, h, 0.5, 0.2) end
	local function Leave()
		if host.Closing then return end
		host.Closing = true
		K.GoBack(host, false)
	end
	function host:OnKeyCodePressed(key)
		if key == KEY_TAB then Leave() end
	end
	host.Leave = Leave
	local card = hg.DrawPlayerStats(host)
	card.centred = true

	local close = K.Button(host, { text = "Return", font = "FracK_Sub", click = Leave })
	close:SetPos(U(72), ScrH() - U(92))
end

-- Esc goes back instead of opening the pause menu on top
hook.Add("OnShowZCityPause", "FracStats", function()
	if IsValid(overlay) and not overlay.Closing then
		overlay.Leave()
		return false
	end
end)
concommand.Add("hg_xp", function()
    OpenMenu()
end)

hook.Add("OnPlayerChat", "hg_xp_chat_open", function(ply, text)
    if ply ~= LocalPlayer() then return end

    local cmd = string.Trim(string.lower(text or ""))

    if cmd == "!xp" or cmd == "!stats" or cmd == "!level" or cmd == "!rank" then
        RunConsoleCommand("hg_xp")
        return true
    end
end)
