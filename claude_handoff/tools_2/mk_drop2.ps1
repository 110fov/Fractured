. 'C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad\mk_drop0.ps1'
$rnd=New-Object Random 9; $B='drop_board'; $T='drop_batten'
function Bx($mat,$x,$y,$z,$sx,$sy,$sz,$bev=0.12,$uv=12){ $m.Push(); $m.Move($x,$y,$z); $m.Box($mat,$sx,$sy,$sz,$bev,$uv); $m.Pop() }
function Quad($mat,$w,$h){ $m.Tris($mat,[double[]]@(0,(-$w),(-$h),0,1, 0,$w,(-$h),1,1, 0,$w,$h,1,0, 0,(-$w),(-$h),0,1, 0,$w,$h,1,0, 0,(-$w),$h,0,0)) }
# 26 wide, 22 high, on two skids
$m=New-Object Mdl
Bx 'plastic_dark' 0 0 11.2 23.6 23.6 19 0.1 0
foreach($s in -1,1){ Bx $T (8.6*$s) 0 0.8 3.2 26 1.6 0.2 12; }
# four boards on each side, none of them quite straight
for($f=0;$f -lt 4;$f++){ $m.Push(); $m.Rot(0,0,1,(90*$f)); for($i=0;$i -lt 4;$i++){ $m.Push(); $m.Move((12.1+$rnd.NextDouble()*0.14),0,(4.1+4.72*$i)); $m.Rot(1,0,0,($rnd.NextDouble()*0.7-0.35)); $m.Move(0,($rnd.NextDouble()*0.2-0.1),0); $m.Rot(0,0,1,90); $m.Box($B,24.6,1.1,4.5,0.14,(24.6)); $m.Pop() }
 $m.Push(); $m.Move(12.8,0,12); Quad 'drop_sign' 6.9 6.9; $m.Pop()
 # battens up the ends of it, iron over the corner
 foreach($s in -1,1){ $m.Push(); $m.Move(12.95,(10.3*$s),11.3); $m.Box($T,1.0,2.7,19.4,0.18,9); $m.Pop(); foreach($z in 3.4,19.2){ $m.Push(); $m.Move(13.5,(10.3*$s),$z); $m.Rot(0,1,0,90); $m.Lathe('steel',[double[]]@(0.42,-0.1,0.42,0.08,0.24,0.22,0.001,0.24),7,0,1,0,1); $m.Pop() } }
 foreach($z in 3.0,19.6){ $m.Push(); $m.Move(13.0,13.0,$z); $m.Box('steel',0.5,0.5,3.4,0.1,2); $m.Pop(); $m.Push(); $m.Move(13.3,11.9,$z); $m.Box('steel',0.22,2.4,3.4,0.05,2); $m.Pop(); $m.Push(); $m.Move(11.9,13.3,$z); $m.Box('steel',2.4,0.22,3.4,0.05,2); $m.Pop() }
 $m.Pop() }
# the lid: five boards and two battens across
for($i=0;$i -lt 5;$i++){ $m.Push(); $m.Move(0,(-10.4+5.2*$i),(21.35+$rnd.NextDouble()*0.12)); $m.Rot(0,0,1,($rnd.NextDouble()*0.6-0.3)); $m.Box($B,26.4,5.0,1.1,0.16,26.4); $m.Pop() }
foreach($s in -1,1){ Bx $T (8.8*$s) 0 22.35 2.6 25.6 0.9 0.16 9 }
# webbing round it both ways, with a ratchet on each, up to the ring
foreach($q in 0,1){ $m.Push(); $m.Rot(0,0,1,(90*$q)); $u=0.18*$q
 foreach($s in -1,1){ $m.Push(); $m.Move((13.75+$u)*$s,0,11); $m.Box('drop_web',0.2,1.9,22.6,0.05,2); $m.Pop(); $m.Push(); $m.Move((6.9*$s),0,(24.5+$u)); $m.Rot(0,1,0,(18*$s)); $m.Box('drop_web',14.6,1.9,0.2,0.05,2); $m.Pop(); $m.Push(); $m.Move((13.7*$s),0,22.3); $m.Box('steel',0.7,2.5,0.8,0.1,1); $m.Pop() }
 $m.Push(); $m.Move((14.05+$u),0,17.6); $m.Box('steel',0.7,2.7,3.4,0.14,1); $m.Move(0.5,0,0.4); $m.Box('plastic_dark',0.5,2.0,2.2,0.1,1); $m.Pop(); $m.Pop() }
