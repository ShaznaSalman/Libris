import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:libris/data/sync_data.dart';
import 'package:libris/models/book.dart';
import 'package:libris/models/library_entry.dart';

DateTime at(int hour) => DateTime.utc(2026, 12, 3, hour);

SyncData device(int id, double progress, int hour) => SyncData(
  library: {
    id: LibraryEntry(
      book: Book(id: id, title: 'Book $id'),
      added: at(0),
      progress: progress,
      updated: at(hour),
    ),
  },
);

void main() {
  test('the latest progress wins, whichever way round', () {
    final phone = device(1, 0.2, 1), laptop = device(1, 0.6, 2);
    expect(SyncData.merge(phone, laptop).library[1]!.progress, 0.6);
    expect(SyncData.merge(laptop, phone).library[1]!.progress, 0.6);
    expect(SyncData.merge(phone, device(2, 1, 1)).library.keys, [1, 2]);
  });

  test('a removed book stays removed until it is added again', () {
    final removed = SyncData(removed: {1: at(3)});
    expect(SyncData.merge(device(1, 0.5, 2), removed).library, isEmpty);
    final again = SyncData.merge(removed, device(1, 0, 4));
    expect(again.library.keys, [1]);
    expect(again.removed, isEmpty);
  });

  test('newer preferences win; a fresh sign-in takes the account’s', () {
    SyncData prefs(String p, int? h) => SyncData(
      settings: {'palette': p},
      settingsUpdated: h == null ? null : at(h),
    );
    String merged(SyncData a, SyncData b) =>
        SyncData.merge(a, b).settings!['palette'] as String;
    expect(merged(prefs('ocean', 2), prefs('rose', 1)), 'ocean');
    expect(merged(prefs('ocean', null), prefs('rose', 1)), 'rose');
  });

  test('merging is stable after a trip through JSON', () {
    final a = SyncData.merge(
      device(1, 0.5, 2),
      SyncData(removed: {9: at(1)}, days: {'2026-12-03', '2026-12-01'}),
    );
    final json = jsonEncode(a.toJson());
    final back = SyncData.fromJson(jsonDecode(json) as Map<String, dynamic>);
    expect(jsonEncode(SyncData.merge(a, back).toJson()), json);
  });

  test('reading streak', () {
    final now = DateTime(2026, 12, 3, 9);
    expect(readingStreak({'2026-12-03', '2026-12-02', '2026-11-30'}, now), 2);
    expect(readingStreak({'2026-12-02', '2026-12-01'}, now), 2);
    expect(readingStreak({'2026-12-01'}, now), 0);
  });
}
