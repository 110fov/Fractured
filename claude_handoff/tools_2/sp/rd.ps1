# models read back and drawn without the game
if(-not ('Rd' -as [type])){ Add-Type -Path "$PSScriptRoot\Rd.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus,System.Text.Encoding.Extensions -ErrorAction Stop }
$ad='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons'
function Find-Content([string]$rel){ foreach($a in 'fractured content 2','fractured content','Fractured-main'){ $p="$ad\$a\$rel"; if(Test-Path -LiteralPath $p){ return $p } } }
# the picture of every material of a model
function Get-Tex($rd){ $d=New-Object 'Collections.Generic.Dictionary[string,Drawing.Bitmap]'
  foreach($x in $rd.mats){ foreach($q in $rd.dirs+''){ $v=Find-Content ("materials/"+($q -replace '\\','/').TrimEnd('/')+"/$x.vmt" -replace '//','/'); if(-not $v){continue}
    $s=[IO.File]::ReadAllText($v); if($s -match '(?i)"?\$basetexture"?\s+"?([^"\s]+)'){ $t=Find-Content "materials/$($matches[1] -replace '\\','/').vtf"; if($t){ $d[$x]=[Rd]::Vtf($t) } } ; break } }
  ,$d }
# views: 'yaw,pitch' ...
function Draw-Mdl([string[]]$paths,[string[]]$views,[string]$out,[int]$px=320,[double]$zoom=1.6){ $b=New-Object Drawing.Bitmap ($px*$views.Count),($px*$paths.Count),([Drawing.Imaging.PixelFormat]::Format32bppArgb); $i=0
  foreach($p in $paths){ $rd=[Rd]::Load($p); $tx=Get-Tex $rd; $j=0; foreach($v in $views){ $a=$v -split ','; [Rd]::Draw($b,$j*$px,$i*$px,$px,$rd.tris,$tx,[float]$a[0],[float]$a[1],$zoom); $j++ }; $i++ }
  $b.Save($out,[Drawing.Imaging.ImageFormat]::Png); $b.Dispose() }