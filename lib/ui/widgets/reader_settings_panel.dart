import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../state/providers.dart';

/// Font, size, spacing and colour controls — used in Settings and as a
/// bottom sheet inside the reader.
class ReaderSettingsPanel extends ConsumerWidget {
  const ReaderSettingsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    final text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Page colour', style: text.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final t in ReaderTheme.values)
              _Swatch(
                theme: t,
                selected: s.readerTheme == t,
                onTap: () => update((s) => s.copyWith(readerTheme: t)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Font', style: text.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in ReaderFont.values)
              ChoiceChip(
                label: Text(f.label, style: GoogleFonts.getFont(f.family)),
                selected: s.font == f,
                onSelected: (_) => update((s) => s.copyWith(font: f)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(Icons.text_decrease, size: 18),
            Expanded(
              child: Slider(
                value: s.fontSize,
                min: 13,
                max: 32,
                divisions: 19,
                label: '${s.fontSize.round()}',
                onChanged: (v) => update((s) => s.copyWith(fontSize: v)),
              ),
            ),
            const Icon(Icons.text_increase, size: 22),
          ],
        ),
        Row(
          children: [
            const Icon(Icons.density_small, size: 18),
            Expanded(
              child: Slider(
                value: s.lineHeight,
                min: 1.2,
                max: 2.2,
                divisions: 10,
                label: s.lineHeight.toStringAsFixed(1),
                onChanged: (v) => update((s) => s.copyWith(lineHeight: v)),
              ),
            ),
            const Icon(Icons.density_large, size: 18),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Justify text'),
          value: s.justify,
          onChanged: (v) => update((s) => s.copyWith(justify: v)),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.theme,
    required this.selected,
    required this.onTap,
  });
  final ReaderTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = theme.background ?? scheme.surface;
    final fg = theme.foreground ?? scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: '${theme.label} page colour',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: Text(
                'Aa',
                style: GoogleFonts.literata(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(theme.label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
