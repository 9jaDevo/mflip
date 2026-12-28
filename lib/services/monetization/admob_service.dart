import 'dart:async';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'contracts.dart';

final class AdMobService {
  AdMobService({required this.enabled, required this.ios});
  final bool enabled, ios;
  bool _initialized = false, _presenting = false, _consentReady = false;
  Future<void>? _preparing;
  bool _attRequested = false;
  String _diagnostics = 'Consent check has not run';
  String get consentDiagnostics => _diagnostics;
  static const _platform = MethodChannel('mflip/platform');

  static Future<bool> supported() async {
    if (kIsWeb || kReleaseMode) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS) return true;
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      return !(await _platform.invokeMethod<bool>('isPlayGamesPc') ?? true);
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  String get sampleRewardUnit => ios
      ? 'ca-app-pub-3940256099942544/1712485313'
      : 'ca-app-pub-3940256099942544/5224354917';
  String get interstitialUnit => ios
      ? 'ca-app-pub-3940256099942544/4411468910'
      : 'ca-app-pub-3940256099942544/1033173712';
  String? get verifiedRewardUnit {
    if (!enabled) return null;
    const testDevice = String.fromEnvironment('MFLIP_AD_TEST_DEVICE');
    const androidUnit = String.fromEnvironment(
      'MFLIP_ANDROID_QA_REWARDED_UNIT',
    );
    const iosUnit = String.fromEnvironment('MFLIP_IOS_QA_REWARDED_UNIT');
    final unit = ios ? iosUnit : androidUnit;
    return testDevice.isEmpty || unit.isEmpty ? null : unit;
  }

  Future<void> prepare({required bool completedLevelOne}) async {
    if (!enabled) return;
    final ongoing = _preparing;
    if (ongoing != null) await ongoing;
    _preparing = _prepare(completedLevelOne);
    try {
      await _preparing;
    } finally {
      _preparing = null;
    }
  }

  Future<void> retryConsentForQa({required bool completedLevelOne}) async {
    if (kReleaseMode || !enabled || _presenting) return;
    await _preparing;
    _consentReady = false;
    await prepare(completedLevelOne: completedLevelOne);
  }

  ConsentRequestParameters _parameters() {
    const device = String.fromEnvironment('MFLIP_UMP_TEST_DEVICE');
    const profile = String.fromEnvironment('MFLIP_UMP_DEBUG_GEOGRAPHY');
    final geography = switch (profile) {
      'eea' => DebugGeography.debugGeographyEea,
      'us' => DebugGeography.debugGeographyRegulatedUsState,
      'other' => DebugGeography.debugGeographyOther,
      _ => DebugGeography.debugGeographyDisabled,
    };
    return ConsentRequestParameters(
      consentDebugSettings: !kReleaseMode && device.isNotEmpty
          ? ConsentDebugSettings(
              testIdentifiers: [device],
              debugGeography: geography,
            )
          : null,
    );
  }

  Future<void> _prepare(bool completedLevelOne) async {
    try {
      if (!_consentReady) {
        final ready = Completer<void>();
        final info = ConsentInformation.instance;
        info.requestConsentInfoUpdate(
          _parameters(),
          () {
            unawaited(
              ConsentForm.loadAndShowConsentFormIfRequired((error) {
                if (error != null) {
                  _diagnostics = [
                    'UMP form',
                    error.errorCode,
                    error.message,
                  ].join(' · ');
                }
                if (!ready.isCompleted) ready.complete();
              }).then<void>(
                (_) {},
                onError: (Object _, StackTrace _) {
                  if (!ready.isCompleted) ready.complete();
                },
              ),
            );
          },
          (error) {
            _diagnostics = [
              'UMP request',
              error.errorCode,
              error.message,
            ].join(' · ');
            if (!ready.isCompleted) ready.complete();
          },
        );
        await ready.future.timeout(const Duration(seconds: 30));
        _consentReady = await info.canRequestAds();
        if (_consentReady) _diagnostics = 'UMP permits ad requests';
      }
      if (!_consentReady) return;
      // Hold iOS ad initialization until the Level 1 ATT timing gate.
      if (ios && !completedLevelOne) return;
      if (ios && !_attRequested) {
        if (await AppTrackingTransparency.trackingAuthorizationStatus ==
            TrackingStatus.notDetermined) {
          await AppTrackingTransparency.requestTrackingAuthorization();
        }
        _attRequested = true;
      }
      if (!_initialized) {
        const device = String.fromEnvironment('MFLIP_AD_TEST_DEVICE');
        if (device.isNotEmpty) {
          await MobileAds.instance.updateRequestConfiguration(
            RequestConfiguration(testDeviceIds: [device]),
          );
        }
        await MobileAds.instance.initialize().timeout(
          const Duration(seconds: 12),
        );
        _initialized = true;
      }
    } on TimeoutException {
      _consentReady = false;
      _diagnostics = 'Consent or ad SDK initialization timed out';
    } on Exception {
      _consentReady = false;
      _diagnostics = 'Consent or ad SDK unavailable';
    }
  }

