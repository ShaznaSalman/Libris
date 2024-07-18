import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/book.dart';
import '../models/reader_profile.dart';

class ServerException implements Exception {
  ServerException(this.message, {this.unauthorised = false});
  final String message;
  final bool unauthorised;
  @override
  String toString() => message;
}

/// Metadata typed into the upload / edit form.
class UploadDetails {
  const UploadDetails({
    required this.title,
    this.author = '',
    this.description = '',
    this.genres = const [],
    this.themes = const [],
    this.language = 'en',
    this.origin = '',
    this.licence = '',
  });

  final String title;
  final String author;
  final String description;
  final List<String> genres;
  final List<String> themes;
  final String language;

  /// Where the file came from.
  final String origin;
  final String licence;

  Map<String, Object> toJson() => {
    'title': title,
    'author': author,
    'description': description,
    'genres': genres,
    'themes': themes,
    'language': language,
    'source': origin,
    'license': licence,
  };

  Map<String, String> toFields() => {
    for (final MapEntry(:key, :value) in toJson().entries)
      key: value is List ? value.join(',') : '$value',
  };
}

/// Why a reader is reporting a book.
enum ReportReason {
  copyright('copyright', 'Copyright or ownership concern'),
  wrongInfo('wrong_info', 'Wrong title, author or details'),
  broken('broken', 'File is broken or unreadable'),
  offensive('offensive', 'Harmful or offensive content'),
  other('other', 'Something else');

  const ReportReason(this.id, this.label);
  final String id;
  final String label;

  static ReportReason fromId(String id) =>
      values.firstWhere((r) => r.id == id, orElse: () => other);
}

class BookReport {
  const BookReport({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    required this.reason,
    required this.details,
    required this.contact,
    required this.resolved,
    required this.created,
  });

  final int id;
  final int bookId;
  final String bookTitle;
  final ReportReason reason;
  final String details;
  final String contact;
  final bool resolved;
  final DateTime created;

