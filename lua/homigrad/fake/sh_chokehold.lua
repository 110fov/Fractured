-- The chokehold, both sides: the holder stays down on their haunches (a brawler who
-- took someone standing stays up) and can only drag the body slowly along
-- (fake/sv_chokehold.lua has the rest).

local function Holding(ply)
	local wep = ply:GetActiveWeapon()
	return IsValid(wep) and wep.GetIsChoking ~= nil and wep:GetIsChoking()
end

hook.Add("StartCommand", "hg_chokehold", function(ply, cmd)
	if not Holding(ply) then return end
	local down = ply:GetNWBool("ChokeStand", false) and 0 or IN_DUCK
	cmd:SetButtons(bit.band(bit.bor(cmd:GetButtons(), down), bit.bnot(IN_SPEED)))
end)

hook.Add("HG_MovementCalc_2", "hg_chokehold", function(mul, ply)
	if IsValid(ply) and Holding(ply) then mul[1] = mul[1] * 0.45 end
end)