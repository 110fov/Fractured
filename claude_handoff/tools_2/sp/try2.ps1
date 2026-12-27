. "$PSScriptRoot\boot.ps1"
Invoke-L ([IO.File]::ReadAllText("$PSScriptRoot\scen.lua")) 'scen'
Invoke-L @"
BOOT({stumbling_enabled='0',hg_stumble_debug='1'}) local a=SHOWERR(260) ERRS={}
B=SPAWN('bot',Vector()) STEP(70)
return a..'\n--- spawned org='..tostring(B.organism)..' canmove='..tostring(B.organism and B.organism.canmove)..' otrub='..tostring(B.organism and B.organism.otrub)..'\n'..SHOWERR(260)
"@
