import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:mangaloom_parser/mangaloom_parser.dart';
import 'package:mangaloom_parser/src/utils/cache.dart';
import 'package:uuid/uuid.dart';

/// Parser for MangaPlus (`https://mangaplus.shueisha.co.jp`, Indonesian).
///
/// Ported from `keiyoushi/extensions-source` (`all/mangaplus/MangaPlus.kt`),
/// decoding the binary Protobuf API responses directly without `?format=json`.
class MangaPlusParser extends ComicParser {
  static const String _apiUrl = 'https://jumpg-webapi.tokyo-cdn.com/api';
  static const String _baseUrl = 'https://mangaplus.shueisha.co.jp';
  static const String _internalLangName = 'ind';
  static const int _internalLangCode = 3; // LANGUAGE_INDONESIAN

  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  final http.Client _client;
  final String _sessionToken;

  final Map<String, _CachedResult> _apiCache = {};
  static const int _defaultLimit = 10;

  _ProtoMessage? _allTitlesCache;
  DateTime? _allTitlesCacheTime;
  String? _lastViewToken;

  // Shared across instances in the same isolate so separate reader/image
  // providers can still attach the `Plus-Vw-Token` returned by `fetchChapter`.
  static String? _sharedViewToken;
  static final Map<String, String> _chapterViewTokens = {};

  MangaPlusParser({http.Client? client})
    : _client = client ?? http.Client(),
      _sessionToken = const Uuid().v4();

  @override
  String get sourceName => 'MangaPlus';

  @override
  String get baseUrl => _baseUrl;

  @override
  String get language => 'ID';

  Map<String, String> _getHeaders() => {
    'SESSION-TOKEN': _sessionToken,
    'User-Agent': _userAgent,
  };

  @override
  Map<String, String> get imageHeaders => {'User-Agent': _userAgent};

  @override
  Map<String, String> get chapterImageHeaders {
    final token = _lastViewToken ?? _sharedViewToken;
    return {
      'User-Agent': _userAgent,
      if (token != null && token.isNotEmpty) 'Plus-Vw-Token': token,
    };
  }

  // ── Cache helpers ──────────────────────────────────────────────

  bool _isCacheValid(String key) {
    final cached = _apiCache[key];
    if (cached == null) return false;
    return DateTime.now().difference(cached.timestamp) < cacheExpiry;
  }

  _ProtoMessage? _getFromCache(String key) {
    if (_isCacheValid(key)) {
      final data = _apiCache[key]?.data;
      if (data is _ProtoMessage) return data;
    }
    _apiCache.remove(key);
    return null;
  }

  void _saveToCache(String key, _ProtoMessage data) {
    _apiCache[key] = _CachedResult(data: data, timestamp: DateTime.now());
  }

  // ── API call (Protobuf) ────────────────────────────────────────

  Future<_ProtoMessage> _apiCall(
    String endpoint, {
    bool useCache = true,
  }) async {
    if (useCache) {
      final cached = _getFromCache(endpoint);
      if (cached != null) return cached;
    }

    final uri = Uri.parse('$_apiUrl$endpoint');
    final response = await _client.get(uri, headers: _getHeaders());

    if (response.statusCode != 200) {
      throw Exception('Failed to load data: ${response.statusCode}');
    }

    final root = _ProtoMessage.parse(response.bodyBytes);
    final success = root.getMessage(1);
    if (success != null) {
      if (useCache) {
        _saveToCache(endpoint, success);
      }
      return success;
    }

    final error = root.getMessage(2);
    if (error != null) {
      // ErrorResult: 2 = englishPopup, 3 = spanishPopup
      final popup = error.getMessage(2) ?? error.getMessage(3);
      if (popup != null) {
        final subject = popup.getString(1);
        final body = popup.getString(2);
        if (subject == 'Not Found' && endpoint.contains('manga_viewer')) {
          throw Exception('This chapter has expired');
        }
        if (body.isNotEmpty) throw Exception(body);
        if (subject.isNotEmpty) throw Exception(subject);
      }
      throw Exception('Unknown Error');
    }

    throw Exception('Invalid API response');
  }

  // ── Mapping helpers ────────────────────────────────────────────

