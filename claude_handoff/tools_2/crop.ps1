Add-Type -AssemblyName System.Drawing
# Crop-Mid tag n out part : the middle part of a screen (part 0.4 = 40 % wide), several next to each other
function Crop-Mid($tag,[int[]]$ns,$out,$part=0.36,$w=700){
$ims=@(); foreach($n in $ns){ $f=ls "$gd\*" -Include ("{0}_{1:00}.*" -f $tag,$n) -Recurse | select -First 1; $ims+=[Drawing.Image]::FromFile($f.FullName) }
$h=[int]($w*$ims[0].Height/$ims[0].Width); $bmp=New-Object Drawing.Bitmap ($w*$ims.Count),$h; $gr=[Drawing.Graphics]::FromImage($bmp); $gr.InterpolationMode='HighQualityBicubic'
for($i=0;$i -lt $ims.Count;$i++){ $im=$ims[$i]; $cw=$im.Width*$part; $ch=$im.Height*$part; $gr.DrawImage($im,(New-Object Drawing.Rectangle ($i*$w),0,$w,$h),[single](($im.Width-$cw)/2),[single](($im.Height-$ch)/2),[single]$cw,[single]$ch,[Drawing.GraphicsUnit]::Pixel); $im.Dispose() }
$gr.Dispose(); $bmp.Save($out,[Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose() }