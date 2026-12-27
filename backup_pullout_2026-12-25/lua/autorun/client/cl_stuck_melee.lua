-- Client half of the stuck-melee pull minigame.
-- The server owns the press count and the 10% release roll; this file only
-- draws the same style of forced [E] prompt as the Overstimulated resist
-- minigame, sends one press per key press, and plays the pull sounds in 3D.

-- Off by default. The player must run `pullout_enabled 1` in their console to
-- enable the stuck-weapon pull-out minigame for themselves.
local cvPulloutEnabled = CreateClientConVar("pullout_enabled", "0", true, false,
	"Enable the stuck-weapon pull-out minigame.", 0, 1)

local function SyncPulloutEnabled()
	if not cvPulloutEnabled or not IsValid(LocalPlayer()) then return end
	net.Start("HG_PulloutEnabled")
	net.WriteBool(cvPulloutEnabled:GetBool())
	net.SendToServer()
end

if cvars and cvars.AddChangeCallback then
	cvars.AddChangeCallback("pullout_enabled", function()
		SyncPulloutEnabled()
	end, "HG_PulloutEnabledSync")
end

hook.Add("InitPostEntity", "HG_PulloutEnabledSync", SyncPulloutEnabled)
hook.Add("PlayerSpawn", "HG_PulloutEnabledSync", function(ply)
	if ply == LocalPlayer() then SyncPulloutEnabled() end
end)
timer.Simple(1, SyncPulloutEnabled)

local active = false
local activeUntil = 0
local targetVictim = NULL
local weaponName = ""
local pulse = 0
local nextPress = 0

local resultText = ""
local resultColor = Color(255, 255, 255)
local resultUntil = 0

surface.CreateFont("HG_StuckMelee_Pull", {
	font = "Arial",
	size = 34,
	weight = 900,
	antialias = true,
})

surface.CreateFont("HG_StuckMelee_Small", {
	font = "Arial",
	size = 16,
	weight = 700,
	antialias = true,
})

local function PlayPullSound(path, pos)
	if not isstring(path) or path == "" then return end

	local ok = pcall(sound.PlayFile, "sound/" .. path, "noblock", function(channel, err)
		if not IsValid(channel) or err then
			-- WAV fallback for clients that cannot decode the ogg files.
			if string.EndsWith(path, ".wav") then surface.PlaySound(path) end
			return
		end

		channel:SetVolume(0.72)
		pcall(function()
			channel:Set3DEnabled(true)
			channel:SetPos(pos)
			channel:Set3DFadeDistance(80, 1400)
		end)
		channel:Play()
	end)

	if not ok and string.EndsWith(path, ".wav") then
		surface.PlaySound(path)
	end
end

net.Receive("HG_StuckMeleeMinigame", function()
	active = net.ReadBool()

	if active then
		local duration = net.ReadFloat()
		targetVictim = net.ReadEntity()
		weaponName = net.ReadString()
		activeUntil = CurTime() + duration
		pulse = 0
		nextPress = 0
		resultText = ""
		resultUntil = 0
		return
	end

	local code = net.ReadUInt(2)
	active = false
	pulse = 0

	if code == 1 then
		resultText = "PULLED FREE"
		resultColor = Color(255, 70, 70)
		resultUntil = CurTime() + 1.6
	elseif code == 2 then
		resultText = "IT WON'T BUDGE"
		resultColor = Color(255, 180, 120)
		resultUntil = CurTime() + 1.6
	end
end)

net.Receive("HG_StuckMeleeSound", function()
	local path = net.ReadString()
	local pos = net.ReadVector()
	PlayPullSound(path, pos)
end)

local function PullIsActuallyActive(ply)
	if not IsValid(ply) or not ply.GetNWFloat then return false end
	if (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) <= CurTime() then return false end

	local target = ply.GetNWEntity and ply:GetNWEntity("HG_StuckPullTarget", NULL) or NULL
	if not IsValid(target) then return false end

	-- 55 is the server's PULL_MAX_DIST; allow a little slack for replication.
	return ply:GetPos():DistToSqr(target:WorldSpaceCenter()) <= 63 * 63
end

hook.Add("KeyPress", "HG_StuckMeleePress", function(ply, key)
	if not active or ply ~= LocalPlayer() or key ~= IN_USE then return end
	if vgui.CursorVisible() or gui.IsGameUIVisible() then return end
	if not PullIsActuallyActive(ply) then
		pulse = 0
		return
	end

	-- Match the server's 0.4 s pull rhythm; extra taps are ignored instead of
	-- producing a pulse that the server will reject.
	local now = CurTime()
	if now < nextPress then return end
	nextPress = now + 0.45

	pulse = 1
	net.Start("HG_StuckMeleePull")
	net.SendToServer()
end)

hook.Add("HUDPaint", "HG_StuckMeleeHUD", function()
	local now = CurTime()

	if resultText ~= "" and now < resultUntil then
		local sw, sh = ScrW(), ScrH()
		draw.SimpleText(resultText, "HG_StuckMelee_Pull", sw * 0.5, sh * 0.55,
			resultColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	elseif resultText ~= "" then
		resultText = ""
	end

	if not active then return end
	if now >= activeUntil or not PullIsActuallyActive(LocalPlayer()) then
		-- The server can end a pull through a path where the final net message
		-- is missed, and the start message carries the long PULL_TIME duration.
		-- Do not let that leave the prompt on screen outside the minigame.
		-- Keep the active flag until the next minigame message so a late
		-- network-var update on a genuine pull start can still show the prompt.
		pulse = 0
		return
	end

	pulse = math.Approach(pulse, 0, FrameTime() * 2.2)

	local sw, sh = ScrW(), ScrH()
	local textColor = pulse > 0.15 and Color(255, 220, 220) or Color(255, 255, 255)	draw.SimpleText("[E] PULL OUT", "HG_StuckMelee_Pull", sw * 0.5 + 2, sh * 0.62 + 2,
		Color(20, 0, 0, 220), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	draw.SimpleText("[E] PULL OUT", "HG_StuckMelee_Pull", sw * 0.5, sh * 0.62,
		textColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local sub = weaponName ~= "" and weaponName or "weapon"
	if IsValid(targetVictim) then
		if targetVictim:IsPlayer() then
			sub = targetVictim:Nick() .. "  -  " .. sub
		elseif targetVictim.GetNWString then
			sub = targetVictim:GetNWString("PlayerName", "body") .. "  -  " .. sub
		end
	end

	draw.SimpleText(sub, "HG_StuckMelee_Small", sw * 0.5, sh * 0.62 + 34,
		Color(225, 190, 190), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- The pull minigame is a stationary, crouched action. Lock movement locally so
-- prediction cannot walk the player out of it before the server corrects.
hook.Add("CreateMove", "HG_StuckMeleeMoveLock", function(cmd)
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	if (ply:GetNWFloat("HG_StuckPullUntil", 0) or 0) <= CurTime() then return end

	cmd:ClearMovement()
	cmd:RemoveKey(IN_JUMP)
	-- Swinging the weapon during the pull fights the pull pose (and can
	-- re-stab the victim). Attacks are blocked for the whole minigame; IN_USE
	-- stays live because it drives the E-press tugs.
	cmd:RemoveKey(IN_ATTACK)
	cmd:RemoveKey(IN_ATTACK2)
	cmd:SetButtons(bit.bor(cmd:GetButtons(), IN_DUCK))
end)
