function Recover([string]$mark,[string]$not){
 $p='C:\Users\Dante\.claude\projects\C--Users-Dante-OneDrive-Documents-GitHub\7647b296-9af9-4165-8773-94bf385a1349.jsonl'
 $fs=[IO.File]::Open($p,'Open','Read','ReadWrite'); $n=1500KB; [void]$fs.Seek(-$n,'End'); $b=New-Object byte[] $n; $r=0; while($r -lt $n){ $q=$fs.Read($b,$r,$n-$r); if($q -le 0){break}; $r+=$q }; $fs.Close()
 $cmd=$null
 foreach($l in ([Text.Encoding]::UTF8.GetString($b,0,$r) -split "`n")){ if($l.StartsWith('{') -and $l.Contains($mark) -and $l.Contains('tool_use')){ try{ $j=$l|ConvertFrom-Json -Depth 60; foreach($c in $j.message.content){ if($c.type -eq 'tool_use' -and $c.input.command -and $c.input.command.Contains($mark) -and -not $c.input.command.Contains($not)){ $cmd=$c.input.command } } }catch{} } }
 $cmd
}