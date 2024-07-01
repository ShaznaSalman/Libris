// Libris web server.
//
//   GET /api/book/<id>   plain-text edition of Gutenberg ebook <id>
//   GET /api/cover/<id>  cover image of Gutenberg ebook <id>
//   /api/library…, /api/admin…  shared PDF uploads (see lib/uploads.dart)
//   /api/account…        reader accounts and synced data (see lib/accounts.dart)
//   everything else      the built Flutter web app (../build/web)
//
// Only numeric Gutenberg ids are accepted, so this can't be used as an open
// proxy. Responses are cached in memory and carry CORS headers so that
// `flutter run -d chrome` on another port can use it during development.
//
// Run:  dart run bin/server.dart
// Environment variables:
//   PORT            default 8080
//   ADMIN_PASSWORD  enables admin sign-in and PDF uploads (off when unset)
//   DATA_DIR        where uploaded PDFs are kept (default server/data)
//   WEB_ROOT        the Flutter web build (default ../build/web)

import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:libris_server/accounts.dart';
import 'package:libris_server/uploads.dart';
import 'package:shelf_static/shelf_static.dart';

const _mirrors = ['https://gutenberg.pglaf.org', 'https://www.gutenberg.org'];
const _cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type',
};

final _client = http.Client();
final _cache = _LruCache(maxBytes: 200 * 1024 * 1024);

Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final webRoot = Platform.environment['WEB_ROOT'] ??
      Directory.fromUri(Platform.script.resolve('../../build/web')).path;

  final env = Platform.environment;
  final uploads = UploadsApi(
    dataDir: Directory(env['DATA_DIR'] ??
        Directory.fromUri(Platform.script.resolve('../data')).path),
    adminPassword: env['ADMIN_PASSWORD'],
    cors: _cors,
  );
  final accounts = AccountsApi(
    dataDir: uploads.dataDir,
    cors: _cors,
    isAdmin: uploads.isAdmin,
  );
  if ((env['ADMIN_PASSWORD'] ?? '').isEmpty) {
    stdout.writeln('ADMIN_PASSWORD is not set: the shared library is read-only.');
  }

  var cascade = Cascade().add(_api);
  if (Directory(webRoot).existsSync()) {
    cascade = cascade
        .add(createStaticHandler(webRoot, defaultDocument: 'index.html'));
  } else {
    stderr.writeln('No web build at $webRoot — serving the API only. '
        'Run `flutter build web` in the project root to serve the app too.');
  }
  final rest = cascade.handler;
  // The uploads API answers its own routes (including its 404s); anything
  // else goes to the Gutenberg proxy and then the static web app.
  Future<Response> app(Request r) async {
    if (r.url.path == 'flutter_service_worker.js') return _retireServiceWorker();
    final res = await accounts.handle(r) ?? await uploads.handle(r) ?? await rest(r);
    // The app shell must never be served stale, or readers keep running an
    // old version after an update.
    const shell = {'', 'index.html', 'flutter_bootstrap.js', 'main.dart.js', 'version.json', 'manifest.json'};
    if (shell.contains(r.url.path)) {
      return res.change(headers: {'cache-control': 'no-cache'});
    }
    return res;
  }

  final server = await io.serve(
    const Pipeline()
        .addMiddleware(logRequests())
        .addMiddleware(_gzip)
        .addHandler(app),
    InternetAddress.anyIPv4,
    port,
  );
  stdout.writeln('Libris running on http://localhost:${server.port}');
}

/// Earlier builds installed Flutter's offline service worker, which keeps
/// serving the old app from the browser's cache. This replacement clears
/// those caches, unregisters itself and reloads open tabs once.
Response _retireServiceWorker() => Response.ok(r'''
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) await caches.delete(key);
    await self.registration.unregister();
    for (const client of await self.clients.matchAll({ type: 'window' })) client.navigate(client.url);
  })());
});
''', headers: {'content-type': 'text/javascript', 'cache-control': 'no-cache'});

/// Gzips text responses (the app's JavaScript, the bundled catalogue, book
/// text) for browsers that accept it. Compressed static files are memoised.
final _gzipCache = <String, (String?, List<int>)>{};
const _compressible = ['text/', 'javascript', 'json', 'wasm', 'xml', 'svg'];

Handler _gzip(Handler inner) => (Request req) async {
      final res = await inner(req);
      final type = res.headers['content-type'] ?? '';
      final accepts =
          (req.headers['accept-encoding'] ?? '').contains('gzip');
      if (!accepts ||
          res.statusCode != 200 ||
          res.headers.containsKey('content-encoding') ||
          !_compressible.any(type.contains)) {
        return res;
      }
      final key = req.url.path;
      final etag = res.headers['etag'] ?? res.headers['last-modified'];
      final cached = _gzipCache[key];
      final List<int> body;
      if (cached != null && etag != null && cached.$1 == etag) {
        await res.read().drain<void>();
        body = cached.$2;
      } else {
        final raw = await res.read().expand((c) => c).toList();
        body = gzip.encode(raw);
        if (etag != null) _gzipCache[key] = (etag, body);
      }
      return res.change(
        body: body,
        headers: {
          'content-encoding': 'gzip',
          'content-length': '${body.length}',
          'vary': 'Accept-Encoding',
        },
      );
    };

final _route = RegExp(r'^api/(book|cover)/(\d{1,7})$');

Future<Response> _api(Request req) async {
  final m = _route.firstMatch(req.url.path);
  if (m == null) {
    return req.url.path.startsWith('api/')
        ? Response.notFound('Not found', headers: _cors)
        : Response.notFound('');
  }
  if (req.method == 'OPTIONS') return Response.ok(null, headers: _cors);
  if (req.method != 'GET') return Response(405, headers: _cors);

  final kind = m.group(1)!;
  final id = m.group(2)!;
  final path = kind == 'book'
      ? '/cache/epub/$id/pg$id.txt'
      : '/cache/epub/$id/pg$id.cover.medium.jpg';
  final contentType =
      kind == 'book' ? 'text/plain; charset=utf-8' : 'image/jpeg';

  final key = '$kind/$id';
  var body = _cache.get(key);
  if (body == null) {
    for (final mirror in _mirrors) {
      try {
        final res = await _client
            .get(Uri.parse('$mirror$path'))
            .timeout(const Duration(seconds: 40));
        if (res.statusCode == 200) {
          body = res.bodyBytes;
          _cache.put(key, body);
          break;
        }
      } catch (_) {
        // Try the next mirror.
      }
    }
  }
  if (body == null) {
    return Response(502, body: 'Could not fetch $key from Project Gutenberg',
        headers: _cors);
  }
  return Response.ok(body, headers: {
    ..._cors,
    'Content-Type': contentType,
    'Cache-Control': 'public, max-age=604800',
  });
}

class _LruCache {
  _LruCache({required this.maxBytes});
  final int maxBytes;
  final _map = <String, List<int>>{};
  int _bytes = 0;

  List<int>? get(String key) {
    final v = _map.remove(key);
    if (v != null) _map[key] = v; // move to most-recent
    return v;
  }

  void put(String key, List<int> value) {
    final old = _map.remove(key);
    if (old != null) _bytes -= old.length;
    _map[key] = value;
    _bytes += value.length;
    while (_bytes > maxBytes && _map.isNotEmpty) {
      final oldest = _map.keys.first;
      _bytes -= _map.remove(oldest)!.length;
    }
  }
}
