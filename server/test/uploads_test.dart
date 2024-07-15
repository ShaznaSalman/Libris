import 'dart:convert';
import 'dart:io';

import 'package:libris_server/uploads.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

final _pdf = utf8.encode('%PDF-1.4\n1 0 obj << >> endobj\n%%EOF\n');

Request _req(String method, String path,
        {Object? body, Map<String, String> headers = const {}}) =>
    Request(method, Uri.parse('http://localhost/$path'),
        body: body, headers: headers);

/// Builds a multipart/form-data body by hand.
(List<int>, String) _multipart(Map<String, String> fields, {List<int>? file}) {
  const boundary = 'libris-test-boundary';
  final out = <int>[];
  void write(String s) => out.addAll(utf8.encode(s));
  fields.forEach((k, v) {
    write('--$boundary\r\nContent-Disposition: form-data; name="$k"\r\n\r\n$v\r\n');
  });
  if (file != null) {
    write('--$boundary\r\nContent-Disposition: form-data; name="file"; filename="b.pdf"\r\n'
        'Content-Type: application/pdf\r\n\r\n');
    out.addAll(file);
    write('\r\n');
  }
  write('--$boundary--\r\n');
  return (out, 'multipart/form-data; boundary=$boundary');
}

void main() {
  late Directory dir;
  late UploadsApi api;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('libris_uploads_test');
    api = UploadsApi(dataDir: dir, adminPassword: 'secret', cors: const {});
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<String> login() async {
    final res = await api.handle(_req('POST', 'api/admin/login',
        body: jsonEncode({'password': 'secret'})));
    expect(res!.statusCode, 200);
    return (jsonDecode(await res.readAsString()) as Map)['token'] as String;
  }

  Future<Response> upload(String? token, Map<String, String> fields, List<int>? file) {
    final (body, type) = _multipart(fields, file: file);
    return api.handle(_req('POST', 'api/admin/books', body: body, headers: {
      'content-type': type,
      if (token != null) 'authorization': 'Bearer $token',
    })).then((r) => r!);
  }

  test('ignores routes that are not its own', () async {
    expect(await api.handle(_req('GET', 'api/book/84')), isNull);
    expect(await api.handle(_req('GET', 'index.html')), isNull);
  });

  test('rejects a wrong password and unauthenticated uploads', () async {
    final bad = await api.handle(_req('POST', 'api/admin/login',
        body: jsonEncode({'password': 'nope'})));
    expect(bad!.statusCode, 401);
    expect((await upload(null, {'title': 'x'}, _pdf)).statusCode, 401);
    expect((await upload('made-up-token', {'title': 'x'}, _pdf)).statusCode, 401);
  });

  test('locks out after repeated wrong passwords', () async {
    for (var i = 0; i < 5; i++) {
      await api.handle(_req('POST', 'api/admin/login', body: '{"password":"x"}'));
    }
    final res = await api.handle(_req('POST', 'api/admin/login',
        body: jsonEncode({'password': 'secret'})));
    expect(res!.statusCode, 429);
  });

  test('upload, list, download, edit, delete', () async {
    final token = await login();

    final created = await upload(token, {
      'title': 'Sample',
      'author': 'Ada',
      'category': 'Novels',
      'language': 'en',
    }, _pdf);
    expect(created.statusCode, 201);
    final id = (jsonDecode(await created.readAsString()) as Map)['id'] as int;
    expect(id, firstUploadId);

    final list = jsonDecode(await (await api.handle(_req('GET', 'api/library')))!
        .readAsString()) as List;
    expect(list.single['title'], 'Sample');

    final file = await api.handle(_req('GET', 'api/library/$id/file'));
    expect(file!.statusCode, 200);
    expect(await file.read().expand((c) => c).toList(), _pdf);

    final edited = await api.handle(_req('PUT', 'api/admin/books/$id',
        body: jsonEncode({'title': 'Renamed'}),
        headers: {'authorization': 'Bearer $token'}));
    expect(edited!.statusCode, 200);

    // Survives a restart (metadata is on disk).
    final reopened = UploadsApi(dataDir: dir, adminPassword: 'secret', cors: const {});
    final again = jsonDecode(await (await reopened.handle(_req('GET', 'api/library')))!
        .readAsString()) as List;
    expect(again.single['title'], 'Renamed');

    final deleted = await api.handle(_req('DELETE', 'api/admin/books/$id',
        headers: {'authorization': 'Bearer $token'}));
    expect(deleted!.statusCode, 200);
    expect((await api.handle(_req('GET', 'api/library/$id/file')))!.statusCode, 404);
  });

  test('refuses files that are not PDFs, and missing titles', () async {
    final token = await login();
    expect((await upload(token, {'title': 'x'}, utf8.encode('hello'))).statusCode, 400);
    expect((await upload(token, {'title': ''}, _pdf)).statusCode, 400);
    expect((await upload(token, {'title': 'no file'}, null)).statusCode, 400);
  });

  test('stores source, licence, genres and themes', () async {
    final token = await login();
    final created = await upload(token, {
      'title': 'Tagged',
      'genres': 'mystery, scifi, BAD id!',
      'themes': 'love',
      'source': 'Author gave permission by email',
      'license': 'CC BY 4.0',
    }, _pdf);
    final book = jsonDecode(await created.readAsString()) as Map;
    expect(book['genres'], ['mystery', 'scifi']);
    expect(book['themes'], ['love']);
    expect(book['license'], 'CC BY 4.0');

    final edited = await api.handle(_req('PUT', 'api/admin/books/${book['id']}',
        body: jsonEncode({'genres': ['poetry'], 'license': 'Public domain'}),
        headers: {'authorization': 'Bearer $token'}));
    final after = jsonDecode(await edited!.readAsString()) as Map;
    expect(after['genres'], ['poetry']);
    expect(after['license'], 'Public domain');
  });

  test('readers can report; only the admin can read and resolve reports', () async {
    final sent = await api.handle(_req('POST', 'api/reports',
        body: jsonEncode({
          'bookId': 1342,
          'bookTitle': 'Pride and Prejudice',
          'reason': 'copyright',
          'details': 'Still in copyright in my country',
        })));
    expect(sent!.statusCode, 201);
    final bad = await api.handle(_req('POST', 'api/reports',
        body: jsonEncode({'bookId': 1, 'reason': 'made-up'})));
    expect(bad!.statusCode, 400);

    expect((await api.handle(_req('GET', 'api/admin/reports')))!.statusCode, 401);
    final token = await login();
    final auth = {'authorization': 'Bearer $token'};
    final list = jsonDecode(await (await api.handle(
            _req('GET', 'api/admin/reports', headers: auth)))!
        .readAsString()) as List;
    expect(list.single['status'], 'open');
    final id = list.single['id'];
    final resolved = await api.handle(_req('PUT', 'api/admin/reports/$id',
        body: jsonEncode({'status': 'resolved'}), headers: auth));
    expect((jsonDecode(await resolved!.readAsString()) as Map)['status'], 'resolved');
  });

  test('report rate limit', () async {
    Response? last;
    for (var i = 0; i < 11; i++) {
      last = await api.handle(_req('POST', 'api/reports',
          body: jsonEncode({'bookId': i, 'reason': 'other'})));
    }
    expect(last!.statusCode, 429);
  });

  test('hiding and showing books', () async {
    final token = await login();
    final auth = {'authorization': 'Bearer $token'};
    await api.handle(_req('PUT', 'api/admin/hidden/1342',
        body: jsonEncode({'title': 'Pride and Prejudice', 'reason': 'Takedown request'}),
        headers: auth));
    final hidden = jsonDecode(await (await api.handle(_req('GET', 'api/hidden')))!
        .readAsString()) as List;
    expect(hidden, [1342]);
    expect((await api.handle(_req('PUT', 'api/admin/hidden/5')))!.statusCode, 401);
    await api.handle(_req('DELETE', 'api/admin/hidden/1342', headers: auth));
    final after = jsonDecode(await (await api.handle(_req('GET', 'api/hidden')))!
        .readAsString()) as List;
    expect(after, isEmpty);
  });

  test('admin routes are disabled without ADMIN_PASSWORD', () async {
    final open = UploadsApi(dataDir: dir, adminPassword: null, cors: const {});
    final res = await open.handle(_req('POST', 'api/admin/login', body: '{"password":""}'));
    expect(res!.statusCode, 503);
  });
}
