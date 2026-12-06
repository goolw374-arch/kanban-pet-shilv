param([switch]$SelfTest, [switch]$RigDebug, [switch]$UiTest, [switch]$NoBridge)







$ErrorActionPreference = "Stop"







Add-Type -AssemblyName PresentationFramework



Add-Type -AssemblyName PresentationCore



Add-Type -AssemblyName WindowsBase







Add-Type @"



using System.Runtime.InteropServices;



public class KanbanDpi {



  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();



}



"@



[KanbanDpi]::SetProcessDPIAware() | Out-Null







$created = $false



$mutex = New-Object System.Threading.Mutex($true, "Local\ShilvKanbanPet", [ref]$created)



if (-not $created) { exit }







$root = Split-Path -Parent $MyInvocation.MyCommand.Path



. "$root\lib\state.ps1"



$png = Join-Path $root "kanban.png"



$html = Join-Path $root "拾律-v7.6-桌面花灯演示.html"



if (-not (Test-Path -LiteralPath $html)) { $html = Join-Path $root "..\拾律-v7.6-桌面花灯演示.html" }



if ($env:SHILV_HTML -and (Test-Path -LiteralPath $env:SHILV_HTML)) { $html = $env:SHILV_HTML }







$stateDir = Join-Path $env:APPDATA "ShilvKanban"



if (-not (Test-Path -LiteralPath $stateDir)) { New-Item -ItemType Directory -Path $stateDir | Out-Null }



$posFile = Join-Path $stateDir "position.txt"







[xml]$xaml = @"



