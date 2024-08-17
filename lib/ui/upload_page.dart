import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/library_server.dart';
import '../data/taxonomy_rules.dart';
import '../models/book.dart';
import '../state/providers.dart';
import 'taxonomy_style.dart';
import 'theme/backdrop.dart';
import 'widgets/book_widgets.dart';

enum UploadMode {
  /// Saved on this device only.
  personal,

  /// Sent to the server for every reader (admin only).
  shared,
}

/// Upload a PDF, or edit an uploaded book's details when [editing] is set.
/// Pops with the saved [Book] on success.
class UploadPage extends ConsumerStatefulWidget {
  const UploadPage({super.key, required this.mode, this.editing});
  final UploadMode mode;
  final Book? editing;

  static Future<Book?> open(
    BuildContext context,
    UploadMode mode, {
    Book? editing,
  }) => Navigator.of(context).push<Book>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => UploadPage(mode: mode, editing: editing),
    ),
  );

  @override
  ConsumerState<UploadPage> createState() => _UploadPageState();
}

class _UploadPageState extends ConsumerState<UploadPage> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.editing?.title);
  late final _author = TextEditingController(
    text: widget.editing?.authorLine == 'Unknown author'
        ? ''
        : widget.editing?.authorLine,
  );
  late final _description = TextEditingController(
    text: widget.editing?.description,
  );
  late final Set<String> _genres = {...?widget.editing?.genres};
  late final Set<String> _themes = {...?widget.editing?.themes};
  late final _origin = TextEditingController(text: widget.editing?.origin);
  late final _licence = TextEditingController(text: widget.editing?.licence);
  late String _language =
      widget.editing?.languages.firstOrNull ??
      (ref.read(settingsProvider).language.isEmpty
          ? 'en'
          : ref.read(settingsProvider).language);

  Uint8List? _pdf;
  String? _fileName;
  Uint8List? _cover;
  bool _rights = false;
  bool _saving = false;
  String? _error;

  bool get _editing => widget.editing != null;
  bool get _shared => widget.mode == UploadMode.shared;

  static const maxPersonalBytes = 100 * 1024 * 1024;
  static const maxSharedBytes = 150 * 1024 * 1024;

  @override
  void dispose() {
    _title.dispose();
    _author.dispose();
    _description.dispose();
    _origin.dispose();
    _licence.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a PDF',
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final limit = _shared ? maxSharedBytes : maxPersonalBytes;
    if (bytes.length > limit) {
      setState(
        () => _error =
            'That PDF is ${_mb(bytes.length)}. The limit is ${_mb(limit)}.',
      );
      return;
    }
    if (bytes.length < 5 ||
        String.fromCharCodes(bytes.sublist(0, 5)) != '%PDF-') {
      setState(() => _error = '“${file.name}” is not a PDF file.');
      return;
    }
    setState(() {
      _pdf = bytes;
      _fileName = file.name;
      _error = null;
      if (_title.text.trim().isEmpty) {
        _title.text = _titleFromFileName(file.name);
      }
    });
  }

  Future<void> _pickCover() async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Choose a cover image',
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      setState(() => _error = 'The cover image must be under 5 MB.');
      return;
    }
    setState(() {
      _cover = bytes;
      _error = null;
    });
  }

  static String _titleFromFileName(String name) {
    var t = name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'[_\-]+'), ' ').trim();
    return t.isEmpty ? name : t[0].toUpperCase() + t.substring(1);
  }

  static String _mb(int bytes) => '${(bytes / 1048576).toStringAsFixed(1)} MB';

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (!_editing && _pdf == null) {
      setState(() => _error = 'Choose a PDF file first.');
      return;
    }
    if (_shared && !_editing && !_rights) {
      setState(
        () => _error = 'Please confirm you have the right to share this book.',
      );
      return;
    }
    final details = UploadDetails(
      title: _title.text.trim(),
      author: _author.text.trim(),
      description: _description.text.trim(),
      genres: [
        for (final g in genres)
          if (_genres.contains(g.id)) g.id,
      ],
      themes: [
        for (final t in themes)
          if (_themes.contains(t.id)) t.id,
      ],
      language: _language,
      origin: _origin.text.trim(),
      licence: _licence.text.trim(),
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final Book saved;
      if (!_shared) {
        final uploads = ref.read(personalUploadsProvider.notifier);
        if (_editing) {
          await uploads.edit(widget.editing!, details);
          saved = ref
              .read(personalUploadsProvider)
              .firstWhere((b) => b.id == widget.editing!.id);
        } else {
          saved = await uploads.add(_pdf!, details);
        }
      } else {
        final token = ref.read(adminTokenProvider);
        if (token == null) {
          throw ServerException('Please sign in as admin.', unauthorised: true);
        }
        final server = ref.read(libraryServerProvider);
        if (_editing) {
          await server.update(token, widget.editing!.id, details);
          ref.invalidate(sharedBooksProvider);
          final fresh = await ref.read(sharedBooksProvider.future);
          saved = fresh.firstWhere(
            (b) => b.id == widget.editing!.id,
            orElse: () => widget.editing!,
          );
          ref.read(libraryProvider.notifier).refreshBook(saved);
        } else {
          saved = await server.upload(
            token: token,
            pdf: _pdf!,
            fileName: _fileName ?? 'book.pdf',
            details: details,
            cover: _cover,
          );
          ref.invalidate(sharedBooksProvider);
        }
      }
      if (mounted) Navigator.of(context).pop(saved);
    } on ServerException catch (e) {
      if (e.unauthorised) await ref.read(adminTokenProvider.notifier).signOut();
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final title = _editing
        ? 'Edit details'
        : _shared
        ? 'Add a book to the library'
        : 'Upload your own PDF';

    return PageBackdrop(
      child: Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_editing ? 'Save' : 'Upload'),
              ),
            ),
          ],
        ),
        body: MaxWidth(
          width: 680,
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  _shared
                      ? 'Books added here appear in the library for every reader.'
                      : 'This PDF stays on this device. Only you can see it.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 20),
                if (!_editing) ...[
                  _FileTile(
                    icon: Icons.picture_as_pdf_outlined,
                    label: _fileName == null ? 'Choose a PDF' : _fileName!,
                    detail: _pdf == null
                        ? 'Up to ${_mb(_shared ? maxSharedBytes : maxPersonalBytes)}'
                        : _mb(_pdf!.length),
                    done: _pdf != null,
                    onTap: _saving ? null : _pickPdf,
                  ),
                  const SizedBox(height: 20),
                ],
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Title *'),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter a title' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _author,
                  decoration: const InputDecoration(labelText: 'Author'),
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _description,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    alignLabelWithHint: true,
                  ),
                  minLines: 3,
                  maxLines: 8,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: languages.containsKey(_language)
                      ? _language
                      : 'en',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Language'),
                  items: [
                    for (final MapEntry(:key, :value) in languages.entries)
                      if (key.isNotEmpty)
                        DropdownMenuItem(value: key, child: Text(value)),
                  ],
                  onChanged: (v) => setState(() => _language = v ?? 'en'),
                ),
                const SizedBox(height: 20),
                Text('Genres', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in genres)
                      FilterChip(
                        avatar: Icon(styleFor('genre', g.id).icon, size: 16),
                        label: Text(g.label),
                        selected: _genres.contains(g.id),
                        onSelected: (on) => setState(
                          () => on ? _genres.add(g.id) : _genres.remove(g.id),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('Themes', style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final t in themes)
                      FilterChip(
                        avatar: Icon(styleFor('theme', t.id).icon, size: 16),
                        label: Text(t.label),
                        selected: _themes.contains(t.id),
                        onSelected: (on) => setState(
                          () => on ? _themes.add(t.id) : _themes.remove(t.id),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  _shared ? 'Rights & source *' : 'Rights & source (optional)',
                  style: text.titleSmall,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _licence,
                  decoration: InputDecoration(
                    labelText: 'Licence',
                    hintText: 'e.g. Public domain, CC BY 4.0',
                    suffixIcon: PopupMenuButton<String>(
                      tooltip: 'Common licences',
                      icon: const Icon(Icons.arrow_drop_down_rounded),
                      onSelected: (v) => setState(() => _licence.text = v),
                      itemBuilder: (_) => [
                        for (final l in licenceOptions)
                          PopupMenuItem(value: l, child: Text(l)),
                      ],
                    ),
                  ),
                  validator: (v) => _shared && (v ?? '').trim().isEmpty
                      ? 'Say what licence it’s shared under'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _origin,
                  decoration: const InputDecoration(
                    labelText: 'Source',
                    hintText: 'Where the file came from, e.g. “Author’s website” or “OpenStax”',
                  ),
                  validator: (v) => _shared && (v ?? '').trim().isEmpty
                      ? 'Say where the file came from'
                      : null,
                ),
                if (_shared && !_editing) ...[
                  const SizedBox(height: 20),
                  _FileTile(
                    icon: Icons.image_outlined,
                    label: _cover == null
                        ? 'Add a cover image (optional)'
                        : 'Cover image added',
                    detail: _cover == null
                        ? 'JPEG or PNG, up to 5 MB'
                        : _mb(_cover!.length),
                    done: _cover != null,
                    preview: _cover,
                    onTap: _saving ? null : _pickCover,
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _rights,
                    onChanged: (v) => setState(() => _rights = v ?? false),
                    title: const Text('I have the right to share this book'),
                    subtitle: const Text(
                      'It is in the public domain, it is my own work, or I have the copyright holder’s permission.',
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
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

class _FileTile extends StatelessWidget {
  const _FileTile({
    required this.icon,
    required this.label,
    required this.detail,
    required this.done,
    required this.onTap,
    this.preview,
  });
  final IconData icon;
  final String label;
  final String detail;
  final bool done;
  final VoidCallback? onTap;
  final Uint8List? preview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: done ? scheme.primaryContainer : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              if (preview != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.memory(
                    preview!,
                    width: 40,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                )
              else
                Icon(done ? Icons.check_circle : icon, size: 32),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.titleSmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(detail, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              Text(
                done ? 'Change' : 'Browse',
                style: TextStyle(color: scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
