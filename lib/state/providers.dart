import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../data/catalog_api.dart';
import '../data/library_server.dart';
import '../data/local_catalog.dart';
import '../data/storage.dart';
import '../data/sync_data.dart';
import '../data/text_parser.dart';
import '../models/book.dart';
import '../models/library_entry.dart';
import '../ui/theme/app_theme.dart';
import '../ui/theme/backdrop.dart';

/// Overridden in main() once Hive has opened.
final storageProvider = Provider<Storage>(
  (ref) => throw UnimplementedError('storage not opened'),
);

final apiProvider = Provider<CatalogApi>((ref) => CatalogApi());

// ---- catalogue ------------------------------------------------------------

/// `facet` is "genre:mystery", "theme:love", "era:c19" or '' for any.
typedef CatalogQuery = ({String search, String facet, String language});

/// The bundled catalogue of public-domain books (loaded once).
final localCatalogProvider = FutureProvider<LocalCatalog>(
  (ref) => LocalCatalog.load(),
);

/// Number of books per "genre:x" / "theme:x" / "era:x" in the reader's language.
final facetCountsProvider = FutureProvider<Map<String, int>>((ref) async {
  final catalog = await ref.watch(localCatalogProvider.future);
  final lang = ref.watch(settingsProvider.select((s) => s.language));
  return catalog.facetCounts(language: lang);
});

/// Books the librarian has hidden for everyone (e.g. after a takedown
/// request). Empty when there's no server.
final hiddenBooksProvider = FutureProvider<Set<int>>((ref) async {
  ref.watch(settingsProvider.select((s) => s.serverUrl));
  try {
    return (await ref.watch(libraryServerProvider).hiddenIds()).toSet();
  } catch (_) {
    return const {};
  }
}, retry: (_, _) => null);

/// All books matching a query: matching uploads first (personal, then
/// shared), then the catalogue in popularity order. The plain "most
/// popular" list (no search, no facet) is catalogue-only, since uploads
/// have their own home-page rows. Hidden books are left out.
final catalogResultsProvider = FutureProvider.autoDispose
    .family<List<Book>, CatalogQuery>((ref, q) async {
      final catalog = await ref.watch(localCatalogProvider.future);
      final hidden = ref.watch(hiddenBooksProvider).value ?? const <int>{};
      final books = catalog
          .query(search: q.search, facet: q.facet, language: q.language)
          .where((b) => !hidden.contains(b.id));
      if (q.search.isEmpty && q.facet.isEmpty) return books.toList();
      final uploads =
          [
            ...ref.watch(personalUploadsProvider),
            ...ref.watch(sharedBooksProvider).value ?? const <Book>[],
          ].where(
            (b) =>
                !hidden.contains(b.id) &&
                LocalCatalog.matches(
                  b,
                  search: q.search,
                  facet: q.facet,
                  language: q.language,
                ),
          );
      return [...uploads, ...books];
    });

/// A single book's metadata: uploads, library, bundled catalogue, Gutendex.
final bookProvider = FutureProvider.autoDispose.family<Book, int>((
  ref,
  id,
) async {
  if (id < 0) {
    final personal = ref
        .watch(personalUploadsProvider)
        .where((b) => b.id == id);
    if (personal.isNotEmpty) return personal.first;
    throw const FormatException('This upload is no longer on this device.');
  }
  if (id >= firstSharedId) {
    final shared = (await ref.watch(sharedBooksProvider.future))
        .where((b) => b.id == id);
    if (shared.isNotEmpty) return shared.first;
  }
  final saved = ref.read(libraryProvider)[id];
  if (saved != null) return saved.book;
  if (id >= firstSharedId) {
    throw const FormatException('This book was removed from the library.');
  }
  final local = (await ref.watch(localCatalogProvider.future)).byId(id);
  if (local != null) return local;
  throw const FormatException('This book isn’t in the library.');
});

// ---- uploads ----------------------------------------------------------------

final libraryServerProvider = Provider<LibraryServer>((ref) => LibraryServer());

