import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/brand/brand.dart';
import 'core/error_handling.dart';
import 'core/router.dart';
import 'core/widgets/widgets.dart';
import 'features/auth/data/auth_gateway.dart';
import 'features/auth/providers/auth_providers.dart';
import 'features/settings/providers/settings_providers.dart';
import 'features/wellness/data/wellness_widget_service.dart';
import 'features/wellness/ui/health_connect_foreground_sync.dart';
import 'theme/app_theme.dart';

void main() {
  unawaited(
    runZonedGuarded<Future<void>>(() async {
      WidgetsFlutterBinding.ensureInitialized();
      installGlobalErrorHandlers();
      try {
        await initializeFirebaseAuth().timeout(const Duration(seconds: 8));
      } on TimeoutException {
        // Keep the app shell available while Firebase restores auth offline.
      } on Object catch (error, stack) {
        reportUnhandledAppError(error, stack);
      }
      try {
        await WellnessWidgetService.initialize().timeout(
          const Duration(seconds: 5),
        );
        await WellnessWidgetService.setActiveUserId(
          FirebaseAuthGateway().currentSession?.userId,
        ).timeout(const Duration(seconds: 5));
      } on TimeoutException {
        // Widget refresh can retry after the first app frame is visible.
      } on Object catch (error, stack) {
        reportUnhandledAppError(error, stack);
      }
      runApp(const ProviderScope(child: BootSplash(child: MedAIxApp())));
    }, reportUnhandledAppError),
  );
}

class MedAIxApp extends ConsumerWidget {
  const MedAIxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? activeUserId = ref.watch(authControllerProvider)?.userId;
    unawaited(WellnessWidgetService.setActiveUserId(activeUserId));
    ref.listen(authControllerProvider, (_, next) {
      unawaited(WellnessWidgetService.setActiveUserId(next?.userId));
      if (next == null) {
        unawaited(WellnessWidgetService.scheduleHealthSync(false));
      }
    });
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    ref.watch(hapticsEnabledProvider);
    return MaterialApp.router(
      title: 'MedAIx',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: ref.watch(routerProvider),
      // Text scaling is honoured up to 200 %; layouts are built to survive it.
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: unhandledAppError,
        child: child,
        builder: (context, hasError, child) {
          if (hasError) {
            return AppScaffold(
              body: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.screen),
                      child: ErrorState(
                        title: 'MedAIx needs to recover',
                        body:
                            'Something went wrong. Your saved data remains safe.',
                        primaryLabel: 'Return to MedAIx',
                        onPrimary: () => unhandledAppError.value = false,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          final MediaQueryData media = MediaQuery.of(context);
          final TextScaler scaler = media.textScaler.clamp(
            minScaleFactor: 0.8,
            maxScaleFactor: 2.0,
          );
          return MediaQuery(
            data: media.copyWith(textScaler: scaler),
            child: HealthConnectForegroundSync(
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
      ),
    );
  }
}
