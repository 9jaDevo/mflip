# L2A infrastructure preparation

## Production cutover status

The marketing site, API, browser challenge and self-service Sponsor Studio are deployed on the existing cPanel account. Advertisers can register publicly with a verified business email. Moderator access still requires an operator-assigned Firebase custom claim. Live bookings, payments and publishing remain disabled.

| Host | Verified production behavior |
| --- | --- |
| `mflipgame.com` | Marketing website returns HTTP 200 with the existing noindex directive. |
| `api.mflipgame.com` | Root redirects to the health endpoint, which returns HTTP 200 and no-store. A production Firebase guest token authenticated successfully, campaign progress was written transactionally, a repeat request did not rewrite it and a wallet field was rejected. Unauthenticated sync returns 401. Provider settlement and sponsor routes are unavailable. |
| `play.mflipgame.com` | Browser entry returns HTTP 200. The production API issued a temporary challenge, and Play served its canonical metadata, Flutter Web assets and playable Runic Sentinel board on desktop Chrome and mobile Chrome emulation. A match scored 100 points in each browser. Invalid challenge links return 404. Direct referrals and API writes remain gated. The synthetic challenge, attribution data, quota and Auth account were removed after testing. |
| `sponsors.mflipgame.com` | Public landing page and placement catalog are at `/sponsor-portal/`. The authenticated advertiser dashboard is at `/sponsor-portal/dashboard/`. The dashboard supports business profiles, draft creation, PNG artwork and submission for moderation. Existing booking, payment and available reporting data are read-only. |

### Final placement release

The three previews use cropped mFlip gameplay captures featuring Jade House, the fictional QA sponsor. The hero adapts the official golden vault artwork. Each package opens its corresponding wizard. The browser remembers only the public placement identifier. Successful registration also stores the validated choice in the new account workspace for recovery on another device. Saving a draft clears the preference in the same transaction. Existing-account signups cannot overwrite another sponsor's preference.

Desktop Chrome at 1440×960, tablet emulation at 820×1100 and mobile emulation at 390×844 loaded all images without horizontal overflow. A new account selected Theme at registration, received an unverified sign-in denial and was verified by the operator for this test. A clean browser subsequently recovered the selection, completed the profile and saved a Theme draft. An authenticated Tournament selection opened the correct wizard directly. The advertiser received 403 from moderation, checkout returned 503 and the workspace contained no bookings. The synthetic account and workspace were removed. Actual verification email delivery remains unverified.

All eleven static files matched their hosted HTTPS responses. Frontend archive SHA-256: `f20c21e0f360e4a3f2c24d0a3b5b2a8297cb49f74fbc611dce4b4fc07d75f17a`. Local screenshots: `website/review/l2a-final-{desktop,tablet,mobile,dashboard,wizard}.png`. The targeted catalog, sandbox contract and Studio export tests passed.

For rollback, the private directory `~/mflip-runtime/rollback/studio-placement-final` holds `before/` (previous public files), `htaccess.before`, `http.before` and `workspace.before`. Restore the previous public files and Apache allowlist on the sponsor virtual host. Restore the two server modules in the active sponsor Passenger release and touch its `tmp/restart.txt`. Verify the catalog, health endpoint, sign-in requirement and disabled checkout. No Firebase data rollback is required. The backup was taken before cutover. Rollback was not invoked.

### Checkpoint file manifest

- Deployment history and sponsor hostname: `docs/launch-l1b.md`, `docs/launch-l2a.md`, `docs/phase-12.md`.
- Game font and marketing delivery: `pubspec.yaml`, `pubspec.lock`, `website/app/motion.tsx`.
- Account cleanup, API routing, challenge host and QA harness: `server/wallet/account.mjs`, `server/wallet/http.mjs`, `server/wallet/challenge_host.mjs`, `server/wallet/qa-l2a.mjs`.
- Sponsor backend and regression: `server/wallet/sponsors.mjs`, `server/wallet/sponsor_http.mjs`, `server/wallet/sponsor_workspace.mjs`, `server/wallet/test/studio.test.mjs`.
- Under `sponsor-portal/`: `build-preview.mjs`, `build-studio.mjs`, `portal.css`, `portal.js`, `public.html`, `dashboard.html`, `studio.css`, `studio.js`, `artwork/hero.webp`, `artwork/mystery.webp`, `artwork/theme.webp`, `artwork/tournament.webp`.

