. 'C:\Users\Dante\AppData\Local\Temp\claude\s\482209410238\scratchpad\ed3.ps1'
function Set-Span($f,$from,$to,$new,$after=''){ $p="$g\$f"; $r=$l1.GetString([IO.File]::ReadAllBytes($p)); $fr=$l1.GetString($u8.GetBytes($from)); $tt=$l1.GetString($u8.GetBytes($to))
 $s0=0; if($after){ $s0=$r.IndexOf($after,[StringComparison]::Ordinal); if($s0 -lt 0){throw "no after $after"} }
 $a=$r.IndexOf($fr,$s0,[StringComparison]::Ordinal); if($a -lt 0){throw "no from: $from"}; $b=$r.IndexOf($tt,$a+$fr.Length,[StringComparison]::Ordinal); if($b -lt 0){throw "no to: $to"}
 $nw=$l1.GetString($u8.GetBytes($new.Replace("`r`n","`n"))); [IO.File]::WriteAllBytes($p,$l1.GetBytes($r.Substring(0,$a)+$nw+$r.Substring($b))); "cut $($b-$a) -> $($nw.Length)" }
$script:made=@($script:made|?{Test-Path "$g\$_"}) # only what is still there
