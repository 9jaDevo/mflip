# L1B hosting audit and release runbook

## Candidate

- Commit `22380e35e4025ee193208088563ad73004c6c53c`, annotated tag `launch-l1a-official-website`.
- Private archive `website/review/l1a-cpanel.zip`, 110 static files. Verified SHA-256 `e33c7dd9d42463997be12f0455691164a18b802787f7607428fb0d60413b4821`.
- The archive contains prerendered HTML, assets and Apache configuration. Hosting serves static files without Node.js. The local Apache preview confirms static serving. Shared-host support for the individual Apache directives still needs staging verification.

## Read-only audit

Pre-deployment observations from December 24, 2026. Cloudflare is authoritative. The five configured hosts resolved to Cloudflare and returned successful HTTPS responses with directory listings. The apex edge certificate verified and expires March 24, 2027. See the deployment section below for the final apex and www behavior and the separately verified origin TLS status.

| Host | Intended purpose | Observed |
| --- | --- | --- |
| mflipgame.com | Canonical website | HTTPS 200 directory index. Missing path returns a generic 404. |
| www.mflipgame.com | Canonical redirect | HTTPS 200 directory index. HTTP redirects to HTTPS www and retains path/query. Apex redirect pending. |
| play.mflipgame.com | Browser game and challenge links | HTTPS 200 directory index. Preserve independent root and /c/ and /r/ contracts. |
| sponsors.mflipgame.com | Sponsor Studio | HTTPS 200 directory index. Preserve independent root. |
| api.mflipgame.com | Reserved API | HTTPS 200 directory index. Preserve independent root. |
| staging.mflipgame.com | Proposed private acceptance | No public DNS resolution. Confirm an existing protected preview or obtain approval for a dedicated staging record. |

The directory listings are a pre-launch exposure to inventory and address through separately approved, root-specific changes. Dashboard checks pending include exact document roots and contents, shared-root relationships, aliases, origin certificate, Cloudflare SSL mode, rewrite/cache rules and mail provider settings. Preserve hidden files, ACME validation paths, existing redirects and all mail and sibling services. Public DNS queries returned no MX, SPF `v=spf1 -all` and strict DMARC reject. Mailbox readiness is unverified. Confirm the intended provider, explicit mail routing, SPF, DKIM and DMARC alignment, then verify inbound mail and an outbound reply with a controlled mailbox. Preserve existing records until an authorized mail setup is confirmed.

## Protected acceptance

1. Choose an independent HTTPS preview hostname and document root outside existing roots. Inspect the directory including dotfiles. If a new DNS record is required, obtain approval before adding it.
2. Apply cPanel Directory Privacy or an approved access gateway to the empty root first. Add `X-Robots-Tag: noindex, nofollow, noarchive` to staging responses and bypass shared edge caching. Use a staging-only restrictive robots file as an extra safeguard. Verify a clean unauthenticated session cannot fetch HTML, assets, sitemap or media kit.
3. Extract the checksum-verified ZIP into a private workspace. Activate only its static contents and preserve auth directives when installing the archive's .htaccess. Keep staging settings outside the production package. Check authenticated access, unauthorized denial, certificate, header and cache behavior, compression, MIME types, directory listing prevention and a genuine custom 404.
4. Check all nine routes with direct navigation and refresh. Check internal links, source metadata, mobile/desktop images, fonts and the media kit. Exercise cinematic transitions, interaction and reduced motion. Capture actual hosted screenshots, walkthrough and mobile/desktop Lighthouse reports without recording credentials. Hosted verification is pending staging access.

## Backup, cutover and rollback

