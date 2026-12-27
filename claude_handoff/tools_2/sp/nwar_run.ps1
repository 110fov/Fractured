. "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\nwar_t.ps1"
if(!(Test-Lock)){ "no lock"; return }
Clear-Shots 'nw'
Say 'start'; Start-Nwar
Invoke-Game cl 'CT.Screen("nw_01team")' 0.8 | sls 'ERR'
Invoke-Game sv ($stat + ' for t=0,2 do CT.Log("BASE",t,zb.modes.nwar.BlockBase[t],#zb.modes.nwar.BlockSpots[t]) end CT.Log("dist",zb.modes.nwar.BlockBase[0]:Distance(zb.modes.nwar.BlockBase[1]),zb.modes.nwar.BlockBase[1]:Distance(zb.modes.nwar.BlockBase[2]),zb.modes.nwar.BlockBase[0]:Distance(zb.modes.nwar.BlockBase[2]))') 0.3
Say 'choose blue, loadout'
Invoke-Game cl ($menuf + 'net.Start("nwar_pickteam") net.WriteUInt(1,2) net.SendToServer() local m=MENU() CT.Log("menu",m) if m then m:Page("loadout") end') 1.6
Invoke-Game cl 'CT.Screen("nw_02load")' 0.6 | sls 'ERR'
Invoke-Game cl ('RunConsoleCommand("hg_nwar_loadout","weapon_uzi,weapon_deagle,weapon_hg_katana,weapon_hg_molotov_tpik") net.Start("nwar_loadout") net.WriteUInt(3,5) net.WriteUInt(6,5) net.WriteUInt(2,5) net.WriteUInt(3,5) net.SendToServer()') 0.8
Invoke-Game sv ($stat + ' for _,w in ipairs(CT.Host():GetWeapons()) do CT.Log("W",w:GetClass()) end') 0.2
Invoke-Game cl 'net.Start("nwar_ready") net.SendToServer()' 5.2
Invoke-Game cl 'CT.Screen("nw_03go")' 0.6 | sls 'ERR'
Invoke-Game sv ($stat) 0.2
Say 'kill the bots'
Invoke-Game sv 'local h=CT.Host() for i=1,2 do local b=CT.Bot(i) b.NWarLastAttacker=h b.NWarLastWeapon="UZI" b.NWarLastHit=CurTime() b:Kill() end' 0.8 | sls 'ERR|LUA'
Invoke-Game cl 'CT.Screen("nw_04hud")' 0.5 | sls 'ERR'
Invoke-Game sv ($stat) 0.2
Say 'bots back after 5 s; then host dies'
Invoke-Game sv ($stat) 5
Invoke-Game sv ($stat + ' local h=CT.Host() local b=CT.Bot(1) h.organism.godmode=nil h.NWarLastAttacker=b h.NWarLastWeapon="AKM" h.NWarLastHit=CurTime() h:Kill()') 1.8
Invoke-Game cl 'CT.Screen("nw_05dead")' 0.5 | sls 'ERR'
Invoke-Game cl 'net.Start("nwar_pickteam") net.WriteUInt(2,2) net.SendToServer()' 3.8
Invoke-Game cl 'CT.Screen("nw_06back")' 0.6 | sls 'ERR'
Invoke-Game sv ($stat) 0.2
Get-Errors
Full-Sheet 'nw' "$sp\nwar_a.jpg" 640 2 | Out-Null

