/// Zentrale Konfiguration – identisch zu den Konstanten der Alt-App.
library;

/// Basis-URL des Panel-App-API (unverändert).
const String defaultApiBase = 'https://yourhoster.at/api/v1/app';

/// Key für den optionalen Basis-URL-Override (entspricht `yh-api` im
/// localStorage der Alt-App).
const String apiOverrideKey = 'yh-api';

/// Web-Herkunft aus der API-Basis-URL ableiten (`…/api/v1/app` → Host).
/// Entspricht `WEB` in der Alt-App.
String webOriginOf(String apiBase) =>
    apiBase.replaceFirst(RegExp(r'/api/v1/app/?$'), '');
