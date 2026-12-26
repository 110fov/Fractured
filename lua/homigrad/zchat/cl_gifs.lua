-- A link to a GIF in a chat message is shown as the GIF, under the message.
--
-- Tenor, Giphy, Klipy, Imgur and Discord links load by themselves (a link to a page about
-- a GIF is followed to the picture). A GIF from anywhere else is only named, and loads
-- when it is clicked: opening it tells that website your address, so that is up to you.
-- Each one plays in a hidden browser page that only exists while its message can be seen.
--
-- zchat_gifs 0/1       (yours) show them at all
-- hg_chat_gifs 0/1     (server) allowed at all

hg = hg or {}
hg.ChatGifs = hg.ChatGifs or {}
local G = hg.ChatGifs

local cvOn = CreateClientConVar("zchat_gifs", "1", true, false, "Show GIFs that people link in the chat", 0, 1)
local cvServer = GetConVar("hg_chat_gifs")

local MOST = 4 -- playing at the same time
local URL = "https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+"

local function On()
	cvServer = cvServer or GetConVar("hg_chat_gifs")
	return cvOn:GetBool() and (not cvServer or cvServer:GetBool())
end

local function Under(host, name) return host == name or string.sub(host, -#name - 1) == "." .. name end

-- "file" a picture to load as it is, "page" a page to look for one in, "ask" somewhere else
local function Kind(url)
	local host, path = string.match(url, "^https?://([^/%?#:]+)([^%?#]*)")
	if not host then return end
	host = string.lower(host)
	local ext = string.lower(string.match(path, "%.(%w+)$") or "")
	local picture = ext == "gif" or ext == "webp"
	if Under(host, "tenor.com") then
		if picture then return "file", url, host end
		if string.find(path, "/view/", 1, true) then return "page", url, host end
	elseif Under(host, "giphy.com") then
		if picture then return "file", url, host end
		local id = string.match(path, "^/gifs/.-([%w]+)/?$") or string.match(path, "^/media/.-([%w]+)/")
		if id then return "file", "https://i.giphy.com/media/" .. id .. "/giphy.gif", host end
	elseif Under(host, "klipy.com") then
		if picture then return "file", url, host end
		if #path > 2 then return "page", url, host end
	elseif Under(host, "imgur.com") then
		local id = string.match(path, "^/([%w]+)%.?%w*$")
		if id and (#id == 7 or #id == 5) and (picture or ext == "gifv" or ext == "mp4" or ext == "") then return "file", "https://i.imgur.com/" .. id .. ".gif", host end
	elseif Under(host, "discordapp.com") or Under(host, "discordapp.net") then
		if picture then return "file", url, host end
	elseif picture then
		return "ask", url, host
	end
end

-- takes the GIF links out of a text: what is left of it, and the first one
function G.Take(text)
	if not On() or not string.find(text, "http", 1, true) then return text end
	local got
	text = string.gsub(text, URL, function(url)
		-- (the bracket or full stop of the sentence round it)
		local tail = string.match(url, "[%)%]%.,;!%?']+$") or ""
		local clean = string.sub(url, 1, #url - #tail)
		local kind, src, host = Kind(clean)
		if not kind or got then return end
		got = { kind = kind, url = clean, src = src, host = host, born = RealTime(), grow = 0 }
		return tail == "." and "" or tail
	end)
	return got and string.Trim(text) or text, got
end
function G.In(text) return On() and select(2, G.Take(text)) ~= nil end

---------------------------------------------------------------------------
-- finding the picture of a page
---------------------------------------------------------------------------
local found = {}
local function Follow(gif)
	if found[gif.url] then gif.src, gif.kind = found[gif.url], "file" return end
	if gif.asked then return end
	gif.asked = true
	http.Fetch(gif.url, function(body, _, _, code)
		local src
		if code == 200 and #body < 4000000 then
			for tag in string.gmatch(body, "<meta[^>]+>") do
				if string.find(tag, "og:image", 1, true) then
					local at = string.match(tag, 'content="(https://[^"]+)"')
					if at and (string.find(at, "%.gif") or string.find(at, "%.webp")) then src = at break end
				end
			end
			if not src then
				src = string.match(body, "https://media%d*%.tenor%.com/[%w%-_/]+%.gif") or string.match(body, "https://static%.klipy%.com/[%w%-_/]+%.gif")
			end
		end
		src = src and string.gsub(src, "&amp;", "&") or nil
		local kind = src and string.match(src, "^" .. URL .. "$") and Kind(src)
		if kind == "file" then found[gif.url] = src gif.src, gif.kind = src, "file"
		else gif.kind = "none" end
	end, function() gif.kind = "none" end)
end

---------------------------------------------------------------------------
-- playing it
---------------------------------------------------------------------------
local live = {}

local function Stop(gif)
	if IsValid(gif.page) then gif.page:Remove() end
	gif.page = nil
	table.RemoveByValue(live, gif)
end

local function Start(gif, W, H)
	while #live >= MOST do Stop(live[1]) end
	live[#live + 1] = gif
	local page = vgui.Create("DHTML")
	gif.page, gif.since = page, RealTime()
	page:SetSize(W, H)
	page:SetPos(0, 0)
	page:SetPaintedManually(true)
	page:SetMouseInputEnabled(false)
	page:SetKeyboardInputEnabled(false)
	page:AddFunction("fracgif", "size", function(w, h)
		w, h = tonumber(w), tonumber(h)
		if not w or not h or w < 1 or h < 1 then return end
		gif.w, gif.h, gif.ready = math.floor(w), math.floor(h), true
	end)
	page:AddFunction("fracgif", "bad", function() gif.kind = "none" end)
	-- (Kind and the pattern of a link let no quotes or angle brackets through)
	page:SetHTML(string.format([[<html><head><style>*{margin:0;padding:0}html,body{background:transparent;overflow:hidden}img{position:absolute;left:0;top:0;display:block}</style></head>
<body><img id="g" src="%s"><script>
var g=document.getElementById('g'),W=%d,H=%d,bad=false;g.onerror=function(){bad=true;};
var t=setInterval(function(){if(!window.fracgif)return;
if(bad&&fracgif.bad){clearInterval(t);fracgif.bad();return;}
if(g.naturalWidth>1&&fracgif.size){clearInterval(t);var k=Math.min(W/g.naturalWidth,H/g.naturalHeight,2);
var w=Math.max(1,Math.floor(g.naturalWidth*k)),h=Math.max(1,Math.floor(g.naturalHeight*k));g.style.width=w+'px';g.style.height=h+'px';fracgif.size(w,h);}},50);
</script></body></html>]], string.gsub(gif.src, "&", "&amp;"), W, H))
end

-- the ones nobody has seen for a moment
hook.Add("Think", "hg_chat_gifs", function()
	for i = #live, 1, -1 do
		local gif = live[i]
		if RealTime() - (gif.seen or 0) > 0.6 or gif.kind ~= "file" then Stop(gif) end
	end
end)

function G.Box()
	return math.floor(ScrW() * 0.3 * 0.62), math.floor(ScrH() * 0.115)
end

-- how much room it takes under the text now
function G.Tall(gif)
	local _, H = G.Box()
	local want = gif.kind == "none" and 0 or gif.ready and gif.h or gif.kind == "ask" and ScreenScale(11) or ScreenScale(13)
	want = math.min(want, H) + (want > 0 and 6 or 0)
	gif.grow = hg.Kit.To(gif.grow, want, 14)
	return math.floor(gif.grow + 0.5)
end

function G.Draw(gif, x, y, a)
	if gif.kind == "none" or a < 2 then return end
	gif.seen = RealTime()
	local K = hg.Kit
	y = y + 3
	if gif.kind == "ask" then
		local text = K.Say(gif, "GIF from " .. gif.host .. "  -  click to load it")
		draw.SimpleText(text, "zChatFontSmall", x + 9, y + 4, Color(0, 0, 0, a * 0.8))
		draw.SimpleText(text, "zChatFontSmall", x + 8, y + 3, Color(196, 190, 178, a))
		surface.SetDrawColor(222, 217, 206, a * 0.5)
		surface.DrawRect(x, y, 2, ScreenScale(8))
		return
	end
	if gif.kind == "page" then Follow(gif) end
	if gif.kind == "file" and not IsValid(gif.page) then Start(gif, G.Box()) end
	local page = gif.page
	if gif.ready and IsValid(page) then
		page:UpdateHTMLTexture()
		local mat = page:GetHTMLMaterial()
		if mat then
			gif.k = K.To(gif.k or 0, 1, 7)
			local w, h = gif.w, math.min(gif.h, math.max(gif.grow - 6, 1))
			local tw, th = mat:Width(), mat:Height()
			surface.SetDrawColor(0, 0, 0, a * 0.5)
			surface.DrawRect(x + 2, y + 2, w, h)
			surface.SetDrawColor(255, 255, 255, a * gif.k)
			surface.SetMaterial(mat)
			surface.DrawTexturedRectUV(x, y, w, h, 0, 0, w / tw, h / th)
			-- picture noise for the first moment
			if gif.k < 0.9 then K.Glitch(x, y, w, h, (1 - gif.k) * a / 255) end
			surface.SetDrawColor(255, 255, 255, a * 0.1)
			surface.DrawOutlinedRect(x, y, w, h, 1)
			return
		end
	end
	if gif.kind == "file" and RealTime() - (gif.since or RealTime()) > 25 and not gif.ready then gif.kind = "none" return end
	draw.SimpleText(K.Say(gif, "Loading GIF", 0, 0.5), "zChatFontSmall", x + 8, y + 5, Color(170, 166, 158, a * (0.6 + 0.4 * math.sin(RealTime() * 5))))
	surface.SetDrawColor(222, 217, 206, a * 0.5)
	surface.DrawRect(x, y, 2, ScreenScale(8))
end

function G.Click(gif)
	if gif.kind == "ask" then gif.kind = "file" surface.PlaySound("ui/buttonclick.wav")
	elseif gif.kind ~= "none" then gui.OpenURL(gif.url) end
end
function G.Remove(gif) Stop(gif) end