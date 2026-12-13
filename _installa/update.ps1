# All For One! - aggiornatore automatico degli add-on per WoW Forever
#
# Controlla le release ufficiali su GitHub degli add-on elencati sotto e, se
# c'Ã¨ una versione nuova che supporta Forever (Interface 16001), la scarica,
# la estrae e sostituisce la cartella in Interface\AddOns. La versione
# precedente resta in AFO-Updater\backup (solo l'ultima).
#
# Gira da solo all'accesso a Windows e una volta al giorno (Operazione
# pianificata "All For One - aggiorna add-on"). Si puÃ² lanciare anche a mano.
# Le novitÃ  valgono dal prossimo avvio del gioco.

param([switch]$Rilanciato)
$ErrorActionPreference = 'Stop'
# Senza questo PowerShell 5 disegna la barra di avanzamento a ogni pezzo
# scaricato o estratto e rende i download grossi (OpenMap, Questie) lentissimi.
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root    = Split-Path -Parent $MyInvocation.MyCommand.Path
$addons  = Join-Path (Split-Path -Parent $root) 'Interface\AddOns'
$state   = Join-Path $root 'state.json'
$log     = Join-Path $root 'update.log'
$backup  = Join-Path $root 'backup'

# Repository GitHub ufficiali da seguire (Questie + QuestieDB: QuestieDB
# non Ã¨ su CurseForge, il pacchetto GitHub li contiene entrambi).
$repos = @(
    'Questie/Questie'
    'itsPasso/AllForOne'   # All For One! stesso
)

# Progetti CurseForge (id del progetto). Si scaricano solo i file marcati
# "WoW Forever". Per aggiungerne uno basta mettere qui il suo id.
$curse = [ordered]@{
    6273    = 'BugSack'
    13344   = 'BugGrabber'
    4646    = 'Pawn'
    818963  = 'OneForAll'
    1735937 = 'OpenMap'
    1715142 = 'Journey Guides'
    1705762 = 'SkillUp Forever'         # professioni: skill-up, costi, percorso 1-300
    1744617 = 'Forever Dual Gathering'  # erbe e minerali insieme sulla minimappa
    334918  = 'GatherLite'              # nodi di raccolta su mappa e minimappa
    1703432 = 'QuestIT'                 # quest in italiano (traduzione di QuestIT)
    1707971 = 'DungeonJournal'          # boss, bottino e missioni dei dungeon
}
$FOREVER_TYPE = 88568   # gameVersionTypeId di "WoW Forever" su CurseForge
$keyFile = Join-Path $root 'curseforge.key'

function Write-Log($msg) {
    $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
    Add-Content -Path $log -Value $line -Encoding UTF8
    Write-Host $line
}

# Il log non deve crescere all'infinito.
if ((Test-Path $log) -and (Get-Item $log).Length -gt 512KB) {
    Get-Content $log -Tail 400 | Set-Content $log -Encoding UTF8
}

$known = @{}
if (Test-Path $state) {
    (Get-Content $state -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $known[$_.Name] = $_.Value }
}

function Test-ForeverFolder($dir) {
    foreach ($toc in Get-ChildItem -Path $dir -Filter '*.toc' -File) {
        if ($toc.Name -match '_Forever\.toc$') { return $true }
        $iface = Select-String -Path $toc.FullName -Pattern '^## Interface:' | Select-Object -First 1
        if ($iface -and $iface.Line -match '16001') { return $true }
    }
    return $false
}

# Le installazioni vecchie lanciano powershell.exe direttamente e a ogni
# avvio lampeggia una finestra nera: si passa a conhost --headless, che non
# ne apre nessuna.
try {
    $task = Get-ScheduledTask -TaskName 'All For One - aggiorna add-on' -ErrorAction SilentlyContinue
    $act = if ($task) { $task.Actions | Select-Object -First 1 }
    if ($act -and $act.Execute -eq 'powershell.exe') {
        $new = New-ScheduledTaskAction -Execute 'conhost.exe' -Argument ('--headless powershell.exe ' + $act.Arguments)
        Set-ScheduledTask -TaskName $task.TaskName -Action $new | Out-Null
    }
} catch { }

