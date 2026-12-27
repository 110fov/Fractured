# builds the voice module: Build-Voice win64|win32|linux64|linux [-Test]
$v='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad\vm'; $zig="$v\zig\zig-x86_64-windows-0.14.1\zig.exe"
$tg=@{ win64='x86_64-windows-gnu'; win32='x86-windows-gnu'; linux64='x86_64-linux-gnu.2.17'; linux='x86-linux-gnu.2.17' }
function MkList($file,$name){ $t=(gc "$v\opus\$file" -Raw) -replace '\\\r?\n',' '; $m=[regex]::Match($t,"(?m)^$name\s*=\s*(.*)$"); @($m.Groups[1].Value -split '\s+' | ?{ $_ -match '\.c$' }) }
function Build-Opus($t){ $o="$v\out\$t"; New-Item -ItemType Directory -Force $o | Out-Null
 $src=(MkList 'celt_sources.mk' 'CELT_SOURCES')+(MkList 'silk_sources.mk' 'SILK_SOURCES')+(MkList 'silk_sources.mk' 'SILK_SOURCES_FLOAT')+(MkList 'opus_sources.mk' 'OPUS_SOURCES')+(MkList 'opus_sources.mk' 'OPUS_SOURCES_FLOAT')
 $all="$o\opus_all"; New-Item -ItemType Directory -Force $all | Out-Null
 $x=@('cc','-target',$tg[$t],'-O2','-fvisibility=hidden','-DOPUS_BUILD','-DUSE_ALLOCA','-DHAVE_LRINT','-DHAVE_LRINTF','-DPACKAGE_VERSION="1.3.1"','-w','-fno-sanitize=all','-c'); if($t -ne 'win64' -and $t -ne 'win32'){ $x+='-fPIC' }; if($t -in 'win32','linux'){ $x+='-mstackrealign' }
 $x+=@("-I$v\opus\include","-I$v\opus\celt","-I$v\opus\silk","-I$v\opus\silk\float","-I$v\opus")
 $jobs=$src | ForEach-Object -ThrottleLimit 6 -Parallel { $z=$using:zig; $a=$using:x; $n=($_ -replace '[\\/]','_') -replace '\.c$','.o'; $r=& $z @a "$using:v\opus\$_" -o "$using:all\$n" 2>&1; if($LASTEXITCODE){ "FAIL $_ $r" } }
 $jobs | select -First 5; "$t opus objects: $((gci $all -Filter *.o).Count) of $($src.Count)" }

$K="$v\kit"
function Build-Module($t,[switch]$Test){
 $o="$v\out\$t"; $win=$t -in 'win64','win32'; $lib="$o\libopus.a"; if(-not (Test-Path $lib)){ $ob=(gci "$o\opus_all" -Filter *.o).FullName; & $zig ar rcs $lib @ob }
 $inc=@("-I$K\garrysmod_common\include","-I$K\garrysmod_common\helpers\include","-I$K\garrysmod_common\helpers_extended\include","-I$K\scanning\include","-I$K\scanning\include\scanning","-I$K\detouring\include","-I$K\detouring\include\detouring","-I$K\detouring\hde\include","-I$K\detouring\minhook\include","-I$v\opus\include")
 $base=@('-target',$tg[$t],'-O2','-fvisibility=hidden','-fno-sanitize=all','-w'); if(-not $win){ $base+='-fPIC' } ; if($t -in 'win32','linux'){ $base+='-mstackrealign' }
 $objs=@(); $err=@(); $d="$o\obj$(if($Test){'_test'})"; New-Item -ItemType Directory -Force $d | Out-Null
 $cpp=@("$v\mod\source\main.cpp","$v\mod\source\net.cpp","$K\garrysmod_common\helpers\source\ModuleLoader.cpp","$K\detouring\source\hook.cpp","$K\detouring\source\helpers.cpp","$K\scanning\source\$(if($win){'windows'}else{'linux'})\symbolfinder.cpp")
 $c=@("$K\detouring\hde\src\hde.c","$K\detouring\minhook\src\buffer.c","$K\detouring\minhook\src\hook.c","$K\detouring\minhook\src\trampoline.c")
 $list=@(); foreach($f in $cpp){ $list+=,@($f,'c++') }; foreach($f in $c){ $list+=,@($f,'cc') }
 $res=$list | ForEach-Object -ThrottleLimit 5 -Parallel { $f=$_[0]; $m=$_[1]; $n="$using:d\$([IO.Path]::GetFileName($f)).o"; $a=@($using:base)+@($using:inc); if($m -eq 'c++'){ $a+='-std=c++17' } else { $a+='-std=gnu11' }; if($using:Test){ $a+='-DEIGHTBIT_TEST' }; if($f -match 'hde\.c$'){ $a+="-I$using:K\detouring\hde\src" }
   $r=& $using:zig $m @a -c $f -o $n 2>&1; if($LASTEXITCODE){ "FAIL $f"; $r | sls 'error|note:' | select -First 12 | %{ "   $_" } } }
 $res; if($res){ return }
 $objs=(gci $d -Filter *.o).FullName; $name="gmsv_eightbit_$t.dll"; $out="$o\$(if($Test){'test_'})$name"
 $l=@('c++','-target',$tg[$t],'-shared','-O2','-s','-fno-sanitize=all'); if(-not $win){ $l+=@('-fPIC','-Wl,-Bsymbolic',"-Wl,--version-script=$v\mod\exports.map") }
 $r=& $zig @l @objs $lib $(if($win){'-lws2_32';'-lpsapi'}else{'-ldl';'-lpthread'}) -o $out 2>&1; $r | sls 'error|undefined' | select -First 12 | %{ "$_" }
 if(Test-Path $out){ "$out $((gi $out).Length) bytes" } }
