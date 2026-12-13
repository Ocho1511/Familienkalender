// Einstellungen dieses Kalenders. Fuer eine neue Familie nur diese Datei (und worker/wrangler.toml) anpassen,
// am einfachsten mit neue_familie.ps1. Hier stehen keine Passwoerter oder Schluessel.
self.FK_CONFIG = {
  api: 'https://familienkalender.scan-proxy.workers.dev',   // Adresse des Workers dieser Familie (seit 2026-12-13 im privaten Cloudflare-Konto)
  name: 'Familienkalender',                                // Titel in Kopfzeile, Login und Startbild
  shortName: 'Familie',                                    // Name unter dem Symbol auf dem Home-Bildschirm
  claim: 'Alle Termine der Familie Knecht',                // Zeile unter dem Namen im Startbild
  members: [                                               // Personen, die der Startbildschirm vor dem Laden zeigt
    { name: 'Mats', color: '#3f6fb5' },
    { name: 'Leni', color: '#c24f7b' },
    { name: 'Ira', color: '#d1603d' },
    { name: 'Thomas', color: '#2f6b57' }
  ],
  holidays: 'NRW'                                          // 'NRW' = Feiertage und Schulferien NRW anzeigen, '' = keine
};
