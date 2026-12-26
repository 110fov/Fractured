. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
$rnd=New-Object Random 11
# --- textures ---
$p=New-Pic 512 256 92 96 66
$br=New-Object Drawing.SolidBrush (C 82 86 58); for($i=0;$i -lt 26;$i++){ $gr.FillRectangle($br,$rnd.Next(512),0,$rnd.Next(2,9),256) }
$gr.DrawLine((New-Object Drawing.Pen (C 60 62 42),3),0,20,512,20); $gr.DrawLine((New-Object Drawing.Pen (C 60 62 42),3),0,236,512,236)
[Mdl]::Grunge($p,0.26,6,3,1,1,(C 122 118 92),0.69); Save-Mat $p 'ied_charge' $PHONG $false 1.6
$p=New-Pic 512 256 94 98 68; $f=New-Object Drawing.Font 'Arial Narrow',50,([Drawing.FontStyle]::Bold); $f2=New-Object Drawing.Font 'Arial Narrow',26,([Drawing.FontStyle]::Bold)
$w=New-Object Drawing.SolidBrush (C 206 192 96 225); $gr.DrawString('CHARGE',$f,$w,170,50); $gr.DrawString('LOT 7-24   1 1/4 LB',$f2,$w,172,136)
$gr.FillRectangle($w,40,62,104,104); $gr.DrawLine((New-Object Drawing.Pen (C 92 96 66),10),56,76,128,152)
[Mdl]::Grunge($p,0.26,6,3,1,1,(C 122 118 92),0.69); Save-Mat $p 'ied_label' $PHONG $false 1.2
$p=New-Pic 32 32 112 114 118; [Mdl]::Grunge($p,0.2,4,2); Save-Mat $p 'ied_ball' ($PHONG -replace '1\.1','2.2')
$p=New-Pic 512 384 22 74 46
$tr=New-Object Drawing.Pen (C 40 112 70),3; for($i=0;$i -lt 46;$i++){ $x=$rnd.Next(512);$y=$rnd.Next(384);$l=$rnd.Next(30,150); if($i%2){ $gr.DrawLines($tr,[Drawing.Point[]]@((New-Object Drawing.Point $x,$y),(New-Object Drawing.Point ($x+$l),$y),(New-Object Drawing.Point ($x+$l+24),($y+24)))) } else { $gr.DrawLines($tr,[Drawing.Point[]]@((New-Object Drawing.Point $x,$y),(New-Object Drawing.Point $x,($y+$l)),(New-Object Drawing.Point ($x+22),($y+$l+22)))) } }
$so=New-Object Drawing.SolidBrush (C 196 190 170); for($x=22;$x -lt 500;$x+=20){ $gr.FillEllipse($so,$x,10,9,9); $gr.FillEllipse($so,$x,364,9,9) }; for($i=0;$i -lt 60;$i++){ $gr.FillEllipse($so,$rnd.Next(500),$rnd.Next(370),8,8) }
$wb=New-Object Drawing.SolidBrush (C 214 214 204); $f3=New-Object Drawing.Font 'Consolas',15; foreach($q in @(@('R12',60,60),@('C4',300,90),@('IC2',200,200),@('K1',400,250),@('TX',40,300))){ $gr.DrawString($q[0],$f3,$wb,$q[1],$q[2]) }
[Mdl]::Grunge($p,0.14,8,5); Save-Mat $p 'ied_board' $PHONG $false 1.1
$p=New-Pic 256 128 30 32 36; $gr.FillRectangle((New-Object Drawing.SolidBrush (C 186 146 40)),0,0,256,40); $gr.DrawString('9V',(New-Object Drawing.Font 'Arial',42,([Drawing.FontStyle]::Bold)),$wb,92,50); [Mdl]::Grunge($p,0.16,6,8); Save-Mat $p 'ied_cell' $PHONG $false 0.6
$p=New-Pic 128 128 24 25 27; $lp=New-Object Drawing.Pen (C 38 40 43),3; for($i=0;$i -lt 128;$i+=8){ $gr.DrawLine($lp,0,$i,128,$i) }; [Mdl]::Grunge($p,0.2,8,2); Save-Mat $p 'ied_strap' '' $false 1.6
$p=New-Pic 32 32 230 30 22; Save-Mat $p 'ied_led' "`t`"`$selfillum`" `"1`"`n"
$p=New-Pic 32 32 196 158 34; [Mdl]::Grunge($p,0.12,4,2); Save-Mat $p 'plastic_yellow' $PHONG
# --- the bomb ---
# a printed label that reads the right way round, just off the face
function Lab($where){ if($where -eq 'top'){ $x=1.9;$y=1.15;$z=0.716; $m.Tris('ied_label',[double[]]@((-$x),(-$y),$z,0,1, $x,(-$y),$z,1,1, $x,$y,$z,1,0, (-$x),(-$y),$z,0,1, $x,$y,$z,1,0, (-$x),$y,$z,0,0)) }
 else { $x=2.131;$y=1.15;$z=0.5; $m.Tris('ied_label',[double[]]@($x,(-$y),(-$z),0,1, $x,$y,(-$z),1,1, $x,$y,$z,1,0, $x,(-$y),(-$z),0,1, $x,$y,$z,1,0, $x,(-$y),$z,0,0)) } }
