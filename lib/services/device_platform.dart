import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum DevicePlatform {
  pc,
  android,
  ios,
  other;

  static const _channel = MethodChannel('mflip/platform');

  /// Only the Android HPE system feature establishes PC attribution.
  static Future<DevicePlatform> detect() async {
    if (kIsWeb) return other;
    if (defaultTargetPlatform == TargetPlatform.iOS) return ios;
    if (defaultTargetPlatform != TargetPlatform.android) return other;
    try {
      return (await _channel.invokeMethod<bool>('isPlayGamesPc') ?? false)
          ? pc
          : android;
    } on PlatformException {
      return android;
    } on MissingPluginException {
      return android;
    }
  }
}
