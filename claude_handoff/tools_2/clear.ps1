function Clear-Set([int]$third=0){
 Invoke-Game sv "CT.bk=nil for _,p in ipairs({CT.Host(),CT.Bot(1)}) do if IsValid(p.FakeRagdoll) or not p:Alive() then if p:Alive() then p:KillSilent() end end if not p:Alive() then p:Spawn() end p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') end timer.Create('ct_up',0.2,0,function() for _,p in ipairs({CT.Host(),CT.Bot(1)}) do local w=p:GetActiveWeapon() if IsValid(w) and w.SetFists then w:SetFists(true) w:SetNextDown(CurTime()+5) end end end) hook.Add('StartCommand','ct_bk',function(p,c) if p~=CT.Bot(1) then return end c:ClearButtons() c:ClearMovement() c:SetViewAngles(Angle(0,-90,0)) end) CT.Bot(1):SetPos(Vector(560,-120,-143)) CT.Bot(1):SetEyeAngles(Angle(0,-90,0)) CT.Host():SetPos(Vector(660,-400,-143)) CT.Host():SetEyeAngles((Vector(560,-120,-100)-Vector(660,-400,-80)):Angle())" 0.05 | sls ERR
 Know-Bots
 Invoke-Game cl "RunConsoleCommand('hg_thirdperson','$third') if not CT.ClearAll then RunString(file.Read('claude_test/clear.txt','DATA'),'clear') end" 1.2 | sls ERR }

# one blow at quarter speed; $who own | other
function Blow-Film($tag,$set,$who='other',$yaw=-60,$n=12,$gap=0.05,$dist=75,$up=14,$w=400,$cols=6){ Clear-Shots $tag
 Invoke-Game sv "game.SetTimeScale(0.25)" 0.05 | sls ERR
 $p=if($who -eq 'own'){'LocalPlayer()'}else{'CT.b1'}
 $shot=if($who -eq 'own'){"CT.Screen(string.format('${tag}_%02d',i))"}else{"CT.Shot(string.format('${tag}_%02d',i),CT.b1,$yaw,$dist,$up)"}
 Invoke-Game cl "CT.at='Spine2' CT.fov=52 timer.Simple(0.05,function() local w=$p`:GetActiveWeapon() local t=CurTime() $set for i=0,$($n-1) do timer.Simple(i*$gap+0.01,function() $shot end) end end)" (0.5+$n*$gap*4) | sls ERR
 Invoke-Game sv "game.SetTimeScale(1)" 0.05 | sls ERR
 Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
