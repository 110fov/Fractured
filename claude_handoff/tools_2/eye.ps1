# Eye-Shots tag @(@(bone,yaw,dist,'cl lua before'),...) : the host really stands there and looks at Tester1
function Eye-Shots($tag,$shots,$w=640,$cols=3){
Clear-Shots $tag
Invoke-Game cl "CT.third=nil" 0.02 | sls ERR
$i=0; foreach($q in $shots){ $i++
Invoke-Game sv "local b,h=CT.Bot(1),CT.Host() local e=hg.GetCurrentCharacter(b) local m=e:GetBoneMatrix(e:LookupBone('ValveBiped.Bip01_$($q[0])')) local a=Angle(0,$($q[1]),0) local o=m:GetTranslation()+a:Forward()*$($q[2]) h:SetMoveType(MOVETYPE_NOCLIP) h:SetPos(o-Vector(0,0,64))" 0.12 | sls ERR
Invoke-Game cl "local b for _,p in ipairs(player.GetAll()) do if p:Nick()=='Tester1' then b=p end end $($q[3]) local e=hg.GetCurrentCharacter(b) local function L() local m=ABL.BoneMatrix(e,e:LookupBone('ValveBiped.Bip01_$($q[0])')) LocalPlayer():SetEyeAngles((m:GetTranslation()-EyePos()):Angle()) end L() timer.Simple(0.15,L) timer.Simple(0.3,L) timer.Simple(0.42,function() CT.Screen(string.format('${tag}_%02d',$i)) end)" 0.62 | sls ERR }
Invoke-Game sv "CT.Host():SetMoveType(MOVETYPE_WALK)" 0.02 | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }