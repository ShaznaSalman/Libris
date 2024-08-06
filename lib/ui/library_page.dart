import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/library_entry.dart';
import '../state/providers.dart';
import 'upload_page.dart';
import 'widgets/book_widgets.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  static final _tabs =
      <(String, IconData, bool Function(LibraryEntry, Set<int>))>[
        ('Reading', Icons.auto_stories, (e, _) => e.shelf == Shelf.reading),
        (
          'Want to read',
          Icons.bookmark_outline,
          (e, _) => e.shelf == Shelf.wantToRead,
        ),
        ('Finished', Icons.task_alt, (e, _) => e.shelf == Shelf.finished),
        ('Favourites', Icons.favorite_border, (e, _) => e.favorite),
        (
          'Offline',
          Icons.offline_pin_outlined,
          (e, d) => d.contains(e.book.id),
        ),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final downloads = ref.watch(downloadsProvider);
    final entries = library.values.toList()
      ..sort(
        (a, b) => (b.lastOpened ?? b.added).compareTo(a.lastOpened ?? a.added),
      );

    final uploads = ref.watch(personalUploadsProvider);

    return DefaultTabController(
      length: _tabs.length + 1,
      child: Scaffold(
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final book = await UploadPage.open(context, UploadMode.personal);
            if (book != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('“${book.title}” added to My uploads'),
                  persist: false,
                  action: SnackBarAction(
                    label: 'Read',
                    onPressed: () => context.push('/read/${book.id}'),
                  ),
                ),
              );
            }
          },
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Upload PDF'),
        ),
        appBar: AppBar(
          toolbarHeight: 72,
          title: Text(
            'My Library',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.transparent,
            indicatorSize: TabBarIndicatorSize.label,
            tabs: [
              for (final (label, icon, test) in _tabs)
                Tab(
                  icon: Icon(icon),
                  text:
                      '$label (${entries.where((e) => test(e, downloads)).length})',
                ),
              Tab(
                icon: const Icon(Icons.upload_file),
                text: 'My uploads (${uploads.length})',
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            for (final (label, icon, test) in _tabs)
              _ShelfGrid(
                entries: entries.where((e) => test(e, downloads)).toList(),
                emptyIcon: icon,
                emptyText: 'Nothing in “$label” yet.',
              ),
            uploads.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 48,
                            color: Theme.of(context).hintColor,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Add your own PDF books with “Upload PDF”.\n'
                            'They stay on this device and only you can see them.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : MaxWidth(
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
                      gridDelegate: bookGridDelegate(ref),
                      itemCount: uploads.length,
                      itemBuilder: (_, i) => BookCard(book: uploads[i]),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _ShelfGrid extends ConsumerWidget {
  const _ShelfGrid({
    required this.entries,
    required this.emptyIcon,
    required this.emptyText,
  });
  final List<LibraryEntry> entries;
  final IconData emptyIcon;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(emptyIcon, size: 48, color: Theme.of(context).hintColor),
            const SizedBox(height: 12),
            Text(emptyText),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => context.go('/discover'),
              child: const Text('Find a book'),
            ),
          ],
        ),
      );
    }
    return MaxWidth(
      child: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: bookGridDelegate(ref),
        itemCount: entries.length,
        itemBuilder: (_, i) => GestureDetector(
          onLongPress: () => _confirmRemove(context, ref, entries[i]),
          child: BookCard(book: entries[i].book),
        ),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    LibraryEntry e,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove from library?'),
        content: Text(
          '“${e.book.title}” will be removed along with your progress, bookmarks and offline copy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(libraryProvider.notifier).remove(e.book.id);
    await ref.read(storageProvider).deleteDownload(e.book.id);
    ref.invalidate(downloadsProvider);
  }
}
