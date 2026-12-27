$me='melee'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\melee_tools.ps1"
$wait=0; while($wait -lt 6 -and !(Test-Lock)){ Enter-Game 280 | out-null; $wait++ }
if(!(Test-Lock)){ 'NEVER GOT THE LOCK'; return }
try {
 $t0=Get-Date; Boot | select -Last 2; . "$sp\melee_batch.ps1"; Ml-Setup
 function Kind($k){ Invoke-Game sv "hg.ItemMoves.OldPick=hg.ItemMoves.OldPick or hg.ItemMoves.PickToss hg.ItemMoves.PickToss=function() return $k end" 0 | sls ERR }
 Invoke-Game sv "CT.Table(false) for _,e in ipairs(ents.FindByClass('weapon_*')) do if not IsValid(e:GetOwner()) then e:Remove() end end CT.wipe=function() for _,e in ipairs(ents.FindByClass('weapon_*')) do if not IsValid(e:GetOwner()) then e:Remove() end end end hook.Add('PlayerDroppedWeapon','ctd',function(p,w) CT.Log('LOG dropped',w:GetClass(),CurTime()) end)" 0.2
 $big='weapon_hg_sledgehammer'; $d="for i=0,7 do timer.Simple(0.03+i*0.1,function() local p=LocalPlayer() local f=p.fracItem CT.Log('LOG t',i,CurTime(),IsValid(p:GetActiveWeapon()) and p:GetActiveWeapon():GetClass(),f and f.toss,f and CurTime()-f.at) end) end timer.Simple(0.12,function() CT.Log('LOG send',CurTime()) RunConsoleCommand('drop') end)"
 Kind 1; Mf "drop1" 'weapon_leadpipe' 'CT.wipe()' '' $d 3 8 0.1 0.3
 Invoke-Game sv "" 0.4 | sls LOG; Invoke-Game cl "" 0.2 | sls LOG
 foreach($k in 2,3){ Kind $k; Mf "drop$k" 'weapon_leadpipe' 'CT.wipe()' '' $d 3 8 0.1 0.3 }
 foreach($k in 4,5){ Kind $k; Mf "drop$k" $big 'CT.wipe()' '' $d 3 8 0.12 0.3 }
 Kind 1; Mf 'dropeye' 'weapon_leadpipe' 'CT.wipe()' '' $d 1 8 0.08 0.3
 $bl="CT.wipe() local b=CT.Bot(1) if not b:Alive() then b:Spawn() end b:SetPos(Vector(790,0,-140)) b:SetEyeAngles(Angle(0,0,0)) b:StripWeapons() b:Give('weapon_leadpipe') b:SelectWeapon('weapon_leadpipe')"
 Mf 'parry' 'weapon_leadpipe' $bl "CT.p0=h:GetPos() timer.Simple(0.25,function() local bw=b:GetActiveWeapon() bw:SetStartedBlocking(CurTime()) hg.MeleeCombat.ResolveBlock(h,w,b,bw,b:EyePos()+Vector(25,0,-8),{}) end) timer.Simple(0.9,function() CT.moved=h:GetPos():Distance(CT.p0) end)" '' 3 16 0.07 0.35 90 120 0
 Invoke-Game sv "CT.Log('LOG moved',CT.moved,'down',IsValid(CT.Host().FakeRagdoll))" 0.3 | sls LOG
 # dying in the middle of a drop: the weapon must stay
 Mf 'die' 'weapon_leadpipe' 'CT.wipe()' "h:GodDisable() h:ConCommand('drop') timer.Simple(0.22,function() h:Kill() end)" '' 3 1 0.9 1
 Invoke-Game sv "for _,e in ipairs(ents.FindByClass('weapon_leadpipe')) do CT.Log('LOG after death',e:GetOwner(),e:GetPos(),e:GetNoDraw(),e.fracHeld) end" 0.3 | sls LOG
 "end $((Get-Date)-$t0)"
 'ERRORS'; Get-Errors | select -last 15
} finally { Leave-Game }


