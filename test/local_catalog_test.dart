import 'package:flutter_test/flutter_test.dart';
import 'package:libris/data/local_catalog.dart';
import 'package:libris/data/taxonomy_rules.dart';
import 'package:libris/models/book.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalCatalog catalog;

  setUpAll(() async => catalog = await LocalCatalog.load());

  test('loads the whole bundled catalogue', () {
    expect(catalog.books.length, greaterThan(70000));
    expect(catalog.byId(1342)?.title, 'Pride and Prejudice');
  });

  test('books are tagged with genres, themes and eras', () {
    final pride = catalog.byId(1342)!;
    expect(pride.genres, containsAll(['romance', 'novels']));
    expect(pride.themes, contains('love'));
    expect(pride.era, 'c19');
    final dracula = catalog.byId(345)!;
    expect(dracula.genres, contains('horror'));
    expect(dracula.themes, contains('supernatural'));
    // Every id used is defined in the taxonomy.
    final known = {for (final g in genres) g.id};
    expect(catalog.books.expand((b) => b.genres).every(known.contains), isTrue);
  });

  test('search matches title and author, most relevant first', () {
    expect(catalog.query(search: 'austen pride').first.id, 1342);
    expect(
      catalog.query(search: 'Jane Austen').first.authors.first.displayName,
      'Jane Austen',
    );
    expect(
      catalog
          .query(search: 'bronte')
          .any((b) => b.authorLine.contains('Brontë')),
      isTrue,
    );
    expect(catalog.query(search: 'dracula').first.title, 'Dracula');
  });

  test('facet and language filters', () {
    final mystery = catalog.query(facet: 'genre:mystery', language: 'en');
    expect(mystery, isNotEmpty);
    expect(
      mystery.every(
        (b) => b.genres.contains('mystery') && b.languages.contains('en'),
      ),
      isTrue,
    );
    expect(
      catalog.query(facet: 'theme:sea').every((b) => b.themes.contains('sea')),
      isTrue,
    );
    expect(
      catalog.query(facet: 'era:ancient').every((b) => b.era == 'ancient'),
      isTrue,
    );
    expect(catalog.query(language: 'fr').length, greaterThan(1000));
    final counts = catalog.facetCounts(language: 'en');
    expect(counts['genre:mystery'], mystery.length);
  });

  test('uploads match the same filters', () {
    final upload = Book.uploaded(
      id: -1,
      title: 'My Sea Notes',
      author: 'Ada',
      description: 'Lighthouses and storms',
      genres: const ['adventure'],
      themes: const ['sea'],
      language: 'en',
      source: BookSource.personal,
    );
    expect(LocalCatalog.matches(upload, facet: 'theme:sea'), isTrue);
    expect(LocalCatalog.matches(upload, facet: 'genre:horror'), isFalse);
    expect(LocalCatalog.matches(upload, search: 'lighthouses'), isTrue);
    expect(LocalCatalog.matches(upload, language: 'fr'), isFalse);
  });

  test('BCE author dates survive', () {
    final plato = catalog.byId(1497)!.authors.first;
    expect(plato.lifespan, '428 BC–348 BC');
    expect(catalog.byId(1497)!.era, 'ancient');
  });
}
