-- A traitor who killed the other traitor: what is said about it (sv_karma_rules.lua), then and
-- at the round end. And the arrow over the head of the other one, for who wants it.

local K = hg.Kit
local clamp, sin, max = math.Clamp, math.sin, math.max
local function U(n) return math.floor(n * ScrH() / 1080) end
local MID = TEXT_ALIGN_CENTER

local BOSS = { -- the traitor killed the one who helped
	"Oh shit, I just killed my %h.",
	"That was my only friend here.",
	"Great. Now I have to do everything myself.",
	"%n was on my side. Was.",
	"Well. One mouth less to feed.",
	"I should have looked at the face first.",
	"The plan was to kill the OTHER people.",
	"Good help is hard to find. Harder to keep.",
	"Whoops. That's the budget for assistants gone.",
}
local HELPER = { -- and the other way round
	"Oh shit, I just killed my %h.",
	"I think I just quit.",
	"So who is paying me now?",
	"%n told me to kill somebody. I did.",
	"That is one way to ask for a promotion.",
	"Worst assistant of the year goes to me.",
	"Oops. That was the boss.",
	"I had one job.",
}
local END = {
	"%b killed their own partner, %w",
	"%b forgot whose side %w was on",
	"With friends like %b, %w needed no enemies",
	"%b did the innocents a favour and killed %w",
}
local function Pick(list, key) return list[math.floor(util.SharedRandom(key, 1, #list + 0.999))] end

local now_
net.Receive("frac_fumble", function()
	local lines = {}
	for i = 1, net.ReadUInt(6) do
		local live = net.ReadBool()
		local by, whom, boss, she = net.ReadString(), net.ReadString(), net.ReadBool(), net.ReadBool()
		if live then
			local lp = LocalPlayer()
			local mine = lp:Alive()
			local text = mine and Pick(boss and BOSS or HELPER, by .. whom .. CurTime()) or (by .. " did that. Your own partner.")
			text = text:gsub("%%h", she and "wife" or "husband"):gsub("%%n", whom)
			now_ = { at = RealTime(), text = text, sub = mine and ("You killed your " .. (boss and "assistant" or "boss") .. ", " .. whom .. ". 30 karma gone.") or "Well done, everybody." }
			surface.PlaySound("ambient/machines/thumper_hit.wav")
		else lines[#lines + 1] = (Pick(END, by .. whom):gsub("%%b", by):gsub("%%w", whom)) end
	end
	if #lines > 0 then hg.FracFumbles = { time = CurTime(), lines = lines } end
end)

hook.Add("HUDPaint", "frac_fumble", function()
	local f = now_
	if not f then return end
	local t = RealTime() - f.at
	if t > 7 then now_ = nil return end
	local w, h = ScrW(), ScrH()
	local a = clamp(t / 0.25, 0, 1) * clamp((7 - t) / 0.6, 0, 1)
	local text = K.Say and K.Say("fumble" .. f.at, f.text, 0.05, 0.7) or f.text
	local tw = K.TextW(f.text, "FracK_Head")
	local y = h * 0.27
	K.Tilt(nil, w / 2, y, -1.2)
	K.Stroke(w / 2 - tw * 0.56 - U(24), y - U(38), tw * 1.12 + U(48), U(78), K.Out(t / 0.45), 150, 26, 22, 235 * a)
	draw.SimpleText(text, "FracK_Head", w / 2, y, Color(238, 233, 224, 255 * a), MID, MID)
	K.TiltEnd()
	K.Text(f.sub, "FracK_Text", w / 2, y + U(66), Color(244, 240, 232, 255 * a * clamp((t - 0.6) / 0.4, 0, 1)), MID, MID)
end)

---------------------------------------------------------------------------
-- the arrow
---------------------------------------------------------------------------
local cv = CreateClientConVar("hg_traitor_arrow", "1", true, false, "As a traitor: a small arrow over the head of the other traitor", 0, 1)
hook.Add("InitPostEntity", "frac_traitor_arrow", function()
	if hg.settings and hg.settings.Add then
		hg.settings:Add({ category = "UI", convar = "hg_traitor_arrow", title = "Arrow over your traitor partner", desc = "Playing as a traitor with somebody on your side: a small red arrow over their head, only for you." })
	end
end)
local mates, look = {}, 0
hook.Add("HUDPaint", "frac_traitor_arrow", function()
	local lp = LocalPlayer()
	if not cv:GetBool() or not IsValid(lp) or not lp.isTraitor or not lp:Alive() or zb.ROUND_STATE ~= 1 then return end
	local M = zb.modes and zb.modes.hmcd
	local team = M and M.TraitorTeam
	if not team or #team < 2 then return end
	if RealTime() > look then
		look = RealTime() + 0.5
		mates = {}
		for _, info in ipairs(team) do
			local p = info[3] and info[3] ~= "" and info[3] ~= "BOT" and player.GetBySteamID(info[3])
			-- (bots all have the same id)
			if not p then for _, q in player.Iterator() do if q:IsBot() and q.GetPlayerName and q:GetPlayerName() == info[2] then p = q end end end
			if IsValid(p) and p ~= lp then mates[#mates + 1] = p end
		end
	end
	local eye = EyePos()
	for _, p in ipairs(mates) do
		if IsValid(p) and p:Alive() and not p:IsDormant() then
			local e = IsValid(p.FakeRagdoll) and p.FakeRagdoll or p
			local b = e:LookupBone("ValveBiped.Bip01_Head1")
			local at = (b and e:GetBonePosition(b) or e:WorldSpaceCenter()) + Vector(0, 0, 15)
			local far = eye:Distance(at)
			-- (not through walls: they are not to be found with it)
			if far < 2200 and not util.TraceLine({ start = eye, endpos = at, mask = MASK_VISIBLE, filter = { lp, p, e } }).Hit then
				local s = at:ToScreen()
				if s.visible then
					local r = max(U(5), U(11) * clamp(1 - far / 2600, 0.35, 1))
					local y = s.y + sin(RealTime() * 2.4) * r * 0.18
					local a = 235 * clamp((2200 - far) / 400, 0, 1)
					draw.NoTexture()
					surface.SetDrawColor(10, 8, 8, a * 0.7)
					surface.DrawPoly({ { x = s.x - r - 2, y = y - r - 1 }, { x = s.x + r + 2, y = y - r - 1 }, { x = s.x, y = y + r * 0.55 + 3 } })
					surface.SetDrawColor(204, 38, 32, a)
					surface.DrawPoly({ { x = s.x - r, y = y - r }, { x = s.x + r, y = y - r }, { x = s.x, y = y + r * 0.55 } })
				end
			end
		end
	end
end)