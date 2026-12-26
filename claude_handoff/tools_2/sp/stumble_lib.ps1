# stumble agent test helpers
$stcl=@"
CT.q={}
hook.Add('PostRender','ct_s2',function() local l=CT.q if not l[1] then return end CT.q={} for _,s in ipairs(l) do local e=CT.P(s.who) if IsValid(e) then
 local c=e:WorldSpaceCenter() local b=e:LookupBone('ValveBiped.Bip01_Pelvis') if b and e:IsRagdoll() then local m=e:GetBoneMatrix(b) if m then c=m:GetTranslation() end end
 for _,y in ipairs(s.yaws) do local at=c+Angle(0,y,0):Forward()*s.dist+Vector(0,0,s.up) CT.shooting=true
 render.RenderView({origin=at,angles=(c-at):Angle(),x=0,y=0,w=400,h=400,fov=62,aspectratio=1,drawviewmodel=false,drawviewer=true,dopostprocess=false}) CT.shooting=nil
 local d=render.Capture({format='jpg',x=0,y=0,w=400,h=400,quality=80}) if d then file.Write(string.format('claude_test/%s_%03d_%02d.jpg',s.tag,y,s.i),d) end end end end end)
function CT.Cam(tag,who,n,step,yaws,dist,up) for i=0,n-1 do timer.Simple(0.03+i*step,function() CT.q[#CT.q+1]={tag=tag,who=who,yaws=yaws,dist=dist or 105,up=up or 14,i=i} end) end end
"@
$stsv=@"
CT.duck=false
function CT.Clean() for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end for _,r in ipairs(CT.props or {}) do if IsValid(r) then r:Remove() end end CT.props={} end
function CT.Fresh(i,pos,yaw) local b=CT.Bot(i) if b:Alive() then b:KillSilent() end timer.Simple(0.15,function() b:Spawn() b:GodDisable() b.noSound=nil b:SetPos(pos) b:SetEyeAngles(Angle(0,yaw or 180,0)) b:StripWeapons() b:Give('weapon_hands_sh') b:SelectWeapon('weapon_hands_sh') b.hgHoldWounds=nil end) end
hook.Add('StartCommand','ct_b',function(p,c) if p:IsBot() then c:ClearMovement() c:SetButtons(CT.keys and CT.keys[p] or 0) end end)
CT.PB={head='Head1',chest='Spine2',gut='Spine',shoulderL='L_UpperArm',shoulderR='R_UpperArm',armL='L_Forearm',armR='R_Forearm',legL='L_Thigh',legR='R_Thigh',shinL='L_Calf',shinR='R_Calf'}
CT.HG={head=1,chest=2,gut=3,shoulderL=4,shoulderR=5,armL=4,armR=5,legL=6,legR=7,shinL=6,shinR=7}
function CT.Dmg(b,kind,way,part,dmg,up) local e=IsValid(b.FakeRagdoll) and b.FakeRagdoll or b local dir=Angle(0,b:EyeAngles().y+way,0):Forward()
 local p=e:GetBonePosition(e:LookupBone('ValveBiped.Bip01_'..CT.PB[part])) if part=='shoulderL' or part=='shoulderR' then p=p-Vector(0,0,2) end p=p-dir*4+Vector(0,0,up or 0)
 local d=DamageInfo() d:SetAttacker(game.GetWorld()) d:SetInflictor(game.GetWorld()) d:SetDamage(dmg) d:SetDamagePosition(p) d:SetDamageForce(dir*dmg*5)
 d:SetDamageType(kind=='bullet' and DMG_BULLET or kind=='sharp' and DMG_SLASH or DMG_CLUB) if kind=='kick' or kind=='legs' or kind=='drop' then hg.NoteHitKind(b,kind,0.75) end e:TakeDamageInfo(d) return dir end
function CT.Hit(i,kind,way,part,dmg,push) local b=CT.Bot(i) local dir=CT.Dmg(b,kind,way,part,dmg) if IsValid(b.FakeRagdoll) then return end if push~=0 then b:SetVelocity(dir*(push or 150)) end timer.Simple(0,function() if b:Alive() and not IsValid(b.FakeRagdoll) then hg.Fake(b,nil,nil,true) end end) end
function CT.Mon(tag,i,secs) local b=CT.Bot(i) local m={t=CurTime(),v=0,vz=0,w=0,yaw=0,n=0,nan=0,st=0} local last hook.Add('Think','ct_mon'..i,function() local r=b.FakeRagdoll if IsValid(r) then local p=r:GetPhysicsObject() local v=p:GetVelocity() if v.x~=v.x then m.nan=m.nan+1 return end m.v=math.max(m.v,v:Length2D()) m.vz=math.max(m.vz,v.z)
 local h=r:GetPhysicsObjectNum(r:TranslateBoneToPhysBone(r:LookupBone('ValveBiped.Bip01_Spine2'))) local sp,av=0,h:LocalToWorldVector(h:GetAngleVelocity()).z m.w=math.max(m.w,math.abs(av)) m.yaw=m.yaw+av*FrameTime() m.n=m.n+1 if hg.IsStumbling(b) then m.st=CurTime()-m.t end end
 if CurTime()-m.t>secs then hook.Remove('Think','ct_mon'..i) CT.Log('MON',tag,'maxspeed',math.Round(m.v),'up',math.Round(m.vz),'yawrate',math.Round(m.w),'turned',math.Round(m.yaw),'stumbled',math.Round(m.st,2),'nan',m.nan,'alive',b:Alive(),'otrub',b.organism and b.organism.otrub,'pain',b.organism and math.Round(b.organism.pain or 0)) end end) end
"@
function St-Setup { Invoke-Game cl $stcl 0.05 | sls 'ERR|COMP'; Clean-Hud; Invoke-Game sv $stsv 0.05 | sls 'ERR|COMP'; Invoke-Game sv 'CT.Host():SetPos(Vector(500,900,-140)) CT.Host():GodEnable()' 0.1 | sls ERR }
# two bots at once: a on Tester1, b on Tester2
function St-Run([string]$tag,[string]$a,[string]$b='',[int]$n=12,[double]$step=0.18,[double]$ts=0.5,[int[]]$yaws=@(180,90),[int]$dist=105,[int]$up=14,[int]$w=170,[string]$pre=''){
 Clear-Shots "${tag}1"; Clear-Shots "${tag}2"
 $two= if($b){"CT.Fresh(2,Vector(900,-600,-140))"}else{"CT.Bot(2):SetPos(Vector(300,900,-140))"}
 Invoke-Game sv "game.SetTimeScale(1) CT.keys=nil CT.Clean() CT.Fresh(1,Vector(900,0,-140)) $two $pre" 1.1 | sls ERR | %{$_.Line}
 $y=$yaws -join ','; $c="CT.Cam('${tag}1','Tester1',$n,$step,{$y},$dist,$up)"; if($b){$c+=" CT.Cam('${tag}2','Tester2',$n,$step,{$y},$dist,$up)"}
 Invoke-Game cl $c 0 | sls ERR | %{$_.Line}
 $m="CT.Mon('${tag}1',1,$($n*$step))"; if($b){$m+=" CT.Mon('${tag}2',2,$($n*$step))"}
 Invoke-Game sv "game.SetTimeScale($ts) $a $b $m" ($n*$step/$ts+0.7) | sls 'ERR|MON|stumble|WH' | %{$_.Line}
 foreach($q in 1,2){ if($q -eq 2 -and !$b){continue}; if(gci "$gd\${tag}${q}_*.jpg" -ea 0){ Full-Sheet "${tag}$q" "$sp\stumble_${tag}$q.jpg" $w $n | out-null } } }
function St-Join([string[]]$tags,[string]$out){ $ims=$tags | %{ [Drawing.Image]::FromFile("$sp\stumble_$_.jpg") }; $h=($ims | measure Height -Sum).Sum; $b=New-Object Drawing.Bitmap $ims[0].Width,$h; $gr=[Drawing.Graphics]::FromImage($b); $y=0; foreach($i in $ims){ $gr.DrawImage($i,0,$y,$i.Width,$i.Height); $y+=$i.Height; $i.Dispose() }; $gr.Dispose(); $b.Save("$sp\stumble_$out.jpg",[Drawing.Imaging.ImageFormat]::Jpeg); $b.Dispose() }

$stsv2=@"
function CT.Box(m,pos) local e=ents.Create('prop_physics') e:SetModel('models/hunter/blocks/'..m..'.mdl') e:SetPos(pos) e:Spawn() e:GetPhysicsObject():EnableMotion(false) CT.props=CT.props or {} table.insert(CT.props,e) return e end
-- steps go down towards +x from the edge
function CT.Stairs(edge,y,n) for i=0,n-1 do CT.Box('cube1x4x1',Vector(edge+i*12-23.7,y,-140+(n-i)*8-23.7)) end CT.Box('cube1x4x1',Vector(edge-47-23.7,y,-140+n*8-23.7)) CT.Box('cube1x4x1',Vector(edge-94-23.7,y,-140+n*8-23.7)) return -140+n*8 end
function CT.Tower(x,y) CT.Box('cube4x4x4',Vector(x,y,-45)) CT.Box('cube4x4x4',Vector(x,y,145)) return 240 end
"@
