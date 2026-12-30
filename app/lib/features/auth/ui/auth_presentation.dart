import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brand/brand.dart';
import '../../../theme/app_theme.dart';

class AuthCardHeader extends StatelessWidget {
  const AuthCardHeader({super.key, required this.creatingAccount});

  final bool creatingAccount;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const BrandEmblem(),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  creatingAccount ? 'Create account' : 'Welcome back',
                  style: text.titleLarge,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                creatingAccount
                    ? 'Create your MedAIx account'
                    : 'Sign in to see your reports in plain language',
                style: text.bodyMedium?.copyWith(color: c.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AuthModeSwitcher extends StatelessWidget {
  const AuthModeSwitcher({
    super.key,
    required this.creatingAccount,
    required this.onChanged,
  });

  final bool creatingAccount;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(32),
      ),
      child: Row(
        children: [
          for (final (label, create) in [
            ('Sign in', false),
            ('Create account', true),
          ])
            Expanded(
              child: Semantics(
                selected: creatingAccount == create,
                child: InkWell(
                  borderRadius: BorderRadius.circular(28),
                  onTap: onChanged == null ? null : () => onChanged!(create),
                  child: AnimatedContainer(
                    duration: AppMotion.of(
                      context,
                      const Duration(milliseconds: 220),
                    ),
                    curve: Curves.easeInOutCubic,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: creatingAccount == create
                          ? c.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: creatingAccount == create
                            ? c.onPrimary
                            : c.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class MorphingAuthButton extends StatelessWidget {
  const MorphingAuthButton({
    super.key,
    required this.label,
    required this.loading,
    required this.onPressed,
    this.success = false,
  });

  final String label;
  final bool loading;
  final bool success;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bool compact = loading || success;
    final duration = AppMotion.of(context, const Duration(milliseconds: 220));
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.center,
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeInOutCubic,
          width: compact ? 48 : constraints.maxWidth,
          height: 48,
          decoration: BoxDecoration(
            color: success ? c.ok : c.primary,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: compact ? null : onPressed,
              child: Center(
                child: AnimatedSwitcher(
                  duration: duration,
                  child: success
                      ? Icon(
                          LucideIcons.check,
                          key: const ValueKey('success'),
                          color: c.onPrimary,
                        )
                      : loading
                      ? SizedBox.square(
                          key: const ValueKey('loading'),
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: c.onPrimary,
                          ),
                        )
                      : FittedBox(
                          key: const ValueKey('idle'),
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: c.onPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                LucideIcons.arrowRight,
                                size: 18,
                                color: c.onPrimary,
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthErrorShake extends StatefulWidget {
  const AuthErrorShake({super.key, required this.trigger, required this.child});

  final int trigger;
  final Widget child;

  @override
  State<AuthErrorShake> createState() => _AuthErrorShakeState();
}

class _AuthErrorShakeState extends State<AuthErrorShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 350),
  );

  @override
  void didUpdateWidget(AuthErrorShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger != oldWidget.trigger && !AppMotion.reduced(context)) {
      _motion.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    child: widget.child,
    builder: (context, child) {
      final double t = _motion.value;
      return Transform.translate(
        offset: Offset(6 * (1 - t) * math.sin(t * math.pi * 6), 0),
        child: child,
      );
    },
  );
}

/// Adds a next step to the message supplied by the sign-in service.
String authRecoveryMessage(String message) {
  final lower = message.toLowerCase();
  if (lower.contains('network') ||
      lower.contains('reach') ||
      lower.contains('offline')) {
    return '$message Check your connection and try again.';
  }
  if (lower.contains('incorrect') ||
      lower.contains('invalid credentials') ||
      lower.contains('wrong password')) {
    return '$message Check your email and password, then try again.';
  }
  if (lower.contains('already') || lower.contains('exists')) {
    return '$message Try signing in with your existing account.';
  }
  return message;
}
