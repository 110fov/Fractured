. "$PSScriptRoot\boot.ps1"
Invoke-L @"
GM={} GAMEMODE=GM GM.Name='zcity'
SAFE('loader',RUNFILE,'autorun/loader.lua')
local o={}
for e,x in pairs(ERRS) do o[#o+1]=x.n..'x ['..x.where..'] '..e:sub(1,330) end table.sort(o)
return #o..' errors, hg.Fake='..tostring(hg and hg.Fake)..'\n'..table.concat(o,'\n')
"@
