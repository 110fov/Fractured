$gm='D:\SteamLibrary\steamapps\common\GarrysMod'; $out='C:\Users\Dante\OneDrive\Documents\GitHub'; $work="$sp\work"
$md="$out\models\fractured"; $mt="$out\materials\models\fractured"; foreach($d in $work,$md,$mt){ [void](New-Item -ItemType Directory -Force $d) }
foreach($n in $T.Keys){ [Mdl]::Vtf($T[$n],"$mt\$n.vtf",$false)
  $v="`"VertexLitGeneric`"`n{`n`t`"`$basetexture`" `"models/fractured/$n`"`n`t`"`$model`" `"1`"`n"
  if($NRM[$n] -gt 0){ [Mdl]::Vtf([Mdl]::Normal($T[$n],$NRM[$n],1),"$mt\${n}_n.vtf",$false,$true); $v+="`t`"`$bumpmap`" `"models/fractured/${n}_n`"`n" }
  [IO.File]::WriteAllText("$mt\$n.vmt",$v+$V[$n]+"}`n") }
$PHYS=@{ burger=@(5.6,5.6,3.3,0); sandwich=@(4.6,7.4,2.0,0); apple=@(3.7,3.7,3.2,0); banana=@(2.4,2.2,9.6,0); chocolate=@(0.8,3.9,8.4,0); tin=@(3.8,3.8,5.5,2.75); water=@(3.2,3.2,10.7,5.35); coffee=@(4,4,6.4,3.2); can=@(3.4,3.4,7.8,3.9); spoon=@(0.5,1.2,8,1.8); spoonful=@(1,1,0.5,0) }
$PROP=@{ tin='metal'; can='metal'; spoon='metal'; water='plastic'; coffee='cardboard'; chocolate='cardboard' }
foreach($n in 'burger','sandwich','apple','banana','chocolate','tin','water','coffee','can','spoon','spoonful'){
  $q=$PHYS[$n]; $x=New-M; $x.Move(0,0,$q[3]); $x.Box('food_metal',$q[0],$q[1],$q[2]); $x.Smd("$work\${n}_phys.smd"); $x.Idle("$work\${n}_idle.smd")
  $bg="`$bodygroup bites`n{`n"; $i=0; foreach($m in $SHP[$n]){ $m.Smd("$work\${n}_$i.smd"); $bg+="`tstudio `"${n}_$i.smd`"`n"; $i++ }; $bg+="}`n"
  if($n -eq 'water'){ $SHP.watercap[0].Smd("$work\water_cap.smd"); $bg+="`$bodygroup cap`n{`n`tstudio `"water_cap.smd`"`n`tblank`n}`n" }
  $pr=if($PROP[$n]){$PROP[$n]}else{'watermelon'}
  $qc="`$modelname `"fractured/food_$n.mdl`"`n$bg`$cdmaterials `"models/fractured/`"`n`$surfaceprop `"$pr`"`n$(if($n -eq 'water'){"`$mostlyopaque`n"})`$sequence idle `"${n}_idle.smd`"`n`$collisionmodel `"${n}_phys.smd`" { `$mass 0.6 }`n"
  [IO.File]::WriteAllText("$work\$n.qc",$qc)
  $o=& "$gm\bin\studiomdl.exe" -game "$gm\garrysmod" -nop4 -nox360 "$work\$n.qc" 2>&1
  $o | sls 'error|warning|missing' | select -First 4 | %{ "  $n`: $($_.Line)" }
  $fs=@(gci "$gm\garrysmod\models\fractured\food_$n.*" -EA Ignore); foreach($f in $fs){ Move-Item -LiteralPath $f.FullName -Destination $md -Force }
  "$n`: $($fs.Count) files, $([Math]::Round((gci "$md\food_$n.*" | measure Length -Sum).Sum/1KB)) KB" }
"textures: $([Math]::Round((gci "$mt\food_*" | measure Length -Sum).Sum/1MB,2)) MB"