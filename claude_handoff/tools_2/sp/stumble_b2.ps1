$me='stumble'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\stumble_lib.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
try {
Boot | select -Last 3
St-Setup; Invoke-Game sv $stsv2 0.05 | sls 'ERR|COMP' | %{$_.Line}
$tm=Get-Date
function Go($t,$a,$b='',$n=10,$st=0.17,$ts=0.5,$pre='',$dist=105){ "== $t $([int]((Get-Date)-$tm).TotalSeconds)s"; St-Run $t $a $b $n $st $ts @(180,90) $dist 14 190 $pre }
Invoke-Game sv "hook.Add('Should Fake Up','ct_down',function() if CT.noup then return false end end) function CT.Down(i) local b=CT.Bot(i) b.hgVoluntaryFakeAt=CurTime() hg.Fake(b,nil,nil,true) end" 0.05 | sls ERR
Go 'k1' "CT.Hit(1,'kick',90,'chest',14,150)" "CT.Hit(2,'club',180,'chest',22,190)" 9 0.2 0.5
$rest="CT.noup=true timer.Simple(0.4,function() CT.Down(1) CT.Down(2) end) timer.Simple(1.02,function() end)"
Go 'f1' "CT.Dmg(CT.Bot(1),'sharp',180,'gut',38)" "CT.Dmg(CT.Bot(2),'bullet',180,'shinL',38)" 9 0.6 1 $rest
Go 'n1' "timer.Simple(1.6,function() CT.Dmg(CT.Bot(1),'sharp',180,'gut',38) end)" "timer.Simple(1.6,function() CT.Dmg(CT.Bot(2),'sharp',0,'chest',38) end)" 12 0.5 1 "CT.noup=true timer.Simple(0.4,function() for i=1,2 do ZC_NeckSlash(CT.Bot(i),nil,nil,0.3) CT.Down(i) end end)"
Invoke-Game sv 'CT.noup=false' 0 | sls ERR
Go 'a1' "hg.organism.AmputateLimb(CT.Bot(1).organism,'lleg')" "hg.organism.AmputateLimb(CT.Bot(2).organism,'rarm')" 10 0.7 1
"== s1"; St-Run 's1' "CT.Hit(1,'kick',180,'chest',14,150)" '' 14 0.25 0.7 @(90) 240 30 180 "local z=CT.Stairs(930,0,12) CT.Fresh(1,Vector(902,0,z+1))"
"== s2"; St-Run 's2' "CT.Hit(1,'kick',0,'chest',14,150)" '' 14 0.25 0.7 @(90) 240 30 180 "local z=CT.Stairs(930,0,12) CT.Fresh(1,Vector(895,0,z+1),0)"
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','2')" 0.1 | sls ERR
$tower="CT.Tower(900,0) CT.Fresh(1,Vector(785,0,300),0) timer.Simple(0.3,function() CT.Bot(1):SetMoveType(0) end)"
$drop="local b=CT.Bot(1) b:SetMoveType(2) b.hgVoluntaryFakeAt=CurTime() hg.Fake(b,nil,nil,true)"
foreach($q in 'l1','l2'){ Go $q "$drop for _,t in ipairs({0.6,1.2,2.5,4,5.4}) do timer.Simple(t,function() CT.Log('MON ledge $q',t,hg.LedgeGrab.last,hg.LedgeGrab.State(b),math.Round((IsValid(b.FakeRagdoll) and b.FakeRagdoll or b):GetPos().z)) end) end" '' 14 0.4 1 $tower 150 }
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','1')" 0.1 | sls ERR
Go 'l3' "$drop timer.Simple(1.6,function() CT.Log('MON ledge l3',hg.LedgeGrab.last) end)" '' 9 0.14 0.5 ($tower.Replace('300','560')) 150
'== errors'; Get-Errors | sls -NotMatch 'blocked|tumbera'
} finally { Leave-Game; "done $(Get-Date -f HH:mm:ss)" }
St-Join @('k11','k12','f11','f12','a11','a12') 'F'; St-Join @('n11','n12') 'G'; St-Join @('s11','s21') 'S'; St-Join @('l11','l21') 'L'
