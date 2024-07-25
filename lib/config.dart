import 'package:flutter/foundation.dart';

/// Where book text, covers and uploaded PDFs come from.
///
/// Catalogue texts come from the Project Gutenberg mirrors, whose servers
/// don't send CORS headers, so the web build goes through the Libris server
/// in `server/` (which also serves the built web app). Mobile apps fetch
/// them directly, and only need the server for the shared library.
class AppConfig {
  static const catalogBase = 'https://gutendex.com/books/';

  /// Server address baked in at build time, e.g.
  /// `--dart-define=SERVER_URL=https://library.example.com/`. On the web it
  /// defaults to the site the app was loaded from.
  static const _builtInServer = String.fromEnvironment('SERVER_URL');

  /// Set from Settings ("Library server") — lets a phone point at a server
  /// without rebuilding. Empty = use the built-in default.
  static String serverOverride = '';

  /// Base URL of the Libris server ending in '/', or null when none is
  /// configured (mobile without a server: only Gutenberg + personal uploads).
  static String? get server {
    var s = serverOverride.trim().isNotEmpty
        ? serverOverride.trim()
        : _builtInServer;
    if (s.isEmpty) {
      if (!kIsWeb) return null;
      s = Uri.base.resolve('/').toString();
    }
    if (!s.contains('://')) s = 'http://$s';
    return s.endsWith('/') ? s : '$s/';
  }

  static String _api(String path) => '${server}api/$path';
  static Uri apiUri(String path) => Uri.parse(_api(path));

  static const _mirrors = [
    'https://gutenberg.pglaf.org',
    'https://www.gutenberg.org',
  ];

  static List<Uri> textUris(int id) => kIsWeb
      ? [Uri.parse(_api('book/$id'))]
      : [for (final m in _mirrors) Uri.parse('$m/cache/epub/$id/pg$id.txt')];

  static String gutenbergCoverUrl(int id) => kIsWeb
      ? _api('cover/$id')
      : '${_mirrors.first}/cache/epub/$id/pg$id.cover.medium.jpg';

  static String sharedCoverUrl(int id) => _api('library/$id/cover');
  static Uri sharedPdfUri(int id) => Uri.parse(_api('library/$id/file'));
  static Uri sharedListUri() => Uri.parse(_api('library'));
  static Uri adminUri(String path) => Uri.parse(_api('admin/$path'));

  static Uri gutenbergPage(int id) =>
      Uri.parse('https://www.gutenberg.org/ebooks/$id');
}
