local MODE = MODE

zb = zb or {}
zb.Points = zb.Points or {}

-- the slasher outruns everybody (sv_slasher.lua: Harden)
hook.Add("HG_MovementCalc_2", "slasher_speed", function(mul, ply)
    if IsValid(ply) and ply:GetNWBool("hgSteady", false) then mul[1] = mul[1] * 1.15 end
end)