$m=New-Object Mdl
$m.Push(); $m.Move(0,0,-2.15); $m.Box('plastic_dark',9.3,6.5,0.45,0.12,2); $m.Pop()
foreach($s in -1,1){ $m.Push(); $m.Move(0,(3.17*$s),-1.7); $m.Box('plastic_dark',9.3,0.16,0.9,0.05,2); $m.Pop(); $m.Push(); $m.Move((4.57*$s),0,-1.7); $m.Box('plastic_dark',0.16,6.2,0.9,0.05,2); $m.Pop() }
foreach($k in 0,1){ foreach($sx in -1,1){ foreach($sy in -1,1){ $m.Push(); $m.Move(2.2*$sx,1.48*$sy,(-1.18+1.5*$k)); $m.Rot(0,0,1,($rnd.NextDouble()*2.4-1.2)); $m.Box('ied_charge',4.25,2.85,1.42,0.16); if($k){ Lab 'top' } ; $m.Push(); if($sx -lt 0){ $m.Rot(0,0,1,180) }; Lab 'end'; $m.Pop(); $m.Pop() } } }
# steel balls along both long sides, two rows, under clear tape
$ball=[double[]]@(0.001,-0.29,0.2,-0.205,0.29,0,0.2,0.205,0.001,0.29)
foreach($s in -1,1){ foreach($k in 0..2){ for($i=0;$i -lt 14;$i++){ $m.Push(); $m.Move((-4.0+0.6*$i+0.3*($k%2)),(3.14*$s),(-0.95+0.53*$k)); $m.Lathe('ied_ball',$ball,7,0,1,0,1,80); $m.Pop() } } }
# two straps with a buckle
foreach($x in -2.9,2.75){ $h=1.12
 $m.Push(); $m.Move($x,0,$h); $m.Box('ied_strap',0.95,6.3,0.09,0.02,1); $m.Pop(); $m.Push(); $m.Move($x,0,-2.42); $m.Box('ied_strap',0.95,6.6,0.09,0.02,1); $m.Pop()
 foreach($s in -1,1){ $m.Push(); $m.Move($x,(3.42*$s),-0.66); $m.Box('ied_strap',0.95,0.09,3.55,0.02,1); $m.Pop(); $m.Push(); $m.Move($x,(3.28*$s),1.0); $m.Rot(1,0,0,(-45*$s)); $m.Box('ied_strap',0.95,0.09,0.42,0.02,1); $m.Pop() }
 $m.Push(); $m.Move($x,-1.9,1.22); $m.Box('steel',1.25,0.75,0.14,0.05,1); $m.Pop(); $m.Push(); $m.Move($x,-1.9,1.3); $m.Box('ied_strap',0.85,0.3,0.12,0.03,1); $m.Pop() }
