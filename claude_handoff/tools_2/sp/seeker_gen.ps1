# builds manhunt_kills_data2.lua from the analysis, the pack's contact list and the grip alignment
param([string]$an="$sp\seeker_an_ok.txt")
$me='seeker'; . "C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\swarm.ps1"
. "$sp\seeker_keep.ps1"   # $keep = ordered name -> @{t=title; [skip hits]}, $map = fam -> classes
$bones='Head1','Neck1','Spine4','Spine2','Spine1','Spine','Spine','R_Clavicle','L_Clavicle','R_UpperArm','L_UpperArm','R_Forearm','L_Forearm','R_Hand','L_Hand','R_Thigh','L_Thigh','R_Calf','L_Calf'
$inv=[Globalization.CultureInfo]::InvariantCulture; function N($x,$d=1){ [math]::Round([double]$x,$d).ToString($inv) }
$pack=@{}; foreach($l in gc "C:\Users\Dante\Downloads\bsmod_manhunt_2_executions_3845442251\lua\autorun\miaushow_mh2_killmoves.lua" -TotalCount 200){ if($l -match 'seq = "(mh_\w+)"'){ $pack[$matches[1]]=$l } }
$ana=@{}; foreach($l in gc $an){ $p=$l -split ' # '; $ana[$p[0]]=$p }
$snd=@{'1'='4';'2'='1';'3'='2';'4'='3'}
$o=[Text.StringBuilder]::new(); $new=@{}
foreach($n in $keep.Keys){ $k=$keep[$n]; $line=$pack[$n]; $a=$ana[$n]; if(!$line -or !$a){ "missing $n"; continue }
 $fam=$n -replace '^mh_|\d$',''; $st=$n[-1].ToString()
 $plen=[double]::Parse([regex]::Match($line,'plen = ([\d.]+)').Groups[1].Value,$inv); $gib=[regex]::Match($line,'gib = ([\d.]+)').Groups[1].Value
 $hits=@(); foreach($m in [regex]::Matches($line,'\{ t = ([\d.]+), b = (\d+),.*?s = ([\d.]+), k = (\d)')){ if($m.Groups[4].Value -ne '1'){continue}; $t=[double]::Parse($m.Groups[1].Value,$inv); $s=[double]::Parse($m.Groups[3].Value,$inv); $b=[int]$m.Groups[2].Value
   if($hits.Count -and $t-$hits[-1].t -lt 0.25){ if($b -le 2 -and $hits[-1].b -gt 2){$hits[-1].b=$b}; $hits[-1].s=[math]::Max($hits[-1].s,$s) } else { $hits+=@{t=$t;b=$b;s=$s} } }
 if($k.hits){ $hits=$k.hits }
 if($k.gib){ $gib=$k.gib }
 $pts=@(); foreach($m in [regex]::Matches($a[3],'([\d.]+)\[(-?\d+),(-?\d+),(-?\d+);(-?\d+),(-?\d+),(-?\d+);(-?\d+),(-?\d+);')){ $pts+=,@(1..9|%{[double]::Parse($m.Groups[$_].Value,$inv)}) }
 $f=$pts[0]; $yaw=90; $e1=$pts[-1]; $turn=[math]::Atan2($e1[5]-$e1[2],$e1[4]-$e1[1])*180/[math]::PI-90; while($turn -gt 180){$turn-=360}; while($turn -lt -180){$turn+=360}
 $r=-$yaw*[math]::PI/180; $cs=[math]::Cos($r);$sn=[math]::Sin($r); $path=@()
 foreach($p in $pts){ foreach($q in @(@($p[1],$p[2]),@($p[4],$p[5]))){ $dx=$q[0]-$f[1];$dy=$q[1]-$f[2]; $x=$dx*$cs-$dy*$sn;$y=$dx*$sn+$dy*$cs; if([math]::Abs($x)+[math]::Abs($y) -gt 10 -and !($path|?{[math]::Abs($_[0]-$x)+[math]::Abs($_[1]-$y) -lt 18})){ $path+=,@($x,$y) } } }
 [void]$o.AppendLine("MH.Kills[""$n""] = {`n`tm2 = true, fam = ""$fam"", title = ""$($k.t)"", snd = ""mh_$fam$($snd[$st])"", len = $(N $plen 2),")
 [void]$o.AppendLine("`tat = { $(N $f[1] 0), $(N $f[2] 0) }, vat = { $(N $f[4] 0), $(N $f[5] 0) }, yaw = $(N $yaw 0), turn = $(N $turn 0),$(if($gib){" gib = $gib,"})")
 $hs=($hits|%{ '{ '+(N $_.t 2)+', "'+$bones[$_.b-1]+'", '+(N $_.s 1)+' }' }) -join ', '; [void]$o.AppendLine("`thits = { $hs },")
 $ps=($path|%{ '{ '+(N $_[0] 0)+', '+(N $_[1] 0)+' }' }) -join ', '; [void]$o.AppendLine("`tpath = { $ps },`n}")
 $g=[regex]::Matches(($a -match '^GRIP')[0],'([\d.]+)\|([-\d.]+),([-\d.]+),([-\d.]+)\|([-\d.]+),([-\d.]+),([-\d.]+)')
 [void]$o.AppendLine("MH.Grips[""$n""] = {"); $cnt=0; foreach($m in $g){ if($cnt++ -ge 24){break}; $v=1..7|%{$m.Groups[$_].Value}; [void]$o.AppendLine("`t{ $($v[0]), Vector($($v[1]), $($v[2]), $($v[3])), Angle($($v[4]), $($v[5]), $($v[6])) },") }; [void]$o.AppendLine('}')
 if(!$new[$fam]){$new[$fam]=@()}; $new[$fam]+=$n }
