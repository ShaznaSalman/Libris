import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_server.dart';
import '../../state/providers.dart';
import '../widgets/book_widgets.dart';
import 'admin_shell.dart';

/// Books hidden from every reader (any book: catalogue or shared).
class AdminHiddenPage extends ConsumerWidget {
  const AdminHiddenPage({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(adminHiddenProvider);
    ref.invalidate(hiddenBooksProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(adminHiddenProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _hideDialog(context, ref),
        icon: const Icon(Icons.visibility_off_rounded),
        label: const Text('Hide a book'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
        children: [
          Text('Hidden books', style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(
            'Readers can’t find or open these. Use this for takedown requests, including catalogue books.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 16),
          ...switch (hidden) {
            AsyncData(:final value) when value.isEmpty => [
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Text('No hidden books.', textAlign: TextAlign.center),
                ),
              ),
            ],
            AsyncData(:final value) => [
              for (final h in value)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: const Icon(Icons.visibility_off_outlined),
                    title: Text(
                      h.title.isEmpty ? 'Book #${h.bookId}' : h.title,
                    ),
                    subtitle: Text(
                      [
                        'Book #${h.bookId}',
                        MaterialLocalizations.of(context)
                            .formatMediumDate(h.hidden),
                        if (h.reason.isNotEmpty) h.reason,
                      ].join(' · '),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        try {
                          await adminCall(ref, (s, t) => s.unhide(t, h.bookId));
                          await _refresh(ref);
                        } on ServerException catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(
                              context,
                            ).showSnackBar(SnackBar(content: Text(e.message)));
                          }
                        }
                      },
                      child: const Text('Show again'),
                    ),
                  ),
                ),
            ],
            AsyncError(:final error) => [
              ErrorRetry(error: error, onRetry: () => _refresh(ref)),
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

  Future<void> _hideDialog(BuildContext context, WidgetRef ref) async {
    final id = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hide a book'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'The book’s number is at the end of its page address, e.g. …/book/1342.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: id,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Book number'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reason,
                decoration: const InputDecoration(
                  labelText: 'Reason (for your records)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hide'),
          ),
        ],
      ),
    );
    final bookId = int.tryParse(id.text);
    if (ok != true || bookId == null) return;
    final catalog = ref.read(localCatalogProvider).value;
    final shared = ref.read(sharedBooksProvider).value ?? const [];
    final title =
        catalog?.byId(bookId)?.title ??
        shared.where((b) => b.id == bookId).firstOrNull?.title ??
        '';
    try {
      await adminCall(
        ref,
        (s, t) => s.hide(t, bookId, title: title, reason: reason.text),
      );
      await _refresh(ref);
    } on ServerException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }
}
