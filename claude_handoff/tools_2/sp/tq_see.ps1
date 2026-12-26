. "$PSScriptRoot\tq.ps1"
[Rd]::Bright=1.45; [Rd]::Cull=$true; $px=380; $vs=@('30,30','200,20','0,80'); $b=New-Object Drawing.Bitmap ($px*$vs.Count),($px*3),$bf; $i=0
$two=[Tq]::Shears(1).Dump(); $twob=[Tq]::Shears(-1).Dump()
foreach($raw in @([Tq]::Roll().Dump(),[Tq]::Knot().Dump(),$null)){ $j=0; foreach($v in $vs){ $a=$v -split ','
  if($raw){ $ts=[Rd]::FromRaw($raw.Item1,$raw.Item2) } else { $ts=[Rd]::FromRaw($two.Item1,$two.Item2); $ts.AddRange([Rd]::FromRaw($twob.Item1,$twob.Item2)) }
  [Rd]::Draw($b,$j*$px,$i*$px,$px,$ts,$tex,[float]$a[0],[float]$a[1],1.2); $j++ }; $i++ }
$b.Save("$PSScriptRoot\tq2.png",[Drawing.Imaging.ImageFormat]::Png)