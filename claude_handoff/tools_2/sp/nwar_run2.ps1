. "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\nwar_t.ps1"
if(!(Test-Lock)){ "no lock"; return }
Clear-Shots 'ny'
$who='local s="" for _,p in ipairs(player.GetAll()) do s=s.." | "..p:Nick()..": t"..p:Team().." nw"..tostring(p.NWarTeam).." al "..tostring(p:Alive()).." k"..tostring(p.NWarKills).." d"..tostring(p.NWarDeaths).." w"..#p:GetWeapons() end CT.Log("ST",zb.ROUND_STATE,GetGlobalInt("NWar_Score0"),GetGlobalInt("NWar_Score1"),GetGlobalInt("NWar_Score2"),s) '
Invoke-Game cl 'for _,p in ipairs(vgui.GetWorldPanel():GetChildren()) do p:SetVisible(false) end gui.EnableScreenClicker(false)' 0.3 | sls ERR
Say 'start'; Start-Nwar
Invoke-Game cl 'net.Start("nwar_pickteam") net.WriteUInt(1,2) net.SendToServer()' 0.8 | sls ERR
Invoke-Game cl ($menuf + 'local m=MENU() CT.Log("menu",m) if m then m:Page("loadout") end') 1.5
Invoke-Game cl 'CT.Screen("ny_1load") net.Start("nwar_ready") net.SendToServer()' 5
Invoke-Game cl 'CT.Screen("ny_2go")' 0.4 | sls ERR
Say 'a bot joins late, one leaves, one is really unconscious'
Invoke-Game sv 'RunConsoleCommand("bot") local b=CT.Bot(2) CT.Log("kick",b:Nick()) b:Kick("test") local d=CT.Bot(1) CT.db=d d.organism.godmode=nil d.organism.unconUntil=CurTime()+60 CT.dt=CurTime() d.NWarLastAttacker=CT.Host() d.NWarLastHit=CurTime() d.NWarLastWeapon="UZI" hook.Add("PlayerDeath","ctd",function(p) if p==d then CT.Log("DOWN DIED after",CurTime()-CT.dt) end end)' 5
Invoke-Game sv $who 0.2
Invoke-Game sv 'local h=CT.Host() local b=CT.Bot(2) h.organism.godmode=nil h.NWarLastAttacker=b h.NWarLastWeapon="AKM" h.NWarLastHit=CurTime() h:Kill()' 1.2 | sls ERR
Invoke-Game cl 'CT.Screen("ny_3dead1")' 1.8 | sls ERR
Invoke-Game cl 'CT.Screen("ny_4dead2")' 3.2 | sls ERR
Invoke-Game cl 'CT.Screen("ny_5back") net.Start("nwar_pickteam") net.WriteUInt(0,2) net.SendToServer()' 0.8 | sls ERR
Invoke-Game cl 'CT.Screen("ny_6note")' 3 | sls ERR
Invoke-Game sv ($who + ' CT.Log("down",CT.db:Alive(),CT.db.organism.otrub) CT.Log("next",CT.Host().NWarNext)') 0.2
Say 'time runs out with a tie'
Invoke-Game sv 'SetGlobalInt("NWar_Score0",3) SetGlobalInt("NWar_Score1",3) hg.UpdateRoundTime(420,CurTime()-425,CurTime()-425)' 8 | sls ERR
Invoke-Game cl 'CT.Screen("ny_7end")' 0.6 | sls ERR
Invoke-Game sv 'CT.Log("END",zb.ROUND_STATE,"next",zb.nextround) NextRound("dm") zb.END_TIME=CurTime()+0.2' 4 | sls 'END|ERR'
Invoke-Game sv ('CT.Log("after",zb.CROUND,CT.Host().NWarTeam,CT.Host().organism.godmode,GetGlobalFloat("NWar_PickUntil"))') 0.2
Get-Errors
$o=gc "$gd\out_sv.txt"; $i=($o | sls 'sv_nwar.lua:461' | select -First 1).LineNumber; if($i){ $o[([Math]::Max(0,$i-14))..($i-1)] | % { $_.Substring(0,[Math]::Min(200,$_.Length)) } }
Full-Sheet 'ny' "$sp\nwar_c.jpg" 600 2 | Out-Null
Leave-Game
