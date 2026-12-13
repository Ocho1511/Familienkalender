# Spielt eine Sicherung (backup.ps1) zurueck. Standard: legt nur fehlende Personen/Termine wieder an, nichts wird geloescht oder ueberschrieben.
# -Ueberschreiben: zusaetzlich Termine, die sich seit der Sicherung geaendert haben, auf den Stand der Sicherung zuruecksetzen (+ Kategorien).
# Ohne -Datei wird die neueste Sicherung aus dem Backup-Ordner genommen. Passwort nur lokal, wird nicht gespeichert.
# Hinweis: Anlagen (Fotos/PDFs) sind nicht in der Sicherung. Wiederhergestellte Termine haben keine Anlagen mehr; bestehende behalten ihre.
param([string]$Datei, [string]$Ordner = 'C:\wk\Familienkalender-Backups', [switch]$Ueberschreiben, [string]$Api = 'https://familienkalender.scan-proxy.workers.dev')
$api = $Api   # -Api <Adresse>: anderer Worker (z.B. nach einem Umzug)

if (-not $Datei) {
  $f = Get-ChildItem $Ordner -Filter 'familienkalender_*.json' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $f) { Write-Host "Keine Sicherung in $Ordner gefunden."; return }
  $Datei = $f.FullName
}
Write-Host "Sicherung: $Datei"
$bak = [IO.File]::ReadAllText($Datei, [Text.Encoding]::UTF8) | ConvertFrom-Json
if (-not $bak.events) { Write-Host 'Die Sicherung enthaelt keine Termine - Abbruch.'; return }

$s = Read-Host 'Familien-Passwort (Login)' -AsSecureString
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }

function Call($body) {
  $body.pass = $pass
  Invoke-RestMethod -Uri $api -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 8 -Compress)))
}
function Norm($e) {  # fuer den Vergleich: ohne serverseitige Felder
  $c = $e | ConvertTo-Json -Depth 8 -Compress | ConvertFrom-Json
  foreach ($p in 'att', 'src') { if ($c.PSObject.Properties[$p]) { $c.PSObject.Properties.Remove($p) } }
  $c | ConvertTo-Json -Depth 8 -Compress
}

$cur = Call @{ op = 'pull' }
$curM = @{}; foreach ($m in $cur.members) { $curM[$m.id] = $m }
$curE = @{}; foreach ($e in $cur.events) { $curE[$e.id] = $e }

$todo = @()
foreach ($m in $bak.members) { if (-not $curM.ContainsKey($m.id)) { $todo += @{ kind = 'member'; item = $m; text = "Person   : $($m.name)  (fehlt)" } } }
foreach ($e in $bak.events) {
  if (-not $curE.ContainsKey($e.id)) { $todo += @{ kind = 'event'; item = $e; text = "Termin   : $($e.start) $($e.time) '$($e.title)'  (fehlt)" } }
  elseif ($Ueberschreiben -and (Norm $e) -ne (Norm $curE[$e.id])) { $todo += @{ kind = 'event'; item = $e; text = "Termin   : $($e.start) $($e.time) '$($e.title)'  (geaendert -> Stand der Sicherung)" } }
}
$catsDiff = $Ueberschreiben -and $bak.cats -and (($bak.cats | ConvertTo-Json -Depth 5 -Compress) -ne ($cur.cats | ConvertTo-Json -Depth 5 -Compress))

Write-Host ("Aktuell auf dem Server: {0} Termine, {1} Personen. Sicherung: {2} Termine, {3} Personen." -f @($cur.events).Count, @($cur.members).Count, @($bak.events).Count, @($bak.members).Count)
$todo | ForEach-Object { Write-Host ("  " + $_.text) }
if ($catsDiff) { Write-Host '  Kategorien: werden auf den Stand der Sicherung gesetzt' }
if (-not $todo.Count -and -not $catsDiff) { Write-Host 'Nichts wiederherzustellen - alles ist schon vorhanden.'; return }
if ((Read-Host ("{0} Eintraege wiederherstellen? (j/n)" -f ($todo.Count + [int]$catsDiff))) -ne 'j') { Write-Host 'Abgebrochen, nichts veraendert.'; return }

function Send($body) {
  for ($try = 1; $try -le 4; $try++) {
    try { [void](Call $body); Start-Sleep -Milliseconds 1300; return $true }
    catch { Start-Sleep -Seconds (2 * $try) }   # Speicher erlaubt nur ca. 1 Schreibvorgang pro Sekunde
  }
  $false
}
$n = 0
# Personen zuerst, damit Termine auf sie verweisen koennen
foreach ($t in ($todo | Sort-Object { if ($_.kind -eq 'member') { 0 } else { 1 } })) {
  if (Send @{ op = 'put'; kind = $t.kind; item = $t.item }) { $n++ }
  else { Write-Host ("Fehler bei: " + $t.text + " - Skript spaeter noch einmal starten."); break }
}
if ($catsDiff) { if (Send @{ op = 'cats_put'; cats = $bak.cats }) { $n++ } else { Write-Host 'Fehler bei den Kategorien.' } }
Write-Host "$n Eintraege wiederhergestellt."
