import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/taxonomy_rules.dart';
import '../../state/providers.dart';
import '../taxonomy_style.dart';

/// Bottom sheet where readers pick their favourite genres.
Future<void> showGenrePicker(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _GenrePicker(),
    );

class _GenrePicker extends ConsumerStatefulWidget {
  const _GenrePicker();

  @override
  ConsumerState<_GenrePicker> createState() => _GenrePickerState();
}

class _GenrePickerState extends ConsumerState<_GenrePicker> {
  late final Set<String> _picked = ref
      .read(settingsProvider)
      .favouriteGenres
      .toSet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Your favourite genres', style: text.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'They’ll appear first on your home page. Pick as many as you like.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final g in genres)
                      FilterChip(
                        avatar: Icon(
                          styleFor('genre', g.id).icon,
                          size: 18,
                          color: styleFor('genre', g.id).color,
                        ),
                        label: Text(g.label),
                        selected: _picked.contains(g.id),
                        onSelected: (on) => setState(
                          () => on ? _picked.add(g.id) : _picked.remove(g.id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton(
                  onPressed: () => setState(_picked.clear),
                  child: const Text('Clear'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    // Keep the catalogue's order rather than tap order.
                    final ordered = [
                      for (final g in genres)
                        if (_picked.contains(g.id)) g.id,
                    ];
                    ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(favouriteGenres: ordered));
                    Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
