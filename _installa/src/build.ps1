# Compila "Installa All For One Retail.exe" con il compilatore C# di .NET Framework
# (incluso in Windows). Dentro ci finiscono l'add-on (addon.zip) e il logo,
# presi dalla cartella di sviluppo: mai .git, chiavi o altro.
#   powershell -ExecutionPolicy Bypass -File build.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing, System.IO.Compression, System.IO.Compression.FileSystem
$name = 'RetailBeta'; $title = 'All For One Retail' # senza i due punti: nome del file
$here = $PSScriptRoot
$root = Split-Path -Parent (Split-Path -Parent $here)
$tmp  = Join-Path ([IO.Path]::GetTempPath()) ('rb-build-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $tmp | Out-Null
try {
    # --- add-on: solo il .toc, i file che elenca, Media e l'aggiornatore ---
    $toc = Join-Path $root "$name.toc"
    $files = @("$name.toc", '_aggiorna\aggiorna.ps1')
    $files += Get-Content $toc | Where-Object { $_ -match '^[^#\s].*\.lua\s*$' } | ForEach-Object { $_.Trim() }
    $files += Get-ChildItem (Join-Path $root 'Media') -Filter *.tga | ForEach-Object { "Media\$($_.Name)" }
    $zip = Join-Path $tmp 'addon.zip'
    $z = [IO.Compression.ZipFile]::Open($zip, 'Create')
    foreach ($f in $files) {
        [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, (Join-Path $root $f), "$name/" + $f.Replace('\', '/'), 'Optimal') | Out-Null
    }
    $z.Dispose()

    # --- logo e icona: TGA 32 bit -> PNG -> ICO (voce PNG unica, 256 px) ---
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
    $big = New-Object Drawing.Bitmap 256, 256, ([Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [Drawing.Graphics]::FromImage($big)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.DrawImage($bmp, 0, 0, 256, 256)
    $g.Dispose()
    $logo = Join-Path $tmp 'logo.png'
    $big.Save($logo, [Drawing.Imaging.ImageFormat]::Png)
    $png = [IO.File]::ReadAllBytes($logo)
    $ico = New-Object IO.MemoryStream
    $bw = New-Object IO.BinaryWriter $ico
    $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]1)
    $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$png.Length); $bw.Write([uint32]22)
    $bw.Write($png)
    $icon = Join-Path $tmp 'icona.ico'
    [IO.File]::WriteAllBytes($icon, $ico.ToArray())

    # --- compilazione -------------------------------------------------------
    $fw  = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
    $out = Join-Path (Split-Path -Parent $here) "Installa $title.exe"
    & "$fw\csc.exe" /nologo /codepage:65001 /target:winexe /optimize+ "/out:$out" "/win32icon:$icon" `
        "/resource:$zip,addon.zip" "/resource:$logo,logo.png" `
        "/r:$fw\System.Windows.Forms.dll" "/r:$fw\System.Drawing.dll" `
        "/r:$fw\System.IO.Compression.dll" "/r:$fw\System.IO.Compression.FileSystem.dll" `
        (Join-Path $here 'Setup.cs')
    if ($LASTEXITCODE -ne 0) { throw 'compilazione fallita' }
    "creato: $out ({0:N0} KB), {1} file dell'add-on" -f ((Get-Item $out).Length / 1KB), $files.Count
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
