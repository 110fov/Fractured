# somebody on the floor is held with RMB and beaten with LMB
param([string]$tag='hd',[int]$cnt=7,[double]$step=0.06,[double]$at=1.1,[int]$third=0,[int]$yaw=60,[int]$dist=80,[int]$up=0,[int]$cols=7,[int]$w=342,[string]$act='CT.Key("attack2",2.6) timer.Simple(0.6,function() CT.Key("attack",1.9) end)')
. "$PSScriptRoot\boot.ps1"; Clear-Shots $tag; $n0=(gc "$gd\out_sv.txt").Count
Invoke-Game sv 'local h,b=CT.Host(),CT.Bot(1) h:GodEnable() b:GodEnable() if not IsValid(b.FakeRagdoll) then hg.Fake(b,nil,nil,true) end timer.Create("ct_out",0.1,200,function() if b.organism then b.organism.otrub=true b.organism.needotrub=true end end)' 6.5 | out-null
Invoke-Game sv 'local h,b=CT.Host(),CT.Bot(1) local r=b.FakeRagdoll local p=r:GetPhysicsObjectNum(hg.realPhysNum(r,10) or 10):GetPos() local w=h:GetActiveWeapon() w:SetFists(false) CT.Log("X head "..tostring(p)) h:SetPos(Vector(p.x+22,p.y,p.z-8)) timer.Simple(0.1,function() h:SetEyeAngles((r:GetPhysicsObjectNum(hg.realPhysNum(r,10) or 10):GetPos()-select(1,hg.eye(h))):Angle()) end) timer.Simple(1.9,function() CT.Log("X carry "..tostring(w.CarryEnt).." pound "..tostring(w.poundAt and CurTime()-w.poundAt)) end)' 0.3 | sls ERR
$cam= if($third){"CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),$yaw,$dist,$up)"}else{"CT.Screen(string.format('${tag}_%02d',i))"}
Invoke-Game cl "CT.third=$(if($third){'true'}else{'nil'}) RunConsoleCommand('hg_thirdperson','$third') timer.Simple($($at+$cnt*$step+0.3),function() RunConsoleCommand('hg_thirdperson','0') end) $act for i=0,$($cnt-1) do timer.Simple($at+i*$step,function() $cam end) end" ($at+$cnt*$step+1.2) | sls ERR
gc "$gd\out_sv.txt" | select -Skip $n0 | sls '^X |rror' | %{$_.Line}
Full-Sheet $tag "$sp\$tag.jpg" $w $cols 0.1 0.9
