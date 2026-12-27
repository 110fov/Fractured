$me='stumble'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\stumble_lib.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
try {
Boot | select -Last 3
St-Setup; Invoke-Game sv $stsv2 0.05 | sls 'ERR|COMP' | %{$_.Line}
$tm=Get-Date
function Go($t,$a,$b='',$n=10,$st=0.17,$ts=0.5,$pre='',$dist=105){ "== $t $([int]((Get-Date)-$tm).TotalSeconds)s"; St-Run $t $a $b $n $st $ts @(180,90) $dist 14 190 $pre }
Go 'k1' "CT.Hit(1,'kick',180,'chest',14,150)" "CT.Hit(2,'kick',0,'chest',14,150)"
Go 'k2' "CT.Hit(1,'kick',90,'gut',14,150)" "CT.Hit(2,'kick',-90,'chest',14,150)"
Go 'w1' "CT.Hit(1,'bullet',180,'shoulderL',28,30)" "CT.Hit(2,'bullet',180,'legR',28,20)"
Go 'w2' "CT.Hit(1,'bullet',180,'gut',30,30)" "CT.Hit(2,'sharp',180,'armR',28,20)"
Go 'r1' "for i=0,4 do timer.Simple(i*0.45,function() if IsValid(CT.Bot(1)) and CT.Bot(1):Alive() then CT.Hit(1,'club',i%2==0 and 180 or 90,'chest',10,90) end end) end" "CT.Hit(2,'club',90,'head',14,90)" 12 0.25
Go 'a1' "hg.organism.AmputateLimb(CT.Bot(1).organism,'larm')" "hg.organism.AmputateLimb(CT.Bot(2).organism,'rleg')" 14 0.5 1
Go 'f1' "hg.Fake(CT.Bot(1),nil,nil,true) timer.Simple(2.5,function() CT.Dmg(CT.Bot(1),'sharp',180,'gut',35) end)" "hg.Fake(CT.Bot(2),nil,nil,true) timer.Simple(2.5,function() CT.Dmg(CT.Bot(2),'bullet',180,'shinL',35) end)" 12 0.6 1
Go 's1' "CT.Hit(1,'kick',180,'chest',14,150)" '' 12 0.22 0.7 "local z=CT.Stairs(930,0,12) CT.Fresh(1,Vector(902,0,z+1))" 190
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','2')" 0.1 | sls ERR
$tower="CT.Tower(900,0) CT.Fresh(1,Vector(785,0,310),0) timer.Simple(0.3,function() CT.Bot(1):SetMoveType(0) end)"
Go 'l1' "local b=CT.Bot(1) b:SetMoveType(2) hg.Fake(b,nil,nil,true) timer.Simple(5.4,function() CT.Log('MON ledge',hg.LedgeGrab.last,hg.LedgeGrab.State(b)) end)" '' 14 0.4 1 $tower 150
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','0')" 0.1 | sls ERR
Go 'l2' "local b=CT.Bot(1) b:SetMoveType(2) hg.Fake(b,nil,nil,true) timer.Simple(1.6,function() CT.Log('MON ledge',hg.LedgeGrab.last) end)" '' 10 0.13 0.5 ($tower.Replace('310','420')) 150
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','1') game.SetTimeScale(1) CT.Clean() RunConsoleCommand('stumbling_enabled','0') cookie.Set('hg_stumble_build','4')" 0.6 | sls ERR
Reload-Sv 'autorun/server/hg_stumble.lua' | sls ERR
Invoke-Game sv "CT.Log('MON enabled',GetConVar('stumbling_enabled'):GetString(),GetConVar('hg_stumble_chance'):GetString(),cookie.GetString('hg_stumble_build'))" 0.5 | sls 'MON|ERR' | %{$_.Line}
'== errors'; Get-Errors
} finally { Leave-Game; "done $(Get-Date -f HH:mm:ss)" }
St-Join @('k11','k12','k21','k22') 'A'; St-Join @('w11','w12','w21','w22') 'B'; St-Join @('r11','r12') 'C'; St-Join @('f11','f12') 'E'; St-Join @('a11','a12') 'D'
