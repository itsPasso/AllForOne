# All For One: Retail - aggiorna se stesso da GitHub e gli altri add-on da
# CurseForge. Con -Solo si ferma dopo All For One: Retail e non serve la chiave.
#
# Per gli altri add-on usa la chiave API di CurseForge salvata dall'installer in RetailBeta-Updater;
# se non c'e', quella gia' salvata per All For One (Forever), letta dal suo file
# e mai copiata. La versione precedente di ogni add-on
# resta in RetailBeta-Updater\backup. Le novita' valgono dal prossimo avvio
# del gioco. Si lancia a mano:
#   powershell -ExecutionPolicy Bypass -File aggiorna.ps1
param([switch]$Solo)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem

[Console]::OutputEncoding = New-Object Text.UTF8Encoding $false

# Lo script sta nell'add-on oppure in RetailBeta-Updater: si risale a _retail_.
$retail = $PSScriptRoot
while ($retail -and (Split-Path -Leaf $retail) -ne '_retail_') { $retail = Split-Path -Parent $retail }
if (-not $retail) { throw "Cartella inattesa: $PSScriptRoot" }
$addons = Join-Path $retail 'Interface\AddOns'
$root   = Join-Path $retail 'RetailBeta-Updater'
$state  = Join-Path $root 'state.json'
$log    = Join-Path $root 'update.log'
$backup = Join-Path $root 'backup'
$byHand = Join-Path $root 'da-mettere-a-mano.txt'
$key    = Join-Path $root 'curseforge.key'
if (-not (Test-Path $key)) { $key = Join-Path (Split-Path -Parent $retail) '_forever_\AFO-Updater\curseforge.key' }
New-Item -ItemType Directory -Force $backup | Out-Null

# Progetti CurseForge: id = nome, pagina e, per quelli che l'autore non lascia
# scaricare, la cartella che dice se ci sono gia'.
$mods = [ordered]@{
    '6273'    = @('BugSack', 'bugsack')
    '13344'   = @('BugGrabber', 'bug-grabber')
    '100610'  = @('World Quest Tracker', 'world-quest-tracker')
    '84208'   = @('RareScanner', 'rarescanner')
    '14154'   = @('HandyNotes', 'handynotes')
    '267423'  = @('HandyNotes: TravelGuide', 'handynotes-travelguide')
    '298842'  = @('Leatrix Maps', 'leatrix-maps', 'Leatrix_Maps')
    '26120'   = @('GatherMate2', 'gathermate2', 'GatherMate2')
    '3358'    = @('Deadly Boss Mods', 'deadly-boss-mods', 'DBM-Core')
    '314994'  = @('DBM - Dungeon e scorribande', 'deadly-boss-mods-dbm-dungeons', 'DBM-Party-*')
    '279257'  = @('Raider.IO', 'raiderio')
    '288981'  = @('Mythic Dungeon Tools', 'mythic-dungeon-tools', 'MythicDungeonTools')
    '1361299' = @('Platynator', 'platynator', 'Platynator')
    '4646'    = @('Pawn', 'pawn')
    '1516127' = @('ZugZug Specs', 'zugzug-specs')
    '6124'    = @('Auctionator', 'auctionator', 'Auctionator')
    '82745'   = @('Simulationcraft', 'simulationcraft')
}
$RETAIL_TYPE = 517   # "World of Warcraft Retail" su CurseForge

function Write-Log($msg) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Add-Content -Path $log -Value $line -Encoding UTF8
    Write-Host $line
}

# Il pacchetto contiene un add-on per Retail 12.x?
function Test-Retail($dir) {
    foreach ($toc in Get-ChildItem -LiteralPath $dir -Filter '*.toc' -File) {
        $line = Select-String -LiteralPath $toc.FullName -Pattern '^## Interface[^:]*:.*\b12\d{4}\b' | Select-Object -First 1
        if ($line) { return $true }
    }
    return $false
}

# Sostituisce una cartella tutta insieme; se fallisce rimette la vecchia.
function Swap-Folder($src, $target) {
    $old = Join-Path $backup (Split-Path $target -Leaf)
    $had = Test-Path -LiteralPath $target
    if ($had) {
        if (Test-Path -LiteralPath $old) { Remove-Item -LiteralPath $old -Recurse -Force }
        [IO.Directory]::Move($target, $old)
    }
    try { [IO.Directory]::Move($src, $target) }
    catch { if ($had) { [IO.Directory]::Move($old, $target) }; throw }
}

function Get-TocVersion($dir) {
    $toc = Join-Path $dir 'RetailBeta.toc'
    if (-not (Test-Path -LiteralPath $toc)) { return $null }
    $m = Select-String -LiteralPath $toc -Pattern '^## Version:\s*(\d+\.\d+\.\d+)' | Select-Object -First 1
    if ($m) { [version]$m.Matches[0].Groups[1].Value }
}

