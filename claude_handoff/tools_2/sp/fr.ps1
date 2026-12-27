$m='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\Fractured-main'
function Go($r,[scriptblock]$do){
  $script:Miss=@(); Open-F $r
  $same=$T.Replace("`r","") -ceq [IO.File]::ReadAllText("$m\$r").Replace("`r","")
  . $do
  if($Miss.Count){"MISSED in ${r}: $($Miss -join ' | ')"; return}
  Save-F | ?{ $_ -notmatch 'REFUSED' }
  if($same){Copy-Item -LiteralPath "$g\$r" "$m\$r" -Force}else{"NOT SAME BEFORE: $r"}
  if((Get-FileHash "$g\$r").Hash -ne (Get-FileHash "$m\$r").Hash){"$r NOT EQUAL"}
}
# tick lines of the queue: Tick 'x' 'part of the line' ...
function Tick([string]$mark,[string[]]$lines){ $q="$g\FRACTURED_QUEUE.md"; $t=[IO.File]::ReadAllText($q); foreach($l in $lines){ $n=$t -replace ('(?m)^- \[.\] (?='+[regex]::Escape($l)+')'),"- [$mark] "; if($n -ceq $t -and $t -notmatch ('(?m)^- \['+$mark+'\] '+[regex]::Escape($l))){"no queue line: $l"}; $t=$n }; [IO.File]::WriteAllText($q,$t) }
# take out everything from the first line that starts with $a up to and with $b (searched after it)
function Cut-F([string]$a,[string]$b,[string]$new=''){
  $x=$script:T.Replace("`r","").Replace("`n","`r`n"); $a=$a.Replace("`r","").Replace("`n","`r`n"); $b=$b.Replace("`r","").Replace("`n","`r`n")
  $crlf=$script:T.Contains("`r`n"); if(-not $crlf){$x=$script:T;$a=$a.Replace("`r","");$b=$b.Replace("`r","")}
  $i=$x.IndexOf($a); if($i -lt 0 -or $x.IndexOf($a,$i+1) -ge 0){$script:Miss+="cut start: "+$a.Substring(0,[Math]::Min(50,$a.Length));return}
  $j=$x.IndexOf($b,$i); if($j -lt 0){$script:Miss+="cut end: "+$b;return}
  $script:T=$x.Substring(0,$i)+$(if($crlf){$new.Replace("`r","").Replace("`n","`r`n")}else{$new.Replace("`r","")})+$x.Substring($j+$b.Length)
}

# GitHub only, while the user's own game is open; Pub-F copies everything over later
$pend="$sp\pending"
function Hub($r,[scriptblock]$do){ $script:Miss=@(); Open-F $r
  $was="$pend\was\$r"; if(-not(Test-Path $was) -and -not(Test-Path "$pend\new\$r.txt")){ if($T.Replace("`r","") -cne [IO.File]::ReadAllText("$m\$r").Replace("`r","")){"NOT SAME BEFORE: $r"}; md (Split-Path $was) -Force|out-null; Copy-Item -LiteralPath "$m\$r" $was }
  . $do; if($Miss.Count){"MISSED in ${r}: $($Miss -join ' | ')";return}
  $e=[LJ]::Load($T,$r); if($e){"COMPILE $r $e";return}
  [IO.File]::WriteAllText($P,$(if($Crlf){$T.Replace("`n","`r`n")}else{$T}),[Text.UTF8Encoding]::new($Bom)); "hub $r" }
function HubNew($r,$text){ $text=$text.Replace("`r`n","`n"); $e=[LJ]::Load($text,$r); if($e){"COMPILE $r $e";return}
  if(Test-Path "$m\$r"){ if(-not(Test-Path "$pend\was\$r")){ md (Split-Path "$pend\was\$r") -Force|out-null; Copy-Item -LiteralPath "$m\$r" "$pend\was\$r" } } else { md (Split-Path "$pend\new\$r") -Force|out-null; [IO.File]::WriteAllText("$pend\new\$r.txt",'') }
  md (Split-Path "$g\$r") -Force|out-null; [IO.File]::WriteAllText("$g\$r",$text,[Text.UTF8Encoding]::new($false)); "hub new $r" }
# everything waiting -> Fractured-main (only if nobody changed it there meanwhile)
function Pub-F { $list=@(gci "$pend\was" -Recurse -File -ea 0 | %{ $_.FullName.Substring("$pend\was\".Length) }); $n=0
  foreach($r in $list){ if((Get-FileHash "$pend\was\$r").Hash -ne (Get-FileHash -LiteralPath "$m\$r").Hash){"CHANGED THERE: $r";continue}; Copy-Item -LiteralPath "$g\$r" "$m\$r" -Force; Remove-Item "$pend\was\$r" -Confirm:$false; $n++ }
  foreach($f in @(gci "$pend\new" -Recurse -File -ea 0)){ $r=$f.FullName.Substring("$pend\new\".Length) -replace '\.txt$',''; md (Split-Path "$m\$r") -Force|out-null; Copy-Item -LiteralPath "$g\$r" "$m\$r" -Force; Remove-Item $f.FullName -Confirm:$false; $n++ }
  "published $n files" }