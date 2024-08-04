import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/taxonomy_rules.dart';
import '../models/book.dart';
import '../models/library_entry.dart';
import '../state/providers.dart';
import 'report_dialog.dart';
import 'taxonomy_style.dart';
import 'upload_page.dart';
import 'theme/backdrop.dart';
import 'widgets/book_widgets.dart';

class BookDetailPage extends ConsumerWidget {
  const BookDetailPage({super.key, required this.id, this.initial});
  final int id;
  final Book? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (initial != null) return _BookDetail(book: initial!);
    return switch (ref.watch(bookProvider(id))) {
      AsyncData(:final value) => _BookDetail(book: value),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(),
        body: Center(
          child: ErrorRetry(
            error: error,
            onRetry: () => ref.invalidate(bookProvider(id)),
          ),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
    };
  }
}

class _BookDetail extends ConsumerWidget {
  const _BookDetail({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(libraryProvider.select((l) => l[book.id]));
    final downloaded = ref.watch(downloadsProvider).contains(book.id);
    final hidden =
        book.source != BookSource.personal &&
        (ref.watch(hiddenBooksProvider).value ?? const <int>{}).contains(
          book.id,
        );
    final lib = ref.read(libraryProvider.notifier);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 760;

    // Catalogue books: summary and subjects come from the Gutendex API when
    // it's reachable. Uploads carry their own description.
    final extras = book.isCatalog
        ? ref.watch(bookExtrasProvider(book.id)).value
        : null;
    final summary = extras?.summary ?? book.summary;
    final subjects = extras?.subjects ?? const <String>[];
    final downloads = [
      book.downloadCount,
      extras?.downloadCount ?? 0,
    ].reduce((a, b) => a > b ? a : b);
    final style = coverStyleFor(book.genres, book.id);
    final started = entry != null && entry.progress > 0;
    final era = book.era == null ? null : facetById('era', book.era!);

    final cover = Hero(
      tag: 'cover-${book.id}',
      child: BookCover(book: book, width: wide ? 230 : 170, radius: 14),
    );

    final facts = Wrap(
      spacing: 16,
      runSpacing: 6,
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      children: [
        if (downloads > 0)
          _Fact(
            Icons.local_fire_department_rounded,
            '${_compact(downloads)} reads this month',
          ),
        if (book.languages.isNotEmpty)
          _Fact(
            Icons.translate_rounded,
            languages[book.languages.first] ?? book.languages.first,
          ),
        if (era != null) _Fact(Icons.history_rounded, era.label),
        if (book.isPdf) const _Fact(Icons.picture_as_pdf_rounded, 'PDF'),
      ],
    );

    final actions = Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: wide ? WrapAlignment.start : WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: hidden ? null : () => context.push('/read/${book.id}'),
          icon: Icon(
            started ? Icons.play_arrow_rounded : Icons.auto_stories_rounded,
          ),
          label: Text(
            started
                ? 'Continue · ${(entry.progress * 100).round()}%'
                : 'Start reading',
          ),
        ),
        _ShelfButton(book: book, shelf: entry?.shelf ?? Shelf.none),
        IconButton.filledTonal(
          tooltip: entry?.favorite == true
              ? 'Remove from favourites'
              : 'Add to favourites',
          isSelected: entry?.favorite == true,
          selectedIcon: const Icon(
            Icons.favorite_rounded,
            color: Colors.redAccent,
          ),
          icon: const Icon(Icons.favorite_border_rounded),
          onPressed: () => lib.toggleFavorite(book),
        ),
      ],
    );

    final header = Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text(
          book.title,
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: text.headlineMedium,
        ),
        const SizedBox(height: 8),
        for (final a in book.authors)
          Text(
            [
              a.displayName,
              if (a.lifespan != null) '(${a.lifespan})',
            ].join(' '),
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        const SizedBox(height: 14),
        facts,
        const SizedBox(height: 20),
        actions,
        if (book.source == BookSource.personal || downloaded) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                book.source == BookSource.personal
                    ? Icons.phone_android_rounded
                    : Icons.offline_pin_rounded,
                size: 16,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                book.source == BookSource.personal
                    ? 'Your upload · saved on this device'
                    : 'Available offline',
                style: text.labelMedium,
              ),
            ],
          ),
        ],
      ],
    );

    return PageBackdrop(
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          actions: [
            if (book.source == BookSource.personal) ...[
              IconButton(
                tooltip: 'Edit details',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final saved = await UploadPage.open(
                    context,
                    UploadMode.personal,
                    editing: book,
                  );
                  if (saved != null && context.mounted) {
                    context.pushReplacement('/book/${saved.id}', extra: saved);
                  }
                },
              ),
              IconButton(
                tooltip: 'Delete upload',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _deletePersonal(context, ref),
              ),
            ],
          ],
        ),
        body: SingleChildScrollView(
          child: Column(
            children: [
              // Tinted header in the book's genre colour.
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      style.color.withValues(alpha: 0.45),
                      style.color.withValues(alpha: 0),
                    ],
                  ),
                ),
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.paddingOf(context).top + 64,
                  20,
                  12,
                ),
                child: MaxWidth(
                  width: 980,
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            cover,
                            const SizedBox(width: 36),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: header,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [cover, const SizedBox(height: 24), header],
                        ),
                ),
              ),
              MaxWidth(
                width: 980,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hidden)
                        Card(
                          color: scheme.errorContainer,
                          child: ListTile(
                            leading: Icon(
                              Icons.block_rounded,
                              color: scheme.onErrorContainer,
                            ),
                            title: Text(
                              'This book has been removed from the library.',
                              style: TextStyle(color: scheme.onErrorContainer),
                            ),
                          ),
                        ),
                      if (summary != null && summary.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text('About this book', style: text.titleLarge),
                        const SizedBox(height: 10),
                        Text(
                          summary,
                          style: text.bodyLarge?.copyWith(height: 1.6),
                        ),
                      ],
                      if (book.genres.isNotEmpty ||
                          book.themes.isNotEmpty ||
                          era != null) ...[
                        const SizedBox(height: 28),
                        Text('Browse similar', style: text.titleLarge),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final g in book.genres)
                              _FacetChip(kind: 'genre', id: g),
                            for (final t in book.themes)
                              _FacetChip(kind: 'theme', id: t),
                            if (era != null)
                              _FacetChip(kind: 'era', id: era.id),
                          ],
                        ),
                      ],
                      if (subjects.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Text('Subjects', style: text.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          subjects
                              .map((s) => s.replaceAll(' -- ', ' — '))
                              .join(' · '),
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (entry != null && entry.bookmarks.isNotEmpty) ...[
                        const SizedBox(height: 28),
                        Text('Your bookmarks', style: text.titleLarge),
                        for (final b in entry.bookmarks)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.bookmark_rounded),
                            title: Text(
                              b.snippet,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => context.push(
                              '/read/${book.id}?p=${b.paragraph}',
                            ),
                          ),
                      ],
                      const SizedBox(height: 28),
                      _RightsCard(book: book),
                      if (book.source != BookSource.personal) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => showReportDialog(context, book),
                            icon: const Icon(Icons.flag_outlined, size: 18),
                            label: const Text(
                              'Report a problem with this book',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deletePersonal(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this upload?'),
        content: Text(
          '“${book.title}” and your progress in it will be deleted from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await ref.read(personalUploadsProvider.notifier).delete(book.id);
    if (context.mounted) {
      context.canPop() ? context.pop() : context.go('/library');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Deleted “${book.title}”')));
    }
  }

  static String _compact(int n) =>
      n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}

class _FacetChip extends StatelessWidget {
  const _FacetChip({required this.kind, required this.id});
  final String kind;
  final String id;

  @override
  Widget build(BuildContext context) {
    final style = styleFor(kind, id);
    return ActionChip(
      avatar: Icon(style.icon, size: 18, color: style.color),
      label: Text(facetLabel(kind, id)),
      onPressed: () => context.push(
        Uri(path: '/browse', queryParameters: {'f': '$kind:$id'}).toString(),
      ),
    );
  }
}

class _RightsCard extends StatelessWidget {
  const _RightsCard({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: text.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(child: Text(value, style: text.bodyMedium)),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Text('Rights & source', style: text.titleMedium),
              ],
            ),
            row('Licence', book.licenceLine),
            if (book.isCatalog)
              row(
                'Note',
                'Copyright terms differ between countries. If you share this book, check that it’s public domain where you live.',
              )
            else
              row(
                'Source',
                (book.origin == null || book.origin!.isEmpty)
                    ? 'Not specified'
                    : book.origin!,
              ),
            row('Added by', switch (book.source) {
              BookSource.catalog => 'Public-domain collection',
              BookSource.shared => 'Your librarian',
              BookSource.personal => 'You (only on this device)',
            }),
          ],
        ),
      ),
    );
  }
}

class _ShelfButton extends ConsumerWidget {
  const _ShelfButton({required this.book, required this.shelf});
  final Book book;
  final Shelf shelf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MenuAnchor(
      menuChildren: [
        for (final s in Shelf.values)
          MenuItemButton(
            leadingIcon: Icon(
              s == shelf ? Icons.radio_button_checked : Icons.radio_button_off,
            ),
            onPressed: () =>
                ref.read(libraryProvider.notifier).setShelf(book, s),
            child: Text(s.label),
          ),
      ],
      builder: (context, controller, _) => OutlinedButton.icon(
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: Icon(
          shelf == Shelf.none
              ? Icons.bookmark_add_outlined
              : Icons.bookmark_added_rounded,
        ),
        label: Text(shelf == Shelf.none ? 'Add to shelf' : shelf.label),
      ),
    );
  }
}
