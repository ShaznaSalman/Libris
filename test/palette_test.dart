import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libris/ui/theme/app_theme.dart';

/// Oklab: distances match how different two colours look.
List<double> lab(Color c) {
  double lin(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final l = root(0.4122214708 * r + 0.5363325363 * g + 0.0514459945 * b);
  final m = root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return [
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

double distance(Color a, Color b) {
  final x = lab(a), y = lab(b);
  return 100 *
      math.sqrt(
        [for (var i = 0; i < 3; i++) math.pow(x[i] - y[i], 2)]
            .fold(0.0, (t, v) => t + v),
      );
}

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

void main() {
  for (final b in Brightness.values) {
    test('no two ${b.name} themes look alike', () {
      final close = <String>[];
      for (final x in AppPalette.values) {
        for (final y in AppPalette.values) {
          if (x.index >= y.index) continue;
          final d = distance(x.scheme(b).primary, y.scheme(b).primary);
          if (d < 6) {
            close.add('${x.label}/${y.label} ${d.toStringAsFixed(1)}');
          }
        }
      }
      expect(close, isEmpty);
    });

    test('text is readable in every ${b.name} theme', () {
      final weak = <String>[];
      for (final p in AppPalette.values) {
        final s = p.scheme(b);
        for (final (what, fg, bg) in [
          ('link on page', s.primary, s.surface),
          ('button', s.onPrimary, s.primary),
          ('selected', s.onPrimaryContainer, s.primaryContainer),
          ('text on card', s.onSurfaceVariant, s.surfaceContainerHighest),
        ]) {
          final c = contrast(fg, bg);
          if (c < 4.5) weak.add('${p.label} $what ${c.toStringAsFixed(1)}');
        }
      }
      expect(weak, isEmpty);
    });
  }
}