$headers = @{ 'User-Agent' = 'AFO-Updater'; 'Accept' = 'application/vnd.github+json' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Avanzi di un giro interrotto (es. PC spento a meta').
Get-ChildItem -Path $root -Directory -Filter 'tmp-*' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddHours(-1) } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
Get-ChildItem -Path $addons -Directory -Filter '.afo-nuovo-*' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddHours(-1) } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

# Sostituisce una cartella di add-on tutta insieme o per niente.
# Lo zip si estrae in AFO-Updater, sullo stesso disco degli add-on: la nuova
# copia arriva accanto agli add-on con una rinomina, poi gli altri spostamenti sono
# semplici rinomine sullo stesso disco: se il gioco tiene aperto un file la
# rinomina fallisce subito e la cartella vecchia resta intatta.
function Swap-Folder($src, $target) {
    $name  = Split-Path $target -Leaf
    $stage = Join-Path $addons ('.afo-nuovo-' + $name)
    $old   = Join-Path $backup $name
    if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
    [IO.Directory]::Move($src, $stage)
    try {
        if (Test-Path $old) { Remove-Item $old -Recurse -Force }
        $hadOld = Test-Path $target
        if ($hadOld) { [IO.Directory]::Move($target, $old) }
        try {
            [IO.Directory]::Move($stage, $target)
        } catch {
            if ($hadOld) { [IO.Directory]::Move($old, $target) }
            throw
        }
    } finally {
        if (Test-Path $stage) { Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# Scarica uno zip, controlla che sia per Forever e sostituisce le cartelle.
function Install-Zip($label, $url) {
    $work = Join-Path $root ('tmp-' + [guid]::NewGuid().ToString('N'))
    $zip  = Join-Path $work 'pkg.zip'
    $out  = Join-Path $work 'x'
    New-Item -ItemType Directory -Force $out | Out-Null
    try {
        Write-Host "scarico $label..."
        Invoke-WebRequest -Uri $url -OutFile $zip -Headers @{ 'User-Agent' = 'AFO-Updater' } -TimeoutSec 300 -UseBasicParsing
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out)
        $folders = Get-ChildItem -Path $out -Directory
        if (-not $folders) { throw 'zip vuoto' }
        if (-not ($folders | Where-Object { Test-ForeverFolder $_.FullName })) {
            Write-Log "$label non supporta Forever, salto"
            return $false
        }
        New-Item -ItemType Directory -Force $backup | Out-Null
        $moved = 0
        foreach ($f in $folders) {
            $target = Join-Path $addons $f.Name
            # Copia di sviluppo (con repository git): non la tocchiamo.
            if (Test-Path (Join-Path $target '.git')) { Write-Log "$($f.Name) e' una copia di sviluppo, non la sostituisco"; continue }
            $moved++
            Swap-Folder $f.FullName $target
        }
        Write-Log "$label installato ($($folders.Name -join ', '))"
        return $true
    } finally {
        if (Test-Path $work) { Remove-Item $work -Recurse -Force }
    }
}

# --- CurseForge --------------------------------------------------------------
if (Test-Path $keyFile) {
    $cfHeaders = @{ 'x-api-key' = (Get-Content $keyFile -Raw).Trim(); 'Accept' = 'application/json' }
    foreach ($entry in $curse.GetEnumerator()) {
        $id = $entry.Key; $name = $entry.Value
        try {
            $files = (Invoke-RestMethod -Uri "https://api.curseforge.com/v1/mods/$id/files?gameVersionTypeId=$FOREVER_TYPE&pageSize=20" -Headers $cfHeaders -TimeoutSec 30).data
            $file = $files | Where-Object { $_.releaseType -eq 1 } | Sort-Object fileDate -Descending | Select-Object -First 1
            if (-not $file) { $file = $files | Sort-Object fileDate -Descending | Select-Object -First 1 }
            if (-not $file) { Write-Log "$name nessun file per Forever"; continue }
            $stateKey = "cf:$id"
            if ($known[$stateKey] -eq [string]$file.id) { Write-Log "$name aggiornato ($($file.fileName))"; continue }
            $url = $file.downloadUrl
            # Senza link l'autore non permette il download da app esterne: rispettiamo la scelta.
            if (-not $url) { Write-Log "$name non scaricabile da app esterne (scelta dell'autore), salto"; continue }
            if (Install-Zip "$name $($file.fileName)" $url) { $known[$stateKey] = [string]$file.id }
        } catch {
            Write-Log "$name errore: $($_.Exception.Message)"
        }
    }
}

# --- GitHub ------------------------------------------------------------------

foreach ($repo in $repos) {
    try {
        $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers $headers -TimeoutSec 30
        $tag = $rel.tag_name
        if ($known[$repo] -eq $tag) { Write-Log "$repo aggiornato ($tag)"; continue }

        $asset = $rel.assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
        if (-not $asset) { Write-Log "$repo $tag senza zip, salto"; continue }

        $work = Join-Path $root ('tmp-' + [guid]::NewGuid().ToString('N'))
        $zip  = Join-Path $work 'pkg.zip'
        $out  = Join-Path $work 'x'
        New-Item -ItemType Directory -Force $out | Out-Null
        Write-Host "scarico $repo $tag..."
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -Headers $headers -TimeoutSec 300 -UseBasicParsing
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out)

        $folders = Get-ChildItem -Path $out -Directory
        if (-not $folders) { throw 'zip vuoto' }
        # Installiamo solo se il pacchetto supporta Forever.
        $forever = $folders | Where-Object { Test-ForeverFolder $_.FullName }
        if (-not $forever) { Write-Log "$repo $tag non supporta Forever, salto"; Remove-Item $work -Recurse -Force; continue }

        New-Item -ItemType Directory -Force $backup | Out-Null
        $moved = 0
        foreach ($f in $folders) {
            $target = Join-Path $addons $f.Name
            # Copia di sviluppo (con repository git): non la tocchiamo.
            if (Test-Path (Join-Path $target '.git')) { Write-Log "$($f.Name) e' una copia di sviluppo, non la sostituisco"; continue }
            $moved++
            Swap-Folder $f.FullName $target
        }
        Remove-Item $work -Recurse -Force
        $known[$repo] = $tag
        if ($moved -gt 0) { Write-Log "$repo installato $tag ($($folders.Name -join ', '))" }
    } catch {
        Write-Log "$repo errore: $($_.Exception.Message)"
    }
}

$known | ConvertTo-Json | Set-Content $state -Encoding UTF8

# --- Aggiornatore che si aggiorna da solo --------------------------------------
# La lista degli add-on viaggia dentro All For One (_installa\update.ps1).
# Se la versione appena scaricata è diversa da questa, la copiamo al nostro
# posto e la lanciamo subito: così gli add-on aggiunti in una nuova versione
# di All For One si scaricano senza rifare il setup.
$self = $MyInvocation.MyCommand.Path
$fresh = Join-Path $addons 'AllForOne\_installa\update.ps1'
if (-not $Rilanciato -and (Test-Path $fresh) -and (Test-Path $self)) {
    $a = (Get-FileHash $fresh -Algorithm SHA256).Hash
    $b = (Get-FileHash $self -Algorithm SHA256).Hash
    if ($a -ne $b) {
        Copy-Item $fresh $self -Force
        Write-Log 'aggiornatore aggiornato dalla nuova versione di All For One: lo rilancio'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $self -Rilanciato
    }
}



