<#
.SYNOPSIS
  Render any Vector CANoe Panel (.xvp) into a crisp 2x PNG screenshot and export exact control bounding boxes JSON.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File render_xvp_panel.ps1 `
    -XvpPath "Panles\SecOC_Test_Bench_Panel.xvp" `
    -VsysvarPath "SystemVariables\SecOC_Vars.vsysvar" `
    -OutPng "scratch\panel.png" `
    -OutJson "scratch\panel_boxes.json"
#>
param(
  [Parameter(Mandatory=$true)][string]$XvpPath,
  [string]$VsysvarPath = "",
  [Parameter(Mandatory=$true)][string]$OutPng,
  [string]$OutJson = "",
  [int]$Scale = 2
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms

[xml]$xvp = Get-Content -Raw -Encoding UTF8 $XvpPath

# Optional: load default display values from .vsysvar
$defaults = @{}
if ($VsysvarPath -and (Test-Path $VsysvarPath)) {
  [xml]$vsys = Get-Content -Raw -Encoding UTF8 $VsysvarPath
  foreach ($v in $vsys.SelectNodes("//variable")) {
    $name = $v.GetAttribute("name")
    $sv = $v.GetAttribute("startValue")
    $disp = $sv
    $vt = $v.SelectSingleNode("valuetable")
    if ($vt -ne $null) {
      foreach ($e in $vt.SelectNodes("valuetableentry")) {
        if ($e.GetAttribute("value") -eq $sv) {
          $disp = $e.GetAttribute("displayString")
          break
        }
      }
    }
    $defaults[$name] = $disp
  }
}

function Get-Prop($obj, $pname) {
  $n = $obj.SelectSingleNode("Property[@Name='$pname']")
  if ($n -ne $null) { return $n.InnerText }
  return $null
}
function Parse-Pair($s) {
  if (-not $s) { return @(0, 0) }
  $p = $s.Split(",")
  return @([int]$p[0].Trim(), [int]$p[1].Trim())
}
function Get-SymName($obj) {
  $sc = Get-Prop $obj "SymbolConfiguration"
  if (-not $sc) { return $null }
  $parts = $sc.Split(";")
  if ($parts.Length -ge 6) { return $parts[5] }
  return $null
}
function Resolve-Color($name, $fallback) {
  if (-not $name) { return $fallback }
  $c = [System.Drawing.Color]::FromName($name)
  if ($c.IsKnownColor) { return $c }
  return $fallback
}
function Make-RectF([float]$rx, [float]$ry, [float]$rw, [float]$rh) {
  return New-Object System.Drawing.RectangleF($rx, $ry, $rw, $rh)
}
function Make-PtF([float]$px, [float]$py) {
  return New-Object System.Drawing.PointF($px, $py)
}

$panelObj = $xvp.Panel.Object
$panelSz  = Parse-Pair (Get-Prop $panelObj "Size")
$pW = [int]$panelSz[0]
$pH = [int]$panelSz[1]
$panelBg = Resolve-Color (Get-Prop $panelObj "BackColor") ([System.Drawing.Color]::WhiteSmoke)

$bmp = New-Object System.Drawing.Bitmap(($pW * $Scale), ($pH * $Scale))
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
$g.ScaleTransform($Scale, $Scale)
$g.Clear($panelBg)

$fontReg  = New-Object System.Drawing.Font("Microsoft Sans Serif", 8.25, [System.Drawing.FontStyle]::Regular)
$fontBold = New-Object System.Drawing.Font("Microsoft Sans Serif", 8.5,  [System.Drawing.FontStyle]::Bold)
$fontSm   = New-Object System.Drawing.Font("Microsoft Sans Serif", 8.0,  [System.Drawing.FontStyle]::Regular)

$sfLeft = New-Object System.Drawing.StringFormat
$sfLeft.Alignment = [System.Drawing.StringAlignment]::Near
$sfLeft.LineAlignment = [System.Drawing.StringAlignment]::Center
$sfLeft.Trimming = [System.Drawing.StringTrimming]::EllipsisCharacter
$sfLeft.FormatFlags = [System.Drawing.StringFormatFlags]::NoWrap

$sfCenter = New-Object System.Drawing.StringFormat
$sfCenter.Alignment = [System.Drawing.StringAlignment]::Center
$sfCenter.LineAlignment = [System.Drawing.StringAlignment]::Center
$sfCenter.FormatFlags = [System.Drawing.StringFormatFlags]::NoWrap

$penGroup   = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 196, 204), 1)
$penCtrl    = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(148, 158, 172), 1)
$penBtn     = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(130, 140, 155), 1)
$brushTxt   = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(18, 22, 28))
$brushMuted = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(62, 70, 84))

