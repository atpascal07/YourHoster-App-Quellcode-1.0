# Push-Mitteilungen & Widgets (App 1.1)

## Was neu ist

- **Push-Mitteilungen** unter Konto → Push-Mitteilungen: Ein-/Ausschalter, Statusliste (App, Erlaubnis, Panel, Geräte) und **„Test-Mitteilung senden“**.
  - Kommt die Mitteilung, während die App offen ist, erscheint sie trotzdem als echte Mitteilung (nicht nur als Hinweis in der App).
  - Ist noch kein Gerät für Push eingerichtet, zeigt der Test-Button eine lokale Test-Mitteilung, damit man sieht, wie es aussieht.
- **Widget „Server-Status“** für den Home-Bildschirm: Status von bis zu 4 Servern (8 beim großen iPhone-Widget), Spieler, ungelesene Mitteilungen und die nächste Zahlung. Tippen auf einen Server öffnet ihn in der App.
- Neue Panel-Schnittstellen: `GET /api/v1/app/widget` und `GET /api/v1/app/push/status` (ab Panel 2.2.3).

## Android

### Push einschalten (einmalig, kostenlos)

1. https://console.firebase.google.com → **Projekt hinzufügen** (z. B. „Your Hoster“).
2. Im Projekt **Android-App hinzufügen**, Paketname `at.yourhoster.app`.
3. `google-services.json` herunterladen und nach `android/app/google-services.json` legen (wird **nicht** ins Git eingecheckt).
4. Firebase → Projekteinstellungen → **Dienstkonten** → „Neuen privaten Schlüssel generieren“. Die JSON-Datei im Admin Center unter Einstellungen → Integrationen → **„Firebase service account (Android app)“** komplett einfügen.
5. App neu bauen. Der Build merkt automatisch, dass Firebase da ist, und schaltet Push in der App frei.

Ohne `google-services.json` läuft die App normal, nur Push ist aus („Diese App-Version wurde ohne Firebase gebaut“).

### Widget

Einfach lange auf den Home-Bildschirm tippen → Widgets → Your Hoster → „Server-Status“. Es aktualisiert sich alle 30 Minuten, beim Öffnen der App und über den ↻-Knopf.

## iPhone

- **Push in der nativen App** braucht einen bezahlten Apple-Developer-Account (APNs-Schlüssel, Einstellungen → Integrationen → APNs). Ohne Account: Push über die **Web-App** (yourhoster.at in Safari → Teilen → „Zum Home-Bildschirm“ → Konto → Push-Mitteilungen). Darauf weist die App selbst hin.
- **Widget**: WidgetKit-Erweiterung `ios/App/YourHosterWidget`, ist schon im Xcode-Projekt eingetragen (Skript: `ruby ios/scripts/add-widget.rb`). App und Widget teilen sich die App Group `group.at.yourhoster.app`.
  - Das funktioniert nur in der **signierten nativen App** (TestFlight/App Store). In der unsignierten AltStore-Variante fehlen die Entitlements, das Widget zeigt dann „Öffne die App und melde dich an“.
  - In der Web-App vom Home-Bildschirm gibt es auf dem iPhone keine Widgets (Apple erlaubt das nicht).
  - Für TestFlight auf Codemagic: Im Apple-Account die App Group anlegen und für **beide** Bundle-IDs (`at.yourhoster.app`, `at.yourhoster.app.widget`) Profile mit dieser App Group erstellen.