/// PDFs the admin uploaded to the server. Empty when there's no server or
/// it can't be reached (the rest of the app keeps working).
final sharedBooksProvider = FutureProvider<List<Book>>((ref) async {
  ref.watch(settingsProvider.select((s) => s.serverUrl));
  try {
    return await ref.watch(libraryServerProvider).listShared();
  } catch (_) {
    return const [];
  }
}, retry: (_, _) => null);

/// PDFs this reader added on this device.
final personalUploadsProvider =
    NotifierProvider<PersonalUploadsNotifier, List<Book>>(
      PersonalUploadsNotifier.new,
    );

class PersonalUploadsNotifier extends Notifier<List<Book>> {
  Storage get _storage => ref.read(storageProvider);

  @override
  List<Book> build() =>
      _storage.personalUploads()..sort((a, b) => a.id.compareTo(b.id)); // newest (most negative) first

  Future<Book> add(Uint8List pdf, UploadDetails d) async {
    final book = Book.uploaded(
      id: -DateTime.now().millisecondsSinceEpoch,
      title: d.title,
      author: d.author,
      description: d.description,
      genres: d.genres,
      themes: d.themes,
      language: d.language,
      origin: d.origin,
      licence: d.licence,
      source: BookSource.personal,
    );
    await _storage.putPersonalUpload(book, pdf);
    state = [book, ...state];
    return book;
  }

  Future<void> edit(Book old, UploadDetails d) async {
    final book = Book.uploaded(
      id: old.id,
      title: d.title,
      author: d.author,
      description: d.description,
      genres: d.genres,
      themes: d.themes,
      language: d.language,
      origin: d.origin,
      licence: d.licence,
      source: BookSource.personal,
    );
    await _storage.putPersonalUpload(book);
    state = [for (final b in state) b.id == book.id ? book : b];
    ref.read(libraryProvider.notifier).refreshBook(book);
  }

  Future<void> delete(int id) async {
    await _storage.deletePersonalUpload(id);
    state = state.where((b) => b.id != id).toList();
    ref.read(libraryProvider.notifier).remove(id);
  }
}

/// The admin's sign-in token (kept on this device), or null when signed out.
final adminTokenProvider = NotifierProvider<AdminTokenNotifier, String?>(
  AdminTokenNotifier.new,
);

class AdminTokenNotifier extends Notifier<String?> {
  @override
  String? build() =>
      ref.read(storageProvider).setting('admin')['token'] as String?;

  Future<void> signIn(String password) async {
    final token = await ref.read(libraryServerProvider).login(password);
    await ref.read(storageProvider).putSetting('admin', {'token': token});
    state = token;
  }

  Future<void> signOut() async {
    await ref.read(storageProvider).putSetting('admin', {});
    state = null;
  }
}

/// Loads a PDF: personal uploads from the device; shared uploads from the
/// offline copy, else downloaded from the server (and then kept offline).
final pdfBytesProvider = FutureProvider.autoDispose.family<Uint8List, int>((
  ref,
  id,
) async {
  final storage = ref.watch(storageProvider);
  final saved = await storage.pdf(id);
  if (saved != null) return saved;
  if (id < 0) {
    throw const FormatException('This PDF is no longer on this device.');
  }
  final bytes = await ref.watch(libraryServerProvider).downloadPdf(id);
  await storage.putPdf(id, bytes);
  ref.invalidate(downloadsProvider);
  return bytes;
});

/// Extra details (summary, subjects) for catalogue books from the Gutendex
/// API. Optional: resolves to null if it's slow or down, and the page
/// simply omits them.
final bookExtrasProvider = FutureProvider.autoDispose.family<Book?, int>((
  ref,
  id,
) async {
  try {
    return await ref.watch(apiProvider).fetchBook(id);
  } catch (_) {
    return null;
  }
}, retry: (_, _) => null);

/// Downloads (or loads the saved copy of) a book and parses it.
final bookTextProvider = FutureProvider.autoDispose.family<ParsedBook, int>((
  ref,
  id,
) async {
  final storage = ref.watch(storageProvider);
  final saved = storage.text(id);
  final String cleaned;
  if (saved != null) {
    cleaned = saved;
  } else {
    final raw = await ref.watch(apiProvider).fetchText(id);
    cleaned = await compute(stripGutenbergBoilerplate, raw);
    await storage.putText(id, cleaned);
    ref.invalidate(downloadsProvider);
  }
  return compute(parseBook, cleaned);
});

