# Phase 13 • Branded social cards

## Scope and evidence

The clean main baseline was `1557445bf03c3e1086dc5a6c30dc20321d6bcafa`.
The annotated phase-12-backend-sponsors tag and remote main resolved to that
commit. GitHub Actions run 51168760315 passed with 182 Flutter and 39 server
tests. Phase 13 received technical and visual acceptance. Production gates
from Phase 11B and Phase 12 continue to apply.

## Design and implementation

One Flutter picture recorder paints 1080 × 1350 or 1080 × 1080 pixels
independently of the mounted Flame surface. The preview displays the resulting
PNG. It uses the campaign chapter palette, cached crypt drawing routines,
vault sprites, boss portraits, engraved crest, medals and seasonal icons.
The chapter and accomplishment are primary. A fitted single-line treatment
keeps large level IDs and names intact. Portrait cards can show up to four
earned Gold and Platinum medals. Compact layouts omit secondary medals when
space is needed for the result or title.

Campaign cards are voluntary after boss clears or standard personal records.
An assisted boss clear is labelled and has no challenge. The unlock notice
offers sharing outside active gameplay, with a repeat entry in the earned
gallery. Profile and active title actions use the existing profile snapshot.
The title clock and humor setting gate access. A completed, non-practice
browser challenge offers an unranked visitor card using match points only.

The account session, UID, deletion state, achievement ownership and title
validity are checked during preparation and while previewing. Profile display
names have no approved public-name flag yet. The default public alias is
VaultHunter. The renderer accepts a reviewed alias for fixtures and future
public-name integration. Private account data and wallet fields stay outside
the card. Exported copies already in other applications cannot be revoked.

One preview serializes actions. Old image cache entries are evicted, native
graphics objects disposed and browser object URLs revoked. Android uses an
unexported, grant-only content provider, an unpredictable URI and one
read-only in-memory stream source with a two-minute limit. Cancellation and
account deletion clear its buffer. Android Save uses the document picker,
and reports success after closing the output stream. iOS presents an image
and caption through UIActivityViewController, including an iPad anchor.
Browser downloads report initiation. Destinations may drop caption text.

## Challenge and attribution

The existing authenticated challenge client supplies a canonical
`https://play.mflipgame.com/c/{challengeId}` link for eligible campaign
results. A shared request builder carries version, level, seed, match points,
combo, misses and alias. The invitation describes a 60-second browser board.
Native totals can include time and move bonuses. Only unverified match points
are the browser reference. The caption, encoded QR and visible URL share one
validated value. The server enforces the seven-day lifetime. A missing
service, invalid response or timeout leaves an image-only fallback. Assisted
clears, profile showcases, achievement cards, seasonal titles and browser
visitor results are intentionally image-only. A browser visitor result does
not issue a new challenge or reuse the original challenger's attribution.

The existing six-character direct aliases, first eligible attribution,
cross-funnel receipts, trusted install and native Level 1 verification remain
in force. The mutual award is 250 promotional coins and one Flash Peek each.
No card or sharing action grants referral credit.

## Completion and analytics

The mobile preview emits consent-gated `share_card_generated` after successful
rendering, deduplicated per preview. Parameters are the trigger kind and
optional catalog title ID. Link and identity data stay out of analytics.
Local UI outcomes distinguish handoff, cancellation or unconfirmed selection,
save, download request and failure. Existing web funnel events keep their
original meaning.

The existing `m_flex_starter` Bronze entry is worth 10 points in the
28-item, 1,090-point catalog. Android uses the system chooser's selected
component callback for a live share. iOS requires a completed eligible
activity. These signals establish a platform handoff, with public posting
and recipient delivery outside the evidence. Rendering, copying, saving,
cancellation and failure give zero points. The account-free browser has no
achievement writer. The existing tracker, local persistence and offline
achievement queue handle the native award.

## Isolated runtime evidence

QA images and logs are outside version control in `%TEMP%/mflip13`.
The isolated QA entry point used the application renderer, preview and
native adapters with synthetic accomplishments. The example challenge ID
was issued and resolved by the local Phase 10A server module. Its URL is
for decoding tests only. Public challenge hosting remains gated.

| Example | Local PNG |
| --- | --- |
| Runic Sentinel, Sunlit Crypt | sentinel.png |
| Level 120 Obsidian Warden, Cobalt | warden.png |
| Platinum mFlip Champion | platinum.png |
| mMonthly Sovereign | title.png |
| Profile showcase | profile.png |
| Long reviewed QA alias, Level 2147483647 | record.png |
| Square Sentinel | square.png |

- Samsung SM-A127F. The native chooser was cancelled first. A subsequent
  selection of a local QA receiver handed off a decoded 1080 × 1350 image
  and the exact caption URL. The tracker reported mFlex Starter. Evidence
  includes phone-run.png, cancel-result.png and received.png.
- Official Google Play Games developer emulator. HPE feature confirmed.
  The unavailable share path exposed copy and save controls. Link copying
  succeeded and the picker wrote a decodable 1080 × 1350 PNG to Android
  guest Downloads. Windows-host file visibility remains unverified.
  See pc-check.png, pc-copy.png, hpe-picker.png and hpe-saved.png.
- Chrome. A local release web build with an isolated challenge and locally
  supplied Flutter Roboto font response completed Level 1 and downloaded
  browser-card.png. See web-win.png and webpreview.png. Native Web Share
  target acceptance and Safari remain external checks.
- Independent PNG decoding and jsQR confirmed both sizes and exact link
  matching, including the guest export. PNG chunks contained only image,
  color and encoding information. The app writes no temporary PNG files.
- iOS 15 configuration and source reviewed. Xcode build, physical activity
  completion, cancellation and third-party destination behavior remain open.
  No real social posts, public callbacks or production services were used.

## Verification

- Flutter regression passed 186 of 186, including four new tests for public
  aliases, hidden badges, caption accuracy, PNG rendering, stale accounts,
  cancellation, failure and idempotent achievement credit.
- Server regression passed 39 of 39 with Firestore emulator coverage,
  including the existing challenge and referral contracts.
- Static analysis, formatting, enforced dependency lockfile, Pure Dart
  engine and SDK boundary checks passed. The only new dependency is qr 3.0.3.
- The first combined debug APK packaging attempt failed at packageDebug.
  Separate ARM64 and x86_64 QA builds succeeded. Device checks used these
  isolated APKs. A subsequent defensive check rejects late chooser callbacks
  after the image source expires. Runtime checks did not exercise this timeout.
  The regular application entry point then built successfully for both ABIs
  with the isolated package name. The QA preview apps and local receiver
  were uninstalled after capture.

## Affected files

- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/mflip/game/CardExport.kt`
- `android/app/src/main/kotlin/com/mflip/game/MainActivity.kt`
- `docs/phase-13.md`
- `ios/Runner/AppDelegate.swift`
- `lib/features/challenge/browser_game.dart`
- `lib/features/challenge/share_challenge.dart`
- `lib/features/gameplay/gameplay_screen.dart`
- `lib/features/profile/achievements_screen.dart`
- `lib/features/profile/player_profile.dart`
- `lib/features/profile/seasonal_title_badge.dart`
- `lib/features/profile/vault_art.dart`
- `lib/features/share/export_web.dart`
- `lib/features/share/preview.dart`
- `lib/features/share/share_card.dart`
- `lib/services/account_lifecycle.dart`
- `lib/services/card_export.dart`
- `pubspec.lock`
- `pubspec.yaml`
- `test/widgets/share_card_test.dart`
