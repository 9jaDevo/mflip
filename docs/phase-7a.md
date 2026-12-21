# Phase 7A retention QA

## Campaign and wallet

Campaign Keys regenerate offline at one per 25 minutes from a UTC checkpoint.
A final failure or explicit leave records one deduction per attempt. A failure
with a legal continue stays provisional until the player leaves that attempt.
Closing or resuming the app leaves the attempt intact. Boss wins refill the
campaign wallet. Verified Vault Pass and Unlimited Keys expirations are cached
against the current player for offline play.

Local coins pay for Flash, booster activations and 150/500-coin key refills.
Local inventory is consumed before coins. The free Level 3 Flash preserves
inventory. Paid and reward balances remain on the server. Optional transfers
consume trusted inventory first, followed by reward coins and paid coins.
A Flash transfer requires owned inventory. The receiving device saves the
transfer under the original operation ID. Retrying the same operation cannot
debit again or grant a second item. A paid transfer is separate from activation.
The FSM checks the board and attempt before consuming local inventory. Rewarded
key grants require a verified provider callback and share the Phase 6 limit of
five per UTC day. Campaign eligibility at zero keys is enforced on the device.

Vault Heat counts recorded first-attempt wins. Losing, including a loss followed
by a continue, or explicitly leaving resets it. Tiers 2 and 3 pre-match one pair
without score or move changes. Tier 3 supplies one free Shield for the next run.
Wildcard use pairs the selected relic and relocates its mate while preserving
two slots of each identity. A tentative remap must pass board validation.

## Daily and competitive QA

Set MFLIP_ENABLE_RETENTION_QA=true on the existing Firebase-emulator wallet
server to enable competition routes. Use Daily Vault from run preparation.
Daily login rewards use the server UTC day. A missed day resets the schedule.
The seventh consecutive day grants the configured chest and the next day starts
a new cycle. The free and ad bonus spins reuse the Phase 6 settlement path.

Daily boards have 26 moves, 120 seconds and a three-second peek. The YYYYMMDD seed
sets the board and the UTC day ordinal rotates Chained, Frost and Tremor. A
verified daily clear earns 150, 225 or 300 reward coins for one, two or three
stars, plus a dated Daily Crown. Offline runs are practice. Restored competitive
runs must finish within the original ticket window and UTC day. Competitive
time includes network latency and time spent away from the game.

The server rebuilds all three board variants, replays legal taps and checks the
minimum animation duration against its own elapsed time. It derives scores and
stars and writes the crown, reward and rankings atomically. Replay validation is
a plausibility check. It cannot prove a human generated the taps.
The deterministic board and ticket can still be used to build a legal replay
outside the app. Server timing rejects implausibly fast clears and provides a
scoring input. It cannot detect assistance or automation that submits legal taps
within the allowed time. Treat these results as QA evidence for the validation
rules. Keep production leaderboards disabled pending separate release approval.

The weekly and all-time boards use each player's best verified daily result in
the period. Cohorts hold up to 30 players. The top five in a full prior-week
cohort promote on their first verified finish of the next week, up to Diamond.
The Friends category uses server-owned friend associations. Friend management
and campaign leaderboard proofs are outside this checkpoint. Score rows expose
pseudonymous IDs and fixture data stays in the automated tests.

## Notification preparation

The reminder planner receives consent, unlocked level and requested times. It
produces at most one Keys Full and one streak reminder and moves requests during
22:00–08:00 to 08:00 local time. An OS adapter must replace pending reminders by
stable IDs and manage native consent. This checkpoint provides a scheduling
interface and policy without adding a native plugin or permission prompt.

## Remaining physical-device verification

- Time a fresh Android and iOS install from launch to the first playable Level
  1 tap. Verify the guided match, earned three-star clear, and absence of
  notification, ATT, and monetization prompts during that run.
- Force-close and resume an active attempt, including during a booster effect.
  Verify the restored board, timer and inventory, and confirm that closing the
  app leaves the key balance and Vault Heat intact. Separately check a final
  loss, explicit abandonment, an offline regeneration interval and a boss refill.
- With isolated provider settings, verify a test rewarded-ad key grant at zero
  keys, duplicate handling, and the daily cap on hardware. Check Vault Pass and
  Unlimited Keys expiration across an offline restart.
- Verify a Daily Vault finish and ranking refresh on hardware against the
  emulator-backed wallet. Include an offline practice run and a resume after
  ticket expiry.
- After native scheduling is integrated, verify notification permission
  eligibility from Level 3, local quiet hours, the daily cap, and scheduling
  across local time changes on Android and iOS.

Production billing and live ads remain disabled during these checks.
