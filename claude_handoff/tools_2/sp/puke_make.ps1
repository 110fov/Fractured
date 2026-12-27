. "$PSScriptRoot\mk.ps1"
$src=(gc "$PSScriptRoot\Puke.cs" -Raw)
$dll=[Mdl].Assembly.Location
$refs='System.Drawing.Common','System.Drawing.Primitives','System.Collections','System.Runtime','System.Runtime.InteropServices','System.Numerics.Vectors','System.Linq','System.Private.Windows.Core','System.Private.Windows.GdiPlus'
if($dll){ Add-Type -TypeDefinition $src -ReferencedAssemblies ($refs+$dll) -ErrorAction Stop } else {
 $c=[regex]::Match((gc "$PSScriptRoot\Mdl.cs" -Raw),'public static float\[\] Clouds\(').Index; $m=(gc "$PSScriptRoot\Mdl.cs" -Raw); $i=$c; $dep=0; $e=$c; do{ if($m[$i] -eq '{'){$dep++} elseif($m[$i] -eq '}'){ $dep--; if($dep -eq 0){ $e=$i; break } }; $i++ }while($true)
 $fn=$m.Substring($c,$e-$c+1); Add-Type -TypeDefinition ($src.Replace('Mdl.Clouds','PkN.Clouds')+"`npublic static class PkN { $fn }") -ReferencedAssemblies $refs -ErrorAction Stop }
$d="$content\materials\fractured\puke"; New-Item -ItemType Directory -Force $d | Out-Null
$sheet=New-Object Drawing.Bitmap 1600,680; $q=[Drawing.Graphics]::FromImage($sheet); $q.Clear([Drawing.Color]::FromArgb(120,118,112)); $x=0;$y=0
function Show($b){ $q.DrawImage($b,$script:x,$script:y,220,220); $script:x+=226; if($script:x -gt 1400){ $script:x=0;$script:y+=226 } }
$names=@{0='food';1='blood';2='bile'}
foreach($k in 0,1,2){ foreach($s in 1..3){ $b=[Puke]::Make(256,$s+$k*10,$k,$false); $nm="floor_$($names[$k])$s"; [Mdl]::Vtf($b,"$d\$nm.vtf",$true); "`"LightmappedGeneric`"`n{`n`t`"`$basetexture`" `"fractured/puke/$nm`"`n`t`"`$decal`" `"1`"`n`t`"`$translucent`" `"1`"`n`t`"`$decalscale`" `"0.16`"`n`t`"`$vertexcolor`" `"1`"`n`t`"`$vertexalpha`" `"1`"`n}`n" | Set-Content "$d\$nm.vmt"; Show $b
  $b=[Puke]::Make(256,$s+$k*10+5,$k,$true); $b.Save("$d\screen_$($names[$k])$s.png",[Drawing.Imaging.ImageFormat]::Png); Show $b } }
foreach($s in 1..2){ $b=[Puke]::Blob(64,$s+60); [Mdl]::Vtf($b,"$d\blob$s.vtf",$true); "`"UnlitGeneric`"`n{`n`t`"`$basetexture`" `"fractured/puke/blob$s`"`n`t`"`$translucent`" `"1`"`n`t`"`$vertexcolor`" `"1`"`n`t`"`$vertexalpha`" `"1`"`n}`n" | Set-Content "$d\blob$s.vmt"; Show $b }
$sheet.Save("$PSScriptRoot\puke.png"); gci $d | measure Length -Sum | %{"$($_.Count) files $([int]($_.Sum/1kb)) KB"}
