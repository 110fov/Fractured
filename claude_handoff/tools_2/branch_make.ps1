$ErrorActionPreference='Stop'
$here='C:\Users\Dante\AppData\Local\Temp\claude\s\635335860616\scratchpad'
Add-Type -Path "$here\MdlWood.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
$ph="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"8`"`n`t`"`$phongboost`" `"0.25`"`n`t`"`$phongfresnelranges`" `"[0.2 0.5 1]`"`n"
$bark=[Wood]::Bark(512,512,11); Save-Mat $bark 'branch_bark' $ph $false 3.5
$end=[Wood]::End(256,5); Save-Mat $end 'branch_end' '' $false 2
$split=[Wood]::Split(256,256,9); Save-Mat $split 'branch_split' '' $false 3
$bark.Save("$here\w_bark.png"); $end.Save("$here\w_end.png"); $split.Save("$here\w_split.png")
$B='branch_bark'; $E='branch_end'; $S='branch_split'
# the log lies along z like the bat: from -10 (behind the lower hand) to 21. x,y of its middle and its thickness, by z
function Mid([double]$z){ $x=0.42*[Math]::Sin(($z+10)*0.13)-0.1; $y=0.34*[Math]::Sin(($z+4)*0.19); ,@($x,$y) }
function Rad([double]$z){ $t=($z+10)/31; $r=1.42+0.62*[Math]::Min(1,[Math]::Max(0,($z+1)/9)); if($z -gt 12){ $r-=0.02*($z-12) }; $r+0.16*[Math]::Exp(-[Math]::Pow(($z-8.6)/1.7,2))+0.1*[Math]::Sin($z*0.9) }
function Log($m,[double]$z0,[double]$z1,[int]$seed,$capMat=$E){ $p=@();$rr=@(); $n=[int](($z1-$z0)/0.8)+1; for($i=0;$i -le $n;$i++){ $z=$z0+($z1-$z0)*$i/$n; $c=Mid $z; $p+=$c[0],$c[1],$z; $r=Rad $z; if($i -eq 0 -or $i -eq $n){ $r*=0.93 }; $rr+=$r }; $m.Tube($B,[double[]]$p,[double[]]$rr,22,0.0305,$true,0.05,$seed,1,$capMat) }
# the sawn stub on top of it, and the thin one that broke off
function Stub($m){ $c=Mid 8.6; $m.Tube($B,[double[]]@($c[0],$c[1],8.2, ($c[0]+1.2),($c[1]+0.05),8.5, ($c[0]+2.2),($c[1]+0.1),8.95, ($c[0]+3.1),($c[1]+0.12),9.45, ($c[0]+3.7),($c[1]+0.13),9.8),[double[]]@(1.75,1.5,1.2,1.1,1.08),16,0.09,$true,0.05,4,1,$E) }
function Spike($m){ $c=Mid 13.4; $m.Tube($B,[double[]]@($c[0],$c[1],13.2, ($c[0]+1.4),($c[1]-0.3),13.5, ($c[0]+2.3),($c[1]-0.5),13.8, ($c[0]+3.2),($c[1]-0.66),14.25),[double[]]@(0.85,0.55,0.36,0.27),9,0.12,$false,0.08,7)
  foreach($k in 0..3){ $a=$k*1.6; $dx=0.12*[Math]::Cos($a);$dy=0.12*[Math]::Sin($a); $l=0.7+0.45*(($k*7)%4)/3; $m.Tube($S,[double[]]@(($c[0]+3.05+$dy*0.5),($c[1]-0.63+$dx),(14.17+$dy), ($c[0]+3.05+$l*0.6),($c[1]-0.66+$dx),(14.17+$dy+$l*0.3), ($c[0]+3.05+$l*1.2),($c[1]-0.7+$dx*0.6),(14.17+$dy+$l*0.62)),[double[]]@(0.17,0.12,0.012),5,0.3,$false,0.1,(20+$k)) } }
