. "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
# pairs come from a patch file: blocks  <<<<  old  ====  new  >>>>   (first line: ## file)
function Edit-Patch([string]$text){ $enc=[Text.Encoding]::GetEncoding(28591); $text=$text.Replace("`r","")
 foreach($part in ($text -split '(?m)^## ' | ?{$_.Trim()})){ $i=$part.IndexOf("`n"); $f=$part.Substring(0,$i).Trim(); $p="$g\$f"; $s=$enc.GetString([IO.File]::ReadAllBytes($p)); $nl= if($s.Contains("`r`n")){"`r`n"}else{"`n"}; $bad=$false
  foreach($m in [regex]::Matches($part,'(?s)<<<<\n(.*?)\n?====\n(.*?)\n?>>>>')){ $a=$m.Groups[1].Value.Replace("`n",$nl); $b=$m.Groups[2].Value.Replace("`n",$nl); $c=$s.Split([string[]]@($a),'None').Count-1; if($c -ne 1){ "MISS $c x in $f : $($a.Substring(0,[Math]::Min(90,$a.Length)))"; $bad=$true; continue }; $k=$s.IndexOf($a,[StringComparison]::Ordinal); $s=$s.Substring(0,$k)+$b+$s.Substring($k+$a.Length) }
  if($bad){ "NOT WRITTEN $f"; continue }
  $e=[LJ]::Load($s,$f); if($e){ "COMPILE ERROR, NOT WRITTEN $e"; continue }
  [IO.File]::WriteAllBytes($p,$enc.GetBytes($s)); "edited $f" } }
