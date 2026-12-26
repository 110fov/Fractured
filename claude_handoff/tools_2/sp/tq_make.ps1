. "$PSScriptRoot\tq.ps1"
$ph="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"{0}`"`n`t`"`$phongboost`" `"{1}`"`n`t`"`$phongfresnelranges`" `"[0.3 0.6 1]`"`n"
Save-Mat $tex['rubber_band'] 'rubber_band' (($ph -f 18,0.7)+"`t`"`$nocull`" `"1`"`n") $false 1.2
Save-Mat $tex['shears_steel'] 'shears_steel' ($ph -f 40,3)
Save-Mat $tex['shears_grip'] 'shears_grip' ($ph -f 14,0.8)
Save-Mdl ([Tq]::Roll()) 'tourniquet_roll' 0.4 'rubber'
Save-Mdl ([Tq]::Knot()) 'tourniquet_knot' 0.2 'rubber'
Save-Mdl ([Tq]::Shears(1)) 'shears_a' 0.2 'metal'
Save-Mdl ([Tq]::Shears(-1)) 'shears_b' 0.2 'metal'