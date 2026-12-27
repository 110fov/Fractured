$here='C:\Users\Dante\AppData\Local\Temp\claude\s\635335860616\scratchpad'
Add-Type -Path "$here\MdlWood.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
# crate boards: planks with nails, a stencilled cross
function Boards($cross){ $b=New-Pic 256 256 118 92 62; $rnd=New-Object Random 5
  for($i=0;$i -lt 5;$i++){ $y=$i*51.2; $v=$rnd.Next(-16,16); $gr.FillRectangle((New-Object Drawing.SolidBrush (C (122+$v) (95+$v) (64+$v))),0,$y,256,49)
    for($k=0;$k -lt 60;$k++){ $yy=$y+$rnd.Next(1,48); $x=$rnd.Next(-40,240); $l=$rnd.Next(30,160); $d=$rnd.Next(12,40); $gr.DrawLine((New-Object Drawing.Pen (C (92-$d/2) (68-$d/2) (42-$d/3) 90),1),$x,$yy,($x+$l),($yy+$rnd.Next(-1,2))) }
    $gr.FillRectangle((New-Object Drawing.SolidBrush (C 26 18 12)),0,($y+49),256,3)
    foreach($x in 12,244){ $gr.FillEllipse((New-Object Drawing.SolidBrush (C 44 40 38)),($x-3),($y+22),6,6); $gr.FillEllipse((New-Object Drawing.SolidBrush (C 150 140 130)),($x-2),($y+22),3,2) } }
  if($cross){ $w=New-Object Drawing.SolidBrush (C 226 216 196 235); $gr.FillEllipse($w,58,58,140,140); $r=New-Object Drawing.SolidBrush (C 176 28 22 240); $gr.FillRectangle($r,110,78,36,100); $gr.FillRectangle($r,78,110,100,36)
    # the stencil wore off along the grain
    for($k=0;$k -lt 130;$k++){ $x=$rnd.Next(50,200);$y=$rnd.Next(50,206); $gr.DrawLine((New-Object Drawing.Pen (C 116 90 60 170),(1+$rnd.Next(0,2))),$x,$y,($x+$rnd.Next(8,34)),$y) } }
  $b }
