# Shared tools for every agent. Load with:  $me='yourname'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
$sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'
$g='C:\Users\Dante\OneDrive\Documents\GitHub'
$n='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\Fractured-main'
$gd='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\data\claude_test'
$ctaddon='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons\zz_claude_test'
. "$sp\lj.ps1" | Out-Null
$ErrorActionPreference='Continue'
function Get-Key([string]$rel){ $rel.Trim().Replace('/','\').ToLower().Replace('\','~') }
# take ownership of files before the first edit
function Claim-File([string[]]$rels){ foreach($r in $rels){ $c="$sp\claims\$(Get-Key $r)"; try { $fs=[IO.File]::Open($c,'CreateNew','Write'); $b=[Text.Encoding]::UTF8.GetBytes($me); $fs.Write($b,0,$b.Length); $fs.Close(); "claimed $r" } catch { $o=[IO.File]::ReadAllText($c); if($o -eq $me){"already yours $r"}else{"OWNED BY $o : $r (do not edit)"} } } }
# compile check + copy GitHub file(s) to Fractured-main; refuses anything unexpected
function Publish-File([string[]]$rels){ foreach($r in $rels){ $r=$r.Replace('/','\'); $c="$sp\claims\$(Get-Key $r)"
  if(!(Test-Path $c) -or [IO.File]::ReadAllText($c) -ne $me){ "NOT YOURS $r"; continue }
  $src="$g\$r"; $dst="$n\$r"
  if($r -match '\.lua$'){ $e=[LJ]::Load([IO.File]::ReadAllText($src),$r); if($e){ "COMPILE ERROR $e"; continue } }
  if(Test-Path -LiteralPath $dst){ $led="$sp\ledger\$(Get-Key $r)"; $was= if(Test-Path $led){[IO.File]::ReadAllText($led)}elseif(Test-Path -LiteralPath "$sp\before_swarm\$r"){(Get-FileHash -LiteralPath "$sp\before_swarm\$r").Hash}else{''}
    if((Get-FileHash -LiteralPath $dst).Hash -ne $was){ "REFUSED $r : Fractured-main copy was changed by someone else"; continue } }
  New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null; Copy-Item -LiteralPath $src $dst; [IO.File]::WriteAllText("$sp\ledger\$(Get-Key $r)",(Get-FileHash -LiteralPath $dst).Hash); "published $r" } }
# one test game on this PC: take the lock, start it, use it, always leave it
function Enter-Game([int]$wait=100){ $lim=(Get-Date).AddSeconds($wait); New-Item -ItemType Directory -Force "$sp\queue" | Out-Null; $tk="$sp\queue\$me"; if(!(Test-Path $tk) -or (Get-Item $tk).LastWriteTime -lt (Get-Date).AddMinutes(-10)){ [IO.File]::WriteAllText($tk,"$((Get-Date).Ticks)") }
  while($true){ try { (Get-Item $tk).LastWriteTime=Get-Date; $mine=[long][IO.File]::ReadAllText($tk)
    foreach($o in Get-ChildItem "$sp\queue" -File){ if($o.Name -ne $me -and $o.LastWriteTime -gt (Get-Date).AddSeconds(-20) -and [long][IO.File]::ReadAllText($o.FullName) -lt $mine){ throw "not my turn, $($o.Name) is first" } }
    New-Item -ItemType Directory "$sp\game.lock" -ErrorAction Stop | Out-Null; Remove-Item $tk -Force -Confirm:$false -ErrorAction Ignore; break } catch { if((Get-Date) -gt $lim){ "BUSY: $(Get-Content "$sp\game.lock\owner" -ErrorAction Ignore)"; return }; Start-Sleep 3 } }
  [IO.File]::WriteAllText("$sp\game.lock\owner","$me since $(Get-Date -f HH:mm:ss)")
  if(Get-Process gmod*,hl2* -ErrorAction Ignore){ Remove-Item "$sp\game.lock" -Recurse -Force -Confirm:$false; "A GAME THAT IS NOT OURS IS OPEN (the user's). Do not close it. Skip live tests for now and say so."; return }
  New-Item -ItemType Directory -Force "$ctaddon\lua\autorun",$gd | Out-Null; Copy-Item "$sp\zz_claude_test.lua" "$ctaddon\lua\autorun\"; "LOCKED for $me" }
function Test-Lock { if((Test-Path "$sp\game.lock\owner") -and (Get-Content "$sp\game.lock\owner") -like "$me since*"){ $true } else { $false } }
function Leave-Game { if(!(Test-Lock)){ "you do not hold the lock"; return }
  Get-CimInstance Win32_Process -Filter "Name='gmod_win64.exe' or Name='gmod.exe'" | ?{ $_.CommandLine -match 'disableluarefresh' } | %{ Stop-Process -Id $_.ProcessId -Force -Confirm:$false }; Start-Sleep 3
  Remove-Item $ctaddon,$gd -Recurse -Force -Confirm:$false -ErrorAction Ignore; Remove-Item "$sp\game.lock" -Recurse -Force -Confirm:$false; "released" }
function Get-Errors { Get-Content "$gd\out_sv.txt","$gd\out_cl.txt" -ErrorAction Ignore | sls 'LUAERR|^ERR|COMPILE' | %{ $_.Line } | select -Unique }
. "$sp\ff.ps1"
$ErrorActionPreference='Continue'
