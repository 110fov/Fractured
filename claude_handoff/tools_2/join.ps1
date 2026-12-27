# Join-Pics @('pf','pg') 'out' [width] : strips under each other
function Join-Pics($names,$out,$w=1500){
$my2='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -AssemblyName System.Drawing
$im=@($names | %{ [Drawing.Image]::FromFile("$my2\$_.jpg") }); $hh=@($im | %{ [int]($_.Height*$w/$_.Width) }); $tot=($hh | measure -Sum).Sum
$z=New-Object Drawing.Bitmap $w,$tot; $gr=[Drawing.Graphics]::FromImage($z); $gr.InterpolationMode='HighQualityBicubic'; $y=0
for($i=0;$i -lt $im.Count;$i++){ $gr.DrawImage($im[$i],0,$y,$w,$hh[$i]); $y+=$hh[$i]; $im[$i].Dispose() }
$gr.Dispose(); $z.Save("$my2\$out.jpg",[Drawing.Imaging.ImageFormat]::Jpeg); $z.Dispose() }
