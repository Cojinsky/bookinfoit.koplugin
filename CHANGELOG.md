# Changelog

## v1.4.2-beta.11 — Local test build (2026-12-30)

- Verify contiguous linked script credits and preserve first-story boundaries.
- Normalize numbered filenames with technical RCS dates, c2c or scan tags.
- Add three verified series paths and exclude error bodies from request reuse.

## v1.4.2-beta.10 — Development (2026-12-24)

- Normalize explicit date-qualified numbered comic titles, preserve the date as an edition hint, verify the leading editorial date on ComicsBox, reject ambiguous multiple date qualifiers and avoid generic automatic edition substitution.
- Preserve manual query priority, existing cache, migration/undo and metadata behavior.
- 87 local regression test groups across 13 suites passed, seven new; syntax checked. Beta.9 device validation passed for cache, online search with manual correction, diagnostics and Wi-Fi cancellation; Beta.10 and on-device undo remain pending. Stable unchanged.

## v1.4.2-beta.9 — Development (2026-12-24)

- Per-window cache/online/fallback diagnostics; label historical GET statistics and dates. Exact last-migration provenance and distinguish unchanged from subsequently modified entries.
- Persistent grouped migration outcome report for new migrations, compatibility with Beta.8 journals and separate read-only current inspection of missing/conflicting paths. No inferred historical missing list for older journals.
- Preserve all lookup, offline, storage and undo behavior. 80 local test groups across 12 suites passed, six new. Beta.8 Kindle migration/offline validated for a verified issue; Beta.9 device verification pending. Stable unchanged.

## v1.4.2-beta.8 — Development (2026-12-24)

- Offline, explicit cache migration for Kindle's documents → libri or custom disjoint /mnt/us library paths.
- Exact relative-path mapping of moved local books; preserve original cache, manual query and automatic preference; never overwrite existing destination data or infer edition identity from filenames alone.
- Checked sibling-file staging and atomic replacement per settings file; persistent last-migration undo journal, partial-failure recovery; preserve modified destination entries and originals.
- 74 test groups across 11 local suites passed; actual Kindle testing pending.

## v1.4.2-beta.7 — Development (2026-12-23)

- Recognize Italian localized anti-bot verification and retain existing bounded cooldowns.
- Read verified anthology story titles and explicit credits from Collezionismo Fumetti and the official Topolino website, with source-pinned cache provenance.
- Add conservative historical Topolino, Zio Paperone and I Grandi Classici Disney paths with year/issue validation; no automatic generic plot for an unsupported identified anthology.
- Prioritize story index in the anthology view, preserve cached verified data and leave unverified details absent.
- 65 groups across 10 synthetic regression suites passed; real device testing pending.

## v1.4.2-beta.6 — Development (2026-12-22)
- Follow exact issue links from the live Collezionismo Fumetti series layout; verify detail heading, historical breadcrumb, publication date, publisher and page fields. No hardcoded issue IDs.
- Add date-only independent Losi Arnaldo archive fallback, precise title/link diagnostics and INDUCKS verification page recognition with per-source cooldown.
- No fabricated story list, ratings or plot. Preserve all verified per-file data and offline behavior. The #119 live issue confirms May 1990, Walt Disney Company Italia, and 292 pages; story index and Kindle testing remain pending.
- Nine test suites passed (58 groups, eight new). Stable unchanged.

## v1.4.2-beta.5 — Development (2026-12-22)
- Normalize Disney structured archive names without changing files or using scan credits as authors.
- Dedicated historical Paperino Mese #98–170 catalogue lookup: experimental INDUCKS issue lookup, exact numbered Collezionismo Fumetti bibliography, historical alias verification, fail closed on ambiguity or disagreement. No generic book search for this route.
- Separate read-only edition and story index from synopsis and rating. Persist a verified partial anthology per file, preserve verified same-query cache on failed refresh, do not automatically request network on reopen.
- Eight synthetic suites passed (50 test groups, 10 new); live HTML and device testing remain pending for the new providers. Stable branch unchanged.

## v1.4.2-beta.4 — Development (2026-12-22)
- Recover identity from a prefixed structured filename only when a single leading ø/Ø explains the series mismatch and the exact local subtitle, ComicInfo title/series/number and parent folder corroborate the candidate. Keep legitimate series initials, explicit queries, files, metadata and caches unchanged. Remote issue verification remains mandatory.
- Beta.3 device testing found this real filename anomaly. Seven bundled synthetic suites passed (40 groups, 6 new); Beta.4 device test pending.

## v1.4.2-beta.3 — Development (2026-12-22)
- Recover verified search candidates from structured comic filenames when local metadata contains only the episode subtitle; respect contradictory ComicInfo fields. General rule applies to all supported structured comic filenames.
- No changes to manual overrides, source verification, metadata writes, per-file cache, manga cache or Bookshelf integration.
- Six bundled suites passed: 34 simulated test groups (9 new). Fresh device validation pending.