# where it broke: a ring of torn points round z, pointing along +-z
function Torn($m,[double]$z,[double]$dir,[int]$seed){ $rnd=New-Object Random $seed; $c=Mid $z; $R=Rad $z; for($k=0;$k -lt 26;$k++){ $a=$rnd.NextDouble()*6.283; $q=$R*0.86*[Math]::Sqrt($rnd.NextDouble()); $l=(0.7+2.9*[Math]::Pow($rnd.NextDouble(),1.7))*(1.15-0.4*$q/$R); $w=0.2+0.26*$rnd.NextDouble(); $x=$c[0]+$q*[Math]::Cos($a); $y=$c[1]+$q*[Math]::Sin($a); $ox=0.22*($rnd.NextDouble()-0.5); $oy=0.22*($rnd.NextDouble()-0.5)
   $m.Tube($S,[double[]]@($x,$y,($z-$dir*0.5), ($x+$ox*0.4),($y+$oy*0.4),($z+$dir*$l*0.5), ($x+$ox),($y+$oy),($z+$dir*$l)),[double[]]@($w,($w*0.72),0.015),5,0.16,$false,0.12,($seed*50+$k),0.7) } }
# a rough hull for the engine to bump about
function Hull($name,[double]$z0,[double]$z1){ $h=New-Object Mdl; $h.Rot(0,0,1,-90); $n=4; $p=@();$rr=@(); for($i=0;$i -le $n;$i++){ $z=$z0+($z1-$z0)*$i/$n; $c=Mid $z; $p+=$c[0],$c[1],$z; $rr+=(Rad $z) }; $h.Tube($B,[double[]]$p,[double[]]$rr,8,0.05,$true); $h.Smd("$work\$name.smd"); "$name.smd" }
$m=New-Object Mdl; $m.Rot(0,0,1,-90); Log $m -10 21 3; Stub $m; Spike $m; Save-Mdl $m 'tree_branch' 3 'wood' '' (Hull 'branch_phys' -10 21)
$m=New-Object Mdl; $m.Rot(0,0,1,-90); Log $m -10 6 3 $S; Torn $m 6 1 5; Save-Mdl $m 'tree_branch_a' 1.5 'wood' '' (Hull 'brancha_phys' -10 6.6)
$m=New-Object Mdl; $m.Rot(0,0,1,-90); Log $m 6 21 3 $S; Stub $m; Spike $m; Torn $m 6 (-1) 9; Save-Mdl $m 'tree_branch_b' 1.5 'wood' '' (Hull 'branchb_phys' 5.4 21)
# splinters: a long torn wedge, bark left on one side, frayed at the thick end
function Splinter($i,$len,$wid,$seed){ $m=New-Object Mdl; $rnd=New-Object Random $seed; $h=$len/2; $k=0.18*($rnd.NextDouble()-0.5)*2
  $m.Tube($S,[double[]]@(0,0,(-$h), (0.05+$k*0.4),0,(-$h*0.5), ($k),0.04,0, ($k*0.7),0.02,($h*0.55), 0,0,$h),[double[]]@(($wid*0.75),$wid,($wid*0.82),($wid*0.45),0.012),9,0.13,$true,0.16,$seed,0.5,$S)
  $m.Push(); $m.Move(0,($wid*0.2),0); $m.Tube($B,[double[]]@(0,0,(-$h*0.96), ($k*0.6),0,(-$h*0.35), ($k),0.04,($h*0.1), ($k*0.7),0,($h*0.38)),[double[]]@(($wid*0.6),($wid*0.88),($wid*0.62),0.03),9,0.09,$true,0.14,($seed+1),0.42,$S); $m.Pop()
  foreach($q in 0..4){ $x=$wid*1.1*($rnd.NextDouble()-0.5); $l=0.35+0.9*$rnd.NextDouble(); $m.Tube($S,[double[]]@($x,0,(-$h+0.3), ($x*1.1),0.03,(-$h-$l*0.5), ($x*1.25),0.05,(-$h-$l)),[double[]]@(0.11,0.07,0.01),5,0.3,$false,0.1,($seed*9+$q),0.7) }
  Save-Mdl $m "wood_splinter$i" 0.4 'wood' }
Splinter 1 8.2 0.62 21; Splinter 2 6.6 0.5 33; Splinter 3 9.4 0.55 47




