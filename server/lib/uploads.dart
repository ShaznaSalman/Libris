// The librarian's side of the library: shared PDF uploads, reader reports,
// and books hidden from the catalogue (e.g. after a takedown request).
//
// Storage is plain files, so there's nothing extra to install:
//   <dataDir>/books.json        metadata for every uploaded book
//   <dataDir>/files/<id>.pdf    the PDFs
//   <dataDir>/covers/<id>.jpg   optional cover images
//   <dataDir>/reports.json      problems readers reported
//   <dataDir>/hidden.json       books hidden from every reader
//
// Public routes:
//   GET  /api/library                 list of uploaded books (JSON)
//   GET  /api/library/<id>/file       the PDF
//   GET  /api/library/<id>/cover      the cover image
//   GET  /api/hidden                  ids of hidden books
//   POST /api/reports                 {bookId, bookTitle, reason, details, contact}
// Admin routes (need "Authorization: Bearer <token>"):
//   POST   /api/admin/login           {"password": "..."} -> {"token": "..."}
//   POST   /api/admin/books           multipart: file, cover?, title, author, description,
//                                     genres, themes (comma-separated ids), language, source, license
//   PUT    /api/admin/books/<id>      JSON metadata changes
//   DELETE /api/admin/books/<id>
//   GET    /api/admin/reports         every report
//   PUT    /api/admin/reports/<id>    {"status": "open" | "resolved"}
//   DELETE /api/admin/reports/<id>
//   GET    /api/admin/hidden          hidden books with reasons
//   PUT    /api/admin/hidden/<bookId> {"title": ..., "reason": ...}  hide a book
//   DELETE /api/admin/hidden/<bookId> show it again

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';

/// Uploaded book ids start here so they can never clash with Project
/// Gutenberg ebook numbers (currently below 80,000).
const firstUploadId = 10000000;
const maxPdfBytes = 150 * 1024 * 1024;
const maxCoverBytes = 5 * 1024 * 1024;

class UploadsApi {
  UploadsApi({required this.dataDir, required this.adminPassword, required this.cors}) {
    Directory('${dataDir.path}/files').createSync(recursive: true);
    Directory('${dataDir.path}/covers').createSync(recursive: true);
    if (_index.existsSync()) {
      for (final b in jsonDecode(_index.readAsStringSync()) as List) {
        final m = (b as Map).cast<String, dynamic>();
        _books[m['id'] as int] = m;
      }
    }
    if (_reportsFile.existsSync()) {
      for (final r in jsonDecode(_reportsFile.readAsStringSync()) as List) {
        final m = (r as Map).cast<String, dynamic>();
        _reports[m['id'] as int] = m;
      }
    }
    if (_hiddenFile.existsSync()) {
      for (final h in jsonDecode(_hiddenFile.readAsStringSync()) as List) {
        final m = (h as Map).cast<String, dynamic>();
        _hidden[m['bookId'] as int] = m;
      }
    }
  }

  final Directory dataDir;

  /// Null disables every admin route (set ADMIN_PASSWORD to enable them).
  final String? adminPassword;
  final Map<String, String> cors;

  final _books = <int, Map<String, dynamic>>{};
  final _reports = <int, Map<String, dynamic>>{};
  final _hidden = <int, Map<String, dynamic>>{};
  final _reportTimes = <String, List<DateTime>>{}; // ip -> recent reports
  final _tokens = <String, DateTime>{}; // token -> expiry
  final _failures = <String, (int, DateTime)>{}; // ip -> (count, last)
  final _random = Random.secure();

  File get _index => File('${dataDir.path}/books.json');
  File get _reportsFile => File('${dataDir.path}/reports.json');
  File get _hiddenFile => File('${dataDir.path}/hidden.json');
  File _pdf(int id) => File('${dataDir.path}/files/$id.pdf');
  File _cover(int id) => File('${dataDir.path}/covers/$id.jpg');

  static final _public = RegExp(r'^api/library(?:/(\d+)/(file|cover))?$');
  static final _admin =
      RegExp(r'^api/admin/(login|books|reports|hidden)(?:/(\d+))?$');

