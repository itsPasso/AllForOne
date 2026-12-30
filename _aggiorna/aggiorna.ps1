# All For One: Retail - scarica e aggiorna gli add-on per WoW Retail.
#
# Usa la chiave API di CurseForge salvata dall'installer in RetailBeta-Updater;
# se non c'e', quella gia' salvata per All For One (Forever), letta dal suo file
# e mai copiata. La versione precedente di ogni add-on
# resta in RetailBeta-Updater\backup. Le novita' valgono dal prossimo avvio
# del gioco. Si lancia a mano:
#   powershell -ExecutionPolicy Bypass -File aggiorna.ps1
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
$key    = Join-Path $root 'curseforge.key'
if (-not (Test-Path $key)) { $key = Join-Path (Split-Path -Parent $retail) '_forever_\AFO-Updater\curseforge.key' }
New-Item -ItemType Directory -Force $backup | Out-Null

# Progetti CurseForge: id = nome, pagina.
$mods = [ordered]@{
    '6273'    = @('BugSack', 'bugsack')
    '13344'   = @('BugGrabber', 'bug-grabber')
    '100610'  = @('World Quest Tracker', 'world-quest-tracker')
    '84208'   = @('RareScanner', 'rarescanner')
    '14154'   = @('HandyNotes', 'handynotes')
    '267423'  = @('HandyNotes: TravelGuide', 'handynotes-travelguide')
    '298842'  = @('Leatrix Maps', 'leatrix-maps')
    '26120'   = @('GatherMate2', 'gathermate2')
    '3358'    = @('Deadly Boss Mods', 'deadly-boss-mods')
    '314994'  = @('DBM - Dungeon e scorribande', 'deadly-boss-mods-dbm-dungeons')
    '279257'  = @('Raider.IO', 'raiderio')
    '288981'  = @('Mythic Dungeon Tools', 'mythic-dungeon-tools')
    '1361299' = @('Platynator', 'platynator')
    '4646'    = @('Pawn', 'pawn')
    '1516127' = @('ZugZug Specs', 'zugzug-specs')
    '6124'    = @('Auctionator', 'auctionator')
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

$known = @{}
if (Test-Path $state) {
    (Get-Content $state -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $known[$_.Name] = $_.Value }
}
if (-not (Test-Path $key)) { throw 'Chiave CurseForge non trovata: rilancia l''installer e inseriscila.' }
$headers = @{ 'x-api-key' = (Get-Content $key -Raw).Trim(); 'Accept' = 'application/json' }
$manual = @()
$failed = 0

foreach ($id in $mods.Keys) {
    $name, $slug = $mods[$id]
    $work = $null
    try {
        $files = (Invoke-RestMethod -Uri "https://api.curseforge.com/v1/mods/$id/files?gameVersionTypeId=$RETAIL_TYPE&pageSize=50" -Headers $headers -TimeoutSec 30).data |
            Sort-Object fileDate -Descending
        $file = $files | Where-Object { $_.releaseType -eq 1 } | Select-Object -First 1
        if (-not $file) { $file = $files | Select-Object -First 1 }
        if (-not $file) { Write-Log "$name nessun file per Retail"; continue }
        # Senza link l'autore non permette il download da programmi esterni.
        if (-not $file.downloadUrl) {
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

if ($manual) {
    Write-Log 'Da installare con l''app di CurseForge (l''autore non permette altri programmi):'
    $manual | ForEach-Object { Write-Log "  $_" }
}
if ($failed) { exit 2 }
