$me='stumble'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\stumble_lib.ps1"
Enter-Game 5000
if(!(Test-Lock)){ return }
try {
Boot | select -Last 3
St-Setup; Invoke-Game sv $stsv2 0.05 | sls 'ERR|COMP' | %{$_.Line}
$tm=Get-Date
function Go($t,$a,$b='',$n=10,$st=0.17,$ts=0.5,$pre='',$dist=105){ "== $t $([int]((Get-Date)-$tm).TotalSeconds)s"; St-Run $t $a $b $n $st $ts @(180,90) $dist 14 190 $pre }
Invoke-Game sv "hook.Add('Should Fake Up','ct_down',function() if CT.noup then return false end end) function CT.Down(i) local b=CT.Bot(i) b.hgVoluntaryFakeAt=CurTime() hg.Fake(b,nil,nil,true) end" 0.05 | sls ERR
"== s1"; St-Run 's1' "CT.Hit(1,'kick',180,'chest',14,150)" '' 14 0.25 0.7 @(90) 240 30 180 "local z=CT.Stairs(700,0,12) CT.Fresh(1,Vector(672,0,z+1))"
"== s2"; St-Run 's2' "CT.Hit(1,'kick',0,'chest',14,150)" '' 14 0.25 0.7 @(90) 240 30 180 "local z=CT.Stairs(700,0,12) CT.Fresh(1,Vector(665,0,z+1),0)"
Go 'n1' "timer.Simple(1.6,function() CT.Dmg(CT.Bot(1),'sharp',180,'gut',38) local rag=CT.Bot(1).FakeRagdoll for _,q in ipairs({0.4,1.2}) do timer.Simple(q,function() local W=CT.Bot(1).hgHoldWounds CT.Log('MON WH',W and #W or 0,W and W[#W] and W[#W].key) end) end end)" "timer.Simple(2.6,function() CT.Dmg(CT.Bot(2),'bullet',180,'gut',25) end)" 12 0.5 1 "CT.noup=true timer.Simple(0.4,function() ZC_NeckSlash(CT.Bot(1),nil,nil,0.3) CT.Down(1) CT.Down(2) timer.Simple(0.2,function() ZC_NeckSlash(CT.Bot(2),nil,nil,0.3) end) end)"
Invoke-Game sv 'CT.noup=false' 0 | sls ERR
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','2')" 0.1 | sls ERR
$tower="CT.Tower(900,0) CT.Fresh(1,Vector(785,0,300),0) timer.Simple(0.3,function() CT.Bot(1):SetMoveType(0) end)"
$drop="local b=CT.Bot(1) b:SetMoveType(2) b.hgVoluntaryFakeAt=CurTime() hg.Fake(b,nil,nil,true)"
foreach($q in 'l1','l2'){ Go $q "$drop for _,t in ipairs({2.5,4,5.4,7}) do timer.Simple(t,function() CT.Log('MON ledge $q',t,hg.LedgeGrab.last,hg.LedgeGrab.State(b),math.Round((IsValid(b.FakeRagdoll) and b.FakeRagdoll or b):GetPos().z)) end) end" '' 12 0.6 1 $tower 150 }
Invoke-Game sv "RunConsoleCommand('hg_ledge_chance','1')" 0.1 | sls ERR
Invoke-Game sv "CT.Clean() CT.Fresh(1,Vector(900,0,-140)) CT.Fresh(2,Vector(900,-600,-140))" 1 | sls ERR
Invoke-Game sv "local a,b=CT.Bot(1),CT.Bot(2) hg.organism.AmputateLimb(a.organism,'lleg') hg.organism.AmputateLimb(b.organism,'larm') local T={} for i,p in ipairs({a,b}) do for _,t in ipairs({4,6.5,8}) do timer.Simple(t,function() CT.Log('MON pain',i,t,math.Round(p.organism.pain),'state',hg.FloorPain.State(p),'otrub',p.organism.otrub) if t==6.5 then if i==1 then local bone=CT.TQ(p) else p.organism.pain=5 p.organism.painadd=0 end end end) end end function CT.TQ(p) p.tourniquets=p.tourniquets or {} table.insert(p.tourniquets,{'x','x','ValveBiped.Bip01_L_Calf','ValveBiped.Bip01_L_Calf'}) end" 8.8 | sls 'MON|ERR' | %{$_.Line}
'== errors'; Get-Errors | sls -NotMatch 'blocked|tumbera'
} finally { Leave-Game; "done $(Get-Date -f HH:mm:ss)" }
St-Join @('s11','s21') 'S'; St-Join @('l11','l21') 'L'; St-Join @('n11','n12') 'G'
