$me='nwar'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
$ErrorActionPreference='Continue'
$stat='local s="" for _,p in ipairs(player.GetAll()) do s=s.." | "..p:Nick()..": team "..p:Team().." nw "..tostring(p.NWarTeam).." alive "..tostring(p:Alive()).." god "..tostring(p.organism and p.organism.godmode).." k "..tostring(p.NWarKills).." d "..tostring(p.NWarDeaths).." wep "..#p:GetWeapons().." act "..(IsValid(p:GetActiveWeapon()) and p:GetActiveWeapon():GetClass() or "-").." pos "..tostring(p:GetPos()) end CT.Log("ST", "state", zb.ROUND_STATE, "scores", GetGlobalInt("NWar_Score0"), GetGlobalInt("NWar_Score1"), GetGlobalInt("NWar_Score2"), "goal", GetGlobalInt("NWar_Goal"), s)'
function Say($t){ "--- $t" }
function Start-Nwar { Invoke-Game sv 'for _,p in ipairs(player.GetAll()) do p:GodDisable() if p.organism then p.organism.godmode=nil end end NextRound("nwar") zb.ROUND_STATE=1 zb:EndRound() zb.END_TIME=CurTime()+0.3' 3.2 | sls 'ERR|LUA' }
$menuf='local function MENU() for _,b in ipairs({vgui.GetWorldPanel()}) do for _,c in ipairs(b:GetChildren()) do if c.Page and c.born then return c end end end end '
