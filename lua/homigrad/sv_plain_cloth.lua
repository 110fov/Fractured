-- Clothes in one colour for modes with teams (Beatdown, Lunatic Invasion).
-- The "normal" clothes for men are a plain texture that takes no player colour (the
-- ones for women do), so men get the game's own sheet that does, in the same slots.
local PLAIN = "models/humans/male/group01/normal"
local TINTED = "models/humans/male/group01/players_sheet"
hg = hg or {}
function hg.PlainCloth(ply)
	if not IsValid(ply) then return end
	for i = 0, #ply:GetMaterials() - 1 do
		if string.lower(ply:GetSubMaterial(i) or "") == PLAIN then ply:SetSubMaterial(i, TINTED) end
	end
end