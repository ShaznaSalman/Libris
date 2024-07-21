import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/book.dart';

/// A browse filter: "genre:mystery", "theme:love", "era:c19", or '' for all.
class FacetRef {
  const FacetRef(this.kind, this.id);
  final String kind;
  final String id;

  static FacetRef? parse(String s) {
    final i = s.indexOf(':');
    if (i <= 0) return null;
    return FacetRef(s.substring(0, i), s.substring(i + 1));
  }

  @override
  String toString() => '$kind:$id';
}

/// The whole public-domain catalogue, bundled as `assets/catalog.json`
/// (built by `tool/build_catalog.dart`). Books are stored most-popular first,
/// so every list below is already in a sensible order.
class LocalCatalog {
  LocalCatalog._(this.books, this._keys, this.generated)
    : _byId = {for (final b in books) b.id: b};

  final List<Book> books;
  final String generated;
  final List<String> _keys; // folded "title author" per book
  final Map<int, Book> _byId;

  static Future<LocalCatalog> load() async {
    final json = await rootBundle.loadString('assets/catalog.json');
    return compute(_parse, json);
  }

  static LocalCatalog _parse(String json) {
    final d = jsonDecode(json) as Map<String, dynamic>;
    final genreIds = (d['genres'] as List).cast<String>();
    final themeIds = (d['themes'] as List).cast<String>();
    final eraIds = (d['eras'] as List).cast<String>();
    final books = <Book>[];
    final keys = <String>[];
    for (final r in d['books'] as List) {
      final row = r as List;
      final authors = [
        for (final a in (row[2] as String).split('|'))
          if (a.isNotEmpty) _author(a),
      ];
      final era = row[6] as int;
      final book = Book(
        id: row[0] as int,
        title: row[1] as String,
        authors: authors,
        languages: (row[3] as String).split(';'),
        genres: [for (final g in row[4] as List) genreIds[g as int]],
        themes: [for (final t in row[5] as List) themeIds[t as int]],
        era: era < 0 ? null : eraIds[era],
        downloadCount: row[7] as int,
        hasCover: row[8] == 1,
      );
      books.add(book);
      keys.add(
        fold(
          '${book.title} ${authors.map((a) => '${a.name} ${a.displayName}').join(' ')}',
        ),
      );
    }
    return LocalCatalog._(books, keys, d['generated'] as String? ?? '');
  }

  static Author _author(String s) {
    final p = s.split('~');
    return Author(
      name: p[0],
      birthYear: p.length > 1 ? int.tryParse(p[1]) : null,
      deathYear: p.length > 2 ? int.tryParse(p[2]) : null,
    );
  }

  /// Lower-case and strip common accents so "bronte" finds "Brontë".
  static String fold(String s) {
    const from = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ’';
    const to = 'aaaaaaceeeeiiiinooooouuuuyy\'';
    final lower = s.toLowerCase();
    final out = StringBuffer();
    for (final ch in lower.split('')) {
      final i = from.indexOf(ch);
      out.write(i >= 0 ? to[i] : ch);
    }
    return out.toString();
  }

  Book? byId(int id) => _byId[id];

  static bool inFacet(Book b, FacetRef? f) => switch (f?.kind) {
    null => true,
    'genre' => b.genres.contains(f!.id),
    'theme' => b.themes.contains(f!.id),
    'era' => b.era == f!.id,
    _ => false,
  };

  static bool inLanguage(Book b, String language) =>
      language.isEmpty || b.languages.isEmpty || b.languages.contains(language);

  static List<String> _words(String search) =>
      fold(search).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// Books matching every filter given; empty strings mean "any".
  List<Book> query({
    String search = '',
    String facet = '',
    String language = '',
  }) {
    final words = _words(search);
    final f = FacetRef.parse(facet);
    final out = <Book>[];
    for (var i = 0; i < books.length; i++) {
      final b = books[i];
      if (!inLanguage(b, language) || !inFacet(b, f)) continue;
      if (words.isNotEmpty && !words.every(_keys[i].contains)) continue;
      out.add(b);
    }
    if (words.isNotEmpty) {
      // Popularity order, except an exact title match jumps to the top.
      final q = words.join(' ');
      final exact = out.where((b) => fold(b.title) == q).toList();
      if (exact.isNotEmpty) {
        return [...exact, ...out.where((b) => !exact.contains(b))];
      }
    }
    return out;
  }

  /// How many books are in each genre/theme/era (for browse tiles).
  Map<String, int> facetCounts({String language = ''}) {
    final counts = <String, int>{};
    for (final b in books) {
      if (!inLanguage(b, language)) continue;
      for (final g in b.genres) {
        counts['genre:$g'] = (counts['genre:$g'] ?? 0) + 1;
      }
      for (final t in b.themes) {
        counts['theme:$t'] = (counts['theme:$t'] ?? 0) + 1;
      }
      if (b.era != null) {
        counts['era:${b.era}'] = (counts['era:${b.era}'] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Same filters as [query], for books outside the catalogue (uploads).
  static bool matches(
    Book b, {
    String search = '',
    String facet = '',
    String language = '',
  }) {
    if (!inLanguage(b, language) || !inFacet(b, FacetRef.parse(facet))) {
      return false;
    }
    final key = fold(
      '${b.title} ${b.authors.map((a) => '${a.name} ${a.displayName}').join(' ')} ${b.description ?? ''}',
    );
    return _words(search).every(key.contains);
  }
}
