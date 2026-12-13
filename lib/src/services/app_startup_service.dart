import 'package:nexora/src/services/app_lock_service.dart';
import 'package:nexora/src/services/local_data_service.dart';
import 'package:nexora/src/services/notification_service.dart';
import 'package:nexora/src/services/permission_service.dart';
import 'package:nexora/src/services/scheduled_message_service.dart';
import 'package:nexora/src/services/settings_services.dart';

class AppStartupResult {
  const AppStartupResult({required this.restoredSession});

  final bool restoredSession;
}

class AppStartupService {
  const AppStartupService();

  Future<AppStartupResult> initialize() async {
    final settings = SettingsService.instance;
    await settings.load();

    await Future.wait([
      AppLockService.instance.initialize(
        lockOnStartup: settings.settings.biometricsEnabled,
      ),
      ScheduledMessageService.instance.load(),
      PermissionService.instance.initializeAndRequestOnFirstLaunch(),
      NotificationService.instance.initialize(),
    ]);

    final userService = LocalDataService.instance;
    final restoredSession = await userService.restoreSession();
    if (restoredSession) {
      await userService.load(
        userService.currentUser.id,
        retentionMinutes: settings.settings.localRetentionMinutes,
      );
    }

    return AppStartupResult(restoredSession: restoredSession);
  }
}
