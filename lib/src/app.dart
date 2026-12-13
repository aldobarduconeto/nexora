import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:nexora/src/services/app_lock_service.dart';
import 'package:nexora/src/services/app_startup_service.dart';
import 'package:nexora/src/services/permission_service.dart';
import 'package:nexora/src/services/settings_services.dart';
import 'package:nexora/src/utils/app_locale.dart';
import 'package:nexora/src/views/app_shell.dart';
import 'package:nexora/src/views/sign_in.dart';
import 'package:nexora/src/views/welcome_permissions_view.dart';
import 'package:nexora/src/views/widgets/app_lock_overlay.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/integrated_header_bar.dart';
import 'package:nexora/src/views/widgets/push_notification_banner.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  final _settings = SettingsService.instance;
  final _permissions = PermissionService.instance;
  final _appLock = AppLockService.instance;
  final _startup = const AppStartupService();
  late Future<AppStartupResult> _initialization;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings.addListener(_refresh);
    _appLock.addListener(_refresh);
    _initialization = _startup.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _settings.removeListener(_refresh);
    _appLock.removeListener(_refresh);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _permissions.refreshPermissions();
    } else if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _settings.settings.biometricsEnabled &&
        _settings.settings.autoLockOnBackground &&
        _appLock.hasPin) {
      _appLock.lockNow();
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _retryInitialization() {
    setState(() => _initialization = _startup.initialize());
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings.settings;
    final accent = AppTheme.resolveAccentColor(settings.accentColor);

    return MaterialApp(
      title: 'Nexora',
      locale: AppLocale.fromPreference(settings.languageCode),
      supportedLocales: AppLocale.supported,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(
        settings.isDarkMode ? Brightness.dark : Brightness.light,
        accent,
        settings.animationsEnabled,
        isAmoled: settings.isAmoledMode,
        cardRadius: settings.cardRadius,
        reduceMotion: !settings.animationsEnabled,
      ),
      themeAnimationDuration: settings.animationsEnabled
          ? const Duration(milliseconds: 180)
          : Duration.zero,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: _PreferenceTextScaler(
              media.textScaler,
              settings.fontSize / 14,
            ),
            disableAnimations:
                media.disableAnimations || !settings.animationsEnabled,
          ),
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(
                LogicalKeyboardKey.keyL,
                control: true,
              ): () {
                if (_appLock.hasPin) _appLock.lockNow();
              },
              const SingleActivator(LogicalKeyboardKey.keyL, meta: true): () {
                if (_appLock.hasPin) _appLock.lockNow();
              },
            },
            child: Stack(
              children: [
                child!,
                const PushNotificationBanner(),
                if (_appLock.isLocked)
                  const Positioned.fill(child: AppLockOverlay()),
              ],
            ),
          ),
        );
      },
      home: FutureBuilder<AppStartupResult>(
        future: _initialization,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _StartupError(onRetry: _retryInitialization);
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          if (snapshot.data?.restoredSession == true) {
            if (!settings.hasCompletedWelcome) {
              return Scaffold(
                body: Column(
                  children: [
                    IntegratedHeaderBar(
                      minimal: true,
                      onToggleTheme: () => _settings.updateSetting(
                        (state) =>
                            state.copyWith(isDarkMode: !state.isDarkMode),
                      ),
                    ),
                    Expanded(
                      child: WelcomePermissionsView(
                        onCompleted: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
              );
            }
            return const AppShell();
          }

          return Scaffold(
            body: Column(
              children: [
                IntegratedHeaderBar(
                  minimal: true,
                  onToggleTheme: () => _settings.updateSetting(
                    (state) => state.copyWith(isDarkMode: !state.isDarkMode),
                  ),
                ),
                Expanded(child: SignInPage(onSignedIn: _retryInitialization)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.shield_outlined,
                      size: 44,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Armazenamento Seguro Indisponível',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Não foi possível carregar os dados locais com segurança.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreferenceTextScaler extends TextScaler {
  const _PreferenceTextScaler(this.system, this.factor);

  final TextScaler system;
  final double factor;

  @override
  double scale(double fontSize) => system.scale(fontSize) * factor;

  @override
  double get textScaleFactor => system.scale(14) / 14 * factor;
}
