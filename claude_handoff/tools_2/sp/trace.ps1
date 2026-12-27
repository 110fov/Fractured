function Trace-Knife($rel=1.3,$len=2.1){
Invoke-Game cl "local t0=CurTime() local last=0 local LOGT={} hook.Add('PostRender','trk',function() local p=LocalPlayer() local t=CurTime()-t0 if t>$len then hook.Remove('PostRender','trk') CT.Log(table.concat(LOGT,'\n')) return end if t-last<(t>$rel and t<$rel+0.6 and 0.03 or 0.2) then return end last=t local o=hg.viewAt or p:EyePos() local a=p:EyeAngles() local s=string.format('%.2f',t) s=s..(CT.PB or '') LOGT[#LOGT+1]=s end) LocalPlayer():ConCommand('+attack') timer.Simple($rel,function() LocalPlayer():ConCommand('-attack') end)" ($len+0.4) }


