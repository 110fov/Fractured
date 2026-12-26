param($s,$view='side',$lines=40)
$r=pwsh -NoProfile -File "$PSScriptRoot\run.ps1" "$PSScriptRoot\$s.lua" 2>&1 | Out-String
[IO.File]::WriteAllText("$PSScriptRoot\o_$s.txt",$r); ($r.Substring([Math]::Max(0,$r.IndexOf('phys ok'))) -split "`n") | ?{$_ -notmatch '^P '} | select -First $lines
if($r -match '(?m)^P '){ & "$PSScriptRoot\draw.ps1" "$PSScriptRoot\o_$s.txt" "$PSScriptRoot\o_$s.png" $view }