import 'dart:io';

import 'package:day_loop/core/database/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('opening a WAL reader during a write retains journal mode and committed data', () async {
    final directory = await Directory.systemTemp.createTemp('dayloop-wal-');
    final file = '${directory.path}/history.sqlite';
    final writer = sqlite3.open(file);
    Database? reader;
    try {
      configureDayLoopConnection(writer);
      writer.execute('CREATE TABLE history (value INTEGER NOT NULL)');
      writer.execute('INSERT INTO history VALUES (1)');
      writer.execute('BEGIN IMMEDIATE');
      writer.execute('UPDATE history SET value=2');

      // Configuring a second connection must not try to change journal mode
      // while the first connection has an uncommitted write transaction.
      reader = sqlite3.open(file);
      configureDayLoopConnection(reader);
      expect(reader.select('PRAGMA journal_mode').single.values.single, 'wal');
      expect(reader.select('PRAGMA busy_timeout').single.values.single, 10000);
      expect(reader.select('SELECT value FROM history').single['value'], 1);

      writer.execute('COMMIT');
      expect(reader.select('SELECT value FROM history').single['value'], 2);
    } finally {
      reader?.close();
      writer.close();
      await directory.delete(recursive: true);
    }
  });
}
