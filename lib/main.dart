import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/storage.dart';
import 'router.dart';
import 'state/account.dart';
import 'state/providers.dart';
import 'ui/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await Storage.open();
  runApp(
    ProviderScope(
      overrides: [storageProvider.overrideWithValue(storage)],
      child: const LibrisApp(),
    ),
  );
}

class LibrisApp extends ConsumerWidget {
  const LibrisApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    ref.listen(accountProvider, (_, _) {}); // keeps syncing on every page
    return MaterialApp.router(
      title: 'Libris',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        palette: s.palette,
        brightness: Brightness.light,
        font: s.uiFont,
        pattern: s.pattern,
      ),
      darkTheme: buildAppTheme(
        palette: s.palette,
        brightness: Brightness.dark,
        font: s.uiFont,
        trueBlack: s.appearance == Appearance.black,
        pattern: s.pattern,
      ),
      themeMode: s.appearance.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 300),
      routerConfig: router,
      // The reader's text-size choice, on top of the device's own setting.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(mq.textScaler.scale(1) * s.textScale),
          ),
          child: child!,
        );
      },
    );
  }
}
