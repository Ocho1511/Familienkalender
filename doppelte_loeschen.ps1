# Loescht doppelte Termine (gleicher Titel + gleiches Startdatum). Je Gruppe bleibt einer: bevorzugt der mit Anlage, sonst der aelteste.
# Passwoerter werden nur lokal abgefragt und nicht gespeichert.
param([switch]$AuchAndereTitel)  # zusaetzlich: gleiches Datum + gleiche Uhrzeit + gleiche Person, auch bei anderem Titel
$api = 'https://familienkalender.scan-proxy.workers.dev'

function Get-Plain($label) {
  $s = Read-Host $label -AsSecureString
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}
function Call($body) {
  Invoke-RestMethod -Uri $api -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($body | ConvertTo-Json -Depth 5)))
}

$pass = Get-Plain 'Familien-Passwort (Login)'
$snap = Call @{ op = 'pull'; pass = $pass }

if ($AuchAndereTitel) {
  $groups = $snap.events | Where-Object { $_.time -and -not $_.repeat } | Group-Object { ($_.start + '|' + $_.time + '|' + $_.who) } | Where-Object { $_.Count -gt 1 }
} else {
  $groups = $snap.events | Group-Object { ($_.start + '|' + ([string]$_.title).Trim().ToLower()) } | Where-Object { $_.Count -gt 1 }
}
$del = @()
foreach ($g in $groups) {
  $sorted = $g.Group | Sort-Object @{ Expression = { if ($_.att -and $_.att.Count) { 0 } else { 1 } } }, @{ Expression = { [double]$_.createdAt } }
  $keep = $sorted | Select-Object -First 1
  $rest = $sorted | Select-Object -Skip 1
  Write-Host ("{0}  {1}  -> behalte 1, loesche {2}" -f $keep.start, $keep.title, @($rest).Count)
  foreach ($x in $sorted) {
    $zeit = [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$x.createdAt).LocalDateTime.ToString('dd.MM.yyyy HH:mm:ss')
    $mark = if ($x.id -eq $keep.id) { 'bleibt ' } else { 'loeschen' }
    Write-Host ("    {0}  {1}  '{2}'  {3}  angelegt {4}" -f $mark, $x.start, $x.title, $x.time, $zeit)
  }
  $del += $rest
}
if (-not $del.Count) { Write-Host 'Keine Doppelten gefunden.'; return }
$ans = Read-Host ("{0} Termine loeschen? (j/n)" -f $del.Count)
if ($ans -ne 'j') { Write-Host 'Abgebrochen, nichts geloescht.'; return }

$admin = Get-Plain 'Loeschkennwort (Admin)'
$n = 0
foreach ($e in $del) {
  $ok = $false
  for ($try = 1; $try -le 4 -and -not $ok; $try++) {
    try { [void](Call @{ op = 'del'; kind = 'event'; id = $e.id; pass = $pass; admin = $admin }); $ok = $true; $n++ }
    catch { Start-Sleep -Seconds (2 * $try) }   # Speicher erlaubt nur ca. 1 Schreibvorgang pro Sekunde
  }
  if (-not $ok) { Write-Host ("Fehler bei {0} - bitte das Skript spaeter noch einmal starten." -f $e.title); break }
  Start-Sleep -Milliseconds 1300
}
Write-Host "$n Termine geloescht."