## v1.4.2-beta.2 — Development (2026-12-21)
- Use consistent EDITORE •, DATA • and FONTE • labels for verified editorial data; source name replaces the inline read-only wording. Data stays read-only and diagnostics retain that indication. 114 simulated test groups passed; visual device test pending.

## v1.4.2-beta.1 — Development (2026-12-21)
- Split verified ComicsBox editorial details into separate publisher, date and read-only source lines, preserving original date precision and omitting missing values. Presentation-only change; 114 simulated test groups passed, device visual validation pending.

## v1.4.1 — Stable (2026-12-21)
- Promote v1.4.1-beta.2 unchanged except for version labels, HTTP user-agent version and documentation.
- Verified on the test Kindle: automatic structured archive-name recognition, exact ComicsBox issue lookup, and offline reopening with no Wi-Fi prompt; previous Beta.1 checks covered books, manga, comics, metadata saves and shared manga cache.
- 111 simulated test groups passed. Editorial fields remain read-only; ratings may be unavailable or series-level. External source availability and other devices are not guaranteed.

## v1.4.1-beta.2 — Development (2026-12-21)
- Fix recognition of explicitly structured underscore-separated comic archive names with SBE publisher, a valid technical date and known technical suffix; verify series, issue, subtitle and publisher against the catalogue. Do not treat archive dates or scan credits as editorial facts.
- Correct singular/plural diagnostics and clarify whole-second duration resolution.
- Preserve metadata, cache, source verification and stable release; 111 simulated test groups passed. The archive-name and offline reopening regressions subsequently passed on the test Kindle.

## v1.4.1-beta.1 — Development (2026-12-21)
- Revalidate verified issue and editorial URLs before searching indexes or search engines again; reuse verified Italian source pages.
- Bounded memory-only GET reuse and five-minute ComicsBox discovery index cache; explicit refresh bypasses shared index reuse; issue pages are re-fetched on every search.
- Open cached verified comic identities without silently retrying incomplete data. Explicit Refresh remains available.
- Show verified publisher and month/year in the main result; do not write editorial metadata.
- GET request/reuse counts and total search duration in diagnostics; temporary ComicsBox access cooldown shared across searches.
- Preserve v1.4.0 cache and settings; no change to personal ratings or saved metadata. 105 simulated test groups passed; device validation pending.

## v1.4.0 — Stable (2026-12-21)
- Promote v1.4.0-beta.2 with version labels and documentation updated; no functional code changes.
- Nine on-device scenarios passed on Kindle Oasis 10th generation with Bookshelf 6.9.0, including Storefront branch updates, Wi-Fi consent/cancellation, read-only Hardcover verification, ComicsBox editorial diagnostics and regression lookups.
- Known limitations: external source availability (including HTTP 202/429), editorial fields remain read-only, manga data may be series-level, and transient E-Ink ghosting was observed during a refresh. Other devices are not yet verified; v1.4.0 release-asset installation was subsequently verified on the test Kindle.

## v1.4.0-beta.2 — Testing channel (2026-12-21)
- Request consent before enabling Wi-Fi for online search and explicit Hardcover verification; cancelling an update keeps the existing result visible. Batch confirmation also discloses that Wi-Fi may be enabled.
- Preserve real Hardcover HTTP status and distinguish TLS, connection and timeout failures without exposing tokens or response bodies; maintain certificate checks and read-only requests.
- Treat HTTP 202 as an unusable lookup response, not proof of a CAPTCHA. Pause DuckDuckGo and rating-site requests for five minutes in the session; extend the existing Google Books HTTP 429 pause to 15 minutes.
- Recover publisher and month/year from verified ComicsBox issue headings even when the filename has no editorial hints, for recognized publishers only. Editorial fields are diagnostic, not written automatically.
- Keep existing cache schema, metadata, Bookshelf integration and personal ratings unchanged.
- 97 simulated test groups passed; new device validation subsequently completed for v1.4.0. Public test fixtures are synthetic. Storefront branch tracking was verified with Beta.1.

## v1.4.0-beta.1 — First public prerelease (prepared 2026-12-20)
- Complete plugin folder, including the GET HTTPS transport needed by fresh installations.
- Public build requires TLS-capable curl; verifies TLS with curl defaults, respects HTTPS-only redirects, caps response size and elapsed request time, preserves HTTP status for source cooldowns.
- Experimental direct Goodreads and Comic Book RoundUp rating discovery inherited from 1.4.0 Beta; no unverified ratings.
- Open Library edition/title checks and read-only ComicsBox publisher/date diagnostics.
- Bookshelf integration patch remains optional and separately installed.
- GPL-3.0-only for original BookInfo IT source.
- 90 groups of simulated checks pass, including the previous regression suite and synthetic transport checks. Real-device tests and Storefront branch update were subsequently completed.

The pre-existing private 1.4.0 overlay remains separate from the public build.
