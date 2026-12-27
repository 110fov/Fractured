$ref='System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus' -split ','
Add-Type -Path "$sp\Mdl.cs","$my2\Gauze.cs" -ReferencedAssemblies $ref
function Sheet-Gz { $o=[Gz]::Gauze(1024,512,176,60); $o[0].Save("$my2\gz_c.png"); $o[1].Save("$my2\gz_h.png")
[Gz]::Stain(512,3).Save("$my2\gz_b.png"); [Gz]::Tape(256,64).Save("$my2\gz_t.png"); [Gz]::End(512,16).Save("$my2\gz_e.png")
$z=New-Object Drawing.Bitmap 1540,1100; $q=[Drawing.Graphics]::FromImage($z); $q.Clear([Drawing.Color]::FromArgb(70,90,60))
foreach($e in @('gz_c',0,0,1024,512),@('gz_h',0,520,512,256),@('gz_b',1030,0,500,500),@('gz_t',520,520,256,64),@('gz_e',780,520,300,300),@('old_s',0,790,384,192),@('old_e',400,790,250,250),@('old_c',1090,520,440,220)){ if(Test-Path "$my2\$($e[0]).png"){ $im=[Drawing.Image]::FromFile("$my2\$($e[0]).png"); $q.DrawImage($im,$e[1],$e[2],$e[3],$e[4]); $im.Dispose() } }
$z.Save("$my2\gz_all.png") }