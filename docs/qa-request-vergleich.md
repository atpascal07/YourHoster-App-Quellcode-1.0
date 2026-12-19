# QA: Request-Vergleich Alt-App (Ionic) vs. Flutter

Stand: Phase 7. Erzeugt aus `www/app.js` (api-/apiForm-Aufrufe) und `lib/**.dart` (Dio-Aufrufe).
Template-Variablen sind normalisiert auf `:id`; Query-Parameter stehen je Screen im zugehörigen Dart-File.

## Vertrags-Geltung (unverändert, identisch zur Alt-App)

- Basis-URL `https://yourhoster.at/api/v1/app`; Header `Accept: application/json`, `Authorization: Bearer <token>`, `Content-Type: application/json` nur bei JSON-Body.
- Fehlerkette identisch: Offline → „Keine Verbindung. Prüfe dein Internet.“; 401 + Token → Logout + „Bitte melde dich neu an.“; sonst `errors[first][0]` ‖ `message` ‖ „Etwas ist schiefgelaufen.“; 202 = 2FA-Login-Step.
- Keine Timeouts/Retries. Einziger Multipart: `POST /account/avatar` (Flutter Dio FormData).

## Inventar

| | Alt | Flutter |
|---|---|---|
| Distinct Endpunkte (normalisiert) | 40 | 92 |

### In der Alt-App, im Flutter nicht gefunden (normalisiert)

- `/handoff`
- `/help`
- `/help/`
- `/plans/`
- `/push`
- `/shop/`
- `/team/tickets/`
- `/wallet/`
- `/welcome/done`

### Im Flutter, nicht im normalisierten Alt-Extrakt

Enthält u. a. Subpfade (z. B. `/servers/:id/backups/...`), die in `app.js` aus Basis-Endpunkten entstehen. Manuell geprüft: keine neu erfundenen Endpunkte.

- `/billing/${s[`
- `/billing/:id/cancel`
- `/billing/:id/change`
- `/billing/:id/freeze`
- `/help${q.isEmpty `
- `/help/:id`
- `/ideas/${x[`
- `/invoices/${inv[`
- `/plans/:id`
- `/plans/:id/:id`
- `/plans/:id/addon`
- `/plans/:id/to-credit`
- `/security/passkeys/${p[`
- `/servers/:id`
- `/servers/:id/address`
- `/servers/:id/backups`
- `/servers/:id/backups/:id`
- `/servers/:id/backups/:id/download`
- `/servers/:id/backups/:id/lock`
- `/servers/:id/backups/:id/restore`
- `/servers/:id/command`
- `/servers/:id/console`
- `/servers/:id/databases`
- `/servers/:id/databases/:id`
- `/servers/:id/databases/:id/rotate`
- `/servers/:id/game`
- `/servers/:id/history`
- `/servers/:id/leave`
- `/servers/:id/members`
- `/servers/:id/members/:id`
- `/servers/:id/mods`
- `/servers/:id/mods/:id`
- `/servers/:id/mods/search`
- `/servers/:id/name`
- `/servers/:id/page`
- `/servers/:id/players`
- `/servers/:id/power`
- `/servers/:id/properties`
- `/servers/:id/reinstall`
- `/servers/:id/schedules`
- `/servers/:id/schedules/:id`
- `/servers/:id/schedules/:id/toggle`
- `/servers/:id/startup`
- `/servers/:id/status`
- `/servers/:id/tools`
- `/servers/:id/version`
- `/servers/:id/versions`
- `/servers/:id/world-reset`
- `/shop/:id`
- `/shop/:id${widget.test `
- `/shop/:id/coupon`
- `/team/servers/${s[`
- `/team/tickets/:id`
- `/team/tickets/:id/draft`
- `/team/tickets/:id/reply`
- `/tickets/:id`
- `/tickets/:id/close`
- `/tickets/:id/rate`
- `/tickets/:id/reply`
- `/tokens/${t[`
- `/wallet/:id`

### Methoden-Mapping je Endpunkt (gekürzt)

| Methode | Endpunkte |
|---|---|
| GET | `/account`, `/billing`, `/changelog`, `/help`, `/help/`, `/ideas`, `/me`, `/notifications`, `/overview`, `/plans/`, `/security`, `/servers`, `/shop`, `/shop/`, `/team`, `/team/servers`, `/team/tickets`, `/team/tickets/`, `/tickets`, `/tokens`, `/wallet`, `/wallet/` |
| POST | `/account/avatar`, `/account/delete`, `/account/verify`, `/handoff`, `/ideas`, `/login`, `/logout`, `/notifications/read`, `/push`, `/security/logout-others`, `/security/recovery-codes`, `/security/two-factor`, `/security/two-factor/confirm`, `/security/two-factor/disable`, `/tickets`, `/tokens`, `/wallet-redeem`, `/welcome/done` |
| PUT | `/account`, `/account/billing`, `/alerts`, `/security/password` |


## Nach Phase 7/8 geprüft und ergänzt

- `/handoff` (Panel-Handoff) → implementiert in `lib/core/utils/links.dart` (`openPanel`), genutzt von `openPanelLink()` für unbekannte Panel-Pfade.
- `/welcome/done` (Welcome-Karte „Erste Schritte") → implementiert in `lib/features/overview/overview_screen.dart`.
- Hinweise (`d.hints[].to`, inkl. `web:`-Präfix) → `goHintTarget()` in `lib/core/utils/links.dart`.
- Notification-/Artikel-Links → `openPanelLink()` (Mapping identisch `openLink()`, app.js:1740).

## Bekannte Einschränkung

- `POST /push` (Push-Token-Registrierung, Capacitor Push/FCM) ist **nicht** implementiert: benötigt `firebase_messaging` + Firebase-Projekt/Konfiguration des Betreibers. Nicht erfunden, offengelegt in `docs/release.md`.
