function Open-T([string]$rel){ $script:rel=$rel; $script:t=[IO.File]::ReadAllText("$g\$rel"); $script:bad=0 }
function Rep([string]$a,[string]$b){ $a=$a.Replace("`r",""); $b=$b.Replace("`r",""); $c=$script:t.Split([string[]]@($a),'None').Count-1; if($c -ne 1){$script:bad++; "MISS $c : $($a.Substring(0,[Math]::Min(70,$a.Length)))"}else{$script:t=$script:t.Replace($a,$b)} }
function Save-T { if($script:bad){[IO.File]::WriteAllText("$sp\seeker_part.lua",$script:t);"NOT SAVED ($script:bad misses)";return}; $e=[LJ]::Load($script:t,$script:rel); if($e){"COMPILE $e"}else{[IO.File]::WriteAllText("$g\$script:rel",$script:t);"saved $script:rel"} }

function Resume-T([string]$rel){ $script:rel=$rel; $script:t=[IO.File]::ReadAllText("$sp\seeker_part.lua"); $script:bad=0 }
