import 'dart:typed_data';

import 'package:excel/excel.dart' as x;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../shared/models/models.dart';
import '../utilities/analytics.dart';

const reportSections = {
  'summary': 'Productivity summary',
  'history': 'Daily task history',
  'completed': 'Detailed completed tasks',
  'pending': 'Pending tasks',
  'resolved': 'Cancelled & rescheduled tasks',
  'priority': 'Priority analysis',
  'category': 'Category analysis',
  'streaks': 'Streaks & achievements',
  'reflections': 'Daily reflections',
  'lists': 'Historical Smart Lists',
  'charts': 'Charts & visualizations',
  'focus': 'Focus sessions',
  'goals': 'Weekly goals',
  'reviews': 'Weekly review summaries',
  'notes': 'Private notes',
};

/// Runs in an isolate; no database handles, plugins or UI objects cross the boundary.
Future<Uint8List> generateReport(Map<String, dynamic> input) async {
  final tasks = (input['tasks'] as List)
      .map((m) => Task.fromMap(Map<String, dynamic>.from(m)))
      .toList();
  final days = (input['days'] as List)
      .map((m) => Map<String, dynamic>.from(m))
      .toList();
  final a = Analytics(
    tasks,
    days,
    AppSettings(Map<String, dynamic>.from(input['settings'])),
  );
  final sections = (input['sections'] as List).cast<String>().toSet();
  final from = input['from'] as String, to = input['to'] as String;
  final range =
      tasks
          .where((t) => t.day.compareTo(from) >= 0 && t.day.compareTo(to) <= 0)
          .toList()
        ..sort((a, b) => a.day.compareTo(b.day));
  final grouped = <String, List<Task>>{};
  for (final task in range) {
    grouped.putIfAbsent(task.day, () => []).add(task);
  }
  final summaries = <DaySummary>[];
  var cursor = DateTime.parse(from);
  final last = DateTime.parse(to);
  while (!cursor.isAfter(last)) {
    final key = dayKey(cursor);
    summaries.add(
      DaySummary(
        key,
        grouped[key] ?? [],
        skipped: days.any((d) => d['id'] == key && d['skipped'] == true),
        active:
            days.where((e) => e['id'] == key).firstOrNull?['active'] as bool? ??
            a.settings.active(cursor),
      ),
    );
    cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
  }
  final dailyStreak = <String, int>{};
  final historical = a.past;
  var runningStreak = 0, index = 0;
  for (final day in summaries) {
    while (index < historical.length &&
        historical[index].day.compareTo(day.day) <= 0) {
      final prior = historical[index++];
      if (!prior.skipped && prior.active && prior.planned > 0) {
        if (prior.perfect) {
          runningStreak++;
        } else if (prior.day != todayKey) {
          runningStreak = 0;
        }
      }
    }
    dailyStreak[day.day] = runningStreak;
  }
  final tables = <String, List<List<dynamic>>>{};
  if (sections.contains('summary')) {
    tables['Summary'] = [
      ['Metric', 'Value'],
      ['Date range', '$from to $to'],
      ['Generated', input['generated']],
      ['Planned tasks', range.length],
      ['Completed tasks', range.where((t) => t.status == 'completed').length],
      ['Completion percentage', a.rate(range)],
      ['Weighted completion percentage', a.weighted(range)],
      ['Current streak (all history)', a.currentStreak],
      ['Longest streak (all history)', a.longestStreak],
      [
        'Average completed per day',
        range.where((t) => t.status == 'completed').length /
            summaries.length.clamp(1, 999999),
      ],
    ];
  }
  if (sections.contains('history')) {
    tables['Daily History'] = [
      [
        'Date',
        'Total planned',
        'Completed',
        'Pending',
        'Cancelled',
        'Rescheduled',
        'Completion %',
        'Weighted %',
        'Day status',
        'Streak',
      ],
      ...summaries.map(
        (s) => [
          DateTime.parse(s.day),
          s.planned,
          s.completed,
          s.pending,
          s.cancelled,
          s.rescheduled,
          s.rate,
          s.weighted,
          s.status,
          dailyStreak[s.day] ?? 0,
        ],
      ),
    ];
  }
  final selectedTasks = range
      .where(
        (t) =>
            (sections.contains('completed') && t.status == 'completed') ||
            (sections.contains('pending') && t.pending) ||
            (sections.contains('resolved') &&
                ['cancelled', 'rescheduled'].contains(t.status)),
      )
      .toList();
  if (sections.contains('completed') ||
      sections.contains('pending') ||
      sections.contains('resolved')) {
    tables['Task Details'] = [
      [
        'Task ID',
        'Planned date',
        'Task title',
        'Priority',
        'Category',
        'Status',
        'Created timestamp',
        'Actual completion timestamp',
        'Rescheduled date',
        'Recurring',
        'Smart List',
        'Estimate (min)',
        'Weekly goal ID',
        if (sections.contains('notes')) 'Notes',
      ],
      ...selectedTasks.map(
        (t) => [
          t.id,
          DateTime.parse(t.day),
          t.title,
          t.priority,
          t.category,
          t.status,
          DateTime.tryParse(t.created) ?? t.created,
          t.completed == null ? '' : DateTime.parse(t.completed!),
          t.movedTo == null ? '' : DateTime.parse(t.movedTo!),
          t.recurrenceId != null ? 'Yes' : 'No',
          t.checklist?['title'] ?? '',
          t.estimatedMinutes ?? '',
          t.goalId ?? '',
          if (sections.contains('notes')) '${t.description}\n${t.notes}',
        ],
      ),
    ];
  }
  for (final field in ['priority', 'category']) {
    if (sections.contains(field)) {
      tables[field == 'priority'
          ? 'Priority Analysis'
          : 'Category Analysis'] = [
        [
          field == 'priority' ? 'Priority' : 'Category',
          'Planned',
          'Completed',
          'Completion %',
        ],
        ...a.distribution(field, range).entries.map((e) {
          final group = range
              .where(
                (t) => (field == 'priority' ? t.priority : t.category) == e.key,
              )
              .toList();
          return [
            e.key,
            e.value,
            group.where((t) => t.status == 'completed').length,
            a.rate(group),
          ];
        }),
      ];
    }
  }
  if (sections.contains('reflections')) {
    tables['Daily Reflections'] = [
      [
        'Date',
        'How was your day?',
        'What went well?',
        'Why incomplete?',
        'Improve tomorrow',
        'Grateful for',
        'Reason',
      ],
      ...(input['reflections'] as List)
          .where(
            (r) =>
                (r['id'] as String).compareTo(from) >= 0 &&
                (r['id'] as String).compareTo(to) <= 0,
          )
          .map(
            (r) => [
              DateTime.parse(r['id']),
              r['mood'] ?? '',
              r['well'] ?? '',
              r['incomplete'] ?? '',
              r['improve'] ?? '',
              r['grateful'] ?? '',
              r['reason'] ?? '',
            ],
          ),
    ];
  }
  if (sections.contains('lists')) {
    tables['Smart List History'] = [
      [
        'Activity date',
        'Parent task',
        'List name',
        'Item name',
        'Quantity',
        'Unit',
        'Item category',
        'Completion',
        'Availability',
      ],
      ...range
          .where((t) => t.checklist != null)
          .expand(
            (t) => (t.checklist!['items'] as List? ?? []).map(
              (i) => [
                DateTime.parse(t.day),
                t.title,
                t.checklist!['title'],
                i['title'],
                double.tryParse(i['quantity']?.toString() ?? '') ??
                    i['quantity'] ??
                    '',
                i['unit'] ?? '',
                i['category'] ?? '',
                i['done'] == true ? 'Completed' : 'Pending',
                i['available'] == false ? 'Unavailable' : 'Available',
              ],
            ),
          ),
    ];
  }
  if (sections.contains('streaks')) {
    tables['Streaks and Achievements'] = [
      ['Date', 'Milestone / day', 'Streak'],
      ...summaries.map(
        (s) => [DateTime.parse(s.day), s.status, dailyStreak[s.day] ?? 0],
      ),
      ...(input['achievements'] as List)
          .where((r) {
            final d = (r['at'] as String).substring(0, 10);
            return d.compareTo(from) >= 0 && d.compareTo(to) <= 0;
          })
          .map((r) => [r['at'], r['name'], '']),
    ];
  }
  bool inRange(String day) =>
      day.compareTo(from) >= 0 && day.compareTo(to) <= 0;
  if (sections.contains('focus')) {
    tables['Focus Sessions'] = [
      ['Session ID', 'Date', 'Task', 'Phase', 'Focused minutes', 'Status'],
      ...(input['focus_sessions'] as List? ?? [])
          .where((r) => inRange(r['day']))
          .map(
            (r) => [
              r['id'],
              DateTime.parse(r['day']),
              r['title'] ?? '',
              r['phase'] ?? 'focus',
              (r['focusedSeconds'] as num? ?? 0) / 60,
              r['status'],
            ],
          ),
    ];
  }
  if (sections.contains('goals')) {
    tables['Weekly Goals'] = [
      ['Goal ID', 'Week starting', 'Goal', 'Completed tasks', 'Target'],
      ...(input['weekly_goals'] as List? ?? [])
          .where((r) {
            final end = dayKey(
              DateTime.parse(r['week']).add(const Duration(days: 6)),
            );
            return r['week'].compareTo(to) <= 0 && end.compareTo(from) >= 0;
          })
          .map(
            (r) => [
              r['id'],
              DateTime.parse(r['week']),
              r['title'],
              goalProgress(Map<String, dynamic>.from(r), tasks),
              r['target'],
            ],
          ),
    ];
  }
  if (sections.contains('reviews')) {
    tables['Weekly Reviews'] = [
      [
        'Week starting',
        'Completed tasks',
        'Focus minutes',
        if (sections.contains('reflections')) ...[
          'Wins',
          'Learnings',
          'Next priorities',
        ],
      ],
      ...(input['weekly_reviews'] as List? ?? [])
          .where((r) => inRange(r['id']))
          .map(
            (r) => [
              DateTime.parse(r['id']),
              r['completed'] ?? 0,
              r['focusMinutes'] ?? 0,
              if (sections.contains('reflections')) ...[
                r['wins'] ?? '',
                r['learned'] ?? '',
                (r['priorities'] as List? ?? []).join('\n'),
              ],
            ],
          ),
    ];
  }
  if (input['format'] == 'xlsx') {
    final workbook = x.Excel.createExcel();
    workbook.delete('Sheet1');
    if (tables.isEmpty) {
      tables['Summary'] = [
        ['DayLoop'],
        ['No sections selected'],
      ];
    }
    for (final entry in tables.entries) {
      final sheet = workbook[entry.key];
      sheet.setDefaultRowHeight(24);
      for (var row = 0; row < entry.value.length; row++) {
        final data = entry.value[row];
        sheet.appendRow(
          data.asMap().entries.map((entryCell) {
            final v = entryCell.value;
            final isTimestamp = entry.value[0][entryCell.key]
                .toString()
                .contains('timestamp');
            return v is DateTime
                ? isTimestamp
                      ? x.DateTimeCellValue.fromDateTime(v.toLocal())
                      : x.DateCellValue.fromDateTime(v)
                : v is int
                ? x.IntCellValue(v)
                : v is double
                ? x.DoubleCellValue(v)
                : x.TextCellValue(v.toString());
          }).toList(),
        );
        for (var col = 0; col < data.length; col++) {
          final header = entry.value[0][col].toString();
          final percentage =
              data[col] is double &&
              (header.contains('%') ||
                  entry.key == 'Summary' &&
                      data[0].toString().contains('percentage'));
          final cell = sheet.cell(
            x.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
          );
          cell.cellStyle = x.CellStyle(
            bold: row == 0,
            backgroundColorHex: x.ExcelColor.fromHexString(
              row == 0
                  ? 'FF182C3B'
                  : row.isEven
                  ? 'FFF8F7F2'
                  : 'FFFFFFFF',
            ),
            fontColorHex: x.ExcelColor.fromHexString(
              row == 0 ? 'FFFFFFFF' : 'FF182C3B',
            ),
            textWrapping: x.TextWrapping.WrapText,
            numberFormat: percentage
                ? x.NumFormat.custom(formatCode: '0.0%')
                : data[col] is DateTime
                ? x.NumFormat.custom(
                    formatCode: header.contains('timestamp')
                        ? 'yyyy-mm-dd hh:mm:ss'
                        : 'yyyy-mm-dd',
                  )
                : x.NumFormat.standard_0,
          );
          sheet.setColumnWidth(col, col == 0 ? 23 : 30);
        }
      }
    }
    return Uint8List.fromList(workbook.encode()!);
  }
  final font = pw.Font.ttf(ByteData.sublistView(input['font'] as Uint8List));
  final bold = pw.Font.ttf(ByteData.sublistView(input['bold'] as Uint8List));
  final fallback = pw.Font.ttf(
    ByteData.sublistView(input['fallback'] as Uint8List),
  );
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: font,
      bold: bold,
      fontFallback: [fallback],
    ),
  );
  const green = PdfColor.fromInt(0xFF16805D),
      navy = PdfColor.fromInt(0xFF182C3B),
      gold = PdfColor.fromInt(0xFFE8B44C);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      maxPages: 100000,
      header: (c) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: green)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              '◉ DayLoop',
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: green,
              ),
            ),
            pw.Text(
              'Small steps. Better days.',
              style: const pw.TextStyle(fontSize: 9),
            ),
          ],
        ),
      ),
      footer: (c) => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Private · Generated offline',
            style: const pw.TextStyle(fontSize: 8),
          ),
          pw.Text(
            '${c.pageNumber} / ${c.pagesCount}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
      ),
      build: (c) => [
        pw.SizedBox(height: 16),
        pw.Text(
          'Your productivity story',
          style: pw.TextStyle(
            fontSize: 26,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
        pw.Text('$from to $to'),
        pw.Text(
          'Generated ${input['generated']}',
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          'Every small action counts. This report celebrates your progress and makes room for what comes next.',
        ),
        pw.SizedBox(height: 12),
        if (range.isEmpty)
          pw.Text(
            'No tasks were planned in this period. Zero-task days are not counted as completed days.',
          ),
        if (sections.contains('charts')) ...[
          pw.Text(
            'Progress at a glance',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          ...['Completed', 'Pending', 'Cancelled', 'Rescheduled'].map((label) {
            final count = range
                .where((t) => t.status == label.toLowerCase())
                .length;
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 6),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 88,
                    child: pw.Text(
                      label,
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                  ),
                  pw.SizedBox(
                    width: 250,
                    child: pw.Row(
                      children: [
                        pw.Container(
                          width:
                              250 * (range.isEmpty ? 0 : count / range.length),
                          height: 10,
                          color: label == 'Completed' ? green : gold,
                        ),
                      ],
                    ),
                  ),
                  pw.Text('  $count'),
                ],
              ),
            );
          }),
          pw.SizedBox(height: 16),
        ],
        for (final entry in tables.entries) ...[
          pw.Text(
            entry.key,
            style: pw.TextStyle(
              fontSize: 17,
              color: green,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          if (entry.key == 'Task Details' ||
              entry.key == 'Daily Reflections' ||
              entry.key == 'Smart List History')
            ...entry.value
                .skip(1)
                .expand(
                  (row) => [
                    ..._pdfParagraphs(
                      row[entry.key == 'Task Details' ? 2 : 0].toString(),
                      pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                    ...row.asMap().entries.expand(
                      (cell) => _pdfParagraphs(
                        '${entry.value[0][cell.key]}: ${cell.value is DateTime
                            ? entry.value[0][cell.key].toString().contains('timestamp')
                                  ? (cell.value as DateTime).toLocal().toIso8601String()
                                  : dayKey(cell.value)
                            : cell.value}',
                        const pw.TextStyle(fontSize: 9),
                      ),
                    ),
                    pw.SizedBox(height: 10),
                  ],
                )
          else
            pw.TableHelper.fromTextArray(
              headers: entry.value.first.map((v) => v.toString()).toList(),
              data: entry.value
                  .skip(1)
                  .map(
                    (row) => row.asMap().entries.map((cell) {
                      final v = cell.value;
                      final percentage =
                          entry.value[0][cell.key].toString().contains('%') ||
                          entry.key == 'Summary' &&
                              row[0].toString().contains('percentage');
                      return v is DateTime
                          ? dayKey(v)
                          : v is double
                          ? percentage
                                ? '${(v * 100).toStringAsFixed(1)}%'
                                : v.toStringAsFixed(1)
                          : v.toString();
                    }).toList(),
                  )
                  .toList(),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 8,
              ),
              headerDecoration: const pw.BoxDecoration(color: navy),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.all(5),
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF8F7F2),
              ),
            ),
          pw.SizedBox(height: 18),
        ],
        pw.Text(
          'You showed up for yourself. Keep growing, one small step at a time.',
          style: pw.TextStyle(color: green, fontWeight: pw.FontWeight.bold),
        ),
      ],
    ),
  );
  return doc.save();
}

List<pw.Widget> _pdfParagraphs(String text, pw.TextStyle style) {
  // Bound individual layout boxes so even very long notes can span A4 pages.
  final runes = text.runes.toList();
  return [
    for (var offset = 0; offset < runes.length; offset += 600)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.Text(
          String.fromCharCodes(
            runes.sublist(offset, (offset + 600).clamp(0, runes.length)),
          ),
          style: style,
        ),
      ),
  ];
}
