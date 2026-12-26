# last command of mine holding -has, with changes: a rerun without typing it all again
param([string]$has,[scriptblock]$edit,[switch]$show)
$f=gci "$env:USERPROFILE\.claude\projects\C--Users-Dante-OneDrive-Documents-GitHub\*.jsonl" | sort LastWriteTime | select -Last 1
$cmd=$null
foreach($l in [IO.File]::ReadLines($f.FullName)){ if($l.Contains('"tool_use"') -and $l.Contains('"PowerShell"')){ try{$o=$l|ConvertFrom-Json}catch{continue}; foreach($c in $o.message.content){ if($c.type -eq 'tool_use' -and $c.input.command -and $c.input.command.Contains($has) -and -not $c.input.command.Contains('redo.ps1')){$cmd=$c.input.command} } } }
if(-not $cmd){'not found';return}
$new=& $edit $cmd
if($show){$new;return}
Invoke-Expression $new