// Builds assets/catalog.json: a compact copy of Project Gutenberg's whole
// catalogue, bundled with the app so browsing and search are instant, work
// offline, and don't depend on any third-party API being up.
//
//   dart run tool/build_catalog.dart
//
// Sources:
//  - pg_catalog.csv, Project Gutenberg's official daily catalogue export.
//  - img_data.csv.gz, the images inside each ebook. Books with no scanned
//    cover get a cover designed by the app instead of the source's
//    auto-generated one (which carries the source's branding).
//  - Gutendex's "popular" listing, best effort, to rank books by downloads.
//    Pages that time out are skipped; the remaining books are ranked by how
//    many curated Gutenberg bookshelves they appear on.
//
// Output format (positional arrays keep the file small):
//   { "generated": "...", "genres": [ids], "themes": [ids], "eras": [ids],
//     "books": [[id, title, authors, languages, [genreIdx], [themeIdx],
//                eraIdx (-1 = unknown), downloads, realCover (0/1)], ...] }
//   authors   = "Surname, Given~birth~death|..." (BCE years negative, unknown empty)
//   languages = "en" or "en;fr"
// Genres, themes and eras are defined in lib/data/taxonomy_rules.dart.
// Books are sorted most popular first.

import 'dart:convert';
import 'dart:io';

import 'package:libris/data/taxonomy_rules.dart';

const _catalogUrl =
    'https://gutenberg.pglaf.org/cache/epub/feeds/pg_catalog.csv';
const _imagesUrl =
    'https://gutenberg.pglaf.org/cache/epub/feeds/img_data.csv.gz';
const _popularPages = 25; // 32 books per page

Future<void> main() async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'LibrisCatalogBuilder/1.0';

  stdout.writeln('Downloading $_catalogUrl …');
  final csvText = await _get(client, _catalogUrl, const Duration(minutes: 3));
  final rows = _parseCsv(csvText);
  final header = rows.first;
  int col(String name) => header.indexOf(name);
  final cId = col('Text#'), cType = col('Type'), cTitle = col('Title'),
      cLang = col('Language'), cAuthors = col('Authors'),
      cShelves = col('Bookshelves'), cSubjects = col('Subjects');

  stdout.writeln('Finding books with real covers…');
  final realCovers = await _booksWithCovers(client);
  stdout.writeln('  ${realCovers.length} books have a scanned cover');

  stdout.writeln('Fetching popularity from Gutendex (best effort)…');
  final downloads = <int, int>{};
  for (var p = 1; p <= _popularPages; p++) {
    try {
      final body = await _get(client, 'https://gutendex.com/books/?page=$p',
          const Duration(seconds: 15));
      for (final b in (jsonDecode(body)['results'] as List)) {
        downloads[b['id'] as int] = b['download_count'] as int? ?? 0;
      }
    } catch (e) {
      stdout.writeln('  page $p skipped ($e)');
    }
  }
  // Keep numbers from the previous build for books this run couldn't reach,
  // so a bad day at Gutendex doesn't scramble the rankings.
  final previous = File.fromUri(Platform.script.resolve('../assets/catalog.json'));
  if (previous.existsSync()) {
    try {
      final old = jsonDecode(previous.readAsStringSync()) as Map<String, dynamic>;
      final dlIndex = old.containsKey('genres') ? 7 : 5;
      for (final b in old['books'] as List) {
        final row = b as List;
        final dl = row[dlIndex] as int;
        if (dl > 0) downloads.putIfAbsent(row[0] as int, () => dl);
      }
    } catch (e) {
      stdout.writeln('  could not read the previous catalogue ($e)');
    }
  }
  stdout.writeln('  popularity known for ${downloads.length} books');

  final books = <(double, List<Object>)>[];
  final genreCounts = List.filled(genres.length, 0);
  final themeCounts = List.filled(themes.length, 0);

  for (final r in rows.skip(1)) {
    if (r.length < header.length || r[cType] != 'Text') continue;
    final id = int.tryParse(r[cId]);
    if (id == null) continue;

    final title = r[cTitle].split('\n').first.trim();
    final shelves = [
      for (final s in r[cShelves].split(';'))
        if (s.trim().isNotEmpty) s.trim(),
    ];
    final cats = shelves.where((s) => s.startsWith('Category: ')).toList();
    final tags = [
      for (final t in [...shelves, ...r[cSubjects].split(';')])
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    ];
    final g = [for (var i = 0; i < genres.length; i++) if (genres[i].matches(tags)) i];
    final t = [for (var i = 0; i < themes.length; i++) if (themes[i].matches(tags)) i];
    for (final i in g) {
      genreCounts[i]++;
    }
    for (final i in t) {
      themeCounts[i]++;
    }
    final authors = _authors(r[cAuthors]);
    final firstAuthor = authors.split('|').first.split('~');
    final era = eraFor(
      firstAuthor.length > 1 ? int.tryParse(firstAuthor[1]) : null,
      firstAuthor.length > 2 ? int.tryParse(firstAuthor[2]) : null,
    );

    final dl = downloads[id];
    double score;
    if (dl != null) {
      score = 1e6 + dl;
    } else {
      score = 0;
      if (shelves.contains('Best Books Ever Listings')) score += 10;
      if (shelves.contains('Harvard Classics')) score += 6;
      if (shelves.contains('Category: Classics of Literature')) score += 4;
      score += shelves.where((s) => !s.startsWith('Category: ')).length * 2;
      score += cats.length;
      score += 1 - id / 200000; // older ebook numbers are usually better known
    }

    books.add((
      score,
      [
        id,
        title,
        authors,
        r[cLang].split(';').map((l) => l.trim()).where((l) => l.isNotEmpty).join(';'),
        g,
        t,
        era == null ? -1 : eras.indexWhere((e) => e.id == era),
        dl ?? 0,
        realCovers.contains(id) ? 1 : 0,
      ]
    ));
  }

  books.sort((a, b) => b.$1.compareTo(a.$1));
  final out = {
    'generated': DateTime.now().toUtc().toIso8601String().substring(0, 10),
    'genres': [for (final g in genres) g.id],
    'themes': [for (final t in themes) t.id],
    'eras': [for (final e in eras) e.id],
    'books': [for (final b in books) b.$2],
  };
  final file = File.fromUri(Platform.script.resolve('../assets/catalog.json'));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(jsonEncode(out));
  for (var i = 0; i < genres.length; i++) {
    stdout.writeln('  genre ${genres[i].id.padRight(12)} ${genreCounts[i]}');
  }
  for (var i = 0; i < themes.length; i++) {
    stdout.writeln('  theme ${themes[i].id.padRight(14)} ${themeCounts[i]}');
  }
  stdout.writeln('Wrote ${books.length} books '
      '(${(file.lengthSync() / 1048576).toStringAsFixed(1)} MB) to ${file.path}');
  client.close(force: true); // don't wait on timed-out requests
}

