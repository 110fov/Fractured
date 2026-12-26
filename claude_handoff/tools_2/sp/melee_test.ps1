$mlsv=@"
function CT.Look(p,pos) local a=(pos-p:EyePos()):Angle() a:Normalize() p:SetEyeAngles(a) end
function CT.Item(cls,pos,thrown,yaw) for _,e in ipairs(CT.items or {}) do if IsValid(e) and not (e:IsWeapon() and IsValid(e:GetOwner())) then e:Remove() end end CT.items={}
 local st=weapons.GetStored(cls) local e
 if thrown then e=ents.Create('ent_throwable') e.WorldModel=st.WorldModelExchange or st.WorldModel e.wep=cls e:SetPos(pos) e:SetAngles(Angle(0,yaw or 20,0)) e:Spawn() e.created=CurTime()-9
 else e=ents.Create(cls) e:SetPos(pos) e:SetAngles(Angle(0,yaw or 20,0)) e.IsSpawned=true e.init=true e:Spawn() end
 CT.items[#CT.items+1]=e CT.item=e return e end
function CT.Table(on,pos) if IsValid(CT.tab) then CT.tab:Remove() end if on then CT.tab=ents.Create('prop_physics') CT.tab:SetModel('models/props_c17/FurnitureTable002a.mdl') CT.tab:SetPos(pos) CT.tab:Spawn() CT.tab:GetPhysicsObject():EnableMotion(false) end end
"@
function Ml-Setup { Invoke-Game sv $mlsv 0.1 | sls ERR; Invoke-Game cl 'CT.third=true' 0 | sls ERR; Clean-Hud }
# host picks cls up. view: 3 = outside, 1 = own eyes
function Pick([string]$tag,[string]$cls,[bool]$thrown=$false,[bool]$table=$false,[string]$armed='',[int]$view=3,[int]$n=16,[double]$step=0.08,[int]$yaw=90,[double]$dist=34,[double]$side=0,[int]$w=230,[double]$ts=0.3){ Clear-Shots $tag
 $give= if($armed){"h:Give('$armed') h:SelectWeapon('$armed')"}else{"h:SelectWeapon('weapon_hands_sh')"}
 Invoke-Game sv "game.SetTimeScale(1) local h=CT.Host() CT.Bot(1):SetPos(Vector(300,900,-140)) CT.Bot(2):SetPos(Vector(300,960,-140)) if not h:Alive() or IsValid(h.FakeRagdoll) then h:Spawn() end h:GodEnable() h.noSound=nil h:StripWeapons() h:Give('weapon_hands_sh') $give h:SetPos(Vector(850,0,-140)) h:SetEyeAngles(Angle(20,180,0)) CT.Table($("$table".ToLower()),Vector(850-$dist,$side,-121)) timer.Simple(0.2,function() CT.Item('$cls',Vector(850-$dist,$side,$(if($table){-98}else{-134})),$("$thrown".ToLower()),70) end)" 1.7 | sls ERR
 Invoke-Game cl "CT.third=$(if($view -eq 1){'false'}else{'true'})" 0 | sls ERR
 Invoke-Game sv "local h=CT.Host() CT.Look(h,CT.item:WorldSpaceCenter()) game.SetTimeScale($ts) CT.Log('item',CT.item:GetPos(),CT.item:GetModel())" 0.1 | sls 'ERR|item'
 $c= if($view -eq 1){"CT.Screen(nm)"}else{"CT.Shot(nm,LocalPlayer(),$yaw,105,6)"}
 Invoke-Game cl "for i=0,$($n-1) do timer.Simple(0.03+i*$step,function() local nm=string.format('${tag}_%02d',i) $c end) end CT.Key('use',0.1)" ($n*$step/$ts+0.4) | sls ERR
 Invoke-Game sv "game.SetTimeScale(1) CT.Log('$tag has',CT.Host():HasWeapon('$cls'),CT.Host():GetActiveWeapon())" 0.1 | sls 'ERR|has'
 $x= if($view -eq 1){0.12,0.88}else{0.25,0.75}
 Full-Sheet $tag "$sp\melee_$tag.jpg" $w 8 $x[0] $x[1] | out-null }
