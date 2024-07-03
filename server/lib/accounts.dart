// Reader accounts: usernames, library cards, and each reader's synced data
// (shelves, progress, bookmarks, preferences).
//
// Storage (plain files under the data directory):
//   <dataDir>/accounts/users.json        profiles + password hashes
//   <dataDir>/accounts/sessions.json     sign-in sessions (token hashes only)
//   <dataDir>/accounts/data/<id>.json    each reader's synced data
//
// Routes:
//   POST   /api/account/register   {username, password, displayName?, avatar?} -> {token, profile}
//   POST   /api/account/login      {username, password} -> {token, profile}
//   POST   /api/account/logout
//   GET    /api/account/me         -> profile
//   PUT    /api/account/me         {displayName?, avatar?} -> profile
//   PUT    /api/account/password   {current, password}
//   DELETE /api/account/me         {password}  (deletes the account and its data)
//   GET    /api/account/data       -> {data, updated}
//   PUT    /api/account/data       {data, base} -> {updated}
//          `base` is the `updated` value the client last saw. If another device
//          saved since, the answer is 409 with the newer {data, updated}, so the
//          client can merge and try again instead of overwriting it.
//   GET    /api/admin/readers      (librarian) -> [profile]; never reading data
//   PUT    /api/admin/readers      (librarian) {username, password}: reset a
//          forgotten password; signs that reader out everywhere
//
// Passwords are stored as PBKDF2-HMAC-SHA256 hashes with a random salt.
// Session tokens are random; only their SHA-256 hash is stored.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shelf/shelf.dart';

class AccountsApi {
  AccountsApi({
    required Directory dataDir,
    required this.cors,
    required this.isAdmin,
    this.pbkdf2Iterations = 120000,
  }) : _dir = Directory('${dataDir.path}/accounts') {
    Directory('${_dir.path}/data').createSync(recursive: true);
    if (_usersFile.existsSync()) {
      for (final u in jsonDecode(_usersFile.readAsStringSync()) as List) {
        final m = (u as Map).cast<String, dynamic>();
        _users[m['id'] as String] = m;
      }
    }
    if (_sessionsFile.existsSync()) {
      final now = DateTime.now();
      for (final s in jsonDecode(_sessionsFile.readAsStringSync()) as List) {
        final m = (s as Map).cast<String, dynamic>();
        if (DateTime.parse(m['expires'] as String).isAfter(now)) _sessions[m['hash'] as String] = m;
      }
    }
  }

  final Directory _dir;
  final Map<String, String> cors;

  /// Checks a librarian token (provided by the uploads API).
  final bool Function(Request) isAdmin;

  /// Lower in tests so they run fast.
  final int pbkdf2Iterations;

  static const sessionLength = Duration(days: 90);
  static const maxDataBytes = 5 * 1024 * 1024;

  final _users = <String, Map<String, dynamic>>{}; // id -> user
  final _sessions = <String, Map<String, dynamic>>{}; // sha256(token) -> session
  final _failures = <String, (int, DateTime)>{}; // "ip|username" -> (count, last)
  final _versions = <String, String>{}; // user id -> last saved `updated`
  final _random = Random.secure();

  File get _usersFile => File('${_dir.path}/users.json');
  File get _sessionsFile => File('${_dir.path}/sessions.json');
  File _dataFile(String id) => File('${_dir.path}/data/$id.json');

  static final _usernamePattern = RegExp(r'^[a-z0-9_.]{3,20}$');

