function Nl($t){ if($t.Contains("`r`n")){"`r`n"}else{"`n"} }
function Cut([string]$file,[string]$from,[string]$to,[string]$new){ $t=L $file; $nl=Nl $t; $from=$from -replace "`r?`n",$nl; $to=$to -replace "`r?`n",$nl
 $a=$t.IndexOf($from); if($a -lt 0){"NOFROM $from";return}; $b=$t.IndexOf($to,$a+1); if($b -lt 0){"NOTO $to";return}
 $new=$new -replace "`r?`n",$nl; if($new -and -not $new.EndsWith($nl)){$new+=$nl}
 $t=$t.Substring(0,$a)+$new+$t.Substring($b); [IO.File]::WriteAllText("$g\$file",$t) }
