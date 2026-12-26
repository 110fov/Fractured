param([switch]$Write)
$ErrorActionPreference='Stop'
$sp=$PSScriptRoot
Add-Type -Path "$sp\MdlTank.cs","$sp\Food.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
$T=New-Object 'System.Collections.Generic.Dictionary[string,System.Drawing.Bitmap]'; $V=@{}; $NRM=@{}
$PH="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"{0}`"`n`t`"`$phongboost`" `"{1}`"`n`t`"`$phongfresnelranges`" `"[0.3 0.6 1]`"`n"
function C($r,$g,$b,$a=255){ [Drawing.Color]::FromArgb($a,$r,$g,$b) }
function Br($c){ New-Object Drawing.SolidBrush $c }
function Tex($n,$bmp,$more='',$bump=0){ $T["food_$n"]=$bmp; $V["food_$n"]=$more; $NRM["food_$n"]=$bump }
function Gr($b){ $q=[Drawing.Graphics]::FromImage($b); $q.SmoothingMode='AntiAlias'; $q.TextRenderingHint='AntiAlias'; $q }
function Noise($w,$h,$x,$y,$cells,$oct,$seed,$lo=0.3,$hi=0.7,$grain=0.06){ [Food]::Tex($w,$h,[int[]]$x,[int[]]$y,$cells,$oct,$seed,$lo,$hi,$grain) }
$rnd=New-Object Random 11
# bread
Tex crust (Noise 128 128 (150,92,42) (186,124,64) 4 4 1) '' 0.6
$b=Noise 256 256 (232,212,170) (216,190,142) 10 4 2; $q=Gr $b; for($i=0;$i -lt 420;$i++){ $r=$rnd.NextDouble()*3.2+0.8; $x=$rnd.Next(256);$y=$rnd.Next(256); $q.FillEllipse((Br (C 188 158 112 (60+$rnd.Next(90)))),$x,$y,[float]$r,[float]($r*0.8)) }; Tex crumb $b '' 1
$b=Noise 256 256 (232,212,170) (204,160,100) 5 4 22 0.35 0.75; Tex slice $b '' 0.8
$b=Noise 256 256 (178,104,40) (206,138,62) 3 4 3; $q=Gr $b; for($i=0;$i -lt 90;$i++){ $x=$rnd.Next(4,246);$y=$rnd.Next(4,246); $s=$q.Save(); $q.TranslateTransform($x,$y); $q.RotateTransform($rnd.Next(180)); $q.FillEllipse((Br (C 110 62 24 150)),-5,-2.4,11,7); $q.FillEllipse((Br (C 240 222 178)),-5,-3.2,10,6); $q.Restore($s) }; Tex bun $b ($PH -f 18,0.6) 1.2
Tex bunside (Noise 128 128 (196,132,62) (226,176,104) 4 4 4) '' 0.4
# inside it
Tex ham (Noise 128 128 (222,136,130) (240,172,162) 5 4 5) ($PH -f 30,0.8) 0.3
Tex cheese (Noise 64 64 (244,182,52) (250,196,72) 3 3 6) ($PH -f 26,0.7) 0
$b=Noise 128 128 (98,156,48) (156,200,84) 4 4 7; $q=Gr $b; for($i=0;$i -lt 14;$i++){ $x=$rnd.Next(128); $q.DrawLine((New-Object Drawing.Pen (C 196 220 140 120),1.4),$x,0,($x+$rnd.Next(-30,30)),128) }; Tex lettuce $b ($PH -f 24,0.7) 0.8
Tex tomato (Noise 128 128 (196,36,22) (226,72,42) 5 4 8) ($PH -f 40,1.4) 0.3
Tex patty (Noise 128 128 (72,40,22) (118,70,42) 12 4 9) ($PH -f 14,0.5) 2
Tex pattyin (Noise 128 128 (140,86,58) (108,62,40) 14 3 10) '' 1.4
# fruit
$b=Noise 256 128 (164,24,20) (204,150,48) 4 3 12 0.52 0.95; $q=Gr $b; for($i=0;$i -lt 260;$i++){ $x=$rnd.Next(256);$y=$rnd.Next(10,100); $q.DrawLine((New-Object Drawing.Pen (C 226 176 80 (30+$rnd.Next(60))),1),$x,$y,$x,($y+$rnd.Next(8,40))) }; for($i=0;$i -lt 160;$i++){ $q.FillEllipse((Br (C 240 214 150 120)),$rnd.Next(256),$rnd.Next(128),1.6,1.6) }; Tex apple $b ($PH -f 45,1.6) 0
Tex appleflesh (Noise 128 128 (246,234,190) (228,206,146) 7 4 13) ($PH -f 30,0.5) 0.6
Tex stem (Noise 32 64 (70,48,26) (96,70,40) 4 3 14)
$b=Noise 128 256 (240,198,40) (226,178,34) 3 3 15; $q=Gr $b; foreach($x in 0,25,51,77,102){ $q.DrawLine((New-Object Drawing.Pen (C 196 150 30 130),2),$x,0,$x,256) }; for($i=0;$i -lt 70;$i++){ $q.FillEllipse((Br (C 96 64 22 (90+$rnd.Next(120)))),$rnd.Next(128),$rnd.Next(256),(1+$rnd.Next(4)),(1+$rnd.Next(5))) }; Tex bananapeel $b ($PH -f 22,0.6) 0
Tex bananain (Noise 64 64 (246,232,186) (236,214,150) 5 3 16) ''
Tex banana (Noise 128 128 (250,236,190) (238,214,154) 8 4 17) ($PH -f 20,0.4) 0.5
# chocolate and what it is wrapped in
Tex choc (Noise 64 64 (66,36,20) (80,46,26) 4 3 18 0.3 0.7 0.03) ($PH -f 30,1) 0
Tex chocin (Noise 128 128 (92,56,34) (62,34,20) 12 3 19) '' 1.2
$b=Noise 128 128 (176,180,186) (228,231,236) 14 4 20 0.35 0.6; Tex foil $b ("`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.18 0.18 0.18]`"`n"+($PH -f 34,2.4)) 2
function Say($q,$t,$size,$x,$y,$c,$f='Arial Narrow',$st='Bold'){ $ft=New-Object Drawing.Font $f,$size,([Drawing.FontStyle]::$st),([Drawing.GraphicsUnit]::Pixel); $m=$q.MeasureString($t,$ft); $q.DrawString($t,$ft,(Br $c),[float]($x-$m.Width/2),[float]$y); $ft.Dispose() }
$b=New-Object Drawing.Bitmap 256,256; $q=Gr $b; $q.Clear((C 34 44 74)); $q.FillRectangle((Br (C 196 160 84)),0,20,256,5); $q.FillRectangle((Br (C 196 160 84)),0,228,256,5); Say $q 'DARK' 58 128 48 (C 236 226 204) 'Georgia'; Say $q 'CHOCOLATE' 35 128 116 (C 236 226 204) 'Georgia'; Say $q '70% cocoa   100 g' 18 128 178 (C 196 160 84) 'Georgia' 'Italic'; [Mdl]::Grunge($b,0.1,7,3); $b.RotateFlip([Drawing.RotateFlipType]::RotateNoneFlipX); Tex wrapper $b ($PH -f 24,0.7) 0
# tin
$b=New-Object Drawing.Bitmap 512,256; $q=Gr $b; $q.Clear((C 28 88 92)); foreach($o in 0,256){ $q.FillEllipse((Br (C 238 226 196)),($o+34),52,188,132); Say $q 'BAKED' 44 ($o+128) 66 (C 158 40 24) 'Georgia'; Say $q 'BEANS' 50 ($o+128) 106 (C 158 40 24) 'Georgia'; Say $q 'in tomato sauce' 20 ($o+128) 194 (C 238 226 196) 'Georgia' 'Italic' }; $q.FillRectangle((Br (C 196 150 60)),0,10,512,7); $q.FillRectangle((Br (C 196 150 60)),0,238,512,7); [Mdl]::Grunge($b,0.13,8,4); Tex tinlabel $b '' 0
$b=Noise 128 128 (150,154,158) (186,190,194) 6 3 21 0.3 0.7 0.05; Tex metal $b ("`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.22 0.22 0.22]`"`n"+($PH -f 40,1.6)) 0
$b=Noise 256 256 (176,68,20) (200,88,30) 6 3 23; $q=Gr $b; for($i=0;$i -lt 240;$i++){ $s=$q.Save(); $q.TranslateTransform($rnd.Next(256),$rnd.Next(256)); $q.RotateTransform($rnd.Next(180)); $q.FillEllipse((Br (C 120 40 10 190)),-11,-6,24,16); $q.FillEllipse((Br (C (206+$rnd.Next(26)) (128+$rnd.Next(26)) 62)),-11,-7.5,22,14); $q.FillEllipse((Br (C 244 190 128 150)),-6,-5,8,4); $q.Restore($s) }; Tex beans $b ($PH -f 40,1.6) 1.6
# drinks
Tex bottle_pet (Noise 64 64 (206,224,232) (216,232,238) 3 2 24) "`t`"`$translucent`" `"1`"`n`t`"`$alpha`" `"0.3`"`n`t`"`$nocull`" `"1`"`n`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.3 0.32 0.34]`"`n$($PH -f 70,4)" 0
Tex water (Noise 32 32 (150,196,214) (160,204,220) 3 2 25) "`t`"`$translucent`" `"1`"`n`t`"`$alpha`" `"0.35`"`n`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.2 0.22 0.24]`"`n" 0
$b=New-Object Drawing.Bitmap 512,128; $q=Gr $b; $q.Clear((C 236 243 246)); foreach($o in 0,256){ $p=New-Object Drawing.Drawing2D.GraphicsPath; $p.AddPolygon([Drawing.PointF[]]@([Drawing.PointF]::new($o+10,128),[Drawing.PointF]::new($o+62,58),[Drawing.PointF]::new($o+92,92),[Drawing.PointF]::new($o+134,40),[Drawing.PointF]::new($o+206,128))); $q.FillPath((Br (C 122 170 196)),$p); Say $q 'SPRING' 34 ($o+128) 6 (C 24 74 122); Say $q 'WATER' 40 ($o+128) 74 (C 255 255 255) }; $q.FillRectangle((Br (C 24 74 122)),0,120,512,8); Tex waterlabel $b '' 0
$b=New-Object Drawing.Bitmap 128,32; $q=Gr $b; $q.Clear((C 36 96 158)); for($i=0;$i -lt 32;$i++){ $q.FillRectangle((Br (C 24 70 120)),($i*4),0,1.6,32) }; Tex cap $b ($PH -f 20,0.7) 0
Tex cup (Noise 64 64 (238,234,226) (226,220,208) 4 3 26) '' 0.2
$b=Noise 256 128 (146,102,62) (160,116,74) 6 3 27; $q=Gr $b; for($i=0;$i -lt 64;$i++){ $q.DrawLine((New-Object Drawing.Pen (C 112 76 44 110),1.2),($i*4),0,($i*4),128) }; Say $q 'HOT' 40 64 14 (C 58 36 20) 'Georgia'; Say $q 'COFFEE' 26 64 62 (C 58 36 20) 'Georgia'; Say $q 'HOT' 40 192 14 (C 58 36 20) 'Georgia'; Say $q 'COFFEE' 26 192 62 (C 58 36 20) 'Georgia'; Tex sleeve $b '' 0.6
Tex lid (Noise 32 32 (30,30,32) (38,38,40) 3 2 28) ($PH -f 24,0.8) 0
$b=New-Object Drawing.Bitmap 512,256; $q=Gr $b; $q.Clear((C 22 24 28)); foreach($o in 0,256){ $p=New-Object Drawing.Drawing2D.GraphicsPath; $p.AddPolygon([Drawing.PointF[]]@([Drawing.PointF]::new($o+150,20),[Drawing.PointF]::new($o+84,132),[Drawing.PointF]::new($o+124,132),[Drawing.PointF]::new($o+98,232),[Drawing.PointF]::new($o+178,104),[Drawing.PointF]::new($o+134,104))); $q.FillPath((Br (C 214 236 40)),$p); $s=$q.Save(); $q.TranslateTransform($o+128,150); $q.RotateTransform(-8); Say $q 'SURGE' 62 0 -40 (C 250 250 250) 'Arial Narrow' 'Bold'; $q.Restore($s); Say $q 'energy drink  500 ml' 17 ($o+128) 224 (C 214 236 40) }; Tex canlabel $b ("`t`"`$envmap`" `"env_cubemap`"`n`t`"`$envmaptint`" `"[0.08 0.08 0.08]`"`n"+($PH -f 34,1.6)) 0

# ------------------------------------------------------------------ shapes. x: where it is bitten, z: up
function New-M { $m=New-Object Mdl; $m.Push(); $m.Rot(0,0,1,-90); $m }
function D([object[]]$a){ ,([double[]]$a) }
$SHP=@{} # name -> group -> list of shapes
# burger: every layer has the same bites taken out of it
$bb=@((D @()),(D 3.2,0,0,1.45),(D 3.0,0.5,0,1.7, 2.1,-1.5,0,1.5),(D 1.7,1.0,0,2.1, 1.5,-1.4,0,2.0),(D 0.9,1.25,0,2.1, 0.8,-1.55,0,2.15))
$SHP.burger=@(); foreach($bt in $bb){ $m=New-M
  $bz={ param($z) $o=@($bt); for($i=2;$i -lt $o.Count;$i+=4){ $o[$i]=$z }; ,([double[]]$o) }
  function L($mo,$mi,$ol,$pr,$z,$ro=0,$rf=1,$seg=34,$rows=13,$se=3){ [Food]::Solid($m,"food_$mo","food_$mi",$ol,$pr,$seg,$rows,(& $bz $z),(D -0.9,0,$z),$ro,$rf,0,$null,0,0.22,0.07,0.05,$se) }
  L bunside crumb ([Food]::Round(2.72)) ([Food]::Slab(-1.55,-0.75,0.22)) -1.15 0.05
  L patty pattyin ([Food]::Round(2.78,0.02,5)) ([Food]::Slab(-0.78,-0.05,0.14)) -0.4 0.12 2.2
  L cheese cheese ([Food]::Super(2.75,2.75,5)) ([Food]::Slab(-0.08,0.05,0.03)) -0.015 0.05 0.8 34 7
  L tomato tomato ([Food]::Round(2.35)) ([Food]::Slab(0.04,0.3,0.06)) 0.17 0.03
  L lettuce lettuce ([Food]::Round(2.95,0.045,9,0.03)) ([Food]::Slab(0.24,0.44,0.05)) 0.34 0.2 1.5 44 9
  L bun crumb ([Food]::Round(2.8)) ([Food]::Dome(0.42,1.75,0.62,7)) 0.8 0.05
  $SHP.burger+=$m }
# sandwich, cut from corner to corner: the point goes in first
$bs=@((D @()),(D 3.3,0,0,1.5),(D 2.6,0.4,0,1.75, 1.9,-1.1,0,1.35),(D 1.4,1.1,0,1.9, 1.2,-1.2,0,1.8),(D 0.2,1.4,0,2.0, 0.1,-1.5,0,2.0))
$SHP.sandwich=@(); foreach($bt in $bs){ $m=New-M
  function L2($mo,$mi,$s2,$pr,$z,$ro=0,$rf=1,$rows=11){ [Food]::Solid($m,"food_$mo","food_$mi",([Food]::Tri($s2,0.12)),$pr,48,$rows,(& $bz $z),(D -1.3,0,$z),$ro,$rf,0,$null,0,0.2,0.07,0.05,4) }
  L2 slice crumb 5.0 ([Food]::Slab(-1.05,-0.4,0.05)) -0.7 0.04; L2 ham ham 5.05 ([Food]::Slab(-0.4,-0.18,0.03)) -0.29 0.12 1.6 9; L2 cheese cheese 4.95 ([Food]::Slab(-0.18,-0.06,0.02)) -0.12 0.03 1 7
  L2 tomato tomato 4.6 ([Food]::Slab(-0.06,0.16,0.03)) 0.05 0.03; L2 lettuce lettuce 5.2 ([Food]::Slab(0.14,0.36,0.03)) 0.25 0.22 1.7 9; L2 slice crumb 5.0 ([Food]::Slab(0.34,1.0,0.05)) 0.67 0.04
  # the crust along the back
  if($SHP.sandwich.Count -lt 4){ $m.Push(); $m.Move(-2.08,0,-0.72); $m.Box('food_crust',0.14,6.6,0.6,0.06,2); $m.Move(0,0,1.39); $m.Box('food_crust',0.14,6.6,0.6,0.06,2); $m.Pop() }
  $SHP.sandwich+=$m }
# apple
$ap=D 0,-1.42, 0.2,-1.58, 0.45,-1.62, 0.7,-1.35, 0.9,-0.7, 1.0,0.1, 0.97,0.75, 0.82,1.25, 0.55,1.5, 0.3,1.42, 0.12,1.15, 0,1.0
$ba=@((D @()),(D 2.5,0,0.2,1.35),(D 2.4,0.5,0.4,1.55, 1.8,-1.5,0,1.3),(D 2.1,0.9,0.1,1.7, 1.7,-1.6,0,1.6, 0.1,2.4,0,1.4),(D 2.15,0,0,1.62, 0,2.15,0,1.6, 0,-2.15,0,1.6, 1.5,1.5,0,1.5, 1.5,-1.5,0,1.5, -2.15,0,0,1.55))
$SHP.apple=@(); foreach($bt in $ba){ $m=New-M; [Food]::Solid($m,'food_apple','food_appleflesh',([Food]::Round(1.95,0.02,5)),$ap,44,32,$bt,(D -0.1,0,0),0.05,0.6,0,$null,1,0.3,0.025,0.05,5); $m.Tube('food_stem',(D 0,0,1.05, 0.05,0.02,1.5, 0.2,0.05,1.95),(D 0.07,0.06,0.09),6,0.3,$true); $SHP.apple+=$m }
# banana: the peel hangs down in strips, the fruit gets shorter. bent toward +x
$bp=D 0,-4.6, 0.6,-4.55, 0.85,-4.2, 1,-2.5, 1,1.5, 0.92,3.3, 0.7,4.3, 0.35,4.75, 0,4.85
$BEND=11.0
$SHP.banana=@(); $k=0; foreach($cut in 9,4.6,3.2,1.8,0.5){ $m=New-M; $bt=if($k -eq 0){D @()}else{D 0.45,0.25,($cut+1.35),1.5, -0.4,-0.35,($cut+1.5),1.5}
  [Food]::Solid($m,'food_banana','food_banana',([Food]::Round(0.82,0.03,5)),$bp,20,26,$bt,(D 0,0,-2.6),0.03,1.2,$BEND,$null,0,0.4,0.05,0.05,6)
  # what is left of the peel round the lower half
  [Food]::Solid($m,'food_bananapeel','food_bananain',([Food]::Round(0.97,0.03,5)),(D 0,-4.95, 0.35,-4.9, 0.8,-4.4, 1,-2.6, 1,0.05, 0.9,0.1),20,12,(D @()),(D 0,0,-2),0.02,1,$BEND,$null,1,0.3)
  $m.Tube('food_stem',(D ($BEND-($BEND)*[Math]::Cos(4.9/$BEND)),0,(-$BEND*[Math]::Sin(4.9/$BEND)), 0.95,0,-5.15),(D 0.33,0.24),8,0.3,$true)
  for($s=0;$s -lt 4;$s++){ $an=0.5+$s*[Math]::PI/2; $n=9; $w=5; $P=New-Object 'System.Numerics.Vector3[,]' $n,$w; $U=New-Object 'System.Numerics.Vector2[,]' $n,$w; $lng=3.5+0.5*[Math]::Sin($s*2.3)
    for($i=0;$i -lt $n;$i++){ $f=$i/($n-1); $th=$f*2.65; $rr=0.96+0.75*(1-[Math]::Cos($th))*0.62+0.25*$f; $zz=0.05+0.9*[Math]::Sin($th)-[Math]::Max([double]0,$f-0.5)*2*($lng-1.4); $hw=(0.72*(1-0.75*[Math]::Pow($f,3)))
      for($j=0;$j -lt $w;$j++){ $o=($j/($w-1)-0.5)*2; $aa=$an+$o*$hw/[Math]::Max($rr*0.8,0.8); $P[$i,$j]=New-Object System.Numerics.Vector3 ([float]([Math]::Cos($aa)*$rr)),([float]([Math]::Sin($aa)*$rr)),([float]($zz)); $U[$i,$j]=New-Object System.Numerics.Vector2 ([float](0.25*$j/($w-1)+$s*0.25)),([float](0.5-0.5*$f)) } }
    $m.Sheet('food_bananapeel',$P,$U,$false,$false,$false); $m.Sheet('food_bananain',$P,$U,$false,$true,$false) }
  $SHP.banana+=$m; $k++ }
# chocolate: up is where it is bitten, the paper round the lower half. flat side looks to x
$SHP.chocolate=@(); $k=0; foreach($cut in 9,3.4,2.2,1.0,-0.1){ $m=New-M; $m.Push(); $m.Rot(0,1,0,-90); $bt=if($k -eq 0){D @()}else{D ($cut+1.3),0.9,0,1.5, ($cut+1.15),-1.0,0,1.45}
  [Food]::Solid($m,'food_choc','food_chocin',([Food]::Super(4.2,1.85,14)),(D 0,-0.26, 0.97,-0.26, 1,-0.18, 1,0.2, 0.975,0.3, 0,0.3),84,26,$bt,(D -2.4,0,0),0,1,0,(D 1.2,0.16),0,0.3,0.05,0.04,7)
  $m.Pop(); $m.Push(); $m.Move(0.02,0,-2.35); $m.Box('food_foil',0.78,3.95,4.0,0.08,3); $m.Tris('food_wrapper',(D 0.4,-1.95,-1.96,1,1, 0.4,1.95,-1.96,0,1, 0.4,1.95,1.7,0,0, 0.4,-1.95,-1.96,1,1, 0.4,1.95,1.7,0,0, 0.4,-1.95,1.7,1,0)); $m.Tris('food_wrapper',(D -0.4,1.95,-1.96,1,1, -0.4,-1.95,-1.96,0,1, -0.4,-1.95,1.7,0,0, -0.4,1.95,-1.96,1,1, -0.4,-1.95,1.7,0,0, -0.4,1.95,1.7,1,0)); $m.Pop()
  # torn foil standing up out of it
  for($sd=-1;$sd -le 1;$sd+=2){ $n=3;$w=13; $P=New-Object 'System.Numerics.Vector3[,]' $n,$w; $U=New-Object 'System.Numerics.Vector2[,]' $n,$w; for($i=0;$i -lt $n;$i++){ for($j=0;$j -lt $w;$j++){ $y=($j/($w-1)-0.5)*3.95; $h=0.3+0.42*[Math]::Abs([Math]::Sin($j*2.1+$sd))+0.2*[Math]::Sin($j*0.9); $P[$i,$j]=New-Object System.Numerics.Vector3 ([float]($sd*(0.38+0.16*$i*$h)+0.02)),([float]$y),([float](-0.4+$i/2*$h)); $U[$i,$j]=New-Object System.Numerics.Vector2 ([float]($j/4)),([float]($i/3)) } }; $m.Sheet('food_foil',$P,$U,$false,$false,$true) }
  $SHP.chocolate+=$m; $k++ }
# tin of beans, open, the lid bent back; what is in it sinks
$SHP.tin=@(); $k=0; foreach($lv in 5.0,4.0,3.0,1.8,0.35){ $m=New-M
  $m.Lathe('food_tinlabel',(D 1.93,0.35, 1.93,5.15),28,0,1,0,1); $m.Lathe('food_metal',(D 0,0.12, 1.75,0.12, 1.85,0, 1.98,0.08, 1.98,0.3, 1.93,0.36),28,0,2,0,1); $m.Lathe('food_metal',(D 1.93,5.14, 1.99,5.2, 1.99,5.42, 1.9,5.48, 1.84,5.4, 1.84,0.2, 0,0.2),28,0,2,0,2)
  if($k -lt 4){ [Food]::Solid($m,'food_beans','food_beans',([Food]::Round(1.83)),(D 0,($lv-0.12), 1,($lv-0.12), 1,$lv, 0,$lv),24,14,(D @()),(D 0,0,($lv-0.06)),0.16,2.2,0,$null,0,0.3) } else { $m.Lathe('food_beans',(D 1.84,0.24, 1.2,0.24, 0,0.24),20,0,1,0,1) }
  $m.Push(); $m.Move(-1.85,0,5.45); $m.Rot(0,1,0,-68); $m.Move(1.85,0,0); $m.Lathe('food_metal',(D 0,0.02, 1.2,0.02, 1.3,0.08, 1.4,0.02, 1.8,0.02, 1.82,0.08, 1.8,0.12, 0,0.12),26,0,2,0,2); $m.Pop(); $SHP.tin+=$m; $k++ }
# bottle of water; the level goes down
$wl=8.9,7.2,5.4,3.6,1.6,0.25; $SHP.water=@(); foreach($lv in $wl){ $m=New-M
  $pr={ param($h) if($h -le 7.6){1.52}elseif($h -ge 9.6){0.58}else{1.52-0.94*(($h-7.6)/2.0)} }; $o=@(0,0.2, 1.3,0.2, 1.5,0.4); foreach($h in 3.0,7.6,8.4,9.0,9.6){ if($h -lt $lv){ $o+=(& $pr $h),$h } }; $o+=(& $pr $lv),$lv,0,$lv; if($lv -gt 0.5){ $m.Lathe('food_water',[double[]]$o,24,0,1,0,1) }
  $m.Lathe('food_waterlabel',(D 1.66,3.6, 1.66,6.0),28,0,1,0,1)
  $m.Lathe('food_bottle_pet',(D 0,0.35, 0.7,0.12, 1.2,0, 1.5,0.12, 1.62,0.5, 1.62,1.5, 1.52,1.75, 1.62,2.0, 1.62,2.6, 1.52,2.85, 1.62,3.1, 1.63,3.5, 1.63,6.1, 1.62,6.6, 1.52,6.85, 1.62,7.1, 1.6,7.6, 1.4,8.3, 1.05,8.95, 0.74,9.4, 0.64,9.7, 0.64,9.9, 0.78,9.95, 0.78,10.05, 0.64,10.1, 0.64,10.7, 0.56,10.7),26,0,2,0,2,50); $SHP.water+=$m }
$m=New-M; $m.Lathe('food_cap',(D 0.72,10.1, 0.76,10.12, 0.76,10.72, 0.68,10.8),24,0,1,0,1); $m.Lathe('food_cap',(D 0.68,10.8, 0,10.82),24,0,0.1,0,0.1); $SHP.watercap=@($m)
# coffee to go
$m=New-M; $m.Lathe('food_cup',(D 0,0.15, 1.35,0.15, 1.42,0, 1.5,0, 2.05,5.6, 2.12,5.65),30,0,2,0,2); $m.Lathe('food_sleeve',(D 1.7,1.6, 2.02,4.5),30,0,1,0,1); $m.Lathe('food_lid',(D 2.2,5.5, 2.24,5.6, 2.2,5.8, 2.0,5.9, 1.95,6.35, 1.8,6.42, 1.7,6.2, 0,6.2),30,0,2,0,2); $SHP.coffee=@($m)
# tall can
$m=New-M; $m.Lathe('food_canlabel',(D 1.7,0.5, 1.7,7.1),30,0,1,0,1); $m.Lathe('food_metal',(D 0,0.35, 1.1,0.3, 1.25,0, 1.35,0.02, 1.7,0.5),30,0,2,0,1); $m.Lathe('food_metal',(D 1.7,7.1, 1.4,7.65, 1.42,7.8, 1.34,7.86, 1.26,7.7, 0,7.7),30,0,2,0,1); $m.Push(); $m.Move(0.25,0,7.76); $m.Box('food_metal',1.1,0.6,0.07,0.02,2); $m.Pop(); $SHP.can=@($m)
# spoon: the handle is held at 0, the bowl up at the top
$m=New-M; $n=15; $w=7; $P=New-Object 'System.Numerics.Vector3[,]' $n,$w; $U=New-Object 'System.Numerics.Vector2[,]' $n,$w
for($i=0;$i -lt $n;$i++){ $f=$i/($n-1); $z=-2.2+8.0*$f; $bowl=[Math]::Clamp([double](($f-0.72)/0.28),[double]0,[double]1); $hw=if($bowl -gt 0){0.12+0.62*[Math]::Sqrt([Math]::Max([double]0,1-[Math]::Pow(($bowl-0.52)/0.52,2)))}else{0.24-0.12*$f/0.72}; $x=0.25*[Math]::Sin($f*3)-0.12*$f
  for($j=0;$j -lt $w;$j++){ $o=($j/($w-1)-0.5)*2; $dip=if($bowl -gt 0){-0.3*[Math]::Sin([Math]::PI*[Math]::Min($bowl*1.05,1))*(1-$o*$o)}else{0}; $P[$i,$j]=New-Object System.Numerics.Vector3 ([float]($x+$dip)),([float]($o*$hw)),([float]$z); $U[$i,$j]=New-Object System.Numerics.Vector2 ([float]($j/6)),([float]($f*3)) } }
$m.Sheet('food_metal',$P,$U,$false,$false,$true); $SHP.spoon=@($m)
$m=New-M; [Food]::Solid($m,'food_beans','food_beans',([Food]::Super(0.75,0.5,2)),(D 0,-0.2, 0.8,-0.15, 1,0, 0.75,0.22, 0,0.36),12,8,(D @()),(D 0,0,0),0.12,2.5); $SHP.spoonful=@($m)
# ------------------------------------------------------------------ look at them
$list=@('burger',0),@('burger',1),@('burger',2),@('burger',4),@('sandwich',0),@('sandwich',1),@('sandwich',2),@('sandwich',4),@('apple',0),@('apple',1),@('apple',3),@('apple',4),@('banana',0),@('banana',2),@('banana',4),@('chocolate',0),@('chocolate',2),@('chocolate',4),@('tin',0),@('tin',3),@('water',0),@('water',3),@('coffee',0),@('can',0),@('spoon',0)
$W=250; $all=New-Object Drawing.Bitmap ($W*7),($W*4); $q=Gr $all; $i=0
foreach($e in $list){ $m=$SHP[$e[0]][$e[1]]; $cz=switch($e[0]){'tin'{2.6}'water'{5}'coffee'{3}'can'{4}'spoon'{2}default{0}}; $sz=switch($e[0]){'burger'{7}'sandwich'{8}'apple'{6}'water'{12}'tin'{9}'coffee'{8}'can'{9}'spoon'{9}default{11}}
  $s=[Food]::Shot($m,$T,$W,$(if($e[0] -eq 'spoon'){95}else{35}),24,$sz,$cz); $q.DrawImage($s,($i%7)*$W,[Math]::Floor($i/7)*$W); $q.DrawString("$($e[0]) $($e[1])  $($m.Count) tris",(New-Object Drawing.Font 'Arial',11),[Drawing.Brushes]::White,($i%7)*$W+4,[Math]::Floor($i/7)*$W+4); $i++ }
$all.Save("$sp\look.png")
if($Write){ . "$sp\write.ps1" }