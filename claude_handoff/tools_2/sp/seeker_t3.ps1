$me='seeker'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
$t0=Get-Date
Boot | select -Last 1
Clean-Hud
Invoke-Game sv 'hook.Add("StartCommand","sk_b",function(p,c) if p:IsBot() then c:ClearMovement() c:ClearButtons() end end) function SKF(n,cls) for _,r in ipairs(ents.FindByClass("prop_ragdoll")) do r:Remove() end local a,b=CT.Bot(1),CT.Bot(2) for i,p in ipairs{a,b} do if p:Alive() then p:KillSilent() end end timer.Simple(0.15,function() for i,p in ipairs{a,b} do p:Spawn() p:GodDisable() p:SetPos(Vector(900-(i-1)*50,0,-140)) p:SetEyeAngles(Angle(0,180,0)) p:StripWeapons() p:Give("weapon_hands_sh") end a:SetActiveWeapon(a:Give(cls)) end) timer.Simple(0.7,function() CT.Host():SetPos(Vector(500,900,-140)) local ok,e=MH.Play(a,b,n) if not ok then CT.Log(n,"NOT PLAYED",e) end local L=MH.Kills[n].len timer.Simple(L+0.7,function() local r=b.FakeRagdoll or b:GetNWEntity("RagdollDeath") CT.Log(n,"victim alive",b:Alive(),"noHead",IsValid(r) and r.noHead or b.organism and b.organism.headamputated,"killer alive",a:Alive(),"down",IsValid(a.FakeRagdoll)) end) end) end' 0.3 | sls ERR
Invoke-Game sv 'local function P(ik) local e=ents.Create("prop_dynamic") e:SetModel(MH.MODEL_K) e:SetPos(Vector(900,300,-140)) e:Spawn() e:ResetSequence(e:LookupSequence("mh_bat3")) e:SetIK(ik) e:SetCycle(0.5) e:SetPlaybackRate(0) timer.Simple(0.3,function() local o={} for _,n in ipairs{"Pelvis","R_Thigh","R_Calf","R_Foot","L_Calf","L_Foot","R_Hand"} do local b=e:LookupBone("ValveBiped.Bip01_"..n) o[#o+1]=n.."="..(b and tostring(math.Round(e:GetBonePosition(b).z+140)) or "NONE") end CT.Log("PROBE ik",ik,table.concat(o," ")) e:Remove() end) end P(true) P(false)' 0.8 | sls 'PROBE|ERR'
Invoke-Game cl 'local e=ClientsideModel(MH.MODEL_K) e:SetPos(vector_origin) e:ResetSequence(e:LookupSequence("mh_bat3")) e:SetCycle(0.5) e:SetupBones() local o={} for _,n in ipairs{"Pelvis","R_Calf","R_Foot","L_Foot"} do local b=e:LookupBone("ValveBiped.Bip01_"..n) o[#o+1]=n.."="..(b and math.Round(e:GetBonePosition(b).z) or "NONE") end CT.Log("PROBE cl",table.concat(o," ")) e:Remove()' 0.3 | sls 'PROBE|ERR'
$list=@($args[0] -split ',')
foreach($q in $list){ $n,$cls,$L=$q -split ':'; $L=[double]$L
 $tag=$n; Clear-Shots $tag
 Invoke-Game sv "SKF('$n','$cls')" 0.6 | sls 'ERR'
 Invoke-Game cl "for i,f in ipairs{0.12,0.36,0.6,0.85} do timer.Simple(f*$($L.ToString([Globalization.CultureInfo]::InvariantCulture)),function() CT.Shot('${tag}_'..i,CT.P('Tester1'),90,125,12) end) end" ($L+1) | sls ERR
 if(((Get-Date)-$t0).TotalSeconds -gt 430){ "TIME: stopped after $n"; break }
}
function Intr([string]$w,[string]$act){ Invoke-Game sv "SKF('mh_bat3','weapon_bat')" 0.6 | sls ERR; Invoke-Game sv "timer.Simple(1.2,function() local a,b=CT.Bot(1),CT.Bot(2) $act timer.Simple(1.5,function() local function st(p) return IsValid(p) and ((p:Alive() and 'alive ' or 'dead ')..(IsValid(p.FakeRagdoll) and 'down ' or 'up ')..'mt'..p:GetMoveType()..' kill'..math.Round(math.max(p:GetNWFloat('MH_Kill',0)-CurTime(),0),1)) or 'gone' end CT.Log('INT $w','killer',st(a),'victim',st(b),'anims',#ents.FindByClass('mh_anim')) end) end)" 3.6 | sls 'INT|ERR' }
Intr 'killer dies' 'a:Kill()'
Intr 'stopall' 'MH.StopAll()'
Intr 'victim leaves' 'b:Kick("t")'
Invoke-Game sv '' 0.5 | sls 'mh_|Sneak'
gc "$gd\out_sv.txt" | sls 'victim alive|NOT PLAYED' | % Line
Get-Errors | sls -NotMatch 'blocked|ARC9'
Copy-Item "$gd\mh_*.jpg","$gd\*Sneak*.jpg" "$sp\progress\" -ea 0
"used $([int]((Get-Date)-$t0).TotalSeconds) s"
Leave-Game