  /// Returns null when the request isn't for this API.
  Future<Response?> handle(Request req) async {
    final path = req.url.path;
    if (req.method == 'OPTIONS' &&
        (path.startsWith('api/library') ||
            path.startsWith('api/admin') ||
            path == 'api/reports' ||
            path == 'api/hidden')) {
      return Response.ok(null, headers: cors);
    }
    if (path == 'api/hidden' && req.method == 'GET') {
      return _json([..._hidden.keys]);
    }
    if (path == 'api/reports' && req.method == 'POST') return _report(req);

    final pub = _public.firstMatch(path);
    if (pub != null && req.method == 'GET') {
      if (pub.group(1) == null) return _json(_list());
      final id = int.parse(pub.group(1)!);
      if (!_books.containsKey(id)) return _notFound();
      final file = pub.group(2) == 'file' ? _pdf(id) : _cover(id);
      if (!file.existsSync()) return _notFound();
      return Response.ok(file.openRead(), headers: {
        ...cors,
        'Content-Type': pub.group(2) == 'file' ? 'application/pdf' : 'image/jpeg',
        'Content-Length': '${file.lengthSync()}',
        'Cache-Control': 'public, max-age=86400',
      });
    }

    final adm = _admin.firstMatch(path);
    if (adm == null) return null;
    if (adminPassword == null || adminPassword!.isEmpty) {
      return _json({'error': 'Uploads are disabled: start the server with ADMIN_PASSWORD set.'}, 503);
    }
    if (adm.group(1) == 'login' && req.method == 'POST') return _login(req);
    if (!_authorised(req)) return _json({'error': 'Please sign in again.'}, 401);

    final id = adm.group(2) == null ? null : int.parse(adm.group(2)!);
    switch ((adm.group(1), req.method, id == null)) {
      case ('books', 'POST', true):
        return _create(req);
      case ('books', 'PUT', false):
        return _update(id!, req);
      case ('books', 'DELETE', false):
        return _delete(id!);
      case ('reports', 'GET', true):
        return _json(_reports.values.toList()
          ..sort((a, b) => (b['created'] as String).compareTo(a['created'] as String)));
      case ('reports', 'PUT', false):
        return _setReportStatus(id!, req);
      case ('reports', 'DELETE', false):
        if (_reports.remove(id) == null) return _notFound();
        await _saveJson(_reportsFile, _reports.values.toList());
        return _json({'deleted': id});
      case ('hidden', 'GET', true):
        return _json(_hidden.values.toList());
      case ('hidden', 'PUT', false):
        return _hide(id!, req);
      case ('hidden', 'DELETE', false):
        if (_hidden.remove(id) == null) return _notFound();
        await _saveJson(_hiddenFile, _hidden.values.toList());
        return _json({'shown': id});
    }
    return _json({'error': 'Not supported'}, 405);
  }

  // ---- auth ---------------------------------------------------------------

  Future<Response> _login(Request req) async {
    final ip = _ip(req);
    final (fails, last) = _failures[ip] ?? (0, DateTime(2000));
    if (fails >= 5 && DateTime.now().difference(last) < const Duration(minutes: 5)) {
      return _json({'error': 'Too many attempts. Try again in a few minutes.'}, 429);
    }
    String? password;
    try {
      password = (jsonDecode(await req.readAsString()) as Map)['password'] as String?;
    } catch (_) {}
    if (password == null || !_constantTimeEquals(password, adminPassword!)) {
      _failures[ip] = (fails + 1, DateTime.now());
      return _json({'error': 'Wrong password.'}, 401);
    }
    _failures.remove(ip);
    final token = base64Url.encode(List.generate(32, (_) => _random.nextInt(256)));
    _tokens[token] = DateTime.now().add(const Duration(days: 7));
    return _json({'token': token});
  }

  /// Whether [req] carries a valid librarian token (used by other APIs).
  bool isAdmin(Request req) => _authorised(req);

  bool _authorised(Request req) {
    final h = req.headers['authorization'] ?? '';
    if (!h.startsWith('Bearer ')) return false;
    final expiry = _tokens[h.substring(7)];
    if (expiry == null) return false;
    if (expiry.isBefore(DateTime.now())) {
      _tokens.remove(h.substring(7));
      return false;
    }
    return true;
  }

