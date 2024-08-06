import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/book.dart';
import '../models/library_entry.dart';
import '../state/providers.dart';
import 'widgets/book_widgets.dart';

/// Reader for uploaded PDFs. Progress and bookmarks use page numbers
/// (stored in LibraryEntry.paragraph, 1-based).
class PdfReaderView extends ConsumerWidget {
  const PdfReaderView({super.key, required this.book, this.jumpTo});
  final Book book;
  final int? jumpTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(pdfBytesProvider(book.id));
    return switch (bytes) {
      AsyncData(:final value) => _PdfReader(
        book: book,
        bytes: value,
        jumpTo: jumpTo,
      ),
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: Text(book.title)),
        body: Center(
          child: ErrorRetry(
            error: error,
            onRetry: () => ref.invalidate(pdfBytesProvider(book.id)),
          ),
        ),
      ),
      _ => Scaffold(
        appBar: AppBar(title: Text(book.title)),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Opening PDF…'),
            ],
          ),
        ),
      ),
    };
  }
}

class _PdfReader extends ConsumerStatefulWidget {
  const _PdfReader({required this.book, required this.bytes, this.jumpTo});
  final Book book;
  final Uint8List bytes;
  final int? jumpTo;

  @override
  ConsumerState<_PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends ConsumerState<_PdfReader> {
  final _controller = PdfViewerController();
  late final LibraryNotifier _library;
  late final int _initialPage;
  int _page = 1;
  int _pageCount = 0;
  double? _dragging;
  Timer? _saveTimer;

  /// Created once and reused on every rebuild. pdfrx 2.4 never loads the
  /// document if the widget is rebuilt with a new (equal) reference while
  /// the PDF engine is still starting up.
  late final PdfDocumentRef _document = PdfDocumentRefData(
    widget.bytes,
    sourceName: 'libris-${widget.book.id}',
  );

  @override
  void initState() {
    super.initState();
    _library = ref.read(libraryProvider.notifier);
    final saved = ref.read(libraryProvider)[widget.book.id]?.paragraph ?? 1;
    _initialPage = (widget.jumpTo ?? saved).clamp(1, 1 << 20);
    _page = _initialPage;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _library.opened(widget.book),
    );
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _save();
    super.dispose();
  }

  void _save() {
    if (_pageCount == 0) return;
    _library.saveProgress(
      widget.book.id,
      _page,
      _pageCount <= 1 ? 1 : (_page - 1) / (_pageCount - 1),
    );
  }

  void _onPageChanged(int? page) {
    if (page == null || page == _page) return;
    setState(() => _page = page);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _save);
  }

  void _goTo(int page) {
    if (_pageCount == 0) return;
    _controller.goToPage(pageNumber: page.clamp(1, _pageCount));
  }

  void _toggleBookmark(LibraryEntry? entry) {
    final marked = entry?.bookmarks.any((b) => b.paragraph == _page) ?? false;
    if (marked) {
      _library.removeBookmark(widget.book.id, _page);
    } else {
      _library.addBookmark(
        widget.book.id,
        Bookmark(
          paragraph: _page,
          snippet: 'Page $_page',
          created: DateTime.now(),
        ),
      );
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Bookmarked page $_page')));
    }
  }

  Future<void> _showBookmarks(LibraryEntry? entry) async {
    final page = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) {
        final marks = entry?.bookmarks ?? const <Bookmark>[];
        if (marks.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Tap the bookmark icon to save a page.',
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView(
          shrinkWrap: true,
          children: [
            for (final b in marks)
              ListTile(
                leading: const Icon(Icons.bookmark),
                title: Text('Page ${b.paragraph}'),
                onTap: () => Navigator.pop(c, b.paragraph),
              ),
          ],
        );
      },
    );
    if (page != null) _goTo(page);
  }

  Future<void> _askPage() async {
    final controller = TextEditingController(text: '$_page');
    final page = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(helperText: '1 – $_pageCount'),
          onSubmitted: (v) => Navigator.pop(c, int.tryParse(v)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, int.tryParse(controller.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    if (page != null) _goTo(page);
  }

  @override
  Widget build(BuildContext context) {
    final entry = ref.watch(libraryProvider.select((l) => l[widget.book.id]));
    final readerTheme = ref.watch(
      settingsProvider.select((s) => s.readerTheme),
    );
    final scheme = Theme.of(context).colorScheme;
    final dark =
        readerTheme == ReaderTheme.dark ||
        readerTheme == ReaderTheme.black ||
        (readerTheme == ReaderTheme.auto &&
            Theme.of(context).brightness == Brightness.dark);
    final marked = entry?.bookmarks.any((b) => b.paragraph == _page) ?? false;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go('/book/${widget.book.id}'),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.book.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (_pageCount > 0)
              Text(
                'Page $_page of $_pageCount',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Go to page',
            icon: const Icon(Icons.numbers),
            onPressed: _pageCount == 0 ? null : _askPage,
          ),
          IconButton(
            tooltip: 'Bookmarks',
            icon: const Icon(Icons.bookmarks_outlined),
            onPressed: () => _showBookmarks(entry),
          ),
          IconButton(
            tooltip: marked ? 'Remove bookmark' : 'Bookmark this page',
            icon: Icon(marked ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () => _toggleBookmark(entry),
          ),
        ],
      ),
      body: PdfViewer(
        _document,
        controller: _controller,
        initialPageNumber: _initialPage,
        params: PdfViewerParams(
          backgroundColor: dark
              ? const Color(0xFF1E1E1E)
              : scheme.surfaceContainerHighest,
          margin: 12,
          onViewerReady: (document, controller) {
            setState(() {
              _pageCount = document.pages.length;
              _page = controller.pageNumber ?? _initialPage;
            });
            _save();
          },
          onPageChanged: _onPageChanged,
          loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
              const Center(child: CircularProgressIndicator()),
          errorBannerBuilder: (context, error, stackTrace, documentRef) =>
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'This PDF could not be opened.\n$error',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
        ),
      ),
      bottomNavigationBar: _pageCount <= 1
          ? null
          : BottomAppBar(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: (_dragging ?? _page.toDouble()).clamp(
                        1,
                        _pageCount.toDouble(),
                      ),
                      min: 1,
                      max: _pageCount.toDouble(),
                      divisions: _pageCount - 1,
                      label: '${(_dragging ?? _page).round()}',
                      onChanged: (v) => setState(() => _dragging = v),
                      onChangeEnd: (v) {
                        setState(() => _dragging = null);
                        _goTo(v.round());
                      },
                    ),
                  ),
                  SizedBox(
                    width: 48,
                    child: Text(
                      '${_pageCount <= 1 ? 100 : ((_page - 1) * 100 / (_pageCount - 1)).round()}%',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