1. Before authorized cutover, save an off-root archive of current apex and www roots including dotfiles and record root mappings, redirect settings, cache rules, file permissions and backup checksum. Retain sibling and mail configurations. Test extraction into a separate private directory and compare file counts and hashes.
2. Use the approved pristine archive for production. The included .htaccess canonicalizes apex HTTP and www while preserving paths and query strings. Verify origin TLS and Cloudflare Full (strict) first to avoid redirect loops. Test HTTP and HTTPS for both names. Preserve any existing certificate validation requirements.
3. Prefer a supported root switch or a same-filesystem directory swap after staging verification. Keep the previous tree available off-root. If validation fails, restore the prior root and rules, purge affected cache URLs and retest apex, www and siblings. Local rehearsal swapped an extracted candidate into a synthetic root and restored both original files including .htaccess byte for byte. A hosting-side restore rehearsal remains pending.

## Search, legal and go-live gates

- [x] Verify the checkpoint and archive checksum.
- [x] Check canonical URLs, sitemap locations, titles and descriptions for all nine static routes. Parse homepage VideoGame JSON-LD. The production robots file allows crawling and points to the apex sitemap.
- [x] Verify dashboard settings, root separation, inventory and hosted behavior on the authorized production URL.
- [ ] Install and verify a trusted certificate at the origin and validate strict TLS.
- [ ] Rehearse hosting rollback and record private backup checksum.
- [ ] Verify mailbox operation. Obtain privacy, terms, deletion and copy approvals. Confirm platform brand usage and retain Coming Soon until destinations are approved.
- [x] Obtain authorization for direct public website delivery. The owner waived staging.
- [ ] Obtain separate authorization for DNS changes, search indexing and any production service activation.
- [ ] After indexing authorization, remove the apex noindex header, verify production canonicals, sitemap and JSON-LD, then check a sampled public crawl.
- [ ] After authorization, add a Google Search Console Domain property and place its generated verification TXT at the apex without replacing mail TXT records. Verify ownership and submit the canonical sitemap only once the public site is approved. In Bing, import the verified Search Console property or use the account-issued verification record, then submit the same sitemap. [Google ownership documentation](https://support.google.com/webmasters/answer/9008080) · [Bing verification documentation](https://www.bing.com/webmasters/help/add-and-verify-site-12184f8b)

## Authorized direct production deployment

The owner authorized using the production URL directly and waived staging. cPanel confirmed the apex root at `/home/mflipgame/public_html`. The three service subdomains have independent virtual hosts with nested roots named `play.mflipgame.com`, `sponsors.mflipgame.com` and `api.mflipgame.com`. The apex initially contained these directories, `cgi-bin` and the cPanel-generated PHP handler configuration. No old website files needed replacement. The original 281-byte Apache file was copied to `/home/mflipgame/l1b-apex-htaccess-backup-20261224`, outside the web root. To roll back, move only the added website files listed in the private deployment ZIP out of public_html and restore that copy as `public_html/.htaccess`. Preserve the four pre-existing directories.

The original 110-file package remains unchanged. The 109 content files were uploaded privately as `l1b-site-content.zip` and extracted into the apex root. The Apache configuration was applied separately so the existing PHP handler could be preserved and website rules scoped by hostname. The website and redirect send `X-Robots-Tag: noindex, nofollow` pending indexing authorization. HTTP apex and HTTPS www redirect to HTTPS apex while preserving the path and query. Cloudflare DNS has proxied A records for the apex and service hosts, a proxied www CNAME to the apex and no MX entry. No DNS records were changed.

All nine routes responded with HTTP 200. The custom error path returned 404. HTTPS loads through the Cloudflare edge. Cloudflare uses Full encryption mode. Direct origin validation reproduces an untrusted self-signed certificate. Obtain an appropriate origin certificate and independently verify strict TLS as a separate operation. Cloudflare had cached two pre-launch 404s and an old robots response. Only the three affected apex URLs were purged. The Apache HTML cache policy uses `no-cache, no-transform` to prevent Cloudflare email rewriting and script injection. Origin gzip remains enabled. MIME types were verified for AVIF, XML, ZIP and WOFF2. Cache headers vary by asset type, with immutable caching restricted to successful Next.js static assets.

Production site delivery is authorized. Indexing, mailbox provisioning and production game services remain gated. Preserve the legal, provider, privacy and platform gates above. No source changes or new commits were made for this deployment.

### Hosted acceptance evidence

- Public fetches of all 109 content files matched the deployment ZIP byte for byte after the cache correction. The original archive checksum remains unchanged.
- The hosted Playwright suite passed. It covered nine routes, 27 link targets, the cinematic and matching interactions, five browser modes and accessibility checks. See `website/review/l1b-hosted-final-tests.log`.
- Hosted platform captures are in `website/review/l1b-platform-1366.png` and `website/review/l1b-platform-390.png`. Browser walkthroughs are in `website/review/l1b-hosted.mp4` and `website/review/l1b-hosted-mobile.mp4`. Mobile uses Chrome touch emulation. These files remain private.
- All four availability entries retain Coming Soon. The legal pages retain their accepted preview status. The verified website documents do not establish business mailbox delivery.

Hosted Chrome Lighthouse lab results

| Run | Performance | Accessibility | Best Practices | SEO | LCP | TBT |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Mobile | 77 | 100 | 100 | 69 | 2.1 s | 860 ms |
| Mobile repeat | 82 | 100 | 100 | 69 | 2.0 s | 620 ms |
| Desktop | 97 | 100 | 100 | 69 | 0.9 s | 20 ms |

The sole failed SEO audit was crawlability, consistent with the intentional noindex header. Hosted mobile performance remains below the L1A target of 90 in these samples, with elevated TBT. These are lab measurements. No specific cause for the hosted mobile variance was confirmed. Reports are stored as `website/review/l1b-lighthouse-*.report.html`.

## Production hardening audit

### Origin TLS

Cloudflare edge HTTPS works. Direct SNI probes found self-signed certificates for the apex, www via the apex certificate, play, sponsors, API and the proxied cPanel hostname via the apex certificate. cPanel certificate status confirms self-signed certificates. The account UI exposes certificate request and installation options. A Run AutoSSL control was not observed in the status view. Request managed AutoSSL from the host and confirm its HTTP or DNS validation path while the Cloudflare proxy stays in place. Alternatively use a publicly trusted certificate or, for exclusively proxied endpoints, Cloudflare Origin CA. Prefer public trust for services that are also accessed directly. A conventional wildcard plus apex can cover the listed first-level names if issuance and installation are supported. Confirm the certificate is installed on each SNI vhost and inspect expiry, names, chain and hostname validation with the intended CA. Include proxied cPanel in the checks before asking for Full (strict). Retain the current certificate configuration and Full mode as rollback. No certificate was issued or installed during the audit.

### Directory exposure

The apex serves the website. The www endpoint redirects to it. Apex requests for .htaccess, /cgi-bin/, /_next/static/ and the nested play, sponsors and API directories returned 403. Each of the three service hostnames still returns an autoindex listing with a cgi-bin link. Public inventory revealed the directory names and listing metadata. No sensitive file serving was demonstrated.

Approval requested for the following changes in each service root individually. Back up any existing .htaccess outside the web root. Preserve its handlers and ACME paths. Add `Options -Indexes` and scope an exact-root unavailable response to that service hostname. Use HTTP 503 and a hostname-scoped, static plain-text or HTML error document with `no-store` and `X-Robots-Tag: noindex, nofollow`. Preserve other paths and verify they do not reveal listings, including when requested as nested paths on the apex. Validate each root separately, including GET and HEAD, www redirect, an apex content route, and unaffected sibling behavior. Roll back by restoring the per-root backup and removing only the added placeholder file. The earlier local backup/swap rehearsal passed. Hosting-specific rollback of these proposed rules remains untested because the rules were not applied.

### Business mailbox

cPanel Email Accounts showed only the system account. No cs mailbox was present. The local cPanel zone has priority 0 MX pointing to the apex and a mail CNAME pointing to the apex. Cloudflare is authoritative and has no MX. Do not publish the local MX and CNAME as-is because the apex is proxied. Confirm a provider-supported direct mail hostname, SMTP and IMAP TLS name and mail routing with the host before proposing a DNS-only mail endpoint. cPanel suggested one apex SPF TXT authorizing the host IP and a DKIM TXT under default._domainkey.mflipgame.com. Use provider-issued values when approved. Keep strict DMARC reject and verify alignment instead of weakening it to mask delivery errors. Obtain mailbox/provider confirmation, exact DNS approval and an approved external test recipient. Verify both directions and inspect authentication results without storing mailbox credentials.

### Hosted performance

Five cold-browser hosted measurements used Lighthouse 13.9.1 default simulated mobile throttling and 4× CPU slowdown, matching the historical local profile. Reports are in `website/review/l1b-hardening-mobile-*.json`.

| Run | Performance | LCP ms | TBT ms | Transfer bytes |
| --- | ---: | ---: | ---: | ---: |
| 1 | 77 | 2303 | 741 | 656368 |
| 2 | 67 | 2352 | 2160 | 656265 |
| 3 | 67 | 2424 | 1845 | 656293 |
| 4 | 70 | 2319 | 1639 | 656357 |
| 5 | 74 | 2236 | 1073 | 656360 |
| Median | 70 | 2319 | 1639 | 656357 |

Historical local median was 95, with LCP 1589 ms, TBT 253 ms and transfer 653751 bytes. The hosted HTML is dynamic and gzip-compressed. The HTML policy prevents Cloudflare rewriting. The site already defers animation imports for reduced motion and prepares scene timelines ahead of the viewport. In sample 3 the document server response increased from 12 ms local to 328 ms hosted. Main-thread style/layout and unattributed work also increased. The same JavaScript chunks appear among startup costs. Transfer grew less than 0.5 percent, so asset weight does not explain the observed blocking. Timing and trace attribution do not isolate a single cause. Performance acceptance remains open.

### Publication

Fresh local control runs with the same CLI settings scored 91 and 87, with LCP about 3.0 s and TBT 187 and 336 ms. This reproduces local score variance while retaining substantially lower blocking than the hosted samples. Local server response clocked 13 and 5 ms. The comparison supports further investigation of hosted startup timing and main-thread work before any animation changes.

Privacy and Terms identify game policies as pending review. The accessible account-deletion page contains operational instructions and retention statements, including an email intake path whose mailbox is unverified. Obtain formal approval of the wording and verify the operational workflow before publishing it as final guidance. Preserve noindex, Coming Soon status and service isolation. Only this runbook was updated during the hardening audit.

### Approved changes awaiting cPanel access

Follow-up after the session was restored. The API root's existing Apache configuration was copied to `/home/mflipgame/l1b-api-htaccess-backup-20261224`. The scoped availability rules were appended and cPanel confirmed the save. Live HTTPS verified API 503, no-store and noindex. The apex remained 200 with noindex and www remained 301. Play and sponsors still returned 200 at their roots and their changes remain pending. The play root contains an existing .htaccess whose backup was started but not verified. Inspect the backup destination before retrying. The cPanel Terminal WebSocket handshake failed, and File Manager access stopped when the computer-use connection disconnected. Certificate and mailbox changes remain pending.

The owner approved the three service-root changes and origin certificate installation, and selected cPanel for mail. The previous control-panel hostname did not resolve during this session. The apex /cpanel entry point reached the provider login, which requires the owner to renew the session. No production write was made.

Candidate rule files are prepared privately under `website/review/l1b-service-hardening`. Before uploading, inventory dotfiles in each destination and copy any existing configuration off-root. Merge the candidate into existing configuration if present. Each file returns a hostname-scoped 503 at the root with no-store and noindex, and disables directory listings. Verify the status, headers and sibling paths after application. The live probes still returned directory indexes under the three service hostnames and noindex at the apex. The candidate files have not been verified on Apache. No DNS or Cloudflare TLS mode change was authorized.

### Service-root restrictions installed

Reconnected to authenticated cPanel and verified that the original play and sponsors Apache files were backed up outside public_html as `/home/mflipgame/l1b-play-htaccess-backup-20261224` and `/home/mflipgame/l1b-sponsors-htaccess-backup-20261224`. Both roots contained only the existing .htaccess and cgi-bin. Appended directory-index disabling and a 503 rule covering every ordinary path, including requests through the corresponding nested apex directories. Preserved the existing cPanel PHP handlers. The narrower private draft was not deployed.

Live HEAD and GET requests returned 503 for both service homepages, /index.html and /cgi-bin/. HEAD requests to /.htaccess and both nested apex paths returned 503. Both service hostnames return noindex and no-store. The nested apex responses carry the apex cache policy. The apex home, privacy, terms, account-deletion and sitemap remain 200. The www redirect still returns 301. The accepted API configuration was untouched and its homepage still returns 503.

The rules exclude the standard ACME and pki-validation path prefixes from the new rewrite. A nonexistent ACME token nevertheless returned 503, so HTTP validation is not verified. Require a real challenge-file GET test before counting on that route. The cPanel certificate wizard offers server-side CSR and installation. AutoSSL was not available as a runnable action in the status view. The CSR form interaction did not complete and no issuance or installation was verified. Prefer provider-managed public trust if available. For exclusively proxied HTTPS, an Origin CA certificate generated from a server-held CSR is another option. Verify the certificate and SNI at apex, www, play, sponsors, API and any proxied cPanel endpoint before requesting a zone-wide switch. If an approved Full (strict) cutover produces 526 errors, restore Full and diagnose the origin certificate before retrying.

The cPanel mail plan remains to create cs, confirm the provider's direct mail host and client TLS names and publish a DNS-only target with apex MX after approval. Replace the single deny-all apex SPF with the provider-confirmed sender policy, install the public default-selector DKIM record from cPanel and retain strict DMARC while checking alignment. No test mailbox was approved and no delivery was attempted. DNS rollback is to restore the saved previous record set after accounting for TTLs.

For a service-root rollback, copy its verified off-root original Apache file back into the matching service directory as .htaccess. Preserve the other roots and the apex rules. Recheck the apex, www and the other services after any restoration. A live rollback was not executed.

Direct SNI TLS checks after the service edits failed public-chain validation on all five website hostnames and the cPanel hostname. Separate diagnostic requests by origin IP and explicit service hostname also returned 503, noindex and no-store for the play and sponsors index paths. Those requests bypassed certificate verification solely to inspect the origin response with the known self-signed certificates.

cPanel's suggested SPF was `v=spf1 +ip4:34.246.126.222 -all`. Apply it only after confirming the provider still uses that address for outbound SMTP. The expected public DKIM TXT is the exact current cPanel value at `default._domainkey`. The published DMARC policy is `v=DMARC1; p=reject; sp=reject; adkim=s; aspf=s;`. For MX, obtain the provider-confirmed direct hostname and priority before submitting the exact Cloudflare change for approval. The current authoritative MX query still returned no MX answer.

Five repeat hosted Lighthouse mobile runs scored 84, 86, 82, 83 and 75. Median performance was 83, LCP 2.13 s and TBT 575 ms. The document server response ranged from 251 to 689 ms. TBT improved from the prior 1,639 ms median while the target of 90 remains unmet. The variability across unchanged builds prevents attributing the improvement to the subdomain configuration. One trace again showed layout and script evaluation as the largest named main-thread categories. Site source and cinematic behavior were left intact. Raw reports are in `website/review/l1b-resume-mobile-*.json`.

## Deployment inventory

This audit separates application files from hosting configuration. File Manager showed hidden files. The apex contained the static export and the existing service directories. Play, sponsors and API each showed only .htaccess and cgi-bin at the document root. The API cgi-bin directory was also opened and was empty. No application entry point, distribution assets or runtime package was found in a service document root. This inventory covers the cPanel roots and public services. It does not attest to uninspected hosting accounts or private external deployments.

| Host | cPanel document root | Application status |
| --- | --- | --- |
| mflipgame.com | /home/mflipgame/public_html | Fully deployed for the approved L1A marketing scope. Compared 109 content files fetched over HTTPS against the accepted ZIP and all matched byte for byte. The remaining archive entry, .htaccess, was merged separately for the cPanel PHP handler, canonical redirect, noindex and origin cache policy. |
| play.mflipgame.com | /home/mflipgame/public_html/play.mflipgame.com | Browser application not deployed. No Flutter HTML, JS, CanvasKit or assets in the root. The 503 is an intentional restriction and the application files are absent. |
| sponsors.mflipgame.com | /home/mflipgame/public_html/sponsors.mflipgame.com | Sponsor Studio not deployed. No portal HTML, CSS, JS or images in the root. The 503 is an intentional restriction and the application files are absent. |
| api.mflipgame.com | /home/mflipgame/public_html/api.mflipgame.com | Backend not deployed to the cPanel root. No runtime application package there. The accepted root-only 503 is Apache configuration. No production backend runtime behind this hostname was established by the audit. |

The approved apex ZIP still hashes to SHA-256 `e33c7dd9d42463997be12f0455691164a18b802787f7607428fb0d60413b4821`. Search indexing, public origin TLS trust, approved policy copy, mailbox delivery and hosted mobile performance remain separate gates from website file completeness.

### Next deployment stages

- **API first.** Select an approved managed Node runtime and Firebase environment. The existing `server/wallet/http.mjs` entry point is Node 22+ and intentionally starts only with emulators or an explicitly isolated QA project. It is not a production entry point as configured. Define a production entry point or deployment configuration with least-privilege identity, secure secrets, deployed rules and indexes, health and operational checks, feature gates and rollback. Verify authenticated campaign and challenge contracts in isolation before domain routing. Keep provider callbacks, wallet, competition and administrative routes private or independently gated.
- **Play next.** Use the Flutter web entry point `lib/challenge_main.dart`. The static export is only the browser client. The Node hosting adapter serves dynamic metadata and the challenge and referral routes and depends on approved data and auth services. Prepare an artifact and routing manifest explicitly allowing /c/ and /r/, selected static files, appropriate cache behavior and privacy-reviewed abuse controls. Test expired links, recipient anonymity, mobile browser behavior, app handoff and disabled referral rewards before requesting protected deployment approval.
- **Sponsors after API.** The local portal consists of `sponsor-portal/index.html`, `portal.css` and `portal.js`. Its Node adapter maps images from `playable/src/crypt.jpg` and `web/challenge.jpg`. The portal JavaScript parses without a separate frontend build. Current booking, Firebase sign-in, verified moderation and Flutterwave integration are QA-gated. Resolve the historical singular `sponsor.mflipgame.com` in Phase 12 documentation against the provisioned plural host before approving callbacks or links. Verify isolated advertiser and moderator sessions, provider sandbox callbacks and content compliance before any public access.

No files were uploaded, no restrictions were removed and no production services were activated during the inventory.

Local inventory verification at commit `22380e35e4025ee193208088563ad73004c6c53c`: a fresh Flutter Web release build of `lib/challenge_main.dart` succeeded into the ignored `website/review/inventory-play-build` folder. The directory contains 40 files and 33,113,346 bytes before transfer compression. Flutter reported a CupertinoIcons asset warning while compiling successfully. Browser glyph coverage and end-to-end hosted challenge routing were not reverified on this artifact. The portal adapter smoke test served all five local frontend resources. The API startup test confirmed refusal outside approved QA configuration. Public probes returned 503 for sampled play and sponsor application paths, 503 at the API root and 404 for /health. These public probes are independent of the File Manager inventory.
