# Zeigt alle Termine an bestimmten Tagen mit allen Feldern (nur lesen, loescht nichts).
param([string[]]$Tage = @('2026-12-03', '2027-01-13'))
$api = 'https://familienkalender.scan-proxy.workers.dev'
$s = Read-Host 'Familien-Passwort (Login)' -AsSecureString
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
$snap = Invoke-RestMethod -Uri $api -Method Post -ContentType 'application/json' -Body (@{ op = 'pull'; pass = $pass } | ConvertTo-Json)
$mem = @{}; foreach ($m in $snap.members) { $mem[$m.id] = $m.name }
Write-Host ("Termine insgesamt: {0}" -f @($snap.events).Count)
foreach ($t in $Tage) {
  Write-Host ""
  Write-Host "=== $t ==="
  $hits = $snap.events | Where-Object {
    $_.start -eq $t -or ($_.end -and $_.start -le $t -and $_.end -ge $t) -or $_.repeat
  }
  foreach ($e in $hits) {
    if ($e.repeat -and $e.start -ne $t) { Write-Host ("  [Serie {0} ab {1}] '{2}' {3}" -f $e.repeat, $e.start, $e.title, $e.time); continue }
    $zeit = if ($e.createdAt) { [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$e.createdAt).LocalDateTime.ToString('dd.MM.yyyy HH:mm:ss') } else { '?' }
    $wer = if ($e.who) { $mem[$e.who] } else { 'Alle' }
    Write-Host ("  Titel='{0}' Uhrzeit='{1}' Wer={2} Art={3} Ort='{4}' src={5} wiederholt={6} Anlagen={7} id={8} angelegt={9}" -f $e.title, $e.time, $wer, $e.cat, $e.place, $e.src, $e.repeat, @($e.att).Count, $e.id, $zeit)
  }
}
