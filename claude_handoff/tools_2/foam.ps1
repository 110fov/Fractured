# Lay-Back i : bot i on the ground, face up
function Lay-Back($i,$pos='780,40,-140'){
Invoke-Game sv "local b=CT.Bot($i) if IsValid(b.FakeRagdoll) then hg.FakeUp(b,true) end if not b:Alive() then b:Spawn() end b.organism.blood=5000 b:SetPos(Vector($pos)) b:SetEyeAngles(Angle(0,90,0)) b:StripWeapons() b:Give('weapon_hands_sh') hg.Fake(b) b.organism.unconUntil=CurTime()+400 b.organism.needotrub=true" 0.25 | sls ERR
Invoke-Game sv "local b=CT.Bot($i) local r=b.FakeRagdoll if not IsValid(r) then CT.Log('NORAG') return end hg.ForceDown(b,400,'test') timer.Create('layback',0,40,function() if not IsValid(r) then return end local function P(n) local k=r:LookupBone('ValveBiped.Bip01_'..n) return r:GetPhysicsObjectNum(r:TranslateBoneToPhysBone(k)) end local s,p,h=P('Spine2'),P('Pelvis'),P('Head1') local m=r:GetBoneMatrix(r:LookupBone('ValveBiped.Bip01_Spine2')) local front=m:GetAngles():Right()*-1 local ax=front:Cross(Vector(0,0,1)) s:AddAngleVelocity(s:WorldToLocalVector(ax)*140) s:SetVelocity(s:GetVelocity()*0.8) local hm=r:GetBoneMatrix(r:LookupBone('ValveBiped.Bip01_Head1')) local hx=hm:GetAngles():Right():Cross(Vector(0,0,1)) h:AddAngleVelocity(h:WorldToLocalVector(hx)*160) end)" 1.6 | sls 'ERR|NORAG' | %{$_.Line}
}
# Face-Shots tag list-of(name,who,yaw,dist,up) times
function Face-Shots($tag,$who,$views,$times,$cols=4,$w=470){
$k=0; $s=''; foreach($t in $times){ foreach($v in $views){ $k++; $tt=$t+0.14*([array]::IndexOf($views,$v)); $s+="timer.Simple($tt,function() CT.Shot(string.format('${tag}_%02d',$k),($who),$($v[0]),$($v[1]),$($v[2])) end) " } }
Invoke-Game cl "CT.at='Head1' CT.fov=34 $s" (($times | measure -Max).Maximum+0.14*$views.Count+0.1) | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
$b1="(function() for _,p in player.Iterator() do if p:Nick()=='Tester1' then return p end end end)()"; $b2="(function() for _,p in player.Iterator() do if p:Nick()=='Tester2' then return hg.GetCurrentCharacter(p) end end end)()"
function Film-Foam($tag,$pink=0){
Invoke-Game sv "for i=1,2 do local b=CT.Bot(i) hg.Foam.Stop(b) hg.Foam.Start(b,14,1,$pink) end" 3 | sls ERR
Clear-Shots $tag
Invoke-Game cl "CT.at='Head1' CT.fov=30 timer.Simple(0.05,function() CT.Shot('${tag}_01',$b1,0,26,-1) end) timer.Simple(0.2,function() CT.Shot('${tag}_02',$b1,50,26,-3) end) timer.Simple(0.35,function() CT.Shot('${tag}_03',$b2,0,14,24) end) timer.Simple(0.5,function() CT.Shot('${tag}_04',$b2,90,20,18) end) timer.Simple(3.6,function() CT.Shot('${tag}_05',$b1,0,26,-1) end) timer.Simple(3.75,function() CT.Shot('${tag}_06',$b1,50,26,-3) end) timer.Simple(3.9,function() CT.Shot('${tag}_07',$b2,0,14,24) end) timer.Simple(4.05,function() CT.Shot('${tag}_08',$b2,270,20,18) end)" 4.2 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" 470 4 | Out-Null }
