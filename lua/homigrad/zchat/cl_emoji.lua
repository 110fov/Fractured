-- Emoji in the chat.
--
-- They travel as :names:, or as the real character when somebody pastes one. Fonts in the
-- game cannot draw them, so once per computer a hidden browser page paints them all with
-- the computer's own emoji font onto one sheet, which is kept in garrysmod/data. In a
-- message each one is a single private character: it wraps, fades and gets lost in the
-- distance like any other letter (libraries/cl_markup.lua, cl_chat.lua).

hg = hg or {}
hg.Emoji = hg.Emoji or {}
local E = hg.Emoji

local COLS, CELL, SIDE = 20, 51, 1024
local BASE = 0xE000

-- category | name code name code ...
local LIST = {
	{ "Faces", "grin 1F600 smiley 1F603 smile 1F604 beam 1F601 laughing 1F606 sweat_smile 1F605 rofl 1F923 joy 1F602 slight_smile 1F642 upside_down 1F643 wink 1F609 blush 1F60A innocent 1F607 loved 1F970 heart_eyes 1F60D star_struck 1F929 kiss 1F618 yum 1F60B tongue 1F61B wink_tongue 1F61C zany 1F92A money_mouth 1F911 hug 1F917 oops 1F92D shush 1F92B thinking 1F914 zipper 1F910 eyebrow 1F928 neutral 1F610 expressionless 1F611 no_mouth 1F636 smirk 1F60F unamused 1F612 eye_roll 1F644 grimace 1F62C lying 1F925 relieved 1F60C pensive 1F614 sleepy 1F62A drool 1F924 sleeping 1F634 mask 1F637 fever 1F912 bandaged 1F915 nauseated 1F922 vomit 1F92E sneeze 1F927 hot 1F975 cold 1F976 woozy 1F974 dizzy_face 1F635 exploding 1F92F cowboy 1F920 party 1F973 sunglasses 1F60E nerd 1F913 monocle 1F9D0 confused 1F615 worried 1F61F frown 1F641 open_mouth 1F62E hushed 1F62F astonished 1F632 flushed 1F633 pleading 1F97A anguished 1F627 fearful 1F628 cold_sweat 1F630 sad 1F625 cry 1F622 sob 1F62D scream 1F631 confounded 1F616 persevere 1F623 disappointed 1F61E sweat 1F613 weary 1F629 tired 1F62B yawn 1F971 triumph 1F624 rage 1F621 angry 1F620 cursing 1F92C imp 1F608 devil 1F47F skull 1F480 poop 1F4A9 clown 1F921 ogre 1F479 goblin 1F47A ghost 1F47B alien 1F47D invader 1F47E robot 1F916 smile_cat 1F63A joy_cat 1F639 heart_cat 1F63B scream_cat 1F640 cry_cat 1F63F" },
	{ "People", "wave 1F44B raised_hand 270B vulcan 1F596 ok_hand 1F44C pinch 1F90F victory 270C crossed_fingers 1F91E love_you 1F91F rock 1F918 call_me 1F919 left 1F448 right 1F449 up 1F446 middle_finger 1F595 down 1F447 thumbsup 1F44D thumbsdown 1F44E fist 270A punch 1F44A clap 1F44F raised_hands 1F64C open_hands 1F450 handshake 1F91D pray 1F64F writing 270D nails 1F485 selfie 1F933 muscle 1F4AA leg 1F9B5 foot 1F9B6 ear 1F442 nose 1F443 brain 1F9E0 tooth 1F9B7 bone 1F9B4 eyes 1F440 eye 1F441 lick 1F445 lips 1F444 baby 1F476 boy 1F466 girl 1F467 man 1F468 woman 1F469 old_man 1F474 old_woman 1F475 bow 1F647 facepalm 1F926 shrug 1F937 cop 1F46E detective 1F575 guard 1F482 ninja 1F977 santa 1F385 zombie 1F9DF vampire 1F9DB mage 1F9D9 walk 1F6B6 run 1F3C3 dance 1F483 disco 1F57A bed 1F6CC footprints 1F463 speaking 1F5E3 shadow 1F464 shadows 1F465" },
	{ "Animals", "monkey 1F412 gorilla 1F98D see_no_evil 1F648 hear_no_evil 1F649 speak_no_evil 1F64A dog 1F436 poodle 1F429 wolf 1F43A fox 1F98A cat 1F431 lion 1F981 tiger 1F42F horse 1F434 unicorn 1F984 cow 1F42E pig 1F437 boar 1F417 ram 1F40F goat 1F410 camel 1F42A elephant 1F418 mouse 1F42D rat 1F400 rabbit 1F430 bat 1F987 bear 1F43B koala 1F428 panda 1F43C chicken 1F414 chick 1F424 penguin 1F427 pigeon 1F54A eagle 1F985 duck 1F986 owl 1F989 frog 1F438 crocodile 1F40A turtle 1F422 snake 1F40D dragon 1F409 dino 1F996 whale 1F433 dolphin 1F42C fish 1F41F shark 1F988 octopus 1F419 snail 1F40C butterfly 1F98B bug 1F41B ant 1F41C bee 1F41D cockroach 1FAB3 spider 1F577 web 1F578 scorpion 1F982 fly 1FAB0 rose 1F339 wilted 1F940 sunflower 1F33B tree 1F333 cactus 1F335 leaf 1F343 mushroom 1F344" },
	{ "Food", "grapes 1F347 watermelon 1F349 lemon 1F34B banana 1F34C pineapple 1F34D apple 1F34E peach 1F351 cherries 1F352 strawberry 1F353 tomato 1F345 coconut 1F965 avocado 1F951 eggplant 1F346 potato 1F954 carrot 1F955 corn 1F33D pepper 1F336 bread 1F35E cheese 1F9C0 meat 1F356 drumstick 1F357 steak 1F969 bacon 1F953 burger 1F354 fries 1F35F pizza 1F355 hotdog 1F32D taco 1F32E burrito 1F32F egg 1F373 popcorn 1F37F salt 1F9C2 canned_food 1F96B noodles 1F35C spaghetti 1F35D sushi 1F363 icecream 1F366 donut 1F369 cookie 1F36A cake 1F370 birthday 1F382 chocolate 1F36B candy 1F36C milk 1F95B coffee 2615 tea 1F375 wine 1F377 cocktail 1F378 beer 1F37A beers 1F37B whiskey 1F943 cutlery 1F374" },
	{ "Things", "knife 1F52A dagger 1F5E1 swords 2694 gun 1F52B bomb 1F4A3 firecracker 1F9E8 shield 1F6E1 axe 1FA93 hammer 1F528 pick 26CF wrench 1F527 screwdriver 1FA9B saw 1FA9A chains 26D3 rope 1FAA2 bow_arrow 1F3F9 brick 1F9F1 door 1F6AA key 1F511 lock 1F512 cigarette 1F6AC coffin 26B0 headstone 1FAA6 urn 26B1 syringe 1F489 pill 1F48A blood 1FA78 bandage 1FA79 stethoscope 1FA7A crutch 1FA7C xray 1FA7B test_tube 1F9EA microscope 1F52C candle 1F56F flashlight 1F526 bulb 1F4A1 battery 1F50B phone 1F4F1 computer 1F4BB keyboard 2328 controller 1F3AE joystick 1F579 tv 1F4FA camera 1F4F7 film 1F3AC radio 1F4FB mic 1F3A4 headphones 1F3A7 guitar 1F3B8 trumpet 1F3BA violin 1F3BB drum 1F941 megaphone 1F4E3 bell 1F514 money 1F4B5 moneybag 1F4B0 gem 1F48E trophy 1F3C6 medal 1F3C5 ball 26BD basketball 1F3C0 baseball 26BE boxing 1F94A dice 1F3B2 dart 1F3AF bowling 1F3B3 car 1F697 police_car 1F693 ambulance 1F691 truck 1F69A bike 1F6B2 train 1F682 plane 2708 helicopter 1F681 rocket 1F680 ufo 1F6F8 ship 1F6A2 hospital 1F3E5 bank 1F3E6 house 1F3E0 toilet 1F6BD shower 1F6BF plunger 1FAA0 soap 1F9FC trash 1F5D1 gift 1F381 balloon 1F388 book 1F4D6 memo 1F4DD paperclip 1F4CE scissors 2702 magnet 1F9F2 crown 1F451 hat 1F3A9 helmet 1FA96 glasses 1F453 shirt 1F455 socks 1F9E6 boot 1F97E" },
	{ "Signs", "heart 2764 orange_heart 1F9E1 yellow_heart 1F49B green_heart 1F49A blue_heart 1F499 purple_heart 1F49C black_heart 1F5A4 white_heart 1F90D broken_heart 1F494 hearts 1F495 sparkling_heart 1F496 hundred 1F4AF anger 1F4A2 boom 1F4A5 dizzy 1F4AB sweat_drops 1F4A6 dash 1F4A8 zzz 1F4A4 speech 1F4AC thought 1F4AD fire 1F525 sparkles 2728 star 2B50 glowing_star 1F31F sun 2600 moon 1F319 cloud 2601 rain 1F327 storm 26C8 lightning 26A1 snowflake 2744 snowman 26C4 rainbow 1F308 drop 1F4A7 ocean 1F30A tada 1F389 confetti 1F38A pumpkin 1F383 xmas_tree 1F384 warning 26A0 no_entry 26D4 prohibited 1F6AB radioactive 2622 biohazard 2623 check 2705 cross 274C question 2753 exclamation 2757 bangbang 203C stop 1F6D1 new 1F195 cool 1F192 free 1F193 sos 1F198 ok 1F197 up_button 1F199 eight_ball 1F3B1 note 1F3B5 notes 1F3B6 mute 1F507 loud 1F50A recycle 267B infinity 267E peace 262E yin_yang 262F skull_bones 2620 white_flag 1F3F3 black_flag 1F3F4 checkered 1F3C1" },
}

