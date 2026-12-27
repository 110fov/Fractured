# bot 1 says a clip; before = server code run first
function Bot-Talk($tag,$file='in1',$before='',$secs=2.8){
 $p="D:/SteamLibrary/steamapps/common/GarrysMod/garrysmod/data/claude_test/$file.raw"
 Invoke-Game cl "CT.vv={} hook.Add('Think','ct_vv',function() local b=player.GetAll()[1] for _,x in ipairs(player.GetAll()) do if x:Nick()=='Tester1' then b=x end end CT.vv[#CT.vv+1]=b:VoiceVolume() if b:IsSpeaking() then CT.vs=(CT.vs or 0)+1 end end) CT.vs=0" 0.05 | sls ERR
 Invoke-Game sv "local h,b=CT.Host(),CT.Bot(1) b:SetPos(h:GetPos()+h:GetForward()*80) $before CT.k=0 CT.sent=0 timer.Create('ct_talk',0.06,0,function() local n,uid=eightbit.TestSpeak(b:EntIndex()-1,'$p',CT.k) CT.k=CT.k+1 if not n then timer.Remove('ct_talk') print('TALKED','$tag','packets',CT.k-1,'bytes',CT.sent,'uid',CT.uid,b:UserID(),'voice',eightbit.GetVoice(b:UserID())) return end CT.sent=CT.sent+n CT.uid=uid end)" $secs | sls ERR
 Invoke-Game cl "hook.Remove('Think','ct_vv') local m,s,n=0,0,0 for _,x in ipairs(CT.vv) do m=math.max(m,x) if x>0.01 then n=n+1 end end print('HEARD','$tag','loudest',math.Round(m,3),'frames with sound',n,'of',#CT.vv,'speaking frames',CT.vs)" 0.1 | sls ERR }
