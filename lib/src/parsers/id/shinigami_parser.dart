import 'package:http/http.dart' as http;
import 'package:mangaloom_parser/mangaloom_parser.dart';
import 'package:mangaloom_parser/src/models/cached_result.dart';
import 'package:mangaloom_parser/src/utils/cache.dart';
import 'package:mangaloom_parser/src/utils/make_request_helper.dart';

class ShinigamiParser extends ComicParser {
  static const String _baseApiUrl = 'https://api.shinigami.io/v1';
  static const String _storageUrl = 'https://storage.shngm.id';

  final http.Client _client;

  final Map<String, CachedResult> _listCache = {};

  static const int _defaultPageSize = 24;
  static const int _maxConcurrentRequests = 3;

  ShinigamiParser({http.Client? client}) : _client = client ?? http.Client();

  @override
  String get sourceName => 'Shinigami';

  @override
  String get baseUrl => 'https://08.shinigami.asia/';

  @override
  String get language => 'ID';

  /// Check if cache is valid
  bool _isCacheValid(String key) {
    final cached = _listCache[key];
    if (cached == null) return false;
    return DateTime.now().difference(cached.timestamp) < cacheExpiry;
  }

  /// Get from cache
  List<ComicItem>? _getFromCache(String key) {
    if (_isCacheValid(key)) {
      return _listCache[key]?.items;
    }
    _listCache.remove(key);
    return null;
  }

  /// Save to cache
  void _saveToCache(String key, List<ComicItem> items) {
    _listCache[key] = CachedResult(items: items, timestamp: DateTime.now());
  }

  /// Convert country ID to comic type
  String _convertCountryId(String country) {
    switch (country) {
      case 'CN':
        return 'Manhua';
      case 'JP':
        return 'Manga';
      case 'KR':
        return 'Manhwa';
      default:
        return 'Other';
    }
  }

  /// Convert API manga item to ComicItem
  ComicItem _convertToComicItem(Map<String, dynamic> item) {
    return ComicItem(
      title: item['title'] as String,
      href: '/${item['manga_id']}/',
      thumbnail: item['cover_image_url'] as String,
      type: _convertCountryId(item['country_id'] as String),
      chapter: (item['latest_chapter_number'] as num?)?.toStringAsFixed(1),
      rating: (item['user_rate'] as num?)?.toStringAsFixed(1),
    );
  }