# the board on four legs
foreach($q in @(@(-2.0,-0.9),@(-2.0,1.9),@(0.9,-0.9),@(0.9,1.9))){ $m.Push(); $m.Move($q[0],$q[1],1.05); $m.Lathe('steel',[double[]]@(0.09,0,0.09,0.55),6,0,1,0,1); $m.Pop(); $m.Push(); $m.Move($q[0],$q[1],1.6); $m.Lathe('steel',[double[]]@(0.15,0,0.15,0.1,0.001,0.12),8,0,1,0,1); $m.Pop() }
$m.Push(); $m.Move(-0.55,0.5,1.5); $m.Box('ied_board',3.4,3.2,0.1); $m.Pop()
foreach($q in @(@(-1.3,1.2,0.9,0.5,0.18),@(-0.2,1.3,0.55,0.55,0.16),@(-1.4,0.1,0.5,0.8,0.18))){ $m.Push(); $m.Move($q[0],$q[1],1.63); $m.Box('plastic_dark',$q[2],$q[3],$q[4],0.03,2); $m.Pop() }
$m.Push(); $m.Move(0.5,1.3,1.8); $m.Box('plastic_red',0.62,0.75,0.5,0.05,1); $m.Pop()
foreach($q in @(@(-0.4,0.45),@(-0.05,0.4),@(0.55,0.35))){ $m.Push(); $m.Move($q[0],$q[1],1.55); $m.Lathe('plastic_dark',[double[]]@(0.17,0,0.17,0.5,0.14,0.54),9,0,1,0,1); $m.Lathe('steel',[double[]]@(0.14,0.54,0.001,0.55),9,0,1,0,1); $m.Pop() }
$m.Push(); $m.Move(-0.75,-0.75,1.55); $m.Lathe('ied_led',[double[]]@(0.15,0,0.15,0.2,0.1,0.32,0.001,0.36),9,0,1,0,1,60); $m.Pop()
$m.Push(); $m.Move(0.25,-0.75,1.6); $m.Box('steel',0.4,0.3,0.12,0.02,1); $m.Move(0,0,0.18); $m.Rot(0,1,0,24); $m.Lathe('steel',[double[]]@(0.05,0,0.05,0.42,0.001,0.46),6,0,1,0,1); $m.Pop()
# the battery, taped down
$m.Push(); $m.Move(-3.95,0.9,1.5); $m.Rot(0,0,1,90); $m.Box('ied_cell',1.85,1.0,0.68,0.08); $m.Pop()
$m.Push(); $m.Move(-3.95,1.95,1.5); foreach($s in -1,1){ $m.Push(); $m.Move(0.24*$s,0,0); $m.Rot(1,0,0,-90); $m.Lathe('steel',[double[]]@(0.13,-0.1,0.13,0.06,0.001,0.07),8,0,1,0,1); $m.Pop() }; $m.Pop()
$m.Push(); $m.Move(-3.95,0.75,1.86); $m.Box('duct_tape',1.5,0.62,0.04,0.01,2); $m.Pop(); foreach($s in -1,1){ $m.Push(); $m.Move((-3.95+0.62*$s),0.75,1.5); $m.Box('duct_tape',0.12,0.62,0.74,0.02,2); $m.Pop() }
# the phone, two bands of tape over it
$m.Push(); $m.Move(2.75,0.55,1.62); $m.Rot(0,0,1,4)
$m.Box('plastic_dark',1.7,3.7,0.62,0.16,2)
$m.Push(); $m.Move(0,0.85,0.32); $m.Box('steel',1.3,1.15,0.03,0.01,3); $m.Move(0,0,0.02); $m.Box('plastic_yellow',1.05,0.85,0.03,0,1); $m.Pop()
foreach($a in 0..3){ foreach($b in -1,0,1){ $m.Push(); $m.Move(0.42*$b,(-0.15-0.36*$a),0.33); $m.Box('steel',0.3,0.2,0.05,0.02,1); $m.Pop() } }
$m.Tube('plastic_dark',[double[]]@(0.6,1.8,0, 0.6,2.35,0.02, 0.6,2.9,0.05),[double[]]@(0.17,0.13,0.1),7,1,$true)
$m.Pop()
$m.Push(); $m.Move(2.75,-0.95,1.98); $m.Box('duct_tape',2.0,0.5,0.04,0.01,2); $m.Pop(); foreach($s in -1,1){ $m.Push(); $m.Move((2.75+0.95*$s),-0.95,1.6); $m.Box('duct_tape',0.06,0.5,0.8,0.01,2); $m.Pop() }
# wires
function W($mat,$pts,$r=0.075){ $n=$pts.Count/3; $q=@(); for($i=0;$i -lt $n-1;$i++){ foreach($u in 0,0.33,0.66){ foreach($k in 0..2){ $p0=$pts[3*[Math]::Max($i-1,0)+$k];$p1=$pts[3*$i+$k];$p2=$pts[3*($i+1)+$k];$p3=$pts[3*[Math]::Min($i+2,$n-1)+$k]
  $q+=0.5*((2*$p1)+($p2-$p0)*$u+(2*$p0-5*$p1+4*$p2-$p3)*$u*$u+(3*$p1-$p0-3*$p2+$p3)*$u*$u*$u) } } }; foreach($k in 0..2){ $q+=$pts[3*($n-1)+$k] }; $pts=$q; $n=$pts.Count/3
 $m.Tube($mat,[double[]]$pts,[double[]](@($r)*$n),5,0.6,$true) }
