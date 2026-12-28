import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/services/telemetry.dart';

void main() {
  test('Blueprint taxonomy accepts only typed, minimal event parameters', () {
    expect(TelemetryEvent.values.length, 16);
    for (final kind in TelemetryEvent.values) {
      final sample = kind.requiredFields.map<String, Object>(
        (key, type) => MapEntry(
          key,
          key == 'platform'
              ? 'ios'
              : type == String
              ? 'sample'
              : 1,
        ),
      );
      expect(kind.valid(sample), isTrue, reason: kind.name);
      expect(kind.valid({...sample, 'uid': 'abc'}), isFalse);
      expect(
        kind.valid({...sample, kind.requiredFields.keys.first: double.nan}),
        isFalse,
      );
    }
    expect(
      TelemetryEvent.web_challenge_opened.valid({
        'trigger_screen': 'share',
        'converted_to_install': 0,
        'ref_uid': 'raw-UID',
      }),
      isFalse,
    );
  });
  test('consent, occurrence deduplication and provider errors', () async {
    final sent = <String>[];
    final service = Telemetry((event, _) async {
      sent.add(event);
      throw StateError('emulated SDK failure');
    });
    void record() => service.emit(TelemetryEvent.level_start, {
      'level_id': 1,
      'platform': 'android',
    }, occurrence: 'attempt');
    record();
    expect(sent, isEmpty);
    service.consent = true;
    record();
    record();
    service.consent = false;
    record();
    await Future<void>.delayed(Duration.zero);
    expect(sent, ['level_start']);
  });
}
