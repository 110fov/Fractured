# Film-Hits tag @(times) yaw dist at up walk : shoots Tester1 from the front in chest, arm, thigh; walk=1: he walks afterwards
function Film-Hits($tag,[double[]]$ts,$yaw=300,$dist=60,$at='Spine2',$up=0,$walk=0,$w=640,$cols=3,$q=2,$dmg=22,$list="{'Spine2',6},{'L_UpperArm',4},{'R_Thigh',8}",$cls=''){
Clear-Shots $tag
Invoke-Game cl "RunConsoleCommand('hg_blood_quality','$q')" 0.1 | sls ERR
Invoke-Game sv "local p=CT.Bot(1) p:SetPos(Vector(760,-420,-143)) p:SetEyeAngles(Angle(0,-90,0)) p.organism.blood=5000 p.organism.pain=0 CT.Host():SetPos(Vector(760,-560,-143)) hook.Remove('StartCommand','dr_c') hook.Add('StartCommand','hw_c',function(q,c) if q==p then c:SetViewAngles(Angle(0,-90,0)) c:SetButtons(0) c:SetForwardMove($walk==1 and 120 or 0) end end)" 0.5 | sls ERR
Invoke-Game cl "CT.third=true LocalPlayer():SetEyeAngles(Angle(5,90,0))" 0.2 | sls ERR
Invoke-Game sv "local p,h=CT.Bot(1),CT.Host() for i,b in ipairs({$list}) do timer.Simple(i*0.12,function() local bn=p:LookupBone('ValveBiped.Bip01_'..b[1]) local m=p:GetBoneMatrix(bn) local to=m:GetTranslation()+m:GetForward()*b[2] local from=to+Vector(0,-90,6) h:FireBullets({Num=1,Src=from,Dir=(to-from):GetNormalized(),Spread=vector_origin,Damage=$dmg,Force=2,AmmoType='9x19 mm Parabellum',Attacker=h}) end) end" 0.02 | sls ERR
$l=($ts -join ',')
Invoke-Game cl "local b for _,p in ipairs(player.GetAll()) do if p:Nick()=='Tester1' then b=p end end CT.fov=50 CT.at='$at' for i,t in ipairs({$l}) do timer.Simple(t+0.3,function() CT.Shot(string.format('${tag}_%02d',i),b,$yaw,$dist,$up) end) end" ($ts[-1]+0.7) | sls ERR
Invoke-Game sv "hook.Remove('StartCommand','hw_c') print('HIT',CT.Bot(1):Alive(),CT.Bot(1).organism.otrub,#(CT.Bot(1).organism.wounds or {}))" 0.02 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }