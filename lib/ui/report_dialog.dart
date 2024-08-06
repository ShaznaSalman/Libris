import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/library_server.dart';
import '../models/book.dart';
import '../state/providers.dart';

/// "Report a problem with this book": sends a report to the librarian.
Future<void> showReportDialog(BuildContext context, Book book) =>
    showDialog<void>(
      context: context,
      builder: (_) => _ReportDialog(book: book),
    );

class _ReportDialog extends ConsumerStatefulWidget {
  const _ReportDialog({required this.book});
  final Book book;

  @override
  ConsumerState<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<_ReportDialog> {
  ReportReason? _reason;
  final _details = TextEditingController();
  final _contact = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_reason == null) {
      setState(() => _error = 'Choose what the problem is.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(libraryServerProvider)
          .report(
            book: widget.book,
            reason: _reason!,
            details: _details.text,
            contact: _contact.text,
          );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thanks — your report was sent to the librarian.'),
        ),
      );
    } on ServerException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final configured = ref.read(libraryServerProvider).configured;
    return AlertDialog(
      title: const Text('Report a problem'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '“${widget.book.title}”',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 12),
              if (!configured)
                const Text(
                  'Reporting needs a connection to a library server. Add one in Settings → Library server.',
                )
              else ...[
                RadioGroup<ReportReason>(
                  groupValue: _reason,
                  onChanged: (v) => setState(() => _reason = v),
                  child: Column(
                    children: [
                      for (final r in ReportReason.values)
                        RadioListTile<ReportReason>(
                          value: r,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(r.label),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _details,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 4000,
                  decoration: const InputDecoration(
                    labelText: 'Details',
                    hintText: 'What’s wrong? For copyright concerns, say who owns the rights.',
                    alignLabelWithHint: true,
                  ),
                ),
                TextField(
                  controller: _contact,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Your email (optional)',
                    helperText:
                        'Only the librarian sees this, so they can reply.',
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        if (configured)
          FilledButton(
            onPressed: _sending ? null : _send,
            child: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Send report'),
          ),
      ],
    );
  }
}
