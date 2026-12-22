# Phase 10C · Invite & Earn

Baseline · main at `d1cba4a522d5325ec03780c02b833e052d63b2af`, Phase 11A.
Blueprint v3.1 Section 6.3 governs. The campaign stays at 20 levels. The 28 achievements
still total 1,090 points. Invitations never grant Gamerscore.

## Local verification

Use a disposable `demo-` project with both Firebase emulators on loopback.
Set `GCLOUD_PROJECT`, `FIRESTORE_EMULATOR_HOST`, `FIREBASE_AUTH_EMULATOR_HOST` and
`MFLIP_ENABLE_REFERRAL_QA=true` for `node server/wallet/http.mjs`. Configure
`MFLIP_CHALLENGE_URL` on a debug client with the same emulated Firebase account
(or use the existing QA wallet client). Without that service the screen stays
available and explains the limitation. No production HTTP settlement or proof
writer exists. The flag cannot enable these new authenticated routes on hosted QA.

Build optional practice with
`flutter build web --release --target lib/challenge_main.dart --no-web-resources-cdn`.
Use the local origin and the returned path for testing. Canonical links point
at `https://play.mflipgame.com/r/{alias}`. Never send QA invites to real
contacts. Neither deployment nor DNS changes are part of this work.

- `POST /invites` with an empty JSON object creates or returns the authenticated
  user's direct invitation. All native share channels and Copy Link use the same
  six-character URL. Copy Code copies only the alias. No UID or internal token
  appears in new dashboard responses, practice metadata or new store CTAs.
- `GET /r/{alias}` checks current ownership and revocation before serving
  a small HTML page. `/r/{alias}/play` starts optional browser practice using the
  existing Level 1 rules with a 60-second timer. No fictitious challenger score.
  `/c/{id}` remains the seeded challenge route. No contact access or auto-share.
- The server reads `MFLIP_PLAY_URL`, `MFLIP_IOS_URL` or `MFLIP_PC_URL`. Supply the
  same approved values as build defines for browser play. Unconfigured stores
  show coming soon. Android campaign parameters can accompany the Play referrer.
  Any store parameters, PC handoff or iOS campaign tags alone prove nothing.
  All three platforms need approved attribution and replay-resistant server
  verification before release. No deferred handoff has been certified.
- `POST /invite-code` accepts only `code`. This saves a replaceable hint for the
  signed-in player. The internal verifier can opt into that hint only without
  a provider token and with a verified initial install preceding code submission.
  The verifier must independently establish inviter binding and reject existing
  players. An invalid provider token cannot fall back to another invitation.
- `acceptInstall` is an internal contract for already authenticated provider
  evidence. Only disposable QA data exercises it today. Require app-bound
  first-install proof, a server-resolved owner, independently verified player
  and inviter identities, and approved pseudonymous anti-replay handles.
  Never populate the legacy device field from hardware identifiers, fingerprinting
  or a client-generated assertion. Leave issuance off where this is unsupported.
  First eligible attribution reserves player, identity, install and device keys
  transactionally across both funnels. A reservation is not paid and cannot be
  transferred by replacing a code or deleting an account.
- Pending counts include active accepted installs awaiting settlement. A share,
  click, saved code, campaign document or browser result cannot qualify anyone.
  A trusted native Level 1 verifier must bind its first-clear receipt to the
  same UID and installation, in chronological order before expiry. The existing
  `Ledger.settleReferral` transaction writes two promotional credits, two Flash
  Peeks, inviter totals and duplicate guards together. Paid and local coins are
  untouched. Aggregate counts cover settlements since this schema began. No
  historical estimates or raw friend identities are returned. Refresh to update.
- Server UTC daily caps per account use `MFLIP_REFERRAL_` plus `READS` (240),
  `LINKS` (5), `CODES` (10 including bad guesses), `CHALLENGES` (60),
  `INSTALLS` (20) and `REWARDS` (20). Maximum 32 live pending per inviter.
  These are QA defaults. Review shared-device false positives, expiry during
  throttling, provider retry queues, account farms, fraud rings, public edge
  limits and appeals before release.

## Short aliases and qualification

- Node crypto.randomInt samples six independent symbols uniformly from
  `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`. The 32-symbol alphabet gives 1,073,741,824
  possible public labels. Neither generation nor verification derives an alias
  from player information. Normalize ASCII letters to uppercase and preserve
  the case of legacy opaque URL tokens.
- The authenticated dashboard transaction reads the existing owner pointer
  and reserves the alias index together with the internal 192-bit token record.
  Try at most eight candidates per transaction execution. Exhaustion returns
  503 with no partial writes. Firestore may retry the transaction after a
  conflict. Sessions and devices using the same account receive the same code.
- On first dashboard access an active legacy direct record receives a new
  alias in place. Its existing opaque URL, 12-character hex code, older pending
  installs and saved hints keep the original absolute deadline. Expired or
  disabled legacy records are never revived. Challenge links keep seven days.
- A new alias has no calendar expiry. Each friend has 30 days from the trusted
  first-install timestamp to qualify and settle, excluding the deadline itself.
  Neither reopening the screen nor resubmitting a hint extends the deadline.
  The internal verifier takes the public alias as the attributed reference,
  resolves it inside the transaction and stores only a validated binding to the
  underlying token. Ledger settlement still uses that internal token. A public
  alias is never a credential. Unsupported attribution remains ineligible.
