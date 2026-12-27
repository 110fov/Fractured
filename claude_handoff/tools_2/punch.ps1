# Film-Punch tag step n : the host beats Tester2 for real
function Film-Punch($tag,$step=0.55,$n=12,$cols=3,$w=560){ Clear-Shots $tag
 Invoke-Game sv "local h,t,a=CT.Host(),CT.Bot(1),CT.Bot(2) t:SetPos(Vector(300,-500,-143)) a.bdBeat=0 a.bdSafe=nil h:SetPos(Vector(560,60,-143)) a:SetPos(Vector(560,8,-143)) a:SetEyeAngles(Angle(0,90,0))" 0.5
 Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(24,-90,0)) timer.Create('pp',0.45,14,function() if not LocalPlayer():Alive() then return end LocalPlayer():SetEyeAngles(Angle(24,-90,0)) CT.Key('attack',0.1) end) for i=1,$n do timer.Simple(0.4+i*$step,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" (0.9+$n*$step)
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols }