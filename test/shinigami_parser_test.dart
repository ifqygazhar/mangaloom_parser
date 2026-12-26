import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangaloom_parser/mangaloom_parser.dart';

void main() {
  group('ShinigamiParser', () {
    test('fetchDetail follows cursor pagination to load all chapters', () async {
      final requestedUrls = <Uri>[];
      final client = MockClient((request) async {
        requestedUrls.add(request.url);

        if (request.url.path == '/v1/manga/detail/manga-1') {
          return http.Response(
            jsonEncode({
              'data': {
                'manga_id': 'manga-1',
                'title': 'Test Manga',
                'alternative_title': 'Alt',
                'cover_image_url': 'https://cdn.shinigami.gg/cover.jpg',
                'description': 'Desc',
                'status': 1,
                'country_id': 'KR',
                'release_year': '2024',
                'updated_at': '2026-01-01',
                'user_rate': 9.5,
                'taxonomy': {
                  'Genre': [
                    {'name': 'Action', 'slug': 'action'},
                  ],
                  'Author': [
                    {'name': 'Author A'},
                  ],
                },
              },
            }),
            200,
          );
        }

        if (request.url.path == '/v1/chapter/manga-1/list') {
          expect(request.url.queryParameters['limit'], '2000');
          expect(request.url.queryParameters.containsKey('page_size'), isFalse);

          final cursor = request.url.queryParameters['cursor'];
          if (cursor == null) {
            return http.Response(
              jsonEncode({
                'data': List.generate(
                  15,
                  (i) => {
                    'chapter_id': 'ch-${i + 1}',
                    'chapter_number': i + 1,
                    'chapter_title': '',
                    'release_date': '2026-01-01',
                  },
                ),
                'meta': {'has_next': true, 'next_cursor': 'cursor-page-2'},
              }),
              200,
            );
          }

          expect(cursor, 'cursor-page-2');
          return http.Response(
            jsonEncode({
              'data': List.generate(
                5,
                (i) => {
                  'chapter_id': 'ch-${i + 16}',
                  'chapter_number': i + 16,
                  'chapter_title': 'Final Arc',
                  'release_date': '2026-01-02',
                },
              ),
              'meta': {'has_next': false},
            }),
            200,
          );
        }

        return http.Response('Not Found', 404);
      });

      final parser = ShinigamiParser(client: client);
      addTearDown(parser.dispose);

      final detail = await parser.fetchDetail('/manga-1/');

      expect(detail.chapters.length, 20);
      expect(detail.chapters.first.title, 'Chapter 20.0: Final Arc');
      expect(detail.chapters.last.title, 'Chapter 1.0');
      expect(detail.latestChapter, 'Chapter 20.0: Final Arc');
      expect(
        requestedUrls
            .where((u) => u.path == '/v1/chapter/manga-1/list')
            .length,
        2,
      );
    });

    test('fetchNewest and fetchFiltered use limit and offset pagination', () async {
      final requestedUrls = <Uri>[];
      final client = MockClient((request) async {
        requestedUrls.add(request.url);
        return http.Response(
          jsonEncode({
            'data': [
              {
                'manga_id': 'm-1',
                'title': 'Comic One',
                'cover_image_url': 'https://cdn.shinigami.gg/1.jpg',
                'country_id': 'JP',
                'latest_chapter_number': 50,
                'user_rate': 8.4,
              },
            ],
            'meta': {'has_next': false, 'limit': 24, 'offset': 24},
          }),
          200,
        );
      });

      final parser = ShinigamiParser(client: client);
      addTearDown(parser.dispose);

      await parser.fetchNewest(page: 2);
      await parser.fetchFiltered(page: 3, genre: '/action/');

      expect(requestedUrls[0].queryParameters['limit'], '24');
      expect(requestedUrls[0].queryParameters['offset'], '24');
      expect(requestedUrls[0].queryParameters.containsKey('page'), isFalse);

      expect(requestedUrls[1].queryParameters['limit'], '24');
      expect(requestedUrls[1].queryParameters['offset'], '48');
      expect(requestedUrls[1].queryParameters['genre_include'], 'action');
    });

    test('fetchGenres uses /taxonomy/list?type=genre with offset pagination', () async {
      final client = MockClient((request) async {
        expect(request.url.path, '/v1/taxonomy/list');
        expect(request.url.queryParameters['type'], 'genre');
        final offset = request.url.queryParameters['offset'];
        if (offset == '0') {
          return http.Response(
            jsonEncode({
              'data': [
                {'name': 'Action', 'slug': 'action'},
              ],
              'meta': {'has_next': true},
            }),
            200,
          );
        }
        expect(offset, '1');
        return http.Response(
          jsonEncode({
            'data': [
              {'name': 'Fantasy', 'slug': 'fantasy'},
            ],
            'meta': {'has_next': false},
          }),
          200,
        );
      });

      final parser = ShinigamiParser(client: client);
      addTearDown(parser.dispose);

      final genres = await parser.fetchGenres();

      expect(genres.length, 2);
      expect(genres.first.title, 'Action');
      expect(genres.first.href, '/action/');
      expect(genres.last.title, 'Fantasy');
      expect(genres.last.href, '/fantasy/');
    });

    test('fetchChapter uses base_url from response when provided', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': {
              'chapter_number': 12,
              'chapter_title': '',
              'base_url': 'https://cdn.shinigami.gg/',
              'prev_chapter_id': 'ch-11',
              'next_chapter_id': 'ch-13',
              'chapter': {
                'path': '/chapter/m1/ch12/',
                'data': ['001.jpg', '002.jpg'],
              },
            },
          }),
          200,
        );
      });

      final parser = ShinigamiParser(client: client);
      addTearDown(parser.dispose);

      final chapter = await parser.fetchChapter('/ch-12/');

      expect(chapter.title, 'Chapter 12.0');
      expect(chapter.panel, [
        'https://cdn.shinigami.gg/chapter/m1/ch12/001.jpg',
        'https://cdn.shinigami.gg/chapter/m1/ch12/002.jpg',
      ]);
    });
  });
}
