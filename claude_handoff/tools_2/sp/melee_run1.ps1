$me='melee'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\melee_tools.ps1"
$wait=0; while($wait -lt 6 -and !(Test-Lock)){ Enter-Game 280 | out-null; $wait++ }
if(!(Test-Lock)){ 'NEVER GOT THE LOCK'; return }
try {
 $t0=Get-Date; Boot | select -Last 2; . "$sp\melee_batch.ps1"; Ml-Setup
 function Kind($k){ Invoke-Game sv "hg.ItemMoves.OldPick=hg.ItemMoves.OldPick or hg.ItemMoves.PickToss hg.ItemMoves.PickToss=function() return $k end" 0 | sls ERR }
 Pick 'pipe' 'weapon_leadpipe' $true
 Pick 'buck' 'weapon_buck200knife' $false $true
 Pick 'eyes' 'weapon_leadpipe' $true $false '' 1
 "picks $((Get-Date)-$t0)"
 $big= if(Test-Path "$g\lua\weapons\weapon_sledgehammer.lua"){'weapon_sledgehammer'}else{'weapon_hg_sledgehammer'}
 $drop="CT.dropAt=0 h:ConCommand('drop')"
 foreach($k in 1,2,3){ Kind $k; Mf "drop$k" 'weapon_leadpipe' '' $drop '' 3 8 0.09 }
 foreach($k in 4,5){ Kind $k; Mf "drop$k" $big '' $drop '' 3 8 0.11 }
 Kind 1; Mf 'dropeye' 'weapon_leadpipe' '' $drop '' 1 8 0.08
 Invoke-Game sv "CT.Log('dropped', CT.Host():HasWeapon('weapon_leadpipe'), #ents.FindByClass('weapon_leadpipe'))" 0.1
 Mf 'thr' 'weapon_buck200knife' '' '' "CT.Key('attack',0.5) timer.Simple(0.03,function() CT.Key('attack2',0.4) end)" 3 12 0.07
 Mf 'threye' 'weapon_buck200knife' '' '' "CT.Key('attack',0.5) timer.Simple(0.03,function() CT.Key('attack2',0.4) end)" 1 8 0.08
 Invoke-Game sv "local n=0 for _,e in ipairs(ents.FindByClass('ent_throwable')) do n=n+1 CT.Log('thrown',e:GetPos()) end CT.Log('thrown n',n,CT.Host():HasWeapon('weapon_buck200knife'))" 0.1
 "throws $((Get-Date)-$t0)"
 # holster
 Mf 'belt' 'weapon_leadpipe' "local inv=h:GetNetVar('Inventory',{}) inv.Weapons=inv.Weapons or {} inv.Weapons.hg_melee_belt=true h:SetNetVar('Inventory',inv) for _,c in ipairs({'weapon_hg_crowbar','weapon_hammer','weapon_buck200knife','weapon_pocketknife','$big'}) do if weapons.GetStored(c) then h:Give(c) end end h:SelectWeapon('weapon_hg_crowbar') timer.Simple(0.8,function() h:SelectWeapon('weapon_hands_sh') end)" '' '' 3 2 0.6 1 150 90
 Invoke-Game sv "local t={} for _,w in ipairs(CT.Host():GetWeapons()) do t[#t+1]=w:GetClass()..'='..tostring(hg.MeleeStowSpot and hg.MeleeStowSpot(w)) end CT.Log('stow',table.concat(t,' '))" 0.1
 # block numbers and stumble
 $bl="b:SetPos(Vector(790,0,-140)) b:SetEyeAngles(Angle(0,0,0)) b:StripWeapons() b:Give('weapon_leadpipe') b:SelectWeapon('weapon_leadpipe')"
 Mf 'blk0' 'weapon_leadpipe' $bl "local bw=b:GetActiveWeapon() local MC=hg.MeleeCombat for _,t in ipairs({0.1,0.5,1.9,3,3.5,4,5,8}) do local s,n=0,0 for i=1,20 do bw:SetStartedBlocking(CurTime()-t) h.hgStumbledAt=nil b.hgStumbledAt=nil local v=b:GetVelocity() local old=MC.StumbleBack MC.StumbleBack=function() n=n+1 return true end s=s+(MC.ResolveBlock(h,w,b,bw,b:EyePos(),{}) or -1) MC.StumbleBack=old end CT.Log('LOG block',t,math.Round(s/20,2),'stumbles',n) end" '' 3 1 0.1
 Mf 'parry' 'weapon_leadpipe' $bl "local bw=b:GetActiveWeapon() bw:SetStartedBlocking(CurTime()) hg.MeleeCombat.ResolveBlock(h,w,b,bw,b:EyePos()+Vector(25,0,-8),{}) timer.Simple(1,function() CT.Log('LOG pos',h:GetPos(),IsValid(h.FakeRagdoll)) end)" '' 3 8 0.1
 "block $((Get-Date)-$t0)"
 $sw="if w.ModePoses then w:SetNetVar('AttackMode',2) else w:SetNetVar('mode',not w:GetNetVar('mode')) end"
 foreach($c in 'buck200knife','pocketknife','hammer'){ Mf "sw$c" "weapon_$c" '' $sw '' 1 8 0.075 }
 Mf 'swthird' 'weapon_buck200knife' '' $sw '' 3 8 0.075
 foreach($c in 'pocketknife','melee'){ Mf "ch$c" "weapon_$c" '' '' "CT.Key('attack',0.75)" 3 16 0.09; Mf "ce$c" "weapon_$c" '' '' "CT.Key('attack',0.75)" 1 16 0.09 }
 "swap $((Get-Date)-$t0)"
 Mf 'insp' 'weapon_hammer' '' '' "RunConsoleCommand('hg_inspect')" 1 8 0.7 1
 Mf 'inspk' 'weapon_buck200knife' '' '' "RunConsoleCommand('hg_inspect')" 1 8 0.7 1
 "end $((Get-Date)-$t0)"
 'ERRORS'; Get-Errors | select -last 15
} finally { Leave-Game }