  Future<bool> privacySettings() async {
    if (!enabled) return false;
    try {
      if (await ConsentInformation.instance
              .getPrivacyOptionsRequirementStatus() !=
          PrivacyOptionsRequirementStatus.required) {
        return false;
      }
      final complete = Completer<bool>();
      await ConsentForm.showPrivacyOptionsForm(
        (error) => complete.complete(error == null),
      );
      return await complete.future.timeout(const Duration(seconds: 30));
    } on Exception {
      return false;
    }
  }

  Future<bool> _ready() async =>
      enabled &&
      _initialized &&
      !_presenting &&
      await ConsentInformation.instance.canRequestAds();

  Future<AdOutcome> rewarded({
    required String unit,
    String? uid,
    String? challenge,
  }) async {
    try {
      if (!await _ready() || _presenting) return AdOutcome.unavailable;
      _presenting = true;
      try {
        final loaded = Completer<RewardedAd?>();
        await RewardedAd.load(
          adUnitId: unit,
          request: const AdRequest(),
          rewardedAdLoadCallback: RewardedAdLoadCallback(
            onAdLoaded: (ad) {
              if (loaded.isCompleted) {
                unawaited(ad.dispose());
              } else {
                loaded.complete(ad);
              }
            },
            onAdFailedToLoad: (_) {
              if (!loaded.isCompleted) loaded.complete(null);
            },
          ),
        );
        final ad = await loaded.future.timeout(
          const Duration(seconds: 12),
          onTimeout: () {
            loaded.complete(null);
            return null;
          },
        );
        if (ad == null) return AdOutcome.unavailable;
        try {
          if (uid != null && challenge != null) {
            await ad.setServerSideOptions(
              ServerSideVerificationOptions(userId: uid, customData: challenge),
            );
          }
          var earned = false;
          final finished = Completer<AdOutcome>();
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (_) {
              if (!finished.isCompleted) {
                finished.complete(
                  earned ? AdOutcome.earnedCallback : AdOutcome.dismissed,
                );
              }
            },
            onAdFailedToShowFullScreenContent: (_, _) {
              if (!finished.isCompleted) finished.complete(AdOutcome.failed);
            },
          );
          await ad.show(onUserEarnedReward: (_, _) => earned = true);
          return await finished.future.timeout(
            const Duration(minutes: 3),
            onTimeout: () => AdOutcome.failed,
          );
        } finally {
          await ad.dispose();
        }
      } finally {
        _presenting = false;
      }
    } on Exception {
      return AdOutcome.failed;
    }
  }

  Future<void> interstitial({
    required bool Function() allowed,
    required VoidCallback onShown,
  }) async {
    try {
      if (!await _ready() || _presenting || !allowed()) return;
      _presenting = true;
      try {
        final loaded = Completer<InterstitialAd?>();
        await InterstitialAd.load(
          adUnitId: interstitialUnit,
          request: const AdRequest(),
          adLoadCallback: InterstitialAdLoadCallback(
            onAdLoaded: (ad) {
              if (loaded.isCompleted) {
                unawaited(ad.dispose());
              } else {
                loaded.complete(ad);
              }
            },
            onAdFailedToLoad: (_) {
              if (!loaded.isCompleted) loaded.complete(null);
            },
          ),
        );
        final ad = await loaded.future.timeout(
          const Duration(seconds: 4),
          onTimeout: () {
            loaded.complete(null);
            return null;
          },
        );
        if (ad == null) return;
        try {
          if (!allowed() ||
              !await ConsentInformation.instance.canRequestAds()) {
            return;
          }
          final finished = Completer<void>();
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdShowedFullScreenContent: (_) => onShown(),
            onAdDismissedFullScreenContent: (_) {
              if (!finished.isCompleted) finished.complete();
            },
            onAdFailedToShowFullScreenContent: (_, _) {
              if (!finished.isCompleted) finished.complete();
            },
          );
          await ad.show();
          await finished.future.timeout(const Duration(minutes: 2));
        } finally {
          await ad.dispose();
        }
      } finally {
        _presenting = false;
      }
    } on Exception {
      // Natural navigation proceeds on NO_FILL or SDK failure.
    }
  }
}