$h=@"
-- Manhunt 2 executions: two new bodies (models/miaushow/manhunt), one sequence
-- for each of them. Data for homigrad's execution system (manhunt_kills.lua).
--   at, vat  where the killer and the victim stand when it starts, yaw = the way
--            the killer faces; turn = how far round the killer has come at the end
--   hits     { time, bone, how hard }, taken from the contacts of the animation
--   gib      when the head comes off
--   path     where the two of them go, seen from the killer: has to be free
MH = MH or {}
MH.Kills = MH.Kills or {}
MH.MODEL_K = "models/miaushow/manhunt/mh_bsmod_killer.mdl"
MH.MODEL_V = "models/miaushow/manhunt/mh_bsmod_victim.mdl"
MH.NewFor, MH.Grips, MH.Align = {}, {}, {}


"@.Replace("`r","")
$t=[Text.StringBuilder]::new(); [void]$t.AppendLine("`n-- how the weapon of that execution lies in the hand, by time`n-- which of our weapons can do which"); 
foreach($fam in $map.Keys){ if(!$new[$fam]){continue}; $l=($new[$fam]|%{"""$_"""}) -join ', '; foreach($c in $map[$fam]){ [void]$t.AppendLine("MH.NewFor[""$c""] = { $l }") } }
[void]$t.AppendLine("`n-- our weapons' models laid over the ones the animations were made with")
$al=gc "$sp\seeker_al.txt"; foreach($fam in $map.Keys){ if(!$new[$fam]){continue}; foreach($c in $map[$fam]){ $m=$al|?{ $_ -like "$fam|$c|*" }|select -First 1; if(!$m){"no align $fam $c";continue}; $q=$m -split '\|'; [void]$t.AppendLine("MH.Align[""$c""] = { ""$($q[2])"", Vector($($q[3].Replace(',',', '))), Angle($($q[4].Replace(',',', '))) }") } }
$body=$h+"-- the grips: { time, where in the right hand, which way round }`n"+$o.ToString().Replace("`r","")+$t.ToString().Replace("`r","").Replace("-- how the weapon of that execution lies in the hand, by time`n","")
$e=[LJ]::Load($body,'data2'); if($e){"COMPILE $e"}else{ [IO.File]::WriteAllText("C:\Users\Dante\OneDrive\Documents\GitHub\lua\autorun\manhunt_kills_data2.lua",$body); "wrote $($body.Length) chars, $($new.Values|%{$_}|measure|% Count) kills" }
