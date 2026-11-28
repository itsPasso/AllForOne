# All For One! - configurazione per WoW Forever
#
# Da lanciare con "Configura All For One.cmd" (doppio click). Fa tutto da
# solo, sul PC di chi lo usa:
#   1. trova la cartella di WoW Forever (questa cartella sta dentro
#      _forever_\Interface\AddOns\AllForOne\_installa);
#   2. installa l'aggiornatore in _forever_\AFO-Updater;
#   3. chiede la chiave API di CurseForge (gratuita, personale) e la prova;
#   4. crea l'operazione pianificata che aggiorna gli add-on all'accesso a
#      Windows e ogni giorno alle 18;
#   5. scarica subito Questie, BugSack, Pawn ecc. nelle versioni per Forever.
# Non servono permessi di amministratore. Si può rilanciare quando si vuole
# (per cambiare chiave o rifare l'operazione pianificata).

$ErrorActionPreference = 'Stop'
$TaskName = 'All For One - aggiorna add-on'

function Title($t) { Write-Host ''; Write-Host "== $t ==" -ForegroundColor Magenta }
function Ok($t) { Write-Host "  OK  $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  !!  $t" -ForegroundColor Yellow }
function Fail($t) {
    Write-Host "  XX  $t" -ForegroundColor Red
    Write-Host ''
    Read-Host 'Premi Invio per chiudere'
    exit 1
}

Clear-Host
Write-Host 'All For One!  -  configurazione' -ForegroundColor Magenta
Write-Host 'Installa l aggiornatore automatico degli add-on per WoW Forever.'

# --- 1. Cartella di WoW Forever ---------------------------------------------
Title 'Cartella di WoW Forever'
$here    = Split-Path -Parent $MyInvocation.MyCommand.Path      # ...\AllForOne\_installa
$addon   = Split-Path -Parent $here                             # ...\AddOns\AllForOne
$addons  = Split-Path -Parent $addon                            # ...\Interface\AddOns
$forever = Split-Path -Parent (Split-Path -Parent $addons)      # ...\_forever_

if ((Split-Path -Leaf $addons) -ne 'AddOns' -or -not (Test-Path (Join-Path $forever 'Interface'))) {
    Fail "La cartella AllForOne deve stare in  _forever_\Interface\AddOns\AllForOne  (ora e' in $addon)."
}
if (-not (Test-Path (Join-Path $forever 'Wow.exe'))) {
    Warn "Non trovo Wow.exe in $forever. Continuo lo stesso: controlla che sia la cartella di WoW Forever."
} else {
    Ok $forever
}

# --- 2. Aggiornatore ---------------------------------------------------------
Title 'Aggiornatore'
$upd = Join-Path $forever 'AFO-Updater'
New-Item -ItemType Directory -Force $upd | Out-Null
Copy-Item (Join-Path $here 'update.ps1') (Join-Path $upd 'update.ps1') -Force
Ok "installato in $upd"

# --- 3. Chiave CurseForge ----------------------------------------------------
Title 'Chiave API di CurseForge'
$keyFile = Join-Path $upd 'curseforge.key'

function Test-Key($key) {
    try {
        $h = @{ 'x-api-key' = $key; 'Accept' = 'application/json' }
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $r = Invoke-RestMethod -Uri 'https://api.curseforge.com/v1/games/1' -Headers $h -TimeoutSec 20
        return [bool]$r.data
    } catch { return $false }
}

$key = $null
if (Test-Path $keyFile) {
    $old = (Get-Content $keyFile -Raw).Trim()
    if ($old -and (Test-Key $old)) {
        $keep = Read-Host 'Hai gia una chiave che funziona. La tengo? (S/n)'
        if ($keep -notmatch '^[nN]') { $key = $old; Ok 'chiave esistente tenuta' }
    }
}
while (-not $key) {
    Write-Host ''
    Write-Host '  Serve una chiave API di CurseForge (gratis, ognuno usa la sua):' -ForegroundColor Gray
    Write-Host '    1. apri  https://console.curseforge.com/  e accedi (o registrati)' -ForegroundColor Gray
    Write-Host '    2. vai su  API Keys  e copia la chiave' -ForegroundColor Gray
    Write-Host '    3. incollala qui sotto (tasto destro nella finestra = incolla)' -ForegroundColor Gray
    $open = Read-Host 'Apro la pagina nel browser? (S/n)'
    if ($open -notmatch '^[nN]') { Start-Process 'https://console.curseforge.com/' }
    $typed = (Read-Host 'Chiave').Trim()
    if (-not $typed) { Warn 'nessuna chiave inserita'; continue }
    Write-Host '  provo la chiave...' -ForegroundColor Gray
    if (Test-Key $typed) {
        $key = $typed
        Ok 'la chiave funziona'
    } else {
        Warn 'CurseForge non accetta questa chiave: ricontrolla e riprova.'
    }
}
Set-Content -Path $keyFile -Value $key -Encoding ASCII -NoNewline
Ok "salvata in $keyFile (resta solo su questo PC)"

# --- 4. Operazione pianificata ----------------------------------------------
Title 'Aggiornamento automatico'
$updScript = Join-Path $upd 'update.ps1'
$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument ('-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $updScript)
$user = "$env:USERDOMAIN\$env:USERNAME"
$triggers = @(
    (New-ScheduledTaskTrigger -AtLogOn -User $user),
    (New-ScheduledTaskTrigger -Daily -At '18:00')
)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
try {
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $triggers -Settings $settings `
        -Description 'Aggiorna gli add-on di WoW Forever usati da All For One' -Force | Out-Null
    Ok 'gli add-on si aggiornano da soli all accesso a Windows e ogni giorno alle 18'
} catch {
    Warn "non riesco a creare l operazione pianificata: $($_.Exception.Message)"
    Warn "puoi aggiornare a mano rilanciando: $updScript"
}

# --- 5. Primo aggiornamento --------------------------------------------------
Title 'Scarico gli add-on (Questie, BugSack, Pawn ...)'
try {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $updScript
} catch {
    Warn "il primo aggiornamento ha dato un errore: $($_.Exception.Message)"
}

Title 'Fatto'
Write-Host '  1. Chiudi WoW Forever se e'' aperto e riaprilo.' -ForegroundColor Gray
Write-Host '  2. Nella lista AddOns (schermata dei personaggi) controlla che' -ForegroundColor Gray
Write-Host '     All For One, Questie e gli altri siano attivi.' -ForegroundColor Gray
Write-Host '  3. In gioco: /afo per i comandi, /afo opzioni per le impostazioni,' -ForegroundColor Gray
Write-Host '     /afo versione a  o  /afo versione b  (poi /reload) per cambiare stile.' -ForegroundColor Gray
Write-Host ''
Read-Host 'Premi Invio per chiudere'