<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"



        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"



        x:Name="PetWindow" Title="看山 · 拾律看板娘"



        Width="160" Height="170"



        WindowStyle="None" AllowsTransparency="True" Background="#01000000"



        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"



        ShowActivated="False" WindowStartupLocation="Manual"



        SnapsToDevicePixels="True" UseLayoutRounding="True">



  <Window.Resources>



    <Style x:Key="ToolBtn" TargetType="Button">



      <Setter Property="Width" Value="28"/>



      <Setter Property="Height" Value="28"/>



      <Setter Property="Margin" Value="0,0,0,2"/>



      <Setter Property="FontSize" Value="15"/>



      <Setter Property="Foreground" Value="#26352E"/>



      <Setter Property="Cursor" Value="Hand"/>



      <Setter Property="Focusable" Value="False"/>



      <Setter Property="Template">



        <Setter.Value>



          <ControlTemplate TargetType="Button">



            <Border x:Name="Bd" CornerRadius="15" Background="#FFFDF7" BorderBrush="#D9D2C4" BorderThickness="1">



              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>



            </Border>



            <ControlTemplate.Triggers>



              <Trigger Property="IsMouseOver" Value="True">



                <Setter TargetName="Bd" Property="Background" Value="#F7F2FC"/>



              </Trigger>



              <Trigger Property="IsPressed" Value="True">



                <Setter TargetName="Bd" Property="Opacity" Value="0.82"/>



              </Trigger>



            </ControlTemplate.Triggers>



          </ControlTemplate>



        </Setter.Value>



      </Setter>



    </Style>



    <Style x:Key="QuitBtn" TargetType="Button" BasedOn="{StaticResource ToolBtn}">



      <Setter Property="Foreground" Value="#A24A4A"/>



      <Setter Property="FontSize" Value="16"/>



    </Style>



  </Window.Resources>







  <Viewbox Stretch="Uniform" StretchDirection="Both">



    <Grid x:Name="Root" Width="320" Height="340" Background="#01000000">



    <Grid x:Name="BubbleHost" MaxWidth="214" MinWidth="126" HorizontalAlignment="Right" VerticalAlignment="Top"
          Margin="0,8,28,0" Panel.ZIndex="80" Visibility="Collapsed">
      <StackPanel>
        <Border Background="#FFFDF7" BorderBrush="#D9D2C4" BorderThickness="1" CornerRadius="16" Padding="12,8">
          <Border.Effect>
            <DropShadowEffect BlurRadius="12" ShadowDepth="3" Opacity="0.14" Color="#281E14"/>
          </Border.Effect>
          <TextBlock x:Name="BubbleText" TextWrapping="Wrap" FontSize="19" LineHeight="25"
                     LineStackingStrategy="BlockLineHeight" Foreground="#2E2A24"/>
        </Border>
        <Canvas Width="40" Height="18" HorizontalAlignment="Left" Margin="18,-1,0,0" IsHitTestVisible="False">
          <Ellipse Width="9" Height="9" Fill="#FFFDF7" Stroke="#D9D2C4" StrokeThickness="1" Canvas.Left="10" Canvas.Top="1"/>
          <Ellipse Width="6" Height="6" Fill="#FFFDF7" Stroke="#D9D2C4" StrokeThickness="1" Canvas.Left="2" Canvas.Top="10"/>
        </Canvas>
      </StackPanel>
    </Grid>







    <Border x:Name="LevelPill" Width="112" Height="22" HorizontalAlignment="Center" VerticalAlignment="Top"



            Margin="0,4,0,0" Background="#FFFDF7" BorderBrush="#D9D2C4" BorderThickness="1"



            CornerRadius="11" Cursor="Hand" Visibility="Collapsed">



      <TextBlock x:Name="LevelText" Text="Lv.1 · 种子" FontSize="12" FontWeight="SemiBold"



                 Foreground="#5C4586" HorizontalAlignment="Center" VerticalAlignment="Center"/>



    </Border>







    <Canvas x:Name="PotHost" Width="48" Height="44" HorizontalAlignment="Left" VerticalAlignment="Bottom"



            Margin="76,0,0,0" Panel.ZIndex="30" IsHitTestVisible="False"/>







    <Grid x:Name="CharacterHost" Width="240" Height="240"



          HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,2"



          RenderTransformOrigin="0.5,1">



      <Image x:Name="Kanban" Stretch="Uniform" RenderOptions.BitmapScalingMode="HighQuality"/>



      <Canvas x:Name="RigHost" Width="300" Height="300" Visibility="Collapsed" IsHitTestVisible="False"



              RenderTransformOrigin="0,0">



        <Canvas.RenderTransform>



          <ScaleTransform ScaleX="0.8" ScaleY="0.8"/>



        </Canvas.RenderTransform>



        <Image x:Name="RigBody" Width="300" Height="300" Panel.ZIndex="0" Source="$PSScriptRoot\route2\layers\body.png"/>



        <Image x:Name="RigUpper" Width="300" Height="300" Panel.ZIndex="20" Source="$PSScriptRoot\route2\layers\upperarm.png"



               RenderTransformOrigin="0.3267,0.5167">



          <Image.RenderTransform><RotateTransform x:Name="RigUpperRot" Angle="0"/></Image.RenderTransform>



        </Image>



        <Image x:Name="RigFore" Width="300" Height="300" Panel.ZIndex="55" Source="$PSScriptRoot\route2\layers\forearm_hand.png"



               RenderTransformOrigin="0.32,0.6317">



          <Image.RenderTransform>



            <TransformGroup>



              <RotateTransform x:Name="RigForeRot" Angle="0"/>



              <TranslateTransform x:Name="RigForeTrans" X="0" Y="0"/>



            </TransformGroup>



          </Image.RenderTransform>



        </Image>



        <Image x:Name="RigCan" Width="300" Height="300" Panel.ZIndex="50" Source="$PSScriptRoot\route2\layers\can.png"



               RenderTransformOrigin="0.3167,0.68">



          <Image.RenderTransform>



            <TransformGroup>



              <RotateTransform x:Name="RigCanRot" Angle="0"/>



              <TranslateTransform x:Name="RigCanTrans" X="0" Y="0"/>



            </TransformGroup>



          </Image.RenderTransform>



        </Image>



        <Path x:Name="RigStream" Panel.ZIndex="30" Stroke="#7FC9F0" StrokeThickness="3" Opacity="0"



              StrokeStartLineCap="Round" StrokeEndLineCap="Round" IsHitTestVisible="False"/>



        <Canvas x:Name="RigSplash" Panel.ZIndex="40" Width="300" Height="300" IsHitTestVisible="False"/>



      </Canvas>



      <Canvas x:Name="EyeLayer" Width="240" Height="240" IsHitTestVisible="False" Visibility="Collapsed">


        <Ellipse x:Name="EyeSclera" Width="18" Height="16" Canvas.Left="108.5" Canvas.Top="48.2">
          <Ellipse.Fill>
            <RadialGradientBrush GradientOrigin="0.40,0.32" Center="0.45,0.38" RadiusX="0.62" RadiusY="0.62">
              <GradientStop Color="#F4F7FA" Offset="0.0"/>
              <GradientStop Color="#DBE1E8" Offset="0.55"/>
              <GradientStop Color="#C6CFD9" Offset="1.0"/>
            </RadialGradientBrush>
          </Ellipse.Fill>
          <Ellipse.Effect>
            <DropShadowEffect BlurRadius="2.0" ShadowDepth="0.7" Direction="270" Opacity="0.24" Color="#2A2723"/>
          </Ellipse.Effect>
        </Ellipse>


        <Canvas x:Name="EyePupilGroup" Width="18" Height="16" Canvas.Left="108.5" Canvas.Top="48.2">


          <Canvas.RenderTransform>


            <TranslateTransform x:Name="EyePupilTrans" X="0" Y="0"/>


          </Canvas.RenderTransform>


          <Ellipse x:Name="EyePupil" Width="11" Height="11" Canvas.Left="4.9" Canvas.Top="3.4">
            <Ellipse.Fill>
              <RadialGradientBrush GradientOrigin="0.62,0.30" Center="0.60,0.35" RadiusX="0.55" RadiusY="0.55">
                <GradientStop Color="#33312D" Offset="0.0"/>
                <GradientStop Color="#1B1A18" Offset="1.0"/>
              </RadialGradientBrush>
            </Ellipse.Fill>
          </Ellipse>


          <Ellipse Width="3" Height="3" Fill="#FFFFFF" Canvas.Left="6.4" Canvas.Top="4.9"/>


          <Ellipse Width="1.2" Height="1.2" Fill="#FFFFFF" Opacity="0.55" Canvas.Left="9.2" Canvas.Top="8.4"/>


        </Canvas>


      </Canvas>
      <Rectangle x:Name="HatDrag" Width="158" Height="80" HorizontalAlignment="Center"



                 VerticalAlignment="Top" Margin="0,2,0,0" Fill="Transparent" Cursor="Hand"/>



    </Grid>







    <Canvas x:Name="BlinkLayer" Width="260" Height="340" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="-10,0,0,0" IsHitTestVisible="False">



      <Canvas x:Name="Blink" Width="260" Height="340" Opacity="0">



        <Ellipse Width="18" Height="16" Fill="#F4F0E5" Canvas.Left="114.7" Canvas.Top="142.4"/>



        <Path Stroke="#2B2A27" StrokeThickness="1.4" StrokeStartLineCap="Round" StrokeEndLineCap="Round"



              Data="M 115,148 Q 124,155 133,148"/>



      </Canvas>



    </Canvas>







    <Border x:Name="ComposeCard" Width="250" Height="96" HorizontalAlignment="Center" VerticalAlignment="Top"
            Margin="0,4,0,0" Background="#FFFDF7" BorderBrush="#D9D2C4" BorderThickness="1" CornerRadius="11"
            Panel.ZIndex="55" Visibility="Visible" Cursor="Hand">
      <Border.Effect>
        <DropShadowEffect BlurRadius="10" ShadowDepth="3" Opacity="0.12" Color="#281E14"/>
      </Border.Effect>
      <Grid>
        <Viewbox Stretch="Uniform" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="4,3,56,18">
          <Canvas x:Name="StaffCanvas" Width="176" Height="92" Visibility="Collapsed"/>
        </Viewbox>
        <StackPanel HorizontalAlignment="Left" VerticalAlignment="Top" Margin="10,7,56,0">
          <TextBlock x:Name="FlowerName" Text="海棠" FontSize="20" FontWeight="SemiBold" Foreground="#26352E"/>
          <TextBlock x:Name="FlowerPoem" Text="只恐夜深花睡去" FontSize="14" Foreground="#8A8378"
                     Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
          <TextBlock x:Name="FlowerWater" Text="💧 0/5 · 🌱 0/1" FontSize="14.5" Foreground="#4B6B8A"
                     Margin="0,2,0,0"/>
        </StackPanel>
        <Viewbox Stretch="Uniform" Width="48" Height="78" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,4,7,4">
          <Canvas x:Name="FlowerCanvas" Width="56" Height="92" RenderTransformOrigin="0.5,0.5"/>
        </Viewbox>
        <TextBlock x:Name="ComposeHint" Text="💧浇 · 🌱肥 · 🎵听" FontSize="12" Foreground="#8A8378"
                   HorizontalAlignment="Left" VerticalAlignment="Bottom" Margin="10,0,56,6" TextTrimming="CharacterEllipsis"/>
      </Grid>
    </Border>







    <Canvas x:Name="BirdLayer" IsHitTestVisible="False" Visibility="Collapsed">
      <Image x:Name="BirdCage" Width="52" Height="78" Canvas.Left="210" Canvas.Top="245" Stretch="Uniform">
        <Image.RenderTransform>
          <RotateTransform x:Name="BirdSwing" CenterX="26" CenterY="3" Angle="0"/>
        </Image.RenderTransform>
      </Image>
    </Canvas>

    <Canvas x:Name="FxLayer" IsHitTestVisible="False"/>



    <Canvas x:Name="HopLayer" IsHitTestVisible="False"/>







    <StackPanel x:Name="Tools" HorizontalAlignment="Right" VerticalAlignment="Top"



                Margin="0,96,0,0" Opacity="1" ToolTipService.IsEnabled="True">



      <Button x:Name="PlayBtn" Content="🎵" Style="{StaticResource ToolBtn}" ToolTip="听这朵花"/>



      <Button x:Name="WaterBtn" Content="💧" Style="{StaticResource ToolBtn}" ToolTip="浇这朵花"/>



      <Button x:Name="FertBtn" Content="🌱" Style="{StaticResource ToolBtn}" ToolTip="施肥（每日 1 次）"/>



      <Button x:Name="SwitchBtn" Content="↻" Style="{StaticResource ToolBtn}" ToolTip="换一朵"/>



      <Button x:Name="YardBtn" Content="🏡" Style="{StaticResource ToolBtn}" ToolTip="打开院子"/>




      <Button x:Name="BirdBtn" Content="🐦" Style="{StaticResource ToolBtn}" ToolTip="遛鸟（提笼遛弯）"/>



      <Button x:Name="SettingsBtn" Content="⚙" Style="{StaticResource ToolBtn}" ToolTip="设置与动作"/>



      <Button x:Name="QuitBtn" Content="×" Style="{StaticResource QuitBtn}" ToolTip="退出看山"/>



    </StackPanel>



    </Grid>



  </Viewbox>