### Initial Sponsor Studio self-service release

The public landing page and authenticated dashboard are separate documents. Build the seven-file static frontend with `node sponsor-portal/build-studio.mjs <private-output>/sponsor-portal`. The catalog uses the approved server prices. The dashboard starts with the next required action and separates campaign creation, creatives, analytics, billing and account settings. The campaign wizard keeps requested dates separate from reservations and announces the publication gate.

The dedicated cPanel Passenger app `mflip-prod-sponsor` runs as `mflipgame`. It uses the existing production Firebase project and private runtime credential. Email/password was enabled and anonymous game authentication was preserved. The same-origin identity broker verifies Firebase ID tokens with revocation checking, requires a verified password-provider identity, sets a Secure HttpOnly SameSite=Strict session cookie and checks the request origin before processing submissions. The Firebase provider sends verification and reset actions. Advertiser data is scoped by validated UID under `sponsorWorkspaces`; moderation claims are never accepted from browser payloads. Pending moderation uses a private server-owned queue. Approval updates content status only and cannot create a booking, payment, or live placement. No production moderator account was added beyond the disposable test.

The base release archive SHA-256 is `2057b87ca5a4e0308bdbe70d6b2be1f43a49fb1dcfd9ccbf6432e8c9dba417f5`. The follow-up changes are recorded by deployed SHA-256: `cf40e33807762b0b324a0838586f882ce2407377d856bc4b999eab11f1ca9076` (`sponsor_workspace.mjs`), `d4320cb04ef221ab9a4cbebb1c2d128fa37db3875476b0b9358c67a4410fb7a5` (`sponsor_http.mjs`) and `5f21840f676e89b474f2fb00ad9e63d12608596835786d43c5e535a3fffae5c7` (`studio.css`). Firestore rules remain closed to client access. Both hostname isolation and explicit route allowlists remain in place.

Production smoke tests passed public signup and Firebase verification-request acceptance, unverified-account denial, sign-in after operator verification of disposable fixtures, password reset, business profile creation, PNG upload, campaign ownership checks, explicit moderator authorization and approval without payment or booking. Desktop Chrome verified browser sign-in, dashboard navigation, wizard artwork and draft saving, sign-out and signed-out redirects. The landing page and dashboard were also captured in mobile Chrome emulation, and the landing page fit the tablet viewport. Direct uncredentialed Firestore access was rejected. Actual verification email delivery to a real inbox was not measured. Synthetic accounts and workspace records were removed after the tests. The 38 existing local wallet/server tests passed.

To roll the self-service cutover back, disable `mflip-prod-sponsor` through cPanel Passenger, atomically restore the previous portal directory from `~/mflip-runtime/rollback/sponsor-selfservice-2057b8/preview`, and restore that backup's `htaccess` file to the sponsor document root. Verify the read-only landing and that `/studio-api/*` is blocked. Leave the other Passenger apps, Firebase rules and Cloudflare mode alone. Disabling Firebase email/password separately would affect any existing password accounts and is unnecessary for a portal rollback.

### Historical read-only Sponsor Studio cutover

Build the frontend with `node sponsor-portal/build-preview.mjs <private-output>/sponsor-portal`. The build uses the existing Sponsor Studio HTML, CSS, scripts and artwork, and generates the three placement offers from the server catalog. The production-only build disables credential and booking form controls. Apache permits GET and HEAD on the five published application files and denies unlisted paths and methods. The response CSP also denies form submissions and network connections from the portal. Apache response transformation is disabled for Sponsor Studio and Play to prevent the edge from injecting the observed Web Analytics script. Cloudflare Full (strict), noindex and existing certificate-validation paths are preserved.

The published five-file archive has SHA-256 `16f8fcce7708bf38fc22e4702a2b81ce5cdf7362ca088d5b8094c933d8bdc163`. Each production file content matched the local build. No source tree, configuration, credentials or archive was placed under the web root. No provider endpoints or operational sponsor roles were enabled.

