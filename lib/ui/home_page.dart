import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/taxonomy_rules.dart';
import '../models/book.dart';
import '../models/library_entry.dart';
import '../state/account.dart';
import '../state/providers.dart';
import 'avatars.dart';
import 'taxonomy_style.dart';
import 'widgets/book_widgets.dart';
import 'widgets/genre_picker.dart';

/// Genres shown on the home page until the reader picks their own.
const defaultHomeGenres = [
  'mystery',
  'romance',
  'scifi',
  'adventure',
  'fantasy',
  'horror',
];

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final profile = ref.watch(accountProvider.select((a) => a.profile));
    final reading = ref.watch(continueReadingProvider);
    final hidden = ref.watch(hiddenBooksProvider).value ?? const <int>{};
    final shared = (ref.watch(sharedBooksProvider).value ?? const <Book>[])
        .where((b) => !hidden.contains(b.id))
        .toList();
    final mine = ref.watch(personalUploadsProvider);
    final favourites = settings.favouriteGenres.isEmpty
        ? defaultHomeGenres
        : settings.favouriteGenres;
    final lang = settings.language;
    final counts =
        ref.watch(facetCountsProvider).value ?? const <String, int>{};

    final sections = <Widget>[
      _Greeting(
        name: profile?.displayName ?? settings.readerName,
        avatar: profile?.avatar,
      ),
      if (reading.isNotEmpty) _ContinueReading(entries: reading),
      if (settings.favouriteGenres.isEmpty) const _PickGenresCard(),
      if (shared.isNotEmpty) ...[
        const SectionTitle(
          'New in the library',
          subtitle: 'Recently added by your librarian',
        ),
        BookRow(books: shared),
      ],
      if (mine.isNotEmpty) ...[
        SectionTitle('Your uploads', onMore: () => context.go('/library')),
        BookRow(books: mine),
      ],
      _QueryRow(
        title: 'Trending classics',
        subtitle: 'What readers are opening most',
        query: (search: '', facet: '', language: lang),
      ),
      SectionTitle('Browse genres', onMore: () => context.go('/explore')),
      _TileStrip(kind: 'genre', facets: genres, counts: counts),
      for (final g in favourites.take(8))
        if (facetById('genre', g) case final f?)
          _QueryRow(
            title: f.label,
            subtitle: f.blurb,
            query: (search: '', facet: 'genre:$g', language: lang),
          ),
      const SectionTitle(
        'Explore by theme',
        subtitle: 'Find books about what moves you',
      ),
      _TileStrip(kind: 'theme', facets: themes, counts: counts),
      const SectionTitle(
        'Travel through time',
        subtitle: 'Books by the era they were written',
      ),
      _TileStrip(kind: 'era', facets: eras, counts: counts, tileWidth: 190),
      const SizedBox(height: 40),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: MaxWidth(
          width: 1400,
          child: ListView.builder(
            itemCount: sections.length,
            itemBuilder: (_, i) => sections[i],
          ),
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.name, this.avatar});
  final String name;
  final String? avatar;

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final hello = hour < 5
        ? 'Reading late'
        : hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.trim().isEmpty
                          ? '$hello 👋'
                          : '$hello, ${name.trim()} 👋',
                      style: text.titleMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'What will you read today?',
                      style: text.headlineMedium,
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Library card',
                onPressed: () => context.go('/card'),
                icon: avatar != null
                    ? AvatarCircle(avatar!, size: 40)
                    : name.trim().isEmpty
                    ? const Icon(Icons.person_rounded)
                    : Text(
                        name.trim()[0].toUpperCase(),
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Search pill → Explore.
          Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => context.go('/explore?focus=1'),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Text(
                      'Search 78,000+ books and authors',
                      style: text.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinueReading extends StatelessWidget {
  const _ContinueReading({required this.entries});
  final List<LibraryEntry> entries;

  @override
  Widget build(BuildContext context) {
    final first = entries.first;
    final text = Theme.of(context).textTheme;
    final style = coverStyleFor(first.book.genres, first.book.id);
    final colors = style.gradient(Brightness.dark);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Continue reading'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colors,
                ),
              ),
              child: InkWell(
                onTap: () => context.push('/read/${first.book.id}'),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      BookCover(book: first.book, width: 92),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              first.book.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleLarge?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              first.book.authorLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium?.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 14),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: first.progress,
                                minHeight: 6,
                                color: Colors.white,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${(first.progress * 100).round()}% read',
                              style: text.labelMedium?.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: colors.last,
                              ),
                              onPressed: () =>
                                  context.push('/read/${first.book.id}'),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Resume'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (entries.length > 1) ...[
          const SizedBox(height: 8),
          BookRow(books: [for (final e in entries.skip(1)) e.book]),
        ],
      ],
    );
  }
}

class _PickGenresCard extends StatelessWidget {
  const _PickGenresCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Card(
        color: scheme.tertiaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Icon(
                Icons.tune_rounded,
                color: scheme.onTertiaryContainer,
                size: 32,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Make it yours',
                      style: text.titleMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Pick your favourite genres and we’ll put them first.',
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: () => showGenrePicker(context),
                child: const Text('Choose'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QueryRow extends ConsumerWidget {
  const _QueryRow({required this.title, required this.query, this.subtitle});
  final String title;
  final String? subtitle;
  final CatalogQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(catalogResultsProvider(query));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(
          title,
          subtitle: subtitle,
          onMore: () => context.push(
            Uri(
              path: '/browse',
              queryParameters: {'f': query.facet.isEmpty ? 'all' : query.facet},
            ).toString(),
          ),
        ),
        switch (results) {
          AsyncData(:final value) => BookRow(books: value.take(24).toList()),
          AsyncError(:final error) => ErrorRetry(
            error: error,
            onRetry: () => ref.invalidate(catalogResultsProvider(query)),
          ),
          _ => SizedBox(
            height: bookRowHeight(ref),
            child: const Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }
}

class _TileStrip extends StatelessWidget {
  const _TileStrip({
    required this.kind,
    required this.facets,
    required this.counts,
    this.tileWidth = 160,
  });
  final String kind;
  final List<Facet> facets;
  final Map<String, int> counts;
  final double tileWidth;

  @override
  Widget build(BuildContext context) {
    final visible = facets
        .where((f) => counts.isEmpty || (counts['$kind:${f.id}'] ?? 0) > 0)
        .toList();
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) => FacetTile(
          kind: kind,
          id: visible[i].id,
          label: visible[i].label,
          count: counts['$kind:${visible[i].id}'],
          width: tileWidth,
          height: 104,
        ),
      ),
    );
  }
}
