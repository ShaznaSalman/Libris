import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/library_server.dart';
import '../data/sync_data.dart';
import '../models/reader_profile.dart';
import 'providers.dart';

enum SyncStatus { idle, syncing, saved, failed }

@immutable
class Account {
  const Account({
    this.token,
    this.profile,
    this.status = SyncStatus.idle,
    this.message,
  });

  final String? token;
  final ReaderProfile? profile;
  final SyncStatus status;

  /// Why the last sync failed, or why the reader was signed out.
  final String? message;

  bool get signedIn => token != null && profile != null;
}

final accountProvider = NotifierProvider<AccountNotifier, Account>(
  AccountNotifier.new,
);

/// The signed-in reader, and keeping their data in step with the server.
///
/// Reading never waits for this: everything is saved on the device first and
/// sent to the server a few seconds later.
class AccountNotifier extends Notifier<Account> {
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;

  LibraryServer get _server => ref.read(libraryServerProvider);

  @override
  Account build() {
    final saved = ref.read(storageProvider).setting('account');
    ref.listen(libraryProvider, (_, _) => _changed());
    ref.listen(readingDaysProvider, (_, _) => _changed());
    ref.listen(settingsProvider, (_, _) => _changed());
    // Pick up reading done on another device when coming back to the app.
    final lifecycle = AppLifecycleListener(onResume: _changed);
    ref.onDispose(() {
      _timer?.cancel();
      lifecycle.dispose();
    });
    if (saved['token'] == null || saved['profile'] == null) {
      return const Account();
    }
    _timer = Timer(const Duration(seconds: 1), () => unawaited(sync()));
    return Account(
      token: saved['token'] as String,
      profile: ReaderProfile.fromJson(
        (saved['profile'] as Map).cast<String, dynamic>(),
      ),
    );
  }

