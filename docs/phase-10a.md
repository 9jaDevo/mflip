# Phase 10A · friend challenges

## Local build and hosting

Use the locked Flutter toolchain from Phase 9. The Android, HPE and iOS app still starts at lib/main.dart. For the web artifact run

```sh
flutter pub get --enforce-lockfile
flutter build web --release --no-web-resources-cdn --pwa-strategy=none -t lib/challenge_main.dart
```

Serve the generated build/web directory with server/wallet/http.mjs under the existing isolated environment gates. Keep assets/levels/levels_1_to_20.json available to the Node process. Serve from the origin root. Restart the adapter with each build. The adapter delivers compressed static resources, canonical metadata and challenge data in the first HTML response. The public host should expose only GET /c/{id}, the listed static assets and the preview. Do not expose private wallet routes through a public hosting rewrite. The existing HTTP process still requires emulators or explicitly isolated QA configuration. No production deployment is included.

The authenticated native creator uses MFLIP_CHALLENGE_URL (HTTPS origin, debug permits local loopback) or the configured QA wallet client. It sends the current Firebase ID token to POST /challenges. Never forward bearer tokens through redirects. An authenticated challenger is required, visitors need no account. Canonical links always use https://play.mflipgame.com/c/{id}. For local browsing replace only the origin. Do not share QA links publicly.

## Rules and privacy

Version 1 stores a server snapshot of the campaign level with a 60-second clock, the original seed, name, match points, maximum combo and misses. Heat, tutorial hints, inventory, Assist and continues do not transfer. The gameplay clock starts after the initial peek. Clearing within time and moves wins. Both scores show match points before move and time bonuses. The reference is unverified and may come from an assisted or boosted campaign. No competitive result, entitlement or wallet credit follows from it. The web game owns a transient session with no save or sync. The browser uses procedural sprites and synthesized effects after Play. Flutter registers bundled web plugins, including the local purchase mapping script, without configuring purchases. Flutter may fetch default and fallback fonts from Google. Review font hosting and privacy before launch.

Two independently random 192-bit identifiers separate public challenge lookup from referral attribution. Anyone with a link can read the public details for seven days. Expiry is enforced on lookup. No raw UID is embedded. Before production, configure storage cleanup, creation quotas, abuse reporting, name moderation, HTTPS and cache policy. Do not log private identifiers or tokens.

## Attribution and settlement gates

Set MFLIP_PLAY_URL, MFLIP_IOS_URL and MFLIP_PC_URL only to approved published destinations via web build dart-defines. Missing or rejected destinations show coming soon. Explicit clicks carry campaign and referral parameters. Google Play also receives the encoded referrer. Passing a parameter does not prove an install.

Ledger.settleReferral is internal only. There is deliberately no client proof writer, browser claim route or production grant trigger. A trusted verifier must bind the invite to a verified new installation, stable provider identity, durable device identity and the correct inviter. It must verify a subsequent native Level 1 clear for the same UID and installation before invoking settlement. Local campaign documents, anonymous UID alone, client device IDs, query parameters and browser scores are insufficient. Reject unprovable attribution. Device and provider identity hashes must survive reinstall. Deduplication receipts must outlive the invitation. Both wallets receive 250 promotional coins and one Flash in one transaction. Paid and local balances remain separate. Keep real attribution, account verification, anti-abuse and store QA as release gates.

Run server tests in server/wallet with npm test. To also run the synthetic evidence transaction race, start an isolated Firestore emulator on 127.0.0.1:8917 and set FIRESTORE_EMULATOR_HOST=127.0.0.1:8917 and MFLIP_REFERRAL_EMULATOR=1. The test uses a fresh demo project. No real users or purchases are involved.

For load QA measure the mflip-playable performance mark from navigation start, once in a fresh browser context and once on repeat navigation. The mark follows the frame where Flame is ready for Play. It excludes the intentional peek. Record browser, network shaping and machine load. Local timings cannot establish production CDN or in-app browser latency. Verify actual preview caches, app handoff, Safari and store attribution separately. Preserve all previous release gates.
