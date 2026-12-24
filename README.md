# BookInfo IT for KOReader

**Development build: v1.4.2-beta.10 — testing only. Stable release: v1.4.1.**

BookInfo IT is a KOReader plugin for retrieving book, manga and comic metadata, Italian synopses and public ratings. It works with local files and offers optional Bookshelf integration.

> v1.4.1 promotes v1.4.1-beta.2 without functional changes. 111 simulated test groups passed. Device testing on a Kindle Oasis 10th generation with Bookshelf 6.9.0 confirmed books, manga, ComicsBox issue identification, native Bookshelf integration, metadata saves, shared manga series cache, the corrected structured archive filename, and opening that verified comic offline without a Wi-Fi request. Other devices and all source combinations are not yet verified.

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
The `main` branch contains stable v1.4.1. The `develop` branch is for testing builds; select it in Storefront branch tracking, pull and restart KOReader. To use the stable version, select the stable release in Storefront Versions, install it, and restart KOReader. Branch updates and installation of the earlier v1.4.0 release were verified on the test Kindle. No unofficial updater is bundled.

### Changes in v1.4.2-beta.10
- Separate an explicit trailing publication date from the title of a numbered comic with an episode separator: Italian month + year, ISO year-month, year only, or numeric month/year in a manually entered search. Retain the hint for exact issue/episode/date verification against ComicsBox; never rename the file or infer editorial data from its filename. Conflicting multiple dates require correction. No generic automatic fallback to an unverified edition.
- Existing cache entries, manual search preferences, storage/migration format, offline behavior and Bookshelf settings are unchanged. Existing manual searches retain priority. The Arthur King missing-synopsis case is not changed by this patch.
- 87 local test groups in 13 suites passed (seven new); Lua syntax checked. Beta.9 device tests confirmed migrated and newly created offline cache, diagnostics, manual preferences and Wi-Fi cancellation. Beta.10 device validation and isolated on-device undo remain pending. Stable stays v1.4.1.

### Changes in v1.4.2-beta.9
- Diagnostics distinguishes opening a per-file cache entry, shared series cache, an online search, and a failed online search falling back to cache. Historical GET statistics and saved search dates are explicitly labelled, not presented as new requests. A migrated file is matched against the last completed journal by exact destination path; identical and subsequently changed results are distinguished. Original and destination paths are shown when known.
- **Dettaglio ultima migrazione** is available under the migration menu. Lists the recorded associations with cache/manual/automatic flags, roots, timestamp and phase, grouped skipped outcomes for new migrations, and a separate read-only analysis of the current filesystem. Beta.8 journals retain the successfully planned items, not the historical skipped filenames; the current analysis can identify files missing today, but is not a reconstruction of past outcomes. No new migration is needed to view the Beta.8 report.
- No changes to the lookup or Wi-Fi policy, cache identity, metadata writes, Bookshelf configuration or undo safeguards. No new online providers. Paths are shown locally only.
- 80 test groups across 12 local suites passed, including six new diagnostic/report regression groups. Beta.8 received real Kindle validation for cache migration and offline reopening of a verified issue with manual query intact. Beta.9 UI and on-device undo still need validation before promoting to stable; the published stable stays v1.4.1.

