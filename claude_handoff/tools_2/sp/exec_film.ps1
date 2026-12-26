$l=(Get-Content "$sp\seeker_t3.ps1" | sls 'function SKF').Line -replace "^Invoke-Game sv '","" -replace "' 0\.3 \| sls ERR$",""
function Film($n,$cls,[double]$L,$k=8,$d=125){ Clear-Shots $n
 Invoke-Game sv "SKF('$n','$cls')" 0.45 | sls ERR
 $t=(1..$k | %{ [math]::Round(($_-0.5)/$k*$L,2).ToString([Globalization.CultureInfo]::InvariantCulture) }) -join ','
 Invoke-Game cl "for i,f in ipairs{$t} do timer.Simple(f,function() CT.Shot('${n}_'..i,CT.P('Tester1'),90,$d,14) if i==4 then local p=CT.P('Tester1') local w=p:GetActiveWeapon() CT.Log('$n','wep',tostring(w),'model',IsValid(w) and tostring(w.MH_Model),'name',p:GetNWString('MH_Name')) end end) end" ($L+0.7) }
