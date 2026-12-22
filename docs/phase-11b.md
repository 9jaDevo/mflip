# Phase 11B release readiness

Phase 10D checkpoint: 83105efd5d7115bdad72828909aa34318a0ad928 (phase-10d-endless-adaptive). The [accepted CI run](https://github.com/9jaDevo/mflip/actions/runs/51101398972) passed 175 Flutter and 36 server tests, including the Firestore emulator suite.

## Evidence carried forward

- Use [Phase 10D](phase-10d.md) for deterministic generation, populated-history scaling, free assistance, timed achievements, versioned save recovery, Android–HPE campaign recovery and Saga Map acceptance.
- Retain the Phase 8 provider evidence for Google Play Games v2 and synthetic wallet recovery. Actual Sidekick, Game Center and Google-hosted competition remain separate provider checks.
- Use [Phase 10A](phase-10a.md), [Phase 10B](phase-10b.md) and [Phase 10C](phase-10c.md) for the browser funnel, ad packaging and referral evidence.
- Use [Phase 11A](phase-11a.md) for the accepted isolated deletion, privacy UI and release-pipeline work. Production account lifecycle operations and symbolication still require verification.

## Remaining launch requirements

| Area | Remaining checks before release |
|---|---|
| Performance | Meet the sustained Android target on representative hardware. Verify active flips, peeks, boss swaps, save durability and sync. Resolve reproducible HPE stalls and complete the zero-freeze gate. Retain profile and release evidence by SHA. |
| Android distribution | Validate the upload certificate against Play App Signing. Use an optimized build with the approved production configuration. Confirm target API and ABI coverage and retain per-build R8 mapping and symbols. Check account-specific Play Console testing and production-access requirements before any submission. |
| iOS | Run the build-only workflow on macOS. Confirm current Xcode and submission SDK requirements against Apple documentation at submission time. Validate iOS 15 fallback, physical device behavior, entitlements, provisioning, SDK privacy manifests and signatures, signing and dSYMs. Test TestFlight only with separate approval. |
| Account lifecycle | Verify native Sign in with Apple and current-account credential revocation in isolated iOS QA. Verify provider cleanup, external deletion identity proof, resumable production cleanup and financial retention policy. Preserve UID-bound settlement safeguards. |
| Ads, billing and telemetry | Finish the documented provider gates for sanctioned ads, real store sandbox billing and refunds, subscription expiry and recovery. Verify consent-off behavior and post-Level-1 ATT. Confirm symbolicated Crashlytics reports and release analytics in isolated QA. |
| Web and acquisition | Approve hosting and public store destinations. Verify Safari and real deferred installation attribution for the web funnel and short aliases before enabling referral rewards. Complete outstanding network-specific ad previews. |
| Campaign and wallet | Exercise migration and dense-history transport against an isolated real provider before rollout. Deploy compatible server and rules first when authorized. Preserve legacy data and the write barrier. Review paid, promotional and local wallet separation. |
| Public compliance | Approve and publish privacy, terms and external deletion pages. Complete Play and App Store declarations based on the exact release build. Verify content rating, SDK disclosures and app-ads.txt as applicable. See the [store launch checklist](../store_assets/LAUNCH_CHECKLIST.md). |
| Controlled beta | Validate human progression and economy balance in controlled beta. Obtain owner approval before configuration changes or release activation. |
| Production | Require separate approval for billing, ads, telemetry, leaderboard and seasonal awards, referral rewards, provider deployment and store submission. |


## Phase 11B runtime method

The temporary profile APK uses package com.mflip.game.qa11b and a synthetic campaign history through Level 499. The driver repeatedly plays Levels 10, 15, 250 and 500 through the production Flame presentation, gameplay FSM, SaveSession and authenticated campaign repository. It records durable repository writes, campaign exchanges, frame intervals, build and raster durations, and reconciliation mismatches. It attempts a tap during locked states and uses a Flash per attempt. Each device uses its own anonymous emulator identity. The endpoint uses the Firebase Auth and Firestore emulators and the existing server handler. Loopback cleartext is scoped to the temporary profile manifest. Initial build and loopback setup attempts were excluded.

## Android QA release build

The API 36 optimized QA AAB built from the accepted SHA with the existing QA signing identity. The workstation's 1 GiB Gradle override first ran out of heap. A per-invocation Gradle override of 3 GiB and two workers completed the build with R8 and produced a fresh mapping file. Bundletool validated the AAB and reported PAGE_ALIGNMENT_16K. The native verifier passed all ten required 64-bit ELF entries. ARMv7 coverage remains present. zipalign passed all eight ARM64 and x86_64 APK splits.

AAB SHA-256 is 93D49F853FE3D2189A88C02D8FF6DFCB705CF573DDAE18AE05C727FDAB54DAE6. Size is 72,734,060 bytes. R8 warned about missing stack-map tables in the existing transitive Amazon Appstore SDK. Provider validation on the actual submission build remains a launch gate.

## HPE resize investigation

The 1.30-second interval was observed immediately after a resize to 2560 × 1440 while R8 was active on the Windows host. The recorded build and raster times of the following frame were 16.56 ms and 8.56 ms. This establishes coincidence with the resize, with no exact attribution for the complete interval. With Gradle finished, another 1440p resize produced a 666.67 ms interval. A guest Perfetto trace captured 333.86 ms in CreateSwapchainKHR on the Impeller Vulkan raster thread, including buffer allocation waits and 93.52 ms in vkAllocateMemory. The app main thread spent about 620 ms sleeping and 29.62 ms running over that interval. Swapchain recreation materially contributed to the shorter resize hitch. No reproducible gameplay or persistence hot spot was established by this trace. Keep the HPE zero-freeze gate open. The earlier Phase 10D one-second interval remains unclassified.

Raw timing and scheduler evidence was retained locally in the Phase 11B temporary work directory.

## Sustained performance results

Both devices completed 1,214 seconds of automated active gameplay. Both reported Impeller Vulkan. The median and tail are Flutter frame intervals. Phase labels come from the state at timing callback delivery and are approximate.

| Measurement | Samsung SM-A127F | Official HPE developer emulator |
|---|---:|---:|
| Frames | 66,504 | 67,997 |
| Mean FPS | 54.75 | 55.97 |
| Median / p95 / p99 frame interval | 16.654 / 33.305 / 33.380 ms | 16.667 / 16.667 / 33.334 ms |
| Longest interval | 316.42 ms | 1,300 ms |
| p95 build / raster time | 9.121 / 12.597 ms | 3.794 / 17.979 ms |
| Flip / boss-swap / Flash sampled frames | 9,080 / 15,698 / 7,791 | 10,979 / 16,002 / 7,872 |
| Boss-swap p95 interval | 16.791 ms | 16.667 ms |
| Local save writes observed | 1,790 | 1,840 |
| Authenticated campaign exchanges observed | 145 | 147 |
| Process RSS at end | 247.4 MiB | 267.8 MiB |
| Wins confirmed by retained logs, minimum | 67 | 64 |

Both began with a successful initial sync. No fatal crashes or campaign sync failures appeared in the retained logs. The Samsung had Android thermal status 3 during sampling, with the highest sampled battery reading at 42.2 °C in the final interval. Its 60 FPS gate remains open. HPE's aggregate meets the prior 30–60 FPS range. The observed 1.30-second interval leaves its zero-freeze gate open. The HPE log also recorded intermittent Android media-player errors near the end. Their impact on sound and their cause need isolated device follow-up.

Logcat truncated each final JSON line after 1,023 characters. Frame summaries and final operation counts were recovered from the retained prefix and periodic samples. Full save and sync latency distributions, per-gap overlap and final reconciliation counters were lost. The trace establishes swapchain work for the reproducible resize hitch independently of those counters. The retained samples establish sustained save and sync activity. Earlier passed reconciliation and cross-device coverage remains the evidence for those specific checks.

## Regression and disposition

Tracked changes are limited to this document. The accepted 175 Flutter and 36 server test results on the verified Phase 10D SHA apply. No source change triggered the amendment's full regression rerun. Git whitespace review passed. The optimized QA release artifact check passed. Both runtime workloads completed. The performance launch gates remain open, particularly the Samsung frame-rate target and the HPE resize stall. No production service or subsequent phase was activated.
