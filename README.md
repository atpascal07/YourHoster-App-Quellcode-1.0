# Your Hoster App

Die offizielle App für den **Your Hoster**-Gameserver-Panel — als Android-App, iPhone-App (AltStore/TestFlight) und im Browser. Kunden verwalten damit ihre Server: starten und stoppen, Live-Konsole, Backups, Spieler, Support-Tickets, Finanzen und vieles mehr.

Die App spricht dabei **unverändert** mit dem bestehenden Panel-API unter `https://yourhoster.at/api/v1/app` — für den Betrieb des Panels ist nichts zu ändern.

## Funktionen

- **Übersicht** — Status aller Server, offene Hinweise, nächste Zahlung, Neuigkeiten
- **Dienste & Server-Detail** — Start/Stopp/Neustart, Serveradresse, Live-Metriken (CPU, RAM, Speicher, Laufzeit, Traffic), Spieler online, Verlaufsdiagramme
- **Live-Konsole** — Konsolenausgabe in Echtzeit per WebSocket, Befehle senden
- **Backups & Datenbanken** — erstellen, herunterladen, wiederherstellen, sperren; Datenbanken mit Kopier-Feldern
- **Spieler-Verwaltung** — Whititelist, Operatoren, Kick/Ban (Minecraft)
- **Zeitpläne** — Auto-Neustart, Auto-Backup, Befehle nach Zeitplan
- **Startparameter & Minecraft-Einstellungen** — Versionswechsel, MotD, Schwierigkeit, PvP …
- **Mods & Modpacks** — Suche (Modrinth/CurseForge) und Installation mit einem Tipp
- **Öffentliche Serverseite** — Slug, Beschreibung, Tags, Status-Widget, Vote-Zähler
- **Support** — Tickets erstellen, antworten, bewerten
- **Finanzen** — Abos verwalten, Paket wechseln, kündigen/einfrieren, Rechnungen, Guthaben (PayPal, Gutscheine, Freunde einladen)
- **Konto** — Profil, Rechnungsadresse, Zwei-Faktor/Passkeys, API-Tokens, Geräte, Push-Mitteilungen mit Test-Knopf
- **Widgets** — „Server-Status“ für den Home-Bildschirm (Android, iPhone), siehe [docs/push-und-widgets.md](docs/push-und-widgets.md)
- **Team-Modus** (Staff) — Ticket-Queue mit KI-Antwortvorschlag, Server-Suche mit Power-Steuerung, Node-Monitoring
- **Hilfe-Center, Changelog, Ideen-Board**

## Technik

| Baustein | Was |
|---|---|
| **Ionic 9** | UI-Komponenten als Web Components (`ion-*`), Theme über CSS-Variablen |
| **Capacitor 9** | Native Hülle für Android/iOS, Plugins (Push, Clipboard, Haptics, Preferences …) |
| **Plain JavaScript** | Eine Datei `www/app.js` (kein Framework, kein Bundler, **kein Build-Schritt**) |
| **Lucide + Ionicons** | Icons über `www/icons.js` bzw. das vendorte Ionic-Runtime |

Wichtig: Die App hat **keinen Kompilierschritt**. `www/` ist das lauffähige Ergebnis — Änderungen in `app.js`/`app.css` sind direkt wirksam (nach `npx cap sync`, s.u.).

### Projektstruktur

```
www/                  Die App (webDir von Capacitor)
  index.html          Einstieg: ion-App-Shell, CSP, Loader
  app.js              Alle Screens, Navigation, API-Client
  app.css             Dark-Theme (Ionic-Variablen, Marke Your Hoster)
  icons.js            Lucide-Icons
  qrcode.js           QR-Codes (z. B. 2FA-Setup)
  config.js           Build-Flags (window.YH_FCM für Push)
  ionic/              Vendorter Ionic-Core-9.1.1-Runtime (ionic.esm.js, Chunks, ionic.bundle.css, SVGs)
  fonts/, logo.png
android/              Android-Projekt (Android Studio)
ios/                  iOS-Projekt (Xcode/Codemagic)
test/                 Puppeteer-Tests (e2e.mjs, run.mjs)
capacitor.config.json App-ID at.yourhoster.app, webDir www
```

## Entwicklung

Voraussetzung: Node.js ≥ 20.

```bash
npm ci                # Abhängigkeiten installieren
npx cap sync          # www/ in die Android-/iOS-Hülle kopieren
```

**Ohne App-Shell im Browser testen** — irgendein statischer Server auf `www/`:

```bash
npx serve www         # oder: python3 -m http.server -d www 8080
```

**Auf dem Gerät:**

- **Android:** Ordner `android/` in Android Studio öffnen → ▶ (Details: [ANDROID-STUDIO.md](ANDROID-STUDIO.md))
- **iOS:** Mac mit Xcode oder Cloud-Build, siehe unten

Nach Änderungen an `www/` immer einmal `npx cap sync` ausführen.

## Tests

```bash
npm install --no-save puppeteer-core @sparticuz/chromium   # einmalig
node test/e2e.mjs      # End-to-End: statischer Server + gemocktes Panel-API,
                       # läuft alle Hauptscreens durch, Screenshots in test/shots/
node test/run.mjs <page.html> [shot.png] [--click sel] ...  # einzelne Seite laden
```

Der E2E-Test mockt das komplette Panel-API — er braucht keine Verbindung zu `yourhoster.at` und ist grün, wenn keine Console-Fehler auftreten (Exit-Code 0).

## Bauen & Release

| Ziel | Weg |
|---|---|
| **Android (lokal)** | Android Studio → signierte APK/AAB, siehe [ANDROID-STUDIO.md](ANDROID-STUDIO.md) |
| **iOS AltStore (.ipa)** | GitHub Action *„iOS AltStore“* manuell starten → Artifact `YourHoster.ipa` (kein Apple-Account nötig) |
| **iOS TestFlight** | Codemagic-Workflow `ios-release` (braucht Apple-Developer-Account, Ablauf in [codemagic.yaml](codemagic.yaml)) |

Push-Mitteilungen auf Android brauchen `google-services.json`; wenn vorhanden, setzt der Build `window.YH_FCM = true` in `www/config.js`.

## API & Sicherheit

- Basis-URL: `https://yourhoster.at/api/v1/app` — Endpoints u. a. `/login`, `/overview`, `/servers`, `/tickets`, `/billing`, `/wallet`, `/handoff`, WebSocket für die Konsole. **Das Panel bleibt unverändert.**
- Die Content-Security-Policy in `www/index.html` erlaubt Scripts nur von `'self'` und Verbindungen ausschließlich zu `'self'`, `https://yourhoster.at` und `wss:`.
- Auth per Bearer-Token (gespeichert über `@capacitor/preferences`).

## Weitere Docs

- [ANDROID-STUDIO.md](ANDROID-STUDIO.md) — Android-Build, Signierung für den Play Store
- [codemagic.yaml](codemagic.yaml) — iOS-Cloud-Builds (AltStore & TestFlight)
- [.github/workflows/ios-altstore.yml](.github/workflows/ios-altstore.yml) — unsignierte .ipa per GitHub Actions
