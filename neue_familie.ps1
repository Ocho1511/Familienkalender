# Legt einen eigenen Familienkalender fuer eine andere Familie an: eigener Ordner, eigener Worker mit eigenem Speicher,
# eigene Passwoerter, eigene GitHub-Pages-Seite. Die Daten der Familien bleiben getrennt.
#
# Beispiel:
#   powershell -ExecutionPolicy Bypass -File C:\wk\Familienkalender\neue_familie.ps1 -Name "Familie Mueller" -Slug mueller -Personen "Anna,Ben,Clara"
#
# Voraussetzungen: Node.js (npx), Git, GitHub CLI (gh, angemeldet) und ein Cloudflare-Login (npx wrangler login).
# Passwoerter tippst du selbst ein (wrangler fragt verdeckt). Sie werden nirgends gespeichert.
param(
  [Parameter(Mandatory = $true)][string]$Name,            # z.B. "Familie Mueller" (Titel der App)
  [Parameter(Mandatory = $true)][string]$Slug,            # kurz, klein, nur Buchstaben/Ziffern/Bindestrich, z.B. mueller
  [Parameter(Mandatory = $true)][string]$Personen,        # Namen mit Komma, z.B. "Anna,Ben,Clara"
  [string]$Kurzname = '',                                  # Name unter dem Symbol (Standard: Teil des Namens, max. 12 Zeichen)
  [string]$Claim = '',                                     # Zeile im Startbild (Standard: "Alle Termine der <Name>")
  [ValidateSet('NRW', 'keine')][string]$Feiertage = 'keine',
  [string]$Ziel = '',                                      # Zielordner (Standard: C:\wk\Familienkalender-<Slug>)
  [switch]$Testlauf,                                       # fuer Tests: Passwoerter werden zufaellig gesetzt und nirgends gezeigt (niemand kann sich anmelden)
  [switch]$NurDateien                                      # nur Ordner und config.js erzeugen, nichts bei Cloudflare/GitHub anlegen (zum Ausprobieren)
)
$ErrorActionPreference = 'Continue'   # wrangler/git schreiben Hinweise nach stderr; Fehler pruefen wir selbst
$quelle = Split-Path -Parent $MyInvocation.MyCommand.Path
if ($Slug -notmatch '^[a-z0-9][a-z0-9-]{1,30}$') { throw 'Slug: nur kleine Buchstaben, Ziffern und Bindestrich (2-31 Zeichen).' }
if (-not $Ziel) { $Ziel = "C:\wk\Familienkalender-$Slug" }
if (Test-Path $Ziel) { throw "Der Ordner $Ziel gibt es schon. Anderen Slug waehlen oder Ordner entfernen." }
if (-not $Kurzname) { $Kurzname = ($Name -replace '^Familie\s+', ''); if ($Kurzname.Length -gt 12) { $Kurzname = $Kurzname.Substring(0, 12) } }
if (-not $Claim) { $Claim = "Alle Termine der $Name" }
$namen = @($Personen.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if (-not $namen.Count) { throw 'Mindestens eine Person angeben.' }
$farben = @('#3f6fb5', '#c24f7b', '#d1603d', '#2f6b57', '#8a5bb0', '#c7952c', '#4a9aa5', '#7a8a2c')

$ghUser = if ($NurDateien) { 'beispiel' } else { (& gh api user --jq .login) }
if (-not $ghUser) { throw 'GitHub CLI nicht angemeldet (gh auth login).' }
$ghUser = $ghUser.Trim()
$repo = "Familienkalender-$Slug"
$ghHost = $ghUser.ToLower()   # Hostnamen sind klein, der Browser sendet sie klein (ALLOWED_ORIGINS muss exakt passen)
$seite = "https://$ghHost.github.io/$repo/"
$workerName = "familienkalender-$Slug"

Write-Host ''
Write-Host "Neuer Kalender: $Name"
Write-Host "  Personen : $($namen -join ', ')"
Write-Host "  Ordner   : $Ziel"
Write-Host "  Worker   : $workerName (Cloudflare, eigener Speicher)"
Write-Host "  Seite    : $seite (GitHub-Repo $ghUser/$repo, oeffentlich)"
Write-Host '  Nicht dabei: KI-Scan, E-Mail, WhatsApp (jede Familie kann sie spaeter mit eigenen Schluesseln einrichten).'
if ($NurDateien) { Write-Host '  (Nur Dateien: nichts wird bei Cloudflare oder GitHub angelegt.)' }
if ((Read-Host 'Anlegen? (j/n)') -ne 'j') { Write-Host 'Abgebrochen.'; return }

function Write-Utf8($pfad, $text) { [IO.File]::WriteAllText($pfad, $text, (New-Object Text.UTF8Encoding($false))) }
function Js($s) { ConvertTo-Json -InputObject ([string]$s) -Compress }

# 1. Dateien kopieren
New-Item -ItemType Directory -Path $Ziel, "$Ziel\worker" | Out-Null
foreach ($f in 'index.html', 'sw.js', 'manifest.webmanifest', 'config.js', 'README.md', '.gitignore') { Copy-Item "$quelle\$f" "$Ziel\$f" }
Copy-Item "$quelle\icons" "$Ziel\icons" -Recurse
foreach ($f in 'worker.js', 'package.json', 'package-lock.json') { Copy-Item "$quelle\worker\$f" "$Ziel\worker\$f" }
foreach ($f in 'backup.ps1', 'wiederherstellen.ps1') { Copy-Item "$quelle\$f" "$Ziel\$f" }

# Startbilder der iPhones enthalten den Namen "Familie Knecht": weglassen, die Seite zeigt ihr eigenes Startbild
$html = [IO.File]::ReadAllText("$Ziel\index.html", [Text.Encoding]::UTF8)
$html = [regex]::Replace($html, '<link rel="apple-touch-startup-image"[^>]*>\r?\n', '')
Write-Utf8 "$Ziel\index.html" $html

# 2. Worker: Speicher anlegen, Schluessel erzeugen
$api = 'https://' + $workerName + '.example.workers.dev'
if (-not $NurDateien) {
Push-Location "$Ziel\worker"
try {
  & npm install --silent 2>&1 | Out-Null
  Write-Host 'Cloudflare-Speicher wird angelegt ...'
  $kvOut = (& npx --yes wrangler kv namespace create "fk-$Slug" 2>&1 | Out-String)
  $m = [regex]::Match($kvOut, '[0-9a-f]{32}')
  if (-not $m.Success) { Write-Host $kvOut; throw 'Speicher-ID nicht gefunden (ist wrangler angemeldet: npx wrangler login?).' }
  $kvId = $m.Value

  $nodeJs = "const c=require('crypto');const k=c.generateKeyPairSync('ec',{namedCurve:'P-256'});const j=k.privateKey.export({format:'jwk'});" +
    "const pub=Buffer.concat([Buffer.from([4]),Buffer.from(j.x,'base64url'),Buffer.from(j.y,'base64url')]).toString('base64url');" +
    "console.log(JSON.stringify({pub:pub,priv:JSON.stringify(j)}))"
  $vapid = (& node -e $nodeJs) | ConvertFrom-Json
  $icsToken = -join ((48..57) + (97..122) | Get-Random -Count 32 | ForEach-Object { [char]$_ })

  $toml = @(
    "name = `"$workerName`"",
    'main = "worker.js"',
    'compatibility_date = "2026-01-01"',
    '',
    '[[kv_namespaces]]',
    'binding = "KV"',
    "id = `"$kvId`"",
    '',
    '[triggers]',
    'crons = ["*/5 * * * *"]',
    '',
    '[vars]',
    "ALLOWED_ORIGINS = `"https://$ghHost.github.io`"",
    "SITE_URL = `"$seite`"",
    "MAIL_NAME = $(Js $Name)",
    "VAPID_PUBLIC = `"$($vapid.pub)`"",
    'WA_TEMPLATE = "termin_erinnerung"',
    'WA_LANG = "de"',
    ''
  ) -join "`n"
  Write-Utf8 "$Ziel\worker\wrangler.toml" $toml

  Write-Host 'Worker wird bereitgestellt ...'
  $dep = (& npx --yes wrangler deploy 2>&1 | Out-String)
  $u = [regex]::Match($dep, 'https://[a-z0-9.-]+\.workers\.dev')
  if (-not $u.Success) { Write-Host $dep; throw 'Worker-Adresse nicht gefunden.' }
  $api = $u.Value

  Write-Host 'Schluessel werden eingetragen ...'
  $vapid.priv | & npx --yes wrangler secret put VAPID_PRIVATE | Out-Null
  $icsToken | & npx --yes wrangler secret put ICS_TOKEN | Out-Null
  if ($Testlauf) {
    foreach ($sn in 'FAMILY_PASSWORD', 'ADMIN_PASSWORD') { (-join ((48..57) + (97..122) | Get-Random -Count 40 | ForEach-Object { [char]$_ })) | & npx --yes wrangler secret put $sn | Out-Null }
  } else {
  Write-Host ''
  Write-Host 'Jetzt die Passwoerter fuer diese Familie (Eingabe wird nicht angezeigt):'
  Write-Host '  FAMILY_PASSWORD = Passwort, mit dem die Familie den Kalender oeffnet'
  & npx --yes wrangler secret put FAMILY_PASSWORD
  Write-Host '  ADMIN_PASSWORD = zusaetzliches Passwort zum Loeschen (muss ein anderes sein)'
  & npx --yes wrangler secret put ADMIN_PASSWORD
  }
} finally { Pop-Location }
}

# 3. Seite konfigurieren
$mem = @(); for ($i = 0; $i -lt $namen.Count; $i++) { $mem += ("    { name: " + (Js $namen[$i]) + ", color: '" + $farben[$i % $farben.Count] + "' }") }
$cfg = @(
  '// Einstellungen dieses Kalenders (erzeugt von neue_familie.ps1). Keine Passwoerter oder Schluessel.',
  'self.FK_CONFIG = {',
  "  api: $(Js $api),",
  "  name: $(Js $Name),",
  "  shortName: $(Js $Kurzname),",
  "  claim: $(Js $Claim),",
  '  members: [',
  ($mem -join ",`n"),
  '  ],',
  "  holidays: $(if ($Feiertage -eq 'NRW') { "'NRW'" } else { "''" })",
  '};',
  ''
) -join "`n"
Write-Utf8 "$Ziel\config.js" $cfg
$mf = [IO.File]::ReadAllText("$Ziel\manifest.webmanifest", [Text.Encoding]::UTF8) | ConvertFrom-Json
$mf.name = $Name; $mf.short_name = $Kurzname
foreach ($f in 'backup.ps1', 'wiederherstellen.ps1') {  # Sicherungs-Skripte auf den Worker dieser Familie zeigen lassen
  $t = [IO.File]::ReadAllText("$Ziel\$f", [Text.Encoding]::UTF8)
  Write-Utf8 "$Ziel\$f" ($t -replace '\$api = ''[^'']*''', ('$api = ''' + $api + ''''))
}
Write-Utf8 "$Ziel\manifest.webmanifest" ($mf | ConvertTo-Json -Depth 6)
Write-Utf8 "$Ziel\README.md" ("# $Name`n`nGemeinsamer Familienkalender. Seite: $seite`n`n- Speicher: Cloudflare Worker $workerName (Ordner worker)`n- Einstellungen: config.js und worker/wrangler.toml`n- Sicherung: backup.ps1, Wiederherstellung: wiederherstellen.ps1 (Adresse in den Skripten vorher auf $api aendern)`n")

# 4. GitHub: Repo anlegen, hochladen, Pages einschalten
if ($NurDateien) { Write-Host "Dateien liegen in $Ziel (Worker-Adresse dort ist ein Platzhalter)."; return }
Push-Location $Ziel
try {
  $mail = (& git -C $quelle config user.email); $nm = (& git -C $quelle config user.name)
  & git init -q -b main
  if ($mail) { & git config user.email $mail }; if ($nm) { & git config user.name $nm }
  & git add -A
  & git commit -q -m "Familienkalender fuer $Name"
  & gh repo create "$ghUser/$repo" --public --source . --push | Out-Null
  & gh api -X POST "repos/$ghUser/$repo/pages" -f 'source[branch]=main' -f 'source[path]=/' | Out-Null
} finally { Pop-Location }

Write-Host ''
Write-Host 'Fertig.'
Write-Host "  Seite    : $seite   (GitHub Pages braucht 1-2 Minuten bis sie online ist)"
Write-Host "  Worker   : $api"
Write-Host "  Ordner   : $Ziel"
Write-Host 'Weitergeben: Adresse der Seite + Familien-Passwort. Auf dem iPhone in Safari oeffnen, Teilen, Zum Home-Bildschirm.'
Write-Host 'Das Admin-Passwort (Loeschen) behaelt, wer den Kalender verwaltet.'