/// Ebook ids whose files include a scanned cover image.
Future<Set<int>> _booksWithCovers(HttpClient client) async {
  final out = <int>{};
  try {
    final req = await client.getUrl(Uri.parse(_imagesUrl));
    final res = await req.close();
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    await for (final line in res
        .transform(gzip.decoder)
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())) {
      final parts = line.split(',');
      if (parts.length < 3) continue;
      final id = int.tryParse(parts[0]);
      if (id == null) continue;
      if ('${parts[1]} ${parts[2]}'.toLowerCase().contains('cover')) out.add(id);
    }
  } catch (e) {
    stdout.writeln('  could not read cover data ($e): every book gets a designed cover');
  }
  return out;
}

final _authorDates = RegExp(
    r'^(.*?),\s*(\d{1,4})?\??\s*(BCE)?\s*-\s*(\d{1,4})?\??\s*(BCE)?\s*$');
final _role = RegExp(r'\s*\[([^\]]+)\]\s*$');

/// "Plato, 428? BCE-348? BCE; Jowett, Benjamin, 1817-1893 [Translator]"
///  -> "Plato~-428~-348"  (translators, illustrators… are dropped)
String _authors(String raw) {
  final all = <(String, String?)>[];
  for (var a in raw.split(';')) {
    a = a.trim();
    if (a.isEmpty) continue;
    final role = _role.firstMatch(a);
    a = a.replaceFirst(_role, '');
    all.add((a, role?.group(1)));
  }
  final main = all.where((a) => a.$2 == null || a.$2 == 'Author').toList();
  final use = main.isNotEmpty ? main : all.take(1).toList();
  return use.map((a) {
    final m = _authorDates.firstMatch(a.$1);
    if (m == null) return a.$1;
    final b = m.group(2), d = m.group(4);
    final bce = m.group(3) != null, dce = m.group(5) != null;
    final birth = b == null ? '' : '${bce ? '-' : ''}$b';
    final death = d == null ? '' : '${dce ? '-' : ''}$d';
    return '${m.group(1)}~$birth~$death';
  }).join('|');
}

Future<String> _get(HttpClient client, String url, Duration timeout) async {
  final req = await client.getUrl(Uri.parse(url)).timeout(timeout);
  final res = await req.close().timeout(timeout);
  if (res.statusCode != 200) {
    await res.drain<void>();
    throw HttpException('HTTP ${res.statusCode}');
  }
  return res
      .transform(const Utf8Decoder(allowMalformed: true))
      .join()
      .timeout(timeout);
}

/// Minimal RFC 4180 parser (quoted fields may contain commas and newlines).
List<List<String>> _parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      inQuotes = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}
