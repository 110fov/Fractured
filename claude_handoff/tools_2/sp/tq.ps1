Add-Type -Path "$PSScriptRoot\Mdl.cs","$PSScriptRoot\Rd.cs","$PSScriptRoot\Tq.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus,System.Text.Encoding.Extensions -ErrorAction Stop
. "$PSScriptRoot\mk.ps1"; . "$PSScriptRoot\rd.ps1"
$tex=New-Object 'Collections.Generic.Dictionary[string,Drawing.Bitmap]'
$b=New-Pic 256 256 138 42 34; for($i=0;$i -lt 32;$i++){ $gr.DrawLine((New-Object Drawing.Pen (C 0 0 0 ([int](16+10*($i%2)))),2),0,$i*8,256,$i*8) }; [Mdl]::Grunge($b,0.22,5,11,1,3); [Mdl]::Grunge($b,0.16,30,12,1,2,(C 178 104 92),0.7); $tex['rubber_band']=$b
$s=New-Pic 128 128 168 170 172; [Mdl]::Grunge($s,0.16,6,21,1,6); [Mdl]::Grunge($s,0.1,30,22,1,4); $tex['shears_steel']=$s
$h=New-Pic 128 128 26 27 30; [Mdl]::Grunge($h,0.3,24,31); $tex['shears_grip']=$h
$bf=[Drawing.Imaging.PixelFormat]::Format32bppArgb