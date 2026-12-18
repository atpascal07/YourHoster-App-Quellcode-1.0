# Your Hoster App – Android-Studio-Projekt (Version 1.0)

## Öffnen
1. Android Studio starten → **Open** → den Ordner **android** in diesem Projekt auswählen (nicht den Hauptordner).
2. Beim ersten Öffnen lädt Android Studio Gradle und das Android SDK nach. Das dauert ein paar Minuten.
3. Handy per USB (USB-Debugging an) oder Emulator wählen → grüner ▶-Knopf.

## Was ist wo
- `www/` – die eigentliche App (HTML, CSS, JavaScript: `app.js`, `app.css`, `icons.js`). **Hier änderst du Aussehen und Funktionen.**
- `android/` – die Android-Hülle (Name, Icon, Rechte, Version in `android/app/build.gradle`).
- `ios/` – die iPhone-Hülle (braucht einen Mac mit Xcode).
- `node_modules/` – Capacitor-Bausteine, nicht ändern.

## Nach Änderungen in www/
Die Dateien aus `www/` müssen in die Android-Hülle kopiert werden. Im Hauptordner (mit Node.js installiert):

    npx cap sync android

Danach in Android Studio wieder ▶ drücken.

## Signierte APK/AAB für den Play Store
Build → Generate Signed App Bundle / APK. Dafür brauchst du deinen Upload-Schlüssel (`yourhoster-upload.jks`).
Den Schlüssel und `keystore.properties` sind aus Sicherheitsgründen nicht in diesem Paket.
Legst du beide in den Hauptordner (neben diese Datei), signiert auch `gradlew bundleRelease` automatisch.

Version erhöhen: in `android/app/build.gradle` `versionCode` (+1 bei jedem Upload) und `versionName`.
