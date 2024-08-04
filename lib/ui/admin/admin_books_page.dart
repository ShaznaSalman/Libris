import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/library_server.dart';
import '../../models/book.dart';
import '../../state/providers.dart';
import '../taxonomy_style.dart';
import '../upload_page.dart';
import '../widgets/book_widgets.dart';
import 'admin_shell.dart';

/// Shared books: add, edit, delete.
class AdminBooksPage extends ConsumerStatefulWidget {
  const AdminBooksPage({super.key});

  @override
  ConsumerState<AdminBooksPage> createState() => _AdminBooksPageState();
}

class _AdminBooksPageState extends ConsumerState<AdminBooksPage> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(sharedBooksProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final b = await UploadPage.open(context, UploadMode.shared);
          if (b != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('“${b.title}” is now in the library')),
            );
          }
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add book'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
        children: [
          Row(
            children: [
              Expanded(child: Text('Shared books', style: text.headlineMedium)),
              IconButton(
                tooltip: 'Refresh',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () => ref.invalidate(sharedBooksProvider),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('PDFs you’ve added for every reader', style: text.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Filter by title or author',
            ),
            onChanged: (v) => setState(() => _filter = v.toLowerCase()),
          ),
          const SizedBox(height: 16),
          ...switch (books) {
            AsyncData(:final value) when value.isEmpty => [
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'No books yet. Use “Add book” to upload a PDF for every reader.',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
            AsyncData(:final value) => [
              for (final b in value.where(
                (b) =>
                    _filter.isEmpty ||
                    '${b.title} ${b.authorLine}'.toLowerCase().contains(
                      _filter,
                    ),
              ))
                _BookRow(book: b),
            ],
            AsyncError(:final error) => [
              ErrorRetry(
                error: error,
                onRetry: () => ref.invalidate(sharedBooksProvider),
              ),
            ],
            _ => [
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              ),
            ],
          },
        ],
      ),
    );
  }
}

class _BookRow extends ConsumerWidget {
  const _BookRow({required this.book});
  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            BookCover(book: book, width: 54, radius: 6),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    style: text.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(book.authorLine, style: text.bodyMedium),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final g in book.genres)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(styleFor('genre', g).icon, size: 14),
                          label: Text(
                            facetLabel('genre', g),
                            style: text.labelSmall,
                          ),
                        ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.verified_outlined, size: 14),
                        label: Text(book.licenceLine, style: text.labelSmall),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Actions',
              onSelected: (a) async {
                switch (a) {
                  case 'view':
                    context.push('/book/${book.id}', extra: book);
                  case 'edit':
                    await UploadPage.open(
                      context,
                      UploadMode.shared,
                      editing: book,
                    );
                  case 'delete':
                    await _delete(context, ref);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'view',
                  child: ListTile(
                    leading: Icon(Icons.visibility_outlined),
                    title: Text('View as reader'),
                  ),
                ),
                PopupMenuItem(
                  value: 'edit',
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit details'),
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete from the library?'),
        content: Text(
          '“${book.title}” will be removed for every reader. This can’t be undone.',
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
    if (ok != true) return;
    try {
      await adminCall(ref, (s, t) => s.delete(t, book.id));
      ref.invalidate(sharedBooksProvider);
    } on ServerException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}
