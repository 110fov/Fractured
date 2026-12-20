MODE.name = "gwars"
local MODE = MODE

local playstart
local ended

local MusicVolume = GetConVar("snd_musicvolume")

net.Receive("gwars_start", function()
	if IsValid(GWARS_IntroStation) then GWARS_IntroStation:Stop() end
	sound.PlayFile("sound/zbattle/nigshit.mp3", "noblock", function(station)
		if IsValid(station) then
			GWARS_IntroStation = station
			station:SetVolume(0.8)
			station:Play()
		else
			surface.PlaySound("zbattle/nigshit.mp3")
		end
	end)
	zb.RemoveFade()
	playstart = true
	ended = nil

	sound.PlayFile("sound/music_themes/ghetto_loop.wav", "noblock noplay", function(station)
		if IsValid(station) then
			GWARS_LoopStation = station
			station:SetVolume(1 * MusicVolume:GetFloat())
			station:EnableLooping(true)
		end
	end)

	sound.PlayFile("sound/music_themes/ghetto_police.wav", "noblock noplay", function(station)
		if IsValid(station) then
			GWARS_LoopStation2 = station
			station:SetVolume(1 * MusicVolume:GetFloat())
			station:EnableLooping(true)
		end
	end)

	//music_themes/ghetto_loop.wav
	//music_themes/ghetto_start.wav
	
end)

local teams = {
	[0] = {
		objective = "Kill all groove mazafakas",
		name = "a Bloodz Member",
		color1 = Color(180, 0, 0),
		color2 = Color(180, 0, 0)
	},
	[1] = {
		objective = "Kill all bloodz mazafakas",
		name = "a Groove Member",
		color1 = Color(0, 180, 0),
		color2 = Color(0, 180, 0)
	},
}
local lerpsnd = 0.3
function MODE:RenderScreenspaceEffects()
	if zb.ROUND_START + 7.5 < CurTime() then return end
	local fade = math.Clamp(zb.ROUND_START + 7.5 - CurTime(), 0, 1)
	surface.SetDrawColor(0, 0, 0, 255 * fade)
	surface.DrawRect(-1, -1, ScrW() + 1, ScrH() + 1)
end

surface.CreateFont("timer_Font2", {
	font = "Bahnschrift", 
	size = ScreenScale(12), 
	extended = true, 
	weight = 650,
	antialias = true,
	italic = false
})

local function GWFonts()
	local face = (hg.settingsUI and hg.settingsUI.FontFace) or "Georgia"
	local function mk(name, size, weight, italic)
		surface.CreateFont(name, { font = face, size = math.max(12, math.floor(size * ScrH() / 1080)), weight = weight or 400, italic = italic, antialias = true, extended = true })
	end
	mk("FracGW_Title", 120, 800, true)
	mk("FracGW_Role", 76, 700, true)
	mk("FracGW_Body", 28, 400)
	mk("FracGW_Small", 24, 400, true)
end
GWFonts()
hook.Add("OnScreenSizeChanged", "FracGW_Fonts", GWFonts)

-- the intro song plays through a channel so the text can follow its kick drum
local fftBuf = {}
local beatEnv = 0
function GWARS_Beat()
	local st = GWARS_IntroStation
	local target = 0
	if IsValid(st) and st:GetState() == GMOD_CHANNEL_PLAYING then
		local n = st:FFT(fftBuf, FFT_512)
		if n and n > 4 then
			local bass = 0
			for i = 2, 5 do bass = bass + (fftBuf[i] or 0) end
			-- track a slow average so quiet and loud parts both bounce
			GWARS_BassAvg = Lerp(FrameTime() * 1.5, GWARS_BassAvg or bass, bass)
			target = math.Clamp((bass - GWARS_BassAvg * 0.9) / math.max(GWARS_BassAvg, 0.02) * 1.6, 0, 1)
		end
	end
	-- snap up on a hit, fall off smoothly
	if target > beatEnv then beatEnv = target else beatEnv = math.max(beatEnv - FrameTime() * 3.5, 0) end
	return beatEnv
end

