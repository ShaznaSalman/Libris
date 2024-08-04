import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/library_server.dart';
import '../../models/reader_profile.dart';
import '../../state/providers.dart';
import '../avatars.dart';
import '../widgets/book_widgets.dart';
import 'admin_shell.dart';

final adminReadersProvider = FutureProvider.autoDispose<List<ReaderProfile>>((
  ref,
) async {
  final token = ref.watch(adminTokenProvider);
  if (token == null) return const [];
  return ref.watch(libraryServerProvider).readers(token);
}, retry: (_, _) => null);

/// Who has a library card. Librarians don't see what anyone reads.
class AdminReadersPage extends ConsumerWidget {
  const AdminReadersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final dates = MaterialLocalizations.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Readers', style: text.headlineMedium),
        const SizedBox(height: 4),
        const Text(
          'Everyone with a library card. What they read stays private.',
        ),
        const SizedBox(height: 16),
        ...switch (ref.watch(adminReadersProvider)) {
          AsyncData(:final value) when value.isEmpty => [
            const Text('Nobody has a library card yet.'),
          ],
          AsyncData(:final value) => [
            for (final r in value)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: AvatarCircle(r.avatar, size: 44),
                  title: Text('${r.displayName} (@${r.username})'),
                  subtitle: Text(
                    'Joined ${dates.formatMediumDate(r.joined)}'
                    '${r.lastActive == null ? '' : ', last active ${dates.formatMediumDate(r.lastActive!)}'}',
                  ),
                  trailing: TextButton(
                    onPressed: () => _reset(context, ref, r),
                    child: const Text('Reset password'),
                  ),
                ),
              ),
          ],
          AsyncError(:final error) => [
            ErrorRetry(
              error: error,
              onRetry: () => ref.invalidate(adminReadersProvider),
            ),
          ],
          _ => [const Center(child: CircularProgressIndicator())],
        },
      ],
    );
  }

  Future<void> _reset(
    BuildContext context,
    WidgetRef ref,
    ReaderProfile reader,
  ) async {
    var password = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('New password for @${reader.username}'),
        content: TextField(
          autofocus: true,
          onChanged: (v) => password = v,
          decoration: const InputDecoration(
            labelText: 'Temporary password',
            helperText: 'At least 8 characters. Ask them to change it after signing in.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Reset password'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    String message;
    try {
      await adminCall(
        ref,
        (s, t) => s.resetReaderPassword(t, reader.username, password),
      );
      message = 'Password reset for @${reader.username}';
    } on ServerException catch (e) {
      message = e.message;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
