import 'dart:async';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:mangaloom_parser/mangaloom_parser.dart';
import 'package:mangaloom_parser/src/models/cached_result.dart';
import 'package:mangaloom_parser/src/utils/cache.dart';

/// Parser for MangaFreak (https://ww3.mangafreak.me) — English manga source.
///
/// Ported from the Tachiyomi/Keiyoushi extension `en/mangafreak/Mangafreak.kt`
/// with selectors verified against the live HTML:
/// - Popular : GET `/Genre/All/{page}` -> `div.ranking_item`
/// - Latest  : GET `/Latest_Releases` (or `/Latest_Releases/{page}`) -> `div.latest_releases_item`
/// - Search  : GET `/Find/{query}` -> `div.manga_search_item, div.mangaka_search_item`
/// - Detail  : GET `/Manga/{slug}` -> `div.manga_series_data`, `div.manga_series_list tr`
/// - Chapter : GET `/Read1_{slug}_{num}` -> `img#gohere[src]`
class MangaFreakParser extends ComicParser {
  static const String _baseUrl = 'https://ww3.mangafreak.me';
  static const Duration _requestTimeout = Duration(seconds: 45);

  static const List<String> _genreNames = [
    'Act',
    'Adult',
    'Adventure',
    'Ancients',
    'Animated',
    'Comedy',
    'Demons',
    'Drama',
    'Ecchi',
    'Fantasy',
    'Gender Bender',
    'Harem',
    'Horror',
    'Josei',
    'Magic',
    'Martial Arts',
    'Mature',
    'Mecha',
    'Military',
    'Mystery',
    'One Shot',
    'Psychological',
    'Romance',
    'School Life',
    'Sci Fi',
    'Seinen',
    'Shoujo',
    'Shoujoai',
    'Shounen',
    'Shounenai',
    'Slice Of Life',
    'Smut',
    'Sports',
    'Super Power',
    'Supernatural',
    'Tragedy',
    'Vampire',
    'Yaoi',
    'Yuri',
  ];

  final http.Client? _client;
  final Map<String, CachedResult> _listCache = {};

  MangaFreakParser({http.Client? client}) : _client = client;

  @override
  String get sourceName => 'MangaFreak';

  @override
  String get baseUrl => _baseUrl;

  @override
  String get language => 'EN';

  @override
  Map<String, String> get imageHeaders => const {
    'Referer': '$_baseUrl/',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };

  Map<String, String> get _headers => const {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
    'Accept':
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Referer': '$_baseUrl/',
  };

  // ── Cache helpers ──────────────────────────────────────────────

  bool _isCacheValid(String key) {
    final cached = _listCache[key];
    if (cached == null) return false;
    return DateTime.now().difference(cached.timestamp) < cacheExpiry;
  }

  List<ComicItem>? _getFromCache(String key) {
    if (_isCacheValid(key)) {
      return _listCache[key]?.items;
    }
    _listCache.remove(key);
    return null;
  }

  void _saveToCache(String key, List<ComicItem> items) {
    _listCache[key] = CachedResult(items: items, timestamp: DateTime.now());
  }

  // ── HTTP helpers ───────────────────────────────────────────────

  Future<http.Response> _fetch(String url) async {
    const maxAttempts = 3;
    Object? lastError;

    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final client = _client ?? http.Client();
      try {
        final response = await client
            .get(Uri.parse(url), headers: _headers)
            .timeout(_requestTimeout);
        if (response.statusCode != 200) {
          throw Exception('Status ${response.statusCode} loading $url');
        }
        return response;
      } catch (e) {
        lastError = e;
        final isTransient =
            e is http.ClientException ||
            e is TimeoutException ||
            e.toString().contains('Connection closed');
        if (isTransient && attempt < maxAttempts) {
          await Future<void>.delayed(Duration(milliseconds: 500 * attempt));
          continue;
        }
        rethrow;
      } finally {
        if (_client == null) {
          client.close();
        }
      }
    }

