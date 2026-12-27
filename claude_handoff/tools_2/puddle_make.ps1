$here='C:\Users\Dante\AppData\Local\Temp\claude\s\770668028330\scratchpad'
Add-Type -Path "$here\MdlTank.cs" -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime,System.Numerics.Vectors,System.Runtime.InteropServices,System.Linq,System.Private.Windows.Core,System.Private.Windows.GdiPlus
. 'C:\Users\Dante\AppData\Local\Temp\claude\s\512067049400\scratchpad\mk.ps1'
New-Item -ItemType Directory -Force "$content\materials\fractured\oil" | out-null
1..3 | %{ $b=[Tank]::Puddle(256,(10+$_*7)); $b.Save("$content\materials\fractured\oil\puddle$_.png",[Drawing.Imaging.ImageFormat]::Png) }
