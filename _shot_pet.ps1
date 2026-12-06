param([string]$hwnd,[string]$out)
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WShotX {
 public struct RECT { public int Left, Top, Right, Bottom; }
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
}
"@
[WShotX]::SetProcessDPIAware() | Out-Null
$h=[IntPtr][int64]$hwnd
$r=New-Object WShotX+RECT
[WShotX]::GetWindowRect($h,[ref]$r) | Out-Null
$w=$r.Right-$r.Left; $hh=$r.Bottom-$r.Top
$bmp=New-Object System.Drawing.Bitmap($w,$hh)
$g=[System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($r.Left,$r.Top,0,0,$bmp.Size)
$bmp.Save($out,[System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
"rect: ${w}x${hh} at $($r.Left),$($r.Top)"
