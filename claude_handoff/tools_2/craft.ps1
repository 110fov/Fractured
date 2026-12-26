# craft.ps1: hold a crafting scene at given moments; <tag>o = from outside (bot), <tag>f = own eyes (host)
function Craft-Stand($cls='weapon_hands_sh'){ Invoke-Game sv "game.SetTimeScale(1) for _,e in ipairs(ents.FindByClass('prop_*')) do e:Remove() end local h,b=CT.Host(),CT.Bot(1) for i,p in ipairs({h,b}) do if not p:Alive() then p:Spawn() end p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') p:SetActiveWeapon(p:GetWeapon('weapon_hands_sh')) p:SetPos(i==1 and Vector(560,60,-143) or Vector(610,-120,-143)) p:SetEyeAngles(Angle(8,-90,0)) local o=p.organism if o then for _,k in ipairs({'berserk','noradrenaline','adrenaline','adrenalineAdd','analgesia','analgesiaAdd','naloxone','naloxoneadd','mannitol','needle','internalBleed'}) do if isnumber(o[k]) then o[k]=0 end end end p.injectedinto={} end hook.Add('StartCommand','ct_still',function(p,c) if p==CT.Bot(1) then c:SetViewAngles(Angle(8,-90,0)) c:ClearMovement() c:RemoveKey(IN_DUCK) end end)" 0.9 | sls ERR }
function Film-Craft($tag,$name,[double[]]$ts,$info='',$yaw=235,$dist=48,$at='Spine2',$up=2,$w=430,$cols=5){
Clear-Shots "${tag}o"; Clear-Shots "${tag}f"
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do hg.Craft.Stop(p) print('CRAFT',hg.Craft.Start(p,'$name',function() end,nil,nil,'$info')) end" 0.35 | sls ERR
$list=($ts -join ',')
$dur=$ts.Count*0.6+0.4
Invoke-Game cl "CT.third=nil CT.fov=50 CT.at='$at' CT.T=0 hook.Add('Think','ct_pin',function() for _,p in ipairs({LocalPlayer(),CT.Bot(1)}) do if p.hgCraft then p.hgCraft.at=CurTime()-CT.T end end end) LocalPlayer():SetEyeAngles(Angle(8,-90,0)) for i,t in ipairs({$list}) do timer.Simple(i*0.6-0.58,function() CT.T=t end) timer.Simple(i*0.6-0.32,function() CT.Shot(string.format('${tag}o_%02d',i),CT.Bot(1),$yaw,$dist,$up) end) timer.Simple(i*0.6-0.12,function() CT.Screen(string.format('${tag}f_%02d',i)) end) end timer.Simple($($dur-0.1),function() hook.Remove('Think','ct_pin') end)" ($dur+0.2) | sls ERR
Full-Sheet "${tag}o" "$my2\${tag}o.jpg" $w $cols | Out-Null; Full-Sheet "${tag}f" "$my2\${tag}f.jpg" $w $cols | Out-Null }

# how far each drawn palm is from where the scene wants it, over a whole scene (units; mean / worst at t)
function Measure-Craft($names=@('pipebomb','ied','molotov','prosthetic','shard','spear')){
foreach($n in $names){
Invoke-Game sv "local b=CT.Bot(1) hg.Craft.Stop(b) hg.Craft.Start(b,'$n',function() end)" 0.3 | sls ERR
Invoke-Game cl "local b=CT.Bot(1) local S=hg.Craft.Scenes['$n'] local T,N=0.4,14 local st={R={0,0,0,0},L={0,0,0,0}} local fr=0 hook.Add('Think','ct_ms',function() if b.hgCraft then b.hgCraft.at=CurTime()-T end fr=fr+1 if fr<3 then return end fr=0 local w=hg.Craft.Wished if w then for s,p in pairs(w) do local m=b:GetBoneMatrix(b:LookupBone('ValveBiped.Bip01_'..s..'_Hand')) if m and p then local a=m:GetAngles() local d=(m:GetTranslation()+a:Forward()*3.5+a:Right()*0.9):Distance(p) local x=st[s] x[1]=x[1]+d x[2]=x[2]+1 if d>x[3] then x[3]=d x[4]=T end end end end T=T+(S.len-0.8)/N if T>S.len-0.38 then hook.Remove('Think','ct_ms') print(string.format('MS %-10s R n=%d mean %.3f worst %.3f at %.1f | L n=%d mean %.3f worst %.3f at %.1f','$n',st.R[2],st.R[1]/math.max(st.R[2],1),st.R[3],st.R[4],st.L[2],st.L[1]/math.max(st.L[2],1),st.L[3],st.L[4])) end end)" 2.9 | sls ERR }
sls -Path 'D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\console.log' -Pattern '^MS' | select -Last $names.Count | %{ $_.Line } }

# injections: the same, with the weapon in the hand
function Film-Inject($tag,$cls,[double[]]$ts,$yaw=235,$dist=66,$at='Spine2',$up=6,$w=430,$cols=5){
$n=@{weapon_fury13='inject_neck';weapon_needle='inject_chest'}[$cls]; if(!$n){$n='inject_wrist'}
Clear-Shots "${tag}o"; Clear-Shots "${tag}f"
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do hg.Craft.Stop(p) p:Give('$cls') p:SelectWeapon('$cls') p:SetActiveWeapon(p:GetWeapon('$cls')) end" 0.2 | sls ERR
Invoke-Game cl "input.SelectWeapon(LocalPlayer():GetWeapon('$cls'))" 0.7 | sls ERR
Invoke-Game sv "for _,p in ipairs({CT.Host(),CT.Bot(1)}) do local w=p:GetWeapon('$cls') print('INJ',p:GetActiveWeapon()==w,hg.Craft.Start(p,'$n',function() end,nil,w)) end" 0.3 | sls ERR
$list=($ts -join ','); $dur=$ts.Count*0.6+0.4
Invoke-Game cl "CT.third=nil CT.fov=50 CT.at='$at' CT.T=0 hook.Add('Think','ct_pin',function() for _,p in ipairs({LocalPlayer(),CT.Bot(1)}) do if p.hgCraft then p.hgCraft.at=CurTime()-CT.T end end end) LocalPlayer():SetEyeAngles(Angle(8,-90,0)) for i,t in ipairs({$list}) do timer.Simple(i*0.6-0.58,function() CT.T=t end) timer.Simple(i*0.6-0.32,function() CT.Shot(string.format('${tag}o_%02d',i),CT.Bot(1),$yaw,$dist,$up) end) timer.Simple(i*0.6-0.12,function() CT.Screen(string.format('${tag}f_%02d',i)) end) end timer.Simple($($dur-0.1),function() hook.Remove('Think','ct_pin') end)" ($dur+0.2) | sls ERR
Full-Sheet "${tag}o" "$my2\${tag}o.jpg" $w $cols | Out-Null; Full-Sheet "${tag}f" "$my2\${tag}f.jpg" $w $cols | Out-Null }
