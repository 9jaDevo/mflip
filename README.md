# mFlip — Vault Rush

mFlip is a cross-platform fantasy memory game built with Flutter and Flame. Vault Rush brings its relic matching and rotating guardians to an esports booth in a 75-second round. A fan can play immediately, then pass the same starting board to the next challenger.

**[Play Vault Rush now](https://play.mflipgame.com/vault-rush/)** · [Standalone event source](https://github.com/9jaDevo/mflip-vault-rush) · [Wider mFlip product](https://mflipgame.com/game/) · [AI workflow story](https://github.com/9jaDevo/mflip-vault-rush/blob/main/AI_SHOWCASE.md)

![Vault Rush guardian rotation in the desktop build](hackathon/vault-rush/media/sentinel-telegraph.png)

## Mobile gameplay

The Flutter campaign includes themed worlds, original guardians, local progression and achievements. Players match relics, handle vault modifiers and adapt to guardians that move the board. The competition entry uses local saves. It does not initialize live accounts, commerce, ads or telemetry.

## Run locally

Use Flutter 3.38.5 or newer with Dart 3.10.4 or newer. Use Node.js 24 for the website. The commands start in the repository root unless specified.

| Experience | Instructions |
| --- | --- |
| Campaign on Chrome | Run **flutter pub get --enforce-lockfile** and **flutter run -d chrome**. |
| Campaign on an Android emulator | Run **flutter run -d emulator-5554** after **flutter pub get --enforce-lockfile**. Substitute the ID reported by **flutter devices**. The demo uses a separate application ID. |
| Vault Rush | In **hackathon/vault-rush**, run **npm run build** and **npm run serve**. Open http://127.0.0.1:4178/vault-rush/. |
| Browser challenge | Run **flutter build web --release --target lib/challenge_main.dart --output build/challenge-demo --no-wasm-dry-run** and **node demo/serve.mjs**. Choose the local challenge at http://127.0.0.1:4184/. |
| Sponsor Studio preview | At http://127.0.0.1:4184/ select Sponsor Studio to see the three illustrative placements. |
| Marketing site preview | In **website**, run **npm ci**, **npm run build** and **npm run preview**. Open http://127.0.0.1:4127/. |

The loopback demo server uses a fixed synthetic campaign challenge and real Flutter challenge gameplay. The Sponsor Studio preview uses fictional branding. It has no registration, booking or payment functions.

## Architecture and tools

The Pure Dart engine owns board state, phases and guardian turns. Flame renders the campaign and Flutter browser challenge. Vault Rush uses the engine through a small Dart-to-JavaScript adapter. The local demos use a loopback Node server, and the marketing site uses a Next.js static export. See the [event architecture](hackathon/vault-rush/ARCHITECTURE.md).

IntelliJ IDEA supported code navigation and source control. Codex assisted repository analysis, implementation, debugging and targeted verification. The submission video shows Codex inspecting the guardian logic and running the browser regression in IntelliJ. [AI workflow story](hackathon/vault-rush/AI_SHOWCASE.md)

## Verification

Run **dart run tool/check_engine_boundary.dart**, **flutter analyze** and **flutter test**. In **hackathon/vault-rush**, run **npm ci**, **npx playwright install chromium**, **npm run build** and **npm test**. The browser suite covers repeatable boards, guardian rotation, keyboard and touch, reduced motion and timeout.

## Platform availability

| Platform | Status |
| --- | --- |
| Browser | Vault Rush, the marketing site and campaign challenges with valid shared links are live. |
| Android | Internal verification exists. Public store availability has not been verified. |
| iOS and Google Play Games on PC | Public availability remains unverified. |
| Sponsor Studio | The hosted product has a public landing experience. This source edition demonstrates placements locally. |

Code and assets have separate disclosure considerations. See the [MIT license](LICENSE) and [asset notes](ASSET-NOTICES.md).

## Vault Rush Arena booth mode

The competition checkout now includes a separate local Arena player station, tournament and daily standings, standalone spectator screen and laptop-only organizer controls. Use Node.js 22+, run **npm run build** and **npm run arena** in **hackathon/vault-rush**, then open http://127.0.0.1:4180/vault-rush/arena/. The build includes the original Vault Rush route. The Arena API, game engine and leaderboard run entirely on the booth laptop. See [Arena setup, fair-play rules and offline operation](hackathon/vault-rush/ARENA.md). The Arena browser and endurance suites run with **npm test**.
