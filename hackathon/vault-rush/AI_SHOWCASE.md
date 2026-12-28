# Building mFlip · Vault Rush with IntelliJ IDEA and Codex

## The problem

A fan walking up to a booth has a few minutes and little reason to create an account. We wanted the first decision to be about the puzzle. Vault Rush reduces the experience to an opening glimpse, a guardian round and a result the player can hand to their next challenger.

## The tools and the decisions

The mFlip project used IntelliJ IDEA for the working tree and Git changes, Flutter/Dart source navigation, and development commands. The original Flutter project configuration was checked in with the architecture work. The owner used Codex through the IntelliJ development workflow to turn the blueprint into small phases, inspect the engine boundary, debug provider-independent behavior and prepare focused regression evidence. The owner retained control of creative direction, gameplay rules, release decisions and acceptance.

The main application uses Flutter widgets and Flame for game presentation. Its deterministic rule layer lives in Pure Dart. For the event edition, that separation allowed us to keep match resolution, timing, cue identity and guardian behavior while electing to use a small HTML presentation layer for booth browsers. Codex helped identify the import closure and split the static build from the production challenge host. The developer chose which modules and artwork could form the isolated edition. We retained asynchronous, local score challenges and kept commercial dependencies out of the build.

## Before and after

| Original baseline | Vault Rush change | Evidence |
| --- | --- | --- |
| The engine defined the command-driven loop and locked input during transition cues. | The browser bridge passes each cue to its owning run and publishes only the state needed by the UI. | Public baseline [deterministic engine commit](https://github.com/9jaDevo/mflip/commit/3371d93) and this edition’s [bridge](src/main.dart). |
| The browser challenge experience resolved a shared challenge before the player could start. | The static event entry generates a local round and can replay a deterministic board from a URL seed. | Public baseline [browser challenge source](https://github.com/9jaDevo/mflip/blob/phase-13b-legacy-achievements/lib/challenge_main.dart), [event entry](web/index.html) and [controls](web/ui.js). |
| The guardian could cycle multiple vaults in a defined order. | Numbered cues show the mapping to a player, including the wrap back to the first position. | [Browser regression](test/browser.mjs) observes the cue, tracks the moved relics and finishes the board using normal inputs. |

The first browser regression assumed a two-vault swap. A real deterministic run selected four vaults. We read the engine contract, corrected the UI to show the full cycle and updated the test to validate every marked destination. That turned a test failure into a clearer player cue.

## Verification workflow

A phase begins by reading the existing behavior, identifying a measurable gap and keeping an explicit acceptance check. For Vault Rush, a real browser run covers keyboard input, ice, mismatch, combos, guardian rotation, a finished score, link copying and deterministic replay. A touch-emulated run checks mobile layout, reduced motion and timeout. The checked-in GitHub Actions workflow rebuilds and exercises the same tests.

Original project evidence includes the public [IntelliJ IDEA configuration history](https://github.com/9jaDevo/mflip/commit/f9c7017). The accepted submission shows genuine IntelliJ IDEA navigation and a Codex-assisted browser regression in its [workflow segment](https://youtu.be/ZV2o1NiRmeY?t=96). That recording covers the original Vault Rush implementation. This account covers IntelliJ IDEA and Codex, the tools evidenced for this workflow.

## Booth endurance and the leaderboard

For the Arena extension, Codex traced the published Dart engine’s animation and time contracts and reused them on the booth service. Git diffs show that the deterministic engine modules stayed intact. The [Arena driver](src/arena_round.dart) translates the service clock and vault picks into the original commands, while [the original browser integration](src/main.dart) keeps its existing presentation path.

The [endurance test](test/arena.mjs) drives clears, timeouts and move exhaustion over HTTP using controlled time. The [browser test](test/arena-browser.mjs) verifies live display updates, network recovery and player reset with actual browser interactions. This follows the existing IntelliJ IDEA project and Codex review workflow documented above. The Arena evidence consists of source history, test output and browser captures.
