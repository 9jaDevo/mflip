# mFlip L1A • Official website review

Based on 5dbf638d42b239db6c4abebb642a613cd6c17784, phase-13b-legacy-achievements. Approval pending. Suggested checkpoint `launch-l1a-official-website`.

## Site and artwork

The standalone website uses Next App Router, strict TypeScript, Tailwind, local Manrope and system serif typography. The homepage and eight supporting routes render HTML at build time with output export and directory indexes. A custom 404 and static discovery files ship alongside them. Node is needed only to build or test. The website is independent of the app, web challenge and backend.

Reviewed the 70.2-second silent reference across its duration. Floating objects, product changes and the oversized closing wordmark informed the motion direction. The reference stays private. GSAP ScrollTrigger handles scroll depth, medal movement and footer type. Three.js loads after pointer interaction on capable wide displays and pauses outside the viewport. Native controls, CSS transitions and static imagery cover navigation, the reveal sequence and reduced motion. No extra motion library or scroll override. The walkthrough switches among real captures from separate encounters. It teaches play without starting a run or affecting a player account.

The existing golden launcher artwork supplies the icon. The mFlip wordmark was typeset for the site and press kit. Hero, worlds and Sentinel concept illustrations are AI-assisted promotional artwork created for mFlip. Gameplay and badge images are extracts of previously accepted runtime art with status bars, QA controls, progression totals and identifiers excluded. No gameplay outcome was altered. Owner supplied EC Limited, FCT Abuja, Nigeria and cs@mflipgame.com. Founder names, social links, prices, store listings and release dates await verification. Review artwork and press permissions before distribution.

## Earlier interaction pass

- The original hero uses three aligned masks for the lid, base and gemstone. CSS handles movement, pointer depth and the optional crown reveal. It defaults to the original picture before hydration. Both pointer and keyboard control the same button. Reduced motion gives an immediate open or closed state.
- The three-vault marketing sample uses only sprite renders from mFlip's existing playable art. A fixed crown, gem and crown teach the player how a match feels. State stays within the component. There is no timer, scoring, attribution, game engine or account activity. Without scripting, all four walkthrough descriptions and the static play image are visible.
- ScrollTrigger layers moving light over the two realm paintings and staggers badge entrances. Four badge buttons reveal short public descriptions on mouse, keyboard or touch. The example social card is a resized mMonthly Sovereign export from the accepted artwork review with a sample player score, no QR, identifiers or catalogue totals. Friends play browser challenges asynchronously.
- New media totals 80,232 bytes. The layered hero references the same responsive source. The optional card and demonstration artwork use local images. The release ZIP excludes recordings, reports and test code.

## Discovery and confidentiality

