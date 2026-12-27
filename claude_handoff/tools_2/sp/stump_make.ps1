. "$PSScriptRoot\stump.ps1"
Save-Mat $tex['stump_cap'] 'stump_cap' ($PH -f 26,1.6) $false 2.2
Save-Mat $tex['stump_meat'] 'stump_meat' ($PH -f 22,1.3) $false 2.5
Save-Mat $tex['stump_bone'] 'stump_bone' ($PH -f 16,0.5) $false 1.2
Save-Mat $tex['stump_pipe'] 'stump_pipe' ($PH -f 26,1.3) $false 1.2
Save-Mat $tex['stump_tooth'] 'stump_tooth' ($PH -f 30,1.0)
Save-Mat $tex['stump_tongue'] 'stump_tongue' ($PH -f 24,1.2) $false 1.5
Save-Mat $tex['stump_brain'] 'stump_brain' ($PH -f 26,1.5) $false 2.5
Save-Mat $tex['stump_scalp'] 'stump_scalp' ($PH -f 14,0.6) $false 2.5
foreach($k in 1..5){ $m=[Stump]::Make($k,$sleeve); $b="headboom_$k"; $m.Smd("$work\$b.smd"); $m.Idle("$work\${b}_idle.smd")
  [IO.File]::WriteAllText("$work\$b.qc","`$modelname `"fractured/$b.mdl`"`n`$body body `"$b.smd`"`n`$cdmaterials `"models/fractured/`"`n`$cdmaterials `"models/zcity/headboom/`"`n`$surfaceprop `"flesh`"`n`$sequence idle `"${b}_idle.smd`"`n")
  $o=& "$gm\bin\studiomdl.exe" -game "$gm\garrysmod" -nop4 -nox360 "$work\$b.qc" 2>&1; $o | sls 'error|warning|missing|completed' | select -First 6 | %{$_.Line}
  gci "$gm\garrysmod\models\fractured\$b.*" | %{ move -LiteralPath $_.FullName -Destination "$content\models\fractured" -Force }; gci "$content\models\fractured\$b.*" | %{"$($_.Name) $($_.Length)"} }