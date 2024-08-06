import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../config.dart';
import '../data/taxonomy_rules.dart';
import '../state/account.dart';
import '../state/providers.dart';
import 'taxonomy_style.dart';
import 'theme/app_theme.dart';
import 'theme/backdrop.dart';
import 'widgets/book_widgets.dart';
import 'widgets/genre_picker.dart';
import 'widgets/reader_settings_panel.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final update = ref.read(settingsProvider.notifier).update;
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    // ---- Appearance ----
    final appearance = _Section(
      icon: Icons.palette_outlined,
      title: 'Appearance',
      children: [
        const _Label('Mode'),
        SegmentedButton<Appearance>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: [
            for (final a in Appearance.values)
              ButtonSegment(value: a, label: Text(a.label), icon: Icon(a.icon)),
          ],
          selected: {s.appearance},
          onSelectionChanged: (v) =>
              update((s) => s.copyWith(appearance: v.first)),
        ),
        const _Label('Colour theme'),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final p in AppPalette.values)
              _PaletteSwatch(
                palette: p,
                selected: s.palette == p,
                onTap: () => update((s) => s.copyWith(palette: p)),
              ),
          ],
        ),
        const _Label('Background pattern'),
        SegmentedButton<PatternStrength>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: [
            for (final p in PatternStrength.values)
              ButtonSegment(value: p, label: Text(p.label)),
          ],
          selected: {s.pattern},
          onSelectionChanged: (v) =>
              update((s) => s.copyWith(pattern: v.first)),
        ),
        const SizedBox(height: 6),
        Text(
          '${s.palette.label}: ${s.palette.motif}. Faded into the background so it never gets in the way.',
          style: text.bodySmall,
        ),
        const _Label('App font'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in UiFont.values)
              ChoiceChip(
                label: Text(f.label, style: GoogleFonts.getFont(f.body)),
                selected: s.uiFont == f,
                onSelected: (_) => update((s) => s.copyWith(uiFont: f)),
              ),
          ],
        ),
        const _Label('Text size'),
        Row(
          children: [
            const Text('A', style: TextStyle(fontSize: 13)),
            Expanded(
              child: Slider(
                value: s.textScale,
                min: 0.85,
                max: 1.3,
                divisions: 9,
                label: '${(s.textScale * 100).round()}%',
                onChanged: (v) => update((s) => s.copyWith(textScale: v)),
              ),
            ),
            const Text('A', style: TextStyle(fontSize: 22)),
          ],
        ),
        const _Label('Cover size'),
        SegmentedButton<CoverSize>(
          expandedInsets: EdgeInsets.zero,
          showSelectedIcon: false,
          segments: [
            for (final c in CoverSize.values)
              ButtonSegment(value: c, label: Text(c.label)),
          ],
          selected: {s.coverSize},
          onSelectionChanged: (v) =>
              update((s) => s.copyWith(coverSize: v.first)),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Always use designed covers'),
          subtitle: const Text(
            'Show the app’s own cover designs instead of original scans. '
            'Some scans carry credits from the volunteers who digitised the book.',
          ),
          value: s.designedCoversOnly,
          onChanged: (v) => update((s) => s.copyWith(designedCoversOnly: v)),
        ),
      ],
    );

    // ---- Personal ----
    final personal = _Section(
      icon: Icons.person_outline_rounded,
      title: 'Make it yours',
      children: [
        if (!ref.watch(accountProvider.select((a) => a.signedIn)))
          _NameField(initial: s.readerName),
        const _Label('Favourite genres'),
        if (s.favouriteGenres.isEmpty)
          Text(
            'None chosen yet — the home page shows a mix.',
            style: text.bodyMedium,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in s.favouriteGenres)
                Chip(
                  avatar: Icon(
                    styleFor('genre', g).icon,
                    size: 18,
                    color: styleFor('genre', g).color,
                  ),
                  label: Text(facetById('genre', g)?.label ?? g),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(
            onPressed: () => showGenrePicker(context),
            icon: const Icon(Icons.tune_rounded),
            label: const Text('Choose genres'),
          ),
        ),
        const _Label('Book language'),
        DropdownButtonFormField<String>(
          initialValue: s.language,
          onChanged: (v) => update((s) => s.copyWith(language: v)),
          items: [
            for (final MapEntry(:key, :value) in languages.entries)
              DropdownMenuItem(value: key, child: Text(value)),
          ],
        ),
      ],
    );

    // ---- Reading ----
    const reading = _Section(
      icon: Icons.chrome_reader_mode_outlined,
      title: 'Reading',
      children: [ReaderSettingsPanel()],
    );

    // ---- Server ----
    final server = _Section(
      icon: Icons.dns_outlined,
      title: 'Library server',
      children: [
        const _ServerField(),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.admin_panel_settings_outlined,
            color: scheme.primary,
          ),
          title: const Text('Librarian portal'),
          subtitle: const Text(
            'Add books, review reports and manage the library',
          ),
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: () => context.go('/admin'),
        ),
      ],
    );

    // ---- Storage ----
    const storage = _Section(
      icon: Icons.storage_rounded,
      title: 'Storage',
      children: [_StorageTile()],
    );

    // ---- About ----
    final about = _Section(
      icon: Icons.info_outline_rounded,
      title: 'About Libris',
      children: [
        Text(
          'A free reading room for public-domain classics and for books your librarian shares. '
          'Your reading is saved on this device, and to your library card if you have one.',
          style: text.bodyMedium?.copyWith(height: 1.5),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () =>
                showLicensePage(context: context, applicationName: 'Libris'),
            child: const Text('Open-source licences'),
          ),
        ),
      ],
    );

    final title = Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      child: Text('Settings', style: text.headlineMedium),
    );

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            // Wide screens: two columns so the page uses the space.
            if (c.maxWidth >= 1080) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 40),
                child: MaxWidth(
                  width: 1400,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 11,
                            child: Column(children: [appearance, personal]),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            flex: 10,
                            child: Column(
                              children: [reading, server, storage, about],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }
            return MaxWidth(
              width: 760,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                children: [
                  title,
                  appearance,
                  personal,
                  reading,
                  server,
                  storage,
                  about,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.children,
  });
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      size: 20,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                ],
              ),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.palette,
    required this.selected,
    required this.onTap,
  });
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pale =
        ThemeData.estimateBrightnessForColor(palette.seed) == Brightness.light;
    return Semantics(
      button: true,
      selected: selected,
      label: '${palette.label} colour theme',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.seed,
                border: Border.all(
                  color: selected
                      ? Theme.of(context).colorScheme.onSurface
                      : Colors.transparent,
                  width: 3,
                ),
              ),
              child: selected
                  ? Icon(
                      Icons.check_rounded,
                      color: pale ? Colors.black : Colors.white,
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            Text(palette.label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _NameField extends ConsumerStatefulWidget {
  const _NameField({required this.initial});
  final String initial;

  @override
  ConsumerState<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends ConsumerState<_NameField> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _save() => ref
      .read(settingsProvider.notifier)
      .update((s) => s.copyWith(readerName: _c.text.trim()));

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Focus(
      onFocusChange: (f) {
        if (!f) _save();
      },
      child: TextField(
        controller: _c,
        maxLength: 40,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Your name',
          helperText: 'Used to greet you on the home page',
          prefixIcon: Icon(Icons.badge_outlined),
        ),
        onSubmitted: (_) => _save(),
      ),
    ),
  );
}