  factory BookReport.fromJson(Map<String, dynamic> j) => BookReport(
    id: j['id'] as int,
    bookId: j['bookId'] as int,
    bookTitle: j['bookTitle'] as String? ?? '',
    reason: ReportReason.fromId(j['reason'] as String? ?? 'other'),
    details: j['details'] as String? ?? '',
    contact: j['contact'] as String? ?? '',
    resolved: j['status'] == 'resolved',
    created:
        DateTime.tryParse(j['created'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
  );
}

class HiddenBook {
  const HiddenBook({
    required this.bookId,
    required this.title,
    required this.reason,
    required this.hidden,
  });
  final int bookId;
  final String title;
  final String reason;
  final DateTime hidden;

  factory HiddenBook.fromJson(Map<String, dynamic> j) => HiddenBook(
    bookId: j['bookId'] as int,
    title: j['title'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    hidden:
        DateTime.tryParse(j['hidden'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
  );
}

/// A reader's data on the server and the version it was read at.
typedef RemoteData = ({Map<String, dynamic>? data, String? updated});

/// The Libris server's librarian API (see server/lib/uploads.dart).
class LibraryServer {
  LibraryServer([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  bool get configured => AppConfig.server != null;

  // ---- for every reader -------------------------------------------------------

  Future<List<Book>> listShared() async {
    if (!configured) return const [];
    final res = await _send(
      () => _client.get(AppConfig.sharedListUri()),
      timeout: const Duration(seconds: 15),
    );
    return [
      for (final b in _decode(res) as List)
        Book.fromShared((b as Map).cast<String, dynamic>()),
    ];
  }

  Future<List<int>> hiddenIds() async {
    if (!configured) return const [];
    final res = await _send(
      () => _client.get(AppConfig.apiUri('hidden')),
      timeout: const Duration(seconds: 15),
    );
    return [for (final id in _decode(res) as List) id as int];
  }

  Future<Uint8List> downloadPdf(int id) async {
    final res = await _send(
      () => _client.get(AppConfig.sharedPdfUri(id)),
      timeout: const Duration(minutes: 5),
    );
    return res.bodyBytes;
  }

  Future<void> report({
    required Book book,
    required ReportReason reason,
    String details = '',
    String contact = '',
  }) => _send(
    () => _client.post(
      AppConfig.apiUri('reports'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'bookId': book.id,
        'bookTitle': book.title,
        'reason': reason.id,
        'details': details,
        'contact': contact,
      }),
    ),
  );

  // ---- reader accounts ---------------------------------------------------------

  Future<(String, ReaderProfile)> register({
    required String username,
    required String password,
    required String displayName,
    required String avatar,
  }) => _session('register', {
    'username': username,
    'password': password,
    'displayName': displayName,
    'avatar': avatar,
  });

  Future<(String, ReaderProfile)> readerLogin(String user, String password) =>
      _session('login', {'username': user, 'password': password});

  Future<(String, ReaderProfile)> _session(
    String route,
    Map<String, String> body,
  ) async {
    final j = _decode(await _account('POST', route, body: body)) as Map;
    return (j['token'] as String, _profile(j['profile']));
  }

  Future<void> readerLogout(String token) =>
      _account('POST', 'logout', token: token);

  Future<ReaderProfile> updateReader(
    String token, {
    String? displayName,
    String? avatar,
  }) async => _profile(
    _decode(
      await _account(
        'PUT',
        'me',
        token: token,
        body: {'displayName': ?displayName, 'avatar': ?avatar},
      ),
    ),
  );

  Future<void> changeReaderPassword(
    String token,
    String current,
    String password,
  ) => _account(
    'PUT',
    'password',
    token: token,
    body: {'current': current, 'password': password},
  );

  Future<void> deleteReader(String token, String password) =>
      _account('DELETE', 'me', token: token, body: {'password': password});

  Future<RemoteData> readerData(String token) async =>
      _remote(await _account('GET', 'data', token: token));

  /// Saves the reader's data. Returns null when saved, or the newer data if
  /// another device saved since [base].
  Future<RemoteData?> saveReaderData(
    String token,
    Map<String, dynamic> data,
    String? base,
  ) async {
    final res = await _account(
      'PUT',
      'data',
      token: token,
      body: {'data': data, 'base': base},
      allowConflict: true,
    );
    return res.statusCode == 409 ? _remote(res) : null;
  }

  static RemoteData _remote(http.Response res) {
    final j = _decode(res) as Map;
    return (
      data: (j['data'] as Map?)?.cast<String, dynamic>(),
      updated: j['updated'] as String?,
    );
  }

  static ReaderProfile _profile(Object? j) =>
      ReaderProfile.fromJson((j as Map).cast<String, dynamic>());

  Future<http.Response> _account(
    String method,
    String route, {
    String? token,
    Object? body,
    bool allowConflict = false,
  }) => _send(() async {
    final req = http.Request(method, AppConfig.apiUri('account/$route'));
    if (token != null) req.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    return http.Response.fromStream(await _client.send(req));
  }, allowConflict: allowConflict);

  // ---- librarian -------------------------------------------------------------

  Future<String> login(String password) async {
    final res = await _send(
      () => _client.post(
        AppConfig.adminUri('login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'password': password}),
      ),
    );
    return (_decode(res) as Map)['token'] as String;
  }

  Future<Book> upload({
    required String token,
    required Uint8List pdf,
    required String fileName,
    required UploadDetails details,
    Uint8List? cover,
  }) async {
    final req = http.MultipartRequest('POST', AppConfig.adminUri('books'))
      ..headers['Authorization'] = 'Bearer $token'
      ..fields.addAll(details.toFields())
      ..files.add(
        http.MultipartFile.fromBytes('file', pdf, filename: fileName),
      );
    if (cover != null) {
      req.files.add(
        http.MultipartFile.fromBytes('cover', cover, filename: 'cover'),
      );
    }
    final res = await _send(
      () async => http.Response.fromStream(await _client.send(req)),
      timeout: const Duration(minutes: 10),
    );
    return Book.fromShared((_decode(res) as Map).cast<String, dynamic>());
  }

  Future<void> update(String token, int id, UploadDetails details) => _send(
    () => _client.put(
      AppConfig.adminUri('books/$id'),
      headers: _auth(token, json: true),
      body: jsonEncode(details.toJson()),
    ),
  );

  Future<void> delete(String token, int id) => _send(
    () =>
        _client.delete(AppConfig.adminUri('books/$id'), headers: _auth(token)),
  );

  Future<List<ReaderProfile>> readers(String token) async {
    final res = await _send(
      () => _client.get(AppConfig.adminUri('readers'), headers: _auth(token)),
    );
    return [for (final r in _decode(res) as List) _profile(r)];
  }

  Future<void> resetReaderPassword(
    String token,
    String username,
    String password,
  ) => _send(
    () => _client.put(
      AppConfig.adminUri('readers'),
      headers: _auth(token, json: true),
      body: jsonEncode({'username': username, 'password': password}),
    ),
  );

  Future<List<BookReport>> reports(String token) async {
    final res = await _send(
      () => _client.get(AppConfig.adminUri('reports'), headers: _auth(token)),
    );
    return [
      for (final r in _decode(res) as List)
        BookReport.fromJson((r as Map).cast<String, dynamic>()),
    ];
  }

  Future<void> setReportResolved(String token, int id, bool resolved) => _send(
    () => _client.put(
      AppConfig.adminUri('reports/$id'),
      headers: _auth(token, json: true),
      body: jsonEncode({'status': resolved ? 'resolved' : 'open'}),
    ),
  );

  Future<void> deleteReport(String token, int id) => _send(
    () => _client.delete(
      AppConfig.adminUri('reports/$id'),
      headers: _auth(token),
    ),
  );

  Future<List<HiddenBook>> hiddenBooks(String token) async {
    final res = await _send(
      () => _client.get(AppConfig.adminUri('hidden'), headers: _auth(token)),
    );
    return [
      for (final h in _decode(res) as List)
        HiddenBook.fromJson((h as Map).cast<String, dynamic>()),
    ];
  }

  Future<void> hide(
    String token,
    int bookId, {
    String title = '',
    String reason = '',
  }) => _send(
    () => _client.put(
      AppConfig.adminUri('hidden/$bookId'),
      headers: _auth(token, json: true),
      body: jsonEncode({'title': title, 'reason': reason}),
    ),
  );

  Future<void> unhide(String token, int bookId) => _send(
    () => _client.delete(
      AppConfig.adminUri('hidden/$bookId'),
      headers: _auth(token),
    ),
  );

  // ---- helpers ---------------------------------------------------------------

  static Map<String, String> _auth(String token, {bool json = false}) => {
    'Authorization': 'Bearer $token',
    if (json) 'Content-Type': 'application/json',
  };

  static Object? _decode(http.Response res) =>
      jsonDecode(utf8.decode(res.bodyBytes));

  Future<http.Response> _send(
    Future<http.Response> Function() request, {
    Duration timeout = const Duration(seconds: 30),
    bool allowConflict = false,
  }) async {
    if (!configured) {
      throw ServerException('This app isn’t connected to a library server.');
    }
    final http.Response res;
    try {
      res = await request().timeout(timeout);
    } catch (e) {
      throw ServerException('Could not reach the library server ($e).');
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return res;
    if (allowConflict && res.statusCode == 409) return res;
    String message = 'Server error ${res.statusCode}';
    try {
      message = (_decode(res) as Map)['error'] as String? ?? message;
    } catch (_) {}
    throw ServerException(message, unauthorised: res.statusCode == 401);
  }
}