  @override
  Future<List<ComicItem>> fetchPopular() async {
    const cacheKey = 'popular-1';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?page=1&page_size=$_defaultPageSize&sort=popularity&sort_order=desc';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> fetchRecommended() async {
    const cacheKey = 'recommended-1';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?page=1&page_size=$_defaultPageSize&sort=rating&sort_order=desc';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> fetchNewest({int page = 1}) async {
    final cacheKey = 'newest-$page';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?page=$page&page_size=$_defaultPageSize&sort=latest&sort_order=desc';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    if (items.isEmpty) {
      throw Exception('Page not found');
    }

    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> fetchAll({int page = 1}) async {
    final cacheKey = 'all-$page';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?page=$page&page_size=$_defaultPageSize&sort=latest&sort_order=desc';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    if (items.isEmpty) {
      throw Exception('Page not found');
    }

    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> search(String query) async {
    final encodedQuery = Uri.encodeComponent(query);
    final cacheKey = 'search-$encodedQuery';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?q=$encodedQuery&page=1&page_size=$_defaultPageSize';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    if (items.isEmpty) {
      throw Exception('No results found');
    }

    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> fetchByGenre(String genre, {int page = 1}) async {
    final cleanGenre = genre.replaceAll(RegExp(r'^/+|/+$'), '');
    final encodedGenre = Uri.encodeComponent(cleanGenre);
    final cacheKey = 'genre-$encodedGenre-$page';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    final url =
        '$_baseApiUrl/manga/list?page=$page&page_size=$_defaultPageSize&genre_include=$encodedGenre&genre_include_mode=and&sort=popularity&sort_order=desc';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    if (items.isEmpty) {
      throw Exception('Page not found');
    }

    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  @override
  Future<List<ComicItem>> fetchFiltered({
    int page = 1,
    String? genre,
    String? status,
    String? type,
    String? order,
  }) async {
    final cacheKey = 'filtered-$page-$genre-$status-$type-$order';

    final cached = _getFromCache(cacheKey);
    if (cached != null) {
      return cached;
    }

    var url = '$_baseApiUrl/manga/list?page=$page&page_size=$_defaultPageSize';

    if (order != null && order.isNotEmpty) {
      switch (order) {
        case 'popular':
          url += '&sort=popularity&sort_order=desc';
          break;
        case 'latest':
          url += '&sort=latest&sort_order=desc';
          break;
        case 'rating':
          url += '&sort=rating&sort_order=desc';
          break;
        default:
          url += '&sort=latest&sort_order=desc';
      }
    } else {
      url += '&sort=latest&sort_order=desc';
    }

    if (status != null && status.isNotEmpty) {
      switch (status) {
        case 'ongoing':
          url += '&status=ongoing';
          break;
        case 'completed':
          url += '&status=completed';
          break;
        case 'hiatus':
          url += '&status=hiatus';
          break;
      }
    }

    if (type != null && type.isNotEmpty) {
      final encodedType = Uri.encodeComponent(type);
      url += '&format=$encodedType';
    }

    if (genre != null && genre.isNotEmpty) {
      final cleanGenre = genre.replaceAll(RegExp(r'^/+|/+$'), '');
      final encodedGenre = Uri.encodeComponent(cleanGenre);
      url += '&genre_include=$encodedGenre&genre_include_mode=and';
    }

    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    if (items.isEmpty) {
      throw Exception('Page not found');
    }

    final results = items
        .map((item) => _convertToComicItem(item as Map<String, dynamic>))
        .toList();

    _saveToCache(cacheKey, results);

    return results;
  }

  /// Batch fetch multiple lists efficiently
  Future<Map<String, List<ComicItem>>> fetchMultipleLists({
    bool popular = false,
    bool recommended = false,
    bool newest = false,
    int limit = 6,
  }) async {
    final Map<String, List<ComicItem>> results = {};
    final List<Future<void>> futures = [];

    if (popular) {
      futures.add(
        fetchPopular().then((items) {
          results['popular'] = items.take(limit).toList();
        }),
      );
    }

    if (recommended) {
      futures.add(
        fetchRecommended().then((items) {
          results['recommended'] = items.take(limit).toList();
        }),
      );
    }

    if (newest) {
      futures.add(
        fetchNewest().then((items) {
          results['newest'] = items.take(limit).toList();
        }),
      );
    }

    // Wait for all requests to complete
    await Future.wait(futures);

    return results;
  }

  /// Fetch multiple genres in batch
  Future<Map<String, List<ComicItem>>> fetchMultipleGenres(
    List<String> genres, {
    int limit = 6,
  }) async {
    final Map<String, List<ComicItem>> results = {};

    for (var i = 0; i < genres.length; i += _maxConcurrentRequests) {
      final batch = genres.skip(i).take(_maxConcurrentRequests);
      final futures = batch.map((genre) async {
        try {
          final items = await fetchByGenre(genre);
          results[genre] = items.take(limit).toList();
        } catch (e) {
          results[genre] = [];
        }
      });

      await Future.wait(futures);
    }

    return results;
  }

  @override
  Future<List<Genre>> fetchGenres() async {
    final url = '$_baseApiUrl/genre/list';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final List items = data['data'] as List;
    return items.map((item) {
      return Genre(title: item['name'] as String, href: '/${item['slug']}/');
    }).toList();
  }

  @override
  Future<ComicDetail> fetchDetail(String href) async {
    if (href.isEmpty) {
      throw Exception('href is required');
    }

    final mangaId = href.replaceAll('/', '');

    final url = '$_baseApiUrl/manga/detail/$mangaId';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final item = data['data'] as Map<String, dynamic>;

    final taxonomy = item['taxonomy'] as Map<String, dynamic>? ?? {};
    final genreList = taxonomy['Genre'] as List? ?? [];
    final genres = genreList.map((g) {
      return Genre(title: g['name'] as String, href: '/${g['slug']}/');
    }).toList();

    final authorList = taxonomy['Author'] as List? ?? [];
    final authors = authorList.map((a) => a['name'] as String).join(', ');

    String status;
    switch (item['status'] as int) {
      case 1:
        status = 'Ongoing';
        break;
      case 2:
        status = 'Completed';
        break;
      case 3:
        status = 'Paused';
        break;
      default:
        status = 'Unknown';
    }

    final chaptersUrl =
        '$_baseApiUrl/chapter/$mangaId/list?page=1&page_size=9999&sort_by=chapter_number&sort_order=asc';
    final chaptersData = await helperMakeRequest(
      url: chaptersUrl,
      client: _client,
      baseUrl: baseUrl,
    );

    final List chaptersList = chaptersData['data'] as List;
    // final mangaTitle = item['title'] as String;
    final chapters = chaptersList.map((ch) {
      final chapterNumber =
          'Chapter ${(ch['chapter_number'] as num).toStringAsFixed(1)}';
      final chapterSubtitle = ch['chapter_title'] as String;

      final chapterTitle = chapterSubtitle.isEmpty
          ? chapterNumber
          : '$chapterNumber: $chapterSubtitle';

      return Chapter(
        title: chapterTitle,
        href: '/${ch['chapter_id']}/',
        date: ch['release_date'] as String,
      );
    }).toList();

    final reversedChapters = chapters.reversed.toList();

    return ComicDetail(
      href: href,
      title: item['title'] as String,
      altTitle: item['alternative_title'] as String? ?? '',
      thumbnail: item['cover_image_url'] as String,
      description: item['description'] as String? ?? '',
      status: status,
      type: _convertCountryId(item['country_id'] as String),
      released: item['release_year'] as String? ?? '',
      author: authors,
      updatedOn: item['updated_at'] as String? ?? '',
      rating: (item['user_rate'] as num?)?.toStringAsFixed(1) ?? '0.0',
      latestChapter: reversedChapters.isNotEmpty
          ? reversedChapters.first.title
          : null,
      genres: genres,
      chapters: reversedChapters,
    );
  }

  @override
  Future<ReadChapter> fetchChapter(String href) async {
    if (href.isEmpty) {
      throw Exception('href is required');
    }

    final chapterId = href.replaceAll('/', '');

    final url = '$_baseApiUrl/chapter/detail/$chapterId';
    final data = await helperMakeRequest(
      url: url,
      client: _client,
      baseUrl: baseUrl,
    );

    final responseData = data['data'] as Map<String, dynamic>;
    final chapter = responseData['chapter'] as Map<String, dynamic>;
    final basePath = chapter['path'] as String;
    final imagesList = chapter['data'] as List;

    final panels = imagesList.map((imgName) {
      return '$_storageUrl$basePath$imgName';
    }).toList();

    final title = (responseData['chapter_title'] as String).isEmpty
        ? 'Chapter ${(responseData['chapter_number'] as num).toStringAsFixed(1)}'
        : responseData['chapter_title'] as String;

    final prevChapter = responseData['prev_chapter_id'] as String?;
    final nextChapter = responseData['next_chapter_id'] as String?;

    return ReadChapter(
      title: title,
      prev: prevChapter != null ? '/$prevChapter/' : '',
      next: nextChapter != null ? '/$nextChapter/' : '',
      panel: panels.cast<String>(),
    );
  }

  /// Clear all caches
  void clearCache() {
    _listCache.clear();
  }

  /// Clear only list cache
  void clearListCache() {
    _listCache.clear();
  }

  /// Dispose HTTP client
  void dispose() {
    _client.close();
    clearCache();
  }
}