final downloadsProvider = Provider<Set<int>>(
  (ref) => ref.watch(storageProvider).downloadedIds.toSet(),
);

// ---- library --------------------------------------------------------------

final libraryProvider =
    NotifierProvider<LibraryNotifier, Map<int, LibraryEntry>>(
      LibraryNotifier.new,
    );

class LibraryNotifier extends Notifier<Map<int, LibraryEntry>> {
  Storage get _storage => ref.read(storageProvider);

  @override
  Map<int, LibraryEntry> build() => _storage.loadLibrary();

  LibraryEntry _entryFor(Book book) =>
      state[book.id] ?? LibraryEntry(book: book, added: DateTime.now());

  void _put(LibraryEntry changed) {
    final e = changed.copyWith(updated: DateTime.now());
    state = {...state, e.book.id: e};
    _storage.putEntry(e);
  }

  void setShelf(Book book, Shelf shelf) =>
      _put(_entryFor(book).copyWith(shelf: shelf));

  void toggleFavorite(Book book) {
    final e = _entryFor(book);
    _put(e.copyWith(favorite: !e.favorite));
  }

  /// Called when the reader opens a book.
  void opened(Book book) {
    ref.read(readingDaysProvider.notifier).markToday();
    final e = _entryFor(book);
    _put(
      e.copyWith(
        lastOpened: DateTime.now(),
        shelf: e.shelf == Shelf.none || e.shelf == Shelf.wantToRead
            ? Shelf.reading
            : e.shelf,
      ),
    );
  }

  void saveProgress(int id, int paragraph, double progress) {
    final e = state[id];
    if (e == null) return;
    if (e.paragraph == paragraph) return;
    ref.read(readingDaysProvider.notifier).markToday();
    _put(
      e.copyWith(
        paragraph: paragraph,
        progress: progress,
        lastOpened: DateTime.now(),
      ),
    );
  }

  void addBookmark(int id, Bookmark b) {
    final e = state[id];
    if (e == null || e.bookmarks.any((x) => x.paragraph == b.paragraph)) return;
    _put(
      e.copyWith(
        bookmarks: [...e.bookmarks, b]
          ..sort((a, b) => a.paragraph.compareTo(b.paragraph)),
      ),
    );
  }

  void removeBookmark(int id, int paragraph) {
    final e = state[id];
    if (e == null) return;
    _put(
      e.copyWith(
        bookmarks: e.bookmarks.where((b) => b.paragraph != paragraph).toList(),
      ),
    );
  }

  void remove(int id) {
    if (id > 0) {
      _storage.updateSync({
        'removed': {
          ...?_storage.setting('sync')['removed'] as Map?,
          '$id': DateTime.now().toUtc().toIso8601String(),
        },
      });
    }
    state = {...state}..remove(id);
    _storage.deleteEntry(id);
  }

  /// Takes on the merged library after a sync. Books from personal uploads
  /// (negative ids) only exist on this device and are left alone.
  void replaceSynced(Map<int, LibraryEntry> synced) {
    final next = {
      for (final e in state.values)
        if (e.book.id < 0) e.book.id: e,
      ...synced,
    };
    var changed = false;
    for (final id in state.keys.where((id) => !next.containsKey(id))) {
      _storage.deleteEntry(id);
      changed = true;
    }
    for (final e in synced.values) {
      if (state[e.book.id]?.updated.isAtSameMomentAs(e.updated) ?? false) {
        continue;
      }
      _storage.putEntry(e);
      changed = true;
    }
    if (changed) state = next;
  }

  /// Removes a signed-out reader's books from this device.
  void clearSynced() => replaceSynced(const {});

  /// Updates the stored copy of a book's details (e.g. an edited upload).
  void refreshBook(Book book) {
    final e = state[book.id];
    if (e != null) _put(e.copyWith(book: book));
  }
}

