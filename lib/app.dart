import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/local/save_session.dart';
import 'engine/progression/session_progress.dart';
import 'features/events/event_route.dart';
import 'features/gameplay/gameplay_screen.dart';
import 'features/sponsors/sponsor_experience.dart';
import 'game/mflip_palette.dart';
import 'services/device_platform.dart';
import 'services/monetization/monetization_session.dart';

final _eventRoutes = Provider((ref) => RouteObserver<ModalRoute<dynamic>>());

final sessionProvider = Provider((ref) => SessionProgress());

/// Application root for mFlip.
///
/// Expects to be mounted under a `ProviderScope` (see `main.dart`).
/// Opens the Sunlit Crypt gameplay screen.
class MFlipApp extends ConsumerStatefulWidget {
  const MFlipApp({
    super.key,
    this.sponsors,
    this.saves,
    this.monetization,
    this.onAccountReset,
    this.device = DevicePlatform.other,
  });
  final SponsorExperience? sponsors;
  final DevicePlatform device;
  final MonetizationSession? monetization;
  final SaveSession? saves;
  final VoidCallback? onAccountReset;

  @override
  ConsumerState<MFlipApp> createState() => _MFlipAppState();
}

class _MFlipAppState extends ConsumerState<MFlipApp> {
  static const _channel = MethodChannel('mflip/events');
  static _MFlipAppState? _channelOwner;
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.sponsors?.start();
    _channelOwner = this;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'available') await _openEvent();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _openEvent());
  }

  Future<void> _openEvent() async {
    try {
      final link = await _channel.invokeMethod<String>('take');
      if (!mounted || link == null) return;
      final event = PromotionalEvent.parse(link);
      if (event != null) {
        unawaited(
          _navigator.currentState?.push(
            promotionalRoute(RouteSettings(name: link), event),
          ),
        );
      }
    } on MissingPluginException {
      // Platforms without a native link adapter can still play locally.
    } on PlatformException {
      // Invalid platform requests do not change the current screen.
    }
  }

  @override
  void dispose() {
    if (identical(_channelOwner, this)) {
      _channelOwner = null;
      _channel.setMethodCallHandler(null);
    }
    widget.sponsors?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eventRoutes = ref.watch(_eventRoutes);
    return MaterialApp(
      title: 'mFlip',
      navigatorKey: _navigator,
      navigatorObservers: [eventRoutes],
      builder: (context, child) => Focus(
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          final navigator = _navigator.currentState;
          if (event.logicalKey == LogicalKeyboardKey.escape &&
              navigator?.canPop() == true) {
            if (event is KeyDownEvent) unawaited(navigator!.maybePop());
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: child!,
      ),
      home: GameplayScreen(
        sponsors: widget.sponsors,
        progress: widget.saves?.progress ?? ref.watch(sessionProvider),
        saves: widget.saves,
        monetization: widget.monetization,
        routeObserver: eventRoutes,
        onAccountReset: widget.onAccountReset,
        device: widget.device,
      ),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: MFlipPalette.accent,
        scaffoldBackgroundColor: MFlipPalette.letterbox,
      ),
    );
  }
}
