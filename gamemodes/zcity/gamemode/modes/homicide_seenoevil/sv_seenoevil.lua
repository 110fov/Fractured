local MODE = MODE

-- ============================================================================
-- One shared look per round
-- ============================================================================

local shared -- the round's appearance (rolled on first use, cleared before every round)

local function SharedLook()
	if shared then return shared end
	local app = hg.Appearance.GetRandomAppearance()
	app.AColor = Color(255, 255, 255)
	app.AAttachments = {}
	app.ABodygroups = {}
	shared = app
	return shared
end

local function Dress(ply)
	if not IsValid(ply) or not hg.Appearance or not hg.Appearance.ForceApplyAppearance then return end
	-- each player gets a copy: ForceApplyAppearance stores it as CurAppearance
	hg.Appearance.ForceApplyAppearance(ply, table.Copy(SharedLook()))
end

MODE.SNE_Dress = Dress
-- SpawnPlayers runs on the base mode's table
if zb.modes and zb.modes.hmcd then zb.modes.hmcd.SNE_Dress = Dress end

hook.Add("ZB_PreRoundStart", "HMCD_SNE_Reset", function() shared = nil end)

local function Active()
	return MODE.Type == "seenoevil" and zb.ROUND_STATE == 1
end

-- mid-round respawns get the same look (not on getting up from a fake: that restores it)
hook.Add("PlayerSpawn", "HMCD_SNE_Respawn", function(ply)
	if MODE.Type ~= "seenoevil" or OverrideSpawn or ply.hg_fake_exiting then return end
	timer.Simple(0.1, function()
		if IsValid(ply) and ply:Alive() and MODE.Type == "seenoevil" then Dress(ply) end
	end)
end)

-- ============================================================================
-- No voice or text chat for the living (the dead can still talk to the dead)
-- ============================================================================

-- ChatLogic (sv_comunication.lua) asks this for both text chat and voice
hook.Add("CanListenOthers", "HMCD_SNE_Silence", function(speaker, listener)
	if Active() and IsValid(speaker) and speaker:IsPlayer() and speaker:Alive() then
		return false
	end
end)

-- also drop the text itself (chat commands still run: they read the raw text)
hook.Add("HG_PlayerSay", "HMCD_SNE_Silence", function(ply, txtTbl)
	if not Active() or not ply:Alive() then return end
	txtTbl[1] = ""
	if (ply.hgSNENotified or 0) < CurTime() then
		ply.hgSNENotified = CurTime() + 5
		ply:ChatPrint("Nobody can hear you this round.")
	end
end)

-- console test (admin / listen host): re-roll the shared look and dress every living player
concommand.Add("seenoevil_test", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	shared = nil
	local look = SharedLook()
	for _, p in player.Iterator() do
		if p:Alive() then Dress(p) end
	end
	local msg = "[seenoevil] look: " .. tostring(look.AModel) .. " / " .. tostring(look.AName) .. ", round active: " .. tostring(Active())
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)
