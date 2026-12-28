# Arena operations

## Start a booth

Use Node.js 22 or later. With the prebuilt portable ZIP, extract the directory and run `node tool/arena.mjs`. It already contains both compiled Dart bundles and all browser art. Download the archive and install Node before disconnecting from the internet. A source checkout can create the same assets with Dart 3.10+ and `npm run build`. Neither runtime depends on npm downloads, Firebase, an external API, or an internet connection.

Open the player, display and organizer links printed by the service. The original game also works locally at `http://127.0.0.1:4180/vault-rush/`. For a second screen on the same laptop, use the local display URL in a separate browser window. For a second device, connect both devices to the same isolated router, Ethernet segment or laptop hotspot. Run `node tool/arena.mjs --lan` and use the printed LAN display link. Permit inbound TCP 4180 on the private event network only if the host firewall requires it. Do not expose this service on the internet. Wi-Fi is optional, and external internet access is unnecessary in both setups.

## Operate the station

Open the organizer route on the booth laptop and enter the fresh per-process code printed in its terminal. Keep the code off the spectator display. The organizer can set today's UTC board seed, make a tournament with its own name and seed, set the 5–120 second reset delay, pause new rounds, moderate a nickname from the chosen board, and export all saved results. A reset requires typing **RESET** and applies only to the selected board. A board change or new tournament preserves earlier records for CSV export. A currently active round must finish before editing or resetting a competition.

A player enters a nickname and selects Daily Challenge, Free Play or Event Tournament. The station accepts one round at a time. The game applies a short opening peek, followed by a 75-second clock. The next player gets a blank nickname field, a clean board and reset counters. The spectator page uses the current Daily Challenge by default. Add `?mode=event` to follow the current tournament.

## Ranking and operations

Only Daily and Tournament are ranked. Each distinct board ID contains the rules version, mode, day or tournament ID, and seed. A tournament uses its own ID even when it shares a seed with the Daily Challenge. The order is highest score, clear before non-clear, most matched pairs, then best combo. Equal performance shares a rank. Rank numbering skips tied positions and the top 10 display slots order exact ties by earlier settlement. An entry uses the best result for the case-insensitive nickname. Same-nickname attempts can belong to different people, so ask booth players to use distinct nicknames.

Combo points use the original scoring engine. A clear adds the original remaining-move and remaining-time bonus. Timeout and move exhaustion close a valid round and record the earned match score. Free Play rounds never write to standings or the CSV.

## Recovery and limits

A disconnected station keeps its round capability in that browser tab. While disconnected, the booth clock continues. Reconnect to the same service to resume or see the settled result. A spectator keeps its last table and refreshes when the connection returns. Restarting the service reloads settled scores and competition settings. An unfinished round is abandoned if the service itself stops or the laptop reboots. If a disk save fails, the terminal result stays in memory and is retried while the process is up. Make sure the data directory remains writable.

Run one service per data file. Stop the service before moving, backing up or restoring the file. Use `ARENA_DATA` to choose an existing local file path, or leave the default `arena-data/results.json`. After the event, retain only the nickname data the organizer actually needs. The store has a 10,000 ranked-result limit. Export the CSV and reset standings as needed for longer operation.

Organizer pages and APIs are loopback-only. State changes require the organizer code and a same-origin request. The player controls require an opaque in-tab round capability. The booth service is plain HTTP on a trusted local network, so other devices on that network may observe traffic, and a knowledgeable player could automate legal inputs or record the opening peek. Scores are suitable for a supervised booth. A physical venue rehearsal should validate the chosen firewall, display, input hardware and LAN arrangement.

## Review and later release

Run `npm test` from this directory after building. Use `node test/arena-browser.mjs --capture` for review recordings and stills. The test data is temporary and the portable package starts with an empty leaderboard.

Publish a versioned release only after acceptance. Keep the currently hosted static game as it is. The booth package is the supported Arena distribution and needs no new hosting. If a separate public preview is later approved, review that as a distinct deployment. The organizer service and event data stay on the booth laptop.