Intent groups include memory puzzle games and matching pairs, fantasy treasure adventures, guardian puzzles, platform availability, account help and brand enquiries. Language was checked against [public search examples](https://play.google.com/store/apps/details?hl=en&id=com.memorybooster.Activities). These are qualitative themes. No volume or ranking assumptions. [Google search guidance](https://developers.google.com/search/docs/fundamentals/ai-optimization-guide) informed crawlable definitions, internal links and visible FAQ answers. VideoGame, Organization publisher, page and FAQ metadata describe visible facts. Each page has its own title, description, apex canonical, preview image and social metadata.

Reviewed export filenames, HTML, JS and text patterns, image crops and media ZIP contents. One generic JS polyfill uses a standard integer limit unrelated to game data. No private catalogue, progression limits, algorithms, QA harnesses, credentials, business forecasts, internal reports or game source are included. The public kit includes two promotional illustrations, three gameplay images, icon, wordmark, summary and contact. Privacy and terms are status previews. Internal legal drafts remain outside the public folder. No live services, tracking or payment integrations.

## Reproduction and evidence

In website use Node 24, npm ci, npm run build, then npm run preview for a basic local server. For Apache point the local document root at website/out with AllowOverride All. Run npm run verify with SITE_URL set to the local origin without a trailing slash. Playwright uses installed Chrome. The review build used isolated loopback Apache at http://127.0.0.1:4129 and a gzip-enabled counterpart at http://127.0.0.1:4130. The local review folder is ignored.

- Production export passed. Verified 110 files including .htaccess byte-for-byte in review/l1a-cpanel.zip. Only this archive is intended for hosting.
- Playwright passed all nine pages at 1440, 390, 820 and 320 pixels plus a JS-disabled 400px viewport. Checked 27 unique link targets, refresh, HTML metadata, static content, missing paths, menu Escape, all demo steps, no horizontal overflow, reduced motion, canvas initialization and request isolation. Axe WCAG A/AA checks found zero violations on desktop and mobile. Manual assistive-technology review remains open.
- Local Apache served direct routes and refreshes, 404, security and caching headers, and the www host test redirected to HTTPS apex with path intact. Verified gzip response. Production TLS, proxy configuration and document roots require hosting access.
- Before the motion pass, local Chrome Lighthouse on the compressed export measured mobile 98 performance, 100 accessibility, 100 best practices and 100 SEO. LCP 1.6 s, CLS 0, TBT 150 ms. Desktop scored 100 in each category with LCP 0.6 s, CLS 0.001, TBT 10 ms. Earlier uncompressed mobile runs ranged from 79 to 95 with LCP up to 5 s. Local synthetic touch Event Timing entries for four walkthrough taps ranged from 40 to 232 ms. The slowest exceeded 200 ms. Field INP and real-user Core Web Vitals require traffic after launch.
- Historical evidence in review/mflip-review.zip includes complete desktop, tablet and phone homepages and Partners pages, section and interaction PNGs, polish Lighthouse HTML reports and a 49.8-second silent recorded interaction walkthrough. Prior game regression evidence carried forward.

### Previous polish results

The same compressed local Apache origin and Chrome Lighthouse presets were used for the comparison. Laboratory snapshots vary with device and host load.

| Profile | Performance before → after | Accessibility, best practices, SEO | LCP before → after | CLS before → after | TBT before → after |
| --- | --- | --- | --- | --- | --- |
| Mobile | 98 → 95 | 100 each | 1.6 → 1.6 s | 0 → 0.071 | 150 → 240 ms |
| Desktop | 100 → 100 | 100 each | 0.6 → 0.6 s | 0.001 → 0.001 | 10 → 0 ms |

Mobile layout movement occurred when the Manrope font loaded above the hero actions. Measured scores are within the design targets. Field INP still requires launch traffic. Chrome Playwright verified touch and keyboard activation, vault opening and closing, gem mismatch, crown match, reset, badge selection and static walkthrough text. Desktop, mobile, tablet, narrow reduced-motion and script-disabled checks passed with 27 link targets and zero reported issues. Accessibility checks include the corrected vault name and manual visual checks include the first recording frame.

## Cinematic revision and final refinements

The owner reviewed the three-scene prototype and authorized the remaining choreography. The visual baseline and all previously documented publication gates remain in effect. Only the new l1a-cpanel.zip is the current website candidate. Its 110 files match the static export byte for byte. Keep review files private.

### Storyboard

1. The vault moves off its pedestal as the camera closes in. The lid, clasp, light, crown and vault body move independently. The travelling crown lands on the first reveal button, measured in layout coordinates so the incoming perspective transform cannot displace the target. Scroll position advances the four gameplay views. Buttons still allow deliberate inspection and a visitor can test a match without an account.
2. Foreground pillars separate while the Sunlit Crypt moves toward the visitor. Two concentric rings mark a circular aperture into the Cobalt Catacombs. Reverse scrolling brings the temple back.
3. The Runic Sentinel appears in silhouette against a rotating seal. A feathered exposure mask follows the portrait from the eyes to the breastplate. No separate polygon silhouette is needed. The image remains labelled as promotional concept art.
4. Four selected badges travel on different paths and catch a passing highlight. The assembled row becomes a two-by-two collection on narrow screens. Buttons expose public descriptions without hidden thresholds.
5. The capture and seasonal card fan out, then leave in opposite directions around the platform reveal. A perspective rotation and moving gold highlight finish the wordmark. Platforms remain marked Coming soon.

Native scrolling drives CSS sticky stages via GSAP ScrollTrigger. No wheel cancellation, touch interception, forced snap or autoplay. The browser can reverse any track. Navigation seeks readable positions within pinned scenes. Reduced motion, short windows, missing scripts and unavailable WebGL retain normal document flow or a CSS-only alternative. Three.js is optional and limited to pointer-capable wide layouts with more than four logical processors. React updates demonstration state at step crossings. Breakpoint changes tear down timelines, listeners and inert states. No new public artwork or external services were added.

### Final motion corrections

The composited vault background uses an even-odd opening only once the independent artwork mounts. The intact picture remains available without script. As the lid opens, the crown arcs into the first interactive slot. Visibility transfers on a single timeline position in either direction. Independent haze and colour-specific light move across the reversible realm portal. Legacy heading transforms use a fixed bottom origin, with separate metallic highlights and explicit starting states for the four samples. The closing availability reveal opens like a horizontal shutter between the rotating capture and seasonal card. The oversized footer rises into a gold highlight. The motion uses the same artwork, route structure, product copy, metadata and static hosting model. ScrollTrigger batches layout and refreshes geometry-dependent paths on resize.

### Measurements

Chrome Lighthouse on the same local compressed origin. Scores are laboratory results. They measure the initial page and cannot establish animation FPS, field INP or performance on physical low-end devices.

| Profile | Previous → current performance | Accessibility / Best Practices / SEO | LCP | CLS | TBT |
| --- | --- | --- | --- | --- | --- |
| Mobile median of three | 93 → 89 | 100 / 100 / 100 | 1.6 s | 0 | 310 ms |
| Desktop median of three | 100 → 97 | 100 / 100 / 100 | 0.6 s | 0.004 | 140 ms |

Previous column refers to the provisionally accepted cinematic prototype. The initial refinement measured 73 mobile performance and 1,760 ms blocking time. The final revision removes the tiny pre-reveal crown frame and unnecessary forced refreshes. Host variability prevents attributing the entire difference to those changes. The pre-flight-path refinement scored 90, 90 and 96 on mobile. The final mobile runs measured 89, 87 and 93. LCP was 3.3, 1.6 and 1.6 seconds, CLS was 0.005, 0 and 0, and TBT was 210, 500 and 310 ms respectively. The first sample exceeded the 2.5-second LCP target. Desktop scores were 87, 100 and 97 with the same LCP and CLS across runs and 300, 0 and 140 ms blocking time. Mobile median performance missed the target by one point. Desktop median is three points below the previous single measurement. The data do not demonstrate a causal link between the changed badge coordinates and the performance variation. Check sustained responsiveness and real-origin performance before launch.

### Targeted verification

The final static export passed TypeScript compilation and Playwright checks across nine routes, five viewport or fallback profiles and 27 link targets. The suite checks the background mask, exclusive crown visibility on forward and reverse travel, landing alignment within five CSS pixels, reversible walkthrough selection, closed portal before entry, 12 Legacy heading, paragraph and moving badge clearance samples per animated layout, initial and final badge visibility and removal of the guardian polygon. Touch, keyboard, no-script content, reduced motion, responsive overflow, metadata and automated accessibility checks passed. Native wheel reversal and changing reduced motion while the page was open passed at 1366×768, 390×844, 820×1080, 360×690 and 1024×640. At 360×690 the action wrapper includes decorative bottom padding beyond the stage. Both links were fully inside it and hit-testing reached both button centres.

The earlier cinematic pass covered 55 L1A files before the platform additions. This refinement touched website/app/page.tsx, website/app/site.css, website/app/story.css, website/app/story.ts, website/verify.mjs and docs/launch-l1.md. A targeted scan of the 113 exported files found no review assets, source documents, private keys or checked internal game identifiers and totals. Legal approvals, human accessibility review, actual phone testing and real-origin metrics remain open.

### Local acceptance evidence

In website/review, open motion-review.html or extract motion-review.zip. Files refined.mp4 and refined-mobile.mp4 show the full desktop and phone journeys. reverse.mp4 demonstrates reversibility. interactive.mp4 exercises the optional manual reveal, mismatch, match, reset and keyboard activation. static-flow.mp4 documents the reduced-motion alternative. Chrome viewport captures use scripted native scroll positions, pointer, keyboard and touch events. Encoding trims startup only, with no added transitions. Phone evidence is touch emulation. Lighthouse reports are final-mobile.report.html, final-phone2.report.html, final-phone3.report.html final-desktop.report.html, final-desk2.report.html and final-desk3.report.html.

The deployment candidate is separate, review/l1a-cpanel.zip (4,608,866 bytes). Only static output is included. No code, fixtures or telemetry were added to the game or backend. Unrelated Flutter and server checks were not run.

## Platform availability refinement

The current L1A candidate is review/l1a-cpanel.zip. The platform captures supersede the earlier walkthroughs for the closing scene. See review/platform-1366.png, review/platform-390.png, review/platform.mp4 and review/platform-mobile.mp4. The recordings use continuous Chrome viewport capture with programmed scroll and desktop hover. Phone evidence uses touch emulation.

The shared component in website/app/platforms.tsx feeds both / and /game/. All four releases are null and render as ordinary list content. Status is available without JavaScript. Mobile store panels have larger marks and gold frames. PC and browser entries use teal. The closing timeline staggers perspective and light independently of the hover treatment. No new runtime dependencies or remote asset requests.

Google Play and Play Games marks retain the original SVG geometry from [Google Play](https://play.google.com/store/games) and [Play Games](https://play.google.com/googleplaygames) with the original multicolour and green fills. The local review pairs Google product icons. Confirm the [Google Play artwork rules](https://partnermarketinghub.withgoogle.com/brands/google-play/google-play/lockups-icons-badges/) and any required approvals before public distribution. The App Store entry uses the product name with an original phone illustration. No Apple logo, pre-order or download badge has been assumed authorized. Review [Apple marketing eligibility](https://developer.apple.com/app-store/marketing/guidelines/) before adding the official badge. The globe is original inline artwork.

For each separately approved platform, verify the official destination, set only its release.verifiedUrl and optionally supply an authorized unchanged badge under website/public/badges with a matching badge.src and descriptive badge.alt. Review destination host and path for the actual listing, matching FAQ and store copy, artwork minimum sizes, clear space, attribution, accessible link naming and the release-state assertions in verify.mjs. Rebuild the static export. No provider checkout, signup, ad, tracking or live store destination is active.

### Platform verification before optimization

The static build and Playwright suite passed all nine routes and 27 link targets. Both availability sections contained four named icons and four Coming Soon statuses without links, buttons or tab stops. Direct landing, image decoding, touch layouts, hover and the no-script layout were checked in Chrome. The website manifest reconciles to 58 files. The static ZIP has 110 byte-checked files and no review recordings or reports.

Lighthouse against the compressed local export scored 100 accessibility, best practices and SEO throughout. Initial mobile performance was 88, 64 and 71 and desktop was 95. A separate rerun after the browser checks scored 84, 90 and 89 mobile and 99 desktop. Second-set mobile LCP measured 1.6 s throughout and median TBT was 420 ms. The second mobile median matched the earlier 89, one below target. Initial measurements included a 3.8-second LCP and up to 2,280 ms TBT. No single cause was confirmed. Reports in review/platform-*.report.html and review/idle-*.report.html are lab results. Verify on a real device and origin before launch.

## Final performance pass and checkpoint candidate

Proposed checkpoint `launch-l1a-official-website` awaits visual review and authorization. No deployment or service activation. The following measurements and captures supersede earlier results for acceptance.

### Investigation and changes

The archived 310 ms TBT and 3.3 s LCP came from different mobile runs. Both fetched the small AVIF hero once with high priority. Long main-thread tasks involved page startup and script execution. The image also waited for rendering after transfer. These simulated audits cannot attribute either outlier to one script or a single network cause.

- Preload the responsive hero with matching source selection. Reuse the responsive AVIF for the closing scene instead of fetching a separate 352,010-byte WebP on startup. Defer the two external-file platform icons until near the viewport. Load the local Latin Manrope variable face through Next font handling.
- Gate GSAP imports by motion preference and available height. Prepare subsequent timelines about a viewport ahead, with immediate setup on direct navigation. Stop the desktop relic render loop when the hero is scrubbed away, outside the viewport or the document is hidden. Preserve native scroll, timing, composition and static fallbacks.
- The affected website/app files are layout.tsx, page.tsx, ui.tsx, platforms.tsx, motion.tsx, story.ts, relics.ts, site.css and story.css. No package changes in this pass.

### Final lab measurements

Sequential Chrome Lighthouse runs on one compressed static production export at 127.0.0.1:4130, without concurrent recording or regression work. Accessibility, Best Practices and SEO scored 100 each in all six runs.

| Run | Performance | LCP (s) | TBT (ms) | CLS |
| --- | ---: | ---: | ---: | ---: |
| Mobile 1 | 97 | 1.6 | 170 | 0 |
| Mobile 2 | 94 | 3.0 | 90 | 0.003 |
| Mobile 3 | 95 | 1.6 | 250 | 0 |
| Mobile 4 | 95 | 1.6 | 260 | 0.003 |
| Mobile 5 | 88 | 1.6 | 450 | 0.003 |
| Mobile median | 95 | 1.6 | 250 | 0.003 |
| Desktop | 100 | 0.6 | 10 | 0.006 |

Compared with the prior three idle mobile runs, median performance increased from 89 to 95, median TBT fell from 420 to 250 ms and median LCP held at 1.6 s. Transfer dropped from 1,008,040 bytes in idle-mobile3 to 653,751 in each final mobile run. Desktop previously scored 99. The mobile median meets the target, although one run missed 90 and another exceeded 2.5 s LCP. Keep field INP, LCP and device checks open. No field or hosted-origin measurements are implied.

### Final regression

The production export and Prettier checks passed. Chrome Playwright reported no issues across nine routes, 27 link targets and desktop, mobile, tablet, reduced-motion and script-disabled checks. The suite includes axe checks, crown handoff in both directions, Legacy spacing and matching controls. Wheel reversal and live reduced-motion switching passed at widths 1366, 1024, 820, 390 and 360. At 360 × 690 the hero action container extends 8 px below the viewport, but both actual links remain fully visible at y=338–385 and passed center hit testing. Platform deep links, image decoding and four non-actionable Coming Soon entries passed at widths 320–1366, including reduced-motion and no-script samples. No creative, game or server changes were required.

### Candidate artifacts

Private evidence in website/review includes checkpoint.mp4 (1366 × 768), checkpoint-mobile.mp4 (390 × 844 Chrome touch emulation), platform-1366.png, platform-820.png, platform-390.png and checkpoint-{mobile1…5,desktop}.report.html. The two continuous browser recordings use scripted scrolling and actual click or tap events. Only the startup lead-in was trimmed. Keep checkpoint-review.zip outside public hosting.

The static-only review/l1a-cpanel.zip contains 110 byte-matched files including .htaccess, 4,608,866 bytes, SHA-256 `e33c7dd9d42463997be12f0455691164a18b802787f7607428fb0d60413b4821`. Export filename and text checks found no private review materials or flagged internal terms. The source manifest below excludes generated and review artifacts.

## Hosting and rollback

1. Obtain project manager, copy, privacy, deletion, retention and terms approval before publication. Verify mailbox delivery and external request handling. Verify actual cPanel Domains document roots for apex and www, independent sibling roots for play, sponsors and api. Keep all application source, documents and evidence outside any public root. The workstation XAMPP path is development storage only.
2. Back up existing apex content including hidden files and redirects outside the document root. Confirm certificates cover apex and www, Cloudflare Full (strict), Apache mod_rewrite, mod_headers, directory overrides and optional compression. Avoid competing proxy redirects. Review HSTS after TLS validation. The included HTTPS redirect assumes encrypted origin connections.
3. After deployment authorization, extract the cPanel ZIP into a clean staging directory. Verify index.html, .htaccess and _next are at its root. Switch the apex root to that tree or copy its contents atomically. Keep play.mflipgame.com/c/ and /r/, sponsors.mflipgame.com and api.mflipgame.com isolated. Never apply a catch-all homepage rewrite. Purge stale HTML, keep hashed assets immutable and revalidate HTML, text and the media kit.
4. Verify TLS, redirects with query strings, all deep routes, sitemap, robots, icons, social previews, file MIME types, downloads, keyboard access and a genuine missing path. Repeat performance checks at the real origin. If anything fails restore the backed-up root and previous .htaccess, purge affected cache entries and retest.
5. Carry forward all game release gates including performance, provider, billing, platform, compliance, referral, moderation and production authorization. No DNS or public hosting changes in L1A.

## Affected files

The approved L1A manifest below contains 58 files, including this document. The checkpoint also updates `.github/workflows/ci.yml` to install the locked website dependencies, build the production static export and verify that the routes and hosting files exist. The Git checkpoint therefore changes 59 files. The CI job does not publish the export.

- `docs/launch-l1.md`
- `website/.gitignore`
- `website/app/[slug]/page.tsx`
- `website/app/interactions.tsx`
- `website/app/layout.tsx`
- `website/app/motion.tsx`
- `website/app/not-found.tsx`
- `website/app/page.tsx`
- `website/app/platforms.tsx`
- `website/app/relics.ts`
- `website/app/site.css`
- `website/app/sitemap.ts`
- `website/app/story.css`
- `website/app/story.ts`
- `website/app/ui.tsx`
- `website/kit.mjs`
- `website/next.config.mjs`
- `website/package-lock.json`
- `website/package.json`
- `website/postcss.config.mjs`
- `website/public/.htaccess`
- `website/public/base.webp`
- `website/public/blue-sm.avif`
- `website/public/blue.avif`
- `website/public/blue.webp`
- `website/public/bronze.webp`
- `website/public/crown.webp`
- `website/public/favicon.png`
- `website/public/frost.webp`
- `website/public/gem.webp`
- `website/public/gold.webp`
- `website/public/google-play.svg`
- `website/public/guardian-sm.avif`
- `website/public/guardian.avif`
- `website/public/guardian.webp`
- `website/public/hero-sm.avif`
- `website/public/hero.avif`
- `website/public/hero.webp`
- `website/public/icon.png`
- `website/public/lid.webp`
- `website/public/match.webp`
- `website/public/mflip-press.zip`
- `website/public/mflip.svg`
- `website/public/mimic.webp`
- `website/public/obsidian.webp`
- `website/public/peek.webp`
- `website/public/platinum.webp`
- `website/public/play-games-pc.svg`
- `website/public/preview.jpg`
- `website/public/robots.txt`
- `website/public/season.webp`
- `website/public/silver.webp`
- `website/public/sun-sm.avif`
- `website/public/sun.avif`
- `website/public/sun.webp`
- `website/public/swap.webp`
- `website/tsconfig.json`
- `website/verify.mjs`
