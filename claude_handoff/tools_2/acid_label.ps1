$here='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -Path "$here\MdlTank.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
$rnd=New-Object Random 4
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

