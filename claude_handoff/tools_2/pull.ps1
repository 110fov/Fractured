# Film-Pull tag cls seg cam-yaws  : sticks it into Tester1, takes hold, films from outside (all shots of one heave) and from own eyes
function Film-Pull($tag,$cls='weapon_sogknife',$seg=46,$cam='90,90,90,90,90,90,90,90',$pre='',$dist=95,$wait=3.2){
Clear-Shots $tag
Invoke-Game sv ([IO.File]::ReadAllText("$sp\po_setup.lua")) 0.1 | sls ERR
Invoke-Game sv "CT.PO('$cls',nil,$seg) $pre" 0 | sls ERR
Invoke-Game cl 'CT.third=nil' $wait | sls ERR
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR' | %{$_.Line}
Invoke-Game cl "CT.third=true CT.fov=60 local Y={$cam} local function use(a,b) timer.Simple(a,function() RunConsoleCommand('+use') end) timer.Simple(b,function() RunConsoleCommand('-use') end) end use(0.3,0.38) use(1.6,3.4) for i=1,8 do timer.Simple(({0.1,0.42,0.58,0.8,1.72,1.9,2.5,3.1})[i],function() CT.Shot(string.format('${tag}_%02d',i),LocalPlayer(),Y[i],$dist,12) end) end" 3.5 | sls ERR
Invoke-Game cl "CT.third=nil local function use(a,b) timer.Simple(a,function() RunConsoleCommand('+use') end) timer.Simple(b,function() RunConsoleCommand('-use') end) end use(0.6,0.68) for i=9,12 do timer.Simple(({0.3,0.78,0.98,1.4})[i-8],function() CT.Screen(string.format('${tag}_%02d',i)) end) end" 1.8 | sls ERR
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR' | %{$_.Line}
Full-Sheet $tag "$my2\$tag.jpg" 480 4 | Out-Null }
# close pictures of both: the camera looks at the middle between the two chests
function Film-Pull2($tag,$cls='weapon_sogknife',$seg=46,$cam='90,90,90,90,60,60,120,120,90',$pre='',$dist=62,$wait=3.2,$own=$true,$w=640,$cols=3){
Clear-Shots $tag
Invoke-Game sv ([IO.File]::ReadAllText("$sp\po_setup.lua")) 0.1 | sls ERR
Invoke-Game sv "CT.PO('$cls',nil,$seg) $pre" 0 | sls ERR
Invoke-Game cl 'CT.third=nil' $wait | sls ERR
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR' | %{$_.Line}
Invoke-Game cl "CT.third=true CT.fov=62 CT.at='Spine2' local V for _,p in ipairs(player.GetAll()) do if p:Nick()=='Tester1' then V=p end end local Y={$cam} local function use(a,b) timer.Simple(a,function() RunConsoleCommand('+use') end) timer.Simple(b,function() RunConsoleCommand('-use') end) end use(0.3,0.38) use(1.6,3.6) for i=1,9 do timer.Simple(({0.1,0.44,0.6,0.85,1.3,1.86,2.4,2.9,3.4})[i],function() CT.Shot(string.format('${tag}_%02d',i),i%2==0 and hg.GetCurrentCharacter(V) or LocalPlayer(),Y[i],$dist,8) end) end" 3.8 | sls ERR
if($own){ Invoke-Game cl "CT.third=nil CT.at=nil local function use(a,b) timer.Simple(a,function() RunConsoleCommand('+use') end) timer.Simple(b,function() RunConsoleCommand('-use') end) end use(0.6,0.68) for i=10,12 do timer.Simple(({0.3,0.8,1.0})[i-9],function() CT.Screen(string.format('${tag}_%02d',i)) end) end" 1.5 | sls ERR }
Invoke-Game sv 'CT.POState()' 0.1 | sls 'pull|ERR' | %{$_.Line}
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
# one heave in fine steps from the side, then the faces
function Film-Heave($tag,$yaw=90,$dist=75,$ent='LocalPlayer()',$bone='Spine1',$from=0.0,$step=0.1,$n=12,$w=480,$cols=4,$hold=0.08){
Clear-Shots $tag
Invoke-Game cl "CT.third=true CT.fov=62 CT.at='$bone' local V for _,p in ipairs(player.GetAll()) do if p:Nick()=='Tester1' then V=p end end timer.Simple(0.2,function() RunConsoleCommand('+use') end) timer.Simple(0.2+$hold,function() RunConsoleCommand('-use') end) for i=1,$n do timer.Simple(0.2+$from+i*$step,function() CT.Shot(string.format('${tag}_%02d',i),$ent,$yaw,$dist,6) end) end" (0.6+$from+$n*$step) | sls ERR
Invoke-Game cl 'CT.third=nil CT.at=nil' 0.02 | Out-Null
Full-Sheet $tag "$my2\$tag.jpg" $w $cols | Out-Null }
function Hold-Pull($cls='weapon_sogknife',$seg=46,$pre='',$wait=3.2){
Invoke-Game sv ([IO.File]::ReadAllText("$sp\po_setup.lua")) 0.1 | sls ERR
Invoke-Game sv "CT.PO('$cls',nil,$seg) $pre" $wait | sls ERR }
