import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/local_catalog.dart';
import '../data/taxonomy_rules.dart';
import '../state/providers.dart';
import 'taxonomy_style.dart';
import 'theme/backdrop.dart';
import 'widgets/book_widgets.dart';

/// Every book in one genre, theme or era (or the whole library).
class BrowsePage extends ConsumerStatefulWidget {
  const BrowsePage({super.key, required this.facet});

  /// "genre:mystery", "theme:love", "era:c19" or "all".
  final String facet;

  @override
  ConsumerState<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends ConsumerState<BrowsePage> {
  BookSort _sort = BookSort.popular;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((s) => s.language));
    final ref_ = FacetRef.parse(widget.facet);
    final facet = ref_ == null ? null : facetById(ref_.kind, ref_.id);
    final style = ref_ == null ? null : styleFor(ref_.kind, ref_.id);
    final kindLabel = switch (ref_?.kind) {
      'genre' => 'Genre',
      'theme' => 'Theme',
      'era' => 'Era',
      _ => 'Library',
    };
    final text = Theme.of(context).textTheme;
    final colors =
        style?.gradient(Theme.of(context).brightness) ??
        [
          Theme.of(context).colorScheme.primary,
          Theme.of(context).colorScheme.tertiary,
        ];

    final banner = Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  kindLabel.toUpperCase(),
                  style: text.labelMedium?.copyWith(
                    color: Colors.white70,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  facet?.label ?? 'All books',
                  style: text.headlineMedium?.copyWith(color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  facet?.blurb ??
                      'Everything in the library, most popular first',
                  style: text.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          if (style != null)
            Icon(
              style.icon,
              size: 64,
              color: Colors.white.withValues(alpha: 0.85),
            ),
        ],
      ),
    );

    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 0),
      child: Row(
        children: [
          const Spacer(),
          const Icon(Icons.sort_rounded, size: 20),
          const SizedBox(width: 8),
          DropdownButton<BookSort>(
            value: _sort,
            underline: const SizedBox.shrink(),
            borderRadius: BorderRadius.circular(14),
            onChanged: (v) => setState(() => _sort = v ?? BookSort.popular),
            items: [
              for (final s in BookSort.values)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
          ),
        ],
      ),
    );

    return PageBackdrop(
      child: Scaffold(
        appBar: AppBar(),
        body: MaxWidth(
          width: 1400,
          child: CatalogGrid(
            header: Column(children: [banner, controls]),
            sort: _sort,
            query: (
              search: '',
              facet: ref_ == null ? '' : widget.facet,
              language: lang,
            ),
          ),
        ),
      ),
    );
  }
}
