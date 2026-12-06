Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class WFindX {
 public delegate bool EnumProc(IntPtr h, IntPtr l);
 [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc cb, IntPtr lp);
 [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int max);
 [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr h, out int p);
 public static string Find(){ var s=new StringBuilder(); EnumWindows((h,l)=>{var t=new StringBuilder(128);GetWindowText(h,t,128); if(t.ToString().Contains("\u770b\u5c71")){int p;GetWindowThreadProcessId(h,out p); s.AppendLine(h+" pid="+p+" "+t);} return true;},IntPtr.Zero); return s.ToString(); }
}
"@
[WFindX]::Find()