For frontend rollback as `mflipgame`, restore `~/mflip-runtime/rollback/sponsor-frontend-16f8fc/htaccess` to `~/public_html/sponsors.mflipgame.com/.htaccess` first, then move the new `sponsor-portal` directory into the private rollback directory. Verify the Sponsor root and its known asset paths return 503 with noindex and no-store. Play's previous Apache file is separately backed up as `~/mflip-runtime/rollback/play.mflipgame.com-before-no-transform.htaccess`.

Strict SSH matched the owner-supplied Ed25519 fingerprint. The dedicated deployment public key is authorized only on the `mflipgame` account. The server copy of the candidate ZIP matched its approved SHA-256. Passenger registrations `mflip-prod-api` and `mflip-prod-play` both use cPanel Node.js 22.22.3, with application processes owned by `mflipgame`. Source and dependencies are in the private account directory. The dedicated Firebase runtime credential is outside all document roots, owned by the account and mode 0600. The local transfer copy was removed. Production Firebase Auth and Firestore Admin connectivity passed, and the campaign fixture and its Auth account were removed. Android and iOS store destinations remain unconfigured.

Some locked Firebase transitive packages declare Node.js 24.12 or later. The tested Firebase Auth and Firestore paths worked on cPanel Node.js 22.22.3. Resolve the declared engine mismatch before expanding the enabled API surface. The application keeps its bounded per-process admission limiter. A separate Cloudflare ingress limit was not configured. Public HTTPS passed through Cloudflare. Direct origin certificate validation returned curl exit 60 for all five website hostnames. No public MX record was found. Origin trust, zone-wide Full (strict), mailbox DNS and external mail delivery remain outstanding L1B items.

For rollback, disable the affected Passenger app with `uapi PassengerApps disable_application name=<app>` as `mflipgame`. Restore the API or Play `.htaccess` from its corresponding `api-htaccess-before-passenger` or `play-htaccess-before-passenger` backup in `~/mflip-runtime/rollback/`. Move Play's added `mflip-browser.html` to that private rollback directory if reverting Play. Verify the restored 503, noindex and no-store, confirm the other hostnames still work, and preserve the private release for diagnosis. This production rollback was prepared and its backup files retained. It was not executed against the live site.

## Follow-up production hardening

### Origin TLS

WHM ran AutoSSL only for `mflipgame`. The existing self-signed certificates remained installed after that run. A temporary HTTP-01 file verified the public validation path for the apex, www, API, Play, Sponsor Studio and cPanel. A Let's Encrypt certificate was then issued with those six names and installed through cPanel on the apex and three independent application virtual hosts. The CSR and private key stayed on the origin. The challenge files were removed. Direct origin HTTPS with full certificate verification succeeded for every hostname, including www and cPanel. The certificate expires on March 24, 2027 at 19:51 UTC.

Cloudflare Full (strict) was approved and enabled for the `mflipgame.com` zone. The dashboard confirmed the saved mode. Fresh uncached HTTPS probes after cutover returned 200 on the apex, API health, Play and cPanel, 301 on the canonical www redirect, and the expected 503 on Sponsor Studio. No origin TLS errors occurred. If a TLS incident occurs, restore Cloudflare Full mode while investigating the failing origin name. cPanel retained the previous certificate records and matching keys. If replacing a certificate fails, restore the previous certificate through the corresponding cPanel virtual host and verify the four application hosts plus www and cPanel. The private ACME account and request files are in `~/mflip-runtime/tls/`. This issuance used account-scoped HTTP validation directly and did not establish automatic renewal. Renew before expiry and rerun the six direct-origin checks.

### Mailbox and DNS

Created `cs@mflipgame.com` in cPanel and verified Exim routes it as a local virtual mailbox. Both Cloudflare authoritative nameservers returned the approved apex MX at priority 10 for `server1.afomo.ng`, the updated apex SPF and the exact cPanel public key at `default._domainkey.mflipgame.com`. The existing wildcard DKIM fallback and strict DMARC were preserved. SMTP and IMAP presented a trusted certificate for the mail host on local probes. Public SMTP timed out from the workstation and outbound SMTP to Gmail timed out from the origin. Gmail accepted the single authorized inbound test for sending. It had not arrived in the cPanel Maildir when checked. The owner took over mail transport and delivery verification.