E.List, E.Cats = {}, {}
local byName, byCode = {}, {}
for _, cat in ipairs(LIST) do
	local c = { name = cat[1], list = {} }
	E.Cats[#E.Cats + 1] = c
	for name, code in string.gmatch(cat[2], "([%w_]+) (%x+)") do
		code = tonumber(code == "1F2615" and "2615" or code, 16)
		if #E.List < COLS * COLS and not byName[name] then
			local e = { name = name, code = code, i = #E.List, ch = utf8.char(BASE + #E.List) }
			E.List[#E.List + 1] = e
			c.list[#c.list + 1] = e
			byName[name], byCode[code] = e, e
		end
	end
end
local COUNT = #E.List
local FILE = "fractured_emoji_" .. COUNT .. "_1.png"

---------------------------------------------------------------------------
-- the sheet
---------------------------------------------------------------------------
local mat
local page, asked

local function Load()
	if not file.Exists(FILE, "DATA") then return end
	local m = Material("../data/" .. FILE, "smooth mips")
	if m and not m:IsError() then mat = m return true end
end

local function Paint()
	if mat or asked and asked > RealTime() then return end
	if Load() then return end
	asked = RealTime() + 25
	if IsValid(page) then page:Remove() end
	page = vgui.Create("DHTML")
	page:SetSize(64, 64)
	page:SetPos(-200, -200)
	page:SetMouseInputEnabled(false)
	page:SetKeyboardInputEnabled(false)
	local parts = {}
	page:AddFunction("fracemoji", "part", function(i, n, text)
		i, n = tonumber(i), tonumber(n)
		if not i or not n or n > 200 or not isstring(text) then return end
		parts[i] = text
		for k = 1, n do if not parts[k] then return end end
		local data = util.Base64Decode(table.concat(parts, "", 1, n))
		-- a picture and not something else
		if data and #data > 5000 and string.sub(data, 2, 4) == "PNG" then file.Write(FILE, data) Load() end
		timer.Simple(0, function() if IsValid(page) then page:Remove() end end)
	end)
	local codes = {}
	for i, e in ipairs(E.List) do codes[i] = e.code end
	local js = string.format([[
		(function(){
			var list=%s, cell=%d, cols=%d, c=document.createElement('canvas'); c.width=c.height=%d;
			var x=c.getContext('2d'); x.textAlign='center'; x.textBaseline='middle'; x.fillStyle='#fff';
			x.font='38px "Segoe UI Emoji","Apple Color Emoji","Noto Color Emoji",sans-serif';
			for(var i=0;i<list.length;i++){ var n=list[i], s;
				if(n>0xFFFF){ n-=0x10000; s=String.fromCharCode(0xD800+(n>>10),0xDC00+(n&1023)); } else { s=String.fromCharCode(n)+'\uFE0F'; }
				x.fillText(s,(i%%cols)*cell+cell/2,Math.floor(i/cols)*cell+cell/2+2); }
			var d=c.toDataURL('image/png').split(',')[1], size=60000, n=Math.ceil(d.length/size), k=0;
			var t=setInterval(function(){ if(!window.fracemoji||!fracemoji.part) return;
				if(k>=n){ clearInterval(t); return; } fracemoji.part(k+1,n,d.substr(k*size,size)); k++; },15);
		})();]], util.TableToJSON(codes), CELL, COLS, SIDE)
	local done
	page.OnDocumentReady = function(self) if not done then done = true self:QueueJavascript(js) end end
	page:SetHTML("<html><head><meta charset='utf-8'></head><body></body></html>")
	timer.Create("hg_emoji_page", 20, 1, function() if IsValid(page) then page:Remove() end end)
end
hook.Add("InitPostEntity", "hg_emoji", function() timer.Simple(6, Paint) end)
if IsValid(LocalPlayer and LocalPlayer()) then timer.Simple(1, Paint) end

function E.Ready()
	if not mat then Paint() end
	return mat ~= nil
end

-- one of them, by its number or by the private character
function E.Draw(i, x, y, size, a)
	if not mat then return end
	local u, v = (i % COLS) * CELL / SIDE, math.floor(i / COLS) * CELL / SIDE
	local o = 0.5 / SIDE
	surface.SetMaterial(mat)
	surface.SetDrawColor(255, 255, 255, a or 255)
	surface.DrawTexturedRectUV(x, y, size, size, u + o, v + o, u + CELL / SIDE - o, v + CELL / SIDE - o)
end

---------------------------------------------------------------------------
-- text
---------------------------------------------------------------------------
E.Pattern = "\238[\128-\143][\128-\191]" -- U+E000 .. U+E3FF
function E.Has(text) return string.find(text, E.Pattern) ~= nil end
function E.Index(ch) return utf8.codepoint(ch) - BASE end

-- :names: and pasted ones into the private character
function E.In(text, keep)
	-- nobody gets to send the private ones themselves (keep: it has been through here before)
	if not keep then text = string.gsub(text, E.Pattern, "") end
	if string.find(text, ":", 1, true) then
		text = string.gsub(text, ":([%w_]+):", function(name)
			local e = byName[string.lower(name)]
			return e and e.ch or nil
		end)
	end
	if string.find(text, "[\226\240]") and utf8.len(text) then
		text = string.gsub(text, utf8.charpattern, function(ch)
			if #ch < 3 then return end
			local code = utf8.codepoint(ch)
			-- (variation and skin colour marks belong to the one before)
			if code == 0xFE0F or code >= 0x1F3FB and code <= 0x1F3FF then return "" end
			local e = byCode[code]
			return e and e.ch or nil
		end)
	end
	return text
end
-- and back, for the console
function E.Out(text)
	return (string.gsub(text, E.Pattern, function(ch)
		local e = E.List[E.Index(ch) + 1]
		return e and ":" .. e.name .. ":" or ""
	end))
end

-- how wide a text is that may have them in it; the font has to be set
local GetTextSize = surface.GetTextSize
function E.Size(text)
	if not string.find(text, E.Pattern) then return GetTextSize(text) end
	local plain, n = string.gsub(text, E.Pattern, "")
	local w = plain ~= "" and GetTextSize(plain) or 0
	local _, h = GetTextSize("Wg")
	return w + n * math.floor(h * 1.12), h
end

-- draws it; paint(text, x) draws a piece without any
function E.Text(text, x, y, a, paint)
	local _, h = GetTextSize("Wg")
	local step, size = math.floor(h * 1.12), math.floor(h * 1.04)
	local at = 1
	while true do
		local s, e = string.find(text, E.Pattern, at)
		local piece = string.sub(text, at, (s or 0) - 1)
		if piece ~= "" then
			paint(piece, x)
			x = x + GetTextSize(piece)
		end
		if not s then return end
		local i = E.Index(string.sub(text, s, e))
		if mat then E.Draw(i, x + (step - size) / 2, y + (h - size) / 2, size, a)
		else E.Ready() end
		x, at = x + step, e + 1
	end
end

---------------------------------------------------------------------------
-- choosing one
---------------------------------------------------------------------------
local recent
local function Recent()
	if recent then return recent end
	recent = {}
	for name in string.gmatch(cookie.GetString("frac_emoji", "joy skull fire thumbsup heart sob clown eyes"), "[%w_]+") do
		if byName[name] and #recent < 24 then recent[#recent + 1] = byName[name] end
	end
	return recent
end
local function Used(e)
	local list = Recent()
	for i, r in ipairs(list) do if r == e then table.remove(list, i) break end end
	table.insert(list, 1, e)
	list[25] = nil
	local names = {}
	for i, r in ipairs(list) do names[i] = r.name end
	cookie.Set("frac_emoji", table.concat(names, " "))
end

-- pick(emoji) is called for every one that is clicked
function E.Open(parent, x, y, pick)
	if IsValid(E.panel) then E.panel:Close() return end
	E.Ready()
	local K = hg.Kit
	local U = K.U
	local cell, cols = U(46), 9
	local W, H = cell * cols + U(34), U(388)
	local p = vgui.Create("EditablePanel", parent)
	E.panel = p
	p:SetSize(W, H)
	p:SetPos(x, y - H)
	p:SetZPos(50)
	p.k, p.want = 0, 1
	p.shown = E.Cats[1].name
	p.words = {}
	function p:Close() self.want = 0 self:SetMouseInputEnabled(false) end
	function p:Think()
		self.k = K.To(self.k, self.want, 15)
		if self.want == 0 and self.k < 0.02 then self:Remove() end
	end
	p.Paint = function(self, w, h)
		local k = K.Out(self.k)
		self:SetAlpha(255 * k)
		K.Plate(0, h * (1 - k) * 0.12, w, h * (0.88 + 0.12 * k), 252, 5)
	end

	local entry = vgui.Create("DTextEntry", p)
	entry:SetPos(U(18), U(20))
	entry:SetSize(W - U(36), U(32))
	entry:SetFont("FracK_Small")
	entry:SetUpdateOnType(true)
	entry.Paint = function(self, w, h)
		surface.SetDrawColor(255, 255, 255, self:HasFocus() and 70 or 34)
		surface.DrawRect(0, h - 1, w, 1)
		if self:GetText() == "" then draw.SimpleText(K.Say("emoji_find", "Find one by name", 0.1), "FracK_Small", U(3), h / 2, Color(140, 138, 134), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER) end
		self:DrawTextEntryText(Color(226, 222, 214), Color(120, 110, 96), Color(226, 222, 214))
	end

	local scroll = vgui.Create("DScrollPanel", p)
	scroll:SetPos(U(17), U(96))
	scroll:SetSize(W - U(24), H - U(142))
	K.Bar(scroll)
	local grid = scroll:Add("Panel")
	grid:SetPos(0, 0)

	local list, hover = {}, nil
	local function Fill()
		local find = string.lower(string.Trim(entry:GetText() or ""))
		list = {}
		if find ~= "" then
			for _, e in ipairs(E.List) do if string.find(e.name, find, 1, true) then list[#list + 1] = e end end
		elseif p.shown == "Recent" then list = table.Copy(Recent()) for i, e in ipairs(Recent()) do list[i] = e end
		else for _, c in ipairs(E.Cats) do if c.name == p.shown then list = c.list end end end
		grid:SetSize(cell * cols, math.max(math.ceil(#list / cols), 1) * cell)
		grid.born = RealTime()
		grid.big = {}
		scroll:GetVBar():SetScroll(0)
		scroll:InvalidateLayout()
	end
	entry.OnValueChange = Fill
	function grid:Which()
		local mx, my = self:CursorPos()
		if mx < 0 or my < 0 or mx >= cell * cols or not self:IsHovered() then return end
		return math.floor(my / cell) * cols + math.floor(mx / cell) + 1
	end
	grid:SetMouseInputEnabled(true)
	grid:SetCursor("hand")
	grid.big = {}
	grid.Paint = function(self, w, h)
		local at = self:Which()
		if at ~= hover then hover = at if at and list[at] then surface.PlaySound("ui/buttonrollover.wav") end end
		if #list == 0 then
			draw.SimpleText(K.Say("emoji_none", "Nothing with that name"), "FracK_Small", U(4), U(10), Color(150, 148, 143))
			return
		end
		if not E.Ready() then
			draw.SimpleText(K.Say("emoji_wait", "Painting them, a moment"), "FracK_Small", U(4), U(10), Color(150, 148, 143))
			return
		end
		local top = scroll:GetVBar():GetScroll()
		local first = math.floor(top / cell) * cols
		for i = first + 1, math.min(first + cols * (math.ceil(scroll:GetTall() / cell) + 1), #list) do
			local e = list[i]
			local cx, cy = ((i - 1) % cols + 0.5) * cell, (math.floor((i - 1) / cols) + 0.5) * cell
			-- they come up one after the other
			local born = K.Back((RealTime() - self.born - (i - first) * 0.004) / 0.2)
			local big = K.To(self.big[i] or 0, i == at and 1 or 0, 18)
			self.big[i] = big
			local size = cell * (0.66 + 0.2 * big) * math.max(born, 0)
			if size > 1 then E.Draw(e.i, cx - size / 2, cy - size / 2 - U(2) * big, size, 205 + 50 * big) end
		end
	end
	grid.OnMousePressed = function(self, key)
		local e = key == MOUSE_LEFT and list[self:Which() or 0]
		if not e then return end
		surface.PlaySound("ui/buttonclick.wav")
		self.big[self:Which()] = -0.35
		Used(e)
		pick(e)
	end

	-- the kinds, each shown by its first one
	local tabs = { "Recent" }
	for _, c in ipairs(E.Cats) do tabs[#tabs + 1] = c.name end
	local tw = math.floor((W - U(36)) / #tabs)
	local line = 0
	for i, name in ipairs(tabs) do
		local t = vgui.Create("DButton", p)
		t:SetText("")
		t:SetPos(U(18) + (i - 1) * tw, U(58))
		t:SetSize(tw, U(34))
		t.k = 0
		t.Paint = function(self, w, h)
			local on = p.shown == name and entry:GetText() == ""
			self.k = K.To(self.k, (on or self:IsHovered()) and 1 or 0, 14)
			local e = name == "Recent" and Recent()[1] or nil
			for _, c in ipairs(E.Cats) do if c.name == name then e = c.list[1] end end
			local s = U(22) + U(4) * self.k
			if e then E.Draw(e.i, w / 2 - s / 2, h / 2 - s / 2 - U(1), s, 110 + 145 * self.k) end
			if name == "Recent" then draw.SimpleText("*", "FracK_Note", w / 2 + U(12), U(1), Color(214, 210, 202, 150 + 100 * self.k)) end
			if on then
				line = K.To(line == 0 and self:GetX() or line, self:GetX(), 16)
				DisableClipping(true)
				surface.SetDrawColor(222, 217, 206, 220)
				surface.DrawRect(line - self:GetX() + U(8), h - U(2), w - U(16), U(2))
				DisableClipping(false)
			end
		end
		t.DoClick = function()
			surface.PlaySound("ui/buttonclick.wav")
			p.shown = name
			if entry:GetText() ~= "" then entry:SetText("") end
			Fill()
		end
	end
	-- its name, at the bottom
	local foot = vgui.Create("Panel", p)
	foot:SetPos(U(18), H - U(42))
	foot:SetSize(W - U(36), U(30))
	foot:SetMouseInputEnabled(false)
	foot.Paint = function(self, w, h)
		local e = list[hover or 0]
		local text = e and ":" .. e.name .. ":" or (entry:GetText() ~= "" and "Search" or p.shown)
		draw.SimpleText(K.Say("emoji_name", text, 0, 0.16), "FracK_Small", 0, h / 2, Color(204, 200, 192), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end
	Fill()
	return p
end
function E.Close() if IsValid(E.panel) then E.panel:Remove() end end
---------------------------------------------------------------------------
-- The words over people's heads come from another addon (zc_chatvoice), which types them out
-- byte by byte in plain text. While it draws, its text goes through here
---------------------------------------------------------------------------
local function Typed(text)
	-- a character of which only the first half is there yet, a :name that is still being typed
	for i = 1, 3 do
		if text == "" or utf8.len(text) then break end
		text = string.sub(text, 1, -2)
	end
	text = E.In(text)
	text = string.gsub(text, ":[%w_]*%-[%w_%-]*:", "-") -- too far away to be made out
	return (string.gsub(text, "([%s%p]):[%w_]*$", "%1"):gsub("^:[%w_]*$", ""))
end
local function Over(paint)
	return function(...)
		local size, simple = surface.GetTextSize, draw.SimpleText
		surface.GetTextSize = function(text) return E.Size(Typed(text)) end
		draw.SimpleText = function(text, font, x, y, color, ax, ay)
			local was = surface.GetTextSize
			surface.GetTextSize = size
			text = Typed(text)
			if E.Has(text) then
				surface.SetFont(font)
				local w, h = E.Size(text)
				E.Text(text, x - (ax == TEXT_ALIGN_CENTER and w / 2 or 0), y - (ay == TEXT_ALIGN_CENTER and h / 2 or 0), color.a, function(piece, at)
					surface.SetTextColor(color.r, color.g, color.b, color.a)
					surface.SetTextPos(at, y - h / 2)
					surface.DrawText(piece)
				end)
			else simple(text, font, x, y, color, ax, ay) end
			surface.GetTextSize = was
		end
		local ok, err = pcall(paint, ...)
		surface.GetTextSize, draw.SimpleText = size, simple
		if not ok then ErrorNoHalt(err .. "\n") end
	end
end
-- Look through the HUD guard's error wrapper (cl_zc_hudguard.lua) before
-- deciding whether zc_chatvoice is already ours. Without this its wrapper
-- looked like a new hook every 3 s and got wrapped again and again.
local function Peeled(f)
	local guardInner = ZC_HUDGUARD_INNER
	if not guardInner then return f end
	for _ = 1, 32 do
		local nxt = guardInner[f]
		if not nxt or nxt == f then break end
		f = nxt
	end
	return f
end
timer.Create("hg_emoji_heads", 3, 0, function()
	local f = (hook.GetTable().HUDPaint or {}).zc_chatvoice
	if not isfunction(f) or f == E.HeadPaint or Peeled(f) == E.HeadPaint then return end
	E.HeadPaint = Over(f)
	hook.Add("HUDPaint", "zc_chatvoice", E.HeadPaint)
end)