  static bool _constantTimeEquals(String a, String b) {
    final x = utf8.encode(a), y = utf8.encode(b);
    var diff = x.length ^ y.length;
    for (var i = 0; i < x.length; i++) {
      diff |= x[i] ^ (i < y.length ? y[i] : 0);
    }
    return diff == 0;
  }

  // ---- create / update / delete ---------------------------------------------

  Future<Response> _create(Request req) async {
    final type = req.headers['content-type'] ?? '';
    final boundary = RegExp(r'boundary=("?)([^";]+)\1').firstMatch(type)?.group(2);
    if (!type.startsWith('multipart/form-data') || boundary == null) {
      return _json({'error': 'Expected a multipart form upload.'}, 400);
    }

    final fields = <String, String>{};
    List<int>? pdf, cover;
    await for (final part in MimeMultipartTransformer(boundary).bind(req.read())) {
      final disposition = part.headers['content-disposition'] ?? '';
      final name = RegExp(r'name="([^"]*)"').firstMatch(disposition)?.group(1);
      final limit = name == 'file' ? maxPdfBytes : name == 'cover' ? maxCoverBytes : 20000;
      final bytes = <int>[];
      await for (final chunk in part) {
        bytes.addAll(chunk);
        if (bytes.length > limit) {
          return _json({'error': name == 'file' ? 'PDF is larger than 150 MB.' : 'Field "$name" is too large.'}, 413);
        }
      }
      if (name == 'file') {
        pdf = bytes;
      } else if (name == 'cover') {
        cover = bytes;
      } else if (name != null) {
        fields[name] = utf8.decode(bytes, allowMalformed: true).trim();
      }
    }

    if (pdf == null || pdf.length < 5 || utf8.decode(pdf.sublist(0, 5), allowMalformed: true) != '%PDF-') {
      return _json({'error': 'That file is not a PDF.'}, 400);
    }
    if (cover != null && cover.isNotEmpty && !_isImage(cover)) {
      return _json({'error': 'The cover must be a JPEG or PNG image.'}, 400);
    }
    final title = fields['title'] ?? '';
    if (title.isEmpty) return _json({'error': 'A title is required.'}, 400);

    final id = _books.isEmpty ? firstUploadId : _books.keys.reduce(max) + 1;
    await _pdf(id).writeAsBytes(pdf, flush: true);
    final hasCover = cover != null && cover.isNotEmpty;
    if (hasCover) await _cover(id).writeAsBytes(cover, flush: true);

    _books[id] = {
      'id': id,
      'title': title,
      'author': fields['author'] ?? '',
      'description': fields['description'] ?? '',
      'category': fields['category'] ?? '',
      'genres': _ids(fields['genres']),
      'themes': _ids(fields['themes']),
      'language': fields['language'] ?? 'en',
      'source': fields['source'] ?? '',
      'license': fields['license'] ?? '',
      'hasCover': hasCover,
      'size': pdf.length,
      'added': DateTime.now().toUtc().toIso8601String(),
    };
    await _save();
    return _json(_books[id], 201);
  }

  Future<Response> _update(int id, Request req) async {
    final book = _books[id];
    if (book == null) return _notFound();
    final Map changes;
    try {
      changes = jsonDecode(await req.readAsString()) as Map;
    } catch (_) {
      return _json({'error': 'Invalid JSON.'}, 400);
    }
    for (final key in ['title', 'author', 'description', 'category', 'language', 'source', 'license']) {
      final v = changes[key];
      if (v is String && v.length <= 20000) book[key] = v.trim();
    }
    for (final key in ['genres', 'themes']) {
      final v = changes[key];
      if (v is List) book[key] = _ids(v.join(','));
      if (v is String) book[key] = _ids(v);
    }
    if ((book['title'] as String).isEmpty) return _json({'error': 'A title is required.'}, 400);
    await _save();
    return _json(book);
  }

  Future<Response> _delete(int id) async {
    if (_books.remove(id) == null) return _notFound();
    for (final f in [_pdf(id), _cover(id)]) {
      if (f.existsSync()) await f.delete();
    }
    await _save();
    return _json({'deleted': id});
  }

