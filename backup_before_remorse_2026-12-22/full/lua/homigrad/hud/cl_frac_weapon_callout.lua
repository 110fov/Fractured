-- Fractured: look at a weapon lying on the ground and a small box comes out of
-- it - a dot on the weapon, a line out to the side, then a plate with the
-- name, its class and a few facts (calibre, magazine, damage, weight) and a
-- short note. A weapon you haven't discovered keeps its secret: the plate
-- says "Undiscovered" and how to learn it (inspect, or pick it up).
-- Replaces the plain hint plate for grounded weapons (cl_hud.lua asks
-- hg.WeaponCalloutActive). Toggle: hg_weapon_callout 0/1.

local cvShow = CreateClientConVar("hg_weapon_callout", "1", true, false, "Show the info box when looking at a weapon on the ground", 0, 1)
local cvLang = GetConVar("hg_language")

local RANGE = 120 -- units from the eyes

local function U(n) return math.floor(n * ScrH() / 1080) end

local function Fonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight)
		surface.CreateFont(name, { font = face, size = math.max(11, U(size)), weight = weight or 400, antialias = true, extended = true })
	end
	mk("FracCallout_Title", 24, 500)
	mk("FracCallout_Sub", 14, 400)
	mk("FracCallout_Body", 16, 400)
end
Fonts()

local layouts = {} -- class|discovered|language -> what to draw
hook.Add("OnScreenSizeChanged", "FracCallout_Fonts", function()
	Fonts()
	layouts = {}
end)
hook.Add("HG_DiscoveriesUpdated", "FracCallout_Reset", function() layouts = {} end)

local function T(s) return hg.LangTranslate and hg.LangTranslate(s) or s end

