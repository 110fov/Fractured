Add-Type -Path "$v\test\Au.cs"; Add-Type -Path "$v\test\Sp.cs"; $d='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\data\claude_test'
$a=[Au]::RawIn("$v\test\in1.raw"); $a=[int16[]]$a[0..(24*1440-1)]; $ref=[Sp]::Ref($a); "{0,-12}{1}   loud" -f 'file','  80-300 -800 -1500 -2500 -3500 -6000 -12000'; "{0,-12}{1} {2:0}" -f 'said',[Sp]::Line($a,$ref),[Au]::Rms($a)
gci "$d\s*_*.dat" | %{ $b=[Au]::RawIn($_.FullName); "{0,-12}{1} {2:0}  {3} samples" -f $_.BaseName,[Sp]::Line($b,$ref),[Au]::Rms($b),$b.Length }