Mail DNS rollback is to remove the added apex MX and exact default-selector TXT and restore the previous apex SPF `v=spf1 -all`. Leave the existing mailbox, wildcard DKIM fallback, DMARC and web DNS records in place. Only use this rollback if the mailbox must be taken out of public routing.

### Browser and Node.js

Desktop and mobile-emulated Chrome verified the Play root and the link back to the marketing website. Existing production captures show a successful challenge match at both viewports. Live referral settlement remains disabled.

Firebase Admin 13.7 resolves four Firebase transitive modules in the current production lockfile that declare Node.js 24.12 or later. In a private Node.js 22 install, pinning only Database Compat was insufficient. Pinning Database Compat 2.1.7, Database 1.1.5, Component 0.7.5 and Util 1.15.3 passed a strict engine install and the Auth and Firestore SDK import checks. The live Node or dependency tree was not changed. A supported newer account runtime is preferable to publishing the trial downgrade without an audit and regression verification.

### Hosted marketing performance

The mobile initializer now schedules GSAP after initial page load while also starting promptly on a scroll. Deep links, desktop, reduced motion and the pre-rendered fallback remain supported. The initial five hosted scores were 86, 81, 89, 95 and 97 (median 89). Three paired local comparisons of the accepted export and candidate showed median performance of 88 and 93, with median blocking time of 419 ms and 294 ms, respectively.

The deployed delta contains 46 generated files and has SHA-256 `138aab5591c81954d9a5271a8f4d6ff223fb16e772515543bdf8f5d7ab5bba2a`. The deploy verified every old and new file hash before changing anything and installed the new immutable assets before the HTML. Existing Apache, media, noindex and subdomain settings were preserved.

The five hosted mobile scores after deployment were 89, 93, 86, 88 and 91. Median performance stayed at 89. Median Total Blocking Time fell from 350 ms to 299 ms, while median LCP increased from 2,113 ms to 2,338 ms. One HTML response measured 995 ms. Each run scored 100 for accessibility and best practices. SEO was 69 with the intentional indexing restrictions. These are laboratory results. The hosted performance target of 90 remains open. The hosted Playwright checks reported zero issues across desktop, mobile, tablet, reduced-motion and JavaScript-disabled configurations.

To roll this change back, use `~/mflip-runtime/rollback/mobile-motion-138aab/manifest.json` to restore only files whose `before` hash is present. Verify each backup against its hash before replacing the current file. Keep the new hashed static assets until cached pages have aged out. Verify the homepage, the other eight routes and the existing service hostnames after rollback.

## Production hosting decision superseding the cloud comparison

Use the owner's existing WHM/cPanel server for production. The managed-cloud options below are historical and excluded by the owner's decision. No separate staging website is planned. Smoke-test each application privately on its production server before switching the existing host's routing.

WHM verified a root session on AlmaLinux 9.7 and cPanel/WHM 134.0.29. The host also serves another account. EasyApache's active installed-package list included Node.js 22, Passenger and its runtime, mod_env, mod_proxy, mod_proxy_http and mod_proxy_wstunnel. No package changes are indicated. The WHM terminal opened a root prompt, but command entry could not be verified. The Manage AutoSSL page was reached, then the browser observation connection stopped responding. Account-scoped Passenger registration, process start, AutoSSL and mailbox verification are still open. Do not provision or restart shared services as a substitute for those checks.

The signed-in Firebase project inventory listed mFlip Play Games QA (`mflip-play-games-qa`) as the only identifiable mFlip project. No approved production Auth or Firestore project was verified. Approval was requested to create a separate production project under the same account on the no-cost plan if available. The current Node server still requires its isolated QA environment. Do not point it at the QA database from a production host.

Rechecked apex HTTPS 200 with noindex, www canonical 301 and API, play and sponsor homepages 503. The API cutover must come first, using an off-root application directory, an account-owned runtime and backups of the mFlip vhost/routing configuration. Keep the public fallback until production Firebase and protected smoke checks pass. Sponsor Studio also needs a production-capable login path because its current session endpoint is emulator-only. The origin's candidate mail hostname resolves but SMTP and IMAP connectivity could not be confirmed externally and the apex still has no MX. No host configuration, certificate, DNS, billing or provider changes were made.