</Window>



"@







$reader = New-Object System.Xml.XmlNodeReader $xaml



$window = [System.Windows.Markup.XamlReader]::Load($reader)







Add-Type -TypeDefinition @"



using System;



using System.Collections.Generic;



using System.Runtime.InteropServices;



using System.Text;



public class PetWindows {



  public class Info {



    public IntPtr Handle;



    public string ClassName;



    public string Title;



    public int Left, Top, Right, Bottom;



    public int Z;



  }



  private delegate bool EnumProc(IntPtr h, IntPtr l);



  [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc cb, IntPtr lp);



  [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr h);



  [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr h);



  [DllImport("user32.dll")] private static extern bool GetWindowRect(IntPtr h, out RECT r);



  [DllImport("user32.dll")] private static extern int GetWindowLong(IntPtr h, int n);



  [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr h, StringBuilder s, int n);



  [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr h, StringBuilder s, int n);



  [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(IntPtr h, int a, out int v, int sz);



  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();



  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT pt);



  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }



  public static string GetForegroundKind(IntPtr self) {



    try {



      IntPtr fg = GetForegroundWindow();



      if (fg == IntPtr.Zero || fg == self) return "self";



      var cb = new StringBuilder(128); GetClassName(fg, cb, 128);



      var tb = new StringBuilder(256); GetWindowText(fg, tb, 256);



      string s = (cb.ToString() + " " + tb.ToString()).ToLowerInvariant();



      if (s.Contains("chrome") || s.Contains("edge") || s.Contains("firefox") || s.Contains("mozilla") || s.Contains("brave") || s.Contains("browser")) return "browser";



      if (s.Contains("code") || s.Contains("studio") || s.Contains("cursor") || s.Contains("notepad") || s.Contains("terminal") || s.Contains("powershell") || s.Contains("idea") || s.Contains("pycharm")) return "editor";



    } catch { }



    return "other";



  }



  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }



  public static Info[] Get(IntPtr self) {



    var list = new List<Info>();



    int z = 0;



    EnumWindows((h, l) => {



      z++;



      if (h == self) return true;



      if (!IsWindowVisible(h) || IsIconic(h)) return true;



      int ex = GetWindowLong(h, -20);



      if ((ex & 0x80) != 0) return true;



      var cb = new StringBuilder(128);



      GetClassName(h, cb, 128);



      string c = cb.ToString();



      if (c == "Progman" || c == "WorkerW" || c == "Shell_TrayWnd" || c == "Shell_SecondaryTrayWnd" || c == "Windows.UI.Core.CoreWindow" || c == "#32768") return true;



      int cloaked = 0;



      try { DwmGetWindowAttribute(h, 14, out cloaked, 4); } catch { cloaked = 0; }



      if (cloaked != 0) return true;



      RECT r;



      if (!GetWindowRect(h, out r)) return true;



      if (r.Right - r.Left < 80 || r.Bottom - r.Top < 80) return true;



      var tb = new StringBuilder(256);



      GetWindowText(h, tb, 256);



      list.Add(new Info { Handle = h, ClassName = c, Title = tb.ToString(), Left = r.Left, Top = r.Top, Right = r.Right, Bottom = r.Bottom, Z = z });



      return true;



    }, IntPtr.Zero);



    return list.ToArray();



  }



}