$m.Push(); $m.Move(0,0,26.6); $m.Lathe('steel',[double[]]@(1.1,-0.3,1.7,-0.3,1.7,0.3,1.1,0.3,1.1,-0.3),14,0,1,0,1); $m.Pop()
# rope handles
foreach($s in -1,1){ $m.Tube('supply_rope',[double[]]@((-3.4),(13.4*$s),19.4,(-3.0),(15*$s),16.2,0,(15.4*$s),15.2,3.0,(15*$s),16.2,3.4,(13.4*$s),19.4),[double[]]@(0.4,0.42,0.44,0.42,0.4),7,0.25,$true) }
# a lamp on one corner, a smoke can taped to the other
$m.Push(); $m.Move(8.8,9.4,22.8); $m.Lathe('plastic_dark',[double[]]@(1.7,0,1.7,0.7,1.3,0.95,1.3,1.0),12,0,1,0,1); $m.Lathe('drop_lamp',[double[]]@(1.22,0.95,1.22,2.2,0.9,2.9,0.4,3.2,0.001,3.25),12,0,1,0,1,60); foreach($a in 0,1){ $m.Push(); $m.Rot(0,0,1,(90*$a)); foreach($s in -1,1){ $m.Push(); $m.Move((1.42*$s),0,2.2); $m.Box('steel',0.16,0.16,2.6,0,1); $m.Pop() }; $m.Move(0,0,3.45); $m.Box('steel',2.9,0.16,0.16,0,1); $m.Pop() }; $m.Pop()
$m.Push(); $m.Move(-8.8,-2.4,24.0); $m.Rot(1,0,0,90); $m.Lathe('drop_can',[double[]]@(0.001,0,1.2,0,1.25,0.2,1.25,6.4,1.1,6.7,0.5,6.8,0.5,7.5,0.001,7.6),14,0,1,0,1); $m.Pop()
foreach($y in -3.8,-7.6){ $m.Push(); $m.Move(-8.8,$y,24.1); $m.Rot(1,0,0,90); $m.Lathe('duct_tape',[double[]]@(1.3,-0.5,1.32,-0.5,1.32,0.5,1.3,0.5),14,0,2,0,1); $m.Pop(); Bx 'duct_tape' -8.8 $y 22.95 3.4 1.0 0.14 0.02 2 }
"crate $($m.Count)"
$h=New-Object Mdl; $h.Push(); $h.Move(0,0,11); $h.Box($T,27,27,22,0,0.1); $h.Pop(); $h.Smd("$work\supply_phys.smd")
Save-Mdl $m 'supply_crate' 40 'wood' '' 'supply_phys.smd'
# boards for when it breaks
$m=New-Object Mdl; $m.Box($B,13,1.1,4.5,0.14,24.6); Save-Mdl $m 'supply_board' 2 'wood'
$m=New-Object Mdl; $m.Box($B,7.5,1.1,3.0,0.14,24.6); $m.Push(); $m.Move(4.3,0,-0.5); $m.Rot(0,1,0,14); $m.Box($B,2.6,0.8,1.3,0.1,24.6); $m.Pop(); Save-Mdl $m 'supply_board_b' 1.4 'wood'
$h=New-Object Mdl; $h.Push(); $h.Move(0,0,75); $h.Box('supply_rope',80,80,30,0,0.1); $h.Pop(); $h.Smd("$work\chute_phys.smd")
Save-Mdl ([Drop]::Chute()) 'supply_chute' 5 'cloth' '' 'chute_phys.smd'
$h=New-Object Mdl; $h.Box('steel',150,20,20,0,0.1); $h.Smd("$work\plane_phys.smd")
Save-Mdl ([Drop]::Plane()) 'supply_plane' 50 'metal' '' 'plane_phys.smd'