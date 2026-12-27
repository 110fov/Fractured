function Film-Tzp($tag,$w=470,$yaw=60,$dist=46){
Clear-Shots $tag
Invoke-Game sv "local h=CT.Host() h:GodEnable() h:StripWeapons() h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(4,180,0)) if hg.TZP.Clear then hg.TZP.Clear(h) end h:Give('weapon_tzp') h:SelectWeapon('weapon_tzp')" 1.0 | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','0') CT.third=nil CT.fov=60 timer.Simple(0.05,function() CT.Key('attack',2.9) end) for i,t in ipairs({0.1,0.95,1.2,1.75,2.6,3.45}) do timer.Simple(t,function() CT.Screen(string.format('${tag}_%02d',i)) end) end" 3.55 | sls ERR
Invoke-Game cl "RunConsoleCommand('hg_thirdperson','1') CT.third=true CT.at='Head1' CT.fov=40 timer.Simple(0.4,function() CT.Key('attack',2.7) end) for i,t in ipairs({0.75,1.4,1.65,2.1,2.75,3.6}) do timer.Simple(t,function() CT.Shot(string.format('${tag}_%02d',i+6),LocalPlayer(),$yaw,$dist,2) end) end timer.Simple(3.7,function() RunConsoleCommand('hg_thirdperson','0') CT.third=nil CT.at='Spine2' CT.fov=60 end)" 3.8 | sls ERR
Full-Sheet $tag "$my2\$tag.jpg" $w 4 | Out-Null }
