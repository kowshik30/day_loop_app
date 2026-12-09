import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:excel/excel.dart';
import 'package:day_loop/core/export/export_service.dart';
import 'package:day_loop/core/backup/backup_service.dart';
import 'package:day_loop/shared/models/models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<Map<String, dynamic>> input(String format) async {
    final fonts = await Future.wait(
      [
        'Lato-Regular.ttf',
        'Lato-Bold.ttf',
        'DejaVuSans.ttf',
      ].map((f) => rootBundle.load('assets/fonts/$f')),
    );
    return {
      'format': format,
      'tasks': [
        Task(
          id: 'a',
          title: '=NOT_A_FORMULA()',
          day: '2026-01-01',
          status: 'completed',
        ).toMap(),
      ],
      'days': <Map<String, dynamic>>[],
      'settings': AppSettings().data,
      'from': '2026-01-01',
      'to': '2026-01-02',
      'generated': '2026-01-03',
      'sections': reportSections.keys.toList(),
      'reflections': <Map<String, dynamic>>[],
      'achievements': <Map<String, dynamic>>[],
      'font': fonts[0].buffer.asUint8List(),
      'bold': fonts[1].buffer.asUint8List(),
      'fallback': fonts[2].buffer.asUint8List(),
    };
  }

  test('XLSX has real worksheets, numeric counts and safe text', () async {
    final bytes = await generateReport(await input('xlsx'));
    final workbook = Excel.decodeBytes(bytes);
    expect(
      workbook.tables.keys,
      containsAll([
        'Summary',
        'Daily History',
        'Task Details',
        'Priority Analysis',
        'Category Analysis',
        'Daily Reflections',
        'Smart List History',
        'Streaks and Achievements',
      ]),
    );
    expect(workbook['Task Details'].rows[1][2]!.value, isA<TextCellValue>());
    expect(workbook['Daily History'].rows[1][1]!.value, isA<IntCellValue>());
  });
  test('PDF report uses a real PDF container', () async {
    final Uint8List bytes = await generateReport(await input('pdf'));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
  test('invalid backup version rejected before any replacement', () {
    expect(
      () => BackupService.validate({
        'format': 'dayloop-backup',
        'schema': 99,
        'tables': {},
      }),
      throwsFormatException,
    );
  });
}
