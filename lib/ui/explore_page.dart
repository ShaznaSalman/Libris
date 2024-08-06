import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/taxonomy_rules.dart';
import '../state/providers.dart';
import 'widgets/book_widgets.dart';

/// Search, plus every way to browse: genres, themes and eras.
class ExplorePage extends ConsumerStatefulWidget {
  const ExplorePage({super.key, this.initialQuery, this.focus = false});
  final String? initialQuery;
  final bool focus;

  @override
  ConsumerState<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends ConsumerState<ExplorePage> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  final _focus = FocusNode();
  late String _query = widget.initialQuery?.trim() ?? '';
  Timer? _debounce;

  static const _suggestions = [
    'Jane Austen',
    'Sherlock Holmes',
    'Dickens',
    'Shakespeare',
    'Dracula',
    'Tolstoy',
    'Mark Twain',
    'Jules Verne',
    'Plato',
    'Brontë',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.focus) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _focus.requestFocus(),
      );
    }
  }

  @override
  void didUpdateWidget(ExplorePage old) {
    super.didUpdateWidget(old);
    if (widget.focus && !old.focus) _focus.requestFocus();
  }

  void _submit(String q) {
    _debounce?.cancel();
    setState(() => _query = q.trim());
  }

  void _changed(String q) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => _submit(q));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(settingsProvider.select((s) => s.language));
    final counts =
        ref.watch(facetCountsProvider).value ?? const <String, int>{};
    final text = Theme.of(context).textTheme;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Explore', style: text.headlineMedium),
          const SizedBox(height: 14),
          SearchBar(
            controller: _controller,
            focusNode: _focus,
            hintText: 'Titles, authors…',
            leading: const Icon(Icons.search_rounded),
            trailing: [
              if (_controller.text.isNotEmpty)
                IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _controller.clear();
                    _submit('');
                  },
                ),
            ],
            onChanged: _changed,
            onSubmitted: _submit,
            textInputAction: TextInputAction.search,
          ),
        ],
      ),
    );

    if (_query.length >= 2) {
      return Scaffold(
        body: SafeArea(
          child: MaxWidth(
            width: 1400,
            child: CatalogGrid(
              header: header,
              query: (search: _query, facet: '', language: lang),
            ),
          ),
        ),
      );
    }

    Widget grid(String kind, List<Facet> facets, {double extent = 200}) {
      final visible = facets
          .where((f) => counts.isEmpty || (counts['$kind:${f.id}'] ?? 0) > 0)
          .toList();
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: extent,
            mainAxisExtent: 100,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: visible.length,
          itemBuilder: (_, i) => FacetTile(
            kind: kind,
            id: visible[i].id,
            label: visible[i].label,
            count: counts['$kind:${visible[i].id}'],
            height: 100,
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: MaxWidth(
          width: 1400,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: header),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _suggestions)
                        ActionChip(
                          avatar: const Icon(
                            Icons.north_west_rounded,
                            size: 16,
                          ),
                          label: Text(s),
                          onPressed: () {
                            _controller.text = s;
                            _submit(s);
                          },
                        ),
                    ],
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SectionTitle('Genres', subtitle: 'What kind of book?'),
              ),
              grid('genre', genres),
              const SliverToBoxAdapter(
                child: SectionTitle('Themes', subtitle: 'What it’s about'),
              ),
              grid('theme', themes),
              const SliverToBoxAdapter(
                child: SectionTitle('Eras', subtitle: 'When it was written'),
              ),
              grid('era', eras, extent: 260),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          ),
        ),
      ),
    );
  }
}