class _ServerField extends ConsumerStatefulWidget {
  const _ServerField();

  @override
  ConsumerState<_ServerField> createState() => _ServerFieldState();
}

class _ServerFieldState extends ConsumerState<_ServerField> {
  late final _c = TextEditingController(
    text: ref.read(settingsProvider).serverUrl,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _save() {
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(serverUrl: _c.text.trim()));
    ref.invalidate(sharedBooksProvider);
    ref.invalidate(hiddenBooksProvider);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(settingsProvider.select((s) => s.serverUrl));
    final shared = ref.watch(sharedBooksProvider);
    final server = AppConfig.server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: _c,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: 'Server address',
            hintText: kIsWeb
                ? 'This website (default)'
                : 'e.g. http://192.168.1.20:8080',
            prefixIcon: const Icon(Icons.link_rounded),
            suffixIcon: IconButton(
              tooltip: 'Save',
              icon: const Icon(Icons.check_rounded),
              onPressed: _save,
            ),
          ),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 6),
        Text(
          server == null
              ? 'Not connected: you can still read the classics and your own uploads.'
              : switch (shared) {
                  AsyncData(:final value) =>
                    'Connected · ${value.length} shared book${value.length == 1 ? '' : 's'}',
                  AsyncLoading() => 'Connecting…',
                  _ => 'Could not reach the server',
                },
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _StorageTile extends ConsumerWidget {
  const _StorageTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(storageProvider);
    final downloads = ref.watch(downloadsProvider);
    final mb = (storage.downloadedBytes / (1024 * 1024)).toStringAsFixed(1);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        '${downloads.length} book${downloads.length == 1 ? '' : 's'} saved for offline reading',
      ),
      subtitle: Text(
        'About $mb MB. Books are saved when you open them. Your own uploads aren’t affected by Clear.',
      ),
      trailing: TextButton(
        onPressed: downloads.isEmpty
            ? null
            : () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Delete offline copies?'),
                    content: const Text(
                      'Your shelves, progress and bookmarks are kept. Books download again when you open them.',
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
                if (ok == true) {
                  await storage.clearDownloads();
                  ref.invalidate(downloadsProvider);
                }
              },
        child: const Text('Clear'),
      ),
    );
  }
}
