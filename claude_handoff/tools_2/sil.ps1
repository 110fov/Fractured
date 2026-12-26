Add-Type -AssemblyName System.Drawing
$out='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\fractured content 2\materials\frac_deathreport'
New-Item -ItemType Directory -Force $out | Out-Null
$S=2.0; $W=510; $H=1344
# points in design units, x from the middle line (590), y as is; right side only
function P($a){ $r=@(); for($i=0;$i -lt $a.Count;$i+=2){ $r+=New-Object Drawing.PointF ([single](($a[$i]+590-462.5)*$S)),([single](($a[$i+1]-60)*$S)) }; ,[Drawing.PointF[]]$r }
function Mir($a){ $r=@(); for($i=0;$i -lt $a.Count;$i+=2){ $r+=-$a[$i]; $r+=$a[$i+1] }; ,$r }
function Sym($a){ $l=@(); for($i=$a.Count-2;$i -ge 0;$i-=2){ if([Math]::Abs($a[$i]) -gt 0.01){ $l+=-$a[$i]; $l+=$a[$i+1] } }; ,($a+$l) }
$head=Sym @(0,62, 15,64, 27,73, 33,90, 32,108, 28,124, 21,137, 17,143, 18,156, 24,168, 34,176, 0,186)
$chest=Sym @(0,170, 20,170, 38,176, 58,183, 70,192, 73,206, 67,226, 63,250, 60,280, 56,312, 53,332, 38,344, 0,346)
$stom=Sym @(0,322, 40,322, 54,330, 54,352, 57,378, 62,402, 65,428, 62,446, 40,450, 14,450, 0,448)
$arm=@(58,183, 74,187, 85,198, 91,216, 94,244, 97,272, 103,300, 108,330, 112,362, 116,388, 121,404, 123,424, 119,442, 111,454, 103,452, 100,436, 99,414, 98,394, 92,366, 85,336, 78,306, 73,276, 69,248, 64,224, 60,204)
$leg=@(3,452, 34,446, 64,432, 67,458, 65,496, 60,536, 54,566, 55,592, 55,622, 48,656, 42,686, 43,704, 53,718, 57,728, 44,732, 24,731, 19,720, 21,700, 19,672, 16,636, 17,602, 20,574, 16,540, 9,500)
$parts=@{ head=$head; chest=$chest; stomach=$stom; rightarm=$arm; leftarm=(Mir $arm); rightleg=$leg; leftleg=(Mir $leg) }
$prev=New-Object Drawing.Bitmap $W,$H; $pg=[Drawing.Graphics]::FromImage($prev); $pg.Clear([Drawing.Color]::FromArgb(224,218,203))
foreach($n in $parts.Keys){
 $b=New-Object Drawing.Bitmap $W,$H,([Drawing.Imaging.PixelFormat]::Format32bppArgb); $gr=[Drawing.Graphics]::FromImage($b); $gr.SmoothingMode='AntiAlias'; $gr.PixelOffsetMode='HighQuality'
 $gr.Clear([Drawing.Color]::FromArgb(0,255,255,255))
 $gr.FillClosedCurve([Drawing.Brushes]::White,(P $parts[$n]),[Drawing.Drawing2D.FillMode]::Winding,[single]0.42)
 $gr.Dispose(); $b.Save("$out\sil_$n.png",[Drawing.Imaging.ImageFormat]::Png)
 $ia=New-Object Drawing.Imaging.ImageAttributes; $m=New-Object Drawing.Imaging.ColorMatrix; $c=@{head=0.7;leftarm=0.55;rightleg=0.55}[$n]; if(!$c){$c=0.25}
 $m.Matrix00=$c;$m.Matrix11=0.22;$m.Matrix22=0.2; $ia.SetColorMatrix($m); $pg.DrawImage($b,(New-Object Drawing.Rectangle 0,0,$W,$H),0,0,$W,$H,[Drawing.GraphicsUnit]::Pixel,$ia); $b.Dispose() }
$pg.Dispose(); $s2=New-Object Drawing.Bitmap $prev,340,896; $s2.Save("$PSScriptRoot\sil.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
gci $out | %{ "$($_.Name) $($_.Length)" }

