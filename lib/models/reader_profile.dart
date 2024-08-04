/// A reader's library card details, as kept by the library server.
class ReaderProfile {
  const ReaderProfile({
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.cardNumber,
    required this.joined,
    this.lastActive,
  });

  final String username;
  final String displayName;

  /// An id from lib/ui/avatars.dart.
  final String avatar;

  /// 12 digits.
  final String cardNumber;
  final DateTime joined;
  final DateTime? lastActive;

  factory ReaderProfile.fromJson(Map<String, dynamic> j) => ReaderProfile(
    username: j['username'] as String,
    displayName: j['displayName'] as String? ?? j['username'] as String,
    avatar: j['avatar'] as String? ?? '',
    cardNumber: j['cardNumber'] as String? ?? '',
    joined: DateTime.tryParse('${j['joined']}')?.toLocal() ?? DateTime.now(),
    lastActive: DateTime.tryParse('${j['lastActive']}')?.toLocal(),
  );

  Map<String, dynamic> toJson() => {
    'username': username,
    'displayName': displayName,
    'avatar': avatar,
    'cardNumber': cardNumber,
    'joined': joined.toUtc().toIso8601String(),
    'lastActive': lastActive?.toUtc().toIso8601String(),
  };
}