W 'plastic_red' @(-3.71,2.0,1.5, -3.6,2.6,1.75, -2.7,2.75,2.05, -2.0,2.3,1.95, -1.75,1.9,1.58)
W 'plastic_dark' @(-4.19,2.0,1.5, -4.1,2.75,1.7, -2.9,3.0,1.85, -1.6,2.65,2.0, -1.2,2.0,1.58)
W 'plastic_yellow' @(2.0,1.9,1.65, 1.7,2.5,2.05, 1.1,2.4,2.2, 0.75,2.0,1.95, 0.65,1.75,1.6)
W 'plastic_red' @(1.95,0.4,1.7, 1.5,0.5,2.2, 1.15,0.2,2.15, 0.9,-0.2,1.62)
# four detonators pushed into the charges
$caps=@(@(-4.3,-1.5,0.45),@(-4.3,1.5,-1.1),@(4.3,-1.5,0.45),@(4.3,1.5,-1.1)); $i=0
foreach($q in $caps){ $s=[Math]::Sign($q[0]); $m.Push(); $m.Move(($q[0]-0.15*$s),$q[1],$q[2]); $m.Rot(0,1,0,(90*$s)); $m.Lathe('steel',[double[]]@(0.16,0,0.16,0.75,0.12,0.8,0.001,0.81),8,0,1,0,1); $m.Pop()
 $x=$q[0]+0.62*$s; $y=$q[1]; $z=$q[2]; $bx=if($s -lt 0){-2.05}else{0.95}; $by=if($y -lt 0){-0.6}else{1.2}
 W 'plastic_red' @($x,$y,($z+0.05), ($x+0.35*$s),($y*0.98),($z+0.4), ($x+0.1*$s),($y*0.9),1.5, ($x-1.2*$s),($y*0.7),1.95, ($bx),($by),1.62) 0.06
 W ($(if($i%2){'plastic_yellow'}else{'plastic_dark'})) @($x,($y+0.1),($z-0.05), ($x+0.45*$s),($y*1.06),($z+0.3), ($x+0.22*$s),($y*1.05),1.4, ($x-1.1*$s),($y*0.85),1.8, ($bx),($by+0.25),1.62) 0.06; $i++ }
"triangles: $($m.Count)"
$h=New-Object Mdl; $h.Move(0,0,-0.4); $h.Box('plastic_dark',9.6,6.9,4.2,0.2,2); $h.Smd("$work\ied_better_phys.smd")
Save-Mdl $m 'ied_better' 20 'plastic' '' 'ied_better_phys.smd'

