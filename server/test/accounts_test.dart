import 'dart:convert';
import 'dart:io';

import 'package:libris_server/accounts.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late AccountsApi api;

  AccountsApi open() => AccountsApi(
      dataDir: dir,
      cors: const {},
      isAdmin: (r) => r.headers['authorization'] == 'Bearer admin',
      pbkdf2Iterations: 10);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('libris_accounts_test');
    api = open();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<(int, dynamic)> call(String method, String path, {Object? body, String? token}) async {
    final res = await api.handle(Request(method, Uri.parse('http://localhost/api/$path'),
        body: body == null ? null : jsonEncode(body),
        headers: {if (token != null) 'authorization': 'Bearer $token'}));
    return (res!.statusCode, jsonDecode(await res.readAsString()));
  }

  Future<String> register(String name) async {
    final (code, body) =
        await call('POST', 'account/register', body: {'username': name, 'password': 'password1'});
    expect(code, 201);
    return body['token'] as String;
  }

  test('register, sign in, and never expose or store the password', () async {
    final token = await register('Reader_1');
    final (_, me) = await call('GET', 'account/me', token: token);
    expect(me['username'], 'reader_1');
    expect(me['cardNumber'], hasLength(12));
    expect(me.keys, isNot(contains('hash')));
    expect((await call('POST', 'account/login', body: {'username': 'READER_1', 'password': 'password1'})).$1, 200);
    expect((await call('POST', 'account/login', body: {'username': 'reader_1', 'password': 'nope'})).$1, 401);
    final files = File('${dir.path}/accounts/users.json').readAsStringSync() +
        File('${dir.path}/accounts/sessions.json').readAsStringSync();
    expect(files, isNot(contains('password1')));
    expect(files, isNot(contains(token)));
  });

  test('rejects bad or taken usernames and short passwords', () async {
    await register('taken');
    Future<int> tryIt(String u, String p) async =>
        (await call('POST', 'account/register', body: {'username': u, 'password': p})).$1;
    expect(await tryIt('Taken', 'password1'), 409);
    expect(await tryIt('a b', 'password1'), 400);
    expect(await tryIt('fine', 'short'), 400);
    final both = await Future.wait([tryIt('same', 'password1'), tryIt('same', 'password1')]);
    expect(both..sort(), [201, 409]);
  });

  test('data is private to each reader and survives a restart', () async {
    final a = await register('alice'), b = await register('bob');
    await call('PUT', 'account/data', token: a, body: {'data': {'x': 1}});
    expect((await call('GET', 'account/data', token: b)).$2['data'], isNull);
    expect((await call('GET', 'account/data')).$1, 401);
    api = open();
    expect((await call('GET', 'account/data', token: a)).$2['data'], {'x': 1});
  });

  test('a stale device gets the newer data back instead of overwriting it', () async {
    final t = await register('alice');
    final (_, first) = await call('PUT', 'account/data', token: t, body: {'data': {'v': 1}});
    final (stale, newer) = await call('PUT', 'account/data', token: t, body: {'data': {'v': 2}});
    expect(stale, 409);
    expect(newer['data'], {'v': 1});
    expect((await call('PUT', 'account/data', token: t, body: {'data': {'v': 2}, 'base': first['updated']})).$1, 200);
  });

  test('many readers saving at once', () async {
    final tokens = [for (var i = 0; i < 8; i++) await register('reader$i')];
    final codes = await Future.wait([
      for (final t in tokens) call('PUT', 'account/data', token: t, body: {'data': {'t': t}}),
    ]);
    expect(codes.every((c) => c.$1 == 200), isTrue);
  });

  test('changing, resetting and deleting', () async {
    final t = await register('alice');
    final (_, other) = await call('POST', 'account/login', body: {'username': 'alice', 'password': 'password1'});
    expect((await call('PUT', 'account/password', token: t, body: {'current': 'x', 'password': 'password2'})).$1, 403);
    expect((await call('PUT', 'account/password', token: t, body: {'current': 'password1', 'password': 'password2'})).$1, 200);
    expect((await call('GET', 'account/me', token: other['token'] as String)).$1, 401);

    expect((await call('GET', 'admin/readers', token: t)).$1, 401);
    final (_, readers) = await call('GET', 'admin/readers', token: 'admin');
    expect(readers.single['username'], 'alice');
    expect((await call('PUT', 'admin/readers', token: 'admin', body: {'username': 'alice', 'password': 'password3'})).$1, 200);
    expect((await call('GET', 'account/me', token: t)).$1, 401);

    final (_, again) = await call('POST', 'account/login', body: {'username': 'alice', 'password': 'password3'});
    expect((await call('DELETE', 'account/me', token: again['token'] as String, body: {'password': 'password3'})).$1, 200);
    expect((await call('POST', 'account/login', body: {'username': 'alice', 'password': 'password3'})).$1, 401);
  });
}
