$here='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -Path "$here\MdlTank.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
$rnd=New-Object Random 4
# glass: nearly nothing, a bit of green in it, drip marks
$b=New-Pic 128 128 168 188 172; for($k=0;$k -lt 40;$k++){ $x=$rnd.Next(0,128); $gr.DrawLine((New-Object Drawing.Pen (C 210 224 214 40),1),$x,0,$x,128) }
Save-Mat $b 'acid_glass' "`t`"`$translucent`" `"1`"`n`t`"`$alpha`" `"0.27`"`n`t`"`$nocull`" `"1`"`n`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.35 0.38 0.36]`"`n`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"70`"`n`t`"`$phongboost`" `"5`"`n`t`"`$phongfresnelranges`" `"[0.4 0.8 1]`"`n" $false 0.2
# what is left of it: the edges of broken glass are whiter
Save-Mat $b 'acid_glass_broken' "`t`"`$translucent`" `"1`"`n`t`"`$alpha`" `"0.5`"`n`t`"`$nocull`" `"1`"`n`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.4 0.44 0.42]`"`n" $false 0.2
# the acid: thin, oily yellow, darker at the bottom
$b=New-Pic 64 128 196 176 74; for($y=0;$y -lt 128;$y++){ $f=$y/128; $gr.DrawLine((New-Object Drawing.Pen (C (206-54*$f) (190-66*$f) (92-46*$f)),1),0,$y,64,$y) }
Save-Mat $b 'acid_liquid' "`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"40`"`n`t`"`$phongboost`" `"1.4`"`n`t`"`$phongfresnelranges`" `"[0.3 0.6 1]`"`n" $false 0
# screw cap: black plastic with ribs all round
$b=New-Pic 256 64 26 26 28; for($i=0;$i -lt 32;$i++){ $gr.FillRectangle((New-Object Drawing.SolidBrush (C 52 52 55)),($i*8),0,3,64); $gr.FillRectangle((New-Object Drawing.SolidBrush (C 12 12 13)),($i*8+5),0,2,64) }
[Mdl]::Grunge($b,0.18,9,3); Save-Mat $b 'acid_cap' ($PHONG) $false 2
$b=New-Pic 128 128 30 30 32; $p=New-Object Drawing.Pen (C 62 62 66),3; $gr.DrawEllipse($p,14,14,100,100); $gr.DrawEllipse($p,40,40,48,48)
[Mdl]::Grunge($b,0.25,7,8); Save-Mat $b 'acid_captop' ($PHONG) $false 2
# label: all the way round, twice the same. 512 wide = the whole way round
$b=New-Pic 1024 384 226 220 202
function T($t,$size,$x,$y,$col,$st='Bold',$f='Arial Narrow'){ $ft=New-Object Drawing.Font $f,$size,([Drawing.FontStyle]::$st),([Drawing.GraphicsUnit]::Pixel); $gr.DrawString($t,$ft,(New-Object Drawing.SolidBrush $col),$x,$y); $ft.Dispose() }
foreach($o in 0,512){ $ink=C 28 26 24; $red=C 168 30 24
  $gr.FillRectangle((New-Object Drawing.SolidBrush $red),$o,0,512,58); T 'DANGER' 50 ($o+18) 2 (C 238 232 216); T 'CORROSIVE' 30 ($o+330) 13 (C 238 232 216)
  T 'SULFURIC ACID' 60 ($o+14) 66 $ink; T 'H2SO4   96-98%' 38 ($o+16) 130 $ink 'Regular'
  T 'Causes severe burns and' 23 ($o+17) 190 $ink 'Regular'; T 'loss of sight. Never add' 23 ($o+17) 216 $ink 'Regular'; T 'water to acid.' 23 ($o+17) 242 $ink 'Regular'
  T '1000 ml' 30 ($o+17) 300 $ink; T 'LOT 4471-C' 20 ($o+150) 309 $ink 'Regular' 'Consolas'
  # the diamond: a tube dripping on a hand
  $s=$gr.Save(); $gr.TranslateTransform(($o+398),246); $gr.RotateTransform(45); $gr.FillRectangle([Drawing.Brushes]::White,-62,-62,124,124); $gr.DrawRectangle((New-Object Drawing.Pen $red,9),-60,-60,120,120); $gr.Restore($s)
  $s=$gr.Save(); $gr.TranslateTransform(($o+398),240); $k=New-Object Drawing.SolidBrush $ink; $s2=$gr.Save(); $gr.TranslateTransform(-26,-26); $gr.RotateTransform(-22); $gr.FillRectangle($k,-26,-7,44,14); $gr.Restore($s2)
  foreach($q in 0,14,28){ $gr.FillEllipse($k,-4,(-22+$q),7,10) }; $gr.FillRectangle($k,-40,28,78,9); $gr.FillPie($k,-16,14,30,26,180,180); $gr.FillEllipse([Drawing.Brushes]::White,-8,20,14,12); $gr.Restore($s)
  # it ran down there once
  for($i=0;$i -lt 5;$i++){ $x=$o+$rnd.Next(20,480); $h=$rnd.Next(60,300); $gr.DrawLine((New-Object Drawing.Pen (C 128 84 30 70),($rnd.Next(4,12))),$x,0,$x,$h) } }
