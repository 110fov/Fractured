param([string]$cls='weapon_sogknife',[int]$seg=46,[string]$cam='90,120,270,20',[switch]$reload)
$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; . "$sp\boot.ps1"
if($reload){ Reload-Sv @('homigrad/sh_pullout.lua') | sls ERR; Reload-Cl @('homigrad/sh_pullout.lua') | sls ERR }
Clear-Shots 'po'; Invoke-Game sv ([IO.File]::ReadAllText("$sp\po_setup.lua")) 0.1 | sls ERR
Invoke-Game sv "CT.PO('$cls',nil,$seg)" 0 | sls ERR
Invoke-Game cl 'CT.third=nil for i=0,3 do timer.Simple(1.3+i*0.5,function() CT.Screen(string.format("po_%02d",i)) end) end' 3 | sls ERR
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR'
Invoke-Game cl "CT.third=true for i=4,7 do timer.Simple(0.05+(i-4)*0.15,function() CT.Shot(string.format('po_%02d',i),LocalPlayer(),({$cam})[i-3],95,15) end) end" 0.9 | sls ERR
Invoke-Game cl 'CT.third=nil for j=0,9 do timer.Simple(0.1+j*0.85,function() RunConsoleCommand("+use") timer.Simple(0.08,function() RunConsoleCommand("-use") end) end) end for i=8,15 do timer.Simple(0.2+(i-8)*0.85+(i%2)*0.1,function() CT.Screen(string.format("po_%02d",i)) end) end' 7 | sls ERR
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR'
gc "$gd\out_sv.txt","$gd\out_cl.txt" -Tail 60 | sls 'rror|attempt' | select -First 4
Full-Sheet 'po' "$sp\po.jpg" 470 4
Copy-Item "$sp\po.jpg" "$sp\po_$cls.jpg" -Force