The private `website/review/mflip-whm-runtime-candidate.zip` combines the existing Node modules and npm lockfile with the Flutter web assets, required level data and Sponsor Studio assets. Archive integrity and exclusion checks passed. It contains 60 entries, no credentials or QA harness and retains the existing startup guard. SHA-256 `a4b2217843151e9075c1c4cb328e793dbd3cb8dbe79c716f99ec8e6c0b7a8fbb`. This is a local bundle for the eventual off-root release directory, not a verified production release.

The owner approved a separate no-cost production project and the Belgium location. Firebase confirmed `mflip-production` on Spark at $0 per month and the default Firestore Standard database at `europe-west1`. Gemini and Analytics were disabled in the creation wizard. The live Rules tab showed `allow read, write: if false;` for all client documents. No fixtures or application schema data were written. The current campaign sync uses a single-field revision query and challenge records use document lookups. The repository's composite indexes primarily support rankings and contests, so index deployment is deferred with those features.

The local API now has an explicit `MFLIP_RUNTIME=production` mode for `GCLOUD_PROJECT=mflip-production`. It fails startup with emulator overrides or hosted-QA enablement. Only liveness, challenge routes and assets, authenticated challenge creation and campaign sync are exposed in this mode. It binds to loopback for an account-scoped Apache proxy. The in-process rate limit uses the socket peer and does not trust forwarded addresses. The proxy needs its own admission limit before cutover because requests passed through Apache may share one loopback bucket. Firebase Admin startup and end-to-end authenticated production operations still need the dedicated off-root runtime credential and the intended Firebase Auth provider. No provider, service account key, rules release, routing or DNS setting was changed.

Production Auth now has Anonymous enabled for the existing native guest flow. Automatic guest cleanup was left off and no other sign-in provider was enabled. The runtime identity `mflip-api-runtime@mflip-production.iam.gserviceaccount.com` was created in the production project with Cloud Datastore User and Firebase Authentication Viewer. There was no user-managed key. The narrow runtime identity intentionally lacks Auth user creation and deletion permissions. Use separate operator access for controlled account lifecycle operations.

WHM reauthentication succeeded and the browser terminal returned UID 0 for a read-only privilege check. Reliable entry of deployment commands was not established before the terminal automation reset. Direct SSH stopped at host-key verification. The refreshed private runtime ZIP `website/review/mflip-whm-production-candidate.zip` includes the restricted production runtime and excludes credentials. It has 60 entries and SHA-256 `fc7fc3d742f278a53c6517507a9a7dc287a1cf665bbeb8ceefe069240998a958`. It was not uploaded. Verify a stable private server transfer and account-owned process before issuing the service credential. The live apex remains HTTP 200 and the other three hostnames remain HTTP 503.

## Decision and scope

Keep the approved marketing export on cPanel. Prefer request-billed Cloud Run for the first hosted backend QA revision with minimum instances zero, in a region suited to the separate Firebase project's Firestore location. Use a dedicated keyless runtime identity and a separate deployment principal. Preserve the existing Node HTTP contracts and Firebase data model. Package the wallet service, the explicit challenge asset tree, supported level data and sponsor assets in an immutable revision. Serve only public assets through explicit routes. Keep the repository, configuration and server credentials outside all public roots.

The current Node entry point deliberately refuses non-QA startup. Its hosted QA mode does not enable the emulator-only sponsor sign-in, checkout or moderation routes. Do not remove that guard to make the service deploy. First hosted QA should carry only approved API routes and capabilities. Sponsor QA remains a separate, protected emulator environment until its hosted identity and sandbox checkout controls have been reviewed.

## Hosting and cost comparison

Assumptions for sizing only. 100,000 requests monthly at 250 ms average, one billed request at a time, 1 vCPU and 0.5 GiB where applicable, minimum replicas zero. This is approximately 25,000 active seconds and 12,500 GiB-seconds on a container with those limits. The figures exclude build time, startup overhead, Firebase requests, storage, logging, networking, registry, tax and optional gateways. Aggregate allowances may already be used by other workloads. Confirm the chosen region and account terms before provisioning. No credit award or free hosting is assumed.

