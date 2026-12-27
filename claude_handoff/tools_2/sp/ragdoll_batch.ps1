$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'; $me='ragdoll'; . "$sp\swarm.ps1"
if(-not (Test-Lock)){ 'no lock'; return }
foreach($f in 'ragdoll_sv','ragdoll_neck','ragdoll_ser','ragdoll_t789'){ Invoke-Game sv ([IO.File]::ReadAllText("$sp\$f.lua")) 0.2 | sls 'ERR|COMP' }
$c=@(gc "$gd\out_sv.txt").Count
# 9, with 7 alongside
Invoke-Game sv "for i=0,5 do timer.Simple(i*4.5,function() RT.Side(CT.Bot(1),'s'..(i+1)) end) end RT.Sz(CT.Bot(2),'general',4,'real',0.4,true)" 28 | Out-Null
# 5: out cold in the middle of it
Invoke-Game sv "RT.Reset(CT.Bot(2)) RT.Reset(CT.Bot(1)) local b=CT.Bot(1) b:GodDisable() ZC_NeckSlash(b,'weapon_sogknife',false,0.5) timer.Simple(2,function() b.organism.unconUntil=CurTime()+6 end) for _,t in ipairs{1.9,2.6,5} do timer.Simple(t,function() local z=b.ZC_Neck CT.Log('U',t,'otrub',b.organism.otrub,'knocked',z and z.knocked or false,'hands',b:GetNWBool('ZC_NeckActive'),'owns',b.organism.hgNeckSlashActive or false) end) end" 5.3 | Out-Null
# 8
foreach($x in @(@('R24','24','wos_mma_standup_back01'),@('L24','-24','wos_mma_standup_back01'),@('Rfront24','24','wos_mma_standup_front01'))){ Invoke-Game sv "RT.Reset(CT.Bot(1)) RT.Arm(CT.Bot(1),'$($x[0]) new',Vector(0,$($x[1]),0),'$($x[2])')" 7 | Out-Null }
Invoke-Game sv "RT.old=scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=function() end" 0.1 | Out-Null
foreach($x in @(@('R24','24','wos_mma_standup_back01'),@('L24','-24','wos_mma_standup_back01'),@('Rfront24','24','wos_mma_standup_front01'))){ Invoke-Game sv "RT.Reset(CT.Bot(1)) RT.Arm(CT.Bot(1),'$($x[0]) old',Vector(0,$($x[1]),0),'$($x[2])')" 7 | Out-Null }
Invoke-Game sv "scripted_ents.GetStored('hg_ragdoll_anim').t.ArmContact=RT.old" 0.1 | Out-Null
# 6: hold without its shiver, in memory only
Copy-Item "$sp\motor_noshiver.lua" "$gd\rt_motor.txt"
Invoke-Game sv "RunString(file.Read('claude_test/rt_motor.txt','DATA'),'rt_motor',false) RT.sa=0 RT.sn=0 RT.Ser(CT.Bot(1),'severe','1','noshiver') RT.Ser(CT.Bot(2),'decerebrate','2','noshiver') timer.Simple(42.5,function() CT.Log('Zmean noshiver',math.Round(RT.sa/RT.sn,2),RT.sn) end)" 43 | Out-Null
Remove-Item "$gd\rt_motor.txt"
gc "$gd\out_sv.txt" | select -Skip $c | Out-String -Width 400 | Set-Content "$sp\ragdoll_batch_out.txt"
'errors:'; Get-Errors | select -Last 4
gc "$sp\ragdoll_batch_out.txt" | sls '^(V|X|U|R |Z|LUAERR ct)|knocked over'
Leave-Game | select -Last 1