$exportGroups = New-Object System.Collections.ArrayList
$exportControls = New-Object System.Collections.ArrayList

function Draw-Control($c, [float]$offX, [float]$offY, [string]$groupName) {
  $ctype = $c.GetAttribute("Type")
  $cname = Get-Prop $c "Name"
  $cLoc  = Parse-Pair (Get-Prop $c "Location")
  $cSz   = Parse-Pair (Get-Prop $c "Size")
  [float]$x = $offX + $cLoc[0]
  [float]$y = $offY + $cLoc[1]
  [float]$w = $cSz[0]
  [float]$h = $cSz[1]
  $sym = Get-SymName $c
  $val = if ($sym -and $defaults.ContainsKey($sym)) { [string]$defaults[$sym] } else { "" }

  if ($ctype -like "*GroupBoxControl*") {
    $gbTxt = Get-Prop $c "Text"
    $gbBg  = Resolve-Color (Get-Prop $c "BackColor") $panelBg
    $bFill = New-Object System.Drawing.SolidBrush($gbBg)
    $g.FillRectangle($bFill, $x, $y, $w, $h)
    $g.DrawRectangle($penGroup, $x, ($y + 7), ($w - 1), ($h - 8))
    if ($gbTxt) {
      $tSz = $g.MeasureString($gbTxt, $fontBold)
      $g.FillRectangle($bFill, ($x + 8), $y, ($tSz.Width + 4), 15.0)
      $g.DrawString($gbTxt, $fontBold, $brushTxt, ($x + 10), ($y + 1))
    }
    $bFill.Dispose()
    [void]$exportGroups.Add(@{
      name = $cname; text = $gbTxt; box = @([int]$x, [int]$y, [int]$w, [int]$h)
      crop = @(0, [Math]::Max(0, [int]$y - 6), $pW, [Math]::Min($pH - [Math]::Max(0, [int]$y - 6), [int]$h + 12))
    })
    foreach ($child in $c.SelectNodes("Object")) {
      Draw-Control $child $x $y $cname
    }
    return
  }

  if ($ctype -like "*ButtonControl*") {
    $txt = Get-Prop $c "Text"
    $rect = Make-RectF $x $y $w $h
    $lg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
      (Make-PtF $x $y), (Make-PtF $x ($y + $h)),
      [System.Drawing.Color]::FromArgb(252, 253, 255),
      [System.Drawing.Color]::FromArgb(223, 229, 237)
    )
    $g.FillRectangle($lg, $x, $y, $w, $h)
    $g.DrawRectangle($penBtn, $x, $y, ($w - 1), ($h - 1))
    $g.DrawString($txt, $fontReg, $brushTxt, $rect, $sfCenter)
    $lg.Dispose()
  }
  elseif ($ctype -like "*ComboBoxControl*") {
    $desc = Get-Prop $c "DescriptionText"
    $dsz  = Parse-Pair (Get-Prop $c "DescriptionSize")
    [float]$dw = $dsz[0]
    if ($desc) { $g.DrawString($desc, $fontReg, $brushTxt, (Make-RectF $x $y $dw $h), $sfLeft) }
    [float]$bx = $x + $dw; [float]$bw = $w - $dw
    $g.FillRectangle([System.Drawing.Brushes]::White, $bx, $y, $bw, $h)
    $g.DrawRectangle($penCtrl, $bx, $y, ($bw - 1), ($h - 1))
    [float]$ax = $bx + $bw - 17
    $arrBg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(238, 242, 247))
    $g.FillRectangle($arrBg, $ax, ($y + 1), 16.0, ($h - 2))
    $arrBg.Dispose()
    $g.DrawLine($penCtrl, $ax, ($y + 1), $ax, ($y + $h - 2))
    $pts = [System.Drawing.PointF[]]@(
      (Make-PtF ($ax + 4.5) ($y + $h / 2 - 2)),
      (Make-PtF ($ax + 11.5) ($y + $h / 2 - 2)),
      (Make-PtF ($ax + 8.0) ($y + $h / 2 + 2.5))
    )
    $g.FillPolygon($brushTxt, $pts)
    $g.DrawString($val, $fontSm, $brushTxt, (Make-RectF ($bx + 4) $y ($bw - 22) $h), $sfLeft)
  }
  elseif ($ctype -like "*TextBoxControl*" -or $ctype -like "*InputOutputBox*") {
    $desc = Get-Prop $c "DescriptionText"
    $dsz  = Parse-Pair (Get-Prop $c "DescriptionSize")
    $ro   = (Get-Prop $c "ReadOnlyControl") -eq "True"
    [float]$dw = $dsz[0]
    if ($desc) { $g.DrawString($desc, $fontReg, $brushTxt, (Make-RectF $x $y $dw $h), $sfLeft) }
    [float]$bx = $x + $dw; [float]$bw = $w - $dw
    $tbBg = if ($ro) { New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(241, 244, 248)) } else { New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White) }
    $g.FillRectangle($tbBg, $bx, $y, $bw, $h)
    $tbBg.Dispose()
    $g.DrawRectangle($penCtrl, $bx, $y, ($bw - 1), ($h - 1))
    $g.DrawString($val, $fontSm, $brushTxt, (Make-RectF ($bx + 4) $y ($bw - 8) $h), $sfLeft)
  }
  elseif ($ctype -like "*CheckBoxControl*") {
    $txt = Get-Prop $c "Text"
    [float]$cy = $y + ($h - 13) / 2
    $g.FillRectangle([System.Drawing.Brushes]::White, $x, $cy, 13.0, 13.0)
    $g.DrawRectangle($penBtn, $x, $cy, 13.0, 13.0)
    if ($val -eq "1") {
      $pChk = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(14, 86, 115), 2)
      $chkPts = [System.Drawing.PointF[]]@(
        (Make-PtF ($x + 2.5) ($cy + 6.5)),
        (Make-PtF ($x + 5.5) ($cy + 9.5)),
        (Make-PtF ($x + 10.5) ($cy + 3.5))
      )
      $g.DrawLines($pChk, $chkPts)
      $pChk.Dispose()
    }
    $g.DrawString($txt, $fontReg, $brushTxt, (Make-RectF ($x + 18) $y ($w - 18) $h), $sfLeft)
  }
  elseif ($ctype -like "*LEDControl*") {
    $offColor = Resolve-Color (Get-Prop $c "UsedLEDColorOff") ([System.Drawing.Color]::LimeGreen)
    $onColor  = Resolve-Color (Get-Prop $c "UsedLEDColorOn")  ([System.Drawing.Color]::IndianRed)
    $ledCol   = if ($val -eq "1") { $onColor } else { $offColor }
    $ledBg    = New-Object System.Drawing.SolidBrush($ledCol)
    $g.FillEllipse($ledBg, $x, $y, ($w - 1), ($h - 1))
    $ledPen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(70, 80, 90), 1.2)
    $g.DrawEllipse($ledPen, $x, $y, ($w - 1), ($h - 1))
    $ledPen.Dispose()
    $spec = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(165, 255, 255, 255))
    $g.FillEllipse($spec, ($x + $w * 0.22), ($y + $h * 0.18), ($w * 0.30), ($h * 0.24))
    $spec.Dispose()
    $ledBg.Dispose()
  }
  elseif ($ctype -like "*StaticTextControl*") {
    $txt = Get-Prop $c "Text"
    $g.DrawString($txt, $fontSm, $brushMuted, (Make-RectF $x $y $w $h), $sfLeft)
  }

  [void]$exportControls.Add(@{
    group = $groupName
    name  = $cname
    type  = ($ctype.Split(",")[0].Split(".")[-1])
    text  = (Get-Prop $c "Text")
    desc  = (Get-Prop $c "DescriptionText")
    sym   = $sym
    box   = @([int]$x, [int]$y, [int]$w, [int]$h)
  })
}

foreach ($topObj in $panelObj.SelectNodes("Object")) {
  Draw-Control $topObj 0 0 ""
}

$outDir = Split-Path -Parent $OutPng
if ($outDir) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
$bmp.Save($OutPng, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose()
$bmp.Dispose()

if ($OutJson) {
  $jDir = Split-Path -Parent $OutJson
  if ($jDir) { New-Item -ItemType Directory -Force -Path $jDir | Out-Null }
  $payload = @{
    panel_width  = $pW
    panel_height = $pH
    scale        = $Scale
    groups       = $exportGroups
    controls     = $exportControls
  }
  $payload | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 $OutJson
}

Write-Output ("Rendered " + $pW + "x" + $pH + " (@" + $Scale + "x) -> " + $OutPng + " (" + (Get-Item $OutPng).Length + " bytes)")
