$me='melee'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\melee_tools.ps1"
$wait=0; while($wait -lt 6 -and !(Test-Lock)){ Enter-Game 280 | out-null; $wait++ }
if(!(Test-Lock)){ 'NEVER GOT THE LOCK'; return }
try {
 $t0=Get-Date; Boot | select -Last 2; . "$sp\melee_batch.ps1"; Ml-Setup
 function Kind($k){ Invoke-Game sv "hg.ItemMoves.OldPick=hg.ItemMoves.OldPick or hg.ItemMoves.PickToss hg.ItemMoves.PickToss=function() return $k end" 0 | sls ERR }
 Pick 'buck' 'weapon_buck200knife' $false $false '' 3 8 0.14
 Pick 'table' 'weapon_leadpipe' $true $true '' 3 8 0.12 90 28
 $big='weapon_hg_sledgehammer'; $d="timer.Simple(0.06,function() RunConsoleCommand('drop') end)"
 foreach($k in 1,2,3){ Kind $k; Mf "drop$k" 'weapon_leadpipe' '' '' $d 3 8 0.09 }
 foreach($k in 4,5){ Kind $k; Mf "drop$k" $big '' '' $d 3 8 0.11 }
 Kind 1; Mf 'dropeye' 'weapon_leadpipe' '' '' $d 1 8 0.07
 "drops $((Get-Date)-$t0)"
 $bl="local b=CT.Bot(1) if not b:Alive() then b:Spawn() end b:SetPos(Vector(790,0,-140)) b:SetEyeAngles(Angle(0,0,0)) b:StripWeapons() b:Give('weapon_leadpipe') b:SelectWeapon('weapon_leadpipe')"
 Mf 'blk0' 'weapon_leadpipe' $bl "local bw=b:GetActiveWeapon() local MC=hg.MeleeCombat CT.Log('LOG wep',bw) for _,t in ipairs({0.1,0.5,1.9,3,3.5,4,5,8}) do local s,n=0,0 for i=1,20 do bw:SetStartedBlocking(CurTime()-t) if b.organism and b.organism.stamina then b.organism.stamina[1]=180 end local old=MC.StumbleBack MC.StumbleBack=function() n=n+1 return true end s=s+(MC.ResolveBlock(h,w,b,bw,b:EyePos(),{}) or -1) MC.StumbleBack=old end CT.Log('LOG block',t,math.Round(s/20,2),'stumbles',n) end" '' 3 1 0.1
 Mf 'parry' 'weapon_leadpipe' $bl "CT.p0=h:GetPos() timer.Simple(0.2,function() local bw=b:GetActiveWeapon() bw:SetStartedBlocking(CurTime()) hg.MeleeCombat.ResolveBlock(h,w,b,bw,b:EyePos()+Vector(25,0,-8),{}) end) timer.Simple(1.6,function() CT.Log('LOG moved',h:GetPos():Distance(CT.p0),'down',IsValid(h.FakeRagdoll)) end)" '' 3 16 0.09
 Invoke-Game sv "" 0.5 | sls LOG
 Mf 'cemelee' 'weapon_melee' '' '' "CT.Key('attack',0.75)" 1 16 0.09
 Mf 'chmelee' 'weapon_melee' '' '' "CT.Key('attack',0.75)" 3 16 0.09
 Mf 'insp1' 'weapon_buck200knife' '' '' "RunConsoleCommand('hg_inspect')" 1 4 1.1 1 0 0 0 480 2
 "end $((Get-Date)-$t0)"
 'ERRORS'; Get-Errors | select -last 15
} finally { Leave-Game }

