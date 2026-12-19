import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';

/// Gerätename für den `device`-Parameter des Logins – so wie
/// `deviceName()` der Alt-App, die das Modell aus dem User-Agent liest:
/// Android = Build.MODEL (UA-Modell == Build.MODEL), iOS = „iPhone“/„iPad“.
Future<String> deviceName() async {
  try {
    if (Platform.isAndroid) {
      final info = await DeviceInfoPlugin().androidInfo;
      return info.model.replaceAll(RegExp(r'\s+Build.*'), '').trim().slice(0, 40);
    }
    if (Platform.isIOS) {
      final info = await DeviceInfoPlugin().iosInfo;
      return info.model.trim().slice(0, 40);
    }
  } catch (_) {
    // Plugin nicht verfügbar (Tests/Plattform) → Fallback wie Alt-App
  }
  if (Platform.isAndroid) return 'Android';
  return 'Handy';
}

extension _Tail on String {
  String slice(int n) => length <= n ? this : substring(0, n);
}