"@







# ============================================================



# 局部变形：让水壶（和握壶的手）单独转，身体不跟着倾



# ------------------------------------------------------------



# 思路：kanban.png 是一整张图，水壶画在里面，没法单独转。



# 这里每帧把源像素按"绕握把旋转、权重按距离平滑衰减"重采样一遍写进 WriteableBitmap，



# 于是壶那块转 30°，手臂跟着带一点，身体/头/脚权重为 0 完全不动。



# 用纯托管数组实现（不用 unsafe），300x300 一帧约 2ms。



# ============================================================



Add-Type -TypeDefinition @"



using System;



public static class KanbanWarp {



  // 权重场：矩形（壶身）+ 线段胶囊（手臂），都带平滑衰减



  public static float[] BuildWeights(int w, int h,



      double bx0, double by0, double bx1, double by1, double bsoft,



      double ax0, double ay0, double ax1, double ay1, double ar0, double ar1) {



    float[] wt = new float[w * h];



    for (int y = 0; y < h; y++) {



      for (int x = 0; x < w; x++) {



        double px = x + 0.5, py = y + 0.5;



        double dx = Math.Max(Math.Max(bx0 - px, 0.0), px - bx1);



        double dy = Math.Max(Math.Max(by0 - py, 0.0), py - by1);



        double wBox = 1.0 - Smooth(Math.Sqrt(dx * dx + dy * dy), bsoft);



        double wArm = 1.0 - Smooth(DistSeg(px, py, ax0, ay0, ax1, ay1) - ar0, ar1 - ar0);



        wt[y * w + x] = (float)Math.Max(wBox, wArm);



      }



    }



    return wt;



  }