  List<ComicItem> _mapTitles(
    List<_ProtoMessage> titles, {
    String? query,
    int? limit,
    bool allowOmittedLang = false,
  }) {
    final items = <ComicItem>[];
    final seenIds = <int>{};
    final q = query?.trim().toLowerCase() ?? '';

    for (final t in titles) {
      final titleId = t.getInt(1);
      if (titleId == 0) continue;
      final langOk = t.hasField(7)
          ? t.getInt(7) == _internalLangCode
          : allowOmittedLang;
      if (!langOk) continue;
      if (!seenIds.add(titleId)) continue;

      final name = t.getString(2);
      final author = t
          .getString(3)
          .split('/')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .join(', ');

      if (q.isNotEmpty &&
          !name.toLowerCase().contains(q) &&
          !author.toLowerCase().contains(q)) {
        continue;
      }

      items.add(
        ComicItem(
          title: name,
          href: titleId.toString(),
          thumbnail: t.getString(4),
          type: 'Manga',
        ),
      );

      if (limit != null && items.length >= limit) break;
    }

    return items;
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
        fetchPopular(limit: limit)
            .then((items) => results['popular'] = items)
            .catchError((_) => results['popular'] = []),
      );
    }
    if (recommended) {
      futures.add(
        fetchRecommended(limit: limit)
            .then((items) => results['recommended'] = items)
            .catchError((_) => results['recommended'] = []),
      );
    }
    if (newest) {
      futures.add(
        fetchNewest(limit: limit)
            .then((items) => results['newest'] = items)
            .catchError((_) => results['newest'] = []),
      );
    }

    await Future.wait(futures);
    return results;
  }

  // ── Browse / Search ────────────────────────────────────────────

  @override
  Future<List<ComicItem>> fetchPopular({int limit = _defaultLimit}) async {
    final success = await _apiCall(
      '/title_list/rankingV2?lang=$_internalLangName&type=hottest&clang=$_internalLangName',
    );
    final rankingView = success.getMessage(37);
    if (rankingView == null) return [];

    final titles = <_ProtoMessage>[];
    for (final ranked in rankingView.getMessages(3)) {
      titles.addAll(ranked.getMessages(2));
    }
    return _mapTitles(titles, limit: limit);
  }

  @override
  Future<List<ComicItem>> fetchRecommended({int limit = _defaultLimit}) =>
      fetchPopular(limit: limit);

  @override
  Future<List<ComicItem>> fetchNewest({
    int page = 1,
    int limit = _defaultLimit,
  }) async {
    final success = await _apiCall(
      '/web/web_homeV4?lang=$_internalLangName&clang=$_internalLangName',
    );
    final webHomeView = success.getMessage(38);
    if (webHomeView == null) return [];

    final entries = <_ProtoMessage>[];
    for (final group in webHomeView.getMessages(2)) {
      entries.addAll(group.getMessages(2));
    }
    final featured = webHomeView.getMessage(7)?.getMessage(2);
    if (featured != null) {
      entries.add(featured);
    }

    // Sort descending by updatedAt (field 6)
    entries.sort((a, b) => b.getInt(6).compareTo(a.getInt(6)));

    final titles = <_ProtoMessage>[];
    for (final entry in entries) {
      for (final latest in entry.getMessages(3)) {
        final title = latest.getMessage(1);
        if (title != null) titles.add(title);
      }
    }

    return _mapTitles(titles, limit: limit);
  }

  Future<_ProtoMessage> _getAllTitlesV2() async {
    if (_allTitlesCache == null ||
        _allTitlesCacheTime == null ||
        DateTime.now().difference(_allTitlesCacheTime!) >= cacheExpiry) {
      _allTitlesCache = await _apiCall('/title_list/allV2');
      _allTitlesCacheTime = DateTime.now();
    }
    return _allTitlesCache!;
  }

  @override
  Future<List<ComicItem>> fetchAll({
    int page = 1,
    int limit = _defaultLimit,
  }) async {
    final success = await _getAllTitlesV2();
    final allView = success.getMessage(25);
    if (allView == null) return [];

    final allTitles = <_ProtoMessage>[];
    for (final group in allView.getMessages(1)) {
      allTitles.addAll(group.getMessages(2));
    }

    final filtered = _mapTitles(allTitles);
    final offset = (page - 1) * limit;
    if (offset >= filtered.length) return [];
    return filtered.skip(offset).take(limit).toList();
  }

  @override
  Future<List<ComicItem>> search(String query) async {
    if (query.trim().isEmpty) return fetchAll();

    final success = await _getAllTitlesV2();
    final allView = success.getMessage(25);
    if (allView == null) return [];

    final allTitles = <_ProtoMessage>[];
    for (final group in allView.getMessages(1)) {
      allTitles.addAll(group.getMessages(2));
    }

    return _mapTitles(allTitles, query: query);
  }

  @override
  Future<List<Genre>> fetchGenres() async {
    final success = await _apiCall(
      '/title_list/all_v3?type=serializing&lang=$_internalLangName&clang=$_internalLangName',
    );
    final v3 = success.getMessage(35);
    if (v3 == null) return [];

    final genres = <Genre>[];
    for (final tag in v3.getMessages(2)) {
      final name = tag.getString(1).trim();
      final slug = tag.getString(2).trim();
      if (name.isNotEmpty && slug.isNotEmpty) {
        genres.add(Genre(title: name, href: slug));
      }
    }
    return genres;
  }

  @override
  Future<List<ComicItem>> fetchByGenre(
    String genre, {
    int page = 1,
    int limit = _defaultLimit,
  }) => fetchFiltered(page: page, genre: genre, limit: limit);

  @override
  Future<List<ComicItem>> fetchFiltered({
    int page = 1,
    String? genre,
    String? status,
    String? type,
    String? order,
    int limit = _defaultLimit,
  }) async {
    if (order == 'popular' || order == 'popularity') {
      return fetchPopular(limit: limit);
    }
    if (order == 'update' || order == 'updated' || order == 'latest') {
      return fetchNewest(limit: limit);
    }

    final v3Type = (status?.toLowerCase() == 'completed')
        ? 'completed'
        : 'serializing';
    final success = await _apiCall(
      '/title_list/all_v3?type=$v3Type&lang=$_internalLangName&clang=$_internalLangName',
    );
    final v3 = success.getMessage(35);
    if (v3 == null) return [];

    final cleanGenre = genre?.replaceAll(RegExp(r'^/+|/+$'), '').toLowerCase() ?? '';
    final titles = <_ProtoMessage>[];
    for (final entry in v3.getMessages(3)) {
      if (cleanGenre.isNotEmpty) {
        final hasGenre = entry.getMessages(3).any(
          (tag) =>
              tag.getString(2).toLowerCase() == cleanGenre ||
              tag.getString(1).toLowerCase() == cleanGenre,
        );
        if (!hasGenre) continue;
      }
      final title = entry.getMessage(2);
      if (title != null) titles.add(title);
    }

    final mapped = _mapTitles(titles, allowOmittedLang: true);
    final offset = (page - 1) * limit;
    if (offset >= mapped.length) return [];
    return mapped.skip(offset).take(limit).toList();
  }

  // ── Detail & Chapter ───────────────────────────────────────────

  @override
  Future<ComicDetail> fetchDetail(String href) async {
    if (href.isEmpty) throw Exception('href is required');

    final titleId = href.replaceAll('#/titles/', '').split('/').last;
    final success = await _apiCall(
      '/title_detailV3?title_id=$titleId&clang=$_internalLangName',
    );
    final detailView = success.getMessage(8);
    if (detailView == null) {
      throw Exception('Missing title detail');
    }

    final title = detailView.getMessage(1);
    final name = title?.getString(2) ?? '';
    final author = (title?.getString(3) ?? '')
        .split('/')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .join(', ');
    final thumbnail = title?.getString(4) ?? '';

    final overview = detailView.getString(3);
    final viewingPeriod = detailView.getString(7);
    final nonAppearanceInfo = detailView.getString(8);

    final releaseSchedule = detailView.getMessage(32)?.getInt(1) ?? 0;
    final String statusText;
    if (releaseSchedule == 8 || releaseSchedule == 9) {
      statusText = 'Completed';
    } else if (releaseSchedule == 10 ||
        RegExp(
          r'on (a )?hiatus|suspendid|suspendu',
          caseSensitive: false,
        ).hasMatch(nonAppearanceInfo)) {
      statusText = 'On Hiatus';
    } else {
      statusText = 'Ongoing';
    }

    final description = [
      overview,
      if (viewingPeriod.isNotEmpty && statusText != 'Completed') viewingPeriod,
    ].where((s) => s.isNotEmpty).join('\n\n');

    final genres = <Genre>[];
    for (final tag in detailView.getMessages(31)) {
      final gName = tag.getString(1).trim();
      final gSlug = tag.getString(2).trim();
      if (gName.isNotEmpty) {
        genres.add(Genre(title: gName, href: gSlug));
      }
    }

    final chapters = <Chapter>[];
    for (final group in detailView.getMessages(28)) {
      final groupChapters = [
        ...group.getMessages(2),
        ...group.getMessages(4),
      ];
      for (final ch in groupChapters) {
        final chapterId = ch.getInt(2);
        final chName = ch.getString(3);
        final subTitle = ch.getString(4);
        // Expired chapters omit subTitle (field 4)
        if (chapterId == 0 || subTitle.isEmpty) continue;

        final ts = ch.getInt(6);
        final date = ts > 0
            ? DateTime.fromMillisecondsSinceEpoch(ts * 1000)
                .toString()
                .split(' ')
                .first
            : '';

        final displayTitle = chName.isNotEmpty ? '$chName - $subTitle' : subTitle;
        chapters.add(
          Chapter(
            title: displayTitle,
            href: chapterId.toString(),
            date: date,
          ),
        );
      }
    }

    final reversedChapters = chapters.reversed.toList();

    return ComicDetail(
      href: titleId,
      title: name,
      altTitle: '',
      thumbnail: thumbnail,
      description: description,
      status: statusText,
      type: 'Manga',
      released: '',
      author: author,
      updatedOn: '',
      rating: '',
      latestChapter:
          reversedChapters.isNotEmpty ? reversedChapters.first.title : null,
      genres: genres,
      chapters: reversedChapters,
    );
  }

  @override
  Future<ReadChapter> fetchChapter(String href) async {
    if (href.isEmpty) throw Exception('href is required');

    final chapterId = href.replaceAll('#/viewer/', '').split('/').last;
    final success = await _apiCall(
      '/manga_viewer_v3?chapter_id=$chapterId&split=yes&img_quality=super_high&clang=$_internalLangName',
      useCache: false,
    );
    final viewer = success.getMessage(10);
    if (viewer == null) {
      throw Exception('Missing manga viewer');
    }

    final viewToken = viewer.getString(19);
    if (viewToken.isNotEmpty) {
      _lastViewToken = viewToken;
      _sharedViewToken = viewToken;
      _chapterViewTokens[chapterId] = viewToken;
    }

    final panels = <String>[];
    for (final page in viewer.getMessages(1)) {
      final mangaPage = page.getMessage(1);
      if (mangaPage == null) continue;
      final imageUrl = mangaPage.getString(1);
      if (imageUrl.isEmpty) continue;
      final encryptionKey = mangaPage.getString(5);
      panels.add(encryptionKey.isEmpty ? imageUrl : '$imageUrl#$encryptionKey');
    }

    if (panels.isEmpty) {
      throw Exception('No pages found in chapter');
    }

    return ReadChapter(
      title: 'Chapter $chapterId',
      prev: '',
      next: '',
      panel: panels,
    );
  }

  // ── Image XOR decoding ─────────────────────────────────────────

  /// Decode image with XOR cipher if encryption key is present
  Uint8List? decodeImage(Uint8List imageBytes, String? encryptionKey) {
    if (encryptionKey == null || encryptionKey.isEmpty) {
      return imageBytes;
    }

    try {
      final keyBytes = <int>[];
      for (int i = 0; i < encryptionKey.length; i += 2) {
        final hexByte = encryptionKey.substring(i, i + 2);
        keyBytes.add(int.parse(hexByte, radix: 16));
      }

      final decoded = Uint8List(imageBytes.length);
      for (int i = 0; i < imageBytes.length; i++) {
        decoded[i] = imageBytes[i] ^ keyBytes[i % keyBytes.length];
      }
      return decoded;
    } catch (_) {
      return imageBytes;
    }
  }

  /// Helper to fetch and decode image
  Future<Uint8List> fetchImage(String url) async {
    String imageUrl = url;
    String? encryptionKey;

    if (url.contains('#')) {
      final parts = url.split('#');
      imageUrl = parts[0];
      encryptionKey = parts.length > 1 ? parts[1] : null;
    }

    final chapterMatch = RegExp(r'/chapter/(\d+)/').firstMatch(imageUrl);
    final chapterToken = chapterMatch != null
        ? _chapterViewTokens[chapterMatch.group(1)]
        : null;
    final token = chapterToken ?? _lastViewToken ?? _sharedViewToken;
    final headers = {
      'User-Agent': _userAgent,
      if (token != null && token.isNotEmpty) 'Plus-Vw-Token': token,
    };

    final response = await _client.get(
      Uri.parse(imageUrl),
      headers: headers,
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to load image: ${response.statusCode}');
    }

    final imageBytes = response.bodyBytes;
    if (encryptionKey != null && encryptionKey.isNotEmpty) {
      return decodeImage(imageBytes, encryptionKey) ?? imageBytes;
    }
    return imageBytes;
  }

  void clearCache() {
    _apiCache.clear();
    _allTitlesCache = null;
    _allTitlesCacheTime = null;
  }

  void clearApiCache() {
    _apiCache.clear();
  }

  void dispose() {
    _client.close();
    clearCache();
  }
}

