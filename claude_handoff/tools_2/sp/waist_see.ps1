. "$PSScriptRoot\stump.ps1"
[Rd]::Bright=1.45; [Rd]::Cull=$true; $px=400; $vs=@('20,25','70,12','180,15','0,-35'); $b=New-Object Drawing.Bitmap ($px*$vs.Count),($px*2),$bf; $i=0
foreach($n in $true,$false){ $m=[Stump]::Waist($n); "tris $($m.Count)"; $raw=$m.Dump(); $ts=[Rd]::FromRaw($raw.Item1,$raw.Item2); $j=0; foreach($v in $vs){ $a=$v -split ','; [Rd]::Draw($b,$j*$px,$i*$px,$px,$ts,$tex,[float]$a[0],[float]$a[1],1.4); $j++ }; $i++ }
$b.Save("$PSScriptRoot\waist.png",[Drawing.Imaging.ImageFormat]::Png)