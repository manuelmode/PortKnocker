# Draws a high-resolution version of the PortKnocker icon (signal arcs + wrench on a blue disc)
# and writes PNGs used for the macOS app icon. Usage: make-icon.ps1 -OutDir <folder>
param([Parameter(Mandatory)][string]$OutDir)
Add-Type -AssemblyName System.Drawing
New-Item -ItemType Directory -Force $OutDir | Out-Null

function New-Icon([int]$size) {
    $s = $size / 1024.0
    $bmp = New-Object System.Drawing.Bitmap $size, $size
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $g.ScaleTransform($s, $s)

    $blue   = [System.Drawing.Color]::FromArgb(28, 117, 187)
    $dark   = [System.Drawing.Color]::FromArgb(30, 87, 133)
    $white  = [System.Drawing.Color]::FromArgb(246, 249, 252)
    $handle = [System.Drawing.Color]::FromArgb(214, 229, 243)

    # Disc with a long shadow toward the lower left
    $disc = New-Object System.Drawing.Drawing2D.GraphicsPath
    $disc.AddEllipse(52, 52, 920, 920)
    $g.FillPath((New-Object System.Drawing.SolidBrush $blue), $disc)
    $g.SetClip($disc)
    $shadow = [System.Drawing.PointF[]]@(
        [System.Drawing.PointF]::new(0, 250), [System.Drawing.PointF]::new(430, 250),
        [System.Drawing.PointF]::new(790, 640), [System.Drawing.PointF]::new(790, 1024),
        [System.Drawing.PointF]::new(0, 1024))
    $g.FillPolygon((New-Object System.Drawing.SolidBrush $dark), $shadow)
    $g.ResetClip()

    # Signal arcs (upper-left quadrant around the wrench head)
    $cx = 470; $cy = 470
    foreach ($r in 120, 235, 350) {
        $pen = New-Object System.Drawing.Pen $white, 70
        $pen.StartCap = 'Round'; $pen.EndCap = 'Round'
        $g.DrawArc($pen, $cx - $r, $cy - $r, 2 * $r, 2 * $r, 186, 78)
    }

    # Wrench: handle toward the lower right, ring head with a jaw opening toward the arcs
    $penH = New-Object System.Drawing.Pen $handle, 150
    $penH.StartCap = 'Round'; $penH.EndCap = 'Round'
    $g.DrawLine($penH, 590, 590, 730, 850)
    $head = New-Object System.Drawing.Drawing2D.GraphicsPath
    $head.AddEllipse(440, 440, 280, 280)
    $region = New-Object System.Drawing.Region $head
    $jaw = New-Object System.Drawing.Drawing2D.GraphicsPath
    $jaw.AddRectangle([System.Drawing.RectangleF]::new(-55, -150, 110, 230))
    $m = New-Object System.Drawing.Drawing2D.Matrix
    $m.Translate(560, 560); $m.Rotate(-45)
    $jaw.Transform($m)
    $region.Exclude($jaw)
    $g.FillRegion((New-Object System.Drawing.SolidBrush $white), $region)

    $g.Dispose()
    return $bmp
}

foreach ($size in 16, 32, 64, 128, 256, 512, 1024) {
    $b = New-Icon $size
    $b.Save((Join-Path $OutDir "icon_$size.png"), [System.Drawing.Imaging.ImageFormat]::Png)
    $b.Dispose()
}
