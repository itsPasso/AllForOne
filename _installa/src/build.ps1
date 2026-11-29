# Compila "Installa All For One.exe" con il compilatore C# di .NET Framework
# (incluso in Windows). Icona generata da Media\Icon.tga.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $here)   # cartella AllForOne

# --- icona: TGA 32 bit -> PNG -> ICO (voce PNG unica, 256 px) ---------------
$tga = [IO.File]::ReadAllBytes((Join-Path $root 'Media\Icon.tga'))
$w = $tga[12] + 256 * $tga[13]; $h = $tga[14] + 256 * $tga[15]
$topDown = ($tga[17] -band 0x20) -ne 0
$bmp = New-Object Drawing.Bitmap $w, $h, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
$i = 18 + $tga[0]
for ($y = 0; $y -lt $h; $y++) {
    $row = if ($topDown) { $y } else { $h - 1 - $y }
    for ($x = 0; $x -lt $w; $x++) {
        $bmp.SetPixel($x, $row, [Drawing.Color]::FromArgb($tga[$i + 3], $tga[$i + 2], $tga[$i + 1], $tga[$i]))
        $i += 4
    }
}
$size = 256
$big = New-Object Drawing.Bitmap $size, $size, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [Drawing.Graphics]::FromImage($big)
$g.InterpolationMode = 'HighQualityBicubic'
$g.DrawImage($bmp, 0, 0, $size, $size)
$g.Dispose()
$ms = New-Object IO.MemoryStream
$big.Save($ms, [Drawing.Imaging.ImageFormat]::Png)
$png = $ms.ToArray()
$ico = New-Object IO.MemoryStream
$bw = New-Object IO.BinaryWriter $ico
$bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]1)
$bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0)
$bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$png.Length); $bw.Write([uint32]22)
$bw.Write($png)
$icoPath = Join-Path $here 'afo.ico'
[IO.File]::WriteAllBytes($icoPath, $ico.ToArray())

# --- compilazione -------------------------------------------------------------
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$fw  = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$out = Join-Path (Split-Path -Parent $here) 'Installa All For One.exe'
& $csc /nologo /codepage:65001 /target:winexe /optimize+ "/out:$out" "/win32icon:$icoPath" `
    "/r:$fw\System.Windows.Forms.dll" "/r:$fw\System.Drawing.dll" `
    "/r:$fw\System.IO.Compression.dll" "/r:$fw\System.IO.Compression.FileSystem.dll" `
    (Join-Path $here 'Setup.cs')
if ($LASTEXITCODE -ne 0) { throw "compilazione fallita" }
"creato: $out ({0:N0} KB)" -f ((Get-Item $out).Length / 1KB)
