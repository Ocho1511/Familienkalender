# Sichert alle Termine, Personen und Kategorien als JSON-Datei (nur lesen, aendert nichts auf dem Server).
# Das Passwort wird nur lokal abgefragt und nicht gespeichert.
param([string]$Ordner = 'C:\wk\Familienkalender-Backups', [int]$Behalten = 60, [string]$Api = 'https://familienkalender.scan-proxy.workers.dev')
$api = $Api   # -Api <Adresse>: anderer Worker (z.B. der alte vor dem Umzug)

$s = Read-Host 'Familien-Passwort (Login)' -AsSecureString
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }

$body = [Text.Encoding]::UTF8.GetBytes((@{ op = 'pull'; pass = $pass } | ConvertTo-Json))
$raw = Invoke-WebRequest -Uri $api -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -UseBasicParsing
$text = [Text.Encoding]::UTF8.GetString($raw.RawContentStream.ToArray())
$snap = $text | ConvertFrom-Json

if (-not $snap.events) { Write-Host 'Keine Termine erhalten - nichts gesichert.'; return }

New-Item -ItemType Directory -Force -Path $Ordner | Out-Null
$datei = Join-Path $Ordner ('familienkalender_' + (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss') + '.json')
[IO.File]::WriteAllText($datei, $text, (New-Object Text.UTF8Encoding($false)))

Write-Host ("Gesichert: {0} Termine, {1} Personen" -f @($snap.events).Count, @($snap.members).Count)
Write-Host $datei

# Alte Sicherungen aufraeumen (neueste $Behalten bleiben)
Get-ChildItem $Ordner -Filter 'familienkalender_*.json' | Sort-Object LastWriteTime -Descending | Select-Object -Skip $Behalten | Remove-Item
