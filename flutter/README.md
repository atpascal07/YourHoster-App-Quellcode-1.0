# Your Hoster – Flutter-App

Vollständige Flutter-Migration der Your-Hoster-App (Android + iOS).
Die App spricht **unverändert** mit `https://yourhoster.at/api/v1/app` —
das Panel, dessen API und die Datenbank bleiben unberührt.

## Befehle

```bash
cd flutter
flutter create --org at.yourhoster --project-name yourhoster_app .   # einmalig: android/ + ios/ erzeugen
flutter pub get
flutter analyze
flutter test
flutter run
```

> `flutter create .` erzeugt nur die fehlenden Plattform-Ordner, `lib/`
> bleibt unangetastet. Die finale App-Kennung `at.yourhoster.app`
> (Android `applicationId`, iOS Bundle-ID) wird in Phase 8 gesetzt.

## Architektur

```
lib/
  app/        App-Shell, GoRouter (5 Tabs + Push-Stack), Splash
  core/
    api/      ApiClient (Dio) – exakte Header-, Fehler- und 202-Logik der Alt-App
    storage/  TokenStore (Keychain/Keystore), SharedPreferences
    network/  ConsoleSocket (WebSocket-Protokoll des Panels)
    utils/    Formater (bytes/uptime), device_name, externe Links
  design/     PLATTFORM-SPLIT: ios/ (Liquid Glass) · android/ (Material 3) · shared/
  features/   auth/ overview/ … (feature-basiert, Riverpod + Repository)
```

Gemeinsam bleiben: Business-Logik, API, Modelle, Auth, Navigation.
Getrennt sind nur die beiden Designsysteme (`design/ios`, `design/android`).

## Tests & CI

- `test/api_client_test.dart` – Vertragstests (Header, Fehlerformate, 202, 401, offline)
- `test/auth_controller_test.dart` – Login inkl. 2FA-Zweistufe
- GitHub-Actions-Workflow `Flutter CI` führt bei jedem Push
  `flutter analyze` + `flutter test` auf einem echten Flutter-Runner aus.

## API-Vertrag

Basis-URL `https://yourhoster.at/api/v1/app` (Override: Key `yh-api`),
`Accept: application/json`, `Authorization: Bearer <token>` nach Login,
Fehlermeldung aus `errors.*[0]` ‖ `message`, **HTTP 202 = 2FA-Stufe, kein Fehler**,
kein Timeout/Retry (Browser-Verhalten), 401 → automatische Abmeldung.
Details: `lib/core/api/`.
