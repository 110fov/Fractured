param([string]$only='')
$me='body'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"; . "$sp\body_tools.ps1"
Enter-Game 1700
if(!(Test-Lock)){ return }
$t0=Get-Date
# only the game started here is ever closed: remembered by process id
$script:mine=@()
function Close-Mine {
  foreach($id in $script:mine){ $p=Get-Process -Id $id -ErrorAction Ignore; if($p){ Stop-Process -Id $id -Force -Confirm:$false; "closed my game, pid $id" } }
  Start-Sleep 3
  if(Test-Lock){ Remove-Item $ctaddon,$gd -Recurse -Force -Confirm:$false -ErrorAction Ignore; Remove-Item "$sp\game.lock" -Recurse -Force -Confirm:$false; "lock released" } }
function Sec([string]$name,[scriptblock]$do){
  if($only -and ($only -split ',') -notcontains $name){ return }
  $el=((Get-Date)-$t0).TotalSeconds
  if($el -gt 425){ "SKIPPED $name (time)"; return }
  "--- $name at $([int]$el)s"
  try { & $do } catch { "script error in ${name}: $_" } }
function Run-Server($c,$w=0.3){ Invoke-Game sv $c $w | ?{ $_ -ne 'ok' } }
function Run-Client($c,$w=0.3){ Invoke-Game cl $c $w | ?{ $_ -ne 'ok' } }
$place="game.SetTimeScale(1) local h,b=CT.Host(),CT.Bot(1) CT.Bot(2):SetPos(Vector(300,900,-140)) for _,p in ipairs{h,b} do if p:Alive() then p:KillSilent() end end for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do r:Remove() end timer.Simple(0.15,function() for _,p in ipairs{h,b} do p:Spawn() p:GodDisable() p.noSound=nil p:StripWeapons() p:Give('weapon_hands_sh') p:SelectWeapon('weapon_hands_sh') end h:SetPos(Vector(900,0,-140)) h:SetEyeAngles(Angle(0,180,0)) b:SetPos(Vector(300,-900,-140)) b:SetEyeAngles(Angle(0,180,0)) end)"
try {
  Boot | select -Last 2
  $script:mine=@(Get-CimInstance Win32_Process -Filter "Name='gmod_win64.exe' or Name='gmod.exe'" | ?{ $_.CreationDate -gt $t0 -and $_.CommandLine -match 'disableluarefresh' } | %{ $_.ProcessId })
  "my game: pid $($script:mine -join ',')"
  Clean-Hud
  Run-Server "hook.Add('StartCommand','ct_b',function(p,c) if p:IsBot() then c:ClearMovement() c:SetButtons(0) end end)" 0.1

  Sec 'burn' {
    Clear-Shots 'br'
    Run-Server $place 1
    Run-Server "local b=CT.Bot(1) b:SetPos(Vector(820,0,-140)) b:SetEyeAngles(Angle(0,0,0)) local _,_,t3=hg.Burn.GetThresholds() hg.Burn.SetHeat(b,t3,true)" 2.5
    $cnt="local p for _,v in ipairs(player.GetAll()) do if v:Nick():find('Tester1') then p=v end end local n=0 for i=0,31 do if p:GetSubMaterial(i)~='' then n=n+1 end end"
    Run-Client "$cnt CT.Log('burnt submaterials',n) CT.Shot('br_0',p,0,80,14)" 0.4
    Run-Server "CT.Bot(1):Kill()" 1.2
    Run-Server "local b=CT.Bot(1) CT.old=b:GetNWEntity('RagdollDeath') b:Spawn() b:SetPos(Vector(820,0,-140)) b:SetEyeAngles(Angle(0,0,0))" 0.35
    Run-Client "$cnt CT.Log('after respawn 0.4s submaterials',n) CT.Shot('br_1',p,0,80,14)" 1.2
    Run-Client "$cnt CT.Log('after respawn 1.6s submaterials',n) CT.Shot('br_2',p,0,80,14) for _,r in ipairs(ents.FindByClass('prop_ragdoll')) do local m=0 for i=0,31 do if r:GetSubMaterial(i)~='' then m=m+1 end end CT.Log('old body submaterials',m) CT.Shot('br_3',r,0,80,40) end" 0.5
    Full-Sheet br "$sp\body_burn.jpg" 260 4 0.2 0.8
  }

  Sec 'electro' {
    Run-Server "hook.Add('PlayerDroppedWeapon','ct_dw',function(p,w) CT.Log('DROPPED',w,'by',p,debug.traceback()) end) hook.Add('PlayerSwitchWeapon','ct_sw',function(p,a,c) if p:IsBot() then CT.Log('SWITCH',a,c) end end)" 0.1
    foreach($f in 'throw','arch'){
      Act "el$f" "local w=b:Give('weapon_sogknife') timer.Simple(0.2,function() hg.Electrocute(b,{weapon=w,lethal=false,force=true,fall='$f'}) end) for i=1,3 do timer.Simple(0.4+i*0.7,function() CT.Log('$f holds',i,b:GetActiveWeapon(),'given',w,IsValid(w) and w:GetOwner(),'down',IsValid(b.FakeRagdoll)) end) end" 8 0.33 0.6 90 105 14 8 230 | ?{ $_ -match 'ERR|holds' }
    }
    gci "$gd\out_sv.txt" | sls ' holds ' | %{ $_.Line } | select -Last 6
  }

  Sec 'rig' {
    Clear-Shots 'rg'; Clear-Shots 'rt'
    Run-Server $place 1
    Run-Client "CT.third=false" 0.1
    Run-Server "local h=CT.Host() local w=h:Give('weapon_hg_faultywiring') h:SelectWeapon('weapon_hg_faultywiring')" 1.8
    Run-Client "CT.Screen('rg_00') CT.Shot('rt_00',LocalPlayer(),215,58,14)" 0.3
    Run-Server "local h=CT.Host() local k=ents.Create('weapon_sogknife') k:SetPos(h:GetPos()+Vector(-34,0,12)) k:Spawn() CT.k=k timer.Simple(0.7,function() h:SetEyeAngles((k:WorldSpaceCenter()-h:EyePos()):Angle()) end)" 1.1
    Run-Client "CT.Key('attack',0.15) for i=1,7 do timer.Simple(0.15+i*0.7,function() CT.Screen(string.format('rg_%02d',i)) CT.Shot(string.format('rt_%02d',i),LocalPlayer(),180,62,10) end) end" 2.6
    Run-Server "local k=CT.k CT.Log('while rigging hidden',IsValid(k) and k:GetNoDraw(),'wired',IsValid(k) and k:GetNWBool('hgFaultyWired',false))" 3.4
    Run-Server "local k,h=CT.k,CT.Host() CT.Log('after: wired',IsValid(k) and k:GetNWBool('hgFaultyWired',false),'visible',IsValid(k) and not k:GetNoDraw(),'has wire',h:HasWeapon('weapon_hg_faultywiring'))" 0.1
    # stopped half way
    Run-Server "local h=CT.Host() if IsValid(CT.k) then CT.k:Remove() end h:Give('weapon_hg_faultywiring') h:SelectWeapon('weapon_hg_faultywiring') local k=ents.Create('weapon_sogknife') k:SetPos(h:GetPos()+Vector(-34,0,12)) k:Spawn() CT.k=k timer.Simple(0.8,function() h:SetEyeAngles((k:WorldSpaceCenter()-h:EyePos()):Angle()) end)" 1.7
    Run-Client "CT.Key('attack',0.15) timer.Simple(1.6,function() CT.Key('attack2',0.15) end)" 2.1
    Run-Server "local k,h=CT.k,CT.Host() CT.Log('stopped: wired',k:GetNWBool('hgFaultyWired',false),'visible',not k:GetNoDraw(),'has wire',h:HasWeapon('weapon_hg_faultywiring'))" 0.1
    Full-Sheet rg "$sp\body_rig1.jpg" 300 4 0.1 0.9
    Full-Sheet rt "$sp\body_rig3.jpg" 260 4 0.2 0.8
    # the sparks of a rigged one
    Clear-Shots 'sk'
    Run-Server "hg.RigFaultyWeapon(CT.k,CT.Host())" 0.2
    Run-Client "for i=1,3 do timer.Simple(0.1+i*0.08,function() CT.Shot('sk_'..i,ents.FindByClass('weapon_sogknife')[1],90,30,10) end) end" 0
    Run-Server "hg.FaultySparks(CT.k)" 0.6
    Full-Sheet sk "$sp\body_spark.jpg" 240 3 0.2 0.8
  }

  Sec 'saw' {
    Clear-Shots 'sw'
    Run-Server $place 1
    Run-Server "local h,b=CT.Host(),CT.Bot(1) h:Give('weapon_fiberwire') h:SelectWeapon('weapon_fiberwire') b:SetPos(h:GetPos()+Vector(-42,0,0)) b:SetEyeAngles(Angle(0,180,0)) h:SetEyeAngles(Angle(2,180,0))" 1.8
    Run-Client "CT.Key('attack',0.2)" 1.9
    Run-Server "local w=CT.Host():GetActiveWeapon() CT.Log('strangling',w.GetStrangling and w:GetStrangling())" 0.8
    Run-Client "CT.Screen('sw_00') for i=1,18 do timer.Simple(i*0.3,function() CT.Key('use',0.1) end) end for i=1,7 do timer.Simple(i*0.52+0.1,function() CT.Screen(string.format('sw_%02d',i)) end) end" 2
    Run-Server "local w=CT.Host():GetActiveWeapon() CT.Log('saw at 2s',w:GetNW2Float('hgSaw',-1),'strokes',w:GetNW2Int('hgSawN',-1))" 3.4
    Run-Server "local w,b=CT.Host():GetActiveWeapon(),CT.Bot(1) CT.Log('end saw',w:GetNW2Float('hgSaw',-1),'strangling',w:GetStrangling(),'neck',b.ZC_Neck and true or false,'arterial',b.organism and #(b.organism.arterialwounds or {}),'alive',b:Alive())" 0.1
    Full-Sheet sw "$sp\body_saw.jpg" 300 4 0.1 0.9
  }

  Sec 'bandage' {
    # the mouse: a hand going round at a given speed, easing off in a wave of pain if told to
    Run-Client "CT.om=CT.om or {input.GetCursorPos,input.IsMouseDown} CT.ma=0 CT.mt=SysTime() function CT.Wrap(on,sp,careful) CT.spin=on and sp or nil CT.careful=careful CT.wrapAt=CurTime() CT.lost=0 end input.IsMouseDown=function(k) if CT.spin and k==MOUSE_LEFT then return true end return CT.om[2](k) end input.GetCursorPos=function() if not CT.spin then return CT.om[1]() end local w=LocalPlayer():GetActiveWeapon() local n=SysTime() if n~=CT.mt then local d=math.min(n-CT.mt,0.05) CT.mt=n local pw=w.MinigamePulseAt and RealTime()-w.MinigamePulseAt or 9 if not (CT.careful and pw>0.3 and pw<0.95) then CT.ma=CT.ma+d*CT.spin end if w.MinigameSlipAt~=CT.ls then CT.ls=w.MinigameSlipAt if CT.ls then CT.lost=CT.lost+1 end end end local a=math.rad(CT.ma) return ScrW()/2+math.cos(a)*ScrH()*0.2,ScrH()/2+math.sin(a)*ScrH()*0.2 end" 0.1
    $i=0
    foreach($c in @(@('small',3,0,'false',4),@('massive',110,60,'true',34))){
      $nm=$c[0]; Clear-Shots "bd$nm"
      Run-Server $place 1
      Run-Server "local h=CT.Host() h:GodEnable() h:Give('weapon_bandage_sh') h:SelectWeapon('weapon_bandage_sh') hg.organism.AddWoundManual(h,$($c[1]),Vector(0,0,0),Angle(0,0,0),'ValveBiped.Bip01_L_Forearm',CurTime()) h.organism.pain=$($c[2]) timer.Create('ct_pain',0.2,$([int]($c[4]*5)),function() if h.organism then h.organism.pain=$($c[2]) h.organism.shock=0 h.organism.blood=5000 end end)" 1.6
      Run-Client "local w=LocalPlayer():GetActiveWeapon() CT.Log('$nm weapon',w:GetClass()) w:StartMinigame(1) CT.Log('$nm needs',w.MinigameRequired,'wound',w.MinigameWound,'bone',w.MinigameBone,'active',w.MinigameActive) CT.Wrap(true,240,$($c[3])) hook.Add('Think','ct_w',function() if not w.MinigameActive then hook.Remove('Think','ct_w') CT.Log('$nm done after',math.Round(CurTime()-CT.wrapAt,2),'lost grip',CT.lost) CT.Wrap(false) return end local f=w.MinigameProgress/w.MinigameRequired CT.sh=CT.sh or 0 if f>=CT.sh*0.24 then CT.Screen('bd${nm}_'..CT.sh) CT.sh=CT.sh+1 end end) CT.sh=0" 0.2
      Run-Server "local h=CT.Host() local s=h.hgWrap CT.Log('$nm server session',s and s.time,'drain',s and s.drain,'cloth',h:GetActiveWeapon().modeValues[1],'wounds',#h.organism.wounds,h.organism.wounds[1] and h.organism.wounds[1][1])" $c[4]
      Run-Server "local h=CT.Host() local w=h:GetWeapon('weapon_bandage_sh') CT.Log('$nm after cloth',IsValid(w) and w.modeValues[1],'wounds',#h.organism.wounds,h.organism.wounds[1] and h.organism.wounds[1][1])" 0.1
      Full-Sheet "bd$nm" "$sp\body_band_$nm.jpg" 330 5 0.2 0.8
    }
    # a cheat: starts and is done at once
    Run-Server $place 1
    Run-Server "local h=CT.Host() h:GodEnable() h:Give('weapon_bandage_sh') h:SelectWeapon('weapon_bandage_sh') hg.organism.AddWoundManual(h,60,Vector(0,0,0),Angle(0,0,0),'ValveBiped.Bip01_L_Forearm',CurTime())" 1.4
    Run-Client "local l=LocalPlayer() local w=l:GetActiveWeapon() net.Start('BandageMinigameStart') net.WriteEntity(w) net.WriteEntity(l) net.WriteUInt(1,3) net.WriteString('ValveBiped.Bip01_L_Forearm') net.SendToServer() timer.Simple(0.3,function() net.Start('BandageMinigameComplete') net.WriteEntity(w) net.WriteInt(1,3) net.WriteEntity(l) net.WriteString('') net.SendToServer() end)" 1.3
    Run-Server "local h=CT.Host() CT.Log('cheat: cloth',h:GetActiveWeapon().modeValues[1],'wound',h.organism.wounds[1] and h.organism.wounds[1][1])" 0.1
  }

  Sec 'blood' {
    Clear-Shots 'bl'; Clear-Shots 'bw'
    Run-Server $place 1.2
    Run-Client "RunConsoleCommand('screendamage_test','0.8','mouth') timer.Simple(0.3,function() CT.Screen('bl_0') hook.Run('PostCleanupMap') hg.ScreenBlood(0.8,2) end) timer.Simple(0.7,function() CT.Screen('bl_1') end)" 0.9
    Run-Server "CT.Host():SetNWFloat('hg_nosewipe_at',CurTime())" 0
    Run-Client "timer.Simple(0.9,function() CT.Screen('bl_2') end) timer.Simple(1.5,function() CT.Screen('bl_3') end)" 1.9
    Full-Sheet bl "$sp\body_blood.jpg" 330 4
    Run-Server "CT.Host():SetNWFloat('hg_nosewipe_at',0)" 0.1
    Run-Client "hook.Run('PostCleanupMap') for i=1,6 do hg.ScreenBlood(1) end CT.Screen('bw_00') local at0=LocalPlayer():GetNWFloat('hg_facewipe_at',0) local t=CurTime() hook.Add('Think','ct_fw',function() local at=LocalPlayer():GetNWFloat('hg_facewipe_at',0) if at~=at0 then hook.Remove('Think','ct_fw') CT.Log('face wipe after',math.Round(CurTime()-t,2)) for i=1,7 do timer.Simple(i*0.24,function() if i<=5 then CT.Screen(string.format('bw_%02d',i)) end CT.Shot(string.format('bv_%02d',i),LocalPlayer(),205,52,20) end) end elseif CurTime()>t+4 then hook.Remove('Think','ct_fw') CT.Log('NO face wipe') end end)" 4.2
    if(gci "$gd\bw_*.jpg"){ Full-Sheet bw "$sp\body_wipe1.jpg" 330 3 }
    if(gci "$gd\bv_*.jpg"){ Full-Sheet bv "$sp\body_wipe3.jpg" 240 7 0.25 0.75 }
  }

  Sec 'choke' {
    Run-Server "RunConsoleCommand('hg_choke_bots_escape','0')" 0
    foreach($tr in 'false','true'){
      Run-Server $place 1.1
      Run-Server "local b=CT.Bot(1) b.isTraitor=$tr local h=CT.Host() CT.Host():GodEnable() CT.ck=nil timer.Create('ct_c',0.1,220,function() local held=h:GetNWBool('BeingChoked',false) if held and not CT.ck then CT.ck=CurTime() elseif CT.ck and not held then CT.Log('traitor $tr free after',math.Round(CurTime()-CT.ck,1),'out cold',h.organism.otrub) CT.ck=nil timer.Remove('ct_c') end end)" 0.1
      Run-Client "RunConsoleCommand('choke_test','me') for i=1,150 do timer.Simple(1.6+i*0.12,function() CT.Key('use',0.05) end) end" 19.5
      Run-Server "CT.Log('traitor $tr still held',CT.ck and math.Round(CurTime()-CT.ck,1)) CT.Host():ConCommand('choke_test stop') timer.Remove('ct_c')" 0.4
    }
  }
  "=== log lines"; Get-Content "$gd\out_sv.txt","$gd\out_cl.txt" -ErrorAction Ignore | ?{ $_ -match 'submaterials|holds|wired|strangling|saw|small|massive|cheat|wipe|traitor|DROPPED|SWITCH|homigrad/|sandbox/' } | select -Unique
  "=== errors"; Get-Errors | select -First 25
} finally { Close-Mine; "total $([int]((Get-Date)-$t0).TotalSeconds)s" }