/// The dates this reader has read something, for their reading streak.
final readingDaysProvider = NotifierProvider<ReadingDaysNotifier, Set<String>>(
  ReadingDaysNotifier.new,
);

class ReadingDaysNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => {
    for (final d
        in ref.read(storageProvider).setting('sync')['days'] as List? ??
            const [])
      '$d',
  };

  void markToday() {
    final today = dayKey(DateTime.now());
    if (!state.contains(today)) replace({...state, today});
  }

  void replace(Set<String> days) {
    state = days;
    ref.read(storageProvider).updateSync({'days': days.toList()});
  }
}

/// Books being read, most recently opened first.
final continueReadingProvider = Provider<List<LibraryEntry>>((ref) {
  final list =
      ref
          .watch(libraryProvider)
          .values
          .where((e) => e.shelf == Shelf.reading && e.lastOpened != null)
          .toList()
        ..sort((a, b) => b.lastOpened!.compareTo(a.lastOpened!));
  return list;
});

// ---- settings -------------------------------------------------------------

enum ReaderTheme {
  auto('Auto', null, null),
  light('Light', Color(0xFFFFFFFF), Color(0xFF1F1F1F)),
  sepia('Sepia', Color(0xFFF4ECD8), Color(0xFF5B4636)),
  dark('Dark', Color(0xFF121212), Color(0xFFDADADA)),
  black('Night', Color(0xFF000000), Color(0xFFB0B0B0));

  const ReaderTheme(this.label, this.background, this.foreground);
  final String label;
  final Color? background;
  final Color? foreground;
}

enum ReaderFont {
  literata('Literata', 'Serif'),
  merriweather('Merriweather', 'Classic'),
  inter('Inter', 'Sans'),
  atkinson('Atkinson Hyperlegible', 'Legible');

  const ReaderFont(this.family, this.label);
  final String family;
  final String label;
}

@immutable
class AppSettings {
  const AppSettings({
    this.appearance = Appearance.system,
    this.palette = AppPalette.ember,
    this.uiFont = UiFont.modern,
    this.textScale = 1.0,
    this.coverSize = CoverSize.medium,
    this.designedCoversOnly = false,
    this.pattern = PatternStrength.subtle,
    this.readerName = '',
    this.favouriteGenres = const [],
    this.language = 'en',
    this.readerTheme = ReaderTheme.auto,
    this.font = ReaderFont.literata,
    this.fontSize = 19,
    this.lineHeight = 1.6,
    this.justify = false,
    this.serverUrl = '',
  });

  // ---- appearance (whole app) ----
  final Appearance appearance;
  final AppPalette palette;
  final UiFont uiFont;

  /// Multiplies every text size in the app (0.85 – 1.3).
  final double textScale;
  final CoverSize coverSize;

  /// Draw every catalogue cover instead of showing original scans (some
  /// scans carry credits from the volunteers who digitised the book).
  final bool designedCoversOnly;

  /// Themed background pattern (ferns, waves…).
  final PatternStrength pattern;

  // ---- personal ----
  /// Used in the home page greeting; empty = no name.
  final String readerName;

  /// Genre ids shown first on the home page.
  final List<String> favouriteGenres;

  /// ISO 639-1 code for the catalogue filter; '' = all languages.
  final String language;

  // ---- reader ----
  final ReaderTheme readerTheme;
  final ReaderFont font;
  final double fontSize;
  final double lineHeight;
  final bool justify;

  /// Libris server address for the shared PDF library ('' = default).
  final String serverUrl;

