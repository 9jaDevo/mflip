# Phase 10B · Standalone playable ads

## Build and preview

Run these commands at the repository root using Node 22 or later. Install the locked build and test dependencies once on a fresh checkout.

```sh
npm ci --prefix playable --ignore-scripts
node playable/build-playables.mjs
node playable/verify-playables.mjs
```

The build uses Terser for JavaScript and fflate for ZIPs with fixed entry timestamps. Playwright Core drives an installed Chrome browser. Set PLAYABLE_BROWSER=msedge to use Edge. Add --capture to the verification command for real-time portrait and landscape runs. The verification harness writes extracted copies and captures to playable/evidence. Both evidence and playable/dist are ignored. Open an extracted index.html or a standalone HTML file directly for a local preview. No HTTP server or Flutter installation is needed.

The source HTML is an export template. The builder inlines the original Sunlit Crypt illustration, CSS, synthesized sound, cached Canvas artwork and game code. Only the appropriate network adapter ships. Nothing in the native app, challenge site, backend, account system or economy is accessed. No ad identifiers, analytics, rewards or campaign credentials are required.

## Gameplay

The 30-second clock includes a 2.5-second peek. The board uses three columns and four rows or four columns and three rows according to available board space. Rotation preserves the shuffled order, picks and clock. The pointer suggests a real pair and follows the first selected relic. Only the player opens vaults. Duplicate, resolved and animation-locked picks are ignored. A miss resets the combo and the two vaults close. The multiplier begins at 1 and rises by 0.5 to 3.5. Six real matches finish the round early. Fast players can finish in under 15 seconds. A timeout shows the actual pair count.

Web Audio is gesture-gated. The sound button toggles the output. Visibility loss stops the animation clock and suspends the audio context. With MRAID, readiness and viewability gate play. AppLovin also waits for a start tap. A direct file preview without a host uses document visibility. The small install action appears after four valid picks or 25 seconds with at least one pick. An untouched timeout offers replay without an actionable install button. A CTA requires a trusted click. A missing destination or SDK shows a preview message.

## Network contracts and release gates

| Network | Contract | Remaining checks |
| --- | --- | --- |
| [Google App campaigns](https://support.google.com/google-ads/answer/9981650?hl=en) | google-ads.zip with root index.html, both orientations and ExitApi.exit(). The campaign supplies the destination. | [Google HTML5 Validator](https://h5validator.appspot.com/adwords/asset) App Campaign checks passed for the reviewed ZIP. Revalidate changes with authorization because the validator makes an accessible preview. Verify store handoff before release. |
| [Unity](https://docs.unity.com/en-us/user-acquisition/creatives/specifications/playable) | unity-ads.html, single minified file. Rename to index.html for intake where required. Host-injected MRAID 3, ready, isViewable, viewableChange and mraid.open. | Use the [Unity Ads testing app](https://docs.unity.com/en-us/user-acquisition/creatives/preview-creative-packs) with approved creative access. Check safe zones and iOS mute behavior. |
| [AppLovin](https://legacy-support.axon.ai/en/max/demand-partners/demand-side-platforms/applovin-ortb-specification/creative-types/) | applovin.html, single file with MRAID 2, loading message and mraid.open. No external scripts. | Verify in the approved placement and provider preview. |
| [Meta](https://developers.facebook.com/docs/app-ads/formats/playable-ad) | meta.html and identical root index.html in meta.zip. FbPlayableAd.onCTAClick() delegates to the host. | Test the approved asset and lead-in in Meta preview. |
| [TikTok](https://ads.tiktok.com/resources/help/article/playable-ads?lang=en) | tiktok.zip with index.html and config.json. Current help example uses capital P in `{"Playable_orientation":0}` for both orientations. The SDK tag precedes game code. The CTA calls window.openAppStore(). | Confirm field casing in Ads Manager intake and use the provider preview. Preview does not prove a live store redirect. |

The only allowed external dependencies are the official host APIs below. They are loaded asynchronously so failure cannot block the game. Neither is a source for game assets.

- Google only — https://tpc.googlesyndication.com/pagead/gadgets/html5/api/exitapi.js
- TikTok only — https://sf16-muse-va.ibytedtos.com/obj/union-fe-nc-i18n/Playable/sdk/Playable-sdk.js

For Unity and AppLovin, build with --android-url and --ios-url using approved HTTPS listings. Android must target the com.mflip.game listing on play.google.com. iOS must use apps.apple.com and a numeric app ID. Default builds deliberately have no store URLs. Test labels are confined to the verification process. Google, TikTok and Meta destinations are managed by their respective hosts. Never treat a callback test as a conversion.

## Verification scope

The harness checks structure, size, allowed requests, offline rendering, viewability, gesture gating, notes, selection locks, mismatches, combos, replay, timeout, CTA isolation and navigation. Timing tests use controlled frames. Optional screenshot runs use wall-clock frames and real browser pointer events with the random shuffle observed by the harness. No verification hooks are shipped. These are browser and adapter tests. They cannot certify native ad webviews, physical audio output, campaign approval or install attribution.

The QA target is 15–40 seconds for representative play. The initial captured Chrome sessions took 17.775 seconds for a six-pair clear and 29.987 seconds for a four-pair timeout. The Google ZIP checked by the validator had SHA-256 2f519d5b3e62d590d8f2fd271eae456521931820c5b950088d579da53ba5bfe6. Production campaigns, paid acquisition, hosting and previous release gates remain disabled or pending approval.