  static double Smooth(double d, double range) {



    if (range <= 0.0) return d <= 0.0 ? 0.0 : 1.0;



    double t = d / range;



    if (t <= 0.0) return 0.0;



    if (t >= 1.0) return 1.0;



    return t * t * (3.0 - 2.0 * t);



  }







  static double DistSeg(double px, double py, double x0, double y0, double x1, double y1) {



    double vx = x1 - x0, vy = y1 - y0;



    double wx = px - x0, wy = py - y0;



    double c1 = wx * vx + wy * vy;



    if (c1 <= 0.0) return Math.Sqrt(wx * wx + wy * wy);



    double c2 = vx * vx + vy * vy;



    if (c2 <= c1) { double ex = px - x1, ey = py - y1; return Math.Sqrt(ex * ex + ey * ey); }



    double b = c1 / c2;



    double qx = x0 + b * vx, qy = y0 + b * vy;



    double ddx = px - qx, ddy = py - qy;



    return Math.Sqrt(ddx * ddx + ddy * ddy);



  }







  // 逆映射：目标像素 q -> 源像素 s。权重在源坐标系里取，用 3 次不动点迭代收敛



  public static void Render(byte[] src, int sw, int sh, float[] wt,



                            double pvx, double pvy, double angleDeg,



                            byte[] dst, int dw, int dh) {



    double rad = angleDeg * Math.PI / 180.0;



    for (int y = 0; y < dh; y++) {



      for (int x = 0; x < dw; x++) {



        double qx = (x + 0.5) * sw / dw;



        double qy = (y + 0.5) * sh / dh;



        double sx = qx, sy = qy;



        if (angleDeg != 0.0) {



          for (int k = 0; k < 3; k++) {



            int ix = (int)sx, iy = (int)sy;



            if (ix < 0) ix = 0; else if (ix >= sw) ix = sw - 1;



            if (iy < 0) iy = 0; else if (iy >= sh) iy = sh - 1;



            double w = wt[iy * sw + ix];



            if (w <= 0.0001) { sx = qx; sy = qy; break; }



            double a = -rad * w;



            double ca = Math.Cos(a), sa = Math.Sin(a);



            double vx = qx - pvx, vy = qy - pvy;



            sx = pvx + vx * ca - vy * sa;



            sy = pvy + vx * sa + vy * ca;



          }



        }



        int o = (y * dw + x) * 4;



        double fx = sx - 0.5, fy = sy - 0.5;



        int x0 = (int)Math.Floor(fx), y0 = (int)Math.Floor(fy);



        if (x0 < 0 || y0 < 0 || x0 + 1 >= sw || y0 + 1 >= sh) {



          dst[o] = 0; dst[o + 1] = 0; dst[o + 2] = 0; dst[o + 3] = 0;



          continue;



        }



        double tx = fx - x0, ty = fy - y0;



        int i00 = (y0 * sw + x0) * 4, i10 = i00 + 4, i01 = i00 + sw * 4, i11 = i01 + 4;



        for (int c = 0; c < 4; c++) {



          double v = (src[i00 + c] * (1 - tx) + src[i10 + c] * tx) * (1 - ty)



                   + (src[i01 + c] * (1 - tx) + src[i11 + c] * tx) * ty;



          dst[o + c] = (byte)(v + 0.5);



        }



      }



    }



  }



}



"@







$kanban = $window.FindName("Kanban")



$hostGrid = $window.FindName("CharacterHost")



$script:Kanban = $window.FindName("Kanban")



$script:RigHost = $window.FindName("RigHost")



$script:RigUpperRot = $window.FindName("RigUpperRot")



$script:RigForeTrans = $window.FindName("RigForeTrans")



$script:RigForeRot = $window.FindName("RigForeRot")



$script:RigCan = $window.FindName("RigCan")



$script:RigCanTrans = $window.FindName("RigCanTrans")



$script:RigCanRot = $window.FindName("RigCanRot")



