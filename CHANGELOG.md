# Changelog

## v1.4.0-beta.2 — Testing channel (2026-12-21)
- Request consent before enabling Wi-Fi for online search and explicit Hardcover verification; cancelling an update keeps the existing result visible. Batch confirmation also discloses that Wi-Fi may be enabled.
- Preserve real Hardcover HTTP status and distinguish TLS, connection and timeout failures without exposing tokens or response bodies; maintain certificate checks and read-only requests.
- Treat HTTP 202 as an unusable lookup response, not proof of a CAPTCHA. Pause DuckDuckGo and rating-site requests for five minutes in the session; extend the existing Google Books HTTP 429 pause to 15 minutes.
- Recover publisher and month/year from verified ComicsBox issue headings even when the filename has no editorial hints, for recognized publishers only. Editorial fields are diagnostic, not written automatically.
- Keep existing cache schema, metadata, Bookshelf integration and personal ratings unchanged.
- 97 simulated test groups passed; new device validation pending. Public test fixtures are synthetic. Storefront branch tracking was verified with Beta.1.

## v1.4.0-beta.1 — First public prerelease (prepared 2026-12-20)
- Complete plugin folder, including the GET HTTPS transport needed by fresh installations.
- Public build requires TLS-capable curl; verifies TLS with curl defaults, respects HTTPS-only redirects, caps response size and elapsed request time, preserves HTTP status for source cooldowns.
- Experimental direct Goodreads and Comic Book RoundUp rating discovery inherited from 1.4.0 Beta; no unverified ratings.
- Open Library edition/title checks and read-only ComicsBox publisher/date diagnostics.
- Bookshelf integration patch remains optional and separately installed.
- GPL-3.0-only for original BookInfo IT source.
- 90 groups of simulated checks pass, including the previous regression suite and synthetic transport checks. Real-device tests and Storefront discovery/install/update are pending.

The pre-existing private 1.4.0 overlay remains separate; this is not a stable release.
