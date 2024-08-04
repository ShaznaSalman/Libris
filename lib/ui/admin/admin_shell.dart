import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config.dart';
import '../../data/library_server.dart';
import '../../state/providers.dart';
import '../theme/app_theme.dart';

// ---- admin data ----------------------------------------------------------------

/// Runs an admin call; on "please sign in again" it signs the librarian out.
Future<T> adminCall<T>(
  WidgetRef ref,
  Future<T> Function(LibraryServer s, String token) call,
) async {
  final token = ref.read(adminTokenProvider);
  if (token == null) {
    throw ServerException('Please sign in.', unauthorised: true);
  }
  try {
    return await call(ref.read(libraryServerProvider), token);
  } on ServerException catch (e) {
    if (e.unauthorised) await ref.read(adminTokenProvider.notifier).signOut();
    rethrow;
  }
}

final adminReportsProvider = FutureProvider.autoDispose<List<BookReport>>((
  ref,
) async {
  final token = ref.watch(adminTokenProvider);
  if (token == null) return const [];
  try {
    return await ref.watch(libraryServerProvider).reports(token);
  } on ServerException catch (e) {
    if (e.unauthorised) await ref.read(adminTokenProvider.notifier).signOut();
    rethrow;
  }
}, retry: (_, _) => null);

final adminHiddenProvider = FutureProvider.autoDispose<List<HiddenBook>>((
  ref,
) async {
  final token = ref.watch(adminTokenProvider);
  if (token == null) return const [];
  try {
    return await ref.watch(libraryServerProvider).hiddenBooks(token);
  } on ServerException catch (e) {
    if (e.unauthorised) await ref.read(adminTokenProvider.notifier).signOut();
    rethrow;
  }
}, retry: (_, _) => null);

// ---- shell ----------------------------------------------------------------------

/// The librarian portal: its own look, navigation and sign-in, separate from
/// the reader app. Shows the sign-in page until the librarian is signed in.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const _pages = [
    (
      '/admin',
      Icons.space_dashboard_outlined,
      Icons.space_dashboard,
      'Dashboard',
    ),
    (
      '/admin/books',
      Icons.library_books_outlined,
      Icons.library_books,
      'Books',
    ),
    ('/admin/reports', Icons.flag_outlined, Icons.flag, 'Reports'),
    (
      '/admin/hidden',
      Icons.visibility_off_outlined,
      Icons.visibility_off,
      'Hidden',
    ),
    ('/admin/readers', Icons.people_outline, Icons.people, 'Readers'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = Theme.of(context).brightness;
    final token = ref.watch(adminTokenProvider);
    return Theme(
      data: buildAdminTheme(brightness),
      child: Builder(
        builder: (context) {
          if (token == null) return const AdminLoginPage();
          final openReports =
              ref
                  .watch(adminReportsProvider)
                  .value
                  ?.where((r) => !r.resolved)
                  .length ??
              0;
          final index = _pages.lastIndexWhere(
            (p) => location == p.$1 || location.startsWith('${p.$1}/'),
          );
          final selected = index < 0 ? 0 : index;
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final scheme = Theme.of(context).colorScheme;

          Widget icon(IconData i, int page) => page == 2 && openReports > 0
              ? Badge(label: Text('$openReports'), child: Icon(i))
              : Icon(i);

          final topBar = AppBar(
            backgroundColor: scheme.surfaceContainerLow,
            title: Row(
              children: [
                Icon(Icons.admin_panel_settings_rounded, color: scheme.primary),
                const SizedBox(width: 10),
                const Text('Libris · Librarian'),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: () => context.go('/home'),
                icon: const Icon(Icons.auto_stories_outlined),
                label: const Text('Reader app'),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout_rounded),
                onPressed: () =>
                    ref.read(adminTokenProvider.notifier).signOut(),
              ),
              const SizedBox(width: 8),
            ],
          );

          if (!wide) {
            return Scaffold(
              appBar: topBar,
              body: child,
              bottomNavigationBar: NavigationBar(
                selectedIndex: selected,
                onDestinationSelected: (i) => context.go(_pages[i].$1),
                destinations: [
                  for (var i = 0; i < _pages.length; i++)
                    NavigationDestination(
                      icon: icon(_pages[i].$2, i),
                      selectedIcon: icon(_pages[i].$3, i),
                      label: _pages[i].$4,
                    ),
                ],
              ),
            );
          }
          return Scaffold(
            appBar: topBar,
            body: Row(
              children: [
                NavigationRail(
                  extended: MediaQuery.sizeOf(context).width >= 1200,
                  selectedIndex: selected,
                  onDestinationSelected: (i) => context.go(_pages[i].$1),
                  destinations: [
                    for (var i = 0; i < _pages.length; i++)
                      NavigationRailDestination(
                        icon: icon(_pages[i].$2, i),
                        selectedIcon: icon(_pages[i].$3, i),
                        label: Text(_pages[i].$4),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            ),
          );
        },
      ),
    );
  }
}

class AdminLoginPage extends ConsumerStatefulWidget {
  const AdminLoginPage({super.key});

  @override
  ConsumerState<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends ConsumerState<AdminLoginPage> {
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(adminTokenProvider.notifier).signIn(_password.text);
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final server = AppConfig.server;
    return Scaffold(
      backgroundColor: scheme.surfaceContainerLow,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              color: scheme.surface,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.admin_panel_settings_rounded,
                      size: 48,
                      color: scheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Librarian portal',
                      textAlign: TextAlign.center,
                      style: text.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sign in to manage the library',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    if (server == null)
                      Text(
                        'This app isn’t connected to a library server. Set one in the reader app under Settings → Library server.',
                        style: TextStyle(color: scheme.error),
                      )
                    else ...[
                      TextField(
                        controller: _password,
                        obscureText: _obscure,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: 'Admin password',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _obscure
                                ? 'Show password'
                                : 'Hide password',
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        onSubmitted: (_) => _signIn(),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(_error!, style: TextStyle(color: scheme.error)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _busy ? null : _signIn,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Sign in'),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Server: $server',
                        textAlign: TextAlign.center,
                        style: text.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => context.go('/home'),
                      child: const Text('Back to the reader app'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