# All For One: Retail sta nello stesso repository della versione per Forever:
# "latest" e' quella di Forever, qui contano solo le versioni retail-vX.Y.Z.
function Update-Self {
    $target = Join-Path $addons 'RetailBeta'
    if (Test-Path -LiteralPath (Join-Path $target '.git')) { Write-Log 'All For One: Retail copia di sviluppo, non la tocco'; return }
    $web = @{ 'User-Agent' = 'AllForOne-Setup'; 'Accept' = 'application/vnd.github+json' }
    $all = Invoke-RestMethod -Uri 'https://api.github.com/repos/itsPasso/AllForOne/releases?per_page=100' -Headers $web -TimeoutSec 30
    $new = $all | Where-Object { -not $_.draft -and -not $_.prerelease -and $_.tag_name -match '^retail-v\d+\.\d+\.\d+$' } |
        Sort-Object { [version]$_.tag_name.Substring(8) } -Descending | Select-Object -First 1
    if (-not $new) { throw 'nessuna versione su GitHub' }
    $version = [version]$new.tag_name.Substring(8)
    $mine = Get-TocVersion $target
    if ($mine -and $mine -ge $version) { Write-Log "All For One: Retail aggiornato ($mine)"; return }
    $asset = $new.assets | Where-Object { $_.name -like 'AllForOneRetail-*.zip' } | Select-Object -First 1
    if (-not $asset) { throw "manca lo zip della $version" }
    $work = Join-Path $root ('tmp-' + [guid]::NewGuid().ToString('N'))
    try {
        $out = Join-Path $work 'x'
        New-Item -ItemType Directory -Force $out | Out-Null
        $zip = Join-Path $work 'pkg.zip'
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -Headers @{ 'User-Agent' = 'AllForOne-Setup' } -TimeoutSec 300 -UseBasicParsing
        if ($asset.digest -like 'sha256:*' -and (Get-FileHash $zip -Algorithm SHA256).Hash -ne $asset.digest.Substring(7)) { throw 'file scaricato non integro' }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out)
        $src = Join-Path $out 'RetailBeta'
        if ((Get-TocVersion $src) -ne $version -or -not (Test-Retail $src)) { throw "lo zip non contiene la $version" }
        Swap-Folder $src $target
        # Anche questo script segue l'add-on: la copia nuova vale dalla prossima volta.
        $script = Join-Path $target '_aggiorna\aggiorna.ps1'
        if (Test-Path -LiteralPath $script) { Copy-Item -LiteralPath $script -Destination (Join-Path $root 'aggiorna.ps1') -Force }
        Write-Log "All For One: Retail installato: $version"
    } finally { if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force } }
}

$failed = 0
try { Update-Self } catch { $failed++; Write-Log "All For One: Retail errore: $($_.Exception.Message)" }
if ($Solo) { if ($failed) { exit 2 }; exit 0 }

$known = @{}
if (Test-Path $state) {
    (Get-Content $state -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $known[$_.Name] = $_.Value }
}
if (-not (Test-Path $key)) { throw 'Chiave CurseForge non trovata: rilancia l''installer e inseriscila.' }
$headers = @{ 'x-api-key' = (Get-Content $key -Raw).Trim(); 'Accept' = 'application/json' }
$manual = @()

foreach ($id in $mods.Keys) {
    $name, $slug, $folder = $mods[$id]
    $work = $null
    try {
        $files = (Invoke-RestMethod -Uri "https://api.curseforge.com/v1/mods/$id/files?gameVersionTypeId=$RETAIL_TYPE&pageSize=50" -Headers $headers -TimeoutSec 30).data |
            Sort-Object fileDate -Descending
        $file = $files | Where-Object { $_.releaseType -eq 1 } | Select-Object -First 1
        if (-not $file) { $file = $files | Select-Object -First 1 }
        if (-not $file) { Write-Log "$name nessun file per Retail"; continue }
        # Senza link l'autore non permette il download da programmi esterni.
        if (-not $file.downloadUrl) {
            if ($folder -and (Test-Path (Join-Path $addons $folder))) { Write-Log "$name c'e' gia': lo aggiorna l'app di CurseForge"; continue }
            $manual += "$name  https://www.curseforge.com/wow/addons/$slug"
            continue
        }
        if ($known[$id] -eq [string]$file.id) { Write-Log "$name aggiornato ($($file.fileName))"; continue }

        $work = Join-Path $root ('tmp-' + [guid]::NewGuid().ToString('N'))
        $out = Join-Path $work 'x'
        New-Item -ItemType Directory -Force $out | Out-Null
        $zip = Join-Path $work 'pkg.zip'
        Invoke-WebRequest -Uri $file.downloadUrl -OutFile $zip -TimeoutSec 300 -UseBasicParsing
        $sha = $file.hashes | Where-Object { $_.algo -eq 1 } | Select-Object -First 1
        if ($sha -and (Get-FileHash $zip -Algorithm SHA1).Hash -ne $sha.value) { throw 'file scaricato non integro' }
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out)
        $folders = @(Get-ChildItem -LiteralPath $out -Directory)
        if (-not ($folders | Where-Object { Test-Retail $_.FullName })) { Write-Log "$name non supporta la 12.x, salto"; continue }
        foreach ($f in $folders) {
            $target = Join-Path $addons $f.Name
            if (Test-Path -LiteralPath (Join-Path $target '.git')) { Write-Log "$($f.Name) copia di sviluppo, non la tocco"; continue }
            Swap-Folder $f.FullName $target
        }
        $known[$id] = [string]$file.id
        Write-Log "$name installato: $($file.fileName) ($($folders.Name -join ', '))"
    } catch {
        $failed++
        Write-Log "$name errore: $($_.Exception.Message)"
    } finally {
        if ($work -and (Test-Path $work)) { Remove-Item -LiteralPath $work -Recurse -Force }
    }
}
$known | ConvertTo-Json | Set-Content $state -Encoding UTF8

# L'installer legge questo elenco per mostrare i link.
[IO.File]::WriteAllLines($byHand, [string[]]$manual)
if ($manual) {
    Write-Log 'Da prendere a mano, dal sito o con l''app di CurseForge (l''autore non permette altri programmi):'
    $manual | ForEach-Object { Write-Log "  $_" }
}
if ($failed) { exit 2 }
