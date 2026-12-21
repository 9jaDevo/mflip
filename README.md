# mFlip

A 2.5D mystery-box and vault matching puzzle game, built with **Flutter + Flame + Rive** (Dart).

Built for the Cloud9 x JetBrains *Sky's The Limit* Hackathon 2026 (Event Mini Game category).

> **Phase 5B** covers Levels 1–20 in Sunlit Crypt and Cobalt Catacombs.
> Open Saga Map before a run or from the results panel. Campaign progress,
> rewards and claims are saved locally. See the [Phase 5B guide](docs/phase-5b.md)
> for resume behavior and Firebase configuration.

See the [Phase 6A QA guide](docs/phase-6a.md) for wallet settlement and provider setup.

## Campaign tuning

The active catalog is [levels_1_to_20.json](assets/levels/levels_1_to_20.json).
The original five-level file remains a regression reference. Coordinates are
zero-based, row-major slot IDs. These are local choices where Blueprint §2.1
gives ranges or leaves quantities open.

| Levels | Moves in order | Starting chains / frost per board |
| --- | --- | --- |
| 6–9 | 27, 27, 26, 26 | 2/0, golden pair at 6 and 13, 0/4, halfway Tremor |
| 11–14 | 34, 33, 33, 32 | 2/2, 2/3, 2/4, 3/4 |
| 16–20 | 36, 35, 34, 32, 36 | 2/5, 3/5, 3/6, 3/7, 2/6 |

Chains stay anchored until an orthogonal neighbor matches. Each has more
unchained neighbors than there are chains, so at least one neighbor has a
free mate even after a swap. Frost travels with the relic. The Warden has
the accepted swap cadence and HP with static starting seals only.

Clearing chapter nodes 3, 7 and 10 opens each corresponding chest for one
claim. Provisional rewards are 150/250/400 coins, one Flash Peek/Boss
Shield/Wildcard respectively and 15/20/30 minutes of Unlimited Vault Keys.
Time stacks from the later of claim time and the previous expiry. Boosters
and key time are persisted locally. No energy gate or booster activation
is included. The golden pair pays once per run on match, including on replays.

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

The vault renderer looks for `assets/rive/vault_box.riv` with artboard
`VaultBox`, state machine `VaultState`, and a default view-model instance.
The instance needs three Number properties:

| Property | Values |
| --- | --- |
| `visualState` | `0` closed, `1` anticipation, `2` opening, `3` revealed, `4` matched, `5` mismatch, `6` Flash |
| `relicIndex` | Zero-based [RelicType](lib/engine/models/relic_type.dart) index |
| `modifierIndex` | Zero-based [SlotModifier](lib/engine/models/vault_slot.dart) index |

Author the opening for 180 ms and the mismatch reveal, shake, and close for
550 ms. Flash remains active for two seconds on the hidden vaults. Flame owns
the completion timing and reconciles the Rive or procedural visual state with
the engine snapshots. The custom Rive file is currently pending.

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
centered in the safe area. Sufficiently wide layouts place the HUD beside the board.

## Boss encounters

Moves count once per resolved pair attempt. During a boss turn, the engine locks
input for a 1.5-second target warning and a 600 ms vault animation. After that
animation, the engine publishes one snapshot with the relocated relics and
modifiers. Three or more targets rotate in a single cycle so each moves once.

Development builds can open an isolated seeded encounter for Level 5, 10, or 15.
For example, this starts Runic Sentinel and shows the Cobalt Catacombs transition
after a win.

```sh
flutter run --dart-define=MFLIP_BOSS_LEVEL=10
```

Runic Sentinel loses one HP for each matched pair. Shield Break appears from a
2.0× multiplier and leaves HP tied to the number of matched pairs. The Obsidian
Warden definition contains its HP and swap schedule. Frost and chain pressure
for the Warden need explicit encounter rules before they can be enabled.

## Release hardening

- [ ] Sustain 60 FPS during active gameplay on representative Android devices.
  Phase 3A averaged 55.6 FPS during flips, matches and combo effects on the
  Samsung SM-A127F in Level 1 Assist Mode.
- [ ] Measure larger boards on physical devices during full-board peeks,
  Flash Peek, vault flips and combo effects.
- [ ] Optionally author final custom Rive artwork and verify it against the
  vault state-machine contract above.

## License

[MIT](LICENSE) © 2026 Akinwumi Michael
