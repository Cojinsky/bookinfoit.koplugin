# BookInfo IT for KOReader

**Current public build: v1.4.0 — stable (validated on the tested device).**

BookInfo IT is a KOReader plugin for retrieving book, manga and comic metadata, Italian synopses and public ratings. It works with local files and offers optional Bookshelf integration.

> v1.4.0 promotes Beta.2 without functional changes. Nine on-device test scenarios passed on a Kindle Oasis 10th generation with Bookshelf 6.9.0, covering Storefront branch updates, Wi-Fi consent and cancellation, read-only Hardcover verification, and book/manga/comic lookups. Other devices and all source combinations are not yet verified.

## English

### Features
- Public ratings and vote counts, with explicit source information. Never changes your personal rating.
- Italian synopses and verified title/author suggestions, with explicit confirmation before saving to KOReader metadata.
- Manga series information from AnimeClick (series-level, not a per-volume rating); ComicsBox issue identity and synopsis for comics. Goodreads and Comic Book RoundUp direct rating search is experimental.
- Supplemental catalog lookups from Open Library and optionally Hardcover (read-only).
- Local offline cache, manual search corrections, diagnostics, optional batch retrieval. If disconnected, online search and explicit Hardcover verification ask before handing off to KOReader's network manager.
- Optional Bookshelf tokens and action integration. Tested against simulated Bookshelf 6.6.2/6.9.0 interfaces; earlier private builds were also tested on a Kindle Oasis 10th generation.

### Requirements
- KOReader on a compatible device with local files and Lua runtime modules supplied by KOReader.
- A working TLS-capable `curl` executable at one of the paths listed in `transport.lua`, and trusted CA certificates. This public build deliberately does not use a TLS fallback with uncertain hostname verification.
- Wi-Fi for online sources; offline cache can still be read without connectivity.
- Bookshelf is **optional**, not bundled. Other devices/versions are not yet verified.

### Installation
1. Back up KOReader, its settings and your existing BookInfo IT plugin (if any).
2. In [Releases](https://github.com/Cojinsky/bookinfoit.koplugin/releases), once the maintainer has published an asset, download `bookinfoit.koplugin.zip`.
3. Extract the contained `bookinfoit.koplugin/` directory into `koreader/plugins/`, merging on updates; do not remove settings or the library.
4. Restart KOReader and enable the plugin in plugin management if needed. Open **Tools → Voto e trama (IT)** or use the local book context menu.
5. For optional Bookshelf tokens, use the separate [patch](patches/2-bookinfoit-tokens.lua) in `koreader/patches/`. It is not automatically installed by the Storefront plugin archive. Restart KOReader after adding it.

### Storefront
The `main` branch currently contains v1.4.0. For an existing installation tracked by Storefront, refresh the Updates tab, re-pull the tracked branch and restart KOReader. Branch tracking was tested with Beta.1 and Beta.2 on a Kindle Oasis. Release asset installation is a separate path and has not been verified. No unofficial updater is bundled.

### Privacy and limits
Online queries may send book title, author, ISBN and requested source URLs to the selected catalog/search service. The plugin does not upload the book itself, the full library, annotations, private ratings or reading progress. Search results and settings stay on the device. An optional Hardcover token is entered locally and used only to authenticate read-only API requests to Hardcover. Never commit your token, cache, settings or Kindle backup to this repository.

The plugin does not generate reviews or ratings, and a missing public rating is not zero. Some sources may be unavailable, change their HTML, block automated access or rate-limit requests. No CAPTCHA/login bypass is supported. Synopses and ratings remain attributable to their external sources; this repository does not distribute books, comics or copied catalog databases. No automated online testing was performed for this public build.

---

## Italiano

BookInfo IT cerca **voti pubblici, trama in italiano, titolo e autore verificati** di libri, manga e fumetti. La cache locale consente di consultare quanto già recuperato senza Wi-Fi. Il voto personale, gli avanzamenti di lettura e le annotazioni non vengono modificati. Il salvataggio dei metadati avviene solo dopo conferma dell'utente.

### Installazione e aggiornamento
- Esegui un backup di KOReader e delle impostazioni.
- Quando la release sarà pubblicata, estrai `bookinfoit.koplugin.zip` in `koreader/plugins/`; non cancellare impostazioni, libri o cache. Riavvia KOReader.
- Per Bookshelf, la [patch opzionale](patches/2-bookinfoit-tokens.lua) va copiata separatamente in `koreader/patches/`. Bookshelf non è incluso.
- È richiesto `curl` con verifica TLS dei certificati e del nome host. Il plugin non disattiva la verifica TLS; se manca curl, le ricerche online non vengono effettuate.
- Storefront: per un'installazione che traccia il branch `main`, apri Aggiornamenti, riesegui il pull dal branch e riavvia KOReader. Il pull della Beta.1 e della Beta.2 è stato collaudato su Kindle Oasis. L'installazione via asset di release resta da verificare.
- Se il Wi-Fi è disattivato, la nuova ricerca e la verifica esplicita di Hardcover chiedono conferma prima della connessione. La consultazione della cache e dei metadati locali non richiede rete.

### Fonti e limiti
AnimeClick (serie manga), ComicsBox (albo), QLibri e altri siti editoriali, Open Library, Hardcover facoltativo, Goodreads e Comic Book RoundUp (percorsi diretti sperimentali). Le fonti possono richiedere chiarimenti sull'identità dell'opera o limitare le richieste. Nessuna valutazione viene inventata. I voti delle serie manga non sono spacciati per voti del singolo volume.

Le richieste online inviano alle fonti i dati bibliografici necessari, non i libri né i dati di lettura personali. Cache e opzioni rimangono in locale. Non caricare mai impostazioni, backup, token o altri dati personali su GitHub.

### Collaudo
97 gruppi di controlli simulati superati (regressioni precedenti, trasporto HTTPS e nuove verifiche). Due suite sintetiche pubbliche sono incluse in `tests/`. La 1.4.0 conserva le funzionalità della Beta.2, collaudate su Kindle Oasis 10ª generazione con Bookshelf 6.9.0: 9 scenari superati (aggiornamento Storefront, consenso e annullamento Wi-Fi, verifica Hardcover in sola lettura, dati editoriali e regressioni di libri, manga e fumetti). Goodreads/DuckDuckGo e Google Libri possono restare indisponibili; i dati editoriali sono in sola lettura. Non sono stati verificati tutti i dispositivi o tutte le combinazioni di fonti.

## License / Licenza
Original BookInfo IT code and its optional integration patch: **GPL-3.0-only**, see [LICENSE](LICENSE). KOReader and optional third-party plugins are separate projects and retain their own licenses. They are not bundled. External service names are used to identify data sources; this is an independent plugin, not affiliated with them.
