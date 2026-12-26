# healing scenes with the weapon in the hand; <tag>o outside (bot), <tag>f own eyes (host)
function Film-Med($tag,$cls,$scene,[double[]]$ts,$info='',$yaw=235,$dist=66,$at='Spine2',$up=6,$w=430,$cols=5){
Clear-Shots "${tag}o"; Clear-Shots "${tag}f"
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do hg.Craft.Stop(p) p:Give('$cls') p:SelectWeapon('$cls') p:SetActiveWeapon(p:GetWeapon('$cls')) end" 0.2 | sls ERR
Invoke-Game cl "input.SelectWeapon(LocalPlayer():GetWeapon('$cls'))" 0.7 | sls ERR
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do local w=p:GetWeapon('$cls') print('MED',p:GetActiveWeapon()==w,hg.Craft.Start(p,'$scene',function() end,nil,w,'$info')) end" 0.3 | sls ERR
$list=($ts -join ','); $dur=$ts.Count*0.6+0.4
Invoke-Game cl "CT.third=nil CT.fov=50 CT.at='$at' CT.T=0 hook.Add('Think','ct_pin',function() for _,p in ipairs({LocalPlayer(),CT.Bot(1)}) do if p.hgCraft then p.hgCraft.at=CurTime()-CT.T end end end) LocalPlayer():SetEyeAngles(Angle(8,-90,0)) for i,t in ipairs({$list}) do timer.Simple(i*0.6-0.58,function() CT.T=t end) timer.Simple(i*0.6-0.32,function() CT.Shot(string.format('${tag}o_%02d',i),CT.Bot(1),$yaw,$dist,$up) end) timer.Simple(i*0.6-0.12,function() CT.Screen(string.format('${tag}f_%02d',i)) end) end timer.Simple($($dur-0.1),function() hook.Remove('Think','ct_pin') end)" ($dur+0.2) | sls ERR
Full-Sheet "${tag}o" "$my2\${tag}o.jpg" $w $cols | Out-Null; Full-Sheet "${tag}f" "$my2\${tag}f.jpg" $w $cols | Out-Null }
function Join-V($tag){ Add-Type -AssemblyName System.Drawing
$a=[Drawing.Image]::FromFile("$my2\${tag}o.jpg"); $b=[Drawing.Image]::FromFile("$my2\${tag}f.jpg")
$z=New-Object Drawing.Bitmap $a.Width,($a.Height+$b.Height); $gr=[Drawing.Graphics]::FromImage($z); $gr.DrawImage($a,0,0,$a.Width,$a.Height); $gr.DrawImage($b,0,$a.Height,$b.Width,$b.Height); $z.Save("$my2\${tag}.jpg",[Drawing.Imaging.ImageFormat]::Jpeg); $a.Dispose();$b.Dispose() }
function Film-Bag($tag,$mode,$yaw=235){
Clear-Shots "${tag}o"; Clear-Shots "${tag}f"
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do hg.Craft.Stop(p) p.organism.blood=3500 p:Give('weapon_bloodbag') local w=p:GetWeapon('weapon_bloodbag') p:SelectWeapon('weapon_bloodbag') p:SetActiveWeapon(w) w:SetNetVar('mode',$mode) w.modeValues[1]=$(if($mode -eq 2){0}else{1}) w.bloodtype='o-' end" 0.2 | sls ERR
Invoke-Game cl "input.SelectWeapon(LocalPlayer():GetWeapon('weapon_bloodbag'))" 0.8 | sls ERR
Invoke-Game sv "hook.Add('StartCommand','ct_bag',function(p,c) if CurTime()<(CT_BAG or 0) and (p==CT.Bot(1) or p==CT.Host()) then c:SetButtons(bit.bor(c:GetButtons(),IN_ATTACK)) end end) CT_BAG=CurTime()+3.4" 0.02 | sls ERR
Invoke-Game cl "CT.third=nil CT.fov=50 CT.at='Spine2' LocalPlayer():SetEyeAngles(Angle(8,-90,0)) for i,t in ipairs({0.25,0.45,0.7,1.0,1.6,2.6,3.3,3.75}) do timer.Simple(t,function() CT.Shot(string.format('${tag}o_%02d',i),CT.Bot(1),$yaw,84,10) end) timer.Simple(t+0.1,function() CT.Screen(string.format('${tag}f_%02d',i)) end) end" 4.3 | sls ERR
Full-Sheet "${tag}o" "$my2\${tag}o.jpg" 430 4 | Out-Null; Full-Sheet "${tag}f" "$my2\${tag}f.jpg" 430 4 | Out-Null
Join-V $tag }
# somebody treats a body on the floor (or standing): giver Bot1 (outside) , own eyes = host with a second body
function Film-Give($tag,$cls,$lying=1,$mode=1,$yaw=250,$hold=2.2,$dist=92,$w=430){
Clear-Shots "${tag}o"
Invoke-Game sv "for _,e in ipairs(ents.FindByClass('prop_ragdoll')) do if not IsValid(e.ply) then e:Remove() end end local b,v=CT.Bot(1),CT.Bot(2) hg.Craft.Stop(b) v:KillSilent() v:Spawn() v:StripWeapons() v:SetPos(b:GetPos()+Vector($(if($lying){26}else{0}),$(if($lying){-26}else{-30}),2)) v:SetEyeAngles(Angle(0,$(if($lying){0}else{90}),0)) b:Give('$cls') local w=b:GetWeapon('$cls') b:SelectWeapon('$cls') b:SetActiveWeapon(w) w.mode=$mode w.hgInjectNext=0 if '$cls'=='weapon_bloodbag' then w:SetNetVar('mode',1) w.modeValues[1]=1 w.bloodtype='o-' v.organism.blood=3000 end" 0.6 | sls ERR
if($lying){ Invoke-Game sv "local v=CT.Bot(2) v.organism.unconUntil=CurTime()+30 v.organism.otrub=true hg.Fake(v)" 1.3 | sls ERR }
Invoke-Game sv "hook.Add('StartCommand','ct_still',function(p,c) if p==CT.Bot(1) then local v=CT.Bot(2) local e=IsValid(v.FakeRagdoll) and v.FakeRagdoll or v local at=e:WorldSpaceCenter() if CT_AIMB then local id=e:LookupBone('ValveBiped.Bip01_'..CT_AIMB) if id then at=e:GetBonePosition(id) end end local a=(at-p:EyePos()):Angle() a:Normalize() c:SetViewAngles(a) p:SetEyeAngles(a) c:ClearMovement() c:RemoveKey(IN_DUCK) if CurTime()<(CT_GIV or 0) then c:SetButtons(bit.bor(c:GetButtons(),IN_ATTACK2)) end end end) CT_AIMB='Spine2' CT_GIV=CurTime()+$hold+0.15 print('GV',hg.eyeTrace(CT.Bot(1)).Entity)" 0.15 | sls ERR
Invoke-Game cl "CT.third=nil CT.fov=50 CT.at='Spine2' for i,t in ipairs({0.12,0.3,0.5,0.7,1.0,1.4,1.9,2.6}) do timer.Simple(t,function() CT.Shot(string.format('${tag}o_%02d',i),CT.Bot(1),$yaw,$dist,8) end) end" 3 | sls ERR
Full-Sheet "${tag}o" "$my2\${tag}o.jpg" $w 4 | Out-Null }
