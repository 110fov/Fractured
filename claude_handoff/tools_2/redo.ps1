. 'C:\Users\Dante\AppData\Local\Temp\claude\s\635335860616\scratchpad\t.ps1'; $my2='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
$d='gamemodes\zcity\gamemode\modes\beatdown'
Go "$d\cl_beatdown_cam.lua" {
Sub-F '			-- up, right up to you - and thrown back when it goes off
' '			-- up, right up to you - and thrown back when it goes off
			local way = math.random(2) == 1 and 1 or -1
			local at
'
Sub-F '			local ch, fury = hg.BeatdownCharge(p), p:GetNWFloat("bd_fury", 0) - CurTime()' '			local ch, fury = hg.BeatdownCharge(p), p:GetNWFloat("bd_fury", 0) - CurTime()
				-- the fist goes into the ground
				if ch and ch >= STRIKE and ch < STRIKE + 0.4 and p.bdStruck ~= p:GetNWFloat("bd_charge", 0) then
					p.bdStruck = p:GetNWFloat("bd_charge", 0)
					local f = Angle(0, p:EyeAngles().y, 0)
					local at = p:GetPos() + f:Forward() * 17 + f:Right() * 4
					local fx = EffectData()
					fx:SetOrigin(at)
					util.Effect("hg_supply_land", fx)
					util.Decal("Impact.Concrete", at + UP * 8, at - UP * 12, p)
					sound.Play("physics/concrete/boulder_impact_hard" .. math.random(1, 4) .. ".wav", at, 82, 92, 0.8)
					util.ScreenShake(at, 9, 26, 0.5, 500)
				end'
Sub-F 'local em
local nextAura = 0' 'local em
local STRIKE = 1.70
local nextAura = 0'
Sub-F 'local STRIKE = 1.70 -- the fist on the ground
' ''
}
