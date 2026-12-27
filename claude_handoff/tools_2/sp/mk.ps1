$ErrorActionPreference='Stop'
# model / texture / sound workshop
if(-not ('Mdl' -as [type])){ Add-Type -Path "$PSScriptRoot\Mdl.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus -ErrorAction Stop }
$gm='D:\SteamLibrary\steamapps\common\GarrysMod'; $content="$gm\garrysmod\addons\fractured content 2"; $work="$PSScriptRoot\mdlwork"; md $work -Force | out-null
# compile $m (a Mdl) to models/fractured/<name>.mdl
function Save-Mdl($m,[string]$name,[double]$mass=0.5,[string]$prop='metal',[string]$extra='',[string]$phys=''){
  $b=$name -replace '/','_'; $m.Smd("$work\$b.smd"); $m.Idle("$work\${b}_idle.smd")
  $qc="`$modelname `"fractured/$name.mdl`"`n`$body body `"$b.smd`"`n`$cdmaterials `"models/fractured/`"`n`$surfaceprop `"$prop`"`n`$sequence idle `"${b}_idle.smd`"`n`$collisionmodel `"$(if($phys){$phys}else{"$b.smd"})`" { `$mass $mass `$concave `$maxconvexpieces 8 }`n$extra"
  if($m.Bones.Count -gt 1){ $qc=$qc -replace '\$collisionmodel','$collisionjoints' -replace '\$concave.*?8 ','' ; foreach($x in $m.Bones){ $qc+="`n`$definebone `"$($x.Item1)`" `"`" $($x.Item3.X) $($x.Item3.Y) $($x.Item3.Z) 0 0 0 0 0 0 0 0 0" } ; $qc=($qc -split "`n" | ?{$_ -notmatch 'definebone'}) -join "`n" }
  [IO.File]::WriteAllText("$work\$b.qc",$qc)
  $o=& "$gm\bin\studiomdl.exe" -game "$gm\garrysmod" -nop4 -nox360 "$work\$b.qc" 2>&1
  $o | sls 'error|warning|missing|completed' | select -First 6 | %{$_.Line}
  $src="$gm\garrysmod\models\fractured\$name"; $dst="$content\models\fractured\$name"; md (Split-Path $dst) -Force | out-null
  foreach($f in (gci "$src.*" -ea 0)){ move -LiteralPath $f.FullName -Destination (Split-Path $dst) -Force }
  gci "$dst.*" | %{"$($_.Name) $($_.Length)"}
}
# material models/fractured/<name>: a picture and what else the vmt says
function Save-Mat($bmp,[string]$name,[string]$more='',[bool]$alpha=$false,[double]$bump=0,[string]$shader='VertexLitGeneric'){
  $d="$content\materials\models\fractured"; [Mdl]::Vtf($bmp,"$d\$name.vtf",$alpha)
  $v="`"$shader`"`n{`n`t`"`$basetexture`" `"models/fractured/$name`"`n`t`"`$model`" `"1`"`n"
  if($bump -gt 0){ $n=[Mdl]::Normal($bmp,$bump,1); [Mdl]::Vtf($n,"$d\${name}_n.vtf",$false,$true); $v+="`t`"`$bumpmap`" `"models/fractured/${name}_n`"`n" }
  if($alpha){ $v+="`t`"`$alphatest`" `"1`"`n" }
  [IO.File]::WriteAllText("$d\$name.vmt",$v+$more+"`n}`n")
}
function New-Pic([int]$w,[int]$h,$r,$g,$b){ $x=New-Object Drawing.Bitmap $w,$h,([Drawing.Imaging.PixelFormat]::Format32bppArgb); $q=[Drawing.Graphics]::FromImage($x); $q.Clear([Drawing.Color]::FromArgb($r,$g,$b)); $q.SmoothingMode='AntiAlias'; $q.TextRenderingHint='AntiAlias'; $script:gr=$q; $x }
function C($r,$g,$b,$a=255){ [Drawing.Color]::FromArgb($a,$r,$g,$b) }
$PHONG="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"22`"`n`t`"`$phongboost`" `"1.1`"`n`t`"`$phongfresnelranges`" `"[0.3 0.6 1]`"`n`t`"`$lightwarptexture`" `"`"`n" -replace "`t`"\`$lightwarptexture.*`n",''