$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; . "$sp\edit.ps1"; . "$sp\fr.ps1"; . "$sp\boot.ps1"
$my='C:\Users\Dante\AppData\Local\Temp\claude\s\635335860616\scratchpad'
# only the copy started for tests (it has -disableluarefresh), never the user's own
function Get-MyGm { @(Get-CimInstance Win32_Process -Filter "name='gmod_win64.exe'" | ?{ $_.CommandLine -match '-disableluarefresh' }) }
function Stop-Gm { foreach($p in Get-MyGm){ Stop-Process -Id $p.ProcessId -Force -ea 0 } }
function Users-Gm { @(Get-CimInstance Win32_Process -Filter "name='gmod_win64.exe'" | ?{ $_.CommandLine -notmatch '--type=' -and $_.CommandLine -notmatch '-disableluarefresh' }).Count }
# host does something with a weapon: third person film + first person film
function HostFilm([string]$tag,[string]$sv,[string]$cl,[int]$n=8,[double]$step=0.5,[string]$yaws='{170,215}',[int]$dist=62,[int]$up=36,[bool]$third=$true,[int]$cols=4,[int]$w=400,[double]$x0=0.2,[double]$x1=0.8){
 Clear-Shots $tag
 Invoke-Game sv "local h=CT.Host() game.SetTimeScale(1) if IsValid(h.FakeRagdoll) or not h:Alive() then h:Spawn() end h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle(12,180,0)) CT.Bot(1):SetPos(Vector(300,960,-140)) CT.Bot(2):SetPos(Vector(300,900,-140)) h.organism.pain=0 h.organism.painadd=0 $sv" 1.6 | sls ERR
 $shot= if($third){"CT.Around('$tag',function() local r=LocalPlayer():GetNWEntity('FakeRagdoll') return IsValid(r) and r or LocalPlayer() end,$n,$step,$dist,$up,$yaws)"}else{"CT.FP('$tag',$n,$step)"}
 Invoke-Game cl "CT.third=$("$third".ToLower()) $cl $shot" ($n*$step+0.6) | sls ERR
 Full-Sheet $tag "$my\$tag.jpg" $w $cols $x0 $x1
}
# CT.at="Head1" : the camera looks at that bone instead of the middle
$camcl='local shots={} function CT.Screen(name) shots[#shots+1]={name=name} end function CT.Shot(name,ent,yaw,dist,up) shots[#shots+1]={name=name,ent=ent,yaw=yaw,dist=dist,up=up,at=CT.at,fov=CT.fov} end
hook.Add("PostRender","ct_shot",function() if not shots[1] then return end local list=shots shots={} for _,s in ipairs(list) do
 if s.dist and IsValid(s.ent) then local c=s.ent:WorldSpaceCenter() local b=s.ent:LookupBone("ValveBiped.Bip01_"..(s.at or "Pelvis")) if b and (s.at or s.ent:IsRagdoll()) then local m=s.ent:GetBoneMatrix(b) c=m and m:GetTranslation() or s.ent:GetBonePosition(b) end
 local yaw=s.yaw+(CT.rel and s.ent:IsPlayer() and s.ent:EyeAngles().y or 0) local at=c+Angle(0,yaw,0):Forward()*s.dist+Vector(0,0,s.up or 10) CT.shooting=true render.RenderView({origin=at,angles=(c-at):Angle(),x=0,y=0,w=ScrW(),h=ScrH(),fov=s.fov or 60,drawviewmodel=false,drawviewer=true,dopostprocess=false}) CT.shooting=nil end
 local d=render.Capture({format="jpg",x=0,y=0,w=ScrW(),h=ScrH(),quality=82}) if d then file.Write("claude_test/"..s.name..".jpg",d) end end end)'
function BotFilm([string]$tag,[string]$sv,[string]$act,[int]$n=6,[double]$step=0.7,[string]$yaws='{200,160}',[int]$dist=55,[int]$up=50,[int]$cols=3,[int]$w=330,[double]$x0=0.2,[double]$x1=0.8,[string]$at=''){
 Clear-Shots $tag
 Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) game.SetTimeScale(1) if IsValid(b.FakeRagdoll) or not b:Alive() then b:Spawn() end b:SetPos(Vector(900,0,-140)) b:SetEyeAngles(Angle(0,180,0)) h:SetPos(Vector(730,70,-140)) h:SetEyeAngles(Angle(0,-20,0)) CT.Bot(2):SetPos(Vector(300,900,-140)) b.organism.pain=0 $sv" 1.6 | sls ERR
 Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) $act" 0 | sls ERR
 Invoke-Game cl "CT.at=$(if($at){"'$at'"}else{'nil'}) CT.third=true CT.Around('$tag',function() return CT.P('Tester1') end,$n,$step,$dist,$up,$yaws)" ($n*$step+0.5) | sls ERR
 Full-Sheet $tag "$my\$tag.jpg" $w $cols $x0 $x1 }

function Fresh { Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do p:KillSilent() p:Spawn() end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end timer.Simple(0.2,function() CT.Host():SetPos(Vector(900,0,-140)) CT.Host():SetEyeAngles(Angle(0,180,0)) CT.Bot(1):SetPos(Vector(300,960,-140)) CT.Bot(2):SetPos(Vector(300,900,-140)) end)" 0.9 | sls ERR }

function Reload-Mode([string]$file,[string]$side='cl',[string]$mode='beatdown',[string]$dir='beatdown'){ Copy-Item "$m\gamemodes\zcity\gamemode\modes\$dir\$file" "$gd\modefile.txt" -Force; Invoke-Game $side "MODE=zb.modes[`"$mode`"] local f=CompileString(file.Read(`"claude_test/modefile.txt`",`"DATA`"),`"$file`",false) if isstring(f) then print(`"RELOAD ERR`",f) else f() print(`"RELOADED $file`") end MODE=nil" 0.3 }
