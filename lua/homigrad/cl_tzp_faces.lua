-- What somebody full of TZP makes of everybody else: eyes that stand out of their heads and a stupid
-- grin. Only on the screen of who is high (hg.TZP.Self, sh_tzp.lua). The eyes are the ones of
-- hg_zoom (autorun/client/hg_zoom_eyes_cl.lua), the grin is hg.TZP.Face (weapons/weapon_tzp.lua),
-- "goofy" in hg_pain_face_cl.lua.
hg = hg or {}
hg.TZP = hg.TZP or {}
local Z = hg.TZP
local cvOn = CreateClientConVar("hg_tzp_faces", "1", true, false, "High on TZP other people get big eyes and a grin", 0, 1)

-- how much of it there is to see on this one, 0..1
function Z.Goofy(ply)
	if ply == LocalPlayer() or not cvOn:GetBool() then return 0 end
	local k = math.Clamp(((Z.Self or 0) - 0.12) / 0.4, 0, 1)
	return k * k * (3 - 2 * k)
end