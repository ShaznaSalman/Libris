/// Where a book comes from.
enum BookSource {
  /// The bundled public-domain catalogue (plain text).
  catalog,

  /// A PDF the librarian uploaded to the server, visible to everyone.
  shared,

  /// A PDF a reader added on their own device, visible only to them.
  personal,
}

/// Id ranges keep every book's id unique without a central registry:
/// catalogue books are < 10,000,000, shared uploads start at 10,000,000
/// (assigned by the server), personal uploads are negative.
const firstSharedId = 10000000;

/// Licence choices offered when uploading. Free text is also accepted.
const licenceOptions = [
  'Public domain',
  'CC0 (no rights reserved)',
  'CC BY 4.0',
  'CC BY-SA 4.0',
  'CC BY-NC 4.0',
  'CC BY-ND 4.0',
  'My own work',
  'Shared with the copyright holder’s permission',
];

class Book {
  const Book({
    required this.id,
    required this.title,
    this.authors = const [],
    this.summaries = const [],
    this.subjects = const [],
    this.languages = const [],
    this.genres = const [],
    this.themes = const [],
    this.era,
    this.downloadCount = 0,
    this.hasCover = false,
    this.source = BookSource.catalog,
    this.isPdf = false,
    this.description,
    this.origin,
    this.licence,
  });

  final int id;
  final String title;
  final List<Author> authors;
  final List<String> summaries;
  final List<String> subjects;
  final List<String> languages;

  /// Ids from lib/data/taxonomy_rules.dart.
  final List<String> genres;
  final List<String> themes;
  final String? era;

  final int downloadCount;

  /// True when there's a real cover image to show; otherwise the app draws one.
  final bool hasCover;
  final BookSource source;
  final bool isPdf;

  /// Uploader-written description (uploaded books only).
  final String? description;

  /// Where the uploaded file came from (e.g. "Author's website").
  final String? origin;

  /// The licence or permission it's shared under.
  final String? licence;

  bool get isCatalog => source == BookSource.catalog;

  /// What readers see under "Rights".
  String get licenceLine => switch (source) {
    BookSource.catalog => 'Public domain in the United States',
    _ => (licence == null || licence!.isEmpty) ? 'Not specified' : licence!,
  };

  String get authorLine => authors.isEmpty
      ? 'Unknown author'
      : authors.map((a) => a.displayName).join(', ');

  /// Uploader's description, or the (auto-generated) catalogue summary.
  String? get summary {
    if (description != null && description!.isNotEmpty) return description;
    if (summaries.isEmpty) return null;
    return summaries.first
        .replaceAll('(This is an automatically generated summary.)', '')
        .trim();
  }

  Book copyWith({
    List<String>? summaries,
    List<String>? subjects,
    int? downloadCount,
  }) => Book(
    id: id,
    title: title,
    authors: authors,
    summaries: summaries ?? this.summaries,
    subjects: subjects ?? this.subjects,
    languages: languages,
    genres: genres,
    themes: themes,
    era: era,
    downloadCount: downloadCount ?? this.downloadCount,
    hasCover: hasCover,
    source: source,
    isPdf: isPdf,
    description: description,
    origin: origin,
    licence: licence,
  );

  /// A record from the Gutendex API (used only for summaries/subjects).
  factory Book.fromGutendex(Map<String, dynamic> j) => Book(
    id: j['id'] as int,
    title: (j['title'] as String? ?? 'Untitled').trim(),
    authors: [
      for (final a in (j['authors'] as List? ?? const []))
        Author.fromJson((a as Map).cast<String, dynamic>()),
    ],
    summaries: _strings(j['summaries']),
    subjects: _strings(j['subjects']),
    languages: _strings(j['languages']),
    downloadCount: j['download_count'] as int? ?? 0,
  );

  /// Our own storage format (also used for books saved to the library).
  factory Book.fromJson(Map<String, dynamic> j) => Book(
    id: j['id'] as int,
    title: j['title'] as String,
    authors: [
      for (final a in (j['authors'] as List? ?? const []))
        Author.fromJson((a as Map).cast<String, dynamic>()),
    ],
    summaries: _strings(j['summaries']),
    subjects: _strings(j['subjects']),
    languages: _strings(j['languages']),
    genres: _strings(j['genres']),
    themes: _strings(j['themes']),
    era: j['era'] as String?,
    downloadCount: j['downloadCount'] as int? ?? 0,
    hasCover: j['hasCover'] as bool? ?? false,
    source: BookSource.values.asNameMap()[j['source']] ?? BookSource.catalog,
    isPdf: j['isPdf'] as bool? ?? false,
    description: j['description'] as String?,
    origin: j['origin'] as String?,
    licence: j['licence'] as String?,
  );

  /// A record from the server's shared library (`GET /api/library`).
  factory Book.fromShared(Map<String, dynamic> j) => Book.uploaded(
    id: j['id'] as int,
    title: j['title'] as String? ?? 'Untitled',
    author: j['author'] as String? ?? '',
    description: j['description'] as String? ?? '',
    genres: _strings(j['genres']),
    themes: _strings(j['themes']),
    language: j['language'] as String? ?? 'en',
    origin: j['source'] as String? ?? '',
    licence: j['license'] as String? ?? '',
    hasCover: j['hasCover'] as bool? ?? false,
    source: BookSource.shared,
  );

  /// An uploaded PDF.
  factory Book.uploaded({
    required int id,
    required String title,
    required String author,
    required String description,
    required List<String> genres,
    required List<String> themes,
    required String language,
    required BookSource source,
    String origin = '',
    String licence = '',
    bool hasCover = false,
  }) => Book(
    id: id,
    title: title,
    authors: [if (author.trim().isNotEmpty) Author(name: author.trim())],
    description: description,
    genres: genres,
    themes: themes,
    languages: [if (language.isNotEmpty) language],
    hasCover: hasCover,
    source: source,
    isPdf: true,
    origin: origin,
    licence: licence,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'authors': [for (final a in authors) a.toJson()],
    'summaries': summaries,
    'subjects': subjects,
    'languages': languages,
    'genres': genres,
    'themes': themes,
    'era': era,
    'downloadCount': downloadCount,
    'hasCover': hasCover,
    'source': source.name,
    'isPdf': isPdf,
    'description': description,
    'origin': origin,
    'licence': licence,
  };

  static List<String> _strings(Object? v) => [
    for (final s in (v as List? ?? const [])) s.toString(),
  ];
}

class Author {
  const Author({required this.name, this.birthYear, this.deathYear});

  /// Catalogue names are stored as "Surname, Given".
  final String name;
  final int? birthYear;
  final int? deathYear;

  String get displayName {
    final parts = name.split(', ');
    if (parts.length == 2 && !parts[1].contains(RegExp(r'\d'))) {
      return '${parts[1]} ${parts[0]}';
    }
    return name;
  }

  String? get lifespan {
    if (birthYear == null && deathYear == null) return null;
    return '${_year(birthYear)}–${_year(deathYear)}';
  }

  static String _year(int? y) => y == null ? '?' : (y < 0 ? '${-y} BC' : '$y');

  factory Author.fromJson(Map<String, dynamic> j) => Author(
    name: j['name'] as String? ?? 'Unknown',
    birthYear: (j['birth_year'] ?? j['birthYear']) as int?,
    deathYear: (j['death_year'] ?? j['deathYear']) as int?,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'birthYear': birthYear,
    'deathYear': deathYear,
  };
}

/// One page of catalogue results.
class BookPage {
  const BookPage({required this.books, required this.count, this.next});
  final List<Book> books;
  final int count;
  final String? next;
}