  void _changed() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 4), () {
      if (state.signedIn) unawaited(sync());
    });
  }

  // ---- signing in and out ------------------------------------------------------

  Future<void> register({
    required String username,
    required String password,
    required String displayName,
    required String avatar,
  }) async {
    await _start(
      await _server.register(
        username: username,
        password: password,
        displayName: displayName,
        avatar: avatar,
      ),
    );
  }

  Future<void> signIn(String username, String password) async {
    final result = await _server.readerLogin(username, password);
    // The account's own preferences win over whatever this device had.
    ref.read(storageProvider).updateSync({'settingsUpdated': null});
    await _start(result);
  }

  Future<void> _start((String, ReaderProfile) result) async {
    final (token, profile) = result;
    final storage = ref.read(storageProvider);
    final owner = storage.setting('sync')['owner'];
    if (owner != null && owner != profile.username) {
      // Another reader's session ended here without signing out: their books
      // must not end up in this reader's account.
      _clearDevice();
    }
    storage.updateSync({'owner': profile.username});
    await _save(token, profile);
    await sync();
  }

  Future<void> _save(String token, ReaderProfile profile) async {
    await ref.read(storageProvider).putSetting('account', {
      'token': token,
      'profile': profile.toJson(),
    });
    state = Account(token: token, profile: profile, status: state.status);
  }

  /// Saves everything, then removes this reader's data from the device.
  /// Returns false (and stays signed in) when it couldn't be saved, unless
  /// [discard] is set.
  Future<bool> signOut({bool discard = false}) async {
    final token = state.token;
    if (token == null) return true;
    await sync();
    if (state.status == SyncStatus.failed && !discard) return false;
    if (!state.signedIn) return true; // the session had already expired
    try {
      await _server.readerLogout(token);
    } on ServerException {
      // The session simply expires later.
    }
    await _forget();
    return true;
  }

  Future<void> deleteAccount(String password) async {
    await _server.deleteReader(state.token!, password);
    await _forget();
  }

  Future<void> _forget() async {
    _timer?.cancel();
    await ref.read(storageProvider).putSetting('account', {});
    state = const Account();
    _clearDevice();
  }

  void _clearDevice() {
    ref.read(libraryProvider.notifier).clearSynced();
    ref.read(readingDaysProvider.notifier).replace(const {});
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(readerName: '', favouriteGenres: const []));
    ref.read(storageProvider).updateSync({
      'owner': null,
      'removed': <String, String>{},
      'settingsUpdated': null,
    });
  }

  // ---- profile ---------------------------------------------------------------

  Future<void> updateProfile({String? displayName, String? avatar}) async {
    final token = state.token!;
    await _save(
      token,
      await _server.updateReader(
        token,
        displayName: displayName,
        avatar: avatar,
      ),
    );
  }

  Future<void> changePassword(String current, String password) =>
      _server.changeReaderPassword(state.token!, current, password);

  // ---- sync --------------------------------------------------------------------

  /// Brings this device and the server in step. Safe to call at any time.
  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = () async {
      try {
        do {
          _again = false;
          await _syncOnce();
        } while (_again && state.signedIn);
      } finally {
        _running = null;
      }
    }();
  }

  Future<void> _syncOnce() async {
    final token = state.token;
    if (token == null) return;
    _status(SyncStatus.syncing);
    try {
      var remote = await _server.readerData(token);
      for (var attempt = 0; attempt < 4; attempt++) {
        if (state.token != token) return; // signed out meanwhile
        final theirs = remote.data == null
            ? null
            : SyncData.fromJson(remote.data!);
        // Read and applied without a pause, so no change made meanwhile is lost.
        final merged = theirs == null
            ? _local()
            : SyncData.merge(_local(), theirs);
        if (theirs != null) _apply(merged);
        final json = merged.toJson();
        if (theirs != null && jsonEncode(json) == jsonEncode(theirs.toJson())) {
          return _status(SyncStatus.saved);
        }
        final conflict = await _server.saveReaderData(
          token,
          json,
          remote.updated,
        );
        if (conflict == null) return _status(SyncStatus.saved);
        remote = conflict; // another device saved first: merge again
      }
      _status(SyncStatus.failed, 'Another device is saving at the same time.');
    } on ServerException catch (e) {
      if (state.token != token) return;
      if (e.unauthorised) {
        // Keep the data here: it's merged when the same reader signs back in.
        await ref.read(storageProvider).putSetting('account', {});
        state = const Account(message: 'Please sign in again.');
      } else {
        _status(SyncStatus.failed, e.message);
      }
    } catch (e) {
      _status(SyncStatus.failed, '$e');
    }
  }

  void _status(SyncStatus status, [String? message]) {
    if (!ref.mounted) return;
    state = Account(
      token: state.token,
      profile: state.profile,
      status: status,
      message: message,
    );
  }

  SyncData _local() {
    final meta = ref.read(storageProvider).setting('sync');
    return SyncData(
      library: {
        for (final e in ref.read(libraryProvider).values)
          if (e.book.id > 0) e.book.id: e,
      },
      removed: {
        for (final e in (meta['removed'] as Map? ?? const {}).entries)
          int.parse('${e.key}'): DateTime.parse('${e.value}'),
      },
      days: ref.read(readingDaysProvider),
      settings: ref.read(settingsProvider).toSyncJson(),
      settingsUpdated: DateTime.tryParse('${meta['settingsUpdated']}'),
    );
  }

  void _apply(SyncData d) {
    final before = _local();
    ref.read(storageProvider).updateSync({'removed': d.toJson()['removed']});
    ref.read(libraryProvider.notifier).replaceSynced(d.library);
    if (d.days.length != before.days.length) {
      ref.read(readingDaysProvider.notifier).replace(d.days);
    }
    if (d.settings != null &&
        jsonEncode(d.settings) != jsonEncode(before.settings)) {
      ref
          .read(settingsProvider.notifier)
          .applySynced(d.settings!, d.settingsUpdated);
    }
  }
}