$script:RigStream = $window.FindName("RigStream")



$script:RigSplash = $window.FindName("RigSplash")



$script:RigBody = $window.FindName("RigBody")







if ($RigDebug) {



  $script:RigHost.Visibility = [System.Windows.Visibility]::Visible



  $script:Kanban.Visibility = [System.Windows.Visibility]::Collapsed



  if ($script:RigBody) { $script:RigBody.Opacity = 0 }



  $window.Show()



  $window.UpdateLayout()



  $frame = New-Object System.Windows.Threading.DispatcherFrame



  $ft = New-Object System.Windows.Threading.DispatcherTimer



  $ft.Interval = [TimeSpan]::FromMilliseconds(700)



  $ft.Add_Tick({ $frame.Continue = $false; $ft.Stop() })



  $ft.Start()



  [System.Windows.Threading.Dispatcher]::PushFrame($frame)



  $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(260, 340, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)



  $rtb.Render($window)



  $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder



  $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))



  $out = Join-Path $root 'route2\rig-debug.png'



  $fs = [IO.File]::Create($out)



  $enc.Save($fs)



  $fs.Close()



  exit 0



}







if ($UiTest) {



  $img = New-Object System.Windows.Media.Imaging.BitmapImage



  $img.BeginInit()



  $img.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad



  $img.UriSource = New-Object System.Uri((Join-Path $root 'kanban.png'))



  $img.EndInit()



  $img.Freeze()



  $script:Kanban.Source = $img



  $window.Show()



  $window.UpdateLayout()



  $frame = New-Object System.Windows.Threading.DispatcherFrame



  $ft = New-Object System.Windows.Threading.DispatcherTimer



  $ft.Interval = [TimeSpan]::FromMilliseconds(700)



  $ft.Add_Tick({ $frame.Continue = $false; $ft.Stop() })



  $ft.Start()



  [System.Windows.Threading.Dispatcher]::PushFrame($frame)



  $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(260, 340, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)



  $rtb.Render($window)



  $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder



  $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))



  $ch = $window.FindName("CharacterHost")



  Write-Host ("ch=" + $ch.Visibility + " w=" + $ch.ActualWidth + " h=" + $ch.ActualHeight + " kanban=" + $script:Kanban.Source + " kanbanVis=" + $script:Kanban.Visibility + " rig=" + $script:RigHost.Visibility)



  $out = Join-Path $root 'ui-selftest.png'



  $fs = [IO.File]::Create($out)



  $enc.Save($fs)



  $fs.Close()



  $rtb2 = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(240, 240, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)



  $rtb2.Render($window.FindName("CharacterHost"))



  $enc2 = New-Object System.Windows.Media.Imaging.PngBitmapEncoder



  $enc2.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb2))



  $out2 = Join-Path $root 'char-selftest.png'



  $fs2 = [IO.File]::Create($out2)



  $enc2.Save($fs2)



  $fs2.Close()



  exit 0



}



$hat = $window.FindName("HatDrag")



$bubbleHost = $window.FindName("BubbleHost")



$bubbleText = $window.FindName("BubbleText")



$tools = $window.FindName("Tools")



$fx = $window.FindName("FxLayer")



$hopLayer = $window.FindName("HopLayer")



$playBtn = $window.FindName("PlayBtn")



$waterBtn = $window.FindName("WaterBtn")



$fertBtn = $window.FindName("FertBtn")



$switchBtn = $window.FindName("SwitchBtn")



$yardBtn = $window.FindName("YardBtn")
$birdBtn = $window.FindName("BirdBtn")
$script:BirdLayer = $window.FindName("BirdLayer")
$script:BirdCage = $window.FindName("BirdCage")
$script:BirdSwing = $window.FindName("BirdSwing")



$quitBtn = $window.FindName("QuitBtn")



$settingsBtn = $window.FindName("SettingsBtn")



$script:EyeLayer = $window.FindName("EyeLayer")



$script:EyePupilTrans = $window.FindName("EyePupilTrans")



$composeCard = $window.FindName("ComposeCard")



$staffCanvas = $window.FindName("StaffCanvas")



$flowerCanvas = $window.FindName("FlowerCanvas")



$composeHint = $window.FindName("ComposeHint")



$flowerName = $window.FindName("FlowerName")



$flowerPoem = $window.FindName("FlowerPoem")



$flowerWater = $window.FindName("FlowerWater")



$potHost = $window.FindName("PotHost")



$levelPill = $window.FindName("LevelPill")



$levelText = $window.FindName("LevelText")



$blinkLayer = $window.FindName("BlinkLayer")



$blink = $window.FindName("Blink")







$script:Window = $window



$script:Kanban = $kanban



$script:CharHost = $hostGrid



$script:Tools = $tools



$script:Fx = $fx



$script:HopLayer = $hopLayer



