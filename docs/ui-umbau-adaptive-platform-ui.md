# UI-Umbau: `adaptive_platform_ui` (Apple Liquid Glass, iOS 26+)

**Stand:** 2026-12-19 · Branch `arena/6126848e-yourhoster-app-quellcode-1-0` · Package `adaptive_platform_ui: ^1.0.2`

Ziel: Auf iOS 26+ **100 % echtes natives Apple Liquid Glass** rendern – ohne
eigenen Swift-/Xcode-Code, ohne Änderung an Panel/API/DB/State/Business-Logik.
Nur die visuelle UI-Schicht wurde umgebaut; Requests, Auth, Fehlerbehandlung
und Datenfluss sind byte-identisch geblieben.

## 1. Wurzel & Shell

| Baustelle | Umsetzung |
|---|---|
| `lib/app/app.dart` | `AdaptiveApp.router(themeMode: ThemeMode.system, …)`. Material-Pfad: `DynamicColorBuilder` (Android-Material-You-Tint) → `ColorScheme.fromSeed`-Bridge → `ThemeData` mit **Transparenz-Theme** (kein deckendes Material-Canvas). iOS-Pfad: `Theme` + `Material(type: transparency)` + `ScaffoldMessenger` im `builder` (Cupertino-Seite braucht Material für InkWell/Toast-Defaults). DesignScope (iOS/Android-Themes) bleibt äußerer Wrapper. |
| `lib/features/shell/app_shell.dart` | `AdaptiveScaffold` + `AdaptiveBottomNavigationBar(useNativeBottomBar: true)` mit den5 Tabs (Übersicht/Dienste/Support/Abrechnung/Konto). Icons iOS-konditional (SF-ähnliche `IconData`) vs. Android Outlined. `extendBody` aktiv – auf iOS 26 liegt der Body schon unter der nativen Tabbar. |
| `lib/design/ios/glass.dart` | **Gelöscht** – eigenes Glas ist überflüssig, das Package zeichnet das echte native Glass (Swift `UIButton.Configuration.glass()/prominentGlass()`, UiKitView-Toolbars). |

## 2. Komponenten-Mapping (transformiert via `flutter/tools/ui_migration.py`)

| Vorher | Nachher | Anzahl/Notiz |
|---|---|---|
| `Scaffold(` | `AdaptiveScaffold(` | ~93 Stellen (auch Router-Ladeseite) |
| `AppBar(` | `AdaptiveAppBar(title: …)` | ~90; Props gedroppt: `backgroundColor`/`foregroundColor`/`elevation`/`scrolledUnderElevation`/`centerTitle`/`systemOverlayStyle`/`shape`/`bottom` (System steuert Darstellung, **keine deckenden Farben**). `leading`/`title`/`actions` bleiben. |
| `IconButton` in AppBar-Actions | `AdaptiveAppBarAction(iosSymbol/icon/label…)` | SF-Symbol-Mapping (add→plus, refresh→arrow.clockwise, copy→doc.on.doc, …) |
| `FilledButton`/`ElevatedButton` | `AdaptiveButton` | `style` **konditional**: `PlatformInfo.isIOS26OrHigher() ? prominentGlass : filled` (iOS 26 = echtes `.prominentGlass()`; Android/iOS<26 behalten das bisherige Filled-Verhalten – das Package-Fallback von `prominentGlass` wäre auf Android sonst *tonal* gewesen). |
| `FilledButton.tonal` | `AdaptiveButton` | `isIOS26OrHigher() ? glass : tinted` |
| `OutlinedButton`/`TextButton` | `AdaptiveButton` (`bordered`/`plain`) | unveränderte Semantik |
| `Switch(` | `AdaptiveSwitch(` | Account-Benachrichtigungen |
| `showDialog`-Bestätigung | `AdaptiveAlertDialog.showWithResult<bool>` (`confirmDlg` in `ui.dart`) | nativer Alert (iOS26-UiKitView / Cupertino / Material), Ergebnis-Logik identisch |
| `SnackBar` (Toast) | `AdaptiveSnackBar.show` | iOS-Banner vs. Material-SnackBar |
| ListView-`padding:` | `glassListPadding(context, top:…, bottom:…, hasTabBar:…)` | iOS 26+: Inset um die Toolbar-Höhe (und Tabbar-Höhe bei `hasTabBar`), Inhalt **scrollt hinter das Glass durch** (Lichtbrechung sichtbar). Android/iOS<26: exakt die alten Werte. |

