import '../models/library_entry.dart';

/// Everything that follows a reader between devices: shelves, progress and
/// bookmarks, the days they read, and their preferences.
///
/// Personal PDF uploads (negative ids) exist on one device only, so neither
/// they nor the progress in them are included.
class SyncData {
  const SyncData({
    this.library = const {},
    this.removed = const {},
    this.days = const {},
    this.settings,
    this.settingsUpdated,
  });

  final Map<int, LibraryEntry> library;

  /// When each removed book was removed, so that another device's older copy
  /// doesn't bring it back.
  final Map<int, DateTime> removed;

  /// Dates with any reading, as yyyy-mm-dd.
  final Set<String> days;
  final Map<String, dynamic>? settings;
  final DateTime? settingsUpdated;

  factory SyncData.fromJson(Map<String, dynamic> j) => SyncData(
    library: {
      for (final e in (j['library'] as List? ?? const []))
        LibraryEntry.fromJson((e as Map).cast<String, dynamic>())
            .book
            .id: LibraryEntry.fromJson(
          e.cast<String, dynamic>(),
        ),
    },
    removed: {
      for (final e in (j['removed'] as Map? ?? const {}).entries)
        int.parse('${e.key}'): DateTime.parse('${e.value}'),
    },
    days: {for (final d in (j['days'] as List? ?? const [])) '$d'},
    settings: (j['settings'] as Map?)?.cast<String, dynamic>(),
    settingsUpdated: DateTime.tryParse('${j['settingsUpdated']}'),
  );

  /// Keys are sorted, so equal data always encodes to equal JSON.
  Map<String, dynamic> toJson() => {
    'library': [
      for (final id in library.keys.toList()..sort()) library[id]!.toJson(),
    ],
    'removed': {
      for (final id in removed.keys.toList()..sort())
        '$id': removed[id]!.toUtc().toIso8601String(),
    },
    'days': days.toList()..sort(),
    'settings': settings,
    'settingsUpdated': settingsUpdated?.toUtc().toIso8601String(),
  };

  /// Combines two devices' data. For each book, the latest change wins.
  static SyncData merge(SyncData a, SyncData b) {
    final removed = {...a.removed};
    b.removed.forEach((id, at) {
      final other = removed[id];
      if (other == null || at.isAfter(other)) removed[id] = at;
    });

    final library = {...a.library};
    b.library.forEach((id, e) {
      final other = library[id];
      if (other == null || e.updated.isAfter(other.updated)) library[id] = e;
    });
    library.removeWhere((id, e) => removed[id]?.isAfter(e.updated) ?? false);
    removed.removeWhere((id, _) => library.containsKey(id));

    final useB =
        b.settings != null &&
        (a.settings == null ||
            a.settingsUpdated == null ||
            (b.settingsUpdated?.isAfter(a.settingsUpdated!) ?? false));
    return SyncData(
      library: library,
      removed: removed,
      days: {...a.days, ...b.days},
      settings: useB ? b.settings : a.settings,
      settingsUpdated: useB ? b.settingsUpdated : a.settingsUpdated,
    );
  }
}

String dayKey(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Days in a row with some reading, ending today (or yesterday, so a streak
/// isn't lost before today's reading).
int readingStreak(Set<String> days, DateTime now) {
  var d = DateTime(now.year, now.month, now.day);
  if (!days.contains(dayKey(d))) d = DateTime(d.year, d.month, d.day - 1);
  var n = 0;
  while (days.contains(dayKey(d))) {
    n++;
    d = DateTime(d.year, d.month, d.day - 1);
  }
  return n;
}
