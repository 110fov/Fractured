. 'C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad\mk_drop0.ps1'
$rnd=New-Object Random 5
# one board: grey-green paint over pine, worn through along the grain
$b=New-Pic 512 128 92 98 78
for($k=0;$k -lt 420;$k++){ $y=$rnd.Next(0,128);$x=$rnd.Next(-120,480);$l=$rnd.Next(60,380);$d=$rnd.Next(0,26); $gr.DrawLine((New-Object Drawing.Pen (C (74-$d) (80-$d) (62-$d) 80),1),$x,$y,($x+$l),($y+$rnd.Next(-1,2))) }
[Mdl]::Grunge($b,0.22,5,4,0.4,2.2,(C 150 118 80),0.63)
for($k=0;$k -lt 36;$k++){ $y=$rnd.Next(0,128);$x=$rnd.Next(-20,480);$l=$rnd.Next(12,120); $gr.DrawLine((New-Object Drawing.Pen (C 156 124 86 200),(1+$rnd.Next(0,2))),$x,$y,($x+$l),$y) }
foreach($x in 20,492){ foreach($y in 34,94){ $gr.FillEllipse((New-Object Drawing.SolidBrush (C 32 30 28)),($x-5),($y-5),11,11); $gr.FillEllipse((New-Object Drawing.SolidBrush (C 158 154 146)),($x-3),($y-3),5,4) } }
Save-Mat $b 'drop_board' $PHONG $false 2.6
$b=New-Pic 256 128 136 108 74; for($k=0;$k -lt 300;$k++){ $y=$rnd.Next(0,128);$x=$rnd.Next(-60,240);$l=$rnd.Next(40,220);$d=$rnd.Next(0,36); $gr.DrawLine((New-Object Drawing.Pen (C (112-$d) (84-$d) (54-$d) 90),1),$x,$y,($x+$l),($y+$rnd.Next(-1,2))) }; [Mdl]::Grunge($b,0.2,5,8); Save-Mat $b 'drop_batten' $PHONG $false 2.4
# the sign, stencilled on, with the bridges a stencil leaves, half worn off
$b=New-Object Drawing.Bitmap 512,512,([Drawing.Imaging.PixelFormat]::Format32bppArgb); $gr=[Drawing.Graphics]::FromImage($b); $gr.SmoothingMode='AntiAlias'; $gr.TextRenderingHint='AntiAlias'; $gr.Clear([Drawing.Color]::FromArgb(0,226,218,198))
$w=New-Object Drawing.SolidBrush (C 228 220 200); $r=New-Object Drawing.SolidBrush (C 182 26 20); $gr.FillEllipse($w,96,30,320,320); $gr.FillRectangle($r,220,76,72,228); $gr.FillRectangle($r,142,154,228,72)
$sf=New-Object Drawing.StringFormat; $sf.Alignment='Center'; $gr.DrawString('MEDICAL',(New-Object Drawing.Font 'Stencil',74,([Drawing.FontStyle]::Regular),([Drawing.GraphicsUnit]::Pixel)),$w,(New-Object Drawing.RectangleF 0,362,512,80),$sf); $gr.DrawString('SUPPLIES   24 KG',(New-Object Drawing.Font 'Stencil',42,([Drawing.FontStyle]::Regular),([Drawing.GraphicsUnit]::Pixel)),$w,(New-Object Drawing.RectangleF 0,440,512,60),$sf)
$n=[Mdl]::Clouds(512,512,9,5,31); $n2=[Mdl]::Clouds(512,512,60,2,7); $rect=New-Object Drawing.Rectangle 0,0,512,512; $bd=$b.LockBits($rect,'ReadWrite','Format32bppArgb'); $p=New-Object byte[] (512*512*4); [Runtime.InteropServices.Marshal]::Copy($bd.Scan0,$p,0,$p.Length)
for($i=0;$i -lt 262144;$i++){ if($n[$i]*0.65+$n2[$i]*0.35 -gt 0.585){ $p[$i*4+3]=0 } }; [Runtime.InteropServices.Marshal]::Copy($p,0,$bd.Scan0,$p.Length); $b.UnlockBits($bd)
Save-Mat $b 'drop_sign' $PHONG $true
$b=New-Pic 64 64 92 88 66; for($i=0;$i -lt 64;$i+=4){ $gr.DrawLine((New-Object Drawing.Pen (C 72 69 51),1.5),0,$i,64,$i); $gr.DrawLine((New-Object Drawing.Pen (C 104 100 76),1),$i,0,($i+2),64) }; [Mdl]::Grunge($b,0.18,4,3); Save-Mat $b 'drop_web' '' $false 1.6
$b=New-Pic 32 32 255 48 30; Save-Mat $b 'drop_lamp' "`t`"`$selfillum`" `"1`"`n"
$b=New-Pic 128 128 150 26 20; $gr.FillRectangle((New-Object Drawing.SolidBrush (C 226 218 198)),0,50,128,26); $gr.DrawString('SMOKE RED',(New-Object Drawing.Font 'Stencil',18,([Drawing.FontStyle]::Regular),([Drawing.GraphicsUnit]::Pixel)),(New-Object Drawing.SolidBrush (C 26 22 20)),8,54); [Mdl]::Grunge($b,0.2,4,12,1,1,(C 120 116 110),0.7); Save-Mat $b 'drop_can' $PHONG
# canopy cloth: four gores a turn of the texture
function Cloth($in){ $q=if($in){0.62}else{1}; $b=New-Pic 1024 512 ([int](228*$q)) ([int](218*$q)) ([int](196*$q)); foreach($i in 0,2){ $gr.FillRectangle((New-Object Drawing.SolidBrush (C ([int](186*$q)) ([int](32*$q)) ([int](26*$q)))),($i*256),0,256,512) }
 $rn=New-Object Random 8; for($k=0;$k -lt 520;$k++){ $x=$rn.Next(0,1024);$y=$rn.Next(0,512); $gr.DrawBezier((New-Object Drawing.Pen (C 24 14 10 ($rn.Next(5,17))),($rn.Next(1,9))),$x,$y,($x+$rn.Next(-9,10)),($y+40),($x+$rn.Next(-9,10)),($y+80),($x+$rn.Next(-16,17)),($y+$rn.Next(90,190))) }
 for($k=0;$k -lt 240;$k++){ $x=$rn.Next(0,1024);$y=$rn.Next(0,512); $gr.DrawBezier((New-Object Drawing.Pen (C 255 246 230 ($rn.Next(5,14))),($rn.Next(2,8))),$x,$y,($x+$rn.Next(-9,10)),($y+30),($x+$rn.Next(-9,10)),($y+60),($x+$rn.Next(-16,17)),($y+$rn.Next(60,150))) }
 for($i=0;$i -le 4;$i++){ $gr.DrawLine((New-Object Drawing.Pen (C 30 16 12 70),16),($i*256),0,($i*256),512); $gr.DrawLine((New-Object Drawing.Pen (C 60 40 30 200),3),($i*256),0,($i*256),512) }
 foreach($y in 90,180,270,360,450){ $gr.DrawLine((New-Object Drawing.Pen (C 60 44 34 90),2),0,$y,1024,$y); $gr.DrawLine((New-Object Drawing.Pen (C 255 250 236 40),2),0,($y+2),1024,($y+2)) }
 $gr.FillRectangle((New-Object Drawing.SolidBrush (C 40 26 20 90)),0,494,1024,18); [Mdl]::Grunge($b,0.1,6,5); $b }