-- string.upper only knows ASCII; this also does Cyrillic (Russian setting)
local function Upper(s)
	s = string.upper(s)
	if not string.find(s, "[\208\209]") then return s end
	local out = {}
	for _, c in utf8.codes(s) do
		if c >= 0x430 and c <= 0x44F then c = c - 0x20 elseif c == 0x451 then c = 0x401 end
		out[#out + 1] = utf8.char(c)
	end
	return table.concat(out)
end

-- armour lying about (ent_armor_<name>, registered in sh_armorstuff.lua)
local function IsArmorEnt(ent)
	return istable(ent.armor) and ent.placement ~= nil and string.StartWith(ent:GetClass(), "ent_armor_")
end

-- is this something the callout handles (and the old hint plate should skip)
function hg.WeaponCalloutActive(ent)
	if not (cvShow:GetBool() and IsValid(ent)) then return false end
	if ent:IsWeapon() then return not IsValid(ent:GetOwner()) end
	return IsArmorEnt(ent)
end

local function Wrap(text, font, maxW, maxLines)
	surface.SetFont(font)
	local lines, line = {}, ""
	for _, word in ipairs(string.Explode(" ", string.gsub(text, "%s+", " "))) do
		local test = line == "" and word or (line .. " " .. word)
		if surface.GetTextSize(test) > maxW and line ~= "" then
			lines[#lines + 1] = line
			line = word
			if #lines >= maxLines then break end
		else
			line = test
		end
	end
	if #lines < maxLines and line ~= "" then
		lines[#lines + 1] = line
	elseif #lines >= maxLines then
		lines[maxLines] = string.gsub(lines[maxLines], "[%s%.,;:]*$", "") .. "..."
	end
	return lines
end

local function Num(n)
	n = tonumber(n)
	if not n then return end
	return (string.gsub(string.format("%.1f", n), "%.0$", ""))
end

local function Facts(swep)
	local out = {}
	local p = istable(swep.Primary) and swep.Primary or {}
	local ammo = p.Ammo
	if isstring(ammo) and ammo ~= "" and ammo ~= "none" and (tonumber(p.ClipSize) or -1) > 0 then
		out[#out + 1] = { "Calibre", T(ammo) }
		out[#out + 1] = { "Magazine", tostring(p.ClipSize) }
		if tonumber(p.Damage) then out[#out + 1] = { "Damage", Num(p.Damage) } end
	elseif tonumber(swep.DamagePrimary) then
		local dt = tonumber(swep.DamageType) or 0
		local kind = bit.band(dt, DMG_SLASH) ~= 0 and "Cutting" or bit.band(dt, DMG_CLUB) ~= 0 and "Blunt" or nil
		out[#out + 1] = { "Damage", Num(swep.DamagePrimary) .. (kind and ("  " .. T(kind)) or "") }
	end
	local w = tonumber(swep.weight)
	if w and w > 0 then out[#out + 1] = { "Weight", Num(w) .. " " .. T("kg") } end
	return out
end

-- the same facts for the inspect screen: { {label, value}, ... }, labels translated
function hg.WeaponFacts(class)
	local out = Facts(weapons.Get(class) or {})
	for _, f in ipairs(out) do f[1] = T(f[1]) end
	return out
end

local function Layout(ent)
	local class = ent:GetClass()
	local known = not hg.IsDiscovered or hg.IsDiscovered(class)
	local key = class .. (known and "|k|" or "|u|") .. (cvLang and cvLang:GetString() or "")
	local L = layouts[key]
	if L then return L end

	local swep = weapons.Get(class) or {}
	local maxW = U(300)
	L = { known = known, class = class }
	if IsArmorEnt(ent) then
		-- armour: what it is, where it goes, how much it stops, how heavy
		local data = ent.armor
		known = true -- nothing to discover: armour is always shown
		L.known = true
		L.titleStr = Upper(T(language.GetPhrase(ent.name or ent:GetPrintName() or class)))
		local SLOTS = { torso = "Body armour", head = "Helmet", face = "Face", ears = "Ears", back = "Back", legs = "Legs" }
		local slot = SLOTS[ent.placement] or (string.upper(string.sub(ent.placement, 1, 1)) .. string.sub(ent.placement, 2))
		L.sub = Upper(T(slot))
		L.facts = {}
		local prot = tonumber(data.protection)
		if prot and prot > 0 then
			-- the protection numbers follow the usual ratings (see sh_armorstuff.lua)
			local rating = prot >= 22 and "IV" or prot >= 16 and "III+" or prot >= 12 and "III" or prot >= 8 and "IIIA" or prot >= 4 and "II" or nil
			L.facts[#L.facts + 1] = { "Protection", rating and (rating .. "  (" .. prot .. ")") or tostring(prot) }
		end
		local mass = tonumber(data.mass)
		if mass and mass > 0 then L.facts[#L.facts + 1] = { "Weight", Num(mass) .. " " .. T("kg") } end
		L.lines = { T("E to wear") }
	elseif known then
		local name = hg.DiscoveryRealName and hg.DiscoveryRealName(class) or language.GetPhrase(ent:GetPrintName())
		L.titleStr = Upper(T(name))
		local cat = isstring(swep.Category) and swep.Category or ""
		if cat == "Other" then cat = "" end
		cat = string.gsub(T(cat), "^[^%-]+%s%-%s", "") -- "Weapons - Pistols" -> "Pistols"
		L.sub = cat ~= "" and Upper(cat) or nil
		L.facts = Facts(swep)
		local desc = hg.DiscoveryDescription and hg.DiscoveryDescription(class) or ""
		if desc == "No notes on this one." then desc = "" end
		desc = string.gsub(desc, "\n.*$", "") -- first paragraph only; the rest is controls
		L.lines = desc ~= "" and Wrap(T(desc), "FracCallout_Body", maxW, 3) or {}
	else
		L.titleStr = Upper(T("Undiscovered"))
		local inspect = hg.IsInspectable and hg.IsInspectable(class)
		L.lines = { T(inspect and "Inspect to learn more" or "Pick it up to learn more") }
		L.facts = {}
	end

	L.title = hg.FracScramble and hg.FracScramble(L.titleStr) or { chars = nil }
	for _, f in ipairs(L.facts) do f[1] = Upper(T(f[1])) end

	-- size
	surface.SetFont("FracCallout_Title")
	local w = surface.GetTextSize(L.titleStr)
	surface.SetFont("FracCallout_Body")
	L.labelW = 0
	for _, f in ipairs(L.facts) do
		L.labelW = math.max(L.labelW, (surface.GetTextSize(f[1])))
	end
	for _, f in ipairs(L.facts) do
		w = math.max(w, L.labelW + U(14) + (surface.GetTextSize(f[2])))
	end
	for _, l in ipairs(L.lines) do w = math.max(w, (surface.GetTextSize(l))) end
	L.w = math.min(math.max(w, U(150)), maxW) + U(24)

	local h = U(12) + U(26)
	if L.sub then h = h + U(18) end
	if not known then h = h + U(18) end -- the gibberish name line
	if #L.facts > 0 then h = h + U(8) + #L.facts * U(20) end
	if #L.lines > 0 then h = h + U(8) + #L.lines * U(19) end
	L.h = h + U(10)

	if table.Count(layouts) > 200 then layouts = {} end
	layouts[key] = L
	return L
end

local cur, curAt, open = nil, 0, 0

-- Small things (a pistol, a scalpel, a magazine) are a few pixels wide: having to
-- hit them exactly made the box flicker or never show. When nothing is dead on
-- the crosshair, the item closest to it counts, as long as it is within a few
-- degrees and nothing is in the way. What you already look at is held on to.
local scanAt, near = 0, {}
local function Assist(lply, tr)
	local eye, aim = lply:EyePos(), lply:GetAimVector()
	local now = RealTime()
	if now > scanAt then
		scanAt = now + 0.1
		near = {}
		for _, ent in ipairs(ents.FindInSphere(eye + aim * (RANGE * 0.5), RANGE * 0.65)) do
			if hg.WeaponCalloutActive(ent) and not IsValid(ent:GetParent()) then near[#near + 1] = ent end
		end
	end
	local onSomeone = tr and IsValid(tr.Entity) and (tr.Entity:IsPlayer() or tr.Entity:IsRagdoll())
	local best, bestScore
	for _, ent in ipairs(near) do
		if IsValid(ent) and not IsValid(ent:GetOwner()) then
			local c = ent:WorldSpaceCenter()
			local d = c - eye
			local dist = d:Length()
			if dist > 1 and dist < RANGE then
				local off = math.deg(math.acos(math.Clamp(d:Dot(aim) / dist, -1, 1)))
				local size = math.min(math.deg(math.atan(ent:BoundingRadius() / dist)) * 0.5, 7)
				local limit = onSomeone and 2.5 or 5 + size
				if ent == cur then limit = limit + 2.5 end
				local score = off - (ent == cur and 3 or 0)
				if off < limit and (not bestScore or score < bestScore) then
					local see = util.TraceLine({ start = eye, endpos = c + vector_up * 1.5,
						filter = { lply, lply:GetNWEntity("FakeRagdoll") }, mask = MASK_SHOT })
					if see.Entity == ent or see.Fraction > 0.95 then best, bestScore = ent, score end
				end
			end
		end
	end
	return best
end

-- its outline on screen, at least a finger wide
local function ScreenBox(ent)
	local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
	local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
	for i = 0, 7 do
		local p = ent:LocalToWorld(Vector(bit.band(i, 1) == 0 and mins.x or maxs.x,
			bit.band(i, 2) == 0 and mins.y or maxs.y, bit.band(i, 4) == 0 and mins.z or maxs.z)):ToScreen()
		if not p.visible then return end
		x1, y1, x2, y2 = math.min(x1, p.x), math.min(y1, p.y), math.max(x2, p.x), math.max(y2, p.y)
	end
	local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
	local hw = math.Clamp((x2 - x1) / 2, U(15), ScrW() * 0.2) + U(5)
	local hh = math.Clamp((y2 - y1) / 2, U(12), ScrH() * 0.2) + U(5)
	return cx - hw, cy - hh, hw * 2, hh * 2
end

hook.Add("HUDPaint", "FracWeaponCallout", function()
	if not cvShow:GetBool() then cur, open = nil, 0 return end
	local lply = LocalPlayer()
	if not IsValid(lply) then return end

	local target
	if lply:Alive() and not (lply.organism and lply.organism.otrub) and not lply:GetNetVar("disappearance", nil) then
		local tr = hg.eyeTrace and hg.eyeTrace(lply, RANGE)
		local ent = tr and tr.Entity
		if hg.WeaponCalloutActive(ent) and tr.HitPos:DistToSqr(lply:EyePos()) <= RANGE * RANGE then
			target = ent
		elseif hg.LootLocal == nil and not lply:InVehicle() then
			target = Assist(lply, tr)
		end
	end

	if target and target ~= cur then
		cur, curAt, open = target, RealTime(), 0
		local L = Layout(target)
		if hg.FracScrambleStart then hg.FracScrambleStart(L.title, 0.12, 0.35) end
	end
	open = math.Approach(open, target and 1 or 0, FrameTime() * (target and 8 or 5))
	if open <= 0 then cur = nil return end
	if not IsValid(cur) or IsValid(cur:GetOwner()) then cur, open = nil, 0 return end

	local L = Layout(cur)
	local scr = cur:WorldSpaceCenter():ToScreen()
	if not scr.visible then return end
	local ax, ay = math.floor(scr.x), math.floor(scr.y)
	local sw, sh = ScrW(), ScrH()
	local t = target and (RealTime() - curAt) or 1
	local fade = open

	-- corners around the thing itself: they close in on it
	local fx, fy, fw, fh = ScreenBox(cur)
	if fx then
		local k = 1 - (1 - math.Clamp(t / 0.25, 0, 1)) ^ 3
		local grow = U(18) * (1 - k)
		fx, fy, fw, fh = math.floor(fx - grow), math.floor(fy - grow), math.floor(fw + grow * 2), math.floor(fh + grow * 2)
		local arm = math.max(U(5), math.floor(math.min(fw, fh) * 0.22))
		surface.SetDrawColor(255, 255, 255, 190 * fade * k)
		surface.DrawRect(fx, fy, arm, 1) surface.DrawRect(fx, fy, 1, arm)
		surface.DrawRect(fx + fw - arm, fy, arm, 1) surface.DrawRect(fx + fw - 1, fy, 1, arm)
		surface.DrawRect(fx, fy + fh - 1, arm, 1) surface.DrawRect(fx, fy + fh - arm, 1, arm)
		surface.DrawRect(fx + fw - arm, fy + fh - 1, arm, 1) surface.DrawRect(fx + fw - 1, fy + fh - arm, 1, arm)
	end

	-- dot on the weapon, with a ring pulsing out of it (as on the inspect)
	local dot = U(2)
	surface.SetDrawColor(255, 255, 255, 240 * fade)
	surface.DrawRect(ax - dot, ay - dot, dot * 2, dot * 2)
	local ringK = (RealTime() * 0.8) % 1
	local ring = U(5) + math.floor(U(4) * ringK)
	surface.SetDrawColor(255, 255, 255, 80 * fade * (1 - ringK))
	surface.DrawOutlinedRect(ax - ring, ay - ring, ring * 2, ring * 2, 1)

	-- the lead line: up and out at 45 degrees from the weapon, then it runs
	-- on flat as the box's underline and the box rises out of it. Flips to
	-- the left when the box would leave the screen.
	local diag = U(64)
	local dir = (ax + diag + L.w + U(10) > sw) and -1 or 1
	local ex = ax + dir * diag
	local ey = math.Clamp(ay - diag, L.h + U(10), sh - U(10))
	local bx = dir == 1 and ex or (ex - L.w)
	local by = ey - L.h

	local function Line(x1, y1, x2, y2, alpha)
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.DrawLine(x1, y1, x2, y2)
		surface.SetDrawColor(255, 255, 255, alpha * 0.45)
		surface.DrawLine(x1, y1 + 1, x2, y2 + 1)
	end

	local kLine = math.Clamp(t / 0.32, 0, 1)
	kLine = 1 - (1 - kLine) ^ 3
	local k1 = math.min(kLine * 2, 1) -- the diagonal
	local k2 = math.Clamp(kLine * 2 - 1, 0, 1) -- the underline
	local la = 230 * fade
	Line(ax, ay, ax + (ex - ax) * k1, ay + (ey - ay) * k1, la)
	if k2 > 0 then
		local ux = ex + dir * L.w * k2
		Line(ex, ey, ux, ey, la)
		-- a tick at the running end, like the inspect underline
		surface.SetDrawColor(255, 255, 255, la)
		surface.DrawRect(ux - (dir == 1 and 1 or 0), ey - U(3), 1, U(7))
	end

	-- the box rises out of the underline
	local kBox = math.Clamp((t - 0.22) / 0.22, 0, 1)
	kBox = 1 - (1 - kBox) ^ 3
	if kBox <= 0 then return end
	local h = math.max(2, math.floor(L.h * kBox))
	local y = ey - h

	surface.SetDrawColor(8, 8, 9, 220 * fade)
	surface.DrawRect(bx, y, L.w, h)
	surface.SetDrawColor(255, 255, 255, 30 * fade)
	surface.DrawOutlinedRect(bx, y, L.w, h, 1)
	surface.SetDrawColor(235, 235, 235, 190 * fade)
	surface.DrawRect(dir == 1 and bx or (bx + L.w - 2), y + 3, 2, math.max(0, h - 6))
	-- redraw the underline on top so it reads as the box's floor
	Line(bx, ey, bx + L.w, ey, la)

	if kBox < 0.98 then return end
	t = t - 0.2 -- text timings below count from when the box is open

	local tx, ty = bx + U(12), by + U(8)
	local a = 255 * fade
	local tc = math.Clamp((t - 0.3) / 0.2, 0, 1) * a

	render.SetScissorRect(bx, by, bx + L.w, by + L.h, true) -- keep text inside the plate

	local title = hg.FracScrambleText and hg.FracScrambleText(L.title) or L.titleStr
	if not isstring(title) or title == "" then title = L.titleStr end
	draw.SimpleText(title, "FracCallout_Title", tx, ty, Color(240, 240, 240, a), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
	ty = ty + U(28)

	if L.known then
		if L.sub then
			draw.SimpleText(L.sub, "FracCallout_Sub", tx, ty, Color(130, 130, 130, tc), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			ty = ty + U(18)
		end
	else
		local junk = hg.DiscoveryUnknownName and hg.DiscoveryUnknownName(L.class, true) or "????"
		draw.SimpleText(junk, "FracCallout_Sub", tx, ty, Color(120, 120, 120, tc), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		ty = ty + U(18)
	end

	if #L.facts > 0 then
		ty = ty + U(4)
		surface.SetDrawColor(255, 255, 255, 22 * fade)
		surface.DrawRect(tx, ty, L.w - U(24), 1)
		ty = ty + U(4)
		for i, f in ipairs(L.facts) do
			local ka = math.Clamp((t - 0.32 - i * 0.04) / 0.2, 0, 1) * a
			draw.SimpleText(f[1], "FracCallout_Body", tx, ty, Color(120, 120, 120, ka), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			draw.SimpleText(f[2], "FracCallout_Body", tx + L.labelW + U(14), ty, Color(220, 220, 220, ka), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			ty = ty + U(20)
		end
	end

	if #L.lines > 0 then
		ty = ty + U(4)
		surface.SetDrawColor(255, 255, 255, 22 * fade)
		surface.DrawRect(tx, ty, L.w - U(24), 1)
		ty = ty + U(4)
		local col = L.known and 175 or 150
		for i, line in ipairs(L.lines) do
			local ka = math.Clamp((t - 0.4 - i * 0.05) / 0.25, 0, 1) * a
			draw.SimpleText(line, "FracCallout_Body", tx, ty, Color(col, col, col, ka), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
			ty = ty + U(19)
		end
	end

	render.SetScissorRect(0, 0, 0, 0, false)

	-- how to take it, under the plate (armour says so itself)
	if not IsArmorEnt(cur) then
		local use = string.upper(input.LookupBinding("+use") or "E")
		draw.SimpleText(use .. "   " .. Upper(T("Pick up")), "FracCallout_Sub", dir == 1 and bx or bx + L.w, ey + U(6),
			Color(190, 190, 190, tc * 0.9), dir == 1 and TEXT_ALIGN_LEFT or TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
	end
end)
