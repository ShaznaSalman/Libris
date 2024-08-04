import 'book.dart';

enum Shelf {
  none('Not on a shelf'),
  wantToRead('Want to read'),
  reading('Reading'),
  finished('Finished');

  const Shelf(this.label);
  final String label;
}

class Bookmark {
  const Bookmark({
    required this.paragraph,
    required this.snippet,
    required this.created,
  });

  final int paragraph;
  final String snippet;
  final DateTime created;

  factory Bookmark.fromJson(Map<String, dynamic> j) => Bookmark(
    paragraph: j['paragraph'] as int,
    snippet: j['snippet'] as String,
    created: DateTime.parse(j['created'] as String),
  );

  Map<String, dynamic> toJson() => {
    'paragraph': paragraph,
    'snippet': snippet,
    'created': created.toIso8601String(),
  };
}

/// A book the reader has interacted with: shelved, favourited or opened.
class LibraryEntry {
  const LibraryEntry({
    required this.book,
    required this.added,
    this.shelf = Shelf.none,
    this.favorite = false,
    this.paragraph = 0,
    this.progress = 0,
    this.lastOpened,
    this.bookmarks = const [],
    this._updated,
  });

  final Book book;
  final DateTime added;
  final Shelf shelf;
  final bool favorite;

  /// Index of the first visible paragraph when the reader was last closed.
  final int paragraph;

  /// 0.0 – 1.0
  final double progress;
  final DateTime? lastOpened;
  final List<Bookmark> bookmarks;
  final DateTime? _updated;

  /// When anything here last changed (decides which device's copy wins).
  DateTime get updated => _updated ?? lastOpened ?? added;

  LibraryEntry copyWith({
    Book? book,
    Shelf? shelf,
    bool? favorite,
    int? paragraph,
    double? progress,
    DateTime? lastOpened,
    List<Bookmark>? bookmarks,
    DateTime? updated,
  }) => LibraryEntry(
    book: book ?? this.book,
    added: added,
    shelf: shelf ?? this.shelf,
    favorite: favorite ?? this.favorite,
    paragraph: paragraph ?? this.paragraph,
    progress: progress ?? this.progress,
    lastOpened: lastOpened ?? this.lastOpened,
    bookmarks: bookmarks ?? this.bookmarks,
    updated: updated ?? _updated,
  );

  factory LibraryEntry.fromJson(Map<String, dynamic> j) => LibraryEntry(
    book: Book.fromJson((j['book'] as Map).cast<String, dynamic>()),
    added: DateTime.parse(j['added'] as String),
    shelf: Shelf.values.asNameMap()[j['shelf']] ?? Shelf.none,
    favorite: j['favorite'] as bool? ?? false,
    paragraph: j['paragraph'] as int? ?? 0,
    progress: (j['progress'] as num?)?.toDouble() ?? 0,
    lastOpened: j['lastOpened'] == null
        ? null
        : DateTime.parse(j['lastOpened'] as String),
    bookmarks: [
      for (final b in (j['bookmarks'] as List? ?? const []))
        Bookmark.fromJson((b as Map).cast<String, dynamic>()),
    ],
    updated: DateTime.tryParse('${j['updated']}'),
  );

  Map<String, dynamic> toJson() => {
    'book': book.toJson(),
    'added': added.toUtc().toIso8601String(),
    'shelf': shelf.name,
    'favorite': favorite,
    'paragraph': paragraph,
    'progress': progress,
    'lastOpened': lastOpened?.toUtc().toIso8601String(),
    'updated': updated.toUtc().toIso8601String(),
    'bookmarks': [for (final b in bookmarks) b.toJson()],
  };
}
