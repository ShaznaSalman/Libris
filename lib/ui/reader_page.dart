import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../data/text_parser.dart';
import '../models/book.dart';
import '../models/library_entry.dart';
import '../state/providers.dart';
import 'pdf_reader_page.dart';
import 'widgets/book_widgets.dart';
import 'widgets/reader_settings_panel.dart';

class ReaderPage extends ConsumerWidget {
  const ReaderPage({super.key, required this.id, this.jumpTo});
  final int id;

  /// Paragraph to open at (e.g. from a bookmark); defaults to saved progress.
  final int? jumpTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(bookProvider(id));

    Widget status(Widget child) => Scaffold(
      appBar: AppBar(title: Text(book.value?.title ?? '')),
      body: Center(child: child),
    );

    if (book case AsyncError(:final error)) {
      return status(
        ErrorRetry(
          error: error,
          onRetry: () => ref.invalidate(bookProvider(id)),
        ),
      );
    }

    // Uploaded books are PDFs and never have a Gutenberg text edition.
    final isUpload = id < 0 || id >= firstSharedId;
    if (isUpload) {
      if (book case AsyncData(value: final b)) {
        return PdfReaderView(book: b, jumpTo: jumpTo);
      }
      return status(const CircularProgressIndicator());
    }

    final text = ref.watch(bookTextProvider(id));
    if (text case AsyncError(:final error)) {
      return status(
        ErrorRetry(
          error: error,
          onRetry: () => ref.invalidate(bookTextProvider(id)),
        ),
      );
    }
    if (book case AsyncData(value: final b)) {
      if (text case AsyncData(value: final parsed)) {
        return _Reader(book: b, parsed: parsed, jumpTo: jumpTo);
      }
    }
    return status(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            ref.read(storageProvider).hasText(id)
                ? 'Opening…'
                : 'Downloading book…',
          ),
        ],
      ),
    );
  }
}

