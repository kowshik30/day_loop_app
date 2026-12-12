import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../notifications/notification_scheduler.dart';
import 'export_service.dart';

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({this.initialFrom, this.initialTo, super.key});
  final DateTime? initialFrom, initialTo;
  @override
  ConsumerState<ExportScreen> createState() => _ExportState();
}

class _ExportState extends ConsumerState<ExportScreen> {
  late DateTime from, to;
  String range = 'Custom', format = 'pdf';
  Set<String> sections = reportSections.keys
      .where((k) => !['notes', 'reflections'].contains(k))
      .toSet();
  bool busy = false;
  Uint8List? bytes;
  String? filePath;
  @override
  void initState() {
    super.initState();
    from = widget.initialFrom ?? dayDate(DateTime.now());
    to = widget.initialTo ?? from;
  }

  void _range(String value) {
    final now = dayDate(DateTime.now());
    range = value;
    to = now;
    switch (value) {
      case 'Today':
        from = now;
      case 'Yesterday':
        from = now.subtract(const Duration(days: 1));
        to = from;
      case 'This week':
        from = now.subtract(Duration(days: now.weekday - 1));
      case 'Last week':
        to = now.subtract(Duration(days: now.weekday));
        from = to.subtract(const Duration(days: 6));
      case 'This month':
        from = DateTime(now.year, now.month);
      case 'Last month':
        from = DateTime(now.year, now.month - 1);
        to = DateTime(now.year, now.month, 0);
      case 'This year':
        from = DateTime(now.year);
      case 'All history':
        final app = ref.read(appProvider);
        final dates = {
          ...app.tasks.map((t) => t.day),
          ...app.days.map((d) => d['id'] as String),
          ...app.reflections.map((r) => r['id'] as String),
        }.toList()..sort();
        from = dates.isEmpty ? now : DateTime.parse(dates.first);
        to = dates.isNotEmpty && dates.last.compareTo(dayKey(now)) > 0
            ? DateTime.parse(dates.last)
            : now;
      case 'Custom':
        break;
    }
    bytes = null;
    filePath = null;
  }

