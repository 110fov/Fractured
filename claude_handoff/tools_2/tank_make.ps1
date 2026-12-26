$here='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -Path "$here\MdlTank.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
New-Item -ItemType Directory -Force "$content\materials\fractured\oil" | out-null
1..3 | %{ $b=[Tank]::Puddle(256,(10+$_*7)); $b.Save("$content\materials\fractured\oil\puddle$_.png",[Drawing.Imaging.ImageFormat]::Png) }
$b=[Tank]::Scorch(256,5); $b.Save("$content\materials\fractured\oil\scorch.png",[Drawing.Imaging.ImageFormat]::Png)
$PH="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"{0}`"`n`t`"`$phongboost`" `"{1}`"`n`t`"`$phongfresnelranges`" `"[0.35 0.7 1]`"`n"
Save-Mat ([Tank]::Paint(256,3)) 'tank_paint' ($PH -f 18,0.7) $false 1.4
Save-Mat ([Tank]::Steel(256,4)) 'tank_steel' ($PH -f 30,1.6) $false 1.6
$i=0; foreach($d in @(5.5,95,9,.28,1,11),@(5.5,42,13,.3,1.4,12),@(6,150,6.5,.24,.7,13),@(5,60,5.5,.34,1.6,14)){ $i++; $x=New-Object Mdl; [Tank]::Shard($x,$d[0],$d[1],$d[2],$d[3],$d[4],$d[5]); "shard$i tris $($x.Count)"
 $b=New-Object Mdl; $wd=2*$d[0]*[Math]::Sin([Math]::Min($d[1]/2,90)*[Math]::PI/180); $dp=$d[0]*(1-[Math]::Cos($d[1]/2*[Math]::PI/180))+0.6; $b.Push(); $b.Move((-$dp/2+0.2),0,0); $b.Box('tank_steel',$dp,$wd,($d[2]*0.95)); $b.Pop(); $b.Smd("$work\shard_phys$i.smd"); Save-Mdl $x "tank_shard$i" 3 'metal' '' "shard_phys$i.smd" | sls 'rror|\.mdl' }
