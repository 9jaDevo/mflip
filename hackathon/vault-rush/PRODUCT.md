# The mFlip product

mFlip is a cross-platform fantasy puzzle project from EC Limited. Vault Rush is its event edition and the primary hands-on experience for this submission. The same project also explores campaign play, persistent progression and ways for players to share challenges outside the booth.

| Product area | What exists | Evidence or availability |
| --- | --- | --- |
| Campaign and guardians | A Flutter and Flame campaign with themed environments, vault modifiers and original guardian encounters. | [Official game overview](https://mflipgame.com/game/), [public campaign implementation](https://github.com/9jaDevo/mflip/tree/phase-13b-legacy-achievements/lib/engine). |
| Achievements | In-game progression and achievement artwork. The Android internal track also verified native Play Games achievement access. | [Official product overview](https://mflipgame.com/game/). Native availability depends on the released Android build. |
| Cloud recovery | Play Games–linked identity and cross-device campaign recovery passed on an internal Android build. | Internal-track verification. Vault Rush does not use this account flow. |
| Browser challenges | The deployed challenge entry opens a valid shared run. Web challenges are asynchronous. | [Browser challenge entry](https://play.mflipgame.com/). For judges, [Vault Rush](https://play.mflipgame.com/vault-rush/) starts immediately. |
| Website and presentation | The official website presents the worlds, guardians and social experience with cinematic transitions. | [Official website](https://mflipgame.com/) and [media resources](https://mflipgame.com/press/). |
| Commercial architecture | The commercial app separates store purchase and entitlement verification from client UI. A licensed test validated the annual Ad-Free product. Ad delivery and other commerce have separate launch gates. | Internal provider verification. No purchase, advertising or sponsorship service is part of the submitted runtime. |
| Platform strategy | Browser and Android are the near-term focus. | Android was last reported submitted for production review. iOS and public Google Play Games on PC availability are future targets. |

This repository contains the full source and assets for the playable submission. The linked commercial interfaces and earlier public engineering history provide context for the product’s development.
