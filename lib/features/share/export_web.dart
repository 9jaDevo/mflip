import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

Future<void> clearCard() async {}
Future<String> exportCard(
  Uint8List bytes,
  String caption, {
  required bool save,
}) async {
  final file = web.File(
    [bytes.toJS].toJS,
    'mFlip.png',
    web.FilePropertyBag(type: 'image/png'),
  );
  if (save) {
    final url = web.URL.createObjectURL(file);
    try {
      (web.HTMLAnchorElement()
            ..href = url
            ..download = 'mFlip.png')
          .click();
      return 'download';
    } finally {
      Timer(const Duration(seconds: 10), () => web.URL.revokeObjectURL(url));
    }
  }
  final data = web.ShareData(files: [file].toJS, text: caption);
  final navigator = web.window.navigator;
  try {
    if (!navigator.canShare(data)) return 'unavailable';
    await navigator.share(data).toDart;
    return 'handoff';
  } catch (e) {
    return e.toString().contains('AbortError') ? 'cancelled' : 'unavailable';
  }
}
