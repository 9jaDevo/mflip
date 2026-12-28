import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'device_platform.dart';

// The enum names are the exact event names sent over the wire.
// ignore_for_file: constant_identifier_names

enum TelemetryEvent {
  ftue_step_complete({
    'step_index': int,
    'elapsed_sec': num,
    'platform': String,
  }),
  level_start({'level_id': int, 'platform': String}),
  level_complete({
    'level_id': int,
    'platform': String,
    'stars': int,
    'moves_left': int,
  }),
  level_fail({
    'level_id': int,
    'platform': String,
    'moves_left': int,
    'fail_reason': String,
  }),
  booster_used({'booster_type': String, 'source': String}),
  coin_source({'amount': int, 'source': String, 'balance_after': int}),
  coin_sink({'amount': int, 'source': String, 'balance_after': int}),
  achievement_unlocked({
    'achievement_id': String,
    'rarity': String,
    'minutes_since_install': int,
  }),
  title_awarded({'title_id': String}),
  share_card_generated({'trigger_screen': String}, {'active_title': String}),
  web_challenge_opened(
    {'trigger_screen': String, 'converted_to_install': int},
    {'active_title': String, 'ref_uid': String},
  ),
  sponsor_impression({
    'sponsor_id': String,
    'slot_type': String,
    'chapter_id': int,
  }),
  sponsor_click({'sponsor_id': String, 'slot_type': String, 'chapter_id': int}),
  ad_rewarded_completed({'placement': String, 'platform': String}),
  iap_purchase_success(
    {'product_id': String, 'platform': String},
    {'price_usd': num},
  ),
  app_error_reconcile({'level_id': int, 'mismatch_count': int});

  const TelemetryEvent(this.requiredFields, [this.optionalFields = const {}]);
  final Map<String, Type> requiredFields, optionalFields;

  bool valid(Map<String, Object> params) {
    if (!requiredFields.keys.every(params.containsKey)) return false;
    return params.entries.every((entry) {
      final value = entry.value;
      final field = requiredFields[entry.key] ?? optionalFields[entry.key];
      if (value is num) {
        if (!value.isFinite || value < 0) return false;
        return field == num || (field == int && value is int);
      }
      if (field != String || value is! String) return false;
      if (entry.key == 'ref_uid') return false; // No reviewed referral ID yet.
      if (entry.key == 'platform') {
        return const {'android', 'ios', 'pc', 'web'}.contains(value);
      }
      return RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(value);
    });
  }
}

enum ReferralAction { screen, created, native, whatsapp, x, copy }

typedef TelemetrySink = Future<void> Function(String, Map<String, Object>);

final class Telemetry {
  Telemetry(this._sink);
  final TelemetrySink _sink;
  final _seen = <(TelemetryEvent, String)>{};
  bool consent = false;

  void emit(
    TelemetryEvent event,
    Map<String, Object> params, {
    required String occurrence,
  }) {
    if (!consent || !event.valid(params) || !_seen.add((event, occurrence))) {
      return;
    }
    if (_seen.length > 2048) _seen.remove(_seen.first);
    unawaited(_send(event, Map.unmodifiable(params)));
  }

  // Closed, additive schema. No free text, account identifiers or URLs.
  void referral(ReferralAction action) {
    if (!consent) return;
    final event = switch (action) {
      ReferralAction.screen => 'referral_screen_opened',
      ReferralAction.created => 'referral_link_created',
      _ => 'referral_share_initiated',
    };
    unawaited(
      _deliver(event, {
        'schema_version': 1,
        if (event == 'referral_share_initiated') 'channel': action.name,
      }),
    );
  }

  Future<void> _send(TelemetryEvent event, Map<String, Object> params) =>
      _deliver(event.name, params);

  Future<void> _deliver(String name, Map<String, Object> params) async {
    try {
      await _sink(name, params);
    } on Object {
      // Telemetry is optional. Do not queue or retry gameplay events.
    }
  }
}

final class MobileTelemetry {
  static final events = Telemetry(
    (name, data) =>
        FirebaseAnalytics.instance.logEvent(name: name, parameters: data),
  );
  static bool _available = false;
  static bool _crash = false;
  static bool _installed = false;
  static bool get available => _available;
  static bool get crashesEnabled => _crash;

  static Future<void> configure(DevicePlatform device) async {
    // QA requires an explicitly configured, isolated Firebase app.
    const project = String.fromEnvironment('MFLIP_TELEMETRY_QA_PROJECT');
    _available =
        !kReleaseMode &&
        !kIsWeb &&
        (device == DevicePlatform.android || device == DevicePlatform.ios) &&
        project.isNotEmpty &&
        Firebase.apps.isNotEmpty &&
        Firebase.app().options.projectId == project &&
        const String.fromEnvironment('MFLIP_FIREBASE_EMULATOR_HOST').isEmpty;
    if (!_available || _installed) return;
    _installed = true;
    final previousFlutter = FlutterError.onError;
    final previousPlatform = PlatformDispatcher.instance.onError;
    FlutterError.onError = (details) {
      previousFlutter?.call(details);
      _record(details.stack, 'flutter_framework_error');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      final handled = previousPlatform?.call(error, stack) ?? false;
      _record(stack, 'unhandled_dart_error');
      return handled;
    };
  }

  static Future<void> consent({
    required bool analytics,
    required bool crashes,
  }) async {
    if (!_available) return;
    if (!analytics) events.consent = false;
    if (!crashes) _crash = false;
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(analytics);
    events.consent = analytics;
    final reporter = FirebaseCrashlytics.instance;
    await reporter.setCrashlyticsCollectionEnabled(false);
    if (crashes) {
      await reporter.sendUnsentReports();
    } else {
      await reporter.deleteUnsentReports();
    }
    _crash = crashes;
  }

  static void _record(StackTrace? stack, String category) {
    if (!_crash) return;
    // Exception messages may contain URLs, provider responses or player data.
    unawaited(_report(stack, category));
  }

  static Future<void> _report(StackTrace? stack, String category) async {
    try {
      await FirebaseCrashlytics.instance.recordError(
        StateError(category),
        stack,
        fatal: true,
      );
    } on Object {
      /* Optional native service. */
    }
  }
}