$script:BubbleHost = $bubbleHost



$script:BubbleText = $bubbleText



$script:ComposeCard = $composeCard



$script:StaffCanvas = $staffCanvas



$script:FlowerCanvas = $flowerCanvas



$script:ComposeHint = $composeHint



$script:FlowerName = $flowerName



$script:FlowerPoem = $flowerPoem



$script:FlowerWater = $flowerWater



$script:PotHost = $potHost



$script:LevelPill = $levelPill



$script:LevelText = $levelText



$script:BlinkLayer = $blinkLayer



$script:Blink = $blink



$script:Breathing = $false



$script:BlinkStep = 0



$script:PetFile = Join-Path $stateDir "pet-state.json"



$script:Pet = $null



$script:Level = 1



$script:Stage = "种子"







$script:GardenFile = Join-Path $stateDir "pet-garden.json"



$script:FlowerIndex = 0



$script:Flowers = @(



  [pscustomobject]@{ Name = "海棠"; Poem = "只恐夜深花睡去"; Color = "#F7A8BC"; Notes = @(64, 67, 69, 72); Water = 0 },



  [pscustomobject]@{ Name = "菊"; Poem = "采菊东篱下"; Color = "#F2CC32"; Notes = @(60, 64, 67, 72); Water = 0 },



  [pscustomobject]@{ Name = "莲"; Poem = "映日荷花别样红"; Color = "#F4A6C0"; Notes = @(62, 65, 69, 74); Water = 0 },



  [pscustomobject]@{ Name = "兰"; Poem = "幽兰生前庭"; Color = "#A8DCA8"; Notes = @(60, 63, 67, 70); Water = 0 }



)



$script:Notes = @()



$script:Completed = $false



$script:PressStart = $null



$script:PressPoint = $null



$script:LastClick = $null



$script:NoteWavs = @()



$script:NotePlayer = $null



$script:Mutex = $mutex



$script:Player = $null



$script:Lines = @(



  "我在替你看花。",



  "今天的风，适合听一小段。",



  "点我，就是一段五声音阶。",



  "水别浇太多，会烂根。",



  "院子里的花，今天也开着。",



  "要不要回院子看看？"



)







$bi = New-Object System.Windows.Media.Imaging.BitmapImage



$bi.BeginInit()



$bi.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad



$bi.UriSource = New-Object System.Uri($png)



$bi.EndInit()







# ---------- 局部变形层初始化 ----------



# 源像素（PBGRA32，预乘 alpha）→ 每帧重采样 → WriteableBitmap → Kanban 的 Source



$script:WarpW = $bi.PixelWidth



$script:WarpH = $bi.PixelHeight



$script:WarpSrc = New-Object byte[] ($script:WarpW * $script:WarpH * 4)



$conv = New-Object System.Windows.Media.Imaging.FormatConvertedBitmap($bi, [System.Windows.Media.PixelFormats]::Pbgra32, $null, 0)



$conv.CopyPixels((New-Object System.Windows.Int32Rect(0, 0, $script:WarpW, $script:WarpH)), $script:WarpSrc, ($script:WarpW * 4), 0)



$script:WarpDst = New-Object byte[] ($script:WarpW * $script:WarpH * 4)



$script:WarpBmp = New-Object System.Windows.Media.Imaging.WriteableBitmap($script:WarpW, $script:WarpH, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32, $null)



# 物理世界的浇水 = 上半身轻微弯腰（绕腰 -8°）+ 手腕抬起水壶（绕握把 -30°）。



# 两个局部变形分两遍叠加：先转上半身，再在转好的图上转水壶/前臂。



$script:BodyPivotPngX = 130.0



$script:BodyPivotPngY = 270.0



$script:BodyWeights = [KanbanWarp]::BuildWeights(



  $script:WarpW, $script:WarpH,



  20.0, 0.0, 240.0, 294.0, 12.0,



  130.0, 282.0, 130.0, 170.0, 40.0, 22.0)



$script:BodySpec = @{ PivotX = $script:BodyPivotPngX; PivotY = $script:BodyPivotPngY; Weights = $script:BodyWeights; Name = "上半身" }



$script:WarpBodyWeights = $script:BodyWeights



$script:WarpBodyPivotX = $script:BodyPivotPngX



$script:WarpBodyPivotY = $script:BodyPivotPngY



$script:WarpBodyAngle = 0.0



$script:WarpTemp = New-Object byte[] ($script:WarpW * $script:WarpH * 4)



$script:CanPivotPngX = 92.0



$script:CanPivotPngY = 202.0



$script:CanWeights = [KanbanWarp]::BuildWeights(



  $script:WarpW, $script:WarpH,



  30.0, 198.0, 112.0, 282.0, 8.0,



  60.0, 225.0, 75.0, 255.0, 8.0, 20.0)



