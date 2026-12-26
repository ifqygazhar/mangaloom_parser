# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.17]

### Fixed

- **ShinigamiParser**: Updated API pagination and endpoints to match current `api.shinigami.io/v1` behavior:
  - Fixed `fetchDetail` chapter listing capped at 12 chapters by switching from `page`/`page_size` to `limit=2000` with `cursor` pagination (`meta.has_next` / `meta.next_cursor`).
  - Fixed `/manga/list` pagination across `fetchPopular`, `fetchRecommended`, `fetchNewest`, `fetchAll`, `search`, `fetchByGenre`, and `fetchFiltered` by switching from `page`/`page_size` to `limit` and `offset`.
  - Updated `fetchGenres` from deprecated `/v1/genre/list` (404) to `/v1/taxonomy/list?type=genre` with `limit`/`offset` pagination.
  - Updated `fetchChapter` to use `responseData['base_url']` when provided and changed the fallback storage host to `https://cdn.shinigami.gg`.

### Added

- **Tests**: Added unit tests in `test/shinigami_parser_test.dart` covering cursor-based chapter pagination, limit/offset list pagination, `/taxonomy/list` genre loading, and `base_url` panel resolution.

## [0.1.16]

### Added

- **MangaFreakParser**: Added English (EN) parser for [ww3.mangafreak.me](https://ww3.mangafreak.me), ported from `en/mangafreak/Mangafreak.kt` and verified against live HTML.
  - Supports `fetchPopular`, `fetchRecommended`, `fetchNewest` (upgrading `mini_images` thumbnails to `manga_images`), `fetchAll`, `search`, `fetchByGenre`, `fetchFiltered`, `fetchGenres`, `fetchDetail`, and `fetchChapter`.
  - Includes `imageHeaders` with `Referer: https://ww3.mangafreak.me/` and retry logic for transient HTTP/timeout failures.
- **Tests**: Added unit tests in `test/mangafreak_parser_test.dart` and registered `MangaFreak` in `test/parser_health_test.dart`.

## [0.1.15]

### Fixed

- **MangaPlusParser**: Shared `Plus-Vw-Token` per chapter across instances so separate reader/image fetcher instances authenticate CDN panel image requests reliably.
- **Tooling**: Pinned Flutter SDK to `3.50.1` via `.fvmrc`.

## [0.1.14]

### Fixed

- **ShinigamiParser**: Switched API host to `https://api.shinigami.io/v1`, added default `sort=latest&sort_order=desc` on `fetchAll`/`fetchFiltered`, and stripped leading/trailing slashes on genre slugs.
- **KomikuParser**: Added `img.mangaku.top` to valid chapter image domains in `_isValidKomikuImageUrl`.
- **KiryuuParser**: Updated domain and `Referer` from `v7.kiryuu.to` to `v8.kiryuu.to`.
- **KomikindoParser**: Routed numeric genre IDs in `fetchByGenre` to `fetchFiltered` (`/daftar-manga/?genre[]=...`) to avoid 404s.
- **IkiruParser**: Rewrote parser against Ikiru's new REST JSON API (`https://v1.ikiru.ws/api/v1/...`), replacing the deprecated WordPress NatsuId endpoints.
- **BbatoParser**: Updated base URL to `https://bato1.co.uk` and migrated HTML selectors to `.mt-rank-item`, `.mt-updates-grid .mt-card`, and `.mt-comic-*`.
- **MangaPlusParser**: Replaced deprecated `?format=json` requests with a zero-dependency Protobuf wire-format decoder and updated endpoints (`rankingV2`, `web_homeV4`, `all_v3`, `manga_viewer_v3`).

## [0.1.12]

### Added

- 🎨 **BbatoParser** - New English (EN) parser for [bbato.com](https://bbato.com), ported from the `bbato/Bbato.kt` Tachiyomi extension.
  - `fetchPopular()` - Home page most-viewed tabs merged & deduped
  - `fetchRecommended()` - alias of popular (home section doesn't paginate)
  - `fetchNewest({page})` / `fetchAll({page})` - `/updated` with pagination
  - `search(query)` & `fetchFiltered()` - `/filter` endpoint with type/genre/status/sort params
  - `fetchGenres()` - curated genre list from the extension
  - `fetchDetail(href)` - parses `h1[itemprop=name]`, `.meta` (author/genres), `.description`, `.poster img`, status; chapters via JSON API `get-chapter-list?slug=`
  - `fetchChapter(href)` - chapter pages from `.pages .page img` with `data-src` fallback `src`
  - `imageHeaders` with `Referer: https://bbato.com/` - required for the CDN (cdn2.merrypsycho.xyz) hotlink protection
- 🛠️ **Resilient HTTP**: Bbato parser uses a fresh client per request + retries transient "Connection closed" errors (bbato.com drops keep-alive/pooled connections periodically).

- 🎨 **KiryuuParser** (re-added) - Indonesian parser based on the shared `NatsuParser`. The old domain (kiryuu03.com) died; restored using the current domain `v7.kiryuu.to`.
- 🎨 **BacaKomikParser** - New Indonesian parser for [bacakomik.my](https://bacakomik.my), ported from `bacakomik/BacaKomik.kt`.
  - `fetchPopular`/`fetchNewest` via `/daftar-komik/?order=...`
  - Title extracted from JSON-LD breadcrumb; genre via `/genres/{slug}/`
  - Chapters from `#chapter_list`; reader images from `onError`/`data-lazy-src` (CDN `imageainewgeneration.lol`)
- 🎨 **KomikindoParser** - New Indonesian parser for [komikindo.fit](https://komikindo.fit), ported from the **MangaThemesia**-based `komikindo/Komikindo.kt`.
  - Lists via `.listupd .bs .bsx`; details via `.infotable` + `.seriestugenre`
  - Chapters from `#chapterlist .clstyle li`; reader images via `#readerarea` (including `<noscript>` fallback)
  - `imageHeaders` with `Referer: https://komikindo.fit/`
- 🎨 **AsuraScansParser** - New English parser for [asurascans.com](https://asurascans.com), ported from `asurascans/AsuraScans.kt`.
  - Uses the JSON API (`api.asurascans.com/api/series`) for lists + Astro-serialized props in page HTML for detail/chapters.
  - **Scrambled image support**: chapters with tile-arranged images are un-scrambled via `package:image` (decode → copyCrop → compositeImage → PNG data URI).
- 🎨 **FlameComicsParser** - New English parser for [flamecomics.xyz](https://flamecomics.xyz), ported from `flamecomics/FlameComics.kt`.
  - Uses the Next.js `/_next/data/{buildId}/` JSON API for browse/index/series/chapter data.
  - **Composed strip stitching**: helpers built on `package:image` to combine horizontal image strips into a single image.

### Dependencies

- 📦 **`image`** added to `pubspec.yaml` (required for scrambled-tile un-scrambling & image stitching on AsuraScans/FlameComics).

### Changed

- 🖼️ **`ComicParser.chapterImageHeaders`** - New property scoped to **chapter panel** images. Defaults to `imageHeaders`, but a parser can override it when chapter and thumbnail images need different `Referer` headers.
  - **IkiruParser**: `imageHeaders` now returns empty (so thumbnails/list load normally); the `Referer: https://ikiru.id/` is moved to `chapterImageHeaders` only, fixing thumbnails that were previously blocked by the chapter referer.

### Tests

- 🧪 **`test/bbato_parser_test.dart`** - Full scraping health-check for Bbato: popular, recommended, newest, search, genres, byGenre, filtered, detail, chapter (with image URL printing).
- 🧪 **`test/kiryuu_parser_test.dart`** - Full scraping health-check for Kiryuu (5 endpoints).
- 🧪 **`test/bacakomik_parser_test.dart`** - Full scraping health-check for BacaKomik (6 endpoints).
- 🧪 **`test/komikindo_parser_test.dart`** - Full scraping health-check for Komikindo (5 endpoints).
- 🧪 **`test/asurascans_parser_test.dart`** - Full scraping health-check for AsuraScans (popular, newest, search, detail+chapter).
- 🧪 **`test/flamecomics_parser_test.dart`** - Full scraping health-check for FlameComics (popular, newest, search, detail+chapter).

### Changed

- ✨ **Example app** - Added `BbatoParser`, `KiryuuParser`, `BacaKomikParser`, `KomikindoParser`, `AsuraScansParser`, and `FlameComicsParser` to the parser switcher.
- 🧪 **`test/parser_health_test.dart`** - Now includes all live parsers incl. AsuraScans & FlameComics.
- 📄 **Docs** - README/QUICKSTART/DOCUMENTATION/PACKAGE_CHECKLIST updated to list the new active parsers.

### Notes

- ✅ **Bbato health-check 9/9 endpoints succeeded** (server intermittently drops connections; retry logic handles it).
- `MangaPlusParser` remains active but renders 403 under anti-bot protection in automated tests.

## [0.1.11]

### Added

- 🖼️ **`ComicParser.imageHeaders`** - New property on the base parser class that exposes the HTTP headers required to load images (thumbnails & chapter panels). Solves "failed to load image" errors on sources with hotlink protection (referer check), e.g. Komiku returning `403 Forbidden` without a `Referer` header.
  - Default implementation returns an empty map (safe to pass for all parsers).
  - `KomikuParser` overrides it with `Referer: https://komiku.org/`.
  - Usage: `Image.network(url, headers: parser.imageHeaders)`

### Removed

- 💀 **MangaParkParser** - Source no longer scrapable: `mangapark.page` / `comicpark.to` / `readpark.org` all serve a JS anti-bot challenge (parklogic) that can't be bypassed with a plain HTTP parser
- 💀 **ComicSansParser** - Source dead (lc4.cosmicscans.asia domain no longer resolves)
- 💀 **BatotoParser** - Source dead (xto.to returns 404)
- 💀 **KomikluParser** - Source dead (v2.komiklu.com domain no longer resolves)
- 💀 **KiryuuParser** - Source dead (kiryuu03.com SSL hostname mismatch, domain sold/parked)

### Tests

- 🧪 **`test/ikiru_parser_test.dart`** - Full scraping health-check for Ikiru: runs every endpoint (popular, recommended, newest, all, search, genres, byGenre, filtered, detail, chapter) against the live source and prints a pass/fail summary.
- 🧪 **`test/komiku_parser_test.dart`** - imageHeaders contract + real chapter HTML parsing.
- 🧪 **`test/parser_health_test.dart`** - Live health check for all active parsers.
- Removed obsolete template test.

### Notes

- ✅ **Ikiru full health-check: 10/10 endpoints succeeded.**
- `NatsuParser` base class is **retained** — it is still the base class of `IkiruParser`.
- `MangaPlusParser` remains active: its source is online; test failures in sandboxed environments are caused by anti-bot protection, not a dead source.

## [0.1.10] - 2026-02-25

### Added

- 🎨 **KiryuuParser** - New parser for Kiryuu (kiryuu03.com) Indonesian comic source
- 🎨 **IkiruParser** - New parser for Ikiru (02.ikiru.wtf) Indonesian comic source
- 🏗️ **NatsuParser Base Class** - Abstract base parser for NatsuId WordPress theme sites
  - Supports any site using the NatsuId theme by Dzul Qurnain
  - Subclasses only need to provide `domain` and optionally override `parseChapterImages()`
- 📱 **Complete API Integration** for both parsers:
  - `fetchPopular()` - Most popular manga via advanced search
  - `fetchRecommended()` - Top rated manga
  - `fetchNewest({page})` - Latest updates with pagination
  - `fetchAll({page})` - All manga sorted alphabetically
  - `search(query)` - Full-text search via multipart POST
  - `fetchDetail(href)` - Comprehensive metadata scraping (title, alt titles, description, cover, author, status, rating, genres, chapters)
  - `fetchChapter(href)` - Chapter reader with image extraction and prev/next navigation
  - `fetchByGenre(genre, {page})` & `fetchGenres()` - Full genre browsing
  - `fetchFiltered({page, genre, status, type, order})` - Advanced filtering with status, type, and sort options
  - `fetchMultipleLists()` - Batch fetch multiple list types efficiently

### Technical Details

- 🔒 **CSRF Nonce**: Automatic nonce fetching and caching from `admin-ajax.php?action=get_nonce`
- 📡 **Multipart POST**: Uses `http.MultipartRequest` for advanced search endpoint
- 🔄 **HTMX Chapter Loading**: Paginated chapter fetching via `admin-ajax.php?action=chapter_list` with `HX-Request` headers (up to 50 pages)
- 🌐 **WP JSON API**: Genre fetching via `/wp-json/wp/v2/genre` with JavaScript fallback parsing
- 📅 **Date Parsing**: Supports relative dates ("X ago") and "MMM dd, yyyy" formats
- ⚡ **Caching**: Standard 5-minute cache for all list operations
- 🎯 **Kiryuu Custom Selector**: Overrides `parseChapterImages()` to use `section[data-image-data] img`
- 🧩 **Extensible Architecture**: New NatsuId sites can be added with ~15 lines of code

### Fixed

- 🐛 **CSS `:contains()` Selector** - Replaced jQuery-only `:contains()` pseudo-selector with manual Element iteration + `.text.contains()`, as Dart's `html` package does not support it. This caused `parseMangaList()` to silently skip all manga items (caught by `catch` → `continue`), resulting in empty lists
- 🐛 **Rating Display Inversion** - Fixed rating values appearing inverted (e.g., "0.8" instead of "8.0"). Removed Kotlin-style normalization (÷10/÷5) that was inappropriate for display strings — raw rating text is now used directly
- 🐛 **Genre Filter Empty Results** - Fixed genre slug extraction for advanced search API. The WordPress endpoint expects bare slugs (`"action"`) but was receiving URL paths (`"/genre/action/"`). Added `_extractSlug()` helper to normalize genre paths before API calls
- 🐛 **Genre `href` Format** - Standardized `Genre.href` to use `/$slug/` format (e.g., `/action/`) instead of `/genre/$slug/`, consistent with all other parsers (ShinigamiParser, KomikluParser, etc.)
- 🐛 **Example App Genre Selection** - Fixed `genre.href.replaceAll('/', '')` in example app which mangled `/genre/action/` into `genreaction`. Now passes `genre.href` as-is, letting parsers handle slug extraction internally

## [0.1.6] - 2026-02-05

### Added

- 🎨 **KomikuParser** - New parser for Komiku (komiku.org) Indonesian comic source
- 🌐 **Dual Domain Support** - Implemented hybrid architecture separating API calls and Web scraping:
  - Listing operations (Popular, Recommended, Search) use `api.komiku.org`
  - Content operations (Detail, Chapter) use `komiku.org`
- 📱 **Complete API Integration**:
  - `fetchPopular()` - Most popular manga via API
  - `fetchRecommended()` - Recommended manga list
  - `fetchNewest({page})` - Latest updates with pagination
  - `search(query)` - Search functionality via API integration
  - `fetchDetail(href)` - comprehensive metadata scraping (Title, Alt Title, Synopsis, Info Table)
  - `fetchChapter(href)` - Chapter reader with intelligent image extraction
  - `fetchByGenre(genre)` & `fetchGenres()` - Full genre browsing capabilities
- 🖼️ **CDN Optimization** - Automatic CDN domain replacement (`cdn1` → `img`) for reliable image loading

### Technical Details

- 🔧 **URL Strategy**: Aligned with Golang microservice architecture using `TargetURL3` (API) and `TargetURL_3_MAINKOMIKU` (Main)
- 🛡️ **Request Headers**: Enhanced headers (`User-Agent`, `Accept-Language`, `Referer`) to emulate browser behavior and bypass 403/Cloudflare protections
- 🔗 **Link Normalization**: Robust `_trimKomikuHref` function to handle cross-domain links (`.id`, `.com`, `.org`) and relative paths
- 🧭 **Navigation Logic**: Custom `_constructPrevLink` logic to generate previous chapter links based on numbering when DOM elements are missing
- ⚡ **Caching**: Integrated standard 5-minute caching for all list operations

### Fixed

- 🐛 **Domain Handling**: Fixed issue where listing pages failed to scrape by correcty pointing to `api.komiku.org` instead of the main domain
- 🐛 **Thumbnail Quality**: Added `_cleanThumbnailKomikuUrl` to remove resize parameters for higher quality covers

## [0.1.5] - 2025-12-30

### Fixed

- 🐛 **KomikluParser Chapter Reading** - Fixed chapter image extraction and navigation
  - Corrected image selector to use `div.image-container img.webtoon-img`
  - Enhanced image loading to check both `src` (loaded) and `data-src` (lazy load) attributes
  - Added filter to skip base64 placeholder images (`data:image`)
  - Fixed prev/next button selectors to use `button#prevBtn` and `button#nextBtn`
  - Improved title extraction with `div.header-title` selector
  - Added disabled state checking for navigation buttons

- 🐛 **Batoto change url**
  - Change the base url with active url

### Technical Details

- 🎯 **Image Priority**: Checks `src` attribute first, then falls back to `data-src` for lazy-loaded images
- 🔧 **Navigation**: Properly detects enabled/disabled states of prev/next chapter buttons
- 🖼️ **Image Filtering**: Automatically skips base64 data URIs used as placeholders
- ⚡ **Selector Accuracy**: Updated selectors to match actual HTML structure of Komiklu chapter pages

## [0.1.4] - 2025-11-28

### Fixed

- 🐛 **Chapter Title Formatting** - Remove title on chapter

## [0.1.3] - 2025-11-28

### Fixed

- 🐛 **Chapter Title Formatting** - Chapters now include the manga title prefix across parsers:
  - Format: "Title - Chapter" (applied to Shinigami, ComicSans, MangaPark, Webtoon, Batoto)
- 🐛 **Komiklu Chapter Scraping** - Fixed chapter extraction for new structure where <a> wraps <li>
  - Correctly reads href from the <a> and extracts chapter name from inner elements
- 🐛 **Chapter Order Normalization** - Ensure newest chapters appear at the top (index 0) for all parsers
  - Adjusted per-source logic to avoid double-reversing when the site already provides newest-first
- 🐛 **Removed Debug Prints & Cleaned Comments** - Removed development print statements and unnecessary inline comments across parser files for a more professional codebase
- 🐛 **Komiklu Lazy Images** - Confirmed support for `data-src` (lazy loading) and `src` fallback (already addressed in 0.1.2, reiterated)
- 🐛 **Selector Compatibility** - Replaced jQuery-style selectors (e.g. `:contains`) with robust standard-CSS + text-matching fallbacks

### Changed

- ♻️ **Code Quality** - Cleaned up parser files by removing noisy comments and debug output
- 🔄 **Consistent Chapter UI** - Unified chapter title presentation in UI/readers across supported sources
- 📝 **Documentation/README** - Added banner and Google Play download button to README

### Notes

- Per-source behavior is preserved: when a site already provides newest-first ordering, no reversal is applied.
- Batoto flag code prefix remains in place (e.g., "ID - Title") as part of title enhancements.

## [0.1.2] - 2025-11-12

### Fixed

- 🐛 **KomikluParser Image Loading** - Fixed "No images found in chapter" error
  - Added support for lazy loading images using `data-src` attribute
  - Parser now checks `data-src` first, then falls back to `src` attribute
  - Resolves issue with Komiklu's IntersectionObserver-based lazy loading
  - Chapter images now load correctly from `div#viewer img.webtoon-img`

### Technical Details

- 🔧 Enhanced image selector to handle both lazy loading and direct loading scenarios
- 📸 Image extraction priority: `data-src` → `src` → skip if empty
- 🎯 Compatible with Komiklu's progressive image loading implementation

## [0.1.0] - 2025-11-03

### Added

- 🎨 **KomikluParser** - New parser for Komiklu (v2.komiklu.com) Indonesian comic source
- 🌐 Full support for Komiklu v2 with AJAX-based filtering
- 🔍 JSON API integration for search functionality
- 📊 Multiple sorting options (rating-desc, newest, year-desc)
- 🎯 Advanced genre filtering with 24 available genres
- 📄 Pagination support for browse all comics
- 🏷️ **Flag Code Display** - BatotoParser now shows language codes in titles (e.g., "ID - Title")
- ⚡ **Cache System** - Implemented 5-minute cache for all parsers:
  - ShinigamiParser with cache infrastructure
  - ComicSansParser with cache support
  - BatotoParser with cached genre and list operations
  - MangaParkParser with cache management
  - KomikluParser with comprehensive caching
- 🚀 **Batch Operations** - Efficient concurrent data fetching:
  - `fetchMultipleLists()` - Fetch multiple list types at once
  - `fetchMultipleGenres()` - Batch genre fetching with concurrency limits (max 3)
- 🎨 **MangaPlus Encrypted Images** - Support for rendering XOR-encrypted chapter images
  - Automatic detection of encrypted images (URL contains '#')
  - FutureBuilder integration for async decryption
  - XOR cipher decryption with hex keys

### Features

- 📱 **KomikluParser API**:
  - `fetchPopular()` - Most popular by rating
  - `fetchRecommended()` - Newest releases
  - `fetchNewest({page})` - Sorted by year (AJAX, no pagination)
  - `fetchAll({page})` - All comics with page.php pagination
  - `search(query)` - JSON API search with detailed results
  - `fetchByGenre(genre, {page})` - Filter by genre (AJAX)
  - `fetchFiltered({page, genre, order})` - Combined filtering
  - `fetchGenres()` - Hardcoded 24 genres list
  - `fetchDetail(href)` - Comic details with robust parsing
  - `fetchChapter(href)` - Chapter reader with navigation
  - `fetchMultipleLists()` - Batch fetch popular/recommended/newest
  - `fetchMultipleGenres()` - Concurrent genre fetching
- 🔧 **Cache Management**:
  - `clearCache()` - Clear all caches
  - `clearListCache()` - Clear only list caches
  - Automatic cache expiry (5 minutes)
  - Cache validation with timestamp checking
- 🎨 **Enhanced Parsers**:
  - Flag code detection in BatotoParser (from `data-lang` attribute)
  - MangaPlus encrypted image rendering in example app
  - Improved URL normalization across all parsers

### Fixed

- 🐛 **KomikluParser URL Handling**:
  - Fixed `fetchDetail` to handle hrefs with or without leading slash
  - Corrected relative URL normalization
  - Fixed href construction to match Golang service behavior
- 🔧 **CSS Selector Compatibility**:
  - Replaced jQuery-style `:contains()` with standard CSS + manual text matching
  - Fixed chapter navigation detection (Previous/Next buttons)
  - Enhanced link parsing with proper fallback logic
- ✅ **Path Normalization**:
  - Improved `_toAbsoluteUrl` to handle "comic_detail.php?title=X" format
  - Enhanced `_toRelativeUrl` to ensure leading slashes
  - Fixed query string preservation in URLs
- 🖼️ **Image Handling**:
  - Fixed MangaPlus encrypted image detection
  - Corrected Uint8List import for binary data
  - Enhanced error states in image loading

### Changed

- 🔄 Updated all parsers to use consistent cache infrastructure
- ⚡ Improved concurrent request handling with limits
- 🎨 Enhanced error messages with detailed context
- 🔧 Standardized URL handling across all parsers
- 📖 Better chapter navigation with multiple selector fallbacks
- 🎯 Optimized genre fetching with caching strategies

### Technical Details

- 📦 **Cache Implementation**: Map-based with timestamp validation
- 🔒 **Concurrency Control**: Max 3 concurrent requests for batch operations
- ⚡ **Performance**: 5-minute cache expiry balances freshness and efficiency
- 🎨 **Code Quality**: Consistent patterns across all parser implementations
- 🧪 **Compatibility**:
  - Standard CSS selectors (no jQuery extensions)
  - Proper handling of relative/absolute URLs
  - Query string preservation in href parsing
- 🔐 **Security**: XOR cipher for MangaPlus image decryption

### Notes

- KomikluParser uses dual parsing methods:
  - `_parseComicListFromArticles()` for AJAX responses
  - `_parseComicListFromPage()` for page.php with different structure
- Search API returns JSON with rich metadata (author, year, genres, status)
- Genre list is hardcoded (24 genres) as per site structure
- AJAX endpoints don't support pagination (always return full results)
- Flag codes displayed in uppercase (e.g., "ID", "EN", "JP")

## [0.0.5] - 2025-10-20

### Added

- 🎨 BatotoParser - New parser for Batoto (ato.to) English comic source
- 🌐 Support for English language manga from Batoto
- 🔐 AES encryption support for chapter image decryption
- 📜 JavaScript runtime integration using flutter_js for dynamic content
- 🎯 Advanced genre filtering and browsing
- 📊 Multiple sorting options (popular, newest, updated, alphabetical)
- 🔍 Full-text search functionality
- 📄 Pagination support for all list views
- 🎨 Genre caching for improved performance

### Features

- 🔓 **AES Decryption**: Custom implementation for decrypting encrypted image URLs
  - MD5-based key and IV generation
  - OpenSSL-compatible decryption using EVP_BytesToKey
  - Support for Salted\_\_ prefix format
- 🚀 **JavaScript Evaluation**: Runtime JS execution for dynamic password generation
- 📱 **Comprehensive API**:
  - `fetchPopular()` - Get most popular manga (all-time views)
  - `fetchRecommended()` - Get weekly popular manga
  - `fetchNewest({page})` - Get newest releases with pagination
  - `fetchAll({page})` - Get all manga sorted by latest updates
  - `search(query)` - Full-text search
  - `fetchByGenre(genre, {page})` - Browse by genre with pagination
  - `fetchFiltered({page, genre, status, order})` - Advanced filtering
  - `fetchGenres()` - Get all available genres with caching
  - `fetchDetail(href)` - Get detailed manga information
  - `fetchChapter(href)` - Get chapter images with navigation
- 🧭 **Chapter Navigation**: Proper prev/next chapter detection from HTML structure
- 📋 **Rich Metadata**: Extract authors, status, genres, descriptions, and chapters

### Fixed

- 🐛 Fixed pagination validation for first page with "1 ..." format
- ✅ Corrected genre parsing from JavaScript object structure
- 🔧 Fixed chapter navigation to exclude "Detail" links
- 🎯 Improved page results detection for edge cases
- 📖 Fixed chapter date parsing for various time formats (seconds, minutes, hours, days, weeks, months, years)
- 🖼️ Enhanced image URL extraction with proper query parameter handling

### Technical Details

- 📦 Dependencies: `crypto`, `encrypt`, `flutter_js` for advanced features
- 🔒 Security: Implements OpenSSL-compatible AES-256-CBC decryption
- ⚡ Performance: Genre caching to minimize network requests
- 🎨 Code Quality: Comprehensive error handling with descriptive messages
- 🧪 Compatibility: Works with Batoto's dynamic JavaScript-based content delivery

### Changed

- 🔄 Updated fetchNewest and fetchAll to handle pagination correctly
- ⚡ Improved genre fetching with JSON parsing from embedded scripts
- 🎨 Better error messages for debugging pagination issues
- 🔧 Enhanced chapter navigation with multiple fallback selectors

## [0.0.2] - 2025-10-16

### Added

- 🎨 WebtoonParser - New parser for Webtoons Indonesia comic source
- 🌐 Support for Webtoons.com Indonesian language content
- 📱 Mobile API integration for episode data
- 🔗 Viewer link caching for improved performance

### Fixed

- 🐛 Fixed 500 error when fetching chapter images in WebtoonParser
- ✅ Corrected viewer URL construction using API episode data
- 🔧 Fixed image extraction with proper data-url priority
- 🎯 Improved headers for viewer page requests with proper Referer
- 📖 Fixed chapter navigation using episode sequence data
- 🖼️ Enhanced image filtering to only include static domain resources

### Changed

- 🔄 Updated WebtoonParser to use viewerLink from episode API
- ⚡ Improved chapter fetching with enhanced headers
- 🎨 Better error messages with URL information for debugging

## [0.0.1] - 2025-10-16

### Added

- 🎉 Initial release of Mangaloom Parser
- ✨ Support for multiple comic parsers
- 📚 ShinigamiParser - Parse Shinigami comic source
- 🎨 ComicSansParser - Parse CosmicScans comic source
- 🔥 Fetch popular comics
- 🆕 Fetch newest releases with pagination
- 💡 Fetch recommended comics
- 🔍 Search functionality
- 🎯 Genre browsing and filtering
- 🎛️ Advanced filtering (status, type, order)
- 📖 Fetch comic details (title, description, genres, chapters)
- 📚 Fetch chapter images for reading
- ⏭️ Chapter navigation (previous/next)
- 📄 Pagination support for list views
- 🌐 Indonesian language support
- 📱 Complete example Flutter app
- 📖 Comprehensive documentation

### Features

- Base `ComicParser` class for easy extension
- Clean and intuitive API design
- Error handling with descriptive exceptions
- Memory management with dispose methods
- Type-safe models (ComicItem, ComicDetail, Chapter, ReadChapter, Genre)
- HTTP client management
- HTML parsing support

### Example App Features

- 🎨 Modern Material 3 UI design
- 📱 Drawer navigation
- 🔄 Parser switcher (Shinigami/ComicSans)
- 🎛️ Bottom sheet filters
- 🔍 Search dialog
- 📄 Pagination controls
- 📖 Comic detail viewer
- 📚 Chapter reader with image loading
- ⚡ Quick actions with FAB
- 🎯 Status bar with function info

### Documentation

- ✅ Complete README with installation guide
- ✅ Quick start examples
- ✅ API reference
- ✅ Usage examples for all features
- ✅ Flutter integration examples
- ✅ Error handling guidelines
- ✅ Contributing guidelines

[0.1.10]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.1.10
[0.1.4]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.1.4
[0.1.3]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.1.3
[0.1.2]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.1.2
[0.1.0]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.1.0
[0.0.5]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.0.5
[0.0.2]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.0.2
[0.0.1]: https://github.com/ifqygazhar/mangaloom_parser/releases/tag/v0.0.1
