import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_ce_flutter/hive_flutter.dart';

import '../models/book.dart';
import '../models/library_entry.dart';

/// Local persistence. Hive works the same on Android/iOS (files) and the web
/// (IndexedDB). Everything is saved here first; readers with a library card
/// also have it synced to the server (see state/account.dart).
class Storage {
  Storage._(
    this._library,
    this._texts,
    this._settings,
    this._pdfs,
    this._pdfSizes,
    this._uploads,
  );

  final Box<String> _library;
  final Box<String> _texts;
  final Box<String> _settings;

  /// PDF bytes: personal uploads (negative ids, the only copy) and cached
  /// copies of shared uploads. Lazy, so a PDF is only read when opened.
  final LazyBox<Uint8List> _pdfs;
  final Box<int> _pdfSizes;

  /// Personal uploads' metadata (Book JSON), keyed by id.
  final Box<String> _uploads;

  static Future<Storage> open() async {
    await Hive.initFlutter('libris');
    return Storage._(
      await Hive.openBox<String>('library'),
      await Hive.openBox<String>('texts'),
      await Hive.openBox<String>('settings'),
      await Hive.openLazyBox<Uint8List>('pdfs'),
      await Hive.openBox<int>('pdfSizes'),
      await Hive.openBox<String>('uploads'),
    );
  }

  // ---- library -----------------------------------------------------------

  Map<int, LibraryEntry> loadLibrary() {
    final out = <int, LibraryEntry>{};
    for (final key in _library.keys) {
      try {
        final e = LibraryEntry.fromJson(
          jsonDecode(_library.get(key)!) as Map<String, dynamic>,
        );
        out[e.book.id] = e;
      } catch (_) {
        // Skip a corrupt record rather than losing the whole library.
      }
    }
    return out;
  }

  Future<void> putEntry(LibraryEntry e) =>
      _library.put('${e.book.id}', jsonEncode(e.toJson()));

  Future<void> deleteEntry(int id) => _library.delete('$id');

  // ---- downloaded book text ---------------------------------------------

  String? text(int id) => _texts.get('$id');
  bool hasText(int id) => _texts.containsKey('$id');
  Future<void> putText(int id, String text) => _texts.put('$id', text);

  /// Removes the offline copy of a book (text or cached PDF). Personal
  /// uploads are only removed by [deletePersonalUpload].
  Future<void> deleteDownload(int id) async {
    await _texts.delete('$id');
    if (id > 0) await _deletePdf(id);
  }

  /// Books readable offline (personal uploads are always on the device and
  /// aren't listed here).
  Iterable<int> get downloadedIds => [
    ..._texts.keys.map((k) => int.parse('$k')),
    ..._pdfSizes.keys.map((k) => int.parse('$k')).where((id) => id > 0),
  ];

  int get downloadedBytes =>
      _texts.values.fold(0, (sum, t) => sum + t.length) +
      _pdfSizes
          .toMap()
          .entries
          .where((e) => int.parse('${e.key}') > 0)
          .fold(0, (sum, e) => sum + e.value);

  /// Clears offline copies but keeps personal uploads.
  Future<void> clearDownloads() async {
    await _texts.clear();
    for (final id in _pdfSizes.keys.map((k) => int.parse('$k')).toList()) {
      if (id > 0) await _deletePdf(id);
    }
  }

  // ---- PDFs ------------------------------------------------------------

  Future<Uint8List?> pdf(int id) => _pdfs.get('$id');

  Future<void> putPdf(int id, Uint8List bytes) async {
    await _pdfs.put('$id', bytes);
    await _pdfSizes.put('$id', bytes.length);
  }

  Future<void> _deletePdf(int id) async {
    await _pdfs.delete('$id');
    await _pdfSizes.delete('$id');
  }

  // ---- personal uploads --------------------------------------------------

  List<Book> personalUploads() => [
    for (final v in _uploads.values)
      Book.fromJson(jsonDecode(v) as Map<String, dynamic>),
  ];

  Future<void> putPersonalUpload(Book book, [Uint8List? pdf]) async {
    if (pdf != null) await putPdf(book.id, pdf);
    await _uploads.put('${book.id}', jsonEncode(book.toJson()));
  }

  Future<void> deletePersonalUpload(int id) async {
    await _uploads.delete('$id');
    await _deletePdf(id);
  }

  int get personalUploadBytes => _pdfSizes
      .toMap()
      .entries
      .where((e) => int.parse('${e.key}') < 0)
      .fold(0, (sum, e) => sum + e.value);

  // ---- settings ---------------------------------------------------------

  Map<String, dynamic> setting(String key) {
    final v = _settings.get(key);
    return v == null ? {} : jsonDecode(v) as Map<String, dynamic>;
  }

  /// Changes some of the sync bookkeeping (owner, removed books, dates).
  Future<void> updateSync(Map<String, dynamic> changes) =>
      putSetting('sync', {...setting('sync'), ...changes});

  Future<void> putSetting(String key, Map<String, dynamic> value) =>
      _settings.put(key, jsonEncode(value));
}
