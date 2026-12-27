$null=Invoke-Game sv $bootsv 0.6; $null=Invoke-Game cl $bootcl 0.1; $null=Invoke-Game cl $camcl 0.1; $null=Invoke-Game cl (gc "$my2\botcl.txt" -Raw) 0.1
$null=Invoke-Game cl 'CT.MK=function(p) if not IsValid(CT.Mk) then CT.Mk=ClientsideModel("models/hunter/plates/plate.mdl") CT.Mk:SetNoDraw(true) end CT.Mk:SetPos(p) return CT.Mk end' 0.1
