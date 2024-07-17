import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/book.dart';

class CatalogException implements Exception {
  CatalogException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Talks to Gutendex (catalogue search) and Project Gutenberg (book text).
class CatalogApi {
  CatalogApi([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  Future<BookPage> fetchPage(Uri uri) async {
    final res = await _get(uri, timeout: const Duration(seconds: 15));
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    return BookPage(
      count: j['count'] as int? ?? 0,
      next: j['next'] as String?,
      books: [
        for (final b in (j['results'] as List? ?? const []))
          Book.fromGutendex((b as Map).cast<String, dynamic>()),
      ],
    );
  }

  Future<Book> fetchBook(int id) async {
    final page = await fetchPage(
      Uri.parse(AppConfig.catalogBase).replace(queryParameters: {'ids': '$id'}),
    );
    if (page.books.isEmpty) throw CatalogException('Book $id was not found.');
    return page.books.first;
  }

  /// Downloads the plain-text edition, trying each mirror in turn.
  Future<String> fetchText(int id) async {
    Object? lastError;
    for (final uri in AppConfig.textUris(id)) {
      try {
        final res = await _get(uri, timeout: const Duration(seconds: 45));
        return utf8.decode(res.bodyBytes, allowMalformed: true);
      } catch (e) {
        lastError = e;
      }
    }
    throw CatalogException(
      'Could not download this book. Check your connection and try again. ($lastError)',
    );
  }

  Future<http.Response> _get(
    Uri uri, {
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final http.Response res;
    try {
      res = await _client.get(uri).timeout(timeout);
    } catch (e) {
      throw CatalogException('Network error: $e');
    }
    if (res.statusCode != 200) {
      throw CatalogException('Server returned ${res.statusCode} for $uri');
    }
    return res;
  }
}