    throw lastError ?? Exception('Failed loading $url');
  }

  // ── URL / normalization helpers ────────────────────────────────

  String _toRelative(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.hasScheme) {
      final path = uri.path.isEmpty ? '/' : uri.path;
      return uri.hasQuery ? '$path?${uri.query}' : path;
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  String _toAbsolute(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('//')) {
      return 'https:$trimmed';
    }
    final rel = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$_baseUrl$rel';
  }

  /// Upgrade MangaFreak's `mini_images/{slug}/55x85` URLs to full cover images.
  String _upgradeThumbnail(String rawUrl) {
    final abs = _toAbsolute(rawUrl);
    final uri = Uri.tryParse(abs);
    if (uri == null) return abs;
    if (uri.pathSegments.length >= 2 &&
        uri.pathSegments.first == 'mini_images') {
      final slug = uri.pathSegments[1];
      return uri
          .replace(pathSegments: ['manga_images', '$slug.jpg'], query: null)
          .toString();
    }
    return abs;
  }

  String _normalizeGenreSlug(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return 'All';
    // Accept either display name ("Sci Fi") or slug ("Sci_Fi" / "sci-fi").
    final withoutPrefix = cleaned.replaceFirst(
      RegExp(r'^/?Genre/', caseSensitive: false),
      '',
    );
    if (withoutPrefix.isEmpty) return 'All';
    return withoutPrefix.replaceAll(RegExp(r'[\s-]+'), '_');
  }

  // ── Parsing helpers ────────────────────────────────────────────

  List<ComicItem> _parseRankingItems(Document doc) {
    final items = <ComicItem>[];
    for (final el in doc.querySelectorAll('div.ranking_item')) {
      final link = el.querySelector('a[href]');
      if (link == null) continue;
      final href = _toRelative(link.attributes['href'] ?? '');
      if (href.isEmpty) continue;

      final title =
          el.querySelector('h3.title')?.text.trim() ?? link.text.trim();
      if (title.isEmpty) continue;

      final imgSrc = el.querySelector('img')?.attributes['src'] ?? '';
      final thumbnail = _toAbsolute(imgSrc);

      String? chapter;
      for (final div in el.querySelectorAll('div.ranking_item_info > div')) {
        final text = div.text.trim();
        if (text.toLowerCase().contains('published')) {
          chapter = text;
          break;
        }
      }

      items.add(
        ComicItem(
          title: title,
          thumbnail: thumbnail,
          href: href,
          chapter: chapter,
          type: 'Manga',
        ),
      );
    }
    return items;
  }

  List<ComicItem> _parseLatestItems(Document doc) {
    final items = <ComicItem>[];
    for (final el in doc.querySelectorAll('div.latest_releases_item')) {
      final infoLink = el.querySelector('div.latest_releases_info > a[href]') ??
          el.querySelector('a[href]');
      if (infoLink == null) continue;

      final href = _toRelative(infoLink.attributes['href'] ?? '');
      if (href.isEmpty) continue;

      final title = infoLink.text.trim();
      if (title.isEmpty) continue;

      final imgSrc = el.querySelector('img')?.attributes['src'] ?? '';
      final thumbnail = _upgradeThumbnail(imgSrc);

      final chapterText = el
          .querySelector('div.latest_releases_info div a')
          ?.text
          .trim();

      items.add(
        ComicItem(
          title: title,
          thumbnail: thumbnail,
          href: href,
          chapter: (chapterText != null && chapterText.isNotEmpty)
              ? chapterText
              : null,
          type: 'Manga',
        ),
      );
    }
    return items;
  }

  List<ComicItem> _parseSearchItems(Document doc) {
    final items = <ComicItem>[];
    for (final el
        in doc.querySelectorAll('div.manga_search_item, div.mangaka_search_item')) {
      final link = el.querySelector('h3 a[href], h5 a[href]') ??
          el.querySelector('a[href*="/Manga/"]');
      if (link == null) continue;

      final href = _toRelative(link.attributes['href'] ?? '');
      if (href.isEmpty) continue;

      final title = link.text.trim();
      if (title.isEmpty) continue;

      final imgSrc = el.querySelector('img')?.attributes['src'] ?? '';
      final thumbnail = _toAbsolute(imgSrc);

      String? chapter;
      for (final div in el.querySelectorAll('span > div')) {
        final text = div.text.trim();
        if (text.toLowerCase().contains('chapter')) {
          chapter = text;
          break;
        }
      }

      String? type;
      final strongText = el.querySelector('strong')?.text.trim() ?? '';
      if (strongText.toLowerCase().contains('manhwa')) {
        type = 'Manhwa';
      } else if (strongText.toLowerCase().contains('manhua')) {
        type = 'Manhua';
      } else if (strongText.isNotEmpty) {
        type = 'Manga';
      }

      items.add(
        ComicItem(
          title: title,
          thumbnail: thumbnail,
          href: href,
          chapter: chapter,
          type: type,
        ),
      );
    }
    return items;
  }

  String _cleanChapterTitle(Document doc, String fallbackHref) {
    final h1Text = doc.querySelector('h1')?.text.trim() ?? '';
    if (h1Text.isNotEmpty) {
      return h1Text
          .replaceAll(RegExp(r'\s+MANGA ONLINE$', caseSensitive: false), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }

    final pageTitle = doc.querySelector('title')?.text.trim() ?? '';
    if (pageTitle.isNotEmpty) {
      return pageTitle
          .replaceFirst(RegExp(r'^Read\s+', caseSensitive: false), '')
          .replaceFirst(RegExp(r'\s*-\s*MangaFreak.*$', caseSensitive: false), '')
          .trim();
    }

    return fallbackHref.replaceAll('/', '').replaceAll('_', ' ').trim();
  }

  // ── ComicParser implementation ─────────────────────────────────

  @override
  Future<List<ComicItem>> fetchPopular() async {
    const cacheKey = 'popular_1';
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final response = await _fetch('$_baseUrl/Genre/All/1');
    final doc = html_parser.parse(response.body);
    final items = _parseRankingItems(doc);
    if (items.isNotEmpty) _saveToCache(cacheKey, items);
    return items;
  }

  @override
  Future<List<ComicItem>> fetchRecommended() => fetchPopular();

  @override
  Future<List<ComicItem>> fetchNewest({int page = 1}) async {
    final safePage = page < 1 ? 1 : page;
    final cacheKey = 'newest_$safePage';
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final url = safePage == 1
        ? '$_baseUrl/Latest_Releases'
        : '$_baseUrl/Latest_Releases/$safePage';
    final response = await _fetch(url);
    final doc = html_parser.parse(response.body);
    final items = _parseLatestItems(doc);
    if (items.isNotEmpty) _saveToCache(cacheKey, items);
    return items;
  }

  @override
  Future<List<ComicItem>> fetchAll({int page = 1}) async {
    final safePage = page < 1 ? 1 : page;
    final cacheKey = 'all_$safePage';
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final response = await _fetch('$_baseUrl/Genre/All/$safePage');
    final doc = html_parser.parse(response.body);
    final items = _parseRankingItems(doc);
    if (items.isNotEmpty) _saveToCache(cacheKey, items);
    return items;
  }

  @override
  Future<List<ComicItem>> search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return fetchPopular();

    final cacheKey = 'search_${trimmed.toLowerCase()}';
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final encoded = Uri.encodeComponent(trimmed);
    final response = await _fetch('$_baseUrl/Find/$encoded');
    final doc = html_parser.parse(response.body);
    final items = _parseSearchItems(doc);
    if (items.isNotEmpty) _saveToCache(cacheKey, items);
    return items;
  }

  @override
  Future<List<ComicItem>> fetchByGenre(String genre, {int page = 1}) async {
    final safePage = page < 1 ? 1 : page;
    final slug = _normalizeGenreSlug(genre);
    final cacheKey = 'genre_${slug}_$safePage';
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final encoded = Uri.encodeComponent(slug);
    final response = await _fetch('$_baseUrl/Genre/$encoded/$safePage');
    final doc = html_parser.parse(response.body);
    final items = _parseRankingItems(doc);
    if (items.isNotEmpty) _saveToCache(cacheKey, items);
    return items;
  }

  @override
  Future<List<ComicItem>> fetchFiltered({
    int page = 1,
    String? genre,
    String? status,
    String? type,
    String? order,
  }) async {
    final safePage = page < 1 ? 1 : page;
    if (genre != null && genre.trim().isNotEmpty && genre.toLowerCase() != 'all') {
      return fetchByGenre(genre, page: safePage);
    }
    if (order != null && order.toLowerCase().contains('latest')) {
      return fetchNewest(page: safePage);
    }
    return fetchAll(page: safePage);
  }

  @override
  Future<List<Genre>> fetchGenres() async {
    return _genreNames
        .map((name) => Genre(title: name, href: _normalizeGenreSlug(name)))
        .toList();
  }

  @override
  Future<ComicDetail> fetchDetail(String href) async {
    final relHref = _toRelative(href);
    final response = await _fetch(_toAbsolute(relHref));
    final doc = html_parser.parse(response.body);

    final thumbnail = _toAbsolute(
      doc.querySelector('div.manga_series_image img')?.attributes['src'] ?? '',
    );

    final title =
        doc.querySelector('div.manga_series_data h1')?.text.trim() ??
        doc.querySelector('div.manga_series_data h5')?.text.trim() ??
        '';

    String altTitle = '';
    String status = 'Unknown';
    String type = 'Manga';
    String author = '';
    String released = '';

    for (final div in doc.querySelectorAll('div.manga_series_data > div')) {
      final text = div.text.trim();
      final lower = text.toLowerCase();

      if (lower.startsWith('alternative title:')) {
        altTitle = text.substring('alternative title:'.length).trim();
      } else if (lower.contains('on-going') || lower.contains('ongoing')) {
        status = 'Ongoing';
      } else if (lower.contains('completed')) {
        status = 'Completed';
      } else if (lower.startsWith('type:')) {
        final rawType = text.substring('type:'.length).trim();
        type = rawType.isNotEmpty ? rawType : type;
      } else if (lower.startsWith('written by:')) {
        author = text.substring('written by:'.length).trim();
      } else if (lower.startsWith('year published:')) {
        released = text.substring('year published:'.length).trim();
      }
    }

    final genres = <Genre>[];
    for (final a in doc.querySelectorAll('div.series_sub_genre_list a')) {
      final gTitle = a.text.trim();
      if (gTitle.isEmpty) continue;
      genres.add(
        Genre(
          title: gTitle,
          href: _normalizeGenreSlug(a.attributes['href'] ?? gTitle),
        ),
      );
    }

    final description =
        doc.querySelector('div.manga_series_description p')?.text.trim() ?? '';

    final chapters = <Chapter>[];
    for (final row in doc.querySelectorAll('div.manga_series_list tr')) {
      final a = row.querySelector('a.chapter-link') ?? row.querySelector('a');
      if (a == null) continue;

      final chHref = _toRelative(a.attributes['href'] ?? '');
      if (chHref.isEmpty) continue;

      final tds = row.querySelectorAll('td');
      final chTitle =
          tds.isNotEmpty ? tds.first.text.trim() : a.text.trim();
      final chDate = tds.length > 1 ? tds[1].text.trim() : '';

      chapters.add(Chapter(title: chTitle, href: chHref, date: chDate));
    }

    // Reverse to newest-first order (matching Mangafreak.kt).
    final reversedChapters = chapters.reversed.toList();

    return ComicDetail(
      href: relHref,
      title: title,
      altTitle: altTitle,
      thumbnail: thumbnail,
      description: description,
      status: status,
      type: type,
      rating: '',
      released: released,
      updatedOn: reversedChapters.isNotEmpty ? reversedChapters.first.date : '',
      author: author,
      genres: genres,
      chapters: reversedChapters,
    );
  }

  @override
  Future<ReadChapter> fetchChapter(String href) async {
    final relHref = _toRelative(href);
    final response = await _fetch(_toAbsolute(relHref));
    final doc = html_parser.parse(response.body);

    final panels = <String>[];
    for (final img in doc.querySelectorAll('img#gohere[src]')) {
      final src = img.attributes['src']?.trim() ?? '';
      if (src.isNotEmpty) {
        panels.add(_toAbsolute(src));
      }
    }

    final title = _cleanChapterTitle(doc, relHref);

    String prev = '';
    String next = '';
    for (final a in doc.querySelectorAll('a[href*="/Read1_"]')) {
      final linkHref = _toRelative(a.attributes['href'] ?? '');
      if (linkHref.isEmpty || linkHref == relHref) continue;
      final cls = (a.attributes['class'] ?? '').toLowerCase();
      final label = a.text.trim().toLowerCase();
      if (prev.isEmpty && (cls.contains('prev') || label.contains('prev'))) {
        prev = linkHref;
      } else if (next.isEmpty &&
          (cls.contains('next') || label.contains('next'))) {
        next = linkHref;
      }
    }

    return ReadChapter(title: title, prev: prev, next: next, panel: panels);
  }
}
