import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/cloud/firebase_sync.dart';
import 'data/local/save_session.dart';
import 'data/repositories/http_services.dart';
import 'features/sponsors/sponsor_experience.dart';
import 'services/device_platform.dart';
import 'services/monetization/admob_service.dart';
import 'services/monetization/monetization_session.dart';
import 'services/monetization/revenuecat_catalog.dart';
import 'services/monetization/wallet_client.dart';
import 'services/telemetry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final device = await DevicePlatform.detect();
  await _startSession(device);
}

Future<void> _startSession(DevicePlatform device) async {
  final saves = await SaveSession.open();
  const useAds = bool.fromEnvironment('MFLIP_QA_ADS');
  const endpoint = String.fromEnvironment('MFLIP_QA_WALLET_URL');
  const key = String.fromEnvironment('MFLIP_RC_TEST_KEY');
  MonetizationSession? monetization;
  if (!kReleaseMode &&
      (useAds || endpoint.isNotEmpty) &&
      (device == DevicePlatform.pc || await AdMobService.supported())) {
    final uri = FirebaseWalletClient.qaEndpoint(endpoint);
    monetization = MonetizationSession(
      saves,
      platform: device,
      ads: AdMobService(
        enabled: useAds && device != DevicePlatform.pc,
        ios: defaultTargetPlatform == TargetPlatform.iOS,
      ),
      wallet: uri == null ? null : FirebaseWalletClient(uri),
      catalog: key.startsWith('test_') && uri != null
          ? RevenueCatCatalog(key)
          : null,
    );
  }
  final origin = HttpServices.configuredOrigin(endpoint, emulator: true);
  final services =
      !kReleaseMode &&
          const bool.fromEnvironment('MFLIP_SPONSOR_QA') &&
          origin != null &&
          ['127.0.0.1', 'localhost'].contains(origin.host)
      ? HttpServices(origin, () => currentPlayerToken(saves.identity?.uid))
      : null;
  runApp(
    ProviderScope(
      key: ObjectKey(saves),
      child: MFlipApp(
        sponsors: services == null
            ? null
            : SponsorExperience(
                services,
                contests: services,
                profiles: services,
                telemetry: MobileTelemetry.events,
                close: services.close,
              ),
        saves: saves,
        monetization: monetization,
        device: device,
        onAccountReset: () => unawaited(_startSession(device)),
      ),
    ),
  );
  unawaited(saves.persist());
  unawaited(_connect(saves, monetization, device));
}

Future<void> _connect(
  SaveSession saves,
  MonetizationSession? monetization,
  DevicePlatform device,
) async {
  try {
    saves.cloud = await configureFirebase(device: device);
    await MobileTelemetry.configure(device);
    await saves.sync();
    await monetization?.refresh();
    await monetization?.recoverAction();
    await monetization?.recoverReward();
  } on Exception {
    // Local gameplay remains available when Firebase cannot initialize.
  }
}
