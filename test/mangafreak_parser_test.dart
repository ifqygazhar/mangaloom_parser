import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mangaloom_parser/mangaloom_parser.dart';

void main() {
  const popularHtml = '''
  <html><body>
    <div class="ranking_item">
      <span>1.</span>
      <div class="ranking_item_image">
        <img src="https://images.mangafreak.me/manga_images/one_piece.jpg">
      </div>
      <div class="ranking_item_info">
        <a href="/Manga/One_Piece"><h3 class="title">One Piece</h3></a>
        <div>Sensei Name - Oda, Eiichiro</div>
        <div>1201 Published. (Ongoing)</div>
      </div>
    </div>
  </body></html>
  ''';

  const latestHtml = '''
  <html><body>
    <div class="latest_releases_item">
      <div class="latest_releases_image ongoing_pic">
        <img src="https://images.mangafreak.me/mini_images/blue_lock/55x85">
      </div>
      <div class="latest_releases_info">
        <a href="/Manga/Blue_Lock"><strong>Blue Lock</strong></a>
        <div>
          <div><a href="/Read1_Blue_Lock_372">Blue Lock 372</a></div>
        </div>
      </div>
    </div>
  </body></html>
  ''';

  const searchHtml = '''
  <html><body>
    <div class="manga_search_item">
      <h6>1.</h6>
      <span>
        <a href="/Manga/One_Piece"><img src="https://images.mangafreak.me/manga_images/one_piece.jpg"></a>
      </span>
      <span>
        <h3><a href="/Manga/One_Piece">One Piece</a></h3>
        <div>1202 Chapters Published. (Ongoing)</div>
        <strong>Manga (Read Right to Left)</strong>
      </span>
    </div>
  </body></html>
  ''';

  const detailHtml = '''
  <html><body>
    <div class="manga_series_image">
      <img src="https://images.mangafreak.me/manga_images/one_piece.jpg">
    </div>
    <div class="manga_series_data">
      <h1>One Piece</h1>
      <div>Alternative Title: OP</div>
      <div>This is ON-GOING series</div>
      <div>Type: Right to Left</div>
      <div>Written By: Oda, Eiichiro</div>
      <div>Year Published: 1997</div>
      <div class="series_sub_genre_list">
        <a href="/Genre/Action">Action</a>
        <a href="/Genre/Adventure">Adventure</a>
      </div>
    </div>
    <div class="manga_series_description">
      <div>Synopsis</div>
      <p>Seeking to be the greatest pirate in the world.</p>
    </div>
    <div class="manga_series_list">
      <table>
        <thead><th>Title</th><th>Timeline</th></thead>
        <tr>
          <td><a class="chapter-link" href="/Read1_One_Piece_1">Chapter 1 - Romance Dawn</a></td>
          <td>2009/07/06</td>
        </tr>
        <tr>
          <td><a class="chapter-link" href="/Read1_One_Piece_2">Chapter 2 - Strawhat Luffy</a></td>
          <td>2009/07/07</td>
        </tr>
      </table>
    </div>
  </body></html>
  ''';

  const chapterHtml = '''
  <html>
    <head><title>Read Blue Lock Chapter 372 - MangaFreak</title></head>
    <body>
      <h1><a href="/Manga/Blue_Lock">BLUE LOCK</a> CHAPTER 372 MANGA ONLINE</h1>
      <img id="gohere" src="https://images.mangafreak.me/mangas/blue_lock/blue_lock_372/blue_lock_372_1.jpg">
      <img id="gohere" src="https://images.mangafreak.me/mangas/blue_lock/blue_lock_372/blue_lock_372_2.jpg">
      <a class="prev_button" href="/Read1_Blue_Lock_371">Prev</a>
      <a class="next_button" href="/Read1_Blue_Lock_373">Next</a>
    </body>
  </html>
  ''';

  late MangaFreakParser parser;

  setUp(() {
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path.startsWith('/Latest_Releases')) {
        return http.Response(latestHtml, 200);
      }
      if (path.startsWith('/Genre/')) {
        return http.Response(popularHtml, 200);
      }
      if (path.startsWith('/Find/')) {
        return http.Response(searchHtml, 200);
      }
      if (path.startsWith('/Manga/')) {
        return http.Response(detailHtml, 200);
      }
      if (path.startsWith('/Read1_')) {
        return http.Response(chapterHtml, 200);
      }
      return http.Response('Not Found', 404);
    });

    parser = MangaFreakParser(client: client);
  });

  test('metadata and imageHeaders', () {
    expect(parser.sourceName, 'MangaFreak');
    expect(parser.language, 'EN');
    expect(parser.baseUrl, 'https://ww3.mangafreak.me');
    expect(parser.imageHeaders['Referer'], 'https://ww3.mangafreak.me/');
  });

  test('fetchPopular parses ranking items', () async {
    final items = await parser.fetchPopular();
    expect(items, hasLength(1));
    expect(items.first.title, 'One Piece');
    expect(items.first.href, '/Manga/One_Piece');
    expect(
      items.first.thumbnail,
      'https://images.mangafreak.me/manga_images/one_piece.jpg',
    );
    expect(items.first.chapter, contains('1201'));
  });

  test('fetchNewest upgrades mini_images thumbnail URL', () async {
    final items = await parser.fetchNewest();
    expect(items, hasLength(1));
    expect(items.first.title, 'Blue Lock');
    expect(items.first.href, '/Manga/Blue_Lock');
    expect(
      items.first.thumbnail,
      'https://images.mangafreak.me/manga_images/blue_lock.jpg',
    );
    expect(items.first.chapter, 'Blue Lock 372');
  });

  test('search parses search items', () async {
    final items = await parser.fetchFiltered(genre: 'Action');
    expect(items, isNotEmpty);

    final searched = await parser.search('one piece');
    expect(searched, hasLength(1));
    expect(searched.first.title, 'One Piece');
    expect(searched.first.type, 'Manga');
  });

  test('fetchGenres returns non-empty curated genre list', () async {
    final genres = await parser.fetchGenres();
    expect(genres, isNotEmpty);
    expect(genres.any((g) => g.title == 'Fantasy'), isTrue);
  });

  test('fetchDetail parses metadata and reverses chapters newest-first', () async {
    final detail = await parser.fetchDetail('/Manga/One_Piece');
    expect(detail.title, 'One Piece');
    expect(detail.altTitle, 'OP');
    expect(detail.status, 'Ongoing');
    expect(detail.author, 'Oda, Eiichiro');
    expect(detail.released, '1997');
    expect(detail.genres.map((g) => g.title), ['Action', 'Adventure']);
    expect(detail.description, contains('greatest pirate'));
    expect(detail.chapters, hasLength(2));
    expect(detail.chapters.first.href, '/Read1_One_Piece_2');
    expect(detail.chapters.last.href, '/Read1_One_Piece_1');
  });

  test('fetchChapter parses panel images and navigation', () async {
    final chapter = await parser.fetchChapter('/Read1_Blue_Lock_372');
    expect(chapter.title, 'BLUE LOCK CHAPTER 372');
    expect(chapter.panel, hasLength(2));
    expect(chapter.panel.first, contains('blue_lock_372_1.jpg'));
    expect(chapter.prev, '/Read1_Blue_Lock_371');
    expect(chapter.next, '/Read1_Blue_Lock_373');
  });
}
