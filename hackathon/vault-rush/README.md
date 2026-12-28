# mFlip · Vault Rush

Vault Rush is a free browser memory challenge for esports booths and event queues. Study twelve vaults, match six relic pairs, and outwit the Runic Sentinel before the 75-second clock runs out. Pass the same board to another player and compare scores in person.

**Play** — https://play.mflipgame.com/vault-rush/

## Play a round

1. Select **Start Vault Rush** and remember as many pairs as you can during the opening peek.
2. Open two vaults. Consecutive matches build a combo. Tap the frosted vault once to break the ice before opening it.
3. Watch the Sentinel’s numbered warning. Each marked relic moves to the next numbered vault and the last moves back to the first.
4. After the round, replay the same board, deal a new board or copy a non-expiring link to the starting board.

Use touch, mouse, or Tab and Enter. Arrow keys move between vaults. A round finishes when you find all pairs, run out of time or use all your moves. The session best is local to each board. This edition uses no sign-in, ads, payment, rankings, account data or service endpoints.

## Run locally

Install [Dart 3.10+](https://dart.dev/get-dart) and [Node.js 22+](https://nodejs.org/).

```sh
npm run build
npm run serve
```

Open http://127.0.0.1:4178/vault-rush/. The build uses no npm runtime packages and needs no service configuration. Serve the generated files in **dist/** using any static HTTP host. The local server is for development.

## Verify

```sh
dart analyze src
dart format --output=none --set-exit-if-changed src
npm ci
npx playwright install chromium
npm run build
npm test
```

The browser test completes the board using the same controls a player uses, checks score and replay, verifies the exact copied URL, and covers touch, reduced motion and timeout in a mobile viewport. Run **npm test -- --capture** for screenshots and a browser recording under **evidence/**. If needed, set **CHROME_PATH** to a local Chrome or Chromium executable.

## Architecture

The Dart engine is the authority for reveal eligibility, paired state, cue identity, scoring, the clock and deterministic guardian swaps. A thin Dart-to-JavaScript bridge emits public board state with closed relics masked. The semantic HTML presentation handles focus, controls and restrained visual feedback. Only a non-secret starting seed is carried in a share URL. See [architecture](ARCHITECTURE.md) and the [AI workflow case study](AI_SHOWCASE.md).

## License and artwork

[MIT](LICENSE). See [asset and tooling notices](NOTICES.md). Vault Rush is an independent hackathon entry by EC Limited.

## Screenshots

![Numbered Sentinel swap cue in the desktop build](media/sentinel-telegraph.png)

![Vault Rush in a mobile browser viewport](media/mobile-touch.png)

## Product context

[Explore the wider mFlip product](PRODUCT.md), including the campaign, guardians, progression, cloud recovery, browser challenges and cinematic website. Vault Rush is the fully sourced event experience for judges.

## Arena · Offline booth competition

Arena is a separate local route alongside the original static game. The laptop runs one challenger station and a read-only spectator screen. Daily Challenge uses the same board for the current UTC day. Event Tournament uses the organizer’s chosen board and session. Free Play uses a fresh board and leaves the standings alone.

```sh
npm run build
npm run arena
```

Open [the player station](http://127.0.0.1:4180/vault-rush/arena/), [the fullscreen display](http://127.0.0.1:4180/vault-rush/arena/display/) or [the organizer console](http://127.0.0.1:4180/vault-rush/arena/organizer/). For a second device on a trusted LAN, start with `npm run arena -- --lan` and open the LAN display URL printed by the service. The two devices can use Ethernet or a local hotspot with its internet connection disconnected. A second monitor on the same laptop needs no network connection.

Scores persist in `arena-data/results.json`. Keep that directory with the booth package and back it up after stopping the service. It contains entered nicknames and results and should remain local. See [Arena operations](ARENA.md) for portable startup, organizer access, ranking and recovery.