  AppSettings copyWith({
    Appearance? appearance,
    AppPalette? palette,
    UiFont? uiFont,
    double? textScale,
    CoverSize? coverSize,
    bool? designedCoversOnly,
    PatternStrength? pattern,
    String? readerName,
    List<String>? favouriteGenres,
    String? language,
    ReaderTheme? readerTheme,
    ReaderFont? font,
    double? fontSize,
    double? lineHeight,
    bool? justify,
    String? serverUrl,
  }) => AppSettings(
    appearance: appearance ?? this.appearance,
    palette: palette ?? this.palette,
    uiFont: uiFont ?? this.uiFont,
    textScale: textScale ?? this.textScale,
    coverSize: coverSize ?? this.coverSize,
    designedCoversOnly: designedCoversOnly ?? this.designedCoversOnly,
    pattern: pattern ?? this.pattern,
    readerName: readerName ?? this.readerName,
    favouriteGenres: favouriteGenres ?? this.favouriteGenres,
    language: language ?? this.language,
    readerTheme: readerTheme ?? this.readerTheme,
    font: font ?? this.font,
    fontSize: fontSize ?? this.fontSize,
    lineHeight: lineHeight ?? this.lineHeight,
    justify: justify ?? this.justify,
    serverUrl: serverUrl ?? this.serverUrl,
  );

  Map<String, dynamic> toJson() => {
    'appearance': appearance.name,
    'palette': palette.name,
    'uiFont': uiFont.name,
    'textScale': textScale,
    'coverSize': coverSize.name,
    'designedCoversOnly': designedCoversOnly,
    'pattern': pattern.name,
    'readerName': readerName,
    'favouriteGenres': favouriteGenres,
    'language': language,
    'readerTheme': readerTheme.name,
    'font': font.name,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'justify': justify,
    'serverUrl': serverUrl,
  };

  /// What follows the reader to other devices: everything but the server
  /// address, which depends on the device.
  Map<String, dynamic> toSyncJson() => toJson()..remove('serverUrl');

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    // Older versions stored a plain themeMode.
    final legacyMode = switch (j['themeMode']) {
      'light' => Appearance.light,
      'dark' => Appearance.dark,
      _ => null,
    };
    return AppSettings(
      appearance:
          Appearance.values.asNameMap()[j['appearance']] ??
          legacyMode ??
          d.appearance,
      palette: AppPalette.values.asNameMap()[j['palette']] ?? d.palette,
      uiFont: UiFont.values.asNameMap()[j['uiFont']] ?? d.uiFont,
      textScale: (j['textScale'] as num?)?.toDouble() ?? d.textScale,
      coverSize: CoverSize.values.asNameMap()[j['coverSize']] ?? d.coverSize,
      designedCoversOnly:
          j['designedCoversOnly'] as bool? ?? d.designedCoversOnly,
      pattern: PatternStrength.values.asNameMap()[j['pattern']] ?? d.pattern,
      readerName: j['readerName'] as String? ?? d.readerName,
      favouriteGenres: [
        for (final g in (j['favouriteGenres'] as List? ?? const [])) '$g',
      ],
      language: j['language'] as String? ?? d.language,
      readerTheme:
          ReaderTheme.values.asNameMap()[j['readerTheme']] ?? d.readerTheme,
      font: ReaderFont.values.asNameMap()[j['font']] ?? d.font,
      fontSize: (j['fontSize'] as num?)?.toDouble() ?? d.fontSize,
      lineHeight: (j['lineHeight'] as num?)?.toDouble() ?? d.lineHeight,
      justify: j['justify'] as bool? ?? d.justify,
      serverUrl: j['serverUrl'] as String? ?? d.serverUrl,
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final s = AppSettings.fromJson(ref.read(storageProvider).setting('app'));
    AppConfig.serverOverride = s.serverUrl;
    return s;
  }

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    AppConfig.serverOverride = state.serverUrl;
    ref.read(storageProvider).putSetting('app', state.toJson());
    ref.read(storageProvider).updateSync({
      'settingsUpdated': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Preferences saved from another device.
  void applySynced(Map<String, dynamic> json, DateTime? updated) {
    state = AppSettings.fromJson({...json, 'serverUrl': state.serverUrl});
    ref.read(storageProvider).putSetting('app', state.toJson());
    ref.read(storageProvider).updateSync({
      'settingsUpdated': updated?.toUtc().toIso8601String(),
    });
  }
}

const languages = {
  '': 'All languages',
  'en': 'English',
  'fr': 'French',
  'de': 'German',
  'es': 'Spanish',
  'it': 'Italian',
  'pt': 'Portuguese',
  'nl': 'Dutch',
  'fi': 'Finnish',
  'la': 'Latin',
  'zh': 'Chinese',
};
