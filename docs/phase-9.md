# Google Play Games on PC QA

mFlip uses the shared Android App Bundle. Platform attribution comes from Android's HPE system feature. The layout adapts separately to window size and mouse input. Landscape Android phones retain Android attribution.

## Local package audit

```sh
flutter pub get --enforce-lockfile
flutter build appbundle --release
bash scripts/verify_aab_abis.sh build/app/outputs/bundle/release/app-release.aab
java -jar bundletool.jar dump config --bundle=build/app/outputs/bundle/release/app-release.aab
java -jar bundletool.jar dump manifest --bundle=build/app/outputs/bundle/release/app-release.aab --module=base
```

On Windows, use Git Bash or run the verifier directly with `java scripts/VerifyAabAbis.java <bundle>`. Use a local JDK 17 or newer. The verifier checks each 64-bit ELF architecture, every LOAD segment's 16 KB alignment and bilateral coverage for additional native libraries. Use Flutter’s full Android target set so that the ARMv7 libraries included by Android plugins have matching Flutter binaries. The verifier rejects partial ABIs. Confirm `PAGE_ALIGNMENT_16K` using bundletool and use `zipalign -c -P 16 -v 4` on the generated APKs.

The merged manifest includes an inherited foreground-service permission from AndroidX WorkManager. mFlip does not invoke a foreground service for gameplay. Check the WorkManager paths on the PC target because Google lists foreground-service permission as unsupported there.

## Runtime QA

Use the [Google Play Games on PC developer emulator](https://developer.android.com/games/playgames/pg-emulator). Select raw mouse input in its developer options. Save a screenshot of the developer emulator and record the selected graphics stack. Before calling any run a PC result, confirm the feature on the selected target:

```sh
adb -s DEVICE shell pm has-feature com.google.android.play.feature.HPE_EXPERIENCE
```

Test a bundle-derived APK for launch, mouse-click and hover, wheel navigation, resizing, Shop, Profile, Achievements, Daily Vault and settings. Review Android logcat after launch for the Flutter renderer reported by the device. Test provider sign-in and clean-instance recovery separately with the approved unpublished mFlip QA app and its established signing identity. Keep the profile and local save isolated from production. Google lists Firestore as unsupported in the [PC compatibility guide](https://developer.android.com/games/playgames/pc-compatibility). Treat PC cloud-save recovery as a release gate and verify it on the provider target. The shared local save remains available offline.

## Continuous soak

Run the standalone profile harness on the HPE target for at least 20 continuous minutes. The harness uses actual Flame gameplay and the approved engine, with confined Level 10 and 15 fixtures, and no provider credentials.

```sh
flutter run --profile -d DEVICE -t integration_test/pc_soak_test.dart --dart-define=MFLIP_SOAK_MINUTES=20
```

- Alternate Levels 10 and 15, start new runs repeatedly and record every transition. Trigger multiple real swaps and Flash Peeks on each boss. Exercise one win or loss and subsequent retry on each level.
- During flips, Flash and boss telegraphs, try clicking several other vaults and holding the hotkeys. Observe that the board, moves and booster resources settle only for eligible actions. Use Escape during a run and verify the timer and input on resume.
- Resize several times while playing, including 2560 × 1440 and a smaller 16:9 window. Record any visual defects, freezes, crashes and input problems with timestamps.
- Save the `MFLIP_PC_SOAK_SAMPLE` and `MFLIP_PC_SOAK_RESULT` log lines. The harness reports RSS, frame interval median and p95, FPS, run counters and reconciliation mismatches. Flip and swap intervals are labelled at timing callback delivery, so those subsets are approximate. Keep the app in active play so idle and suspended gaps do not dominate the aggregate. Use a device graphics trace to validate active frame pacing if batching obscures it.
- Keep the installed app's renderer information with the capture. Review logcat and the host emulator logs for crashes or graphics errors. Keep physical Android performance as a separate release check.

## Widget evidence

The desktop widget tests can save Flutter renders at 2560 × 1440 and 960 × 540 when `MFLIP_PC_WIDGET_SHOTS` is set to an output directory. Set `MFLIP_PC_WIDGET_FONT` to a local Roboto TTF and `MFLIP_PC_WIDGET_ICONS` to the Flutter SDK Material Icons font to render text and icons in the captures. These images verify layout and interaction states using fixtures. They provide no graphics backend, Windows runtime or performance evidence.


## PC campaign synchronization

HPE selects the authenticated campaign HTTP repository before creating a Flutter Firestore instance. Mobile retains its existing Firestore repository. Firebase Auth and Play Games recovery still establish the same UID. The shared Android bundle retains the Firestore plugin and its Firebase registrar for mobile. The startup and recovery audit found no other direct app-side Firestore access.

Set `MFLIP_PC_CAMPAIGN_URL` to the origin of the isolated QA settlement service. The client requires HTTPS, except for the loopback HTTP URL when Firebase emulator mode is configured. A missing URL or a failed request leaves local progress available. A later save or foreground refresh can retry. The server verifies the Firebase bearer token and derives the target document from its UID. The same Firestore transaction merges the campaign fields with the current document. Wallet, inventory and entitlements are outside this endpoint. As with mobile campaign saves, these progression records do not establish competitive or economic eligibility.

For local device QA, start the Auth and Firestore emulators and the existing wallet HTTP server as described in [Phase 6A](phase-6a.md). Reverse ports 9099, 8080 and 8787 on the appropriate test devices. Use `MFLIP_FIREBASE_EMULATOR_HOST=127.0.0.1` and `MFLIP_PC_CAMPAIGN_URL=http://127.0.0.1:8787` in the isolated build. Sign in as the same test user on both devices and confirm that a mobile save is recovered on HPE and an HPE save returns to Android. Repeat with an independent identity and replay an older snapshot.

The release manifest merger attributes `FOREGROUND_SERVICE` and `SystemForegroundService` to AndroidX WorkManager 2.7.0. Gradle traces WorkManager to Google Mobile Ads via `play-services-ads-api` 24.1.0. The app's source has no foreground-service calls, mFlip keeps its rewarded-ad path disabled on HPE, and PC campaign recovery uses a normal HTTPS request. Keep the shared manifest for mobile. Confirm the dependency's remaining runtime paths before certification, since [Google lists foreground services as unsupported on PC](https://developer.android.com/games/playgames/pc-compatibility).
