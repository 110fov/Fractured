Add-Type -AssemblyName System.Drawing
$my2='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
$refs=@("System.Drawing.Common","System.Drawing.Primitives","System.Threading.Tasks.Parallel","System.Runtime.InteropServices","System.Collections","System.Runtime","System.Private.Windows.GdiPlus","System.Private.Windows.Core","System.Threading")
Add-Type -Path "$my2\PigHead.cs" -ReferencedAssemblies $refs -ErrorAction Stop
function Pig-Sheet($views,$size,$aa,$file,$cols=3){ $n=$views.Count; $rows=[Math]::Ceiling($n/$cols); $b=New-Object Drawing.Bitmap ($cols*$size),($rows*$size); $q=[Drawing.Graphics]::FromImage($b); $q.Clear([Drawing.Color]::Black); $i=0
 foreach($s in $views){ $im=(New-Object PigHead([float]$s[0])).Render($size,$aa,[float]$s[1],[float]$s[2],[float]$s[3],9000); $q.DrawImage($im,($i%$cols)*$size,[Math]::Floor($i/$cols)*$size); $im.Dispose(); $i++ }
 $q.Dispose(); $b.Save($file); $b.Dispose() }
