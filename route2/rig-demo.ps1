param([switch]$Screenshot)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase

$base = Split-Path -Parent $MyInvocation.MyCommand.Path
$layers = Join-Path $base 'layers'

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Route2 IK Demo" Width="420" Height="440"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" Topmost="True" ShowInTaskbar="False">
  <Border Background="#FAF7F0" CornerRadius="16" Padding="18">
    <Grid>
      <Canvas x:Name="Stage" Width="300" Height="300" HorizontalAlignment="Center" VerticalAlignment="Top">
        <Image x:Name="Body" Width="300" Height="300" Source="$layers\body.png"/>
        <Image x:Name="Upper" Width="300" Height="300" Source="$layers\upperarm.png"
               RenderTransformOrigin="0.3667,0.5667">
          <Image.RenderTransform>
            <RotateTransform x:Name="UpperRot" Angle="0"/>
          </Image.RenderTransform>
        </Image>
        <Image x:Name="Fore" Width="300" Height="300" Source="$layers\forearm_hand.png"
               RenderTransformOrigin="0.35,0.6833">
          <Image.RenderTransform>
            <TransformGroup>
              <TranslateTransform x:Name="ForeTrans" X="0" Y="0"/>
              <RotateTransform x:Name="ForeRot" Angle="0"/>
            </TransformGroup>
          </Image.RenderTransform>
        </Image>
        <Image x:Name="Can" Width="300" Height="300" Source="$layers\can.png"
               RenderTransformOrigin="0.3,0.7667">
          <Image.RenderTransform>
            <TransformGroup>
              <TranslateTransform x:Name="CanTrans" X="0" Y="0"/>
              <RotateTransform x:Name="CanRot" Angle="0"/>
            </TransformGroup>
          </Image.RenderTransform>
        </Image>
        <Ellipse x:Name="Target" Width="12" Height="12" Fill="#E86A5A"
                 Canvas.Left="60" Canvas.Top="250"/>
        <Path x:Name="Stream" Stroke="#7FC9F0" StrokeThickness="2.6" Opacity="0"
              StrokeStartLineCap="Round" StrokeEndLineCap="Round" IsHitTestVisible="False"/>
        <Canvas x:Name="Splash" Width="300" Height="300" IsHitTestVisible="False"/>
      </Canvas>
      <TextBlock Text="route2 IK demo - move mouse / auto aim" Foreground="#5B5A52"
                 FontSize="12" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,6"/>
    </Grid>
  </Border>
</Window>
"@

$reader = [System.Xml.XmlNodeReader]::new([xml]$xaml)
$win = [Windows.Markup.XamlReader]::Load($reader)
$stage = $win.FindName('Stage')
$target = $win.FindName('Target')
$upperRot = $win.FindName('UpperRot')
$foreTrans = $win.FindName('ForeTrans')
$foreRot = $win.FindName('ForeRot')
$canTrans = $win.FindName('CanTrans')
$canRot = $win.FindName('CanRot')
$stream = $win.FindName('Stream')
$splash = $win.FindName('Splash')

$S = @(110.0, 170.0)
$E0 = @(105.0, 205.0)
$W0 = @(90.0, 230.0)
$L1 = 38.0
$L2 = 38.0
$restUpper = [math]::Atan2($E0[1] - $S[1], $E0[0] - $S[0])
$restFore = [math]::Atan2($W0[1] - $E0[1], $W0[0] - $E0[0])

function Update-Rig([double]$tx, [double]$ty) {
    $dx = $tx - $S[0]
    $dy = $ty - $S[1]
    $d = [math]::Sqrt($dx * $dx + $dy * $dy)
    $d = [math]::Min([math]::Max($d, 6.0), $L1 + $L2 - 0.5)
    $a = [math]::Acos(($L1 * $L1 + $d * $d - $L2 * $L2) / (2.0 * $L1 * $d))
    $baseAng = [math]::Atan2($dy, $dx)
    $ex = $S[0] + $L1 * [math]::Cos($baseAng + $a)
    $ey = $S[1] + $L1 * [math]::Sin($baseAng + $a)
    $wx = $S[0] + $d * [math]::Cos($baseAng)
    $wy = $S[1] + $d * [math]::Sin($baseAng)

    $upperAng = [math]::Atan2($ey - $S[1], $ex - $S[0])
    $foreAng = [math]::Atan2($wy - $ey, $wx - $ex)
    $upperRot.Angle = ($upperAng - $restUpper) * 180.0 / [math]::PI
    $foreTrans.X = $ex - $E0[0]
    $foreTrans.Y = $ey - $E0[1]
    $foreRot.Angle = ($foreAng - $restFore) * 180.0 / [math]::PI
    $canTrans.X = $wx - $W0[0]
    $canTrans.Y = $wy - $W0[1]
    $canRot.Angle = ($foreAng - $restFore) * 180.0 / [math]::PI
    [Windows.Controls.Canvas]::SetLeft($target, $wx - 6)
    [Windows.Controls.Canvas]::SetTop($target, $wy - 6)

    $ang = $foreAng - $restFore
    $dxs = 57 - $W0[0]
    $dys = 229 - $W0[1]
    $sx = $W0[0] + ($wx - $W0[0]) + $dxs * [math]::Cos($ang) - $dys * [math]::Sin($ang)
    $sy = $W0[1] + ($wy - $W0[1]) + $dxs * [math]::Sin($ang) + $dys * [math]::Cos($ang)
    $script:Spout = @($sx, $sy)
}

