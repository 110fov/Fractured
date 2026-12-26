Add-Type -Path "$PSScriptRoot\Mdl.cs","$PSScriptRoot\Rd.cs","$PSScriptRoot\Stump.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus,System.Text.Encoding.Extensions -ErrorAction Stop
. "$PSScriptRoot\mk.ps1"; . "$PSScriptRoot\rd.ps1"
$rd=[Rd]::Load((Find-Content 'models/gleb/zcity/headboom.mdl')); $tx=Get-Tex $rd; $old=$tx['meatcapgore01']
$f=New-Object Collections.Generic.List[float]
foreach($t in $rd.tris){ $lo=[Math]::Min($t.t[0].Y,[Math]::Min($t.t[1].Y,$t.t[2].Y)); if($lo -gt 0.515){continue}; for($i=0;$i -lt 3;$i++){ $p=$t.p[$i];$n=$t.n[$i];$u=$t.t[$i]; $f.AddRange([float[]]($p.X,$p.Y,$p.Z,$n.X,$n.Y,$n.Z,$u.X,$u.Y)) } }
$sleeve=$f.ToArray()
$bf=[Drawing.Imaging.PixelFormat]::Format32bppArgb
function Noise-Pic($r,$g,$b,$amt,$cells,$seed,$sx=1,$sy=1){ $x=New-Pic 256 256 $r $g $b; [Mdl]::Grunge($x,$amt,$cells,$seed,$sx,$sy); $x }
$PH="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"{0}`"`n`t`"`$phongboost`" `"{1}`"`n`t`"`$phongfresnelranges`" `"[0.35 0.7 1]`"`n`t`"`$phongtint`" `"[1 .75 .72]`"`n"
# the picture of the cut, bigger and with more in it
$cap=New-Object Drawing.Bitmap 512,512,$bf; $q=[Drawing.Graphics]::FromImage($cap); $q.InterpolationMode='HighQualityBicubic'; $q.PixelOffsetMode='HighQuality'; $q.Clear([Drawing.Color]::FromArgb(60,8,4)); $im=New-Object Drawing.Imaging.ImageAttributes; $cm=New-Object Drawing.Imaging.ColorMatrix; $cm.Matrix00=1.18;$cm.Matrix11=0.88;$cm.Matrix22=0.9;$cm.Matrix33=0;$cm.Matrix43=1; $im.SetColorMatrix($cm); $im.SetWrapMode('TileFlipXY'); $q.DrawImage($old,(New-Object Drawing.Rectangle 0,0,512,512),128,130,128,126,'Pixel',$im); $q.Dispose()
[Mdl]::Grunge($cap,0.34,24,5); [Mdl]::Grunge($cap,0.16,60,6)
$tex=New-Object 'Collections.Generic.Dictionary[string,Drawing.Bitmap]'; $tex['meatcapgore01']=$old; $tex['stump_cap']=$cap
$m1=Noise-Pic 70 9 6 0.7 5 3 4 0.6; [Mdl]::Grunge($m1,0.3,18,8); [Mdl]::Grunge($m1,0.2,5,9,1,1,(C 122 52 38),0.66); $tex['stump_meat']=$m1
$b1=Noise-Pic 186 156 116 0.24 5 21; [Mdl]::Grunge($b1,0.2,4,22,1,1,(C 88 14 9),0.52); $tex['stump_bone']=$b1
$p1=Noise-Pic 158 84 72 0.3 7 31 1 3; [Mdl]::Grunge($p1,0.2,4,32,1,1,(C 96 12 10),0.5); $tex['stump_pipe']=$p1
$t1=Noise-Pic 206 190 156 0.12 5 41; [Mdl]::Grunge($t1,0.15,4,42,1,1,(C 112 24 16),0.56); $tex['stump_tooth']=$t1
$g1=Noise-Pic 138 50 48 0.22 30 51; [Mdl]::Grunge($g1,0.2,4,52,1,1,(C 88 11 11),0.55); $tex['stump_tongue']=$g1
$r1=Noise-Pic 156 92 84 0.5 7 61; [Mdl]::Grunge($r1,0.25,4,62,1,1,(C 96 12 12),0.52); $tex['stump_brain']=$r1
$s1=Noise-Pic 74 18 14 0.6 9 71 3 1; [Mdl]::Grunge($s1,0.4,40,72); $tex['stump_scalp']=$s1
$u1=Noise-Pic 138 62 54 0.4 6 81 1 2; [Mdl]::Grunge($u1,0.2,4,82,1,1,(C 82 10 9),0.75); [Mdl]::Grunge($u1,0.16,30,83); $tex['stump_gut']=$u1
