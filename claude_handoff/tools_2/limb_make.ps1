$here='C:\Users\Dante\AppData\Local\Temp\claude\s\635335860616\scratchpad'
Add-Type -Path "$here\MdlLimb.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
$PH="`t`"`$phong`" `"1`"`n`t`"`$phongexponent`" `"{0}`"`n`t`"`$phongboost`" `"{1}`"`n`t`"`$phongfresnelranges`" `"[0.35 0.7 1]`"`n`t`"`$phongtint`" `"[1 .75 .72]`"`n"
$pics=@{ limb_cut1=[Limb]::Cut(512,1,5); limb_cut2=[Limb]::Cut(512,2,9); limb_soak=[Limb]::Soak(256,256,3); limb_skin=[Limb]::Skin(256,512,4); limb_shoe=[Limb]::Shoe(256,256,6); limb_sock=[Limb]::Sock(256,256,7) }
$so=New-Pic 128 128 58 52 46; [Mdl]::Grunge($so,0.4,14,3); $pics['limb_sole']=$so
foreach($k in $pics.Keys){ $pics[$k].Save("$here\pic_$k.png") }
Save-Mat $pics.limb_cut1 'limb_cut1' ($PH -f 26,1.7) $false 2.2
Save-Mat $pics.limb_cut2 'limb_cut2' ($PH -f 26,1.7) $false 2.2
Save-Mat $pics.limb_skin 'limb_skin' ($PH -f 14,0.5) $false 1.2
Save-Mat $pics.limb_shoe 'limb_shoe' ($PH -f 20,0.6) $false 1.4
Save-Mat $pics.limb_sock 'limb_sock' '' $false 1.5
Save-Mat $pics.limb_sole 'limb_sole' '' $false 1
Save-Mat $pics.limb_soak 'limb_soak' ("`t`"`$translucent`" `"1`"`n"+($PH -f 20,0.8)) $true 0
$v="$content\materials\models\fractured\limb_soak.vmt"; [IO.File]::WriteAllText($v,([IO.File]::ReadAllText($v) -replace '\t"\$alphatest" "1"\r?\n',''))
foreach($n in 1,2){ foreach($k in 1..3){ $x=New-Object Mdl; $l=New-Object Limb $x; $l.Stump($n,$k,2.0,(40+$n*10+$k),$true); "stump $n $k tris $($x.Count)"; Save-Mdl $x "limb_stump_$($n)_$k" 1 'flesh' "`$mostlyopaque`n" | sls 'rror|\.mdl' } }
foreach($s in 1,-1){ $side=if($s -eq 1){'l'}else{'r'}; foreach($k in 1,2){
  $x=New-Object Mdl; $l=New-Object Limb $x; $l.Hand($s,$k,(70+$k)); "hand $side$k tris $($x.Count)"; $b=New-Object Mdl; $b.Push(); $b.Move(0,-2.2,-0.4); $b.Box('stump_meat',3.4,6.2,1.7); $b.Pop(); $b.Smd("$work\gibhand_phys.smd"); Save-Mdl $x "gib_hand_$side$k" 1 'flesh' '' 'gibhand_phys.smd' | sls 'rror|\.mdl'
  $x=New-Object Mdl; $l=New-Object Limb $x; $l.Foot($s,$k,(90+$k)); "foot $side$k tris $($x.Count)"; $b=New-Object Mdl; $len=if($k -eq 1){10.6}else{8.4}; $b.Push(); $b.Move(0,(3-$len/2),-1.9); $b.Box('stump_meat',3.8,$len,3.9); $b.Pop(); $b.Smd("$work\gibfoot_phys.smd"); Save-Mdl $x "gib_foot_$side$k" 2 'flesh' '' 'gibfoot_phys.smd' | sls 'rror|\.mdl' } }
