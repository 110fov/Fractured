$my2='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'; $sp='C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad'
$refs='System.Drawing.Common','System.Drawing.Primitives','System.Collections','System.Runtime','System.Numerics.Vectors','System.Runtime.InteropServices','System.Linq','System.Private.Windows.Core','System.Private.Windows.GdiPlus'
Add-Type -Path "$sp\Mdl.cs","$my2\Drop.cs" -ReferencedAssemblies $refs -ErrorAction Stop
. "$sp\mk.ps1"