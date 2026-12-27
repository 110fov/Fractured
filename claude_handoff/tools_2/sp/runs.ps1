$sp=$PSScriptRoot
$jobs=$args | %{ $f=$_; Start-ThreadJob { pwsh -NoProfile -File "$using:sp\run.ps1" "$using:sp\$using:f.lua" 0 2>&1 | Out-String } }
$k=0; foreach($j in $jobs){ $r=(Receive-Job $j -Wait) -replace '(?m)^.*DatabaseConnected.*\r?\n',''; "######## $($args[$k])"; $k++; $r.Substring(0,[Math]::Min(9000,$r.Length)) }