## 3. Glass-Regeln (Vorgaben)

- **Keine festen deckenden Hintergrundfarben auf Glas-Komponenten.**
  `AdaptiveAppBar` hat bewusst kein `backgroundColor`; Tabbar/AppBar/Buttons
  holen sich Farbe/Material vom System (Tinted/Clear, Accessibility,
  Dunkelmodus nativ). Farbwerte verbleiben nur bei Status/Akzent
  (z. B. Fehler-Buttons `BrandColors.error`) – das Package überschreibt dann
  nur die native Basisfläche, die Glass-Form bleibt systemseitig.
- **Body scrollt hinter Glas durch:** Toolbar und Tabbar sind Fixed-Chrome-
  Overlays des Packages; Listen nutzen `glassListPadding` statt statischem
  `SafeArea`, damit Inhalt beim Scrollen unter das Glass wandert.
- **Podfile bleibt `platform :ios, '15.0'`** (Sicherung als Workflow-Schritt in
  `.github/workflows/flutter-release.yml` nach `flutter create`, greift bei
  jedem Build; **nie 26.0** – höhere OS-Versionen sind Rückwärtskompatibilität,
  kein Mindestziel). Kein eigener Swift-/Xcode-Code; das Package bringt sein
  eigenes Pod mit (Codemagic/Xcode 26 kompatibel).
- **Kein `IOS26NativeSearchTabBar`** (laut Package-Doku experimentell).

## 4. Bewusste Einschränkungen / Fallbacks

| Thema | Verhalten |
|---|---|
| iOS < 26 | Cupertino/Filled-Routen des Packages (kein Liquid Glass – OS kann es nicht), Layout identisch zu vorher. |
| Android | Material 3 wie bisher, `DynamicColorBuilder`-Tint (vorher identisch genutzt). |
| `askDialog` (Abfrage-Dialog) + 2FA-Code-Dialog | bleiben Material-`AlertDialog` – das Package kennt keinen beliebigen Content-Builder; beide brauchen Eingabefelder. Optisch Material, funktional unverändert. |
| Bottom-Sheets (`showModalBottomSheet`) | bleiben Material – nicht Teil des Packages. |
| Overview-Tab | hat wie zuvor keinen `AppBar` (eigener großer Header) – dementsprechend auch keinen Toolbar-Publish; Tabbar-Insets greifen trotzdem (`hasTabBar`). |
| Loading/Error-States (`Center`/`FailureView`) | zentriert, unverändert – kein Scroll-Under nötig. |
| Widget-Tests | keine vorhanden (`test/` nur API/Auth) – Verifikation via `flutter analyze` (0 Issues) + CI-Tests + Release-Build (APK/iOS). |
| Code-Formatierung | Transformierte Blöcke teils unregelmäßig eingerückt (`dart format` in dieser Umgebung nicht verfügbar) – syntaktisch/semantisch geprüft, funktional ohne Auswirkung. |

## 5. Verifikation

- `flutter analyze`: **0 Issues** (auch keine Infos/Warnings; Workflow wertet
  `info` als Fehler), `flutter test`: grün – siehe PR-Comments des `flutter-ci`-Workflows.
- Klammer-Balance aller `lib/**.dart`-Dateien eigenständig geprüft (0 Defekte).
- `flutter-release.yml` (dispatch auf diesem Branch): APK-Build **und**
  iOS-Build (no-codesign, Podfile-15.0-Sicherung aktiv) – Status in den
  Workflow-Runs des Repos.
- API-Vertrag unverändert: `https://yourhoster.at/api/v1/app`, gleiche
  Header/Params/Bodies/Auth/Fehlerbehandlung, keine Timeouts/Retries ergänzt.
