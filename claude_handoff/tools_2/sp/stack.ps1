param([string[]]$tags,[string]$out)
Add-Type -AssemblyName System.Drawing
$im=$tags | %{ [System.Drawing.Image]::FromFile("$PSScriptRoot\$_.jpg") }
$W=($im | measure Width -Max).Maximum; $H=($im | measure Height -Sum).Sum
$b=New-Object System.Drawing.Bitmap ([int]$W),([int]$H); $gr=[System.Drawing.Graphics]::FromImage($b); $y=0
foreach($i in $im){ $gr.DrawImage($i,0,$y,$i.Width,$i.Height); $y+=$i.Height; $i.Dispose() }
$gr.Dispose(); $b.Save("$PSScriptRoot\$out.jpg",[System.Drawing.Imaging.ImageFormat]::Jpeg); $b.Dispose(); "$W x $H"