$script:TrowelPivotPngX = 150.0



$script:TrowelPivotPngY = 196.0



$script:TrowelWeights = [KanbanWarp]::BuildWeights(



  $script:WarpW, $script:WarpH,



  126.0, 140.0, 186.0, 232.0, 6.0,



  150.0, 205.0, 150.0, 168.0, 6.0, 16.0)



$script:PotPivotPngX = 245.0



$script:PotPivotPngY = 195.0



$script:PotWeights = [KanbanWarp]::BuildWeights(



  $script:WarpW, $script:WarpH,



  200.0, 128.0, 292.0, 250.0, 8.0,



  232.0, 238.0, 208.0, 252.0, 8.0, 18.0)



$script:CanSpec = @{ PivotX = $script:CanPivotPngX; PivotY = $script:CanPivotPngY; Weights = $script:CanWeights; Name = "水壶" }



$script:WarpWeights = $script:CanWeights



$script:WarpPivotX = $script:CanPivotPngX



$script:WarpPivotY = $script:CanPivotPngY



$script:WarpAngle = 0.0



. "$root\lib\rig.ps1"



. "$root\lib\fx.ps1"



. "$root\lib\ui.ps1"

. "$root\lib\bridge.ps1"

$script:NoBridge = [bool]$NoBridge

. "$root\lib\bird.ps1"







$script:HintTimer = New-Object System.Windows.Threading.DispatcherTimer



$script:HintTimer.Interval = [TimeSpan]::FromSeconds(3.2)



$script:HintTimer.Add_Tick({



  $script:HintReady = $true



  $script:HintTimer.Stop()



})



$script:HintTimer.Start()







$script:HelloTimer = New-Object System.Windows.Threading.DispatcherTimer



$script:HelloTimer.Interval = [TimeSpan]::FromSeconds(1.4)



$script:HelloTimer.Add_Tick({



  $script:HelloTimer.Stop()



  $hr = (Get-Date).Hour



  if ($hr -ge 6 -and $hr -lt 12) { Invoke-Morning }



  elseif ($hr -ge 19 -or $hr -lt 6) { Invoke-Night }



  else { Show-Bubble "浇水、施肥、听花，花开了点卡片去院子。" 5200 }



})



$script:HelloTimer.Start()







$script:IdleTimer = New-Object System.Windows.Threading.DispatcherTimer



$script:IdleTimer.Interval = [TimeSpan]::FromSeconds(8)



$script:IdleTimer.Add_Tick({



  if ($script:BubbleHost.Visibility -eq [System.Windows.Visibility]::Visible) { return }



  if ($script:WindowAwareEnabled) {



    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($script:Window)).Handle



    $kind = [PetWindows]::GetForegroundKind($hwnd)



    if ($kind -ne $script:LastFgKind -and ($kind -eq 'browser' -or $kind -eq 'editor')) {



      $script:LastFgKind = $kind



      $pool = if ($kind -eq 'browser') { $script:BrowserLines } else { $script:EditorLines }



      Show-Bubble ($pool[(Get-Random -Maximum $pool.Count)]) 4000



      return



    }



    $script:LastFgKind = $kind



  }



  if ($script:ComposeCard.Visibility -eq [System.Windows.Visibility]::Visible) { return }



  if ((Get-Random -Minimum 0 -Maximum 100) -lt 15) {



    Show-Bubble ($script:Lines[(Get-Random -Maximum $script:Lines.Count)]) 4200



  }



})



$script:IdleTimer.Start()







$window.Add_Closed({



  if ($script:Walk.Enabled) { Stop-Walk }

  Stop-Bridge



  Save-Pos



  Save-Pet



  if ($script:Player) { try { $script:Player.Stop() } catch { } }



  try { $script:Mutex.ReleaseMutex() } catch { }



})







if ($env:SHILV_WALK -eq '1') {



  $script:AutoWalk = New-Object System.Windows.Threading.DispatcherTimer



  $script:AutoWalk.Interval = [TimeSpan]::FromSeconds(2)



  $script:AutoWalk.Add_Tick({



    $script:AutoWalk.Stop()



    Start-Walk



  })



  $script:AutoWalk.Start()



}







$script:BootBridge = New-Object System.Windows.Threading.DispatcherTimer
$script:BootBridge.Interval = [TimeSpan]::FromMilliseconds(900)
$script:BootBridge.Add_Tick({
  $script:BootBridge.Stop()
  try { Start-Bridge } catch { try { Write-BridgeLog ('Start-Bridge 异常: ' + $_.Exception.Message) } catch { } }
  try { Initialize-Bird } catch { try { Write-BridgeLog ('Initialize-Bird 异常: ' + $_.Exception.Message) } catch { } }
  try { Play-BirdHello } catch { }
})
$script:BootBridge.Start()

$window.ShowDialog() | Out-Null



