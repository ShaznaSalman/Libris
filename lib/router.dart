import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'models/book.dart';
import 'ui/admin/admin_books_page.dart';
import 'ui/admin/admin_dashboard_page.dart';
import 'ui/admin/admin_hidden_page.dart';
import 'ui/admin/admin_readers_page.dart';
import 'ui/admin/admin_reports_page.dart';
import 'ui/admin/admin_shell.dart';
import 'ui/book_detail_page.dart';
import 'ui/browse_page.dart';
import 'ui/card_page.dart';
import 'ui/explore_page.dart';
import 'ui/home_page.dart';
import 'ui/library_page.dart';
import 'ui/reader_page.dart';
import 'ui/settings_page.dart';
import 'ui/shell.dart';

/// Two portals:
///  - the reader app: /home, /explore, /library, /settings, /browse, /book, /read
///  - the librarian portal: /admin/... (its own sign-in, layout and theme)
final router = GoRouter(
  initialLocation: '/home',
  redirect: (_, state) => switch (state.uri.path) {
    '/' || '/discover' => '/home',
    '/search' => '/explore',
    _ => null,
  },
  routes: [
    // ---- reader app ----
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/home', builder: (_, _) => const HomePage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/explore',
              builder: (_, state) => ExplorePage(
                initialQuery: state.uri.queryParameters['q'],
                focus: state.uri.queryParameters['focus'] == '1',
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/library', builder: (_, _) => const LibraryPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/card', builder: (_, _) => const CardPage())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/browse',
      builder: (_, state) =>
          BrowsePage(facet: state.uri.queryParameters['f'] ?? 'all'),
    ),
    GoRoute(
      path: '/book/:id',
      builder: (_, state) => BookDetailPage(
        id: int.parse(state.pathParameters['id']!),
        initial: state.extra is Book ? state.extra as Book : null,
      ),
    ),
    GoRoute(
      path: '/read/:id',
      pageBuilder: (_, state) => MaterialPage(
        key: state.pageKey,
        child: ReaderPage(
          id: int.parse(state.pathParameters['id']!),
          jumpTo: int.tryParse(state.uri.queryParameters['p'] ?? ''),
        ),
      ),
    ),

    // ---- librarian portal ----
    ShellRoute(
      builder: (context, state, child) =>
          AdminShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/admin', builder: (_, _) => const AdminDashboardPage()),
        GoRoute(
          path: '/admin/books',
          builder: (_, _) => const AdminBooksPage(),
        ),
        GoRoute(
          path: '/admin/readers',
          builder: (_, _) => const AdminReadersPage(),
        ),
        GoRoute(
          path: '/admin/reports',
          builder: (_, _) => const AdminReportsPage(),
        ),
        GoRoute(
          path: '/admin/hidden',
          builder: (_, _) => const AdminHiddenPage(),
        ),
      ],
    ),
  ],
);