- Internal rotation through `dashboard(store, uid, true)` disables the old
  record and pending claims. Deletion retires the alias with an anonymous
  reservation, preventing reassignment. Posting a code cannot bypass revocation.
- Public direct routes have a per-process guard of 60 requests per socket peer
  and 1,200 total per UTC minute, including misses and practice views. No
  forwarded-header trust or persistent IP collection. Invalid, revoked and
  expired aliases give the same generic response. Valid pages are intentionally
  discoverable and disclose no identity. Keep authenticated guess limits and
  require distributed rate controls at the trusted edge before production.

## Privacy, deletion and economics

Firestore denies direct ledger access. Phase 11A tombstones block new activity.
Deletion disables issued invites and removes active code mappings, the direct
pointer, candidate hint, evidence documents, dashboard and pending membership.
Retain locked financial receipts, anti-replay reservations and disabled invite
records under restricted access. Expired hints and mappings cannot be redeemed.
Before production approve retention periods, indexed purging of stale entries,
provider deletion and redaction of token-bearing URLs in ingress/access logs.
Preserve Phase 11A retry and account-recreation protections.

Each successful pair introduces 500 promotional coins and two Flash Peeks.
At 100 successes the programme creates 50,000 coins and 200 Peeks across
participants. Proposed status only at 5 (recognition), 10 (bundle), 25 (skin),
50 (ambassador badge) and 100 (cosmetic). No grants or platform IDs.
Require economy review, anti-collusion checks and separate authorization before
pricing a bundle or promising even cosmetic status.

## Analytics proposal v1

Keep the existing 16 events unchanged. New events carry integer `schema_version=1`.
No tokens, UIDs, codes, contacts, free text or referral URLs. Native events
reuse Phase 11A consent and isolated SDK availability. Release telemetry stays off.

| Event | Observation and fields |
| --- | --- |
| referral_screen_opened | Native route initialized once |
| referral_link_created | Server confirmed a new direct link in this response |
| referral_share_initiated | User chose channel native, whatsapp, x or copy. Intent only |
| referral_landing_opened | Proposed consented visible page impression, funnel direct or challenge. Exclude crawlers |
| referral_attribution | Proposed verifier decision accepted or rejected, coarse reason category |
| referral_qualifying_completion | Proposed verified first native Level 1 clear, once per accepted install |
| referral_reward_settled | Proposed first committed ledger result only, integer coins 500 and flashes 2 |

The last four events require independent consent and privacy review before any
export. Use operational ledger totals for cost and abuse review. Never infer
a delivery, install or conversion from a share or page request.

## Local verification record

- The baseline tag, clean branch and successful GitHub Actions run 51050153970
  matched the accepted SHA. This working tree has no new remote CI run.
- Flutter 3.38.5 passed lockfile enforcement, analysis, formatting, 14-file
  engine isolation and 161 tests, including both clipboard values and current and legacy entry. The first run was stopped when a new
  navigation test waited for the map's repeating animation to settle.
  Bounded frame advancement fixed the test. The complete rerun passed.
- With the same loopback Firestore emulator as CI, 33 server tests passed,
  zero skips. Eight focused referral tests cover collisions, transaction retries,
  concurrency, legacy migration, deadlines, deletion, lookup limits and races.
  The collision test repeats its forced candidate when Firestore re-executes
  a transaction. Repeated runs originally collided on an existing test's constant
  synthetic purchase delivery ID. The ledger correctly rejected the collision.
  Scoping the fixture ID to its disposable account fixed repeatability.
- Separate Firebase Auth emulator HTTP checks rejected invalid or absent
  authorization, body identity injection, self-codes and a client settlement
  route. Checked direct, practice, challenge and invalid URLs. Flutter Web
  release build passed. No store attribution or live invite was used.
- Real x86_64 Android emulator captures used a separate debug application
  ID and a temporary entry point opening InviteScreen with the real HTTP
  client. The direct and challenge proof sources were simulated in isolated
  tests. The QA player progressed from zero to one pending and then one
  verified referral. Concurrent settlement returned one duplicate and each
  wallet held 250 promotional coins, one Flash Peek and zero paid coins.
  Android rendered both 864 × 1920 and 1920 × 1080. The latter checks
  desktop layout only. Recheck on HPE, iOS and physical hardware.
  The revised QA capture shows the same six-character alias and one-line URL
  in both layouts. Android's native chooser displayed the short link and was
  dismissed without sending. Clipboard values and X and WhatsApp intent URLs
  were checked in tests. Live social delivery remains unverified.
  The emulator experienced guest System UI hangs. A diagnostic software
  renderer override conflicted with Impeller and was removed for captures.
  No claim of sustained performance or provider conversion is made.

## Release gates

Retain all Phase 9, 10A, 10B and 11A gates including physical performance,
production signing, Apple authentication and revocation, native iOS share testing,
privacy declarations, Crashlytics symbols, public deletion, real provider testing,
approved hosting and network-specific advertising validation. No public rollout,
billing, live advertising, live competitive services or referral issuance.
