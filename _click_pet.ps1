param([string]$hwnd,[int]$dx,[int]$dy)
Add-Type @"
using System;
using System.Runtime.InteropServices;
public class WClickX {
 public struct RECT { public int Left, Top, Right, Bottom; }
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
}
"@
[WClickX]::SetProcessDPIAware() | Out-Null
$h=[IntPtr][int64]$hwnd
$r=New-Object WClickX+RECT
[WClickX]::GetWindowRect($h,[ref]$r) | Out-Null
$scale=($r.Right-$r.Left)/260.0
$x=$r.Left+[int]($dx*$scale); $y=$r.Top+[int]($dy*$scale)
[WClickX]::SetCursorPos($x,$y) | Out-Null
Start-Sleep -Milliseconds 140
[WClickX]::mouse_event(0x0002,0,0,0,[UIntPtr]::Zero)
[WClickX]::mouse_event(0x0004,0,0,0,[UIntPtr]::Zero)
"click $dx,$dy -> $x,$y"