[Mdl]::Grunge($b,0.22,8,12); $b.RotateFlip([Drawing.RotateFlipType]::RotateNoneFlipY); Save-Mat $b 'acid_label' '' $false 0.4; $b.Save("$here\acid_label.png")
# bottle: base at z 0. r 1.85, neck 1.05, standing 6.75 without the cap. (outside, wall, bottom)
$x=New-Object Mdl
$x.Lathe('acid_liquid',[double[]]@(0,0.22, 1.5,0.22, 1.68,0.42, 1.7,4.0, 1.68,4.02, 0,4.02),24,0,1,0,1)
$x.Lathe('acid_label',[double[]]@(1.885,0.95, 1.885,3.65),32,0,1,1,0)
$x.Lathe('acid_glass',[double[]]@(0,0.0, 1.55,0.0, 1.8,0.18, 1.86,0.5, 1.86,4.35, 1.74,4.85, 1.35,5.3, 1.08,5.6, 1.02,5.8, 1.02,6.55, 1.12,6.6, 1.12,6.75, 0.9,6.75, 0.88,5.7),28,0,2,0,2,50)
$b=New-Object Mdl; $b.Push(); $b.Move(0,0,3.4); $b.Box('acid_glass',3.5,3.5,6.7); $b.Pop(); $b.Smd("$work\acid_phys.smd"); "jar tris $($x.Count)"
Save-Mdl $x 'acid_jar' 1.6 'glass' '' 'acid_phys.smd' | sls 'rror|\.mdl'
$x=New-Object Mdl; $x.Lathe('acid_cap',[double[]]@(1.18,0, 1.32,0, 1.34,0.06, 1.34,0.8, 1.25,0.9),32,0,1,1,0); $x.Lathe('acid_captop',[double[]]@(1.25,0.9, 0,0.92),32,0,1,0,1); $x.Lathe('acid_captop',[double[]]@(0,0.7, 1.16,0.7, 1.18,0),24,0,1,0,1)
$b=New-Object Mdl; $b.Push(); $b.Move(0,0,0.45); $b.Box('acid_cap',2.4,2.4,0.9); $b.Pop(); $b.Smd("$work\acidcap_phys.smd"); Save-Mdl $x 'acid_cap' 0.05 'plastic' '' 'acidcap_phys.smd' | sls 'rror|\.mdl'
# pieces of the wall, middle in the origin; with jagged ends. arc degrees, height
$i=0; foreach($d in @(80,3.2,3),@(55,2.2,9),@(110,2.0,14),@(38,3.6,21)){ $i++; $x=New-Object Mdl; $r=New-Object Random $d[2]; $N=7; $arc=$d[0]*[Math]::PI/180; $top=@();$bot=@(); for($k=0;$k -le $N;$k++){ $edge=[Math]::Min(1,[Math]::Min($k,$N-$k)*0.55+0.12); $top+=$edge*$d[1]/2*(0.45+0.75*$r.NextDouble()); $bot+=-$edge*$d[1]/2*(0.45+0.75*$r.NextDouble()) }
  $t=New-Object 'System.Collections.Generic.List[double]'
  foreach($rr in 1.86,1.72){ for($k=0;$k -lt $N;$k++){ $a0=($k/$N-.5)*$arc;$a1=(($k+1)/$N-.5)*$arc; $P=@(@($a0,$bot[$k]),@($a1,$bot[$k+1]),@($a1,$top[$k+1]),@($a0,$top[$k])) ; $ix=$(if($rr -gt 1.8){0,1,2,0,2,3}else{0,2,1,0,3,2})
    foreach($q in $ix){ foreach($v in ($rr*[Math]::Cos($P[$q][0])-1.8),($rr*[Math]::Sin($P[$q][0])),$P[$q][1],($P[$q][0]),($P[$q][1]/4)){ $t.Add($v) } } } }
  $x.Tris('acid_glass_broken',$t.ToArray()); $w=2*1.8*[Math]::Sin([Math]::Min($arc/2,1.5)); $b=New-Object Mdl; $b.Push(); $b.Move(-0.3,0,0); $b.Box('acid_glass',0.7,$w,($d[1]*0.7)); $b.Pop(); $b.Smd("$work\acids$i.smd"); Save-Mdl $x "acid_shard$i" 0.2 'glass' '' "acids$i.smd" | sls 'rror|\.mdl' }

