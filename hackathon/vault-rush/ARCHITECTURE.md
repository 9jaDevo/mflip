# Vault Rush architecture

- **Game rules** — The included Pure Dart engine is derived from mFlip’s original Flutter/Flame implementation. Its state machine remains the authority for phase locks, reveal and mismatch resolution, combos, scores, deterministic board generation and guardian rotation. The standalone edition applies a separate round configuration and strips commercial currency awards and pricing rules.
- **Browser adapter** — The entry point owns a run, advances elapsed time monotonically, and returns the exact animation cue to the same run after its duration. Stale callbacks are ignored. Only current display state crosses into the presentation binding. Hidden identities are omitted from the visible state. This is a local game and its scores are self-reported, not tamper-resistant.
- **Presentation** — HTML buttons are the interaction surface. No canvas input layer runs alongside them. Reused mFlip sprite drawing paints artwork, and CSS handles peek, opening, guardian cues and match feedback. Reduced-motion preferences suppress animation while preserving every cue and game rule.
- **Pass-and-play** — A seed yields a reproducible board and a reproducible guardian random sequence for equivalent actions. The same initial board supports a comparison, and differences in choices can change later positions. The round best lives only in tab memory. The URL carries no player data.
- **Build** — Dart compiles to optimized JavaScript. Node copies the reviewed static site and removes compiler dependency metadata. Static hosting requires no API, telemetry, storage, secrets or application server.
- **Separation** — The event route uses its own artifact. Existing challenge and referral routes, Flutter mobile client, production progression and commerce are outside the deployment.

## Arena · Local authoritative play

Arena uses the same Dart state machine and event configuration as the static game. A second Dart entry point compiles for Node. The booth service passes monotonic elapsed time and validated slot commands to that engine. It derives results and rank server-side, persists a terminal result before exposing it, and releases the station once. There is no score-submission endpoint.

The organizer and spectator are separate HTTP routes. Spectators poll non-sensitive standings. A single station capability authorizes reading and playing the current round. The last 32 round results are retained briefly in process memory for reconnects. Browser code and the portable distribution require no external runtime dependencies. See [Arena operations](ARENA.md) for the access model and local deployment.
