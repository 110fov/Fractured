function Knife-Film($cls){
Invoke-Game sv "local a=CT.Host() a:SetPos(Vector(560,500,-140)) local w=a:Give('$cls') CT.Log(tostring(w)) for _,x in ipairs(a:GetWeapons()) do CT.Log(x:GetClass()) end timer.Simple(0.2,function() a:SelectWeapon('$cls') end)" 1.8
Invoke-Game cl "function CT.Cap(n) hook.Add('PostRender','fps'..n,function() hook.Remove('PostRender','fps'..n) file.Write('claude_test/fp_'..n..'.jpg',render.Capture({format='jpg',quality=85,x=0,y=0,w=ScrW(),h=ScrH()})) end) end
CT.PK=LocalPlayer():GetActiveWeapon() CT.Log('wep',tostring(CT.PK),'cross',CT.PK.ChargeCross,'mode',CT.PK:GetNetVar('mode')) CT.Cap('k0')
LocalPlayer():ConCommand('+attack') timer.Simple(0.5,function() CT.Cap('k1') if CT.PK.GetChargeKind then CT.Log('kind',CT.PK:GetChargeKind()) end end) timer.Simple(1.0,function() CT.Cap('k2') end) timer.Simple(1.15,function() CT.Shot('ko_1',LocalPlayer(),25,75,20) end) timer.Simple(1.3,function() LocalPlayer():ConCommand('-attack') end) for i=1,6 do timer.Simple(1.3+i*0.07,function() CT.Cap('k'..(2+i)) end) end" 2.6
Tile @('k0','k1','k2','k3','k4','k5','k6','k7','k8') "$sp\knife.jpg" 3 480 270 }