class _CachedResult {
  final dynamic data;
  final DateTime timestamp;

  _CachedResult({required this.data, required this.timestamp});
}

/// Minimal zero-dependency Protobuf binary wire-format reader.
class _ProtoMessage {
  final Map<int, List<Object>> _fields = {};

  static _ProtoMessage parse(Uint8List bytes) {
    final msg = _ProtoMessage();
    var pos = 0;
    while (pos < bytes.length) {
      final (tag, nextPos) = _readVarint(bytes, pos);
      pos = nextPos;
      final fieldNum = tag >> 3;
      final wireType = tag & 0x07;

      switch (wireType) {
        case 0: // Varint
          final (val, afterVal) = _readVarint(bytes, pos);
          pos = afterVal;
          msg._fields.putIfAbsent(fieldNum, () => []).add(val);
        case 1: // 64-bit fixed
          pos += 8;
        case 2: // Length-delimited (string / bytes / nested message)
          final (len, afterLen) = _readVarint(bytes, pos);
          pos = afterLen;
          final end = (pos + len).clamp(0, bytes.length);
          msg._fields
              .putIfAbsent(fieldNum, () => [])
              .add(Uint8List.sublistView(bytes, pos, end));
          pos = end;
        case 5: // 32-bit fixed
          pos += 4;
        default:
          // Unsupported / malformed wire type; stop parsing safely.
          return msg;
      }
    }
    return msg;
  }