  /// Returns null when the request isn't for this API.
  Future<Response?> handle(Request req) async {
    final path = req.url.path;
    if (path == 'api/admin/readers') {
      if (req.method == 'OPTIONS') return Response.ok(null, headers: cors);
      if (!isAdmin(req)) return _json({'error': 'Please sign in again.'}, 401);
      if (req.method == 'PUT') return _resetPassword(req);
      if (req.method != 'GET') return _json({'error': 'Not supported'}, 405);
      return _json([for (final u in _users.values) _publicProfile(u)]
        ..sort((a, b) => (b['joined'] as String).compareTo(a['joined'] as String)));
    }
    if (!path.startsWith('api/account/')) return null;
    if (req.method == 'OPTIONS') return Response.ok(null, headers: cors);

    final route = path.substring('api/account/'.length);
    switch ((route, req.method)) {
      case ('register', 'POST'):
        return _register(req);
      case ('login', 'POST'):
        return _login(req);
    }

    final session = _session(req);
    if (session == null) return _json({'error': 'Please sign in again.'}, 401);
    final user = _users[session['user']]!;
    user['lastActive'] = DateTime.now().toUtc().toIso8601String();

    switch ((route, req.method)) {
      case ('logout', 'POST'):
        _sessions.remove(session['hash']);
        await _saveSessions();
        return _json({'ok': true});
      case ('me', 'GET'):
        return _json(_publicProfile(user));
      case ('me', 'PUT'):
        return _updateProfile(user, req);
      case ('me', 'DELETE'):
        return _deleteAccount(user, req);
      case ('password', 'PUT'):
        return _changePassword(user, session, req);
      case ('data', 'GET'):
        final f = _dataFile(user['id'] as String);
        if (!f.existsSync()) return _json({'data': null, 'updated': null});
        return Response.ok(await _locked(f.readAsString),
            headers: {...cors, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store'});
      case ('data', 'PUT'):
        return _saveData(user, req);
    }
    return _json({'error': 'Not found'}, 404);
  }

  // ---- sign up / sign in --------------------------------------------------------

  Future<Response> _register(Request req) async {
    final body = await _body(req);
    if (body == null) return _json({'error': 'Invalid request.'}, 400);
    final username = (body['username'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    if (!_usernamePattern.hasMatch(username)) {
      return _json({'error': 'Usernames are 3–20 characters: letters, numbers, “_” and “.”.'}, 400);
    }
    if (password.length < 8 || password.length > 200) {
      return _json({'error': 'Passwords need at least 8 characters.'}, 400);
    }
    if (_users.values.any((u) => u['username'] == username)) {
      return _json({'error': 'That username is taken. Try another.'}, 409);
    }
    final salt = _randomBytes(16);
    final hash = await _hash(password, salt, pbkdf2Iterations);
    // Someone else may have taken the name while the password was hashing.
    if (_users.values.any((u) => u['username'] == username)) {
      return _json({'error': 'That username is taken. Try another.'}, 409);
    }
    final id = base64Url.encode(_randomBytes(12)).replaceAll('=', '');
    final user = <String, dynamic>{
      'id': id,
      'username': username,
      'displayName': _clean(body['displayName'], 40).isEmpty ? username : _clean(body['displayName'], 40),
      'avatar': _clean(body['avatar'], 40),
      'cardNumber': _newCardNumber(),
      'joined': DateTime.now().toUtc().toIso8601String(),
      'lastActive': DateTime.now().toUtc().toIso8601String(),
      'salt': base64.encode(salt),
      'hash': base64.encode(hash),
      'iterations': pbkdf2Iterations,
    };
    _users[id] = user;
    await _saveUsers();
    return _json({'token': await _newSession(id), 'profile': _publicProfile(user)}, 201);
  }

  Future<Response> _login(Request req) async {
    final body = await _body(req);
    if (body == null) return _json({'error': 'Invalid request.'}, 400);
    final username = (body['username'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    final key = '${_ip(req)}|$username';
    final (fails, last) = _failures[key] ?? (0, DateTime(2000));
    if (fails >= 5 && DateTime.now().difference(last) < const Duration(minutes: 5)) {
      return _json({'error': 'Too many attempts. Try again in a few minutes.'}, 429);
    }
    final user = _users.values.where((u) => u['username'] == username).firstOrNull;
    if (user == null || !await _checkPassword(user, password)) {
      _failures[key] = (fails + 1, DateTime.now());
      return _json({'error': 'Wrong username or password.'}, 401);
    }
    _failures.remove(key);
    return _json({'token': await _newSession(user['id'] as String), 'profile': _publicProfile(user)});
  }

  // ---- profile -----------------------------------------------------------------

  Future<Response> _updateProfile(Map<String, dynamic> user, Request req) async {
    final body = await _body(req);
    if (body == null) return _json({'error': 'Invalid request.'}, 400);
    if (body['displayName'] is String) {
      final name = _clean(body['displayName'], 40);
      user['displayName'] = name.isEmpty ? user['username'] : name;
    }
    if (body['avatar'] is String) user['avatar'] = _clean(body['avatar'], 40);
    await _saveUsers();
    return _json(_publicProfile(user));
  }

  Future<Response> _changePassword(Map<String, dynamic> user, Map<String, dynamic> session, Request req) async {
    final body = await _body(req);
    final current = body?['current'] as String? ?? '';
    final password = body?['password'] as String? ?? '';
    if (!await _checkPassword(user, current)) return _json({'error': 'Your current password is wrong.'}, 403);
    if (password.length < 8 || password.length > 200) {
      return _json({'error': 'Passwords need at least 8 characters.'}, 400);
    }
    await _setPassword(user, password);
    // Sign out every other device.
    _sessions.removeWhere((h, s) => s['user'] == user['id'] && h != session['hash']);
    await _saveUsers();
    await _saveSessions();
    return _json({'ok': true});
  }

  Future<Response> _resetPassword(Request req) async {
    final body = await _body(req);
    final username = body?['username'];
    final password = body?['password'];
    final user = _users.values.where((u) => u['username'] == username).firstOrNull;
    if (user == null) return _json({'error': 'No reader with that username.'}, 404);
    if (password is! String || password.length < 8 || password.length > 200) {
      return _json({'error': 'Passwords need at least 8 characters.'}, 400);
    }
    await _setPassword(user, password);
    _sessions.removeWhere((_, s) => s['user'] == user['id']);
    await _saveUsers();
    await _saveSessions();
    return _json({'ok': true});
  }

  Future<void> _setPassword(Map<String, dynamic> user, String password) async {
    final salt = _randomBytes(16);
    final hash = await _hash(password, salt, pbkdf2Iterations);
    user['salt'] = base64.encode(salt);
    user['hash'] = base64.encode(hash);
    user['iterations'] = pbkdf2Iterations;
  }

  Future<Response> _deleteAccount(Map<String, dynamic> user, Request req) async {
    final body = await _body(req);
    if (!await _checkPassword(user, body?['password'] as String? ?? '')) {
      return _json({'error': 'Your password is wrong.'}, 403);
    }
    final id = user['id'] as String;
    _users.remove(id);
    _sessions.removeWhere((_, s) => s['user'] == id);
    _versions.remove(id);
    final f = _dataFile(id);
    if (f.existsSync()) await _locked(f.delete);
    await _saveUsers();
    await _saveSessions();
    return _json({'deleted': true});
  }

  // ---- synced data -------------------------------------------------------------

  Future<Response> _saveData(Map<String, dynamic> user, Request req) async {
    final raw = await req.readAsString();
    if (raw.length > maxDataBytes) return _json({'error': 'Too much data.'}, 413);
    final Object? data, base;
    try {
      final body = jsonDecode(raw) as Map;
      data = body['data'];
      base = body['base'];
    } catch (_) {
      return _json({'error': 'Invalid JSON.'}, 400);
    }
    if (data is! Map) return _json({'error': 'Expected {"data": {...}}.'}, 400);
    final id = user['id'] as String;
    final f = _dataFile(id);
    final current = _versions[id] ??=
        f.existsSync() ? (jsonDecode(f.readAsStringSync()) as Map)['updated'] as String : '';
    if (current != (base ?? '')) {
      return Response(409,
          body: await _locked(f.readAsString),
          headers: {...cors, 'Content-Type': 'application/json; charset=utf-8'});
    }
    final updated = DateTime.now().toUtc().toIso8601String();
    _versions[id] = updated; // claimed before the write, so a second save conflicts
    await _write(f, {'data': data, 'updated': updated});
    await _saveUsers(); // lastActive
    return _json({'updated': updated});
  }

  // ---- helpers -----------------------------------------------------------------

  Map<String, dynamic> _publicProfile(Map<String, dynamic> u) => {
        'username': u['username'],
        'displayName': u['displayName'],
        'avatar': u['avatar'],
        'cardNumber': u['cardNumber'],
        'joined': u['joined'],
        'lastActive': u['lastActive'],
      };

  Map<String, dynamic>? _session(Request req) {
    final h = req.headers['authorization'] ?? '';
    if (!h.startsWith('Bearer ')) return null;
    final hash = sha256.convert(utf8.encode(h.substring(7))).toString();
    final s = _sessions[hash];
    if (s == null || !_users.containsKey(s['user'])) return null;
    if (DateTime.parse(s['expires'] as String).isBefore(DateTime.now())) {
      _sessions.remove(hash);
      return null;
    }
    return s;
  }

  Future<String> _newSession(String userId) async {
    final token = base64Url.encode(_randomBytes(32));
    final hash = sha256.convert(utf8.encode(token)).toString();
    _sessions[hash] = {
      'hash': hash,
      'user': userId,
      'expires': DateTime.now().add(sessionLength).toUtc().toIso8601String(),
    };
    await _saveSessions();
    return token;
  }

  Future<bool> _checkPassword(Map<String, dynamic> user, String password) async {
    final salt = base64.decode(user['salt'] as String);
    final expected = base64.decode(user['hash'] as String);
    final actual = await _hash(password, salt, user['iterations'] as int? ?? pbkdf2Iterations);
    var diff = expected.length ^ actual.length;
    for (var i = 0; i < expected.length && i < actual.length; i++) {
      diff |= expected[i] ^ actual[i];
    }
    return diff == 0;
  }

  /// Hashing takes about a third of a second by design, so it runs in its own
  /// isolate and doesn't hold up other readers.
  static Future<Uint8List> _hash(String password, List<int> salt, int iterations) =>
      Isolate.run(() => _pbkdf2(password, salt, iterations));

  /// PBKDF2-HMAC-SHA256, 32-byte key.
  static Uint8List _pbkdf2(String password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = Uint8List.fromList(block);
    var u = block;
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  /// 12 digits, shown on the card as "LBR 1234 5678 9012".
  String _newCardNumber() {
    String n;
    do {
      n = List.generate(12, (_) => _random.nextInt(10)).join();
    } while (_users.values.any((u) => u['cardNumber'] == n));
    return n;
  }

  List<int> _randomBytes(int n) => List.generate(n, (_) => _random.nextInt(256));

  static String _clean(Object? v, int max) {
    if (v is! String) return '';
    final t = v.trim();
    return t.length > max ? t.substring(0, max) : t;
  }

  static String _ip(Request req) =>
      (req.context['shelf.io.connection_info'] as HttpConnectionInfo?)?.remoteAddress.address ?? '?';

  static Future<Map<String, dynamic>?> _body(Request req) async {
    try {
      final raw = await req.readAsString();
      if (raw.length > 20000) return null;
      return (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveUsers() => _write(_usersFile, _users.values.toList());
  Future<void> _saveSessions() => _write(_sessionsFile, _sessions.values.toList());

  Future<void> _queue = Future.value();

  /// Runs file operations one at a time: two saves sharing a temp file, or a
  /// rename while the file is being read, fail on Windows.
  Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _write(File f, Object data) {
    final text = jsonEncode(data);
    return _locked(() async {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path);
    });
  }

  Response _json(Object? body, [int status = 200]) => Response(status,
      body: jsonEncode(body),
      headers: {...cors, 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store'});
}
