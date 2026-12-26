$me='seeker'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
$t0=Get-Date
Boot | select -Last 1
Clean-Hud
Invoke-Game sv 'hook.Add("StartCommand","sk_b",function(p,c) if p:IsBot() then c:ClearMovement() c:ClearButtons() end end) function SKF(n,cls) for _,r in ipairs(ents.FindByClass("prop_ragdoll")) do r:Remove() end local a,b=CT.Bot(1),CT.Bot(2) for i,p in ipairs{a,b} do if p:Alive() then p:KillSilent() end end timer.Simple(0.15,function() for i,p in ipairs{a,b} do p:Spawn() p:GodDisable() p:SetPos(Vector(900-(i-1)*50,0,-140)) p:SetEyeAngles(Angle(0,180,0)) p:StripWeapons() p:Give("weapon_hands_sh") end a:Give(cls) a:SelectWeapon(cls) end) timer.Simple(0.7,function() CT.Host():SetPos(Vector(500,900,-140)) local ok,e=MH.Play(a,b,n) if not ok then CT.Log(n,"NOT PLAYED",e) end local L=MH.Kills[n].len timer.Simple(L+0.7,function() local r=b.FakeRagdoll or b:GetNWEntity("RagdollDeath") CT.Log(n,"victim alive",b:Alive(),"noHead",IsValid(r) and r.noHead or b.organism and b.organism.headamputated,"killer alive",a:Alive(),"down",IsValid(a.FakeRagdoll)) end) end) end' 0.3 | sls ERR
$list=@($args[0] -split ',')
foreach($q in $list){ $n,$cls,$L=$q -split ':'; $L=[double]$L
 $tag=$n; Clear-Shots $tag
 Invoke-Game sv "SKF('$n','$cls')" 0.6 | sls 'ERR'
 Invoke-Game cl "for i,f in ipairs{0.06,0.24,0.42,0.6,0.78,0.97} do timer.Simple(f*$($L.ToString([Globalization.CultureInfo]::InvariantCulture)),function() CT.Shot('${tag}_'..i,CT.P('Tester1'),90,125,12) end) end" ($L+1) | sls ERR
 if(((Get-Date)-$t0).TotalSeconds -gt 430){ "TIME: stopped after $n"; break }
}
Invoke-Game sv '' 0.5 | sls 'mh_|Sneak'
gc "$gd\out_sv.txt" | sls 'victim alive|NOT PLAYED' | % Line
Get-Errors | sls -NotMatch 'blocked|ARC9'
Copy-Item "$gd\mh_*.jpg","$gd\*Sneak*.jpg" "$sp\progress\" -ea 0
"used $([int]((Get-Date)-$t0).TotalSeconds) s"
Leave-Game