  static (int, int) _readVarint(Uint8List bytes, int offset) {
    var result = 0;
    var shift = 0;
    var pos = offset;
    while (pos < bytes.length) {
      final b = bytes[pos++];
      result |= (b & 0x7F) << shift;
      if ((b & 0x80) == 0) break;
      shift += 7;
    }
    return (result, pos);
  }

  bool hasField(int field) => _fields.containsKey(field);

  int getInt(int field, [int defaultValue = 0]) {
    final vals = _fields[field];
    if (vals == null || vals.isEmpty) return defaultValue;
    final v = vals.last;
    return v is int ? v : defaultValue;
  }

  String getString(int field, [String defaultValue = '']) {
    final vals = _fields[field];
    if (vals == null || vals.isEmpty) return defaultValue;
    final v = vals.last;
    if (v is Uint8List) {
      return utf8.decode(v, allowMalformed: true);
    }
    return defaultValue;
  }

  _ProtoMessage? getMessage(int field) {
    final vals = _fields[field];
    if (vals == null || vals.isEmpty) return null;
    final v = vals.last;
    return v is Uint8List ? _ProtoMessage.parse(v) : null;
  }

  List<_ProtoMessage> getMessages(int field) {
    final vals = _fields[field];
    if (vals == null) return const [];
    return vals
        .whereType<Uint8List>()
        .map(_ProtoMessage.parse)
        .toList();
  }
}
