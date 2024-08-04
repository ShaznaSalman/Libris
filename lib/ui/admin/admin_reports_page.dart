import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/library_server.dart';
import '../../state/providers.dart';
import '../widgets/book_widgets.dart';
import 'admin_shell.dart';

/// Problems readers reported, including takedown requests.
class AdminReportsPage extends ConsumerStatefulWidget {
  const AdminReportsPage({super.key});

  @override
  ConsumerState<AdminReportsPage> createState() => _AdminReportsPageState();
}

enum _Show { open, resolved, all }

class _AdminReportsPageState extends ConsumerState<AdminReportsPage> {
  _Show _show = _Show.open;

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(adminReportsProvider);
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            Expanded(child: Text('Reports', style: text.headlineMedium)),
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => ref.invalidate(adminReportsProvider),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Problems readers have reported. Copyright complaints should be handled promptly.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 16),
        SegmentedButton<_Show>(
          segments: const [
            ButtonSegment(value: _Show.open, label: Text('Open')),
            ButtonSegment(value: _Show.resolved, label: Text('Resolved')),
            ButtonSegment(value: _Show.all, label: Text('All')),
          ],
          selected: {_show},
          onSelectionChanged: (v) => setState(() => _show = v.first),
        ),
        const SizedBox(height: 16),
        ...switch (reports) {
          AsyncData(:final value) => () {
            final list = value.where(
              (r) => switch (_show) {
                _Show.open => !r.resolved,
                _Show.resolved => r.resolved,
                _Show.all => true,
              },
            );
            if (list.isEmpty) {
              return [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Text(
                      'No reports here.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ];
            }
            return [for (final r in list) _ReportCard(report: r)];
          }(),
          AsyncError(:final error) => [
            ErrorRetry(
              error: error,
              onRetry: () => ref.invalidate(adminReportsProvider),
            ),
          ],
          _ => [
            const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: CircularProgressIndicator(),
              ),
            ),
          ],
        },
      ],
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report});
  final BookReport report;

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(LibraryServer, String) call, [
    String? done,
  ]) async {
    try {
      await adminCall(ref, call);
      ref.invalidate(adminReportsProvider);
      ref.invalidate(adminHiddenProvider);
      ref.invalidate(hiddenBooksProvider);
      if (done != null && context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(done)));
      }
    } on ServerException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final hidden =
        ref.watch(hiddenBooksProvider).value?.contains(report.bookId) ?? false;
    final urgent = report.reason == ReportReason.copyright && !report.resolved;
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(report.created);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  backgroundColor: urgent ? scheme.errorContainer : null,
                  avatar: Icon(
                    urgent ? Icons.gavel_rounded : Icons.flag_outlined,
                    size: 16,
                    color: urgent ? scheme.onErrorContainer : null,
                  ),
                  label: Text(
                    report.reason.label,
                    style: TextStyle(
                      color: urgent ? scheme.onErrorContainer : null,
                    ),
                  ),
                ),
                const Spacer(),
                Text(date, style: text.bodySmall),
                if (report.resolved) ...[
                  const SizedBox(width: 8),
                  const Chip(
                    avatar: Icon(Icons.check_rounded, size: 16),
                    label: Text('Resolved'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => context.push('/book/${report.bookId}'),
              child: Text(
                report.bookTitle.isEmpty
                    ? 'Book #${report.bookId}'
                    : report.bookTitle,
                style: text.titleMedium?.copyWith(
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
            Text(
              'Book #${report.bookId}${hidden ? ' · currently hidden' : ''}',
              style: text.bodySmall,
            ),
            if (report.details.isNotEmpty) ...[
              const SizedBox(height: 10),
              SelectableText(report.details, style: text.bodyMedium),
            ],
            if (report.contact.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.alternate_email_rounded, size: 16),
                  const SizedBox(width: 6),
                  SelectableText(report.contact),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: report.contact)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => _run(
                    context,
                    ref,
                    (s, t) =>
                        s.setReportResolved(t, report.id, !report.resolved),
                  ),
                  icon: Icon(
                    report.resolved ? Icons.undo_rounded : Icons.check_rounded,
                  ),
                  label: Text(report.resolved ? 'Reopen' : 'Mark resolved'),
                ),
                if (!hidden)
                  OutlinedButton.icon(
                    onPressed: () => _run(
                      context,
                      ref,
                      (s, t) => s.hide(
                        t,
                        report.bookId,
                        title: report.bookTitle,
                        reason: 'Report #${report.id}: ${report.reason.label}',
                      ),
                      'Book hidden from every reader',
                    ),
                    icon: const Icon(Icons.visibility_off_outlined),
                    label: const Text('Hide book'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => _run(
                      context,
                      ref,
                      (s, t) => s.unhide(t, report.bookId),
                      'Book visible again',
                    ),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const Text('Show book again'),
                  ),
                TextButton.icon(
                  onPressed: () => _run(
                    context,
                    ref,
                    (s, t) => s.deleteReport(t, report.id),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete report'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
