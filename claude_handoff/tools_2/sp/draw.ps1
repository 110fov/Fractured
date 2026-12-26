param($in,$out,$view='side')
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$rows=Get-Content $in | ?{$_ -match '^P '} | %{ $a=$_.Substring(2).Split('|'); [pscustomobject]@{l=$a[0];t=$a[1];d=$a[2]} }
$gr=@($rows | group l); $n=($gr | %{$_.Count} | measure -Max).Maximum; $cw=118;$ch=122;$sc=1.28
$bmp=New-Object Drawing.Bitmap ([int](70+$cw*$n)),([int]($ch*$gr.Count)); $G=[Drawing.Graphics]::FromImage($bmp); $G.Clear([Drawing.Color]::White); $G.SmoothingMode='AntiAlias'
$font=New-Object Drawing.Font 'Arial',8
$links='pelvis-spine','spine-head','spine-upR','spine-upL','upR-foR','foR-haR','upL-foL','foL-haL','pelvis-thR','pelvis-thL','thR-caR','caR-ftR','thL-caL','caL-ftL'
$y=0
foreach($q in $gr){ $G.DrawString($q.Name,$font,[Drawing.Brushes]::Black,(New-Object Drawing.RectangleF 1,($y+40),66,70)); $x=70
 foreach($r in $q.Group){ $pt=@{};$en=@{}; foreach($s in $r.d.Split(';')){ $k,$v=$s.Split(':'); $m=$v.Split(',')|%{[double]$_}; $pt[$k]=$m[0..2]; $en[$k]=$m[3..5] }
  $fy=$y+$ch-10
  $pr={ param($v) if($view -eq 'front'){ ,@(($x+$cw/2-$v[1]*$sc+$v[0]*0.2),($fy-$v[2]*$sc-$v[0]*0.12)) } elseif($view -eq 'lie'){ ,@(($x+$cw/2+$v[0]*$sc*0.95+$v[1]*0.4),($fy-22-$v[2]*$sc-$v[1]*0.55)) } else { ,@(($x+$cw/2+$v[0]*$sc+$v[1]*0.25),($fy-$v[2]*$sc-$v[1]*0.1)) } }
  $G.DrawLine([Drawing.Pens]::LightGray,$x,$fy,$x+$cw-4,$fy)
  foreach($l in $links){ $a,$b=$l.Split('-'); $c=if($l -match 'R$'){'Crimson'}elseif($l -match 'L$'){'RoyalBlue'}else{'Black'}; $pen=New-Object Drawing.Pen ([Drawing.Color]::FromName($c)),2.2; $u=&$pr $pt[$a];$w=&$pr $pt[$b]; $G.DrawLine($pen,[single]$u[0],[single]$u[1],[single]$w[0],[single]$w[1]) }
  foreach($k in 'head','haR','haL','ftR','ftL'){ $u=&$pr $pt[$k];$w=&$pr $en[$k]; $c=if($k -match 'R$'){'Crimson'}elseif($k -match 'L$'){'RoyalBlue'}else{'DimGray'}; $pen=New-Object Drawing.Pen ([Drawing.Color]::FromName($c)),$(if($k -eq 'head'){6}else{3}); $G.DrawLine($pen,[single]$u[0],[single]$u[1],[single]$w[0],[single]$w[1]) }
  $G.DrawString($r.t,$font,[Drawing.Brushes]::Gray,$x+2,$y+1); $x+=$cw }
 $y+=$ch }
$bmp.Save($out); "$($gr.Count) rows $($bmp.Width)x$($bmp.Height)"