$script:Watering = $false
$script:WaterT0 = [DateTime]::Now
$script:WaterTimer = [Windows.Threading.DispatcherTimer]::new()
$script:WaterTimer.Interval = [TimeSpan]::FromMilliseconds(33)
$script:WaterTimer.Add_Tick({
    $elapsed = ([DateTime]::Now - $script:WaterT0).TotalSeconds
    if ($elapsed -gt 1.8) {
        $script:Watering = $false
        $script:WaterTimer.Stop()
        $stream.Opacity = 0
        $splash.Children.Clear()
        return
    }
    if (-not $script:Spout) { return }
    $sp = $script:Spout
    $fig = [Windows.Media.PathFigure]::new()
    $fig.StartPoint = [Windows.Point]::new($sp[0], $sp[1])
    $seg = [Windows.Media.QuadraticBezierSegment]::new(
        [Windows.Point]::new(($sp[0] + 38) / 2 + 6, ($sp[1] + 312) / 2),
        [Windows.Point]::new(38, 312), $true)
    $fig.Segments.Add($seg)
    $geo = [Windows.Media.PathGeometry]::new()
    $geo.Figures.Add($fig)
    $stream.Data = $geo
    $stream.Opacity = 0.85
    $splash.Children.Clear()
    for ($i = 0; $i -lt 5; $i++) {
        $e = [Windows.Shapes.Ellipse]::new()
        $e.Width = 3 + ($i % 3)
        $e.Height = $e.Width
        $e.Fill = [Windows.Media.Brushes]::LightSkyBlue
        $e.Opacity = 0.8 - $i * 0.1
        [Windows.Controls.Canvas]::SetLeft($e, 38 + [math]::Cos($i * 1.2) * (8 + $i * 2))
        [Windows.Controls.Canvas]::SetTop($e, 305 - $i * 3)
        $splash.Children.Add($e)
    }
})

function Start-Water {
    $script:Watering = $true
    $script:WaterT0 = [DateTime]::Now
    $script:WaterTimer.Start()
}

$angle = 0.0
$timer = [Windows.Threading.DispatcherTimer]::new()
$timer.Interval = [TimeSpan]::FromMilliseconds(33)
$timer.Add_Tick({
    $script:angle += 0.035
    $tx = 90.0 + 55.0 * [math]::Cos($script:angle)
    $ty = 245.0 + 22.0 * [math]::Sin($script:angle * 0.7)
    Update-Rig $tx $ty
})
$timer.Start()

$win.Add_MouseMove({
    param($s, $e)
    $p = $e.GetPosition($stage)
    if ($p.X -ge 0 -and $p.X -le 300 -and $p.Y -ge 0 -and $p.Y -le 300) {
        Update-Rig $p.X $p.Y
    }
})

Update-Rig 60 250
Start-Water

if ($Screenshot) {
    $win.Width = 420
    $win.Height = 440
    $win.Show()
    $win.UpdateLayout()
    $frame = [Windows.Threading.DispatcherFrame]::new()
    $ft = [Windows.Threading.DispatcherTimer]::new()
    $ft.Interval = [TimeSpan]::FromMilliseconds(700)
    $ft.Add_Tick({ $frame.Continue = $false; $ft.Stop() })
    $ft.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
    $rtb = [Windows.Media.Imaging.RenderTargetBitmap]::new(420, 440, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($win.Content)
    $enc = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $out = Join-Path $base 'rig-demo.png'
    $fs = [IO.File]::Create($out)
    $enc.Save($fs)
    $fs.Close()
    $win.Close()
    Write-Output $out
    exit 0
}

$win.ShowDialog() | Out-Null
