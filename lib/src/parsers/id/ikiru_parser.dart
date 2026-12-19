import 'dart:convert';

import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:mangaloom_parser/mangaloom_parser.dart';
import 'package:mangaloom_parser/src/models/cached_result.dart';
import 'package:mangaloom_parser/src/utils/cache.dart';

/// Parser for Ikiru (`https://v1.ikiru.ws`).
///
/// Ported from `keiyoushi/extensions-source` (`id/ikiru/Ikiru.kt`), using
/// Ikiru's v1 REST JSON API (`/api/v1/series`, `/api/v1/genres`).
class IkiruParser extends ComicParser {
  static const String _baseUrl = 'https://v1.ikiru.ws';

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  final http.Client _client;
  final Map<String, CachedResult> _listCache = {};

  IkiruParser({http.Client? client}) : _client = client ?? http.Client();

  @override
  String get sourceName => 'Ikiru';

  @override
  String get baseUrl => _baseUrl;

  @override
  String get language => 'ID';

  /// Thumbnail/list images must not send the chapter Referer header.
  @override
  Map<String, String> get imageHeaders => const {};

  /// Chapter panel images may require `Referer: https://ikiru.id/`.
  @override
  Map<String, String> get chapterImageHeaders => const {
    'Referer': 'https://ikiru.id/',
    'User-Agent': _userAgent,
    'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };

  void dispose() => _client.close();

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

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final response = await _client.get(
      uri,
      headers: const {
        'User-Agent': _userAgent,
        'Accept': 'application/json',
        'Referer': '$_baseUrl/',
      },
    );

    if (response.statusCode != 200) {
      throw Exception('Ikiru API returned status code: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['success'] != true || decoded['data'] == null) {
      throw Exception(decoded['message']?.toString() ?? 'Ikiru API request failed');
    }
    return decoded;
  }

  Future<List<ComicItem>> _fetchSeriesList(
    String cacheKey,
    Map<String, String> queryParams,
  ) async {
    final cached = _getFromCache(cacheKey);
    if (cached != null) return cached;

    final uri = Uri.parse('$_baseUrl/api/v1/series').replace(
      queryParameters: queryParams,
    );
    final decoded = await _getJson(uri);
    final data = decoded['data'] as List<dynamic>;

    final items = data.map((raw) {
      final item = raw as Map<String, dynamic>;
      final slug = (item['slug'] ?? '').toString().trim();
      return ComicItem(
        title: (item['title'] ?? '').toString().trim(),
        href: '/series/$slug',
        thumbnail: (item['coverUrl'] ?? '').toString().trim(),
        type: (item['type'] ?? '').toString().trim(),
        chapter: '',
        rating: '',
      );
    }).where((c) => c.title.isNotEmpty && c.href.isNotEmpty).toList();

    _saveToCache(cacheKey, items);
    return items;
  }

  // ── Browse / Search ────────────────────────────────────────────

  @override
  Future<List<ComicItem>> fetchPopular() {
    return _fetchSeriesList('ikiru-popular', {'page': '1', 'sort': 'popular'});
  }

  @override
  Future<List<ComicItem>> fetchRecommended() {
    return _fetchSeriesList('ikiru-recommended', {'page': '1', 'sort': 'rating'});
  }

  @override
  Future<List<ComicItem>> fetchNewest({int page = 1}) {
    return _fetchSeriesList('ikiru-newest-$page', {
      'page': page.toString(),
      'sort': 'update',
    });
  }

  @override
  Future<List<ComicItem>> fetchAll({int page = 1}) {
    return _fetchSeriesList('ikiru-all-$page', {
      'page': page.toString(),
      'sort': 'added',
    });
  }

  @override
  Future<List<ComicItem>> search(String query) {
    final q = query.trim();
    return _fetchSeriesList('ikiru-search-$q', {
      'page': '1',
      if (q.isNotEmpty) 'q': q,
    });
  }

  @override
  Future<List<ComicItem>> fetchByGenre(String genre, {int page = 1}) {
    final cleanGenre = _cleanSlug(genre);
    return _fetchSeriesList('ikiru-genre-$cleanGenre-$page', {
      'page': page.toString(),
      if (cleanGenre.isNotEmpty) 'genre': cleanGenre,
    });
  }

  @override
  Future<List<ComicItem>> fetchFiltered({
    int page = 1,
    String? genre,
    String? status,
    String? type,
    String? order,
  }) {
    final qp = <String, String>{'page': page.toString()};

    if (order != null && order.isNotEmpty) {
      qp['sort'] = _mapOrder(order);
    }
    if (status != null && status.isNotEmpty) {
      qp['status'] = _capitalize(status);
    }
    if (type != null && type.isNotEmpty) {
      qp['type'] = _capitalize(type);
    }
    if (genre != null && genre.isNotEmpty) {
      final cleanGenre = _cleanSlug(genre);
      if (cleanGenre.isNotEmpty) {
        qp['genre'] = cleanGenre;
      }
    }

    return _fetchSeriesList(
      'ikiru-filtered-$page-$genre-$status-$type-$order',
      qp,
    );
  }

  @override
  Future<List<Genre>> fetchGenres() async {
    final decoded = await _getJson(Uri.parse('$_baseUrl/api/v1/genres'));
    final data = decoded['data'] as List<dynamic>;
    return data.map((raw) {
      final item = raw as Map<String, dynamic>;
      final name = (item['name'] ?? '').toString().trim();
      final slug = (item['slug'] ?? '').toString().trim();
      return Genre(title: name, href: slug);
    }).where((g) => g.title.isNotEmpty && g.href.isNotEmpty).toList();
  }

  // ── Detail & Chapter ───────────────────────────────────────────

  @override
  Future<ComicDetail> fetchDetail(String href) async {
    if (href.isEmpty) throw Exception('href is required');

    final slug = _extractSeriesSlug(href);
    final decoded = await _getJson(Uri.parse('$_baseUrl/api/v1/series/$slug'));
    final data = decoded['data'] as Map<String, dynamic>;

    final title = (data['title'] ?? '').toString().trim();
    final altList = (data['altTitles'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty && e.toLowerCase() != title.toLowerCase())
        .toList();

    final rawSynopsis = (data['synopsis'] ?? '').toString();
    final description =
        (html_parser.parseFragment(rawSynopsis).text ?? rawSynopsis).trim();

    final genreNames = (data['genreNames'] as List<dynamic>? ?? [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .map((name) => Genre(title: name, href: _slugify(name)))
        .toList();

    final rawChapters = data['chapters'] as List<dynamic>? ?? [];
    final chapters = rawChapters.map((raw) {
      final ch = raw as Map<String, dynamic>;
      final numRaw = ch['chapterNumber'];
      final chNum = _formatChapterNumber(numRaw);
      final chTitle = (ch['title'] ?? '').toString().trim();
      final publishedAt = (ch['publishedAt'] ?? '').toString().trim();
      return Chapter(
        title: chTitle.isNotEmpty ? chTitle : 'Chapter $chNum',
        href: '/manga/$slug/chapter-$chNum',
        date: publishedAt,
      );
    }).toList();

    return ComicDetail(
      href: '/series/$slug',
      title: title,
      altTitle: altList.join(', '),
      thumbnail: (data['coverUrl'] ?? '').toString().trim(),
      description: description,
      status: (data['status'] ?? '').toString().trim(),
      type: (data['type'] ?? '').toString().trim(),
      released: '',
      author: (data['author'] ?? '').toString().trim(),
      updatedOn: '',
      rating: '',
      latestChapter: chapters.isNotEmpty ? chapters.first.title : null,
      genres: genreNames,
      chapters: chapters,
    );
  }

  @override
  Future<ReadChapter> fetchChapter(String href) async {
    if (href.isEmpty) throw Exception('href is required');

    final (slug, number) = _parseChapterKey(href);
    final decoded = await _getJson(
      Uri.parse('$_baseUrl/api/v1/series/$slug/chapters/$number'),
    );
    final data = decoded['data'] as Map<String, dynamic>;
    final rawPages = (data['pages'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();

    rawPages.sort((a, b) {
      final pa = (a['pageNumber'] as num?)?.toInt() ?? 0;
      final pb = (b['pageNumber'] as num?)?.toInt() ?? 0;
      return pa.compareTo(pb);
    });

    final panels = rawPages
        .map((p) => (p['imageUrl'] ?? '').toString().trim())
        .where((url) => url.isNotEmpty)
        .toList();

    if (panels.isEmpty) {
      throw Exception('No images found in chapter');
    }

    return ReadChapter(
      title: 'Chapter $number',
      prev: '',
      next: '',
      panel: panels,
    );
  }

  // ── String helpers ─────────────────────────────────────────────

  String _cleanSlug(String value) => value
      .trim()
      .replaceAll(RegExp(r'^.*/(?:genres?|series|manga)/'), '')
      .replaceAll(RegExp(r'^/+|/+$'), '');

  String _extractSeriesSlug(String href) {
    var clean = href.trim();
    if (clean.startsWith('http')) {
      final segments = Uri.parse(clean).pathSegments
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.length >= 2 &&
          (segments[0] == 'series' || segments[0] == 'manga')) {
        return segments[1];
      }
      if (segments.isNotEmpty) return segments.last;
    }
    clean = clean
        .replaceFirst(RegExp(r'^/?(?:series|manga)/'), '')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    return clean.split('/').first;
  }

  (String, String) _parseChapterKey(String href) {
    final trimmed = href.trim();
    final mangaMatch = RegExp(
      r'/manga/([^/]+)/chapter-([\d.]+)/?$',
    ).firstMatch(trimmed);
    if (mangaMatch != null) {
      return (mangaMatch.group(1)!, mangaMatch.group(2)!);
    }

    final seriesMatch = RegExp(
      r'/series/([^/]+)/chapters?/([\d.]+)/?$',
    ).firstMatch(trimmed);
    if (seriesMatch != null) {
      return (seriesMatch.group(1)!, seriesMatch.group(2)!);
    }

    throw Exception('Invalid Ikiru chapter href: $href');
  }

  String _formatChapterNumber(dynamic raw) {
    if (raw == null) return '0';
    final s = raw.toString();
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  String _mapOrder(String order) {
    switch (order.toLowerCase()) {
      case 'popular':
        return 'popular';
      case 'latest':
      case 'update':
        return 'update';
      case 'rating':
        return 'rating';
      case 'title':
        return 'title';
      case 'added':
        return 'added';
      default:
        return order;
    }
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1).toLowerCase();
  }

  String _slugify(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
}