Save-Mat (Boards $false) 'supply_boards' '' $false 3; Save-Mat (Boards $true) 'supply_cross' '' $false 3
# canopy: eight gores, cream and red, with seams and creases
$b=New-Pic 512 256 224 212 188; for($i=0;$i -lt 8;$i+=2){ $gr.FillRectangle((New-Object Drawing.SolidBrush (C 178 34 28)),($i*64),0,64,256) }; $rnd=New-Object Random 8
for($k=0;$k -lt 260;$k++){ $x=$rnd.Next(0,512);$y=$rnd.Next(0,256); $gr.DrawLine((New-Object Drawing.Pen (C 20 14 10 ($rnd.Next(6,20))),($rnd.Next(1,5))),$x,$y,($x+$rnd.Next(-6,7)),($y+$rnd.Next(20,90))) }
for($i=0;$i -le 8;$i++){ $gr.DrawLine((New-Object Drawing.Pen (C 60 40 30 190),2),($i*64),0,($i*64),256) }; foreach($y in 60,130,200){ $gr.DrawLine((New-Object Drawing.Pen (C 80 60 50 70),1),0,$y,512,$y) }
Save-Mat $b 'supply_chute' "`t`"`$nocull`" `"1`"`n`t`"`$halflambert`" `"1`"`n" $false 0
$b=New-Pic 32 32 196 184 160; Save-Mat $b 'supply_rope' '' $false 0
$UX=[double]0;$UW=[double]20;$W='supply_boards';$X='supply_cross'
# crate 26 wide, 22 tall, standing on its bottom
$m=New-Object Mdl; $m.Push(); $m.Move(0,0,11); $m.Box($X,25,25,21,0.3,$UX); $m.Pop()
foreach($sx in -1,1){ foreach($sy in -1,1){ $m.Push(); $m.Move((12.4*$sx),(12.4*$sy),11); $m.Box($W,2.4,2.4,22.4,0.25,$UW); $m.Pop() } }
foreach($z in 1.1,20.9){ foreach($s in -1,1){ $m.Push(); $m.Move(0,(12.6*$s),$z); $m.Box($W,24,2,2.2,0.2,$UW); $m.Pop(); $m.Push(); $m.Move((12.6*$s),0,$z); $m.Box($W,2,24,2.2,0.2,$UW); $m.Pop() } }
foreach($s in -1,1){ $m.Tube('supply_rope',[double[]]@((13.4*$s),-13.4,0,(13.5*$s),0,11.4,(13.4*$s),13.4,22.4),[double[]]@(0.3,0.3,0.3),6,0.2,$false) }
$m.Tube('supply_rope',[double[]]@(-12,-12,22.3,0,0,26,12,12,22.3),[double[]]@(0.3,0.42,0.3),6,0.2,$false); $m.Tube('supply_rope',[double[]]@(12,-12,22.3,0,0,26,-12,12,22.3),[double[]]@(0.3,0.42,0.3),6,0.2,$false)
$h=New-Object Mdl; $h.Push(); $h.Move(0,0,11); $h.Box($W,27,27,22,0,0.1); $h.Pop(); $h.Smd("$work\supply_phys.smd")
Save-Mdl $m 'supply_crate' 40 'wood' '' 'supply_phys.smd'
# chute: the middle is where the ropes meet (0,0,0); the rim 58 up, 46 wide, scalloped between the seams
$m=New-Object Mdl; $d=New-Object 'System.Collections.Generic.List[double]'; $N=32;$RR=9
function Cv($i,$j){ $a=$i/$N*2*[Math]::PI; $t=$j/$RR; $th=$t*1.42; $sc=1+0.055*[Math]::Abs([Math]::Cos($a*4))*$t-0.03; $r=46*[Math]::Sin($th)*$sc; $z=58+34*[Math]::Cos($th)-34*[Math]::Cos(1.42)-3.2*(1-[Math]::Abs([Math]::Cos($a*4)))*[Math]::Pow($t,5); ,@(($r*[Math]::Cos($a)),($r*[Math]::Sin($a)),$z,($i/$N),$t) }
for($j=0;$j -lt $RR;$j++){ for($i=0;$i -lt $N;$i++){ $a=Cv $i $j;$b1=Cv ($i+1) $j;$c=Cv ($i+1) ($j+1);$e=Cv $i ($j+1); foreach($v in $a,$e,$c){ foreach($q in $v){$d.Add($q)} }; if($j -gt 0){ foreach($v in $a,$c,$b1){ foreach($q in $v){$d.Add($q)} } } } }
$m.Tris('supply_chute',$d.ToArray())
for($i=0;$i -lt 8;$i++){ $p=Cv ($i*4) $RR; $m.Tube('supply_rope',[double[]]@(0,0,0,($p[0]*0.5),($p[1]*0.5),($p[2]*0.5+0.8),$p[0],$p[1],$p[2]),[double[]]@(0.22,0.16,0.16),4,0.2,$false) }
$h=New-Object Mdl; $h.Push(); $h.Move(0,0,75); $h.Box('supply_rope',80,80,30,0,0.1); $h.Pop(); $h.Smd("$work\chute_phys.smd")
Save-Mdl $m 'supply_chute' 5 'cloth' '' 'chute_phys.smd'
# a fist, stamped in ink: seen from the front
$S=256; $b=New-Object Drawing.Bitmap $S,$S,([Drawing.Imaging.PixelFormat]::Format32bppArgb); $q=[Drawing.Graphics]::FromImage($b); $q.SmoothingMode='AntiAlias'; $q.Clear([Drawing.Color]::Transparent); $w=New-Object Drawing.SolidBrush ([Drawing.Color]::White)
function RR($x,$y,$ww,$hh,$r,$rot){ $p=New-Object Drawing.Drawing2D.GraphicsPath; $p.AddArc($x,$y,$r*2,$r*2,180,90);$p.AddArc($x+$ww-$r*2,$y,$r*2,$r*2,270,90);$p.AddArc($x+$ww-$r*2,$y+$hh-$r*2,$r*2,$r*2,0,90);$p.AddArc($x,$y+$hh-$r*2,$r*2,$r*2,90,90);$p.CloseFigure(); if($rot){ $mm=New-Object Drawing.Drawing2D.Matrix; $mm.RotateAt($rot,(New-Object Drawing.PointF ($x+$ww/2),($y+$hh/2))); $p.Transform($mm) }; $p }
$q.FillPath($w,(RR 34 50 42 92 18 -4)); $q.FillPath($w,(RR 80 40 44 100 19 -1)); $q.FillPath($w,(RR 128 42 43 98 19 2)); $q.FillPath($w,(RR 175 56 38 82 17 6))
$q.FillPath($w,(RR 40 132 164 62 20 0)); $q.FillPath($w,(RR 62 184 122 60 10 0))
$q.CompositingMode='SourceCopy'; $clear=New-Object Drawing.Pen ([Drawing.Color]::Transparent),7; $clear.StartCap='Round';$clear.EndCap='Round'; $q.DrawArc($clear,30,118,150,54,200,150); $q.CompositingMode='SourceOver'; $q.FillPath($w,(RR 44 128 112 34 16 9))
$q.CompositingMode='SourceCopy'; $q.DrawLine($clear,70,196,176,196); $rnd=New-Object Random 3; $eb=New-Object Drawing.SolidBrush ([Drawing.Color]::Transparent)
for($k=0;$k -lt 420;$k++){ $x=$rnd.Next(20,236);$y=$rnd.Next(30,250);$r=[Math]::Pow($rnd.NextDouble(),3)*7+0.8; $q.FillEllipse($eb,$x,$y,$r,($r*(0.5+$rnd.NextDouble()))) }
for($k=0;$k -lt 26;$k++){ $x=$rnd.Next(20,220);$y=$rnd.Next(40,245); $q.DrawLine((New-Object Drawing.Pen ([Drawing.Color]::Transparent),1.6),$x,$y,($x+$rnd.Next(14,60)),($y+$rnd.Next(-9,2))) }
$q.Dispose(); md "$content\materials\vgui\fractured\beatdown" -Force | out-null; $b.Save("$content\materials\vgui\fractured\beatdown\fist.png"); $b.Save("$here\fist.png")


