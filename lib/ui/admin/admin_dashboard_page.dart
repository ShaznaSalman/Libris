import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/book.dart';
import '../../state/providers.dart';
import '../upload_page.dart';
import '../widgets/book_widgets.dart';
import 'admin_shell.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(sharedBooksProvider).value ?? const <Book>[];
    final reports = ref.watch(adminReportsProvider).value ?? const [];
    final hidden = ref.watch(adminHiddenProvider).value ?? const [];
    final catalog = ref.watch(localCatalogProvider).value;
    final open = reports.where((r) => !r.resolved).toList();
    final text = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Dashboard', style: text.headlineMedium),
        const SizedBox(height: 4),
        Text('An overview of your library', style: text.bodyMedium),
        const SizedBox(height: 20),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            _Stat(
              icon: Icons.library_books_rounded,
              label: 'Shared books',
              value: '${books.length}',
              onTap: () => context.go('/admin/books'),
            ),
            _Stat(
              icon: Icons.flag_rounded,
              label: 'Open reports',
              value: '${open.length}',
              highlight: open.isNotEmpty,
              onTap: () => context.go('/admin/reports'),
            ),
            _Stat(
              icon: Icons.visibility_off_rounded,
              label: 'Hidden books',
              value: '${hidden.length}',
              onTap: () => context.go('/admin/hidden'),
            ),
            _Stat(
              icon: Icons.public_rounded,
              label: 'Public-domain catalogue',
              value: catalog == null ? '…' : thousands(catalog.books.length),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final b = await UploadPage.open(context, UploadMode.shared);
                if (b != null && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('“${b.title}” is now in the library'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Add a book'),
            ),
            OutlinedButton.icon(
              onPressed: () => context.go('/admin/reports'),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Review reports'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text('Latest open reports', style: text.titleLarge),
        const SizedBox(height: 8),
        if (open.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.check_circle_outline),
              title: Text('Nothing to review. 🎉'),
            ),
          )
        else
          for (final r in open.take(5))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.flag_rounded),
                title: Text(
                  r.bookTitle.isEmpty ? 'Book #${r.bookId}' : r.bookTitle,
                ),
                subtitle: Text(
                  '${r.reason.label}${r.details.isEmpty ? '' : ' — ${r.details}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.go('/admin/reports'),
              ),
            ),
        const SizedBox(height: 28),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.gavel_rounded),
                    const SizedBox(width: 10),
                    Text('Before you share a book', style: text.titleMedium),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '• Only share books that are public domain, openly licensed (e.g. Creative Commons), your own work, or that you have written permission to share.\n'
                  '• Record the source and licence for every upload.\n'
                  '• Review reports promptly, and hide a book while you look into a copyright complaint.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.highlight = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      width: 220,
      child: Card(
        color: highlight ? scheme.errorContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: highlight ? scheme.onErrorContainer : scheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  value,
                  style: text.headlineMedium?.copyWith(
                    color: highlight ? scheme.onErrorContainer : null,
                  ),
                ),
                Text(
                  label,
                  style: text.bodyMedium?.copyWith(
                    color: highlight ? scheme.onErrorContainer : null,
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
