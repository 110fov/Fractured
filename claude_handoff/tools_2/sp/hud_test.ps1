# after Boot zcity. part 1: server side effects; part 2: pictures
param([string]$part)
$me='hud'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
if(!(Test-Lock)){ "NOT MY GAME: $(gc "$sp\game.lock\owner" -ErrorAction Ignore)"; return }
function Run-Server($c,$w=0.4){ if(!(Test-Lock)){ throw "lost the lock" }; Invoke-Game sv $c $w }
function Run-Client($c,$w=0.4){ if(!(Test-Lock)){ throw "lost the lock" }; Invoke-Game cl $c $w }
Run-Server 'local h=CT.Host() if not h:Alive() or IsValid(h.FakeRagdoll) then h:KillSilent() h:Spawn() end hook.Add("HomigradDamage","ct_none",function() end) h:GodEnable() if h.organism then h.organism.godmode=true h.organism.pain=0 end h:SetPos(Vector(700,0,-139))' 1.5
Run-Client 'if ZC_AbuseSend then ZC_AbuseSend("self","heal",nil,"") end' 0.5
if($part -eq '1'){
 # never let a test unlock anything for real: log instead of saving
 Run-Server 'CT.ach=hg.achievements.SetPlayerAchievement hg.achievements.SetPlayerAchievement=function(p,k,v) CT.Log("ACH",p:Nick(),k,v) end CT.Place() CT.Log("mpl50",weapons.GetStored("weapon_mpl50")~=nil)
  for _,c in ipairs({"hg_melee_belt","weapon_hg_cleaver","weapon_hg_fubar","weapon_hg_shovel","weapon_hg_spear","weapon_hg_spear_pro","weapon_hg_kukri","weapon_hg_katana","weapon_bat"}) do if not weapons.GetStored(c) then CT.Log("no class",c) end end
  local bad={} for _,tb in ipairs({zb.modes and zb.modes.hmcd and zb.modes.hmcd.LootTable, zb.modes and zb.modes.hmcd and zb.modes.hmcd.LootTableStandard}) do for _,tier in ipairs(tb or {}) do for _,it in ipairs(tier[2] or {}) do local c=it[2] if isstring(c) and c:sub(1,7)=="weapon_" and not weapons.GetStored(c) then bad[#bad+1]=c end end end end CT.Log("loot missing",table.concat(bad," "))
  if hg.GenerateLoot then CT.Log("GenerateLoot",debug.getinfo(hg.GenerateLoot).short_src) end' 0.6
 # F6: through the real net message, on the bot, then read the result
 Run-Client 'local b for _,p in ipairs(player.GetAll()) do if p:Nick():find("Tester1") then b=p end end CT.b=b
  local q={{"speed","2"},{"jump","2.5"},{"gravity","0.5"},{"god",""},{"infammo",""},{"invisible",""}} for i,v in ipairs(q) do timer.Simple(i*0.12,function() ZC_AbuseSend("target",v[1],CT.b,v[2]) end) end' 1.1
 Run-Server 'local b=CT.Bot(1) CT.Log("speed",b:GetMaxSpeed(),b:GetRunSpeed(),"jump",b:GetNWFloat("zc_jumpmul",1),b:GetJumpPower(),"grav",b:GetGravity(),"god",b:GetNWBool("zc_god"),b.organism and b.organism.godmode,"invis",b:GetNWBool("zc_invisible"))' 0.3
 Run-Client 'ZC_AbuseSend("target","reset",CT.b,"")' 0.5
 # jump height of the host, plain and with the jump power
 foreach($m in '1','2.5'){ Run-Client "ZC_AbuseSend('self','jump',nil,'$m')" 0.5 | Out-Null; Run-Server 'local h=CT.Host() h:SetPos(Vector(700,0,-139)) CT.z0,CT.top=h:GetPos().z,0 hook.Add("Think","ctj",function() CT.top=math.max(CT.top,h:GetPos().z-CT.z0) end)' 0.6|Out-Null; Run-Client 'RunConsoleCommand("+jump") timer.Simple(0.1,function() RunConsoleCommand("-jump") end)' 1.6|Out-Null; Run-Server 'hook.Remove("Think","ctj") CT.Log("jump height",math.Round(CT.top,1),"mul",CT.Host():GetNWFloat("zc_jumpmul",1))' 0.2 }
 Run-Client 'ZC_AbuseSend("self","reset",nil,"")' 0.3
 # every other target action once, one after another, with the bot stood up between them
 $acts='heal','respawn','ragdoll','heal','freeze','freeze','bring','goto','ignite','extinguish','launch','breaklimb','heal','dislocate','heal','amputate','heal','spine','heal','concuss','heal','lobotomize','respawn','knockout','wakeup','fixbody','slap','ammo','shrink','grow','reset','mute','mute','gag','gag','bloodvomit','heal','unburn','fake','heal','breakall','heal','pain','heal','drainblood','heal','drunk','heal','shock','heal','blind','heal','strip','respawn','swap','slay','respawn','explode','respawn','implode','respawn','rocket'
 $l=($acts | %{ "'$_'" }) -join ','
 Run-Client "CT.acts={$l} for i,a in ipairs(CT.acts) do timer.Simple(i*0.3,function() if IsValid(CT.b) then ZC_AbuseSend('target',a,CT.b,'') end end) end" 0.2
 Run-Server 'local b=CT.Bot(1) local last="" hook.Add("Think","ctw",function() local o=b.organism or {} local s=string.format("alive %s rag %s otrub %s fire %s frozen %s pain %d blood %d scale %.2f lleg %s",tostring(b:Alive()),tostring(IsValid(b.FakeRagdoll)),tostring(o.otrub),tostring(b:IsOnFire()),tostring(b:IsFrozen()),math.floor((o.pain or 0)/20)*20,math.floor((o.blood or 0)/500)*500,b:GetModelScale(),tostring(o.lleg)) if s~=last then last=s CT.Log(math.Round(CurTime(),1),s) end end)' 21
 Run-Server 'hook.Remove("Think","ctw")' 0.1
 Get-Errors
}
if($part -eq '2'){
 gci "$gd\hud*_*.jpg" -ErrorAction Ignore | Remove-Item
 Run-Server 'CT.Place() local h=CT.Host() h:Give("weapon_radio") h:Give("weapon_bat") h:SelectWeapon("weapon_bat")' 1 | sls ERR
 # 1 panel, search
 Run-Client 'ZC_OpenAbusePanel() timer.Simple(0.8,function() CT.Screen("hudA_1") end)' 1.2
 Clean-Hud
 # 6 wheel: opening, hover, moving, chosen
 Run-Client 'hg.CreateRadialMenu() for i,t in ipairs({0.08,0.2,0.4,0.7}) do timer.Simple(t,function() CT.Screen("hudB_"..i) end) end timer.Simple(0.75,function() input.SetCursorPos(ScrW()/2+ScrH()*0.2,ScrH()/2-ScrH()*0.16) end) for i,t in ipairs({0.82,0.92,1.2}) do timer.Simple(t,function() CT.Screen("hudB_"..(i+4)) end) end timer.Simple(1.25,function() input.SetCursorPos(ScrW()/2-ScrH()*0.25,ScrH()/2+ScrH()*0.05) end) timer.Simple(1.5,function() CT.Screen("hudB_8") MENUPANELHUYHUY.chosen=MENUPANELHUYHUY.hovIdx MENUPANELHUYHUY:Close() end) timer.Simple(1.6,function() CT.Screen("hudB_9") end) timer.Simple(1.7,function() CT.Screen("hudB_a") end) for _,o in ipairs(hg.radialOptions) do CT.Log((tostring(o[2]):gsub("\n","|"))) end' 2.2
 Clean-Hud
 # 5 several achievements at once
 Run-Client 'local r=net.Receivers["hg_newachievement"] local rs=net.ReadString for i,a in ipairs({{"I regret nothing","homigrad/vgui/icons/achievement.png","As the traitor, end yourself"},{"Dentist","","Knock out ten teeth"},{"Off the chart","","Kill somebody whose brain is badly hurt"}}) do local k=0 net.ReadString=function() k=k+1 return a[k] end r() end net.ReadString=rs for i,t in ipairs({0.15,0.35,0.7,1.6,4.3,4.8,5.3}) do timer.Simple(t,function() CT.Screen("hudC_"..i) end) end' 6
 # 7 door
 Run-Server 'local h=CT.Host() if IsValid(CT.door) then CT.door:Remove() end local d=ents.Create("prop_door_rotating") d:SetModel("models/props_c17/door01_left.mdl") d:SetPos(Vector(770,24,-86)) d:SetAngles(Angle(0,0,0)) d:SetKeyValue("hardware","1") d:SetKeyValue("distance","90") d:SetKeyValue("speed","100") d:SetKeyValue("spawnflags","8192") d:Spawn() d:Activate() CT.door=d h:SetPos(Vector(705,0,-139)) h:SelectWeapon("weapon_hands_sh") h:SetEyeAngles(Angle(8,0,0))' 1.4
 Run-Client 'CT.Screen("hudD_1") RunConsoleCommand("+use") timer.Simple(0.1,function() RunConsoleCommand("-use") end) timer.Simple(0.5,function() CT.Screen("hudD_2") end) timer.Simple(1.8,function() CT.Screen("hudD_3") end)' 2.2
 Run-Server 'CT.door:Fire("close") timer.Simple(1.5,function() CT.door:Fire("lock") end)' 2
 Run-Client 'RunConsoleCommand("+use") timer.Simple(0.1,function() RunConsoleCommand("-use") end) timer.Simple(0.9,function() CT.Screen("hudD_4") end)' 1.2
 Run-Server 'CT.door.Nails={[0]={game.GetWorld(),3}}' 0.6
 Run-Client 'CT.Screen("hudD_5")' 0.4
 Run-Server 'CT.door:Remove()' 0.1
 Get-Errors
}
if($part -eq '3'){
 # 8 radio: bad links are refused, a Spotify song plays, seek, pause, far away, stop
 Run-Server 'local h=CT.Host() h:SetPos(Vector(700,0,-139)) h:Give("weapon_radio") h:SelectWeapon("weapon_radio")' 0.8
 Run-Client 'local old=net.ReadString local r0=net.Receivers["frac_radio"] net.Receivers["frac_radio"]=function(...) CT.inr=true r0(...) CT.inr=false end local function Ask(u) net.Start("frac_radio") net.WriteUInt(0,3) net.WriteEntity(LocalPlayer():GetWeapon("weapon_radio")) net.WriteString(u) net.SendToServer() end CT.Ask=Ask local w=LocalPlayer():GetWeapon("weapon_radio") net.ReadString=function() local s=old() if CT.inr and #s<80 then CT.Log("got",s) end return s end
  for i,u in ipairs({"javascript:alert(1)","http://127.0.0.1/a.mp3","http://192.168.0.1/","https://user@scdn.co/a.mp3","https://example.com/a.mp3","https://www.youtube.com/watch?v=abc"}) do timer.Simple((i-1)*2.2,function() Ask(u) end) end' 13.5
 Run-Client 'CT.Ask("https://open.spotify.com/track/4PTG3Z6ehGkBFwjybzWkR8")' 6
 Run-Client 'for i,s in pairs(hg.RadioList) do CT.Log(i,s.name,"host",s.url:match("//([^/]+)"),"chan",IsValid(s.chan),"len",s.len,"seek",s.seek,"at",IsValid(s.chan) and s.chan:GetTime(),"want",hg.RadioWant(s),"vol",IsValid(s.chan) and s.chan:GetVolume(),"err",s.err) end' 0.2
 Run-Server 'CT.Host():GetWeapon("weapon_radio"):PrimaryAttack() ' 1
 Run-Client 'CT.Screen("hudE_1") local s=select(2,next(hg.RadioList)) if s then net.Start("frac_radio") net.WriteUInt(5,3) net.WriteEntity(LocalPlayer():GetActiveWeapon()) net.WriteFloat(20) net.SendToServer() end timer.Simple(0.8,function() local s=select(2,next(hg.RadioList)) if s and IsValid(s.chan) then CT.Log("after seek to 20",s.chan:GetTime()) end end)' 1.2
 Clean-Hud
 # dropped and left behind
 Run-Server 'local h=CT.Host() local w=h:GetWeapon("weapon_radio") h:DropWeapon(w) timer.Simple(0.3,function() h:SetPos(Vector(2400,0,-139)) end) CT.rw=w' 1.4
 Run-Client 'local s=select(2,next(hg.RadioList)) CT.Log("far: channel",s and IsValid(s.chan))' 0.2
 Run-Server 'local h=CT.Host() h:SetPos(Vector(760,0,-139))' 3
 Run-Client 'local s=select(2,next(hg.RadioList)) CT.Log("back: channel",s and IsValid(s.chan),"at",s and IsValid(s.chan) and s.chan:GetTime(),"want",s and hg.RadioWant(s))' 0.2
 Run-Server 'CT.rw:Remove()' 0.5
 Run-Client 'CT.Log("removed: radios left",table.Count(hg.RadioList)) net.ReadString=net.ReadString' 0.2
 # 9 the lump: on the ground, thrown, in the hand
 Run-Server 'local h=CT.Host() h:SetPos(Vector(700,0,-139)) h:SetEyeAngles(Angle(30,0,0)) local e=ents.Create("ent_hg_bugbait") e:SetPos(Vector(740,0,-134)) e:Spawn() CT.lump=e CT.oldc=h.PlayerClassName h.PlayerClassName="indian" h:Give("weapon_hg_bugbait") h:SelectWeapon("weapon_hg_bugbait") local p=e:GetPhysicsObject() CT.Log("lump",e:GetModel(),e:OBBMins(),e:OBBMaxs(),"phys",IsValid(p) and p:GetMass())' 1.2
 Run-Client 'CT.Screen("hudF_1")' 0.4
 Run-Server 'local h=CT.Host() h:StripWeapon("weapon_hg_bugbait") h.PlayerClassName=CT.oldc if IsValid(CT.lump) then CT.lump:Remove() end' 0.2
 Get-Errors
}
if($part -eq '4'){
 # 3 the round start, watched, then with a knock-down in the middle
 Run-Client 'RunConsoleCommand("frac_intro_test") for i=1,10 do timer.Simple(i*0.7,function() CT.Screen(string.format("hudG_%02d",i)) end) end' 7.6
 Run-Client 'RunConsoleCommand("frac_intro_test")' 2.5
 Run-Server 'local h=CT.Host() h:GodDisable() hg.Fake(h)' 1.5
 Run-Client 'CT.Screen("hudH_1") CT.Log("view from me",EyePos():Distance(LocalPlayer():EyePos()))' 0.6
 # 5 triggers on the bot
 Run-Server 'local b,c=CT.Bot(1),CT.Bot(2) if not b:Alive() then b:Spawn() end b.isTraitor=true hook.Run("CanPlayerSuicide",b) b:Kill() timer.Simple(0.6,function() b:Spawn() b.isTraitor=false if hg.organism and hg.organism.AmputateLimb then CT.Log("head") hg.organism.AmputateLimb(b.organism,"head") end end) timer.Simple(1.6,function() if not c:Alive() then c:Spawn() end c:GodDisable() c.organism.brain=0.3 local d=DamageInfo() d:SetDamage(400) d:SetDamageType(DMG_BULLET) d:SetAttacker(b) d:SetInflictor(b) c:TakeDamageInfo(d) timer.Simple(0.5,function() if c:Alive() then c:Kill() end end) end)' 3.5
 Run-Server 'hg.achievements.SetPlayerAchievement=CT.ach or hg.achievements.SetPlayerAchievement' 0.1
 Get-Errors
}