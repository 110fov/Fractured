. "$PSScriptRoot\boot_sim.ps1" | Out-Null
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\scen.lua")) 'scen'
$x=Invoke-L "BOOT({stumbling_enabled='1',hg_stumble_debug='1'}) return SHOWERR(300)"
$x.Substring(0,[Math]::Min(1500,$x.Length))
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\phys.lua")) 'phys'
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\helpers.lua")) 'helpers'
Invoke-L "ERRS={} LOG={} return ''"
Invoke-L ([IO.File]::ReadAllText($args[0])) 'scenario'