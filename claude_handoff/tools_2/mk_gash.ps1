$my2='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -Path "$my2\Gash.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Runtime.InteropServices,System.Private.Windows.GdiPlus,System.Private.Windows.Core -ErrorAction Stop
$sheet=New-Object Drawing.Bitmap 1500,1100; $q=[Drawing.Graphics]::FromImage($sheet); $q.Clear([Drawing.Color]::FromArgb(205,150,122))
$q.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(70,84,104))),0,660,1500,440)
$row=0; foreach($d in @(1,0),@(2,0),@(3,0),@(4,1),@(5,1)){ $im=[Gash]::Make(1024,256,$d[0],$d[1]); $q.DrawImage($im[0],0,$row*220,880,220); $q.DrawImage($im[1],890,$row*220,600,150); $im[0].Save("$my2\gash_$($d[0]).png"); $im[1].Save("$my2\gash_$($d[0])_g.png"); $row++ }
$q.Dispose(); $sheet.Save("$my2\gash_sheet.jpg",[Drawing.Imaging.ImageFormat]::Jpeg)