function MODE:HUDPaint()
	//if !lply.organism or !lply.organism.fear then return end

	local timeBeforeSWAT = (zb.ROUND_START - CurTime() + 120)
	-- Always show the SWAT timer unless the player is unconscious
	local isUnconscious = lply.organism and (lply.organism.otrub or lply.organism.shock and lply.organism.shock >= 1)
	if zb.ROUND_START + 10.5 < CurTime() and not isUnconscious then
		surface.SetFont("timer_Font2")
		surface.SetDrawColor(255, 255, 255, 255)
		local w2, h2 = surface.GetTextSize("11:11:11 time left before SWAT arrives!")
		if timeBeforeSWAT > 0 then
			local time = string.FormattedTime(timeBeforeSWAT, "%02i:%02i:%02i")
			local text = "00:00:00"
			local w, h = surface.GetTextSize(text)
			surface.SetTextPos(sw * 0.5 - w2 / 2, sh * 0.05)
			surface.DrawText(time)
			surface.SetTextPos(sw * 0.5 - w2 / 2 + w, sh * 0.05)
			surface.DrawText("time left before SWAT arrives!")
		else
			local w, h = surface.GetTextSize("SWAT has arrived!")
			surface.SetTextPos(sw * 0.5 - w / 2, sh * 0.05)
			surface.DrawText("SWAT has arrived!")
		end
	end

	if zb.ROUND_START + 8 < CurTime() then
		if playstart then
			sound.PlayFile("sound/music_themes/ghetto_start.wav", "noblock noplay", function(station)
				if IsValid(station) then
					station:SetVolume(0.3 * MusicVolume:GetFloat())
					station:Play()
				end
			end)

			playstart = nil
		end

		lerpsnd = LerpFT(0.01, lerpsnd, !ended and (lply:Alive() and lply.organism and !lply.organism.otrub and lply.organism.fear and math.Clamp(lply.organism.fear + 0.3 + (timeBeforeSWAT <= 0 and 2 or 0), 0, 1) or 0.3) or 0)
		
		if zb.ROUND_START + 12 < CurTime() then
			if IsValid(GWARS_LoopStation) then
				GWARS_LoopStation:SetVolume(lerpsnd * MusicVolume:GetFloat())
				GWARS_LoopStation:Play()
				
				if IsValid(GWARS_LoopStation2) then
					GWARS_LoopStation2:SetVolume(0)
					GWARS_LoopStation2:Play()
				end
			end
		end

		if IsValid(GWARS_LoopStation) and GWARS_LoopStation:GetState() == GMOD_CHANNEL_PLAYING then
			GWARS_LoopStation:SetVolume(lerpsnd * MusicVolume:GetFloat())
		end
	
		if timeBeforeSWAT <= 0 then
			if IsValid(GWARS_LoopStation2) then
				GWARS_LoopStation2:SetVolume(lerpsnd * MusicVolume:GetFloat())
			end
			
			if IsValid(GWARS_LoopStation) then
				GWARS_LoopStation:SetVolume(0)
			end
		end
	end

	if zb.ROUND_START + 8.5 < CurTime() then return end

	if not lply:Alive() then return end
	zb.RemoveFade()
	local fade = math.Clamp(zb.ROUND_START + 8 - CurTime(), 0, 1)
	local t = CurTime() - zb.ROUND_START
	local team_ = lply:Team()
	if not teams[team_] then return end

	-- beat from the intro song's low end
	local beat = GWARS_Beat()

	local function Ease(x) x = math.Clamp(x, 0, 1) return 1 - (1 - x) ^ 3 end
	local function Pop(x) -- overshoots then settles, for the text dropping in
		x = math.Clamp(x, 0, 1)
		return 1 + 2.7 * (x - 1) ^ 3 + 1.7 * (x - 1) ^ 2
	end

	-- draws centred text scaled / rotated around its own middle
	local function Bounce(text, font, x, y, col, scale, rot)
		local m = Matrix()
		m:Translate(Vector(x, y, 0))
		m:Rotate(Angle(0, rot or 0, 0))
		m:Scale(Vector(scale, scale, 1))
		-- text is drawn around the matrix origin (negative local x / y for
		-- centred text); with clipping on, GMod clips by the untransformed
		-- position and cut off the left and top half of every line
		local oldClip = DisableClipping(true)
		cam.PushModelMatrix(m, true)
			draw.SimpleText(text, font, 3, 4, Color(0, 0, 0, col.a * 0.7), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(text, font, 0, 0, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		cam.PopModelMatrix()
		DisableClipping(oldClip)
	end

	local wob = math.sin(RealTime() * 2.2)

	-- title: drops in, then pumps with the kick and leans a little side to side
	local inK = Pop((t - 0.2) / 0.6)
	if t > 0.2 then
		Bounce("GANG WARS", "FracGW_Title", sw * 0.5, sh * 0.13, Color(245, 245, 245, 255 * fade), inK * (1 + beat * 0.12), wob * 2 + beat * 3 * (math.floor(RealTime() * 2) % 2 == 0 and 1 or -1))
	end

	-- beat bars down both edges
	if beat > 0.05 then
		local bw = sw * 0.012 * beat
		surface.SetDrawColor(255, 255, 255, 60 * beat * fade)
		surface.DrawRect(0, 0, bw, sh)
		surface.DrawRect(sw - bw, 0, bw, sh)
	end

	local Rolename = teams[team_].name
	local rc = teams[team_].color1
	local roleK = Ease((t - 0.9) / 0.5)
	if roleK > 0 then
		local hop = beat * ScreenScale(5)
		Bounce("you are", "FracGW_Small", sw * 0.5, sh * 0.5 - ScreenScale(26) - hop * 0.5, Color(200, 200, 200, 255 * fade * roleK), 1, 0)
		Bounce(string.upper(Rolename), "FracGW_Role", sw * 0.5, sh * 0.5 - hop, Color(rc.r, rc.g, rc.b, 255 * fade * roleK), (0.7 + 0.3 * roleK) * (1 + beat * 0.07), -wob * 1.5)
	end

	local objK = Ease((t - 1.6) / 0.6)
	if objK > 0 then
		Bounce(teams[team_].objective, "FracGW_Body", sw * 0.5, sh * 0.9 + (1 - objK) * 20, Color(235, 235, 235, 255 * fade * objK), 1 + beat * 0.03, 0)
	end

	if hg.PluvTown.Active then
		surface.SetMaterial(hg.PluvTown.PluvMadness)
		surface.SetDrawColor(255, 255, 255, math.random(175, 255) * fade / 2)
		surface.DrawTexturedRect(sw * 0.25, sh * 0.44 - ScreenScale(15), sw / 2, ScreenScale(30))

		draw.SimpleText("SOMEWHERE IN PLUVTOWN", "ZB_ScrappersLarge", sw / 2, sh * 0.44 - ScreenScale(2), Color(0, 0, 0, 255 * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

local CreateEndMenu
net.Receive("gwars_roundend", function()
	ended = true
	CreateEndMenu()
end)

local colGray = Color(85, 85, 85, 255)
local colRed = Color(130, 10, 10)
local colRedUp = Color(160, 30, 30)
local colBlue = Color(10, 10, 160)
local colBlueUp = Color(40, 40, 160)
local col = Color(255, 255, 255, 255)
local colSpect1 = Color(75, 75, 75, 255)
local colSpect2 = Color(255, 255, 255)
local colorBG = Color(55, 55, 55, 255)
local colorBGBlacky = Color(40, 40, 40, 255)
local blurMat = Material("pp/blurscreen")
local Dynamic = 0
BlurBackground = BlurBackground or hg.DrawBlur

if IsValid(hmcdEndMenu) then
	hmcdEndMenu:Remove()
	hmcdEndMenu = nil
end

CreateEndMenu = function()
	if IsValid(hmcdEndMenu) and hmcdEndMenu ~= hg.FracRoundEndPanel then
		hmcdEndMenu:Remove()
		hmcdEndMenu = nil
	end

	Dynamic = 0
	-- FracRoundEnd: the card screen (lua/homigrad/roundend) replaces this menu
	if hg.OpenRoundEndScreen then return end
	hmcdEndMenu = vgui.Create("ZFrame")
	surface.PlaySound("ambient/alarms/warningbell1.wav")
	local sizeX, sizeY = ScrW() / 2.5, ScrH() / 1.2
	local posX, posY = ScrW() / 1.3 - sizeX / 2, ScrH() / 2 - sizeY / 2
	hmcdEndMenu:SetPos(posX, posY)
	hmcdEndMenu:SetSize(sizeX, sizeY)
	--hmcdEndMenu:SetBackgroundColor(colGray)
	hmcdEndMenu:MakePopup()
	hmcdEndMenu:SetKeyboardInputEnabled(false)
	hmcdEndMenu:ShowCloseButton(false)
	local closebutton = vgui.Create("DButton", hmcdEndMenu)
	closebutton:SetPos(5, 5)
	closebutton:SetSize(ScrW() / 20, ScrH() / 30)
	closebutton:SetText("")
	closebutton.DoClick = function()
		if IsValid(hmcdEndMenu) then
			hmcdEndMenu:Close()
			hmcdEndMenu = nil
		end
	end

	closebutton.Paint = function(self, w, h)
		surface.SetDrawColor(122, 122, 122, 255)
		surface.DrawOutlinedRect(0, 0, w, h, 2.5)
		surface.SetFont("ZB_InterfaceMedium")
		surface.SetTextColor(col.r, col.g, col.b, col.a)
		local lengthX, lengthY = surface.GetTextSize("Close")
		surface.SetTextPos(lengthX - lengthX / 1.1, 4)
		surface.DrawText("Close")
	end

	hmcdEndMenu.Paint = function(self, w, h)
		BlurBackground(self)
		surface.SetFont("ZB_InterfaceMediumLarge")
		surface.SetTextColor(col.r, col.g, col.b, col.a)
		local lengthX, lengthY = surface.GetTextSize("Players:")
		surface.SetTextPos(w / 2 - lengthX / 2, 20)
		surface.DrawText("Players:")
		surface.SetDrawColor(255, 0, 0, 128)
		surface.DrawOutlinedRect(0, 0, w, h, 2.5)
	end

	-- PLAYERS
	local DScrollPanel = vgui.Create("DScrollPanel", hmcdEndMenu)
	DScrollPanel:SetPos(10, 80)
	DScrollPanel:SetSize(sizeX - 20, sizeY - 90)
	function DScrollPanel:Paint(w, h)
		BlurBackground(self)
		surface.SetDrawColor(255, 0, 0, 128)
		surface.DrawOutlinedRect(0, 0, w, h, 2.5)
	end

	for i, ply in player.Iterator() do
		if ply:Team() == TEAM_SPECTATOR then continue end
		local but = vgui.Create("DButton", DScrollPanel)
		but:SetSize(100, 50)
		but:Dock(TOP)
		but:DockMargin(8, 6, 8, -1)
		but:SetText("")
		but.Paint = function(self, w, h)
			local col1 = (ply:Alive() and colRed) or colGray
			local col2 = (ply:Alive() and colRedUp) or colSpect1
			surface.SetDrawColor(col1.r, col1.g, col1.b, col1.a)
			surface.DrawRect(0, 0, w, h)
			surface.SetDrawColor(col2.r, col2.g, col2.b, col2.a)
			surface.DrawRect(0, h / 2, w, h / 2)
			local col = ply:GetPlayerColor():ToColor()
			surface.SetFont("ZB_InterfaceMediumLarge")
			local lengthX, lengthY = surface.GetTextSize(ply:GetPlayerName() or "He quited...")
			surface.SetTextColor(0, 0, 0, 255)
			surface.SetTextPos(w / 2 + 1, h / 2 - lengthY / 2 + 1)
			surface.DrawText(ply:GetPlayerName() or "He quited...")
			surface.SetTextColor(col.r, col.g, col.b, col.a)
			surface.SetTextPos(w / 2, h / 2 - lengthY / 2)
			surface.DrawText(ply:GetPlayerName() or "He quited...")
			local col = colSpect2
			surface.SetFont("ZB_InterfaceMediumLarge")
			surface.SetTextColor(col.r, col.g, col.b, col.a)
			local lengthX, lengthY = surface.GetTextSize(ply:GetPlayerName() or "He quited...")
			surface.SetTextPos(15, h / 2 - lengthY / 2)
			surface.DrawText((ply:Name() .. (not ply:Alive() and " - died" or "")) or "He quited...")
			surface.SetFont("ZB_InterfaceMediumLarge")
			surface.SetTextColor(col.r, col.g, col.b, col.a)
			local lengthX, lengthY = surface.GetTextSize(ply:Frags() or "He quited...")
			surface.SetTextPos(w - lengthX - 15, h / 2 - lengthY / 2)
			surface.DrawText(ply:Frags() or "He quited...")
		end

		function but:DoClick()
			if ply:IsBot() then
				chat.AddText(Color(255, 0, 0), "no, you can't")
				return
			end

			gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64())
		end

		DScrollPanel:AddItem(but)
	end
	return true
end

function MODE:RoundStart()
	if IsValid(hmcdEndMenu) then
		hmcdEndMenu:Remove()
		hmcdEndMenu = nil
	end
end