import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../config.dart';
import '../../models/book.dart';
import '../../state/providers.dart';
import '../taxonomy_style.dart';

/// A book cover: the real scanned cover when there is one, otherwise a
/// designed cover in the colours of the book's genre.
class BookCover extends ConsumerWidget {
  const BookCover({
    super.key,
    required this.book,
    this.width,
    this.radius = 10,
  });
  final Book book;
  final double? width;
  final double radius;

  String? _coverUrl(bool designedOnly) => switch (book.source) {
    BookSource.catalog when book.hasCover && !designedOnly =>
      AppConfig.gutenbergCoverUrl(book.id),
    BookSource.shared when book.hasCover && AppConfig.server != null =>
      AppConfig.sharedCoverUrl(book.id),
    _ => null,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final designed = DesignedCover(book: book);
    final url = _coverUrl(
      ref.watch(settingsProvider.select((s) => s.designedCoversOnly)),
    );
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (url != null)
                  Image.network(
                    url,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => designed,
                    frameBuilder: (_, child, frame, sync) => AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: frame == null && !sync ? designed : child,
                    ),
                  )
                else
                  designed,
                // Subtle spine highlight on the left edge.
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.18),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
                if (book.isPdf)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _Badge(
                      book.source == BookSource.personal ? 'MY PDF' : 'PDF',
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

class _Badge extends StatelessWidget {
  const _Badge(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.6,
      ),
    ),
  );
}

/// A cover drawn by the app: genre colours, title, author and an ornament.
class DesignedCover extends StatelessWidget {
  const DesignedCover({super.key, required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final style = coverStyleFor(book.genres, book.id);
    final colors = style.gradient(Brightness.dark);
    const ink = Color(0xFFF7EBD3);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : 140.0;
        final scale = (w / 140).clamp(0.6, 2.2);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -w * 0.18,
                bottom: -w * 0.12,
                child: Icon(
                  style.icon,
                  size: w * 0.75,
                  color: Colors.white.withValues(alpha: 0.10),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  12 * scale,
                  14 * scale,
                  12 * scale,
                  12 * scale,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22 * scale,
                      height: 2,
                      color: ink.withValues(alpha: 0.7),
                    ),
                    SizedBox(height: 10 * scale),
                    Flexible(
                      child: Text(
                        book.title,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.playfairDisplay(
                          color: ink,
                          fontSize: 15 * scale,
                          height: 1.15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      book.authorLine.toUpperCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink.withValues(alpha: 0.85),
                        fontSize: 8.5 * scale,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A cover with title and author underneath; tap to open the book page.
class BookCard extends ConsumerWidget {
  const BookCard({super.key, required this.book, this.width});
  final Book book;
  final double? width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      libraryProvider.select((l) => l[book.id]?.progress ?? 0),
    );
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/book/${book.id}', extra: book),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: 'cover-${book.id}',
                child: BookCover(book: book),
              ),
              if (progress > 0) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                book.authorLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid layout sized by the reader's cover-size setting.
SliverGridDelegate bookGridDelegate(WidgetRef ref) {
  final w = ref.watch(settingsProvider.select((s) => s.coverSize.width));
  final scale = ref.watch(settingsProvider.select((s) => s.textScale));
  return SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: w + 24,
    // cover (2:3) + progress + two-line title + author
    mainAxisExtent: (w + 12) * 1.5 + 92 * scale,
    crossAxisSpacing: 4,
    mainAxisSpacing: 8,
  );
}

/// Height of a horizontal row of book cards.
double bookRowHeight(WidgetRef ref) {
  final w = ref.watch(settingsProvider.select((s) => s.coverSize.width));
  final scale = ref.watch(settingsProvider.select((s) => s.textScale));
  return w * 1.5 + 30 + 80 * scale;
}

/// A horizontal row of book cards.
class BookRow extends ConsumerWidget {
  const BookRow({super.key, required this.books});
  final List<Book> books;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = ref.watch(settingsProvider.select((s) => s.coverSize.width));
    return SizedBox(
      height: bookRowHeight(ref),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: books.length,
        itemBuilder: (_, i) => BookCard(book: books[i], width: w + 12),
      ),
    );
  }
}

/// Grid of every book matching a query. Builds lazily, so tens of
/// thousands of results scroll smoothly.
class CatalogGrid extends ConsumerWidget {
  const CatalogGrid({
    super.key,
    required this.query,
    this.header,
    this.sort = BookSort.popular,
  });
  final CatalogQuery query;
  final Widget? header;
  final BookSort sort;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(catalogResultsProvider(query));
    return CustomScrollView(
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        ...switch (results) {
          AsyncData(:final value) => () {
            final books = sort.apply(value);
            return [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    books.isEmpty
                        ? 'No books found.'
                        : '${thousands(books.length)} book${books.length == 1 ? '' : 's'}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                sliver: SliverGrid.builder(
                  gridDelegate: bookGridDelegate(ref),
                  itemCount: books.length,
                  itemBuilder: (_, i) => BookCard(book: books[i]),
                ),
              ),
            ];
          }(),
          AsyncError(:final error) => [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: ErrorRetry(
                  error: error,
                  onRetry: () => ref.invalidate(localCatalogProvider),
                ),
              ),
            ),
          ],
          _ => [
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
      ],
    );
  }
}

enum BookSort {
  popular('Most popular'),
  title('Title A–Z'),
  author('Author A–Z'),
  oldest('Oldest first'),
  newest('Newest first');

  const BookSort(this.label);
  final String label;

  List<Book> apply(List<Book> books) {
    int year(Book b) =>
        b.authors.firstOrNull?.deathYear ??
        b.authors.firstOrNull?.birthYear ??
        99999;
    String surname(Book b) => b.authors.firstOrNull?.name.toLowerCase() ?? '~';
    return switch (this) {
      BookSort.popular => books,
      BookSort.title => [
        ...books,
      ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
      BookSort.author => [
        ...books,
      ]..sort((a, b) => surname(a).compareTo(surname(b))),
      BookSort.oldest => [...books]..sort((a, b) => year(a).compareTo(year(b))),
      BookSort.newest => [...books]..sort((a, b) => year(b).compareTo(year(a))),
    };
  }
}

/// 12345 -> "12,345"
String thousands(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 10),
          Text(
            'Something went wrong',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '$error',
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          FilledButton.tonalIcon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

/// Centers content and caps its width on large screens.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.width = 1200});
  final Widget child;
  final double width;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

/// Section heading with an optional "See all".
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.onMore});
  final String title;
  final String? subtitle;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleLarge),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: text.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onMore != null)
            TextButton.icon(
              onPressed: onMore,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('See all'),
            ),
        ],
      ),
    );
  }
}

/// A colourful tile for a genre, theme or era.
class FacetTile extends StatelessWidget {
  const FacetTile({
    super.key,
    required this.kind,
    required this.id,
    required this.label,
    this.count,
    this.width,
    this.height = 96,
  });
  final String kind;
  final String id;
  final String label;
  final int? count;
  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = styleFor(kind, id);
    final colors = style.gradient(Theme.of(context).brightness);
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        borderRadius: BorderRadius.circular(18),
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
            onTap: () => context.push(
              Uri(
                path: '/browse',
                queryParameters: {'f': '$kind:$id'},
              ).toString(),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -10,
                  bottom: -14,
                  child: Icon(
                    style.icon,
                    size: height * 0.9,
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(style.icon, color: Colors.white, size: 22),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  height: 1.15,
                                ),
                          ),
                          if (count != null)
                            Text(
                              '${thousands(count!)} books',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 11,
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
