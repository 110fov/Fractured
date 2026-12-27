. 'C:\Users\Dante\AppData\Local\Temp\claude\s\285483295653\scratchpad\ed2.ps1'
function L($f){ [IO.File]::ReadAllText("$g\$f") }
function Cut($f,$from,$to,$new=''){ $t=(L $f).Replace("`r`n","`n"); $from=$from.Replace("`r`n","`n"); $a=$t.IndexOf($from); $b=$t.IndexOf($to.Replace("`r`n","`n"),$a+1); if($a -lt 0 -or $b -lt 0){throw "$f cut not found: $from"}; E $f $t.Substring($a,$b-$a) $new }
function New-Lua($f,$text){ [IO.File]::WriteAllText("$g\$f",$text.Replace("`r`n","`n"),$u8); M $f; "wrote $f $((Get-Item "$g\$f").Length)" }
