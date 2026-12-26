# ui.ps1 <scene.lua name> : renders each SHOT to ui_<name>.png
param($s)
. "$PSScriptRoot\lj.ps1" | Out-Null
$G='C:\Users\Dante\OneDrive\Documents\GitHub'; $van='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\lua'; $ad='D:\SteamLibrary\steamapps\common\GarrysMod\garrysmod\addons'
function IL($t,$n='r'){ [LJ]::Run($t,$n) }
$src=[IO.File]::ReadAllText("$PSScriptRoot\uir.cs"); $dll="$env:TEMP\claude_uir_$((Get-FileHash "$PSScriptRoot\uir.cs").Hash.Substring(0,10)).dll"
if(-not (Test-Path $dll)){ Add-Type -TypeDefinition $src -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Console,System.Private.Windows.GdiPlus,System.Private.Windows.Core -CompilerOptions '/unsafe' -OutputAssembly $dll -OutputType Library -IgnoreWarnings -WarningAction SilentlyContinue }
Add-Type -Path $dll
[UIR]::Roots=@("$ad\fractured content","$ad\fractured content 2","$ad\Fractured-main",$G,"$PSScriptRoot\vgame")
IL ([IO.File]::ReadAllText("$PSScriptRoot\gmock1.lua")) 'gmock1'; IL ([IO.File]::ReadAllText("$PSScriptRoot\gmock2.lua")) 'gmock2'
foreach($e in 'math','table','string','angle','vector'){ $p="$van\includes\extensions\$e.lua"; if(Test-Path $p){ $r=IL ([IO.File]::ReadAllText($p)) $e; if($r){"ext $e : $r"} } }
$r=IL ([IO.File]::ReadAllText("$van\includes\extensions\math\ease.lua")) 'ease'
gci "$ad\fractured content\resource\fonts" -Filter *.ttf | ?{ $_.Name -match '^(capture it|BREAK IT|cityburn|bahnschrift|bender|ibmplex|handwriting)' } | %{ [UIR]::AddFont($_.FullName) }
$w=''; foreach($f in 'Capture it','BREAK IT','cityburn','Handwriting','Georgia','Tahoma','Roboto Condensed','Arial','Impact','Bahnschrift','Courier New','Times New Roman','Palatino Linotype','Constantia','Segoe UI'){ try{ $w+="['$($f.ToLower())']={"+[UIR]::Widths($f)+"}," }catch{} }
$r=IL ([IO.File]::ReadAllText("$van\includes\modules\utf8.lua").Replace('module( "utf8" )','utf8={} setmetatable(utf8,{__index=_G}) setfenv(1,utf8)')) 'utf8'; if($r){"utf8 $r"}
IL "WIDTHS={$w}"
$r=IL ([IO.File]::ReadAllText("$PSScriptRoot\uimock.lua")) 'uimock'; if($r){"uimock: $r"}
foreach($m in [regex]::Matches([IO.File]::ReadAllText("$PSScriptRoot\u_$s.lua"),"--@ (\S+)")){ $k=$m.Groups[1].Value; $e=[LJ]::LoadG([IO.File]::ReadAllText("$G\$($k.Replace('/','\'))"),$k,'F_'); if($e){"COMPILE $e"}else{ [void](IL "FN['$k']=F_ return ''") } }
$r=IL ([IO.File]::ReadAllText("$PSScriptRoot\u_$s.lua")) "u_$s"; if($r){"scene: $r"}
$n=[int](IL 'return tostring(#(SHOTS or {}))')
for($i=1;$i -le $n;$i++){ $c=IL "return SHOTS[$i]"; $nm=($c -split "`n",2)[0].Split("`t")[1]; [UIR]::Draw($c,"$PSScriptRoot\ui_$nm.png","$PSScriptRoot\bg.png",1600,900); "drew ui_$nm.png ($(($c -split "`n").Count) commands)" }
IL 'local s="" if CCW then s=s.."\nCCW polys: "..CCW.." "..tostring(CCWT) end for f in pairs(NOFONT or {}) do s=s.."\nno font "..f end return "errors:"..SHOWERR(12)..s'



