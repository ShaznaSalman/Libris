import 'package:flutter_test/flutter_test.dart';
import 'package:libris/data/text_parser.dart';
import 'package:libris/models/book.dart';
import 'package:libris/models/library_entry.dart';

const _sample = '''
﻿The Project Gutenberg eBook of A Test Book

This ebook is for the use of anyone anywhere.

*** START OF THE PROJECT GUTENBERG EBOOK A TEST BOOK ***

Produced by Some Volunteer

CONTENTS

CHAPTER I. The Beginning

CHAPTER II. The Middle

CHAPTER I. The Beginning

It was a dark and stormy night; the rain fell in torrents, except at
occasional intervals, when it was checked by a violent gust of wind
which swept up the streets.

She was _quite_ sure of it.

    The woods are lovely, dark and deep,
    But I have promises to keep,
    And miles to go before I sleep.

CHAPTER II. The Middle

More text here, wrapped at the usual Gutenberg width of about seventy
characters per line.

*** END OF THE PROJECT GUTENBERG EBOOK A TEST BOOK ***

Licence text that must not appear.
''';

void main() {
  group('stripGutenbergBoilerplate', () {
    final cleaned = stripGutenbergBoilerplate(_sample.replaceAll('\n', '\r\n'));

    test('removes header and footer', () {
      expect(cleaned, isNot(contains('START OF THE PROJECT')));
      expect(cleaned, isNot(contains('Licence text')));
      expect(cleaned, isNot(contains('\r')));
      expect(cleaned.startsWith('Produced by'), isTrue);
    });

    test('leaves text alone when there are no markers', () {
      expect(stripGutenbergBoilerplate('Just a story.'), 'Just a story.');
    });
  });

  group('parseBook', () {
    final parsed = parseBook(stripGutenbergBoilerplate(_sample));
    final texts = parsed.paragraphs.map((p) => p.text).toList();

    test('drops the "Produced by" credit line', () {
      expect(texts.first, 'CONTENTS');
    });

    test('drops volunteer credits and source notices near the edges', () {
      final p = parseBook(
        [
          'Chapter I.',
          'It began.',
          'This file was produced from images generously made available by the '
              'Online Distributed Proofreading Team at https://www.pgdp.net',
          'The end.',
          'End of this Project Gutenberg edition.',
        ].join('\n\n'),
      );
      final t = p.paragraphs.map((x) => x.text).toList();
      expect(t, ['Chapter I.', 'It began.', 'The end.']);
    });

    test('re-joins hard-wrapped prose', () {
      expect(
        texts,
        contains(
          startsWith(
            'It was a dark and stormy night; the rain fell in torrents, except at occasional',
          ),
        ),
      );
    });

    test('keeps line breaks in verse', () {
      final verse = parsed.paragraphs.firstWhere(
        (p) => p.text.startsWith('The woods'),
      );
      expect(verse.preformatted, isTrue);
      expect(verse.text.split('\n'), hasLength(3));
    });

    test('finds real chapters but not table-of-contents lines', () {
      expect(parsed.chapters.map((c) => c.title), [
        'CHAPTER I. The Beginning',
        'CHAPTER II. The Middle',
      ]);
      final first = parsed.chapters.first.paragraph;
      expect(parsed.paragraphs[first + 1].text, startsWith('It was a dark'));
    });
  });

  group('models', () {
    test('author names are shown given-name first', () {
      expect(const Author(name: 'Austen, Jane').displayName, 'Jane Austen');
      expect(const Author(name: 'Homer').displayName, 'Homer');
      expect(
        const Author(name: 'Plato', birthYear: -428, deathYear: -348).lifespan,
        '428 BC–348 BC',
      );
    });

    test('library entries survive a JSON round trip', () {
      final e = LibraryEntry(
        book: const Book(
          id: 1342,
          title: 'Pride and Prejudice',
          authors: [
            Author(name: 'Austen, Jane', birthYear: 1775, deathYear: 1817),
          ],
          genres: ['romance', 'novels'],
          themes: ['love'],
          era: 'c19',
          downloadCount: 1000,
          hasCover: true,
        ),
        added: DateTime(2026, 12, 1),
        shelf: Shelf.reading,
        favorite: true,
        paragraph: 42,
        progress: 0.25,
        bookmarks: [
          Bookmark(
            paragraph: 42,
            snippet: 'It is a truth',
            created: DateTime(2026, 12, 1),
          ),
        ],
      );
      final back = LibraryEntry.fromJson(e.toJson());
      expect(back.book.title, 'Pride and Prejudice');
      expect(back.book.hasCover, isTrue);
      expect(back.book.genres, ['romance', 'novels']);
      expect(back.book.themes, ['love']);
      expect(back.book.era, 'c19');
      expect(back.book.authors.single.birthYear, 1775);
      expect(back.shelf, Shelf.reading);
      expect(back.favorite, isTrue);
      expect(back.paragraph, 42);
      expect(back.bookmarks.single.snippet, 'It is a truth');
    });
  });
}
