/// Brand marks rendered in-app: the MedAIx lockup (cross + wordmark) and
/// the cold-start splash. All bitmaps come from `brand/` via
/// `tool/generate_icons.py`; they are flat (no gradient, glow or shadow).
///
/// The launcher icon is the cross on Navy. Android 12+ shows that icon as
/// the system splash; this file is what then shows the lockup.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/auth/providers/auth_providers.dart';
import '../../features/settings/providers/settings_providers.dart';
import '../../theme/app_theme.dart';
import '../widgets/feedback_loading.dart';
import '../widgets/slow_operation_hint.dart';

/// Asset paths registered in `pubspec.yaml`.
class BrandAssets {
  const BrandAssets._();

  /// Light-background MedAIx lockup on transparency.
  static const String lockup = 'assets/logo.png';

  /// Light-on-dark MedAIx lockup on transparency.
  static const String lockupDark = 'assets/logo-dark.png';

  /// Full-colour brand symbol on transparency.
  static const String mark = 'assets/mark.png';

  /// White brand symbol on transparency for dark backgrounds.
  static const String markDark = 'assets/mark-dark.png';
}

/// Full lockup. Picks the light or dark PNG from the current brightness;
/// the PNG is already transparent, so there is no extra plate.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key, this.width = 220});

  final double width;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      image: true,
      label: 'MedAIx',
      child: Image.asset(
        dark ? BrandAssets.lockupDark : BrandAssets.lockup,
        width: width,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}

/// The cross alone, for compact placements.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? BrandAssets.markDark : BrandAssets.mark,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// Compact brand tile shared by the account screens.
class BrandEmblem extends StatelessWidget {
  const BrandEmblem({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.hairline),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          'assets/medaix-launcher-icon-1024.png',
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

/// Full-screen splash: the lockup fades in on Paper or Ink.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: AppMotion.of(context, AppMotion.slow),
                builder: (context, t, child) => Opacity(
                  opacity: t,
                  child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
                ),
                curve: Curves.easeOutCubic,
                child: const BrandLockup(width: 220),
              ),
              const SizedBox(height: 8),
              Text(
                'Clinical decision support',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: c.muted),
              ),
              const SizedBox(height: 24),
              const MedAIxSweepBar(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown while Firebase restores the saved account session on startup.
class AccountLoadingScreen extends ConsumerWidget {
  const AccountLoadingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final TextTheme text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.screen),
              child: SlowOperationHint(
                pending: true,
                onRetry: () => ref.invalidate(authBootstrapProvider),
                body: 'Your saved account data remains on your account.',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _AccountHalo(),
                    const SizedBox(height: 18),
                    Text(
                      'Loading your account',
                      textAlign: TextAlign.center,
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Syncing your profile and reports…',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(color: c.muted),
                    ),
                    const SizedBox(height: 20),
                    const MedAIxWaveDots(),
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

class _AccountHalo extends StatefulWidget {
  const _AccountHalo();

  @override
  State<_AccountHalo> createState() => _AccountHaloState();
}

class _AccountHaloState extends State<_AccountHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      unawaited(_motion.repeat());
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bool reduced = AppMotion.reduced(context);
    return SizedBox.square(
      dimension: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _motion,
            builder: (context, _) => Transform.scale(
              scale: reduced ? 1 : 1 + 0.14 * _motion.value,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.ai.withValues(
                    alpha: reduced ? 0.22 : 0.35 * (1 - _motion.value),
                  ),
                ),
              ),
            ),
          ),
          const BrandEmblem(size: 72),
        ],
      ),
    );
  }
}

/// Shows [SplashScreen] for at least [minimumDuration] on cold start, then
/// cross-fades to [child].
class BootSplash extends ConsumerStatefulWidget {
  const BootSplash({
    super.key,
    required this.child,
    this.minimumDuration = AppMotion.splashMinimum,
  });

  final Widget child;
  final Duration minimumDuration;

  @override
  ConsumerState<BootSplash> createState() => _BootSplashState();
}

class _BootSplashState extends ConsumerState<BootSplash> {
  Timer? _timer;
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (AppMotion.reduced(context)) {
      _ready = true;
    } else if (!_ready) {
      _timer = Timer(widget.minimumDuration, () {
        if (mounted) setState(() => _ready = true);
      });
    }
  }

  @override
  void initState() {
    super.initState();
    // Scheduled in didChangeDependencies so reduced-motion is respected.
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.slow),
      child: _ready
          ? widget.child
          : MaterialApp(
              key: const ValueKey<String>('boot-splash'),
              title: 'MedAIx',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: ref.watch(themeModeProvider),
              home: const SplashScreen(),
            ),
    );
  }
}
