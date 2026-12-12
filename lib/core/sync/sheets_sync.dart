import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:http/http.dart' as http;
import 'package:drift/drift.dart' show Variable;

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../database/database.dart';
import '../notifications/notification_scheduler.dart';
import 'sheet_projection.dart';

final sheetsSyncProvider = ChangeNotifierProvider<SheetsSync>((ref) {
  final service = SheetsSync(ref.read(appProvider));
  return service;
});

enum SyncStatus {
  disconnected,
  ready,
  pending,
  syncing,
  offline,
  needsAuthorization,
  error,
}

class SheetsFailure implements Exception {
  SheetsFailure(this.code, this.message);
  final int code;
  final String message;
  @override
  String toString() => message;
}

class SheetsSync extends ChangeNotifier {
  SheetsSync(this.app, {http.Client? client})
    : client = client ?? http.Client();
  final AppState app;
  final http.Client client;
  Map<String, dynamic> connection = {};
  SyncStatus status = SyncStatus.disconnected;
  String? error;
  int pending = 0;
  double progress = 0;
  String? _token;
  Timer? _poll, _debounce, _retry;
  StreamSubscription<List<ConnectivityResult>>? _network;
  bool _foreground = false, _busy = false, _disposed = false;
  int _epoch = 0, _failures = 0;
  DateTime? _attempt;
  bool get connected =>
      connection['enabled'] == true && connection['spreadsheetId'] is String;
  String? get url => connection['spreadsheetId'] == null
      ? null
      : 'https://docs.google.com/spreadsheets/d/${connection['spreadsheetId']}/edit';
  String get label => switch (status) {
    SyncStatus.disconnected => 'Not connected',
    SyncStatus.ready => 'Up to date',
    SyncStatus.pending => 'Changes waiting to sync',
    SyncStatus.syncing => 'Syncing…',
    SyncStatus.offline => 'Offline · changes are saved',
    SyncStatus.needsAuthorization => 'Reconnect Google Sheets',
    SyncStatus.error => 'Sync needs attention',
  };
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> resume() async {
    _foreground = true;
    connection =
        (await app.db.objects('sync_state'))
            .where((r) => r['id'] == 'connection')
            .firstOrNull ??
        {};
    app.onProductChanged = changed;
    if (connected) {
      _network ??= Connectivity().onConnectivityChanged.listen((_) {
        if (_foreground && connected) changed();
      });
    }
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _automatic());
    await _count();
    if (connected) {
      changed();
    } else {
      status = SyncStatus.disconnected;
      _notify();
    }
  }

  void pause() {
    _foreground = false;
    _poll?.cancel();
    _debounce?.cancel();
    _retry?.cancel();
  }

  void changed() {
    if (!connected || !_foreground || _busy) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _automatic);
  }

  Future<void> _count() async {
    pending =
        (await app.db
                .customSelect('SELECT COUNT(*) AS count FROM sync_outbox')
                .getSingle())
            .read<int>('count');
  }

  Future<void> _automatic() async {
    if (!_foreground ||
        !connected ||
        _busy ||
        status == SyncStatus.needsAuthorization) {
      return;
    }
    connection =
        (await app.db.objects('sync_state'))
            .where((r) => r['id'] == 'connection')
            .firstOrNull ??
        {};
    if (!connected) {
      status = SyncStatus.disconnected;
      _token = null;
      _notify();
      return;
    }
    await _count();
    if (pending == 0) {
      if (status != SyncStatus.error) status = SyncStatus.ready;
      _notify();
      return;
    }
    if (_attempt != null &&
        DateTime.now().difference(_attempt!).inSeconds < 15) {
      return;
    }
    await syncNow();
  }

  Future<String> _authorize(bool interactive) async {
    return _token ??= (await NotificationScheduler.channel.invokeMethod<String>(
      'sheets.authorize',
      {'interactive': interactive},
    ))!;
  }

  Future<Map<String, dynamic>> _api(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool drive = false,
    bool retryAuth = true,
  }) async {
    if (!_foreground) throw const _PausedSync();
    final token = await _authorize(false);
    final uri = Uri.parse(
      'https://${drive ? 'www.googleapis.com/drive/v3' : 'sheets.googleapis.com/v4'}/$path',
    );
    http.Response response;
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json; charset=utf-8',
    };
    if (method == 'GET') {
      response = await client
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
    } else {
      response = await client
          .post(uri, headers: headers, body: jsonEncode(body ?? {}))
          .timeout(const Duration(seconds: 30));
    }
    if (response.statusCode == 401) {
      _token = null;
      await NotificationScheduler.channel.invokeMethod('sheets.clearToken', {
        'token': token,
      });
      if (retryAuth) {
        return _api(method, path, body: body, drive: drive, retryAuth: false);
      }
      throw PlatformException(
        code: 'AUTH_REQUIRED',
        message: 'Reconnect Google Sheets to renew access.',
      );
    }
    Map<String, dynamic> data = {};
    try {
      if (response.body.isNotEmpty) {
        data = Map<String, dynamic>.from(jsonDecode(response.body));
      }
    } catch (_) {
      throw SheetsFailure(
        response.statusCode,
        'Google returned an unreadable response.',
      );
    }
    if (response.statusCode >= 400) {
      throw SheetsFailure(
        response.statusCode,
        data['error']?['message']?.toString() ??
            'Google Sheets request failed (${response.statusCode}).',
      );
    }
    return data;
  }

  Future<void> connect({bool newSpreadsheet = false}) async {
    if (_busy) return;
    _busy = true;
    status = SyncStatus.syncing;
    error = null;
    _foreground = true;
    final epoch = ++_epoch;
    _notify();
    try {
      _token = null;
      await _authorize(true);
      connection =
          (await app.db.objects('sync_state'))
              .where((r) => r['id'] == 'connection')
              .firstOrNull ??
          {};
      final dataset = (await app.db.objects('preferences'))
          .firstWhere((p) => p['id'] == 'dataset')['uuid'];
      if (newSpreadsheet || connection['restoreRequiresNewSheet'] == true) {
        connection = {};
      }
      connection = {
        ...connection,
        'mirrorId': connection['mirrorId'] ?? uuid.v4(),
        'dataset': dataset,
        'enabled': false,
      };
      await app.db.put('sync_state', 'connection', connection);
      if (connection['spreadsheetId'] == null) {
        final mirror = connection['mirrorId'];
        final query = Uri.encodeQueryComponent(
          "trashed = false and appProperties has { key='dayloopMirrorId' and value='$mirror' }",
        );
        final matches = await _api(
          'GET',
          'files?q=$query&fields=files(id)&pageSize=10',
          drive: true,
        );
        final files = matches['files'] as List? ?? [];
        if (files.length > 1) {
          throw StateError(
            'Several matching spreadsheets were found. Create a new spreadsheet.',
          );
        }
        final file = files.isNotEmpty
            ? Map<String, dynamic>.from(files.first)
            : await _api(
                'POST',
                'files?fields=id',
                drive: true,
                body: {
                  'name': 'DayLoop — My Progress',
                  'mimeType': 'application/vnd.google-apps.spreadsheet',
                  'appProperties': {
                    'dayloopMirrorId': mirror,
                    'dayloopDataset': dataset,
                  },
                },
              );
        connection['spreadsheetId'] = file['id'];
      }
      if (epoch != _epoch) return;
      connection['enabled'] = true;
      connection['forceFull'] = true;
      await app.db.put('sync_state', 'connection', connection);
      await app.db.queueFullSync();
      status = SyncStatus.pending;
    } catch (e) {
      _error(e);
      rethrow;
    } finally {
      _busy = false;
      _notify();
    }
    await resume();
    await syncNow(interactive: true);
  }

  Future<void> disconnect() async {
    ++_epoch;
    pause();
    _token = null;
    connection = {...connection, 'enabled': false};
    await app.db.put('sync_state', 'connection', connection);
    try {
      await NotificationScheduler.channel.invokeMethod('sheets.disconnect');
    } catch (_) {
      /* Local disconnection always works offline. */
    }
    status = SyncStatus.disconnected;
    error = null;
    _notify();
  }

  Future<void> privacy(String key, bool value) async {
    connection = {...connection, key: value, 'forceFull': true};
    await app.db.put('sync_state', 'connection', connection);
    await app.db.queueFullSync();
    status = SyncStatus.pending;
    changed();
    _notify();
  }

  Future<void> openSpreadsheet() =>
      NotificationScheduler.channel.invokeMethod('openUrl', {'url': url});

  Future<void> syncNow({bool interactive = false}) async {
    if (_busy || !_foreground) return;
    _busy = true;
    _attempt = DateTime.now();
    final epoch = _epoch;
    status = SyncStatus.syncing;
    error = null;
    progress = 0;
    _notify();
    try {
      connection =
          (await app.db.objects('sync_state'))
              .where((r) => r['id'] == 'connection')
              .firstOrNull ??
          {};
      if (!connected) {
        status = SyncStatus.disconnected;
        _notify();
        return;
      }

      if (interactive) {
        _token = null;
        await _authorize(true);
      }
      final snapshot = <String, dynamic>{};
      var revision = 0;
      final changedTables = <String>{};
      await app.db.transaction(() async {
        revision = await app.db.outboxRevision();
        changedTables.addAll(
          (await app.db
                  .customSelect(
                    'SELECT DISTINCT entity FROM sync_outbox WHERE seq<=?',
                    variables: [Variable.withInt(revision)],
                  )
                  .get())
              .map((r) => r.read<String>('entity')),
        );
        for (final table in DayLoopDatabase.productTables) {
          snapshot[table] = (await app.db.rows(table))
              .map(
                (r) => {
                  ...objectJson(r['data']),
                  'id': r['id'],
                  if (table == 'history') '_eventAt': r['at'],
                },
              )
              .toList();
        }
      });
      snapshot.addAll({
        'settings': app.settings.data,
        'dataset': connection['dataset'],
        'revision': revision,
        'generated': timestamp,
        'includeNotes': connection['includeNotes'] == true,
        'includeReflections': connection['includeReflections'] == true,
      });
      final tables = await compute(buildSheetProjection, snapshot);
      final spreadsheet = connection['spreadsheetId'] as String;
      final metadata = await _api(
        'GET',
        'files/$spreadsheet?fields=id,appProperties',
        drive: true,
      );
      if (metadata['appProperties']?['dayloopDataset'] !=
          connection['dataset']) {
        throw StateError(
          'This spreadsheet belongs to a different DayLoop dataset. Create a new spreadsheet.',
        );
      }
      var book = await _api(
        'GET',
        'spreadsheets/$spreadsheet?fields=sheets(properties,charts(chartId),protectedRanges(description))',
      );
      final sheets = <String, Map<String, dynamic>>{
        for (final s in book['sheets'] as List)
          s['properties']['title']: Map<String, dynamic>.from(s['properties']),
      };
      final create = <Map<String, dynamic>>[];
      for (final name in tables.keys) {
        if (!sheets.containsKey(name)) {
          create.add({
            'addSheet': {
              'properties': {
                'title': name,
                'hidden': name == '_Sync',
                'gridProperties': {
                  'rowCount': max(100, tables[name]!.length + 10),
                  'columnCount': max(20, tables[name]!.first.length),
                  'frozenRowCount': 1,
                },
              },
            },
          });
        }
      }
      if (create.isNotEmpty) {
        await _batch(spreadsheet, create);
        book = await _api(
          'GET',
          'spreadsheets/$spreadsheet?fields=sheets(properties,charts(chartId),protectedRanges(description))',
        );
        for (final sheet in book['sheets'] as List) {
          sheets[sheet['properties']['title']] = Map<String, dynamic>.from(
            sheet['properties'],
          );
        }
      }
      final needed =
          interactive ||
              connection['forceFull'] == true ||
              connection['lastSync'] == null
          ? tables.keys.toSet()
          : affectedSheets(changedTables);
      needed.addAll(['Dashboard', '_Sync']);
      var index = 0;
      for (final entry in tables.entries.where(
        (entry) => needed.contains(entry.key),
      )) {
        if (epoch != _epoch || !_foreground) throw const _PausedSync();
        final properties = sheets[entry.key]!,
            id = properties['sheetId'] as int;
        final oldGrid = Map<String, dynamic>.from(properties['gridProperties']);
        final old = await _api(
          'GET',
          'spreadsheets/$spreadsheet/values/${Uri.encodeComponent("'${entry.key}'!A1:${sheetColumn(oldGrid['columnCount'] as int)}${oldGrid['rowCount']}")}?valueRenderOption=FORMULA&dateTimeRenderOption=SERIAL_NUMBER',
        );
        final remote = (old['values'] as List? ?? [])
            .map((r) => List<dynamic>.from(r))
            .toList();
        final rows = entry.value;
        final grid = Map<String, dynamic>.from(properties['gridProperties']);
        final columns = max(grid['columnCount'] as int, rows.first.length);
        final requests = <Map<String, dynamic>>[];
        if (rows.length + remote.length > grid['rowCount']) {
          requests.add({
            'appendDimension': {
              'sheetId': id,
              'dimension': 'ROWS',
              'length': rows.length + remote.length - (grid['rowCount'] as int),
            },
          });
        }
        if (columns > grid['columnCount']) {
          requests.add({
            'appendDimension': {
              'sheetId': id,
              'dimension': 'COLUMNS',
              'length': columns - (grid['columnCount'] as int),
            },
          });
        }
        final positions = <String, int>{};
        // Dashboard formulas reference fixed rows; always restore their order.
        var malformed = entry.key == 'Dashboard' || entry.key == '_Sync';
        for (var i = 1; i < remote.length; i++) {
          final key = remote[i].isEmpty ? '' : remote[i][0].toString();
          if (key.isEmpty || positions.containsKey(key)) {
            malformed = true;
            break;
          }
          positions[key] = i;
        }
        final desired = rows.skip(1).map((r) => r[0].toString()).toSet();
        Map<String, dynamic> write(int row, List<dynamic> values) => {
          'updateCells': {
            'range': {
              'sheetId': id,
              'startRowIndex': row,
              'endRowIndex': row + 1,
              'startColumnIndex': 0,
              'endColumnIndex': columns,
            },
            'rows': [
              {'values': values.map(_cell).toList()},
            ],
            'fields': 'userEnteredValue',
          },
        };
        if (malformed) {
          for (var i = 0; i < rows.length; i++) {
            requests.add(write(i, rows[i]));
          }
          if (remote.length > rows.length) {
            requests.add({
              'updateCells': {
                'range': {
                  'sheetId': id,
                  'startRowIndex': rows.length,
                  'endRowIndex': remote.length,
                },
                'fields': 'userEnteredValue',
              },
            });
          }
        } else {
          if (remote.isEmpty || !_same(rows.first, remote.first)) {
            requests.add(write(0, rows.first));
          }
          var append = max(1, remote.length);
          for (final row in rows.skip(1)) {
            final location = positions[row[0].toString()];
            if (location == null) {
              requests.add(write(append++, row));
            } else if (!_same(row, remote[location])) {
              requests.add(write(location, row));
            }
          }
          final deleted =
              positions.entries
                  .where((e) => !desired.contains(e.key))
                  .map((e) => e.value)
                  .toList()
                ..sort((a, b) => b.compareTo(a));
          for (final row in deleted) {
            requests.add({
              'deleteDimension': {
                'range': {
                  'sheetId': id,
                  'dimension': 'ROWS',
                  'startIndex': row,
                  'endIndex': row + 1,
                },
              },
            });
          }
        }
        requests.addAll(_format(id, columns, rows.first));
        if (entry.key == 'Dashboard') {
          requests.add({
            'updateSheetProperties': {
              'properties': {'sheetId': id, 'index': 0},
              'fields': 'index',
            },
          });
          requests.add({
            'repeatCell': {
              'range': {
                'sheetId': id,
                'startColumnIndex': 2,
                'endColumnIndex': 3,
                'startRowIndex': 1,
                'endRowIndex': 3,
              },
              'cell': {
                'userEnteredFormat': {
                  'numberFormat': {'type': 'DATE', 'pattern': 'yyyy-mm-dd'},
                },
              },
              'fields': 'userEnteredFormat.numberFormat',
            },
          });
          requests.add({
            'repeatCell': {
              'range': {
                'sheetId': id,
                'startColumnIndex': 2,
                'endColumnIndex': 3,
                'startRowIndex': 5,
                'endRowIndex': 6,
              },
              'cell': {
                'userEnteredFormat': {
                  'numberFormat': {'type': 'PERCENT', 'pattern': '0.0%'},
                },
              },
              'fields': 'userEnteredFormat.numberFormat',
            },
          });
        }
        final sheetInfo = (book['sheets'] as List)
            .where((v) => v['properties']['title'] == entry.key)
            .first;
        if (!(sheetInfo['protectedRanges'] as List? ?? []).any(
          (p) => p['description'] == 'Managed by DayLoop',
        )) {
          requests.add({
            'addProtectedRange': {
              'protectedRange': {
                'range': {'sheetId': id},
                'description': 'Managed by DayLoop',
                'warningOnly': true,
              },
            },
          });
        }
        await _batch(spreadsheet, requests);
        progress = ++index / needed.length;
        _notify();
      }
      if (needed.contains('Daily History')) {
        await _charts(
          spreadsheet,
          sheets,
          book,
          tables['Daily History']!.length,
        );
      }
      if (epoch != _epoch) throw const _PausedSync();
      connection = {...connection, 'lastSync': timestamp, 'forceFull': false};
      await app.db.transaction(() async {
        await app.db.customStatement('DELETE FROM sync_outbox WHERE seq<=?', [
          revision,
        ]);
        await app.db.put('sync_state', 'connection', connection);
      });
      await _count();
      _failures = 0;
      status = pending == 0 ? SyncStatus.ready : SyncStatus.pending;
    } catch (e) {
      _error(e);
    } finally {
      _busy = false;
      _notify();
    }
  }

  Map<String, dynamic> _cell(dynamic value) {
    if (value is SheetFormula) {
      return {
        'userEnteredValue': {'formulaValue': value.value},
      };
    }
    if (value is DateTime) {
      return {
        'userEnteredValue': {
          'numberValue': DateTime.utc(
            value.year,
            value.month,
            value.day,
          ).difference(DateTime.utc(1899, 12, 30)).inDays,
        },
      };
    }
    if (value is num) {
      return {
        'userEnteredValue': {'numberValue': value},
      };
    }
    if (value is bool) {
      return {
        'userEnteredValue': {'boolValue': value},
      };
    }
    final text = value?.toString() ?? '';
    if (text.length > 45000) {
      throw StateError(
        'A field is too long to sync. Shorten it or exclude private notes.',
      );
    }
    return {
      'userEnteredValue': {'stringValue': text},
    };
  }

  bool _same(List<dynamic> expected, List<dynamic> actual) {
    final values = expected
        .map((v) => _cell(v)['userEnteredValue'].values.first)
        .toList();
    final length = max(values.length, actual.length);
    for (var i = 0; i < length; i++) {
      final a = i < values.length ? values[i] : '',
          b = i < actual.length ? actual[i] : '';
      if (a != b) return false;
    }
    return true;
  }

  Future<void> _batch(String id, List<Map<String, dynamic>> requests) async {
    var chunk = <Map<String, dynamic>>[], bytes = 0;
    for (final request in requests) {
      final size = utf8.encode(jsonEncode(request)).length;
      if (size > 900000) {
        throw StateError('A spreadsheet row is too large to upload.');
      }
      if (chunk.length >= 200 || bytes + size > 900000) {
        await _api(
          'POST',
          'spreadsheets/$id:batchUpdate',
          body: {'requests': chunk},
        );
        chunk = [];
        bytes = 0;
      }
      chunk.add(request);
      bytes += size;
    }
    if (chunk.isNotEmpty) {
      await _api(
        'POST',
        'spreadsheets/$id:batchUpdate',
        body: {'requests': chunk},
      );
    }
  }

  List<Map<String, dynamic>> _format(
    int id,
    int columns,
    List<dynamic> headers,
  ) => [
    {
      'repeatCell': {
        'range': {'sheetId': id, 'startRowIndex': 0, 'endRowIndex': 1},
        'cell': {
          'userEnteredFormat': {
            'backgroundColor': {'red': .094, 'green': .173, 'blue': .231},
            'textFormat': {
              'bold': true,
              'foregroundColor': {'red': 1, 'green': 1, 'blue': 1},
            },
          },
        },
        'fields': 'userEnteredFormat',
      },
    },
    {
      'updateDimensionProperties': {
        'range': {
          'sheetId': id,
          'dimension': 'COLUMNS',
          'startIndex': 0,
          'endIndex': columns,
        },
        'properties': {'pixelSize': 180},
        'fields': 'pixelSize',
      },
    },
    {
      'updateDimensionProperties': {
        'range': {
          'sheetId': id,
          'dimension': 'COLUMNS',
          'startIndex': 0,
          'endIndex': 1,
        },
        'properties': {'hiddenByUser': true},
        'fields': 'hiddenByUser',
      },
    },
    {
      'repeatCell': {
        'range': {'sheetId': id, 'startRowIndex': 1},
        'cell': {
          'userEnteredFormat': {'wrapStrategy': 'WRAP'},
        },
        'fields': 'userEnteredFormat.wrapStrategy',
      },
    },
    {
      'setBasicFilter': {
        'filter': {
          'range': {'sheetId': id},
        },
      },
    },
    for (var i = 0; i < headers.length; i++)
      if (headers[i].toString().contains('%') ||
          headers[i] == 'Date' ||
          headers[i] == 'Planned date' ||
          headers[i] == 'Week starting' ||
          headers[i] == 'Activity date')
        {
          'repeatCell': {
            'range': {
              'sheetId': id,
              'startColumnIndex': i,
              'endColumnIndex': i + 1,
              'startRowIndex': 1,
            },
            'cell': {
              'userEnteredFormat': {
                'numberFormat': {
                  'type': headers[i].toString().contains('%')
                      ? 'PERCENT'
                      : 'DATE',
                  'pattern': headers[i].toString().contains('%')
                      ? '0.0%'
                      : 'yyyy-mm-dd',
                },
              },
            },
            'fields': 'userEnteredFormat.numberFormat',
          },
        },
  ];
  Future<void> _charts(
    String file,
    Map<String, Map<String, dynamic>> sheets,
    Map<String, dynamic> book,
    int rows,
  ) async {
    final existing = (book['sheets'] as List)
        .expand((s) => s['charts'] as List? ?? [])
        .map((c) => c['chartId'])
        .toSet();
    final id = sheets['Daily History']!['sheetId'];
    final count = max(2, rows);
    final spec = {
      'title': 'Daily completions · synced history',
      'basicChart': {
        'chartType': 'COLUMN',
        'legendPosition': 'NO_LEGEND',
        'domains': [
          {
            'domain': {
              'sourceRange': {
                'sources': [
                  {
                    'sheetId': id,
                    'startRowIndex': 0,
                    'endRowIndex': count,
                    'startColumnIndex': 1,
                    'endColumnIndex': 2,
                  },
                ],
              },
            },
          },
        ],
        'series': [
          {
            'series': {
              'sourceRange': {
                'sources': [
                  {
                    'sheetId': id,
                    'startRowIndex': 0,
                    'endRowIndex': count,
                    'startColumnIndex': 3,
                    'endColumnIndex': 4,
                  },
                ],
              },
            },
            'targetAxis': 'LEFT_AXIS',
            'color': {'red': .086, 'green': .502, 'blue': .365},
          },
        ],
        'headerCount': 1,
      },
    };
    await _batch(file, [
      if (existing.contains(834001))
        {
          'updateChartSpec': {'chartId': 834001, 'spec': spec},
        }
      else
        {
          'addChart': {
            'chart': {
              'chartId': 834001,
              'spec': spec,
              'position': {
                'overlayPosition': {
                  'anchorCell': {
                    'sheetId': sheets['Dashboard']!['sheetId'],
                    'rowIndex': 14,
                    'columnIndex': 1,
                  },
                  'widthPixels': 700,
                  'heightPixels': 350,
                },
              },
            },
          },
        },
    ]);
  }

  void _error(Object e) {
    if (e is _PausedSync) {
      status = SyncStatus.pending;
      return;
    }
    error = e.toString();
    if (e is PlatformException &&
        (e.code == 'AUTH_REQUIRED' || e.code == 'GOOGLE_ACCESS')) {
      status = SyncStatus.needsAuthorization;
      return;
    }
    status =
        e is SocketException ||
            e is TimeoutException ||
            e is http.ClientException
        ? SyncStatus.offline
        : SyncStatus.error;
    final retryable =
        status == SyncStatus.offline ||
        e is SheetsFailure && (e.code == 429 || e.code >= 500);
    if (retryable && _foreground && connected && _failures < 4) {
      final seconds = min(60, 5 * (1 << _failures++)) + Random().nextInt(3);
      _retry?.cancel();
      _retry = Timer(Duration(seconds: seconds), () => syncNow());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ++_epoch;
    pause();
    _network?.cancel();
    if (app.onProductChanged == changed) app.onProductChanged = null;
    client.close();
    super.dispose();
  }
}

class _PausedSync implements Exception {
  const _PausedSync();
}

String sheetColumn(int count) {
  var name = '';
  while (count > 0) {
    count--;
    name = String.fromCharCode(65 + count % 26) + name;
    count ~/= 26;
  }
  return name;
}

Set<String> affectedSheets(Set<String> entities) {
  const mapping = <String, List<String>>{
    'tasks': ['Tasks', 'Daily History', 'Goals'],
    'history': ['Task History'],
    'days': ['Daily History'],
    'daily_capacity': ['Daily History'],
    'inbox': ['Inbox'],
    'lists': ['Smart Lists', 'List Items'],
    'day_templates': ['Day Templates'],
    'weekly_goals': ['Goals'],
    'focus_sessions': ['Focus Sessions', 'Daily History'],
    'weekly_reviews': ['Weekly Reviews'],
    'reflections': ['Reflections'],
    'categories': ['Categories'],
    'recurrence': ['Recurrence'],
    'achievements': ['Achievements'],
    'checklist_snapshots': ['Checklist History'],
  };
  return entities.expand((e) => mapping[e] ?? <String>[]).toSet();
}