Save-Mat (Cloth $false) 'chute_out' "`t`"`$halflambert`" `"1`"`n" $false 0.9
Save-Mat (Cloth $true) 'chute_in' "`t`"`$halflambert`" `"1`"`n" $false 0.9
# the plane: sheet metal, rivets, oil
$b=New-Pic 512 512 104 110 96; for($i=0;$i -lt 512;$i+=64){ $gr.DrawLine((New-Object Drawing.Pen (C 66 70 60),2),$i,0,$i,512); $gr.DrawLine((New-Object Drawing.Pen (C 66 70 60),2),0,$i,512,$i); for($j=0;$j -lt 512;$j+=11){ $gr.FillEllipse((New-Object Drawing.SolidBrush (C 78 82 71)),($i+5),$j,3,3); $gr.FillEllipse((New-Object Drawing.SolidBrush (C 78 82 71)),$j,($i+5),3,3) } }
[Mdl]::Grunge($b,0.24,4,6,0.6,1.6,(C 150 152 146),0.7); Save-Mat $b 'plane_skin' $PHONG $false 1.2
# two blades turning too fast to be seen
$b=New-Object Drawing.Bitmap 128,128,([Drawing.Imaging.PixelFormat]::Format32bppArgb); for($y=0;$y -lt 128;$y++){ for($x=0;$x -lt 128;$x++){ $dx=($x-63.5)/63.5;$dy=($y-63.5)/63.5;$q=[Math]::Sqrt($dx*$dx+$dy*$dy); $an=[Math]::Atan2($dy,$dx); $a=0; if($q -lt 0.98){ $a=26+34*[Math]::Pow([Math]::Abs([Math]::Cos($an*1.5+$q*0.5)),6); if($q -gt 0.9){ $a+=26 } }; $b.SetPixel($x,$y,[Drawing.Color]::FromArgb([int]$a,40,40,38)) } }
[Mdl]::Vtf($b,"$content\materials\models\fractured\plane_prop.vtf",$true); [IO.File]::WriteAllText("$content\materials\models\fractured\plane_prop.vmt","`"VertexLitGeneric`"`n{`n`t`"`$basetexture`" `"models/fractured/plane_prop`"`n`t`"`$model`" `"1`"`n`t`"`$translucent`" `"1`"`n}`n")
'textures done'