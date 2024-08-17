import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// How strongly the themed background pattern shows.
enum PatternStrength {
  off('Off', 0),
  subtle('Subtle', 1),
  visible('Visible', 1.9);

  const PatternStrength(this.label, this.factor);
  final String label;
  final double factor;
}

/// Which backdrop the current theme uses (stored on ThemeData).
@immutable
class BackdropStyle extends ThemeExtension<BackdropStyle> {
  const BackdropStyle({required this.palette, required this.strength});
  final AppPalette palette;
  final PatternStrength strength;

  @override
  BackdropStyle copyWith({AppPalette? palette, PatternStrength? strength}) =>
      BackdropStyle(
        palette: palette ?? this.palette,
        strength: strength ?? this.strength,
      );

  @override
  BackdropStyle lerp(BackdropStyle? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

/// Paints the current theme's backdrop behind [child]. Wrap each reader
/// page (whose Scaffold is transparent) in this.
class PageBackdrop extends StatelessWidget {
  const PageBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).extension<BackdropStyle>();
    if (style == null) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: child,
      );
    }
    return ThemedBackdrop(
      palette: style.palette,
      strength: style.strength,
      child: child,
    );
  }
}

/// A faded, abstract background in the colours of the reader's theme:
/// ferns for Forest, waves for Ocean, and so on. Drawn tone-on-tone (a
/// slightly deeper shade of the background) so it never competes with
/// the content above it.
class ThemedBackdrop extends StatelessWidget {
  const ThemedBackdrop({
    super.key,
    required this.palette,
    required this.strength,
    required this.child,
  });
  final AppPalette palette;
  final PatternStrength strength;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: scheme.surface),
        if (strength != PatternStrength.off)
          RepaintBoundary(
            child: CustomPaint(
              painter: _MotifPainter(
                motif: palette,
                // Tone-on-tone: the theme colour at low opacity over the background.
                ink: scheme.primary.withValues(
                  alpha: (dark ? 0.075 : 0.065) * strength.factor,
                ),
                wash: palette.seed.withValues(
                  alpha: (dark ? 0.16 : 0.2) * strength.factor,
                ),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

/// Just a theme's pattern, in any colour (used on the library card).
class ThemeMotif extends StatelessWidget {
  const ThemeMotif({
    super.key,
    required this.palette,
    required this.ink,
    required this.wash,
  });
  final AppPalette palette;
  final Color ink;
  final Color wash;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MotifPainter(motif: palette, ink: ink, wash: wash),
  );
}

class _MotifPainter extends CustomPainter {
  _MotifPainter({required this.motif, required this.ink, required this.wash});
  final AppPalette motif;
  final Color ink;
  final Color wash;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Soft colour washes in two corners for depth.
    final r = size.longestSide * 0.6;
    for (final c in [Offset(size.width, 0), Offset(0, size.height)]) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [wash, wash.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    final rnd = math.Random(motif.index * 7919 + 17); // same layout every time
    final fill = Paint()..color = ink;
    final stroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2;
    final unit = (size.shortestSide / 9).clamp(48.0, 140.0);

    switch (motif) {
      case AppPalette.forest:
        _scatter(
          size,
          rnd,
          unit * 2.6,
          (o, s, a) => _fern(canvas, o, s * unit * 1.9, a, stroke, fill),
        );
      case AppPalette.ocean:
        _waves(canvas, size, unit, stroke, fill);
      case AppPalette.ember:
        _scatter(
          size,
          rnd,
          unit * 2.4,
          (o, s, a) => _flame(canvas, o, s * unit, fill),
        );
        _sparks(canvas, size, rnd, unit, fill);
      case AppPalette.rose:
        _scatter(
          size,
          rnd,
          unit * 2.1,
          (o, s, a) => _petal(canvas, o, s * unit * 0.9, a, fill),
        );
        _scatter(
          size,
          rnd,
          unit * 4.2,
          (o, s, a) => _rose(canvas, o, s * unit * 0.8, stroke),
        );
      case AppPalette.violet:
        _stars(canvas, size, rnd, unit, fill, stroke);
      case AppPalette.gold:
        _sunburst(canvas, size, unit, fill, stroke);
      case AppPalette.teal:
        _bubbles(canvas, size, rnd, unit);
      case AppPalette.slate:
        _mountains(canvas, size, rnd, unit, fill);
      case AppPalette.sakura:
        _scatter(
          size,
          rnd,
          unit * 2.2,
          (o, s, a) => _blossom(canvas, o, s * unit * 0.55, a, fill),
        );
        _scatter(
          size,
          rnd,
          unit * 1.6,
          (o, s, a) => _petal(canvas, o, s * unit * 0.35, a, fill),
        );
      case AppPalette.lavender:
        _scatter(
          size,
          rnd,
          unit * 1.9,
          (o, s, a) => _sprig(canvas, o, s * unit * 1.6, a * 0.5, stroke, fill),
        );
      case AppPalette.desert:
        _dunes(canvas, size, unit, fill, stroke);
        _sparks(canvas, size, rnd, unit * 1.6, fill);
      case AppPalette.autumn:
        _scatter(
          size,
          rnd,
          unit * 2.0,
          (o, s, a) => _leaf(canvas, o, s * unit * 0.8, a * 2, fill, stroke),
        );
      case AppPalette.frost:
        _scatter(
          size,
          rnd,
          unit * 2.2,
          (o, s, a) => _snowflake(canvas, o, s * unit * 0.6, a, stroke),
        );
        _sparks(canvas, size, rnd, unit * 1.3, fill);
      case AppPalette.coffee:
        _scatter(
          size,
          rnd,
          unit * 1.7,
          (o, s, a) => _bean(canvas, o, s * unit * 0.45, a * 2, fill, stroke),
        );
      case AppPalette.sky:
        _scatter(
          size,
          rnd,
          unit * 3.4,
          (o, s, a) => _cloud(canvas, o, s * unit * 0.9, fill),
        );
    }
  }

  /// Places motifs on a jittered grid so they spread evenly without
  /// looking like wallpaper.
  void _scatter(
    Size size,
    math.Random rnd,
    double cell,
    void Function(Offset, double scale, double angle) draw,
  ) {
    for (var y = -cell * 0.5; y < size.height + cell; y += cell) {
      for (var x = -cell * 0.5; x < size.width + cell; x += cell) {
        final o = Offset(
          x + (rnd.nextDouble() - 0.5) * cell * 0.8,
          y + (rnd.nextDouble() - 0.5) * cell * 0.8,
        );
        draw(
          o,
          0.7 + rnd.nextDouble() * 0.6,
          (rnd.nextDouble() - 0.5) * math.pi * 0.9,
        );
      }
    }
  }

  // ---- forest -----------------------------------------------------------------

  void _fern(
    Canvas canvas,
    Offset base,
    double length,
    double angle,
    Paint stroke,
    Paint fill,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    // Curved stem.
    final stem = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(length * 0.18, -length * 0.5, 0, -length);
    canvas.drawPath(stem, stroke);
    // Leaflets shrinking toward the tip, alternating sides.
    const n = 11;
    for (var i = 1; i < n; i++) {
      final t = i / n;
      final p = _quad(
        Offset.zero,
        Offset(length * 0.18, -length * 0.5),
        Offset(0, -length),
        t,
      );
      final leaf = length * 0.22 * (1 - t * 0.85);
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(side * (math.pi / 2.6) - 0.15);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(0, -leaf / 2),
            width: leaf * 0.34,
            height: leaf,
          ),
          fill,
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }

  Offset _quad(Offset a, Offset b, Offset c, double t) => Offset(
    (1 - t) * (1 - t) * a.dx + 2 * (1 - t) * t * b.dx + t * t * c.dx,
    (1 - t) * (1 - t) * a.dy + 2 * (1 - t) * t * b.dy + t * t * c.dy,
  );

  // ---- ocean ------------------------------------------------------------------

  void _waves(Canvas canvas, Size size, double unit, Paint stroke, Paint fill) {
    final rows = (size.height / (unit * 1.1)).ceil() + 1;
    final thin = Paint()
      ..color = stroke.color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.6;
    for (var r = 0; r < rows; r++) {
      final y = r * unit * 1.1;
      final amp = unit * (0.14 + 0.06 * math.sin(r * 1.3));
      final len = unit * (2.4 + (r % 3) * 0.5);
      final phase = r * 1.7;
      double crest(double x) =>
          y + math.sin(x / len * 2 * math.pi + phase) * amp;

      if (r.isEven) {
        // A swell: wavy on both edges, thicker in the middle of each wave,
        // so it reads as water rather than a stripe.
        double trough(double x) =>
            crest(x) +
            unit *
                (0.16 +
                    0.1 * (1 + math.sin(x / len * 2 * math.pi + phase + 1.2)));
        final band = Path()..moveTo(0, crest(0));
        for (var x = 0.0; x <= size.width + 6; x += 6) {
          band.lineTo(x, crest(x));
        }
        for (var x = size.width + 6; x >= 0; x -= 6) {
          band.lineTo(x, trough(x));
        }
        band.close();
        canvas.drawPath(band, fill);
      } else {
        // A thin line with gaps, like foam on the surface.
        for (var start = 0.0; start < size.width; start += len * 1.4) {
          final seg = Path()..moveTo(start, crest(start));
          for (
            var x = start;
            x <= start + len * 0.9 && x <= size.width;
            x += 6
          ) {
            seg.lineTo(x, crest(x));
          }
          canvas.drawPath(seg, thin);
        }
      }
    }
  }

  // ---- ember ------------------------------------------------------------------

  void _flame(Canvas canvas, Offset o, double s, Paint fill) {
    final p = Path()
      ..moveTo(o.dx, o.dy - s)
      ..cubicTo(
        o.dx + s * 0.55,
        o.dy - s * 0.45,
        o.dx + s * 0.45,
        o.dy + s * 0.15,
        o.dx,
        o.dy + s * 0.3,
      )
      ..cubicTo(
        o.dx - s * 0.45,
        o.dy + s * 0.15,
        o.dx - s * 0.5,
        o.dy - s * 0.3,
        o.dx - s * 0.12,
        o.dy - s * 0.55,
      )
      ..cubicTo(
        o.dx - s * 0.05,
        o.dy - s * 0.3,
        o.dx + s * 0.05,
        o.dy - s * 0.65,
        o.dx,
        o.dy - s,
      )
      ..close();
    canvas.drawPath(p, fill);
  }

  void _sparks(
    Canvas canvas,
    Size size,
    math.Random rnd,
    double unit,
    Paint fill,
  ) {
    final count = (size.width * size.height / (unit * unit) * 1.2).round();
    for (var i = 0; i < count; i++) {
      canvas.drawCircle(
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        1.5 + rnd.nextDouble() * unit * 0.05,
        fill,
      );
    }
  }

  // ---- rose -------------------------------------------------------------------

  void _petal(Canvas canvas, Offset o, double s, double angle, Paint fill) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(angle * 2);
    final p = Path()
      ..moveTo(0, -s * 0.5)
      ..cubicTo(s * 0.55, -s * 0.45, s * 0.4, s * 0.45, 0, s * 0.5)
      ..cubicTo(-s * 0.3, s * 0.3, -s * 0.45, -s * 0.3, 0, -s * 0.5)
      ..close();
    canvas.drawPath(p, fill);
    canvas.restore();
  }

  void _rose(Canvas canvas, Offset o, double s, Paint stroke) {
    final path = Path();
    for (var t = 0.0; t < math.pi * 7; t += 0.12) {
      final r = s * 0.06 * t;
      final pt = o + Offset(math.cos(t) * r, math.sin(t) * r);
      t == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(path, stroke);
  }

  // ---- violet -----------------------------------------------------------------

  void _stars(
    Canvas canvas,
    Size size,
    math.Random rnd,
    double unit,
    Paint fill,
    Paint stroke,
  ) {
    final count = (size.width * size.height / (unit * unit) * 0.9).round();
    final pts = <Offset>[];
    for (var i = 0; i < count; i++) {
      final o = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      pts.add(o);
      final s = unit * (0.06 + rnd.nextDouble() * (i % 7 == 0 ? 0.35 : 0.1));
      // Four-point sparkle.
      final p = Path()
        ..moveTo(o.dx, o.dy - s)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + s, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + s)
        ..quadraticBezierTo(o.dx, o.dy, o.dx - s, o.dy)
        ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - s)
        ..close();
      canvas.drawPath(p, fill);
    }
    // A few faint constellation lines.
    final line = Paint()
      ..color = stroke.color
      ..strokeWidth = 1;
    for (var i = 0; i + 1 < pts.length; i += 6) {
      if ((pts[i] - pts[i + 1]).distance < unit * 3) {
        canvas.drawLine(pts[i], pts[i + 1], line);
      }
    }
  }

  // ---- gold -------------------------------------------------------------------

  void _sunburst(
    Canvas canvas,
    Size size,
    double unit,
    Paint fill,
    Paint stroke,
  ) {
    final centre = Offset(size.width * 0.92, -unit * 0.5);
    final reach = size.longestSide * 1.5;
    // Rays cover a lot of area, so they're drawn lighter than other motifs
    // and narrower (a third of each slice instead of half).
    final soft = Paint()
      ..color = fill.color.withValues(alpha: fill.color.a * 0.55);
    const rays = 48;
    for (var i = 0; i < rays; i += 3) {
      final a1 = i / rays * math.pi * 2;
      final a2 = (i + 1) / rays * math.pi * 2;
      final p = Path()
        ..moveTo(centre.dx, centre.dy)
        ..lineTo(
          centre.dx + math.cos(a1) * reach,
          centre.dy + math.sin(a1) * reach,
        )
        ..lineTo(
          centre.dx + math.cos(a2) * reach,
          centre.dy + math.sin(a2) * reach,
        )
        ..close();
      canvas.drawPath(p, soft);
    }
    for (var r = unit * 1.4; r < reach; r += unit * 1.6) {
      canvas.drawCircle(centre, r, stroke);
    }
  }

  // ---- teal -------------------------------------------------------------------

  /// Streams of bubbles rising and growing toward the surface, plus a few
  /// large ones drifting alone.
  void _bubbles(Canvas canvas, Size size, math.Random rnd, double unit) {
    final streams = (size.width / (unit * 2.6)).ceil();
    for (var i = 0; i < streams; i++) {
      final x = (i + 0.2 + rnd.nextDouble() * 0.6) * size.width / streams;
      final sway = rnd.nextDouble() * math.pi * 2;
      var y = size.height * (0.75 + rnd.nextDouble() * 0.35);
      final top = size.height * rnd.nextDouble() * 0.45;
      var r = unit * 0.05;
      while (y > top) {
        final wobble = math.sin(y / unit * 1.4 + sway) * unit * 0.35;
        _bubble(
          canvas,
          Offset(x + wobble, y),
          r * (0.7 + rnd.nextDouble() * 0.6),
        );
        r = math.min(r * 1.16, unit * 0.34);
        y -= r * 2.4 + rnd.nextDouble() * unit * 0.55;
      }
    }
    final large = (size.width * size.height / (unit * unit * 22)).ceil();
    for (var i = 0; i < large; i++) {
      _bubble(
        canvas,
        Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        unit * (0.5 + rnd.nextDouble() * 0.45),
      );
    }
  }

  void _bubble(Canvas canvas, Offset o, double r) {
    final rect = Rect.fromCircle(center: o, radius: r);
    Color tone(double f) => ink.withValues(alpha: (ink.a * f).clamp(0, 1));
    // Clear in the middle, with the film thickening toward the rim.
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [tone(0.15), tone(0.3), tone(1.3), tone(3)],
          stops: const [0, 0.62, 0.9, 1],
        ).createShader(rect),
    );
    if (r < 3) return;
    // Light from the top left: a soft window reflection and a sharp glint,
    // and the same light bouncing off the inside of the far edge.
    Paint light(double f, double width) => Paint()
      ..color = Colors.white.withValues(alpha: (ink.a * f).clamp(0, 0.55))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    canvas
      ..drawArc(
        rect.deflate(r * 0.22),
        math.pi * 1.08,
        math.pi * 0.36,
        false,
        light(9, r * 0.13),
      )
      ..drawArc(
        rect.deflate(r * 0.14),
        math.pi * 0.14,
        math.pi * 0.3,
        false,
        light(5, r * 0.06),
      )
      ..drawCircle(
        o + Offset(r * 0.2, r * -0.74),
        r * 0.06,
        Paint()..color = light(10, 1).color,
      );
  }

  // ---- slate ------------------------------------------------------------------

  void _mountains(
    Canvas canvas,
    Size size,
    math.Random rnd,
    double unit,
    Paint fill,
  ) {
    // Layered ridges rising from the bottom, plus a faint far range up top.
    for (var layer = 0; layer < 3; layer++) {
      final baseY = size.height - layer * unit * 1.3;
      final peak = unit * (2.6 - layer * 0.5);
      final p = Path()..moveTo(0, size.height);
      var x = -unit;
      p.lineTo(x, baseY);
      while (x < size.width + unit) {
        final w = unit * (1.2 + rnd.nextDouble() * 1.8);
        p.lineTo(x + w / 2, baseY - peak * (0.5 + rnd.nextDouble() * 0.5));
        x += w;
        p.lineTo(x, baseY - peak * rnd.nextDouble() * 0.25);
      }
      p
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(p, fill);
    }
    final far = Path()..moveTo(0, unit * 2.2);
    var x = 0.0;
    while (x < size.width) {
      final w = unit * (1.5 + rnd.nextDouble() * 2);
      far.lineTo(x + w / 2, unit * (0.8 + rnd.nextDouble() * 0.8));
      x += w;
      far.lineTo(x, unit * 2.2);
    }
    canvas.drawPath(
      far,
      Paint()
        ..color = fill.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  // ---- sakura ------------------------------------------------------------------

  void _blossom(Canvas canvas, Offset o, double r, double angle, Paint fill) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(angle);
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.rotate(i * math.pi * 2 / 5);
      // Petal with the little notch cherry blossoms have at the tip.
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(r * 0.55, -r * 0.25, r * 0.45, -r * 0.95, r * 0.12, -r)
        ..lineTo(0, -r * 0.86)
        ..lineTo(-r * 0.12, -r)
        ..cubicTo(-r * 0.45, -r * 0.95, -r * 0.55, -r * 0.25, 0, 0)
        ..close();
      canvas.drawPath(p, fill);
      canvas.restore();
    }
    canvas.restore();
  }

  // ---- lavender ----------------------------------------------------------------

  void _sprig(
    Canvas canvas,
    Offset base,
    double length,
    double angle,
    Paint stroke,
    Paint fill,
  ) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    canvas.drawLine(Offset.zero, Offset(0, -length), stroke);
    // Buds clustered along the top half, smaller toward the tip.
    for (var i = 0; i < 9; i++) {
      final t = 0.45 + i * 0.06;
      final y = -length * t;
      final bud = length * 0.07 * (1.1 - (t - 0.45));
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(side * bud * 0.45, y);
        canvas.rotate(side * 0.5);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: bud * 0.8,
            height: bud * 1.5,
          ),
          fill,
        );
        canvas.restore();
      }
    }
    // Two thin leaves near the base.
    for (final side in [-1.0, 1.0]) {
      final leaf = Path()
        ..moveTo(0, -length * 0.15)
        ..quadraticBezierTo(
          side * length * 0.12,
          -length * 0.25,
          side * length * 0.05,
          -length * 0.42,
        );
      canvas.drawPath(leaf, stroke);
    }
    canvas.restore();
  }

  // ---- desert ------------------------------------------------------------------

  void _dunes(Canvas canvas, Size size, double unit, Paint fill, Paint stroke) {
    final layers = (size.height / (unit * 1.6)).ceil() + 1;
    for (var l = 0; l < layers; l++) {
      final base = l * unit * 1.6 + unit;
      final len = unit * (4 + (l % 3));
      final phase = l * 2.1;
      double ridge(double x) =>
          base +
          math.sin(x / len * 2 * math.pi + phase) * unit * 0.35 +
          math.sin(x / (len * 0.37) + phase) * unit * 0.08;
      final dune = Path()..moveTo(0, ridge(0));
      for (var x = 0.0; x <= size.width + 8; x += 8) {
        dune.lineTo(x, ridge(x));
      }
      dune
        ..lineTo(size.width, base + unit * 0.9)
        ..lineTo(0, base + unit * 0.9)
        ..close();
      if (l.isEven) {
        canvas.drawPath(dune, fill);
      } else {
        // Wind lines on the alternate dunes.
        final line = Path()..moveTo(0, ridge(0) + unit * 0.2);
        for (var x = 0.0; x <= size.width + 8; x += 8) {
          line.lineTo(x, ridge(x) + unit * 0.2);
        }
        canvas.drawPath(line, stroke);
      }
    }
  }

  // ---- autumn ------------------------------------------------------------------

  void _leaf(
    Canvas canvas,
    Offset o,
    double s,
    double angle,
    Paint fill,
    Paint stroke,
  ) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(angle);
    final p = Path()
      ..moveTo(0, -s)
      ..cubicTo(s * 0.65, -s * 0.55, s * 0.55, s * 0.35, 0, s * 0.7)
      ..cubicTo(-s * 0.55, s * 0.35, -s * 0.65, -s * 0.55, 0, -s)
      ..close();
    canvas.drawPath(p, fill);
    // Stem and centre vein.
    final vein = Paint()
      ..color = fill.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, s * 0.7), Offset(0, s * 1.05), vein);
    canvas.restore();
  }

  // ---- frost -------------------------------------------------------------------

  void _snowflake(
    Canvas canvas,
    Offset o,
    double r,
    double angle,
    Paint stroke,
  ) {
    final p = Paint()
      ..color = stroke.color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8;
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(angle);
    for (var i = 0; i < 6; i++) {
      canvas.save();
      canvas.rotate(i * math.pi / 3);
      canvas.drawLine(Offset.zero, Offset(0, -r), p);
      for (final t in [0.45, 0.72]) {
        final b = r * (1 - t) * 0.6;
        canvas.drawLine(Offset(0, -r * t), Offset(-b, -r * t - b), p);
        canvas.drawLine(Offset(0, -r * t), Offset(b, -r * t - b), p);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  // ---- coffee ------------------------------------------------------------------

  void _bean(
    Canvas canvas,
    Offset o,
    double r,
    double angle,
    Paint fill,
    Paint stroke,
  ) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(angle);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: r * 1.4,
      height: r * 2,
    );
    // Two halves with a gap down the middle, like the bean's crease.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-r, -r * 1.1, -r * 0.06, r * 1.1));
    canvas.drawOval(rect, fill);
    canvas.restore();
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(r * 0.06, -r * 1.1, r, r * 1.1));
    canvas.drawOval(rect, fill);
    canvas.restore();
    canvas.restore();
  }

  // ---- sky ---------------------------------------------------------------------

  void _cloud(Canvas canvas, Offset o, double s, Paint fill) {
    final p = Path()
      ..addOval(
        Rect.fromCircle(
          center: o + Offset(-s * 0.55, s * 0.1),
          radius: s * 0.42,
        ),
      )
      ..addOval(
        Rect.fromCircle(center: o + Offset(0, -s * 0.15), radius: s * 0.58),
      )
      ..addOval(
        Rect.fromCircle(
          center: o + Offset(s * 0.6, s * 0.05),
          radius: s * 0.45,
        ),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(o.dx - s * 0.95, o.dy, o.dx + s * 1.05, o.dy + s * 0.5),
          Radius.circular(s * 0.25),
        ),
      );
    // Union, so overlapping puffs don't show darker seams.
    canvas.saveLayer(p.getBounds().inflate(2), Paint());
    canvas.drawPath(p, Paint()..color = fill.color.withValues(alpha: 1));
    canvas.drawRect(
      p.getBounds().inflate(2),
      Paint()
        ..color = fill.color
        ..blendMode = BlendMode.srcIn,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MotifPainter old) =>
      old.motif != motif || old.ink != ink || old.wash != wash;
}
