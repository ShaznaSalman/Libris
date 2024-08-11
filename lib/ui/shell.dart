import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'theme/backdrop.dart';

/// The reader app's frame: bottom navigation on phones, a side rail on
/// tablets and desktop browsers.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.explore_outlined, Icons.explore_rounded, 'Explore'),
    (
      Icons.collections_bookmark_outlined,
      Icons.collections_bookmark_rounded,
      'My Library',
    ),
    (Icons.badge_outlined, Icons.badge_rounded, 'My Card'),
    (Icons.tune_outlined, Icons.tune_rounded, 'Settings'),
  ];

  void _go(int i) =>
      shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 840) {
      return PageBackdrop(
        child: Scaffold(
          body: shell,
          bottomNavigationBar: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: _go,
            destinations: [
              for (final (icon, selected, label) in _items)
                NavigationDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selected),
                  label: label,
                ),
            ],
          ),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final extended = width >= 1200;
    return PageBackdrop(
      child: Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: extended,
              minExtendedWidth: 220,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              leading: Padding(
                padding: const EdgeInsets.fromLTRB(8, 20, 8, 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [scheme.primary, scheme.tertiary],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.auto_stories_rounded,
                        color: scheme.onPrimary,
                        size: 24,
                      ),
                    ),
                    if (extended) ...[
                      const SizedBox(width: 12),
                      Text(
                        'Libris',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ],
                  ],
                ),
              ),
              destinations: [
                for (final (icon, selected, label) in _items)
                  NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(selected),
                    label: Text(label),
                  ),
              ],
            ),
            Expanded(child: shell),
          ],
        ),
      ),
    );
  }
}
