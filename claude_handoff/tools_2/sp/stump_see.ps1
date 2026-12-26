param([int[]]$k=(1..5),[string]$out='st')
. "$PSScriptRoot\stump.ps1"
[Rd]::Bright=1.45; [Rd]::Cull=$true; $px=340; $vs=@('250,28','300,10','90,20','180,12','270,70'); $b=New-Object Drawing.Bitmap ($px*$vs.Count),($px*$k.Count),$bf; $i=0
foreach($n in $k){ $m=[Stump]::Make($n,$sleeve); "$n tris $($m.Count)"; $fi=[Mdl].GetField('tris',[Reflection.BindingFlags]'NonPublic,Instance,Public'); $raw=$m.Dump(); $ts=[Rd]::FromRaw($raw.Item1,$raw.Item2); $j=0; foreach($v in $vs){ $a=$v -split ','; [Rd]::Draw($b,$j*$px,$i*$px,$px,$ts,$tex,[float]$a[0],[float]$a[1],1.45); $j++ }; $i++ }
$b.Save("$PSScriptRoot\$out.png",[Drawing.Imaging.ImageFormat]::Png)