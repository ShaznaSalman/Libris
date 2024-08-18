import 'package:flutter/material.dart';

import '../../models/reader_profile.dart';
import '../avatars.dart';
import '../theme/app_theme.dart';
import '../theme/backdrop.dart';

/// The reader's library card, in the colours and pattern of their theme.
/// Laid out at a fixed size and scaled, so it looks the same everywhere.
class LibraryCard extends StatelessWidget {
  const LibraryCard({super.key, required this.profile, required this.palette});
  final ReaderProfile profile;
  final AppPalette palette;

  static const _size = Size(480, 300);

  @override
  Widget build(BuildContext context) {
    // Deep enough for white text in every theme.
    final seed = HSLColor.fromColor(palette.seed);
    final hsl = seed.withSaturation(seed.saturation.clamp(0, 0.7));
    Color shade(double l) => hsl.withLightness(l).toColor();
    final text = Theme.of(context).textTheme;
    final small = text.labelSmall!.copyWith(
      color: Colors.white.withValues(alpha: 0.8),
      fontSize: 11,
      letterSpacing: 0.4,
    );
    final number = profile.cardNumber;
    final grouped = number.isEmpty
        ? '•••• •••• ••••'
        : number.replaceAllMapped(RegExp(r'\d{4}(?=\d)'), (m) => '${m[0]} ');

    return Semantics(
      container: true,
      label: 'Library card of ${profile.displayName}, number $grouped',
      child: MediaQuery.withNoTextScaling(
        child: FittedBox(
          child: Container(
            width: _size.width,
            height: _size.height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [shade(0.31), shade(0.17)],
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ThemeMotif(
                    palette: palette,
                    ink: Colors.white.withValues(alpha: 0.1),
                    wash: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.auto_stories_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Libris',
                            style: text.titleLarge!.copyWith(
                              color: Colors.white,
                              fontSize: 22,
                            ),
                          ),
                          const Spacer(),
                          Text('Library card', style: small),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: AvatarCircle(profile.avatar, size: 82),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.headlineSmall!.copyWith(
                                    color: Colors.white,
                                    fontSize: 27,
                                  ),
                                ),
                                Text(
                                  '@${profile.username}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium!.copyWith(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Member since ${MaterialLocalizations.of(context).formatMonthYear(profile.joined)}',
                                  style: small,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  grouped,
                                  style: text.titleMedium!.copyWith(
                                    color: Colors.white,
                                    fontSize: 17,
                                    letterSpacing: 1.2,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (number.isNotEmpty)
                            Container(
                              color: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              child: CustomPaint(
                                size: const Size(150, 38),
                                painter: _Barcode(number),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Interleaved 2 of 5: a standard barcode for an even number of digits.
class _Barcode extends CustomPainter {
  _Barcode(this.digits);
  final String digits;

  static const _wide = [
    '00110', '10001', '01001', '11000', '00101', //
    '10100', '01100', '00011', '10010', '01010',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final widths = <double>[1, 1, 1, 1]; // start
    double w(String bit) => bit == '1' ? 2.5 : 1;
    for (var i = 0; i + 1 < digits.length; i += 2) {
      final bars = _wide[int.parse(digits[i])];
      final gaps = _wide[int.parse(digits[i + 1])];
      for (var k = 0; k < 5; k++) {
        widths
          ..add(w(bars[k]))
          ..add(w(gaps[k]));
      }
    }
    widths.addAll([2.5, 1, 1]); // stop
    final unit = size.width / widths.fold(0.0, (a, b) => a + b);
    final ink = Paint()..color = Colors.black;
    var x = 0.0;
    for (var i = 0; i < widths.length; i++) {
      final width = widths[i] * unit;
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, width, size.height), ink);
      }
      x += width;
    }
  }

  @override
  bool shouldRepaint(_Barcode old) => old.digits != digits;
}