| Option | Compatibility and indicative cost |
| --- | --- |
| Current cPanel | Static marketing works on the existing hosting plan. Node 22+, Passenger Application Manager, application root outside public_html, protected environment injection, process limits and outbound access to Firebase remain unconfirmed for this account. Seeing Terminal does not establish managed Node support. Ask the host for a written capability and cost quote before considering a backend here. [Application Manager requirements](https://docs.cpanel.net/cpanel/software/application-manager/102/) |
| Google Cloud Run | Best fit for the current HTTP server and Firebase Admin ADC. Illustrative active compute and requests are about US$0.67 before allowances at the published reference rates, excluding the costs above. Scale to zero, revision rollback and same-cloud identity reduce initial operations work. [Pricing](https://cloud.google.com/run/pricing) · [Service identity](https://docs.cloud.google.com/run/docs/securing/service-identity) |
| AWS Lambda with HTTP API | Viable credit-funded fallback with a Lambda adapter and external identity for Firebase. Illustrative Lambda requests, 12,500 GB-seconds at 512 MB and 100,000 HTTP API requests total about US$0.33 at representative US rates before allowances. Cross-cloud Firestore latency, identity, traffic and additional gateway exposure still apply. [Lambda pricing](https://aws.amazon.com/lambda/pricing/) · [HTTP API pricing](https://aws.amazon.com/api-gateway/pricing/) |
| Azure Container Apps Consumption | Runs a container with minimal server adaptation. The sample fits published monthly consumption allowances of 180,000 vCPU-seconds, 360,000 GiB-seconds and two million requests if unused. Cross-cloud Firestore identity and networking plus registry and telemetry can add cost. [Container Apps pricing](https://azure.microsoft.com/en-gb/pricing/details/container-apps/) |

Use credits against an approved billing account only after estimating Firestore reads and data transfers and setting budget alerts and instance ceilings. Alerts warn about spending and do not cap it.

## Dependencies and acceptance

| Component | Available now | Required before protected hosted QA and activation |
| --- | --- | --- |
| API | Node 22+, locked Firebase Admin dependency, Firebase token validation with revocation checking, owner records derived from verified UID, sponsor admin claim checks, a 64 KiB JSON body ceiling and sanitized operation error codes. A no-store GET /healthz reports process liveness only. | Separate Firebase project and database using synthetic data, explicit artifacts and revision, dedicated deployment and runtime service accounts, scoped Firestore access and Auth read capability for revocation or user lookup. Review which routes require writes and deploy the minimum permission set. Firebase Admin bypasses client Firestore rules, so app authorization and project isolation are essential. Verify a protected authenticated Firestore readiness round trip separately. |
| Play | Flutter Web challenge archive and existing Node adapter for /c/, /r/, /r/{alias}/play and selected static assets. | Reviewed host routing and Firebase challenge storage. Public routes must never forward wallet, provider or admin paths. Preserve canonical play hostname, no-store metadata and rate limits. Verify real devices, external links and app association when approved store and app targets exist. Keep reward settlement disabled. |
| Sponsor Studio | Static portal plus protected local advertiser and moderator workflows. Canonical host is **sponsors.mflipgame.com**. The earlier singular spelling was documentation only in the tracked source search. | Hosted authentication and scoped moderator claims, a dedicated QA audience, credential-free artifact, reviewed payment verification and provider-approved sandbox secrets, callback and return URL. The existing session bridge is emulator-only and may not be exposed publicly. No live payments or placement activation. |

The existing Flutterwave settings are server-side `MFLIP_FLW_TEST_SECRET`, `MFLIP_FLW_WEBHOOK_HASH` and `MFLIP_FLW_QA_RETURN`. The webhook path is `POST /providers/flutterwave`. No concrete production or sandbox callback was changed or registered. Never store private keys in an image or use real business accounts in the emulator.

## Local QA recipe

Use the existing Firebase Auth and Firestore emulators with project `demo-mflip-l2a`. Auth uses loopback port 9099 and the API loopback port 8797. Use separate random synthetic advertiser and moderator credentials generated by the harness. The moderator alone receives the sponsorAdmin claim. The harness clears inherited provider settings, enables only local sponsor and invite QA, and leaves rankings, payments, ads, account deletion and live referral settlement disabled.

```powershell
flutter pub get --enforce-lockfile
flutter build web --release --no-web-resources-cdn --pwa-strategy=none -t lib/challenge_main.dart --output website/review/l2a-play-build
firebase emulators:exec --only auth,firestore --project demo-mflip-l2a "node server/wallet/qa-l2a.mjs"
```

Add `--browser` to the Node command where the existing website Playwright packages and Chrome are installed. The private QA frontend ZIP is `website/review/l2a-play-web.zip`, 41 verified entries, 11,712,517 bytes. SHA-256 `c58c9dce6b4b883b43d3d2da2ac7d3ffe24ac80724bd9a7bd8727b8828a4b412`. The build warning came from a Cupertino icon family reference with no bundled font dependency. The pinned Cupertino icon package now provides a tree-shaken font. An unpacked Flutter archive alone cannot serve the data or metadata required by challenge links.

## Security, rollout and rollback

1. Keep L1B restrictions in place. Preserve the live marketing export, noindex, self-signed-origin remediation plan, mailbox and legal gates. Obtain approval for a QA cloud project or explicitly isolated existing project, billing limits and an allowed tester list.
2. Deploy the API revision privately after review. Protect hosted QA with IAM or a reviewed access gateway and deny unlisted paths. Use managed credentials, narrow runtime permissions, bounded instance counts and request deadlines. Add distributed ingress throttles for unauthenticated challenge/referral lookups and authenticated per-UID quotas where needed. The existing in-process referral limiter is per peer and per instance. It does not cover challenge reads or provide a global limit. Trust forwarded client addresses only from a controlled gateway.
3. Verify 401 unauthenticated and invalid tokens, cross-account and role denial, 404 for unregistered handlers after authentication, 429 limits, safe logs and timeouts, liveness plus protected readiness. Redact Authorization, session content, opaque URLs and callback query strings in gateway logs. Apply short retention and verify an incident can be investigated by route and status without collecting identity data.
4. Verify protected Play routing and artifacts, then separately verify Sponsor Studio sign-in, role isolation and sandbox payment signatures. Keep service DNS and feature gates unchanged while testing. Do not announce activation before owner approval and all dependency checks pass.
5. Record previous immutable revisions and gateway/feature-gate settings. If QA fails, shift traffic to the previous revision or remove QA ingress, revoke QA access and verify the service can no longer be reached. Never roll back wallet data blindly. For local rollback the harness terminates its own HTTP process and Firebase CLI stops its disposable emulators.

## Verification

- Fresh Flutter Web release compiled successfully. CupertinoIcons.ttf was bundled and tree-shaken to 1,472 bytes. The previous missing-font warning did not recur. The lockfile, targeted Flutter analysis and engine boundary check passed.
- Three Flutter challenge tests passed, covering deterministic boards, attributed store URLs, portrait play, resize, timeout, replay and a board clear. The real browser check used the Pixel 7 Chrome emulation profile. It loaded a seeded challenge, tapped Play, captured active gameplay, opened the referral landing and followed its practice deep link to a playable boot. Physical browser coverage and actual installed-app handoff remain open. No public store destination was enabled.
- Local Firebase emulator integration passed health, missing and invalid tokens, advertiser rejection from admin listing, moderator access, disabled ad verification and ranking, sponsor catalog without checkout, challenge creation and metadata, missing challenge, invite landing and practice and HTTP 429. Sponsor payment provider verification was not exercised. The separate Node regression run passed all 38 executed tests.
- The API port closed on harness exit. Firebase CLI stopped Auth, but some Windows Firestore processes remained listening after the CLI reported shutdown. The run-owned Java processes were identified by their emulator JAR, launch time and ports, then stopped. The isolated QA listeners were down on recheck.
- Verified live apex HTTP 200 and all three service homepages HTTP 503. No remote configuration changed. Local mobile evidence is `website/review/l2a-local-gameplay.png`. The logs and browser ZIP remain ignored.

## Affected files

- `pubspec.yaml` and `pubspec.lock` add the pinned Cupertino font package.
- `server/wallet/http.mjs` adds a no-store process liveness endpoint.
- `server/wallet/challenge_host.mjs` accepts a QA artifact directory so builds need not replace an existing local artifact.
- `server/wallet/qa-l2a.mjs` is the emulator and optional mobile browser smoke harness.
- `docs/phase-12.md` standardizes the Sponsor Studio hostname and this runbook records L2A preparation.
- `docs/launch-l1b.md` was already present as an untracked runbook and is carried forward.
