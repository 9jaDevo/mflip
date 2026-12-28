import 'package:flutter/services.dart';

const _channel = MethodChannel('mflip/cards');

Future<String> exportCard(
  Uint8List bytes,
  String caption, {
  required bool save,
}) async =>
    await _channel.invokeMethod<String>(save ? 'save' : 'share', {
      'png': bytes,
      'caption': caption,
    }) ??
    'unavailable';
Future<void> clearCard() async {
  try {
    await _channel.invokeMethod<void>('clear');
  } on Object {
    /* No native buffer on unsupported hosts. */
  }
}
