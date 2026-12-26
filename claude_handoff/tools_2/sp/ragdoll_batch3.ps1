$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; $me='ragdoll'; . "$sp\swarm.ps1"
Enter-Game 1700; if(-not (Test-Lock)){ 'no lock'; return }
Boot | select -Last 1
foreach($f in 'ragdoll_sv','ragdoll_ser','ragdoll_t789'){ Invoke-Game sv ([IO.File]::ReadAllText("$sp\$f.lua")) 0.2 | sls 'ERR|COMP' }
$c=@(gc "$gd\out_sv.txt").Count
foreach($v in 'new','old'){
 if($v -eq 'old'){ Invoke-Game sv "RT.old=scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=function() end" 0.1 | Out-Null }
 foreach($x in 30,-30){ Invoke-Game sv "RT.Reset(CT.Bot(1)) timer.Simple(1.5,function() RT.Arm(CT.Bot(1),'$x $v',Vector(0,$x,0),'wos_mma_standup_back01') end)" 10 | Out-Null }
}
Invoke-Game sv "scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=RT.old" 0.1 | Out-Null
foreach($r in 'old1','old2','new1','new2'){
 if($r -eq 'new1'){ Publish-File 'lua\homigrad\posturemaker\sv_tonic.lua'; Reload-Sv 'homigrad/posturemaker/sv_tonic.lua' | sls ERR }
 Invoke-Game sv "RT.sa=0 RT.sn=0 RT.Ser(CT.Bot(1),'severe','1','$r') RT.Ser(CT.Bot(2),'decerebrate','2','$r') timer.Simple(42.5,function() CT.Log('Zmean $r',math.Round(RT.sa/RT.sn,2),RT.sn) end)" 43 | Out-Null
}
'errors:'; Get-Errors | sls -NotMatch 'blocked|ARC9' | select -Last 4
gc "$gd\out_sv.txt" | select -Skip $c | Out-String -Width 500 | Set-Content "$sp\ragdoll_batch3_out.txt"
gc "$sp\ragdoll_batch3_out.txt" | sls '^(R |Zmean)|^Z .*new' -Context 0,2
Leave-Game | select -Last 1
