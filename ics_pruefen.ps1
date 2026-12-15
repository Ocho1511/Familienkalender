# Prueft einen Outlook-ICS-Link: wie viele Termine, welche CLASS-Markierungen (PUBLIC/PRIVATE/...) Outlook mitliefert.
# Nur lesen. Der Link wird nur lokal abgefragt und nicht gespeichert. Ausgegeben werden nur Zaehlungen und
# Termine, deren Titel dein Suchwort enthaelt.
param([string]$Suchwort = '')
$s = Read-Host 'ICS-Link (Eingabe unsichtbar)' -AsSecureString
$b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
try { $url = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
$url = $url.Trim() -replace '^webcal:', 'https:'
$r = Invoke-WebRequest -Uri $url -UseBasicParsing
$text = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
$lines = $text -replace "\r?\n[ \t]", '' -split "\r?\n"
$evs = @(); $cur = $null
foreach ($l in $lines) {
  if ($l -eq 'BEGIN:VEVENT') { $cur = @{}; continue }
  if ($l -eq 'END:VEVENT') { if ($cur) { $evs += , $cur }; $cur = $null; continue }
  if (-not $cur) { continue }
  $i = $l.IndexOf(':'); if ($i -lt 0) { continue }
  $k = ($l.Substring(0, $i) -split ';')[0].ToUpper()
  if (-not $cur.ContainsKey($k)) { $cur[$k] = $l.Substring($i + 1) }
}
Write-Host ("Termine im Link: {0}" -f $evs.Count)
Write-Host 'Markierungen (CLASS):'
$evs | Group-Object { if ($_['CLASS']) { $_['CLASS'] } else { '(keine)' } } | ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
Write-Host 'Kategorien (CATEGORIES):'
$kat = @{}
foreach ($e in $evs) { if ($e['CATEGORIES']) { foreach ($k in ($e['CATEGORIES'] -split ',')) { $k = $k.Trim(); if ($k) { if (-not $kat.ContainsKey($k)) { $kat[$k] = @() }; $kat[$k] += , $e } } } }
if (-not $kat.Count) { Write-Host '  (keine Termine mit Kategorie im Link)' }
foreach ($k in $kat.Keys) {
  Write-Host ("  {0}: {1}" -f $k, $kat[$k].Count)
  if ($kat[$k].Count -le 6) { $kat[$k] | ForEach-Object { Write-Host ("      {0}  '{1}'" -f $_['DTSTART'], $_['SUMMARY']) } }
}
$ohne = @($evs | Where-Object { $_['SUMMARY'] -match '(?i)^(private|privat)' }).Count
Write-Host ("Titel beginnt mit 'Private/Privat': {0}" -f $ohne)
if ($Suchwort) {
  Write-Host "Termine mit '$Suchwort' im Titel:"
  $evs | Where-Object { $_['SUMMARY'] -like "*$Suchwort*" } | ForEach-Object { Write-Host ("  {0}  CLASS={1}  '{2}'" -f $_['DTSTART'], $_['CLASS'], $_['SUMMARY']) }
}