  String get filename => range == 'All history'
      ? 'DayLoop_Complete_History.$format'
      : dayKey(from) == dayKey(to)
      ? 'DayLoop_Daily_Report_${dayKey(from)}.$format'
      : 'DayLoop_History_${dayKey(from)}_to_${dayKey(to)}.$format';
  String get mime => format == 'pdf'
      ? 'application/pdf'
      : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Export your story')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'A little perspective to take with you. Reports are generated entirely on your device.',
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: ValueKey(range),
          initialValue: range,
          decoration: const InputDecoration(labelText: 'Date range'),
          items: [
            'Today',
            'Yesterday',
            'This week',
            'Last week',
            'This month',
            'Last month',
            'This year',
            'All history',
            'Custom',
          ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
          onChanged: busy ? null : (v) => setState(() => _range(v!)),
        ),
        ListTile(
          title: Text(
            '${friendlyDate(dayKey(from))} — ${friendlyDate(dayKey(to))}',
          ),
          subtitle: const Text('Tap to choose a custom period'),
          trailing: const Icon(Icons.date_range),
          onTap: busy
              ? null
              : () async {
                  final r = await showDateRangePicker(
                    context: context,
                    initialDateRange: DateTimeRange(start: from, end: to),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (r != null) {
                    setState(() {
                      range = 'Custom';
                      from = r.start;
                      to = r.end;
                      bytes = null;
                    });
                  }
                },
        ),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
              value: 'pdf',
              label: Text('PDF'),
              icon: Icon(Icons.picture_as_pdf_outlined),
            ),
            ButtonSegment(
              value: 'xlsx',
              label: Text('Excel'),
              icon: Icon(Icons.table_chart_outlined),
            ),
          ],
          selected: {format},
          onSelectionChanged: busy
              ? null
              : (s) => setState(() {
                  format = s.first;
                  bytes = null;
                  filePath = null;
                }),
        ),
        const SectionTitle('Include in your report'),
        ...reportSections.entries.map(
          (e) => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(e.value),
            subtitle: ['notes', 'reflections'].contains(e.key)
                ? const Text('Private · only included when selected')
                : null,
            value: sections.contains(e.key),
            onChanged: busy
                ? null
                : (v) => setState(() {
                    v! ? sections.add(e.key) : sections.remove(e.key);
                    bytes = null;
                    filePath = null;
                  }),
          ),
        ),
        if (busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          const Text('Gathering your progress and preparing your report…'),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : () => guard(context, _generate),
          icon: const Icon(Icons.auto_stories_outlined),
          label: const Text('Generate report'),
        ),
        if (bytes != null) ...[
          const SizedBox(height: 16),
          Text(filename),
          const SizedBox(height: 12),
          if (format == 'pdf')
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Report preview')),
                    body: PdfPreview(
                      build: (_) => bytes!,
                      pdfFileName: filename,
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.visibility_outlined),
              label: const Text('Preview PDF'),
            ),
          OutlinedButton.icon(
            onPressed: () => guard(context, () async {
              final uri = await NotificationScheduler.channel
                  .invokeMethod<String>('saveFile', {
                    'name': filename,
                    'mime': mime,
                    'bytes': bytes,
                  });
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      uri == null
                          ? 'Save cancelled'
                          : 'Report saved to your selected destination',
                    ),
                  ),
                );
              }
            }),
            icon: const Icon(Icons.folder_open_outlined),
            label: const Text('Save · select destination'),
          ),
          OutlinedButton.icon(
            onPressed: () => guard(context, () async {
              final path = await _temp();
              await SharePlus.instance.share(
                ShareParams(
                  files: [XFile(path, mimeType: mime)],
                  subject: 'My DayLoop report',
                ),
              );
            }),
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share report'),
          ),
          OutlinedButton.icon(
            onPressed: () => guard(context, () async {
              final path = await _temp();
              await NotificationScheduler.channel.invokeMethod('openFile', {
                'path': path,
                'mime': mime,
              });
            }),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open file'),
          ),
          if (format == 'pdf')
            OutlinedButton.icon(
              onPressed: () =>
                  Printing.layoutPdf(onLayout: (_) => bytes!, name: filename),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Print PDF'),
            ),
        ],
        const SizedBox(height: 32),
      ],
    ),
  );
  Future<String> _temp() async {
    if (filePath != null) {
      return filePath!;
    }
    final directory = await getTemporaryDirectory();
    final file = File(
      '${directory.path}/${DateTime.now().microsecondsSinceEpoch}_$filename',
    );
    await file.writeAsBytes(bytes!, flush: true);
    return filePath = file.path;
  }

  Future<void> _generate() async {
    if (to.isBefore(from)) {
      throw StateError('Choose a valid date range.');
    }
    if (sections.isEmpty) {
      throw StateError('Select at least one report section.');
    }
    setState(() => busy = true);
    try {
      final app = ref.read(appProvider);
      final fonts = await Future.wait(
        [
          'Lato-Regular.ttf',
          'Lato-Bold.ttf',
          'DejaVuSans.ttf',
        ].map((f) => rootBundle.load('assets/fonts/$f')),
      );
      final input = <String, dynamic>{
        'tasks': app.tasks.map((t) => t.toMap()).toList(),
        'days': app.days,
        'settings': app.settings.data,
        'achievements': app.achievements,
        'focus_sessions': app.focusSessions,
        'weekly_goals': app.goals,
        'weekly_reviews': app.weeklyReviews,
        'reflections': app.reflections,
        'from': dayKey(from),
        'to': dayKey(to),
        'generated': DateTime.now().toIso8601String(),
        'sections': sections.toList(),
        'format': format,
        'font': fonts[0].buffer.asUint8List(),
        'bold': fonts[1].buffer.asUint8List(),
        'fallback': fonts[2].buffer.asUint8List(),
      };
      final result = await compute(generateReport, input);
      if (mounted) {
        setState(() {
          bytes = result;
          filePath = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }
}