  // ---- reports & hidden books -------------------------------------------------

  static const _reasons = {'copyright', 'wrong_info', 'broken', 'offensive', 'other'};

  Future<Response> _report(Request req) async {
    final ip = _ip(req);
    final now = DateTime.now();
    final recent = (_reportTimes[ip] ?? [])
      ..removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (recent.length >= 10) {
      return _json({'error': 'Too many reports. Please try again later.'}, 429);
    }
    final Map body;
    try {
      final raw = await req.readAsString();
      if (raw.length > 20000) return _json({'error': 'Report is too long.'}, 413);
      body = jsonDecode(raw) as Map;
    } catch (_) {
      return _json({'error': 'Invalid JSON.'}, 400);
    }
    final bookId = body['bookId'];
    final reason = body['reason'];
    if (bookId is! int || reason is! String || !_reasons.contains(reason)) {
      return _json({'error': 'bookId and a valid reason are required.'}, 400);
    }
    String text(String key, int limit) {
      final v = body[key];
      return v is String ? (v.length > limit ? v.substring(0, limit) : v).trim() : '';
    }

    final id = _reports.isEmpty ? 1 : _reports.keys.reduce(max) + 1;
    _reports[id] = {
      'id': id,
      'bookId': bookId,
      'bookTitle': text('bookTitle', 300),
      'reason': reason,
      'details': text('details', 4000),
      'contact': text('contact', 200),
      'status': 'open',
      'created': now.toUtc().toIso8601String(),
    };
    _reportTimes[ip] = recent..add(now);
    await _saveJson(_reportsFile, _reports.values.toList());
    return _json({'id': id}, 201);
  }

  Future<Response> _setReportStatus(int id, Request req) async {
    final report = _reports[id];
    if (report == null) return _notFound();
    try {
      final status = (jsonDecode(await req.readAsString()) as Map)['status'];
      if (status != 'open' && status != 'resolved') throw const FormatException();
      report['status'] = status;
    } catch (_) {
      return _json({'error': 'status must be "open" or "resolved".'}, 400);
    }
    await _saveJson(_reportsFile, _reports.values.toList());
    return _json(report);
  }

  Future<Response> _hide(int bookId, Request req) async {
    Map body = const {};
    try {
      final raw = await req.readAsString();
      if (raw.isNotEmpty) body = jsonDecode(raw) as Map;
    } catch (_) {
      return _json({'error': 'Invalid JSON.'}, 400);
    }
    String text(String key) {
      final v = body[key];
      return v is String ? (v.length > 2000 ? v.substring(0, 2000) : v).trim() : '';
    }

    _hidden[bookId] = {
      'bookId': bookId,
      'title': text('title'),
      'reason': text('reason'),
      'hidden': DateTime.now().toUtc().toIso8601String(),
    };
    await _saveJson(_hiddenFile, _hidden.values.toList());
    return _json(_hidden[bookId]);
  }

  // ---- helpers --------------------------------------------------------------

  static final _idPattern = RegExp(r'^[a-z_0-9]{1,40}$');

  /// "mystery, crime" -> ["mystery", "crime"] (anything else dropped).
  static List<String> _ids(String? raw) => [
        for (final p in (raw ?? '').split(','))
          if (_idPattern.hasMatch(p.trim())) p.trim(),
      ].take(12).toList();

  static String _ip(Request req) =>
      (req.context['shelf.io.connection_info'] as HttpConnectionInfo?)
          ?.remoteAddress
          .address ??
      '?';

  static Future<void> _saveJson(File file, Object data) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(file.path);
  }

  List<Map<String, dynamic>> _list() =>
      _books.values.toList()..sort((a, b) => (b['added'] as String).compareTo(a['added'] as String));

  Future<void> _save() => _saveJson(_index, _list());

  static bool _isImage(List<int> b) =>
      (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8) || // JPEG
      (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47); // PNG

  Response _json(Object? body, [int status = 200]) => Response(status,
      body: jsonEncode(body),
      headers: {...cors, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store'});

  Response _notFound() => _json({'error': 'Not found'}, 404);
}
