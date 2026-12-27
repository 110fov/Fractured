-- Who wears a body cam: police (and SWAT) in Homicide and everything that is made from it, nobody
-- else. The picture: cl_gopro.lua. hg_police_bodycam 0 takes them off again
local cv = CreateConVar("hg_police_bodycam", "1", { FCVAR_ARCHIVE, FCVAR_NOTIFY }, "Police in the Homicide modes see through their body cam", 0, 1)
local WEARS = { police = true, swat = true }

local function Homicide()
	local r = CurrentRound and CurrentRound()
	return istable(r) and (r.name == "hmcd" or r.base == "hmcd")
end

local function Check(ply, here)
	if not IsValid(ply) then return end
	local on = here and ply:Alive() and WEARS[ply.PlayerClassName or ""] or false
	if ply:GetNWBool("hgBodyCam", false) ~= on then ply:SetNWBool("hgBodyCam", on) end
end

timer.Create("hg_bodycam", 0.5, 0, function()
	local here = cv:GetBool() and Homicide()
	for _, ply in player.Iterator() do Check(ply, here) end
end)