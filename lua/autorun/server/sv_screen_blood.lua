-- ============================================================================
-- Screen blood: server compatibility
--
-- Screen blood is driven entirely by the client-side ZCBlood particle code:
-- a droplet must be falling onto the local player's face/head before it draws.
-- There are no proximity broadcasts and no self-vomit/neck-slash shortcuts.
-- ============================================================================

util.AddNetworkString("HG_BloodScreen")

for _, f in ipairs(file.Find("materials/screendamage/*.png", "GAME") or {}) do
    resource.AddFile("materials/screendamage/" .. f)
end

-- Kept as a compatibility API for external addons. Nothing in Fractured calls
-- this for ordinary damage; the client contact check is the only normal path.
function hg.SendBloodScreen(ply, severity)
    if not IsValid(ply) or not ply:IsPlayer() then return end
    severity = math.Clamp(tonumber(severity) or 0.5, 0, 1)
    net.Start("HG_BloodScreen")
        net.WriteUInt(math.floor(severity * 255 + 0.5), 8)
    net.Send(ply)
end

-- The standalone Screen Blood Remaster workshop addon hooks these same events
-- and sends "DamageScreen"; its client then draws the old full-screen splatter
-- DPanels. We use the same supplied textures with the curated shot/droplet draw,
-- so remove the duplicate server hooks after all addons have loaded.
local function DisableLegacyScreenBlood()
	hook.Remove("PlayerHurt", "screendmg")
	hook.Remove("EntityTakeDamage", "BloodScreenNPC")
end

hook.Add("InitPostEntity", "HG_DisableLegacyScreenBlood", DisableLegacyScreenBlood)
timer.Simple(1, DisableLegacyScreenBlood)