### Changes in v1.4.2-beta.8
- New offline **Migra cache / cambio cartella** menu in BookInfo IT. The default route is `/mnt/us/documents` → `/mnt/us/libri`; custom disjoint Kindle library paths are supported.
- Move the books first with filenames and relative subfolders unchanged (retain each book's sidecar, and do not delete the original Kindle documents folder). Review the preview and confirm. Only destination files that exist at the identical relative path, with the old file absent, receive a copy of their old cache entry and manual/automatic query preferences. The old associations remain untouched. Existing destination data, case collisions, missing files, source files still present, symlinks and unsafe paths are skipped. The legacy cache lacks file fingerprints: the user must ensure files are the same editions; no fuzzy title/filename-only matching is attempted.
- Settings are staged, checked and atomically replaced individually; a persistent journal allows undo of the most recent migration, including an interrupted one. Undo removes only unchanged copies whose original remains identical. Later edits and refreshed destination records are retained. The next migration replaces the previous undo journal; existing original entries are kept.
- No network, book-file changes, thumbnail/index rebuild or metadata writes are performed by migration. KOReader home folder, Bookshelf shelves, reading statistics, other plugins and temporary search failures are not migrated by this function.
- 74 local test groups across eleven suites passed, including filesystem staging, simulated failure recovery, cache/preference persistence and offline reopening. Device validation remains required.

### Changes in v1.4.2-beta.7
- Recognize the Italian anti-bot heading "Controllo se sei un robot" as an access challenge, not an issue mismatch; keep the existing five-minute source cooldown without bypass attempts.
- Collezionismo Fumetti issue-level story accordion: verified titles and explicit writing/drawing credits (excluding covers), with separate index provenance. The [Paperino Mese #119 record](https://www.collezionismofumetti.com/fumetti.php?idx=26108) still exposes only its cover, so no index is guaranteed for that issue.
- Additional conservative anthology routes: historical Topolino libretto #1–999, Zio Paperone #1–216 and I Grandi Classici Disney #1–99 (explicit editorial year required, exact group/issue/date verification). The official Topolino site is consulted for #3519–5000 when present, for example [#3668](https://www.topolino.it/topolino/3668/). These are candidate ranges, not a guarantee of catalogue coverage. Unsupported editions do not fall back to generic book plots. Publisher fields are not inferred.
- Display the story index before the unavailable overall plot; preserve verified cached titles and credits on failed refreshes. No story-level credits are promoted to book authors, and no fabricated rating, plot or automatic metadata write.
- 65 test groups in ten suites passed (seven new); the new tests use minimized HTML fixtures based on observed layouts. Kindle and live parser validation remain necessary. Existing verified cache entries and stable branch unchanged.

### Changes in v1.4.2-beta.6
- Correct the live Collezionismo Fumetti catalogue navigation: discover the exact numbered issue link on the series page, then verify the dedicated issue heading, historical group breadcrumb, date and explicitly labelled editorial fields. No hardcoded per-issue IDs. The live [Paperino Mese #119 record](https://www.collezionismofumetti.com/fumetti.php?idx=26108) confirms May 1990, Walt Disney Company Italia and 292 pages.
- Detect non-usable INDUCKS Anubis/Cloudflare verification responses; observe a five-minute per-source access cooldown without attempting to bypass challenges. Diagnostics distinguish missing links, wrong headings and source access issues; report bounded actual received headings. The [Losi Arnaldo archive](https://www.losiarnaldo.com/arnaldo/fumetti/Disney/Paperino/Paperino_Mese.php) is a date-only fallback for exact issue captions when neither primary catalogue verifies the issue.
- Keep story index separate, never treat a cover as a story, never invent a synopsis/rating or infer a publisher from a breadcrumb. The #119 source page has only a cover entry; its story index is not verified. INDUCKS parsing remains experimental pending usable live content.
- 58 test groups in nine bundled suites passed (eight new). Minimized fixtures reproduce the observed Collezionismo Fumetti HTML structure; device Wi-Fi and offline persistence need fresh verification. Scope remains issues #98–170; previous caches, metadata and Stable branch unchanged.

### Changes in v1.4.2-beta.5
- Normalize structured Disney archive names only when issue number, publisher, valid year/month and a known scan marker agree with the filename pattern; scan credits are never authors.
- Dedicated historical Paperino Mese / Super Almanacco Paperino alias for issues #98–170 (Disney Italia run). Look up INDUCKS experimentally and the indexed [Collezionismo Fumetti catalogue](https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P); verify exact issue and publication month/year, reject conflicting sources, and show only independently verified bibliographic fields and explicitly recognized story titles. A story index is NOT a synopsis or public rating. The [GCD series record](https://www.comics.org/series/2578/) documents the historical numbering/title.
- Separate local verified anthology cache; failed refresh preserves the same verified entry, cached reopening requires no Wi-Fi, metadata writes are still opt-in. The dedicated path does not query generic book/rating providers or use manual plot/rating URLs for this anthology. Other titles continue through existing providers.
- The new source parsers were tested against synthetic fixtures based on indexed catalogue facts; the live HTML and device integration still need confirmation. 50 groups across eight public test suites passed, including 10 new groups. Other Disney publication-specific lookups are not yet implemented.

### Changes in v1.4.2-beta.4
- Handle a single leading ø/Ø on a recognized structured comic filename only in the search identity and only when ComicInfo's exact title, series and issue number, plus the parent folder, all agree. Keep the original file and metadata unchanged, and do not strip a legitimate initial letter from a series name.
- Device test of Beta.3 identified this previously untested filename anomaly. All seven bundled synthetic suites now pass (40 groups, 6 new); Beta.4 device testing then confirmed the corrected third Nick Raider issue and offline reopening of the three verified plots.

### Changes in v1.4.2-beta.3
- Recover series, issue and applicable edition hints from recognized structured local comic filenames when the metadata title is just the exact episode subtitle. Conflicting ComicInfo identity prevents this recovery. No series-specific alias, fuzzy matching, automatic metadata write, or new online source.
- Existing manual queries, per-file comic cache and shared manga cache are preserved. Previously failed automatic searches can be retried explicitly.
- All six bundled synthetic suites passed (34 test groups, including 9 new groups). A fresh device test is still required.

### Changes in v1.4.2-beta.2
- Consistent EDITORE, DATA and FONTE labels, each followed by a bullet. FONTE identifies the verified editorial data source; read-only behavior is unchanged and remains explicit in diagnostics. 114 simulated test groups passed; device visual validation pending.

### Changes in v1.4.2-beta.1
- Display verified ComicsBox publisher, date and source on separate lines in the result. Unavailable fields are omitted. No changes to lookup, cache or metadata storage. 114 simulated test groups passed; device visual validation pending.

### Changes in v1.4.1
- Recognize a strictly structured underscore-delimited comic archive name with an SBE publisher marker, a valid technical date and known scan/digital markers. Preserve issue and subtitle; verify against ComicsBox. The archive date is not used as an editorial date.
- Correct diagnostic singular/plural forms and clarify whole-second timing resolution.
- 111 simulated test groups passed; archive-name correction and offline reopening validated on the test Kindle.
- Verified cached issue URLs and previously verified editorial/Italian source URLs are checked directly when applicable, reducing discovery requests.
- Bounded in-memory reuse of duplicate GET responses within a search, and ComicsBox series/index pages across searches for five minutes. Explicit refresh re-fetches indexes and issue details. This is separate from the existing result cache.
- A previously identified comic opens immediately even if a rating or synopsis is unavailable; use Refresh for an online retry.
- Show ComicsBox publisher and month/year in the main result without writing editorial data. Diagnostics report GET attempts, reuse and total elapsed search time; POST requests are excluded from the GET count.
- Respect ComicsBox temporary access limits across searches. No additional bypass or new network service.

### Privacy and limits
Online queries may send book title, author, ISBN and requested source URLs to the selected catalog/search service. The plugin does not upload the book itself, the full library, annotations, private ratings or reading progress. Search results and settings stay on the device. An optional Hardcover token is entered locally and used only to authenticate read-only API requests to Hardcover. Never commit your token, cache, settings or Kindle backup to this repository.

The plugin does not generate reviews or ratings, and a missing public rating is not zero. Some sources may be unavailable, change their HTML, block automated access or rate-limit requests. No CAPTCHA/login bypass is supported. Synopses and ratings remain attributable to their external sources; this repository does not distribute books, comics or copied catalog databases. Live device checks covered selected sources; automated tests use simulated responses.

---

## Italiano

BookInfo IT cerca **voti pubblici, trama in italiano, titolo e autore verificati** di libri, manga e fumetti. La cache locale consente di consultare quanto già recuperato senza Wi-Fi. Il voto personale, gli avanzamenti di lettura e le annotazioni non vengono modificati. Il salvataggio dei metadati avviene solo dopo conferma dell'utente.

### Installazione e aggiornamento
- Esegui un backup di KOReader e delle impostazioni.
- Quando la release sarà pubblicata, estrai `bookinfoit.koplugin.zip` in `koreader/plugins/`; non cancellare impostazioni, libri o cache. Riavvia KOReader.
- Per Bookshelf, la [patch opzionale](patches/2-bookinfoit-tokens.lua) va copiata separatamente in `koreader/patches/`. Bookshelf non è incluso.
- È richiesto `curl` con verifica TLS dei certificati e del nome host. Il plugin non disattiva la verifica TLS; se manca curl, le ricerche online non vengono effettuate.
- Storefront: `main` contiene la stabile v1.4.1; `develop` è destinato alle beta: selezionalo in Storefront, esegui il pull e riavvia KOReader. Per usare la stabile, seleziona la release stabile in Versioni, installala e riavvia KOReader. L'aggiornamento da branch e l'installazione della precedente release v1.4.0 sono stati verificati sul Kindle di prova.
- Se il Wi-Fi è disattivato, la nuova ricerca e la verifica esplicita di Hardcover chiedono conferma prima della connessione. La consultazione della cache e dei metadati locali non richiede rete.

### Novità della 1.4.2 Beta.10
- Nei fumetti numerati con sottotitolo, separa la data finale esplicita (mese italiano e anno, AAAA-MM, solo anno, MM/AAAA nella ricerca manuale). La data è un indizio da verificare su ComicsBox insieme a collana, numero e sottotitolo; non è copiata automaticamente nei metadati. Più date richiedono correzione. Nessun fallback automatico generico verso un'edizione non verificata.
- File, cache esistente, preferenze manuali, registro migrazione e impostazioni Bookshelf invariati. Le ricerche manuali salvate hanno priorità. Nessuna modifica all'estrazione della sinossi di Arthur King.
- 87 gruppi di test in 13 suite locali (7 nuovi); sintassi Lua verificata. Beta.9 collaudata sul Kindle per cache migrata e nuova, diagnostica e annullamento Wi-Fi. Restano da verificare Beta.10 e il ripristino su un file di prova. Stabile pubblicata invariata (1.4.1).

### Novità della 1.4.2 Beta.9
- Diagnostica: indica se la scheda è stata aperta da cache locale, cache condivisa della serie, ricerca online o cache dopo ricerca online fallita. Distingue le statistiche storiche (GET, riutilizzi, durata) dalle richieste dell'apertura corrente. Per l'ultima migrazione completata riporta percorso precedente e nuovo, distinguendo la copia identica al registro da una scheda modificata successivamente.
- Menu **Migra cache / cambio cartella → Dettaglio ultima migrazione**: elenco nominativo con presenza di cache e preferenze, cartelle, data e stato; per le nuove migrazioni mostra gli esiti storici per categoria e, separatamente, un'analisi attuale in sola lettura. Per i registri Beta.8, che non contenevano i nomi dei file saltati, l'elenco dei file mancanti è calcolato sullo stato attuale, non dedotto come esito storico. Non occorre ripetere la migrazione.
- Nessuna modifica alle fonti, alla politica Wi-Fi, alle regole di identità, al salvataggio dei metadati, a Bookshelf o alle protezioni del ripristino. I percorsi sono visualizzati solo sul dispositivo.
- 80 gruppi di test in 12 suite locali (6 nuovi). Beta.8 verificata su Kindle reale per migrazione e riapertura offline di una scheda verificata con preferenze manuali conservate. Prima della stabile resta da collaudare Beta.9 sul dispositivo, incluso il ripristino su un file di prova. Stabile pubblicata invariata (1.4.1).

### Novità della 1.4.2 Beta.8
- Menu **Migra cache / cambio cartella**: percorso predefinito da `/mnt/us/documents` a `/mnt/us/libri`, oppure percorsi personalizzati disgiunti nella memoria Kindle.
- Spostare prima i libri mantenendo identici nomi e sottocartelle relative. L'anteprima non scrive nulla. Dopo conferma, copia nella nuova posizione solo le associazioni prive di conflitti (voti, trame, fonti, indici, crediti e preferenze di ricerca manuale/automatica), conservando le originali. Se l'originale è ancora presente, il nuovo file manca o esiste già una cache diversa, salta il libro. Sono esclusi symlink e percorsi non sicuri. La cache precedente non contiene impronte dei file: è necessario verificare che siano davvero gli stessi libri/edizioni.
- Scrittura delle impostazioni tramite file temporanei verificati e sostituzione atomica per file. **Annulla ultima migrazione** rimuove solo le copie non modificate con originale ancora identico; può recuperare una migrazione interrotta. Il registro riguarda la migrazione più recente.
- Nessun accesso Internet o modifica di libri, metadati, progressi, cartella HOME o impostazioni Bookshelf. I dati dei plugin diversi da BookInfo IT e gli esiti temporanei delle ricerche fallite non vengono migrati.
- 74 gruppi di test in 11 suite simulate (9 nuovi); verifiche locali di scrittura, interruzione, ripristino e riapertura offline. Da collaudare sul Kindle.

### Novità della 1.4.2 Beta.7
- Riconosce la verifica anti-bot in italiano di INDUCKS e rispetta la pausa di cinque minuti per fonte, senza tentare aggiramenti.
- Estrae titoli e crediti espliciti (testi e disegni) dai pannelli delle storie di Collezionismo Fumetti quando la scheda esatta dell'albo è verificata; esclude le copertine. Il n. 119 di Paperino Mese resta senza indice verificato, salvo nuove informazioni della fonte.
- Percorsi aggiuntivi: Topolino libretto storico #1–999, Zio Paperone #1–216, I Grandi Classici Disney #1–99 (serve l'anno editoriale esatto); sito ufficiale Topolino per #3519–5000 quando la pagina esiste. Intervalli candidati, non una garanzia di copertura. Per le altre edizioni evita trame generiche non pertinenti; non deduce dati mancanti.
- Indice prima della trama e provenienza separata; crediti e indice conservati nella cache verificata e consultabili offline. Nessuna trama, valutazione o autore complessivo inventato; scrittura dei metadati sempre esplicita.
- 65 gruppi in 10 suite (7 nuovi); fixture HTML ridotte basate sui layout osservati. Serve il collaudo sul Kindle, nessuna modifica alle cache pregresse, ai file o al ramo Stable.

### Novità della 1.4.2 Beta.6
- Corregge la navigazione reale di Collezionismo Fumetti: trova il link numerico univoco nella collana e verifica intestazione, percorso della collana, data e campi editoriali espliciti della scheda dedicata. Per il n. 119 sono confermati maggio 1990, Walt Disney Company Italia e 292 pagine.
- Diagnostica più precisa con intestazione ricevuta, esito di ricerca del link e gestione delle verifiche anti-bot INDUCKS (Anubis/Cloudflare), senza aggirarle. Pausa per fonte di cinque minuti dopo risposte non utilizzabili o limiti HTTP.
- Archivio Losi Arnaldo come fallback per numero/data esatti, senza dedurre editore/pagine/indice. Niente trama o voto ricostruiti da singole storie; la scheda del n. 119 contiene solo la copertina nella sezione storie.
- 58 gruppi di test in nove suite, otto nuovi. Fixture ridotte basate sulla struttura HTML reale di Collezionismo Fumetti; serve collaudo sul Kindle. Cache locale, dati personali, metadati e ramo Stable invariati. Ambito dedicato: Paperino Mese #98–170.

### Novità della 1.4.2 Beta.5
- Riconoscimento dei filename Disney strutturati: collana, numero, editore e mese/anno di ricerca; sigla tecnica e crediti scansione esclusi. Il filename non viene modificato.
- Percorso dedicato per Paperino Mese / Super Almanacco Paperino, numeri #98–170 della collana storica. INDUCKS sperimentale e Collezionismo Fumetti: verifica del numero e della data; conflitti tra cataloghi rifiutati.
- Dati editoriali e indice delle storie distinti dalla trama: nessuna trama, autore o voto inventato da una storia singola. Titoli riconosciuti solo se verificabili; indice potenzialmente parziale. Cache offline separata e conservazione dei dati verificati al fallimento di un aggiornamento. Per questo percorso non si usano fonti generiche o link manuali di trama/voto.
- 50 gruppi in 8 suite sintetiche, 10 nuovi. L'HTML dal vivo delle fonti aggiunte e il funzionamento sul Kindle devono ancora essere collaudati; altre collane Disney possono avere bisogno di adattatori dedicati.

### Novità della 1.4.2 Beta.4
- Ignora un singolo prefisso ø/Ø nel nome strutturato del fumetto esclusivamente nell'identità della ricerca e solo se titolo, collana, numero in ComicInfo e cartella coincidono. Non modifica il file, i metadati o la cache; preserva una Ø legittima nella collana.
- Il collaudo su Kindle della Beta.3 ha rilevato questa anomalia del nome file. Tutte le sette suite simulate superate (40 gruppi, di cui 6 nuovi); il successivo collaudo sul Kindle ha confermato il terzo Nick Raider e la consultazione offline.

### Novità della 1.4.2 Beta.3
- Recupera collana, numero ed eventuali dati editoriali dal nome strutturato del file se il titolo locale coincide esattamente con il sottotitolo dell'albo (senza distinzione tra maiuscole e minuscole e spazi multipli). Eventuali incongruenze in ComicInfo impediscono il recupero. Nessuna eccezione specifica per una collana, corrispondenza approssimativa, scrittura automatica dei metadati o nuova fonte online.
- Ricerche manuali, cache per albo e cache condivisa dei manga rimangono invariate. Le ricerche automatiche fallite possono essere riprovate esplicitamente.
- Tutte le sei suite simulate incluse sono state eseguite con esito positivo (34 gruppi di test, di cui 9 nuovi). Collaudo sul Kindle: rilevato il caso del prefisso ø, corretto nella Beta.4.

### Novità della 1.4.2 Beta.2
- Etichette EDITORE, DATA e FONTE con separatore •. FONTE identifica il servizio da cui sono ricavati i dati editoriali verificati; i dati rimangono in sola lettura, come indicato nella diagnostica. 114 gruppi di test simulati superati; verifica grafica sul dispositivo ancora da eseguire.

### Novità della 1.4.2 Beta.1
- Editore, data e fonte ComicsBox su righe separate nella scheda. I campi mancanti non vengono mostrati. Nessuna modifica alle ricerche, alla cache o al salvataggio dei metadati. 114 gruppi di test simulati superati; verifica grafica su Kindle ancora da eseguire.

### Novità della 1.4.1
- Riconoscimento dei nomi archivio fumetto con underscore, numero, sottotitolo, sigla SBE, data tecnica valida e marcatori di scansione/digitali noti. La data editoriale proviene esclusivamente dalla scheda verificata.
- Correzione del singolare/plurale nella diagnostica e indicazione della risoluzione in secondi interi.

- Riapertura diretta delle schede ComicsBox e delle pagine italiane/editoriali precedentemente verificate, sempre con nuova verifica dell'identità.
- Riutilizzo temporaneo in memoria delle richieste GET duplicate e degli indici ComicsBox (5 minuti); Aggiorna forza la verifica online degli indici e dell'albo.
- Apertura immediata dei fumetti già identificati, anche senza voto o trama. Usa Aggiorna per ripetere la ricerca.
- Editore e mese/anno ComicsBox nella schermata principale, in sola lettura. Diagnostica con richieste GET, riutilizzi e durata della ricerca (POST non conteggiate).
- Pausa per ComicsBox anche tra ricerche successive. Nessuna nuova fonte o scrittura nei metadati editoriali.

### Fonti e limiti
AnimeClick (serie manga), ComicsBox (albo), QLibri e altri siti editoriali, Open Library, Hardcover facoltativo, Goodreads e Comic Book RoundUp (percorsi diretti sperimentali). Le fonti possono richiedere chiarimenti sull'identità dell'opera o limitare le richieste. Nessuna valutazione viene inventata. I voti delle serie manga non sono spacciati per voti del singolo volume.

Le richieste online inviano alle fonti i dati bibliografici necessari, non i libri né i dati di lettura personali. Cache e opzioni rimangono in locale. Non caricare mai impostazioni, backup, token o altri dati personali su GitHub.

### Collaudo
111 gruppi di controlli simulati superati (regressioni precedenti, trasporto HTTPS e nuove verifiche). La Beta.4 include sette suite sintetiche pubbliche in `tests/`. La 1.4.1 promuove la Beta.2 senza modifiche funzionali. Le prove su Kindle Oasis 10ª generazione con Bookshelf 6.9.0 hanno confermato il riutilizzo della cache, la ricerca automatica con filename strutturato, i dati editoriali verificati, il salvataggio dei metadati e la consultazione offline dell'albo verificato senza richiesta di connessione. Goodreads/DuckDuckGo e Google Libri possono restare indisponibili; i dati editoriali sono in sola lettura. Le verifiche su dispositivo riguardano le beta equivalenti; non sono stati verificati tutti i dispositivi o tutte le combinazioni di fonti.

## License / Licenza
Original BookInfo IT code and its optional integration patch: **GPL-3.0-only**, see [LICENSE](LICENSE). KOReader and optional third-party plugins are separate projects and retain their own licenses. They are not bundled. External service names are used to identify data sources; this is an independent plugin, not affiliated with them.
