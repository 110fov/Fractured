. "$PSScriptRoot\stump.ps1"
Save-Mat $tex['stump_gut'] 'stump_gut' ($PH -f 30,2.2) $false 1.2
foreach($k in 'legs','top'){ $m=[Stump]::Waist($k -eq 'legs'); $b="waist_$k"; $m.Smd("$work\$b.smd"); $m.Idle("$work\${b}_idle.smd")
  [IO.File]::WriteAllText("$work\$b.qc","`$modelname `"fractured/$b.mdl`"`n`$body body `"$b.smd`"`n`$cdmaterials `"models/fractured/`"`n`$cdmaterials `"models/zcity/headboom/`"`n`$surfaceprop `"flesh`"`n`$sequence idle `"${b}_idle.smd`"`n")
  $o=& "$gm\bin\studiomdl.exe" -game "$gm\garrysmod" -nop4 -nox360 "$work\$b.qc" 2>&1; $o | sls 'error|warning|missing|completed' | select -First 6 | %{$_.Line}
  gci "$gm\garrysmod\models\fractured\$b.*" | %{ move -LiteralPath $_.FullName -Destination "$content\models\fractured" -Force }; gci "$content\models\fractured\$b.*" | %{"$($_.Name) $($_.Length)"} }