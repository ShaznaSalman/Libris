import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/library_server.dart';
import '../data/sync_data.dart';
import '../models/library_entry.dart';
import '../models/reader_profile.dart';
import '../state/account.dart';
import '../state/providers.dart';
import 'avatars.dart';
import 'widgets/book_widgets.dart';
import 'widgets/library_card.dart';

/// The reader's library card: sign up, sign in, or see the card and stats.
class CardPage extends ConsumerWidget {
  const CardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(accountProvider.select((a) => a.signedIn));
    return Scaffold(
      body: SafeArea(child: signedIn ? const _MyCard() : const _GetCard()),
    );
  }
}

/// The card beside the rest of the page on wide screens, above it on phones.
class _CardLayout extends StatelessWidget {
  const _CardLayout({
    required this.title,
    required this.card,
    required this.child,
  });
  final String title;
  final Widget card;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 960;
      final heading = Text(
        title,
        style: Theme.of(context).textTheme.headlineMedium,
      );
      return SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 16, vertical: 24),
        child: MaxWidth(
          width: wide ? 1240 : 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              const SizedBox(height: 18),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: card),
                    const SizedBox(width: 28),
                    Expanded(child: child),
                  ],
                )
              else ...[
                card,
                const SizedBox(height: 20),
                child,
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Error extends StatelessWidget {
  const _Error(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

// ---- signed out -----------------------------------------------------------------

class _GetCard extends ConsumerStatefulWidget {
  const _GetCard();

  @override
  ConsumerState<_GetCard> createState() => _GetCardState();
}

class _GetCardState extends ConsumerState<_GetCard> {
  final _username = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  String _avatar = avatars.first.id;
  bool _isNew = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.text = ref.read(settingsProvider).readerName;
  }

  @override
  void dispose() {
    _username.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final account = ref.read(accountProvider.notifier);
    try {
      if (_isNew) {
        await account.register(
          username: _username.text.trim(),
          password: _password.text,
          displayName: _name.text.trim(),
          avatar: _avatar,
        );
      } else {
        await account.signIn(_username.text.trim(), _password.text);
      }
      TextInput.finishAutofillContext();
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final username = _username.text.trim().toLowerCase();
    final connected = ref.watch(libraryServerProvider).configured;
    final message = ref.watch(accountProvider.select((a) => a.message));
    return _CardLayout(
      title: 'Library card',
      card: LibraryCard(
        palette: ref.watch(settingsProvider.select((s) => s.palette)),
        profile: ReaderProfile(
          username: username.isEmpty ? 'username' : username,
          displayName: _isNew && _name.text.trim().isNotEmpty
              ? _name.text.trim()
              : username.isEmpty
              ? 'Your name'
              : username,
          avatar: _avatar,
          cardNumber: '',
          joined: DateTime.now(),
        ),
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: !connected
              ? const Text(
                  'Library cards are kept on a library server. Add its address '
                  'in Settings → Library server, then come back here.',
                )
              : AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: true, label: Text('New card')),
                          ButtonSegment(value: false, label: Text('Sign in')),
                        ],
                        selected: {_isNew},
                        onSelectionChanged: (v) => setState(() {
                          _isNew = v.first;
                          _error = null;
                        }),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        message ??
                            (_isNew
                                ? 'Your shelves, reading progress, bookmarks and '
                                      'preferences are saved to your card, so you can '
                                      'carry on from any device.'
                                : 'Welcome back. Your books will be where you left them.'),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _username,
                        maxLength: 20,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.username],
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Username',
                          counterText: '',
                          helperText: _isNew
                              ? 'Letters, numbers, “_” and “.”'
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      if (_isNew) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _name,
                          maxLength: 40,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Name on the card',
                            counterText: '',
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: _password,
                        obscureText: true,
                        autofillHints: [
                          _isNew
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          helperText: _isNew ? 'At least 8 characters' : null,
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                      if (_isNew) ...[
                        const SizedBox(height: 18),
                        Text(
                          'Avatar',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        AvatarPicker(
                          selected: _avatar,
                          onPick: (id) => setState(() => _avatar = id),
                        ),
                      ],
                      if (_error != null) _Error(_error!),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(
                          _busy
                              ? 'One moment…'
                              : _isNew
                              ? 'Get my card'
                              : 'Sign in',
                        ),
                      ),
                      if (!_isNew) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Forgotten your password? Ask your librarian to reset it.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

// ---- signed in ------------------------------------------------------------------

class _MyCard extends ConsumerWidget {
  const _MyCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final profile = account.profile!;
    final entries = ref.watch(libraryProvider).values;
    final days = ref.watch(readingDaysProvider);
    final streak = readingStreak(days, DateTime.now());
    int count(bool Function(LibraryEntry) test) => entries.where(test).length;
    final scheme = Theme.of(context).colorScheme;

    (IconData, String, String) stat(
      IconData icon,
      int n,
      String one,
      String many,
    ) => (icon, '$n', n == 1 ? one : many);
    final stats = [
      stat(
        Icons.local_fire_department_rounded,
        streak,
        'day in a row',
        'days in a row',
      ),
      stat(
        Icons.calendar_month_rounded,
        days.length,
        'day of reading',
        'days of reading',
      ),
      stat(
        Icons.auto_stories_rounded,
        count((e) => e.shelf == Shelf.reading),
        'reading now',
        'reading now',
      ),
      stat(
        Icons.task_alt_rounded,
        count((e) => e.shelf == Shelf.finished),
        'finished',
        'finished',
      ),
      stat(
        Icons.favorite_rounded,
        count((e) => e.favorite),
        'favourite',
        'favourites',
      ),
      stat(
        Icons.bookmark_rounded,
        entries.fold(0, (n, e) => n + e.bookmarks.length),
        'bookmark',
        'bookmarks',
      ),
    ];

    return _CardLayout(
      title: 'Library card',
      card: LibraryCard(
        profile: profile,
        palette: ref.watch(settingsProvider.select((s) => s.palette)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
              child: LayoutBuilder(
                builder: (context, c) => Wrap(
                  runSpacing: 20,
                  children: [
                    for (final (icon, value, label) in stats)
                      SizedBox(
                        width: c.maxWidth / 3,
                        child: Column(
                          children: [
                            Icon(icon, color: scheme.primary),
                            const SizedBox(height: 4),
                            Text(
                              value,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            Text(label, textAlign: TextAlign.center),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    account.status == SyncStatus.failed
                        ? Icons.cloud_off_rounded
                        : Icons.cloud_done_rounded,
                    color: account.status == SyncStatus.failed
                        ? scheme.error
                        : scheme.primary,
                  ),
                  title: Text(switch (account.status) {
                    SyncStatus.failed => 'Not saved to your card yet',
                    SyncStatus.saved => 'Saved to your card',
                    _ => 'Saving…',
                  }),
                  subtitle: Text(
                    account.status == SyncStatus.failed
                        ? '${account.message ?? ''} Your reading is safe on this device.'
                        : 'PDFs you upload for yourself stay on this device.',
                  ),
                  trailing: TextButton(
                    onPressed: () => ref.read(accountProvider.notifier).sync(),
                    child: const Text('Save now'),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.face_rounded),
                  title: const Text('Change name or avatar'),
                  onTap: () => _edit(context, profile),
                ),
                ListTile(
                  leading: const Icon(Icons.key_rounded),
                  title: const Text('Change password'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _PasswordDialog(),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.logout_rounded),
                  title: const Text('Sign out'),
                  onTap: () => _signOut(context, ref),
                ),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: scheme.error,
                  ),
                  title: const Text('Delete my card'),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => const _PasswordDialog(delete: true),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _edit(BuildContext context, ReaderProfile profile) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _EditSheet(profile: profile),
      );

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final account = ref.read(accountProvider.notifier);
    if (await account.signOut() || !context.mounted) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out without saving?'),
        content: const Text(
          'Your latest reading couldn’t be saved to your card. If you sign out '
          'now, anything since the last save is lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Stay signed in'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sign out anyway'),
          ),
        ],
      ),
    );
    if (discard ?? false) await account.signOut(discard: true);
  }
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({required this.profile});
  final ReaderProfile profile;

  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final _name = TextEditingController(text: widget.profile.displayName);
  late String _avatar = avatarById(widget.profile.avatar).id;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    try {
      await ref
          .read(accountProvider.notifier)
          .updateProfile(displayName: _name.text.trim(), avatar: _avatar);
      if (mounted) Navigator.pop(context);
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'Name on the card'),
          ),
          const SizedBox(height: 8),
          AvatarPicker(
            selected: _avatar,
            onPick: (id) => setState(() => _avatar = id),
          ),
          if (_error != null) _Error(_error!),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    ),
  );
}

/// Changes the password, or (with [delete]) deletes the account.
class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog({this.delete = false});
  final bool delete;

  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<_PasswordDialog> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final account = ref.read(accountProvider.notifier);
    final navigator = Navigator.of(context);
    try {
      widget.delete
          ? await account.deleteAccount(_current.text)
          : await account.changePassword(_current.text, _new.text);
      if (navigator.mounted) navigator.pop();
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.delete ? 'Delete your card?' : 'Change password'),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.delete) ...[
            const Text(
              'This deletes your card, shelves, progress and bookmarks on every '
              'device. It can’t be undone.',
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _current,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          if (!widget.delete) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _new,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New password',
                helperText: 'At least 8 characters. Signs out other devices.',
              ),
            ),
          ],
          if (_error != null) _Error(_error!),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _go,
        child: Text(widget.delete ? 'Delete my card' : 'Change password'),
      ),
    ],
  );
}
