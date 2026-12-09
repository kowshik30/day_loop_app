import 'package:day_loop/core/database/database.dart';
import 'package:day_loop/core/notifications/notification_scheduler.dart';
import 'package:day_loop/shared/providers/app_state.dart';
import 'package:drift/native.dart';

class SilentNotifications extends NotificationScheduler {
  int reconciliations = 0;
  @override
  Future<void> initialize() async {}
  @override
  Future<void> reconcile() async {
    reconciliations++;
  }

  @override
  Future<String?> consumeLink() async => null;
}

Future<AppState> memoryApp() async {
  final app = AppState(
    DayLoopDatabase.executor(NativeDatabase.memory()),
    SilentNotifications(),
  );
  await app.db.customSelect('SELECT 1').get();
  await app.refresh();
  return app;
}
