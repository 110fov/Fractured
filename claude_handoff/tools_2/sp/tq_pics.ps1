. "$PSScriptRoot\tq.ps1"
Add-Type -Path "$PSScriptRoot\Pic2.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus -ErrorAction Stop
$out="$content\materials\vgui\fractured"; $zero=New-Object Numerics.Vector3 0,0,0
function Shot-Pic($w,$h,$layers,$file){ $W2=$w*3;$H2=$h*3; $px=New-Object 'int[]' ($W2*$H2); $zb=New-Object 'float[]' ($W2*$H2); [Array]::Fill($zb,[float]1e9)
 foreach($l in $layers){ $r=$l.m.Dump(); $mn=New-Object 'Collections.Generic.List[string]'; foreach($x in $r.Item1){ $mn.Add([string]$x) }; [Pic2]::Put($px,$zb,$W2,$H2,$r.Item2,$mn,$tex,$l.yaw,$l.pitch,$l.s*3,$l.x*3,$l.y*3,$(if($l.at){$l.at}else{$zero}),[float]$l.roll) }
 $b=[Pic2]::Done($px,$W2,$H2,3); $b.Save($file,[Drawing.Imaging.ImageFormat]::Png); $b }
$a=Shot-Pic 256 256 @(@{m=[Tq]::Shears(1);yaw=0;pitch=90;s=27;x=128;y=128;roll=0}) "$out\shears_a.png"
$b=Shot-Pic 256 256 @(@{m=[Tq]::Shears(-1);yaw=0;pitch=90;s=27;x=128;y=128;roll=0}) "$out\shears_b.png"
$r=Shot-Pic 256 256 @(@{m=[Tq]::Roll();yaw=0;pitch=90;s=76;x=122;y=128;roll=0}) "$out\tourniquet_roll.png"
$i=Shot-Pic 256 128 @(@{m=[Tq]::Roll();yaw=35;pitch=34;s=32;x=88;y=64;roll=20},@{m=[Tq]::Shears(1);yaw=0;pitch=90;s=13;x=186;y=62;roll=66;at=(New-Object Numerics.Vector3 0,0,-3)},@{m=[Tq]::Shears(-1);yaw=0;pitch=90;s=13;x=186;y=62;roll=52;at=(New-Object Numerics.Vector3 0,0,-3)}) "$out\icon_tourniquet.png"
$v=New-Object Drawing.Bitmap 1024,256; $q=[Drawing.Graphics]::FromImage($v); $q.Clear([Drawing.Color]::FromArgb(90,95,100)); $q.DrawImage($a,0,0); $q.DrawImage($b,0,0); $q.DrawImage($r,260,0); $q.DrawImage($i,520,0,500,250); $v.Save("$PSScriptRoot\tqp.png")