# Kalender fuer eine weitere Familie

Jede Familie bekommt ihre eigene Kopie: eigener Worker mit eigenem Speicher (Cloudflare KV), eigene Passwoerter,
eigene GitHub-Pages-Seite. Die Termine der Familien sind komplett getrennt.

## Anlegen

Voraussetzungen: Node.js, Git, GitHub CLI (`gh auth login`) und `npx wrangler login` (Cloudflare).

```
powershell -ExecutionPolicy Bypass -File C:\wk\Familienkalender\neue_familie.ps1 -Name "Familie Mueller" -Slug mueller -Personen "Anna,Ben,Clara"
```

Optionen: `-Kurzname` (Name unter dem Symbol), `-Claim` (Zeile im Startbild), `-Feiertage NRW` (Standard: keine),
`-Ziel` (Ordner), `-NurDateien` (nur ausprobieren: erzeugt Ordner und config.js, legt nichts bei Cloudflare/GitHub an).

Das Skript legt an: Ordner `C:\wk\Familienkalender-<slug>`, Cloudflare-Speicher und Worker `familienkalender-<slug>`,
eigene Push-Schluessel, GitHub-Repo `Familienkalender-<slug>` mit Pages. Die beiden Passwoerter tippst du selbst ein
(Familien-Passwort zum Oeffnen, Admin-Passwort zum Loeschen).

Danach der Familie die Seitenadresse und das Familien-Passwort geben. Auf dem iPhone in Safari oeffnen,
Teilen, Zum Home-Bildschirm.

## Was eine neue Familie bekommt und was nicht

- Dabei: Kalender, Personen, Anlagen, Erinnerungen per Push (auf dem iPhone nur aus der Home-Bildschirm-App).
- Nicht dabei, weil es Konten und Kosten des Betreibers braucht: KI-Scan, E-Mail (Brevo), WhatsApp, SMS.
  Die Familie kann sie spaeter mit eigenen Schluesseln einrichten, siehe `AI_SETUP.md`, `NOTIFY_SETUP.md`,
  `WHATSAPP_SETUP.md` (Secrets im Ordner `worker` der Familie; fuer den KI-Scan `ANTHROPIC_API_KEY`).
- Feiertage und Schulferien gibt es nur fuer NRW (`-Feiertage NRW`), sonst bleiben sie aus.

## Was fest in config.js und wrangler.toml steht

`config.js`: Adresse des Workers, Name, Kurzname, Spruch, Personen fuer das Startbild, Feiertage.
`worker/wrangler.toml`: Speicher-ID, erlaubte Seite (`ALLOWED_ORIGINS`), Seitenadresse (`SITE_URL`),
Absendername der E-Mails (`MAIL_NAME`), optional `AI_PROXY`. Passwoerter und Schluessel stehen dort nie.

## Updates

Verbesserungen an der App gelten nicht automatisch fuer die Kopien. Dateien `index.html`, `sw.js`,
`worker/worker.js` in den Ordner der Familie kopieren (`config.js`, `manifest.webmanifest` und
`wrangler.toml` nicht ueberschreiben), dann dort `git commit`/`git push` und im Ordner `worker` `npx wrangler deploy`.

## Hinweise

- Das GitHub-Repo ist oeffentlich (kostenloses Pages). Es enthaelt nur Namen und Farben aus `config.js`, keine Termine.
- `backup.ps1` und `wiederherstellen.ps1` werden in die Kopie mit der Worker-Adresse der Familie gelegt.
- Auf einer Seite von `<name>.github.io` teilen sich alle Repos den Browser-Speicher. Betrifft nur Geraete,
  auf denen mehrere dieser Kalender geoeffnet werden (z. B. zum Testen).
