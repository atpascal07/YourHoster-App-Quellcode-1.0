# Release (Phase 8)

Stand: Phase 8 · App-ID **`at.yourhoster.app`** · Version **1.0.0+11** (pubspec.yaml).

## Automatisiert (CI)

| Workflow | Trigger | Ergebnis |
|---|---|---|
| `flutter-ci.yml` | Push/PR | `flutter analyze` + `flutter test` (Fehlerbericht als PR-Kommentar) |
| `flutter-release.yml` | Tag `v*` oder manuell | Android-APK (`at.yourhoster.app`) + iOS-Build ohne Codesigning |

Der Release-Workflow erzeugt die Platform-Scaffolds (`flutter create`),
setzt die App-ID und baut. **Es wird nichts an Panel/Backend/API geändert.**

## Manuelle Schritte vor dem Store-Release

1. **Version**: `pubspec.yaml` → `version: x.y.z+build` (Build-Number = `versionCode`).
2. **Android-Signierung**: `flutter/android/key.properties` anlegen
   (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`) und in
   `android/app/build.gradle(.kts)` als `signingConfigs.release` hinterlegen –
   ohne Signierung liefert der Workflow ein Debug-signiertes APK.
3. **iOS-Signierung**: Xcode-Team + Provisioning in `ios/Runner.xcodeproj`
   (nach einmaligem `flutter create` lokal), dann Archive via Xcode/Application Loader.
   AltStore: bestehender Workflow `.github/workflows/ios-altstore.yml` bleibt unverändert gültig.
4. **Icons/Splash**: `flutter_launcher_icons` konfigurieren (Logo: `assets/logo.png`).

## Bekannte Einschränkungen (bewusst, keine API-Änderung)

- **Push-Benachrichtigungen (`POST /push`)** sind im Flutter noch nicht
  angebunden: die Alt-App nutzt Capacitor Push (FCM-Plugin). Für Flutter
  wird `firebase_messaging` + ein Firebase-Projekt mit Server-Key
  benötigt – das erfordert Konfiguration im Panel/Bereich des Nutzers und
  wird daher nicht erfunden, sondern hier offengelegt (Freigabe nötig).
- **Kein In-App-Browser-Plugin nötig**: `url_launcher` ersetzt Capacitor
  `Browser.open` (`LaunchMode.inAppBrowserView`, Fallback extern).
- Panel-Handoff (`POST /handoff`) und Welcome-Flow (`POST /welcome/done`)
  sind implementiert (`lib/core/utils/links.dart`, Overview-Karte).

## QA-Nachweis

`docs/qa-request-vergleich.md` – automatischer Vergleich der Endpunkte
Alt-App (`www/app.js`) vs. Flutter (`lib/**`). Vertrag (URL, Header,
Fehlerkette, 2FA-Step 202, Multipart-Ausnahme) unverändert.
