function Cap($n){ Invoke-Game cl "hook.Add('PostRender','fps',function() hook.Remove('PostRender','fps') local d=render.Capture({format='jpg',quality=85,x=0,y=0,w=ScrW(),h=ScrH()}) file.Write('claude_test/fp_$n.jpg',d) end)" 0.25 | Out-Null }
function Film-Fists{
Invoke-Game sv "CT.BLK=false" 0 | Out-Null; Invoke-Game cl "CT.BLK=false LocalPlayer():SetEyeAngles(Angle(4,0,0))" 0.8 | Out-Null; Cap 1
Invoke-Game sv "CT.BLK=true" 0 | Out-Null; Invoke-Game cl "LocalPlayer():ConCommand('+attack2')" 0.9 | Out-Null; Cap 2
Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(45,0,0))" 0.6 | Out-Null; Cap 3
Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(82,0,0))" 0.6 | Out-Null; Cap 4
Clear-Shots 'fo'; Invoke-Game cl "LocalPlayer():SetEyeAngles(Angle(0,0,0)) timer.Simple(0.5,function() CT.Shot('fo_1',LocalPlayer(),25,70,25) CT.Shot('fo_2',LocalPlayer(),110,70,25) end)" 1.3 |Out-Null
Invoke-Game cl "CT.Log('block',LocalPlayer():GetActiveWeapon():GetBlocking()) LocalPlayer():ConCommand('-attack2')" 0.3; Full-Sheet 'fo' "$sp\x_fo.jpg" 480 2 | Out-Null
Add-Type -AssemblyName System.Drawing; $b=New-Object Drawing.Bitmap 1280,720; $gr=[Drawing.Graphics]::FromImage($b); 1..4|%{ $im=[Drawing.Image]::FromFile("$gd\fp_$_.jpg"); $gr.DrawImage($im,(($_-1)%2)*640,[Math]::Floor(($_-1)/2)*360,640,360); $im.Dispose() }; $b.Save("$sp\fp.jpg",[Drawing.Imaging.ImageFormat]::Jpeg) }