class _Reader extends ConsumerStatefulWidget {
  const _Reader({required this.book, required this.parsed, this.jumpTo});
  final Book book;
  final ParsedBook parsed;
  final int? jumpTo;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> {
  final _scroll = ItemScrollController();
  final _positions = ItemPositionsListener.create();
  late final LibraryNotifier _library;
  late final int _initial;
  late int _current;
  double? _dragging;
  bool _chrome = true;
  Timer? _saveTimer;

  List<Paragraph> get _paras => widget.parsed.paragraphs;
  int get _last => _paras.isEmpty ? 0 : _paras.length - 1;

  @override
  void initState() {
    super.initState();
    _library = ref.read(libraryProvider.notifier);
    final saved = ref.read(libraryProvider)[widget.book.id]?.paragraph ?? 0;
    _initial = (widget.jumpTo ?? saved).clamp(0, _last);
    _current = _initial;
    _positions.itemPositions.addListener(_onScroll);
    // Mark as opened after the first frame (can't modify providers mid-build).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _library.opened(widget.book);
    });
  }

  @override
  void dispose() {
    _positions.itemPositions.removeListener(_onScroll);
    _saveTimer?.cancel();
    _save();
    if (!kIsWeb) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onScroll() {
    final visible = _positions.itemPositions.value.where(
      (p) => p.itemTrailingEdge > 0.02 && p.index <= _last,
    );
    if (visible.isEmpty) return;
    final first = visible.map((p) => p.index).reduce((a, b) => a < b ? a : b);
    if (first == _current) return;
    setState(() => _current = first);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _save);
  }

  void _save() => _library.saveProgress(
    widget.book.id,
    _current,
    _last == 0 ? 1 : _current / _last,
  );

  void _jump(int index) {
    _scroll.jumpTo(index: index.clamp(0, _last));
    setState(() => _current = index.clamp(0, _last));
    _save();
  }

  void _toggleChrome() {
    setState(() => _chrome = !_chrome);
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(
        _chrome ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
      );
    }
  }

  String? get _chapterTitle {
    String? title;
    for (final c in widget.parsed.chapters) {
      if (c.paragraph > _current) break;
      title = c.title;
    }
    return title;
  }

  void _toggleBookmark(LibraryEntry? entry) {
    final marked =
        entry?.bookmarks.any((b) => b.paragraph == _current) ?? false;
    if (marked) {
      _library.removeBookmark(widget.book.id, _current);
    } else {
      final t = _paras[_current].text.replaceAll('\n', ' ');
      _library.addBookmark(
        widget.book.id,
        Bookmark(
          paragraph: _current,
          snippet: t.length > 140 ? '${t.substring(0, 140)}…' : t,
          created: DateTime.now(),
        ),
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Bookmark added')));
    }
  }

  Future<void> _openContents() async {
    final index = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ContentsSheet(
        book: widget.book,
        parsed: widget.parsed,
        current: _current,
      ),
    );
    if (index != null) _jump(index);
  }

  void _openSettings() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ReaderSettingsPanel(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final entry = ref.watch(libraryProvider.select((l) => l[widget.book.id]));
    final scheme = Theme.of(context).colorScheme;
    final bg = s.readerTheme.background ?? scheme.surface;
    final fg = s.readerTheme.foreground ?? scheme.onSurface;
    final base = GoogleFonts.getFont(
      s.font.family,
      fontSize: s.fontSize,
      height: s.lineHeight,
      color: fg,
    );
    final marked =
        entry?.bookmarks.any((b) => b.paragraph == _current) ?? false;
    final pct = _last == 0 ? 100 : (_current * 100 / _last).round();
    final topInset = MediaQuery.paddingOf(context).top;

    final list = ScrollablePositionedList.builder(
      itemScrollController: _scroll,
      itemPositionsListener: _positions,
      initialScrollIndex: _initial,
      itemCount: _paras.length + 1,
      padding: EdgeInsets.only(top: topInset + 64, bottom: 96),
      itemBuilder: (context, i) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: i == _paras.length
                ? _EndOfBook(book: widget.book, entry: entry, color: fg)
                : _ParagraphView(
                    paragraph: _paras[i],
                    style: base,
                    justify: s.justify,
                  ),
          ),
        ),
      ),
    );

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: scheme.copyWith(surface: bg, onSurface: fg),
      ),
      child: Scaffold(
        backgroundColor: bg,
        body: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _jump(_current + 3),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _jump(_current - 3),
          },
          child: Focus(
            autofocus: true,
            child: Stack(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _toggleChrome,
                  child: SelectionArea(child: list),
                ),
                // Top bar
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _Fade(
                    visible: _chrome,
                    child: Material(
                      color: bg,
                      elevation: 1,
                      child: SafeArea(
                        bottom: false,
                        child: SizedBox(
                          height: 56,
                          child: Row(
                            children: [
                              BackButton(
                                color: fg,
                                onPressed: () => context.canPop()
                                    ? context.pop()
                                    : context.go('/book/${widget.book.id}'),
                              ),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.book.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: fg,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (_chapterTitle != null)
                                      Text(
                                        _chapterTitle!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: fg.withValues(alpha: 0.7),
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Contents, bookmarks & search',
                                color: fg,
                                icon: const Icon(Icons.toc),
                                onPressed: _openContents,
                              ),
                              IconButton(
                                tooltip: marked
                                    ? 'Remove bookmark'
                                    : 'Bookmark this page',
                                color: fg,
                                icon: Icon(
                                  marked
                                      ? Icons.bookmark
                                      : Icons.bookmark_border,
                                ),
                                onPressed: () => _toggleBookmark(entry),
                              ),
                              IconButton(
                                tooltip: 'Text settings',
                                color: fg,
                                icon: const Icon(Icons.text_fields),
                                onPressed: _openSettings,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Bottom progress bar
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: _Fade(
                    visible: _chrome,
                    child: Material(
                      color: bg,
                      elevation: 1,
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Slider(
                                  value: (_dragging ?? _current.toDouble())
                                      .clamp(0, _last.toDouble()),
                                  max: _last == 0 ? 1 : _last.toDouble(),
                                  label:
                                      '${((_dragging ?? 0) * 100 / (_last == 0 ? 1 : _last)).round()}%',
                                  divisions: _last > 0 ? _last : null,
                                  onChanged: (v) =>
                                      setState(() => _dragging = v),
                                  onChangeEnd: (v) {
                                    setState(() => _dragging = null);
                                    _jump(v.round());
                                  },
                                ),
                              ),
                              SizedBox(
                                width: 48,
                                child: Text(
                                  '$pct%',
                                  textAlign: TextAlign.end,
                                  style: TextStyle(color: fg),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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

class _Fade extends StatelessWidget {
  const _Fade({required this.visible, required this.child});
  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: child,
    ),
  );
}

final _italic = RegExp(r'_([^_\n]+?)_');

class _ParagraphView extends StatelessWidget {
  const _ParagraphView({
    required this.paragraph,
    required this.style,
    required this.justify,
  });
  final Paragraph paragraph;
  final TextStyle style;
  final bool justify;

  @override
  Widget build(BuildContext context) {
    if (paragraph.isHeading) {
      return Padding(
        padding: const EdgeInsets.only(top: 40, bottom: 20),
        child: Text(
          paragraph.text,
          textAlign: TextAlign.center,
          style: style.copyWith(
            fontSize: (style.fontSize ?? 18) * 1.3,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: (style.fontSize ?? 18) * 0.9),
      child: Text.rich(
        TextSpan(children: _spans(paragraph.text, style)),
        style: style,
        textAlign: paragraph.preformatted
            ? TextAlign.start
            : (justify ? TextAlign.justify : TextAlign.start),
      ),
    );
  }

  /// Gutenberg marks italics as _like this_.
  static List<InlineSpan> _spans(String text, TextStyle style) {
    final spans = <InlineSpan>[];
    var pos = 0;
    for (final m in _italic.allMatches(text)) {
      if (m.start > pos) {
        spans.add(TextSpan(text: text.substring(pos, m.start)));
      }
      spans.add(
        TextSpan(
          text: m.group(1),
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
      pos = m.end;
    }
    if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));
    return spans;
  }
}

class _EndOfBook extends ConsumerWidget {
  const _EndOfBook({
    required this.book,
    required this.entry,
    required this.color,
  });
  final Book book;
  final LibraryEntry? entry;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final finished = entry?.shelf == Shelf.finished;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Text('❦', style: TextStyle(fontSize: 32, color: color)),
          const SizedBox(height: 12),
          Text(
            'The end of “${book.title}”',
            textAlign: TextAlign.center,
            style: GoogleFonts.literata(fontSize: 18, color: color),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: finished
                ? null
                : () {
                    ref
                        .read(libraryProvider.notifier)
                        .setShelf(book, Shelf.finished);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Moved to your Finished shelf'),
                      ),
                    );
                  },
            icon: Icon(finished ? Icons.task_alt : Icons.check),
            label: Text(finished ? 'Finished' : 'Mark as finished'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.go('/discover'),
            child: const Text('Find your next book'),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet with chapters, bookmarks and find-in-book.
class _ContentsSheet extends ConsumerStatefulWidget {
  const _ContentsSheet({
    required this.book,
    required this.parsed,
    required this.current,
  });
  final Book book;
  final ParsedBook parsed;
  final int current;

  @override
  ConsumerState<_ContentsSheet> createState() => _ContentsSheetState();
}

class _ContentsSheetState extends ConsumerState<_ContentsSheet> {
  String _query = '';

  List<(int, String)> get _matches {
    final q = _query.trim().toLowerCase();
    if (q.length < 2) return const [];
    final out = <(int, String)>[];
    final paras = widget.parsed.paragraphs;
    for (var i = 0; i < paras.length && out.length < 300; i++) {
      final t = paras[i].text;
      final at = t.toLowerCase().indexOf(q);
      if (at < 0) continue;
      final start = (at - 50).clamp(0, t.length);
      final end = (at + q.length + 80).clamp(0, t.length);
      out.add((
        i,
        '${start > 0 ? '…' : ''}${t.substring(start, end).replaceAll('\n', ' ')}${end < t.length ? '…' : ''}',
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(libraryProvider.select((l) => l[widget.book.id]));
    final chapters = widget.parsed.chapters;
    var currentChapter = -1;
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].paragraph <= widget.current) currentChapter = i;
    }
    final total = widget.parsed.paragraphs.length;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Contents'),
                Tab(text: 'Bookmarks'),
                Tab(text: 'Search'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  chapters.isEmpty
                      ? const _Empty(
                          'No chapters found in this book. Use the slider to move around.',
                        )
                      : ListView.builder(
                          itemCount: chapters.length,
                          itemBuilder: (_, i) => ListTile(
                            selected: i == currentChapter,
                            title: Text(chapters[i].title),
                            trailing: Text(
                              '${(chapters[i].paragraph * 100 / (total == 0 ? 1 : total)).round()}%',
                            ),
                            onTap: () =>
                                Navigator.pop(context, chapters[i].paragraph),
                          ),
                        ),
                  (entry?.bookmarks ?? const []).isEmpty
                      ? const _Empty(
                          'Tap the bookmark icon while reading to save your place.',
                        )
                      : ListView(
                          children: [
                            for (final b in entry!.bookmarks)
                              ListTile(
                                leading: const Icon(Icons.bookmark),
                                title: Text(
                                  b.snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${(b.paragraph * 100 / (total == 0 ? 1 : total)).round()}%',
                                ),
                                trailing: IconButton(
                                  tooltip: 'Delete bookmark',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => ref
                                      .read(libraryProvider.notifier)
                                      .removeBookmark(
                                        widget.book.id,
                                        b.paragraph,
                                      ),
                                ),
                                onTap: () =>
                                    Navigator.pop(context, b.paragraph),
                              ),
                          ],
                        ),
                  Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: TextField(
                          autofocus: false,
                          decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Find in this book',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final m = _matches;
                            if (_query.trim().length < 2) {
                              return const _Empty('Type at least two letters.');
                            }
                            if (m.isEmpty) return const _Empty('No matches.');
                            return ListView.builder(
                              itemCount: m.length,
                              itemBuilder: (_, i) => ListTile(
                                title: _Highlight(
                                  text: m[i].$2,
                                  query: _query.trim(),
                                ),
                                onTap: () => Navigator.pop(context, m[i].$1),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight({required this.text, required this.query});
  final String text;
  final String query;

  @override
  Widget build(BuildContext context) {
    final at = text.toLowerCase().indexOf(query.toLowerCase());
    if (at < 0) return Text(text);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, at)),
          TextSpan(
            text: text.substring(at, at + query.length),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            ),
          ),
          TextSpan(text: text.substring(at + query.length)),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
