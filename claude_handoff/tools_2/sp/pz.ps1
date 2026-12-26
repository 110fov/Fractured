. "$PSScriptRoot\lj.ps1" | Out-Null
$G='C:\Users\Dante\OneDrive\Documents\GitHub'; $van='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\lua'
function Run-L($t,$n='r'){ [LJ]::Run($t,$n) }
[void](Run-L ([IO.File]::ReadAllText("$PSScriptRoot\gmock1.lua")) 'gmock1'); [void](Run-L ([IO.File]::ReadAllText("$PSScriptRoot\gmock2.lua")) 'gmock2')
foreach($e in 'math','table','string','angle','vector','math\ease'){ $p="$van\includes\extensions\$e.lua"; if(Test-Path $p){ $r=Run-L ([IO.File]::ReadAllText($p)) $e; if($r){"ext $e : $r"} } }
$tp=[IO.File]::ReadAllText("$G\lua\homigrad\cl_tpik.lua").Replace("`r`n","`n"); $bn=[IO.File]::ReadAllText("$G\lua\homigrad\cl_bones.lua")
$a=$tp.IndexOf('-- Rotates a bone, with everything attached to it'); $b=$tp.IndexOf('-- Procedural right-leg kick for player models'); $x=$tp.Substring($a,$b-$a)
$a=$tp.IndexOf('local function backward(final'); $b=$tp.IndexOf('-- fractured: the elbow only needs'); $y=$tp.Substring($a,$b-$a)
"tpik: "+(Run-L ("CLIENT=true SERVER=false hg=hg or {}`n"+$x+"`n"+$y+"`nhg.IKS=solve return ''") 'tpik')
foreach($f in 'cl_fist_pose','cl_kick_pose'){ $e=[LJ]::LoadG([IO.File]::ReadAllText("$G\lua\homigrad\$f.lua"),$f,'F_'); if($e){"COMPILE $e"}else{ "$f "+(Run-L 'F_() return ""') } }
foreach($q in @("cl_frac_hands","FH_"),@("cl_melee_inspect","MIF_")){ $e=[LJ]::LoadG([IO.File]::ReadAllText("$G\lua\homigrad\$($q[0]).lua"),$q[0],$q[1]); if($e){"COMPILE $e"} }
$r=Run-L ([IO.File]::ReadAllText("$PSScriptRoot\$($args[0]).lua")) 'scn'
[IO.File]::WriteAllText("$PSScriptRoot\o_$($args[0]).txt",$r); ($r -split "`n") | ?{$_ -notmatch '^P '} | select -First 60
foreach($v in 'side','front'){ if($r -match '(?m)^P '){ & "$PSScriptRoot\draw.ps1" "$PSScriptRoot\o_$($args[0]).txt" "$PSScriptRoot\o_$($args[0])_$v.png" $v } }
