# mFlip

A 2.5D mystery-box and vault matching puzzle game, built with **Flutter + Flame + Rive** (Dart).

Built for the Cloud9 x JetBrains *Sky's The Limit* Hackathon 2026 (Event Mini Game category).

> **Status: Phase 2, core matching engine.** The Pure Dart engine implements seeded
> boards and matching. The app still boots into the Phase 1 placeholder 3x2 grid.

## Architecture

mFlip has four strictly separated layers. Dependencies point inward, toward the engine.

| # | Layer                        | Path                          | Notes                                    |
|---|------------------------------|-------------------------------|------------------------------------------|
| 1 | Pure Dart Logic Engine       | `lib/engine/`                 | No Flutter, Flame, Rive, Firebase or I/O |
| 2 | Presentation & Juice         | `lib/game/`                   | Flame components, VFX, audio, haptics    |
| 3 | Flutter Feature UI           | `lib/features/`               | Screens and Riverpod state               |
| 4 | Persistence, Sync & SDKs     | `lib/data/`, `lib/services/`  | Storage, cloud sync, platform SDKs       |

The engine boundary is documented in [`lib/engine/engine_boundary.dart`](lib/engine/engine_boundary.dart).
It is enforced by [`tool/check_engine_boundary.dart`](tool/check_engine_boundary.dart),
which runs in CI and inside `flutter test`.

The engine returns ordered events from commands. Pass each event's animation
cue back to its matching completion method. Supply gameplay elapsed time with
`advanceTime`; the timer starts after the initial peek and includes flip,
mismatch hold, and Flash time. Assist Mode disables the timer.

```
lib/
  engine/    fsm/ models/ levels/ scoring/
  game/      components/ vfx/ audio/ haptics/
  features/  gameplay/ saga_map/ shop/ daily/ leagues/ settings/
  data/      local/ cloud/ models/
  services/  ads/ iap/ analytics/ play_games/ platform/
assets/      rive/ audio/ levels/ images/
test/        engine/ data/ widgets/
```

## Getting started

Requires Flutter **3.38.5** (Dart 3.10.4) or newer.

```sh
flutter pub get
dart run tool/check_engine_boundary.dart
flutter analyze
flutter test
flutter run
```

## Platform baselines

| Platform                                   | Baseline                                                                 |
|--------------------------------------------|--------------------------------------------------------------------------|
| Android                                    | `com.mflip.game`, compileSdk 36, targetSdk 36, minSdk 24, NDK r28 (16 KB pages) |
| Google Play Games on PC                    | Same AAB as Android: x86_64 ABI kept, touchscreen not required           |
| iOS                                        | iOS 15.0 minimum (Podfile + Xcode project)                               |
| Web                                        | Planned; the engine is kept platform-agnostic for it                     |

## Layouts

The gameplay stage letterboxes to **9:16** in portrait and **16:9** in landscape or widescreen,
centered in the safe area.

## License

[MIT](LICENSE) © 2026 Akinwumi Michael
