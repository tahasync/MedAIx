/// Visual regression reference for the design system: every kit component
/// rendered under the light and dark themes side by side (two columns when
/// wide, stacked when narrow). Reached from Settings in debug builds.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/brand/brand.dart';
import '../../../core/widgets/widgets.dart';
import '../../../features/wellness/data/health_connect_repository.dart';
import '../../../features/wellness/data/wellness_repository.dart';
import '../../../features/wellness/ui/widgets/checkin_tile.dart';
import '../../../features/wellness/ui/widgets/habit_tile.dart';
import '../../../features/wellness/ui/widgets/quick_add_chips.dart';
import '../../../features/wellness/ui/widgets/wellness_hero.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/clay_surface.dart';

class GalleryScreen extends StatelessWidget {
  const GalleryScreen({super.key});

  static const List<_Section> _sections = <_Section>[
    _Section('Color tokens', _colorTokensSection),
    _Section('Clay surfaces and accents', _claySection),
    _Section('Type and brand', _typeSection),
    _Section('Buttons', _buttonsSection),
    _Section('Chips and status', _chipsSection),
    _Section('Inputs', _inputsSection),
    _Section('Cards', _cardsSection),
    _Section('Tiles and rows', _tilesSection),
    _Section('Bento layout', _bentoSection),
    _Section('Feedback', _feedbackSection),
    _Section('Status and disclaimer', _statusSection),
    _Section('Empty and error states', _statesSection),
    _Section('Recovery states', _recoverySection),
    _Section('Wellness states', _wellnessStatesSection),
    _Section('Nav', _navSection),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      body: AppScreen(
        insetForNav: false,
        showOfflineBanner: false,
        header: const ScreenHeader(
          title: 'Component gallery',
          subtitle: 'Every kit component, light and dark',
          showBack: true,
        ),
        children: [
          for (int i = 0; i < _sections.length; i++) ...[
            SectionTitle(_sections[i].title, first: i == 0),
            _ThemePair(builder: _sections[i].builder),
          ],
        ],
      ),
    );
  }
}

class _Section {
  const _Section(this.title, this.builder);

  final String title;
  final WidgetBuilder builder;
}

/// The same content under both themes. Side by side from 520 dp, stacked
/// below that (so 320 dp phones still fit).
class _ThemePair extends StatelessWidget {
  const _ThemePair({required this.builder});

  final WidgetBuilder builder;

  static const double _wide = 520;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final Widget light = _ThemedPanel(
          theme: AppTheme.light,
          label: 'Light',
          builder: builder,
        );
        final Widget dark = _ThemedPanel(
          theme: AppTheme.dark,
          label: 'Dark',
          builder: builder,
        );
        if (constraints.maxWidth >= _wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: light),
              const SizedBox(width: AppSpace.cardGap),
              Expanded(child: dark),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            light,
            const SizedBox(height: AppSpace.cardGap),
            dark,
          ],
        );
      },
    );
  }
}

class _ThemedPanel extends StatelessWidget {
  const _ThemedPanel({
    required this.theme,
    required this.label,
    required this.builder,
  });

  final ThemeData theme;
  final String label;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) {
          final c = context.colors;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.background,
              borderRadius: AppRadius.cardAll,
              border: Border.all(color: c.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(color: c.muted),
                ),
                const SizedBox(height: AppSpace.md),
                builder(context),
              ],
            ),
          );
        },
      ),
    );
  }
}

Widget _gap([double height = AppSpace.lg]) => SizedBox(height: height);

Widget _colorTokensSection(BuildContext context) {
  final c = context.colors;
  final List<(String, Color)> tokens = [
    ('background', c.background),
    ('surface', c.surface),
    ('surface2', c.surface2),
    ('surfaceModal', c.surfaceModal),
    ('primary', c.primary),
    ('onPrimary', c.onPrimary),
    ('text', c.text),
    ('muted', c.muted),
    ('ok', c.ok),
    ('warn', c.warn),
    ('error', c.error),
    ('hairline', c.hairline),
    ('outlineStrong', c.outlineStrong),
    ('ai', c.ai),
    ('aiFill', c.aiFill),
    ('onAiFill', c.onAiFill),
    ('aiTint', c.aiTint),
    ('aiGlow', c.aiGlow),
    ('warnTint', c.warnTint),
    ('viewfinder', c.viewfinder),
    ('onViewfinder', c.onViewfinder),
    ('scanFrame', c.scanFrame),
    ('qrInk', c.qrInk),
    ('qrPaper', c.qrPaper),
  ];
  return Wrap(
    spacing: AppSpace.sm,
    runSpacing: AppSpace.sm,
    children: [
      for (final (name, color) in tokens)
        SizedBox(
          width: 112,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: AppRadius.chipAll,
                  border: Border.all(color: c.outlineStrong),
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              Text(name, style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
    ],
  );
}

Widget _claySection(BuildContext context) {
  final ClayAccents accents = context.accents;
  final List<(String, ClayAccent)> pairs = <(String, ClayAccent)>[
    ('Water', accents.water),
    ('Steps', accents.steps),
    ('Movement', accents.movement),
    ('Note', accents.note),
  ];
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final ClayDepth depth in ClayDepth.values) ...[
        ClaySurface(
          depth: depth,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.xl),
            child: Text(
              'Depth: ${depth.name}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        const SizedBox(height: AppSpace.lg),
      ],
      Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        children: [
          for (final (String name, ClayAccent accent) in pairs)
            SizedBox(
              width: 132,
              child: ClaySurface(
                depth: ClayDepth.raised,
                fill: accent.tint,
                borderRadius: AppRadius.tileAll,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(LucideIcons.circle, color: accent.ink),
                      const SizedBox(height: AppSpace.sm),
                      Text(name, style: TextStyle(color: accent.ink)),
                      Text(
                        'Muted text',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Sections
// ---------------------------------------------------------------------------

Widget _typeSection(BuildContext context) {
  final c = context.colors;
  final TextTheme text = Theme.of(context).textTheme;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Row(
        children: [
          BrandMark(size: 36),
          SizedBox(width: AppSpace.lg),
          Flexible(child: BrandLockup(width: 120)),
        ],
      ),
      _gap(),
      Text('Headline 28', style: text.headlineMedium),
      Text('Title 19', style: text.titleLarge),
      Text('Section 16', style: text.titleMedium),
      Text('Body 15 explains a value in plain words.', style: text.bodyMedium),
      Text('Small 13 muted', style: text.bodySmall?.copyWith(color: c.muted)),
    ],
  );
}

Widget _buttonsSection(BuildContext context) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PrimaryButton(label: 'Primary', onPressed: () {}),
      _gap(AppSpace.md),
      const Text('Default action'),
      _gap(AppSpace.md),
      const _PressPreviewButton(),
      _gap(AppSpace.md),
      PrimaryButton(
        label: 'Primary with icon',
        icon: LucideIcons.upload,
        onPressed: () {},
      ),
      _gap(AppSpace.md),
      PrimaryButton(label: 'Saving', loading: true, onPressed: () {}),
      _gap(AppSpace.md),
      const PrimaryButton(label: 'Disabled', onPressed: null),
      const SizedBox(height: AppSpace.xs),
      Text(
        'Add your email to continue.',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
      ),
      _gap(AppSpace.md),
      const PrimaryButton(
        label: 'Saved',
        icon: LucideIcons.check,
        onPressed: null,
      ),
      _gap(AppSpace.md),
      _gap(AppSpace.md),
      GhostButton(label: 'Ghost', icon: LucideIcons.camera, onPressed: () {}),
      _gap(AppSpace.md),
      Wrap(
        spacing: AppSpace.md,
        runSpacing: AppSpace.md,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          PrimaryButton(label: 'Compact', compact: true, onPressed: () {}),
          GhostButton(label: 'Compact ghost', compact: true, onPressed: () {}),
          AppIconButton(
            icon: LucideIcons.bell,
            label: 'Reminders',
            onPressed: () {},
          ),
          AppCard(
            padding: const EdgeInsets.all(AppSpace.sm),
            child: AppIconButton(
              icon: LucideIcons.plus,
              label: 'Add 250 ml',
              onCard: true,
              onPressed: () {},
            ),
          ),
        ],
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          LinkButton(label: 'Link', onPressed: () {}),
          LinkButton(
            label: 'Destructive link',
            destructive: true,
            onPressed: () {},
          ),
        ],
      ),
    ],
  );
}

class _PressPreviewButton extends StatefulWidget {
  const _PressPreviewButton();

  @override
  State<_PressPreviewButton> createState() => _PressPreviewButtonState();
}

class _PressPreviewButtonState extends State<_PressPreviewButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => PrimaryButton(
    label: _pressed ? 'Pressed' : 'Press to preview',
    onPressed: () => setState(() => _pressed = !_pressed),
  );
}

Widget _chipsSection(BuildContext context) {
  return StatefulBuilder(
    builder: (context, setState) {
      final Set<String> selected = _chipSelection;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.chipGap,
            runSpacing: AppSpace.chipGap,
            children: [
              for (final label in const ['Diabetes', 'Hypertension', 'Asthma'])
                AppChip(
                  label: label,
                  selected: selected.contains(label),
                  onTap: () => setState(() {
                    if (!selected.add(label)) selected.remove(label);
                  }),
                ),
              AppChip(label: 'Add', icon: LucideIcons.plus, onTap: () {}),
              const AppChip(label: 'Static'),
            ],
          ),
          _gap(),
          Row(
            children: [
              for (final minutes in const [15, 30, 60]) ...[
                Expanded(
                  child: AppChip(
                    label: '$minutes min',
                    large: true,
                    expand: true,
                    selected: minutes == 30,
                    onTap: () {},
                  ),
                ),
                if (minutes != 60) const SizedBox(width: AppSpace.md),
              ],
            ],
          ),
          _gap(),
          const Wrap(
            spacing: AppSpace.xl,
            runSpacing: AppSpace.md,
            children: [
              StatusLabel(
                status: ValueStatus.ok,
                text: 'All read values in range',
              ),
              StatusLabel(status: ValueStatus.warn, text: 'Slightly high'),
              StatusLabel(status: ValueStatus.error, text: 'Risky together'),
              StatusLabel(status: ValueStatus.neutral, text: 'No range'),
            ],
          ),
          _gap(),
          const CardTag(icon: LucideIcons.sparkles, label: 'Automated insight'),
          CardTag(
            icon: LucideIcons.triangleAlert,
            label: 'Rising 3 times in a row',
            color: context.colors.warn,
          ),
          CardTag(
            icon: LucideIcons.check,
            label: 'Matches your list',
            color: context.colors.ok,
          ),
        ],
      );
    },
  );
}

final Set<String> _chipSelection = <String>{'Diabetes'};

Widget _inputsSection(BuildContext context) {
  return const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        decoration: InputDecoration(
          labelText: 'Email',
          prefixIcon: Icon(LucideIcons.mail),
        ),
      ),
      SizedBox(height: AppSpace.lg),
      TextField(
        decoration: InputDecoration(
          labelText: 'Age',
          helperText: 'Used to set your goals',
        ),
      ),
      SizedBox(height: AppSpace.lg),
      TextField(
        decoration: InputDecoration(
          labelText: 'Password',
          prefixIcon: Icon(LucideIcons.lock),
          errorText: 'Use at least 6 characters for your password.',
        ),
      ),
      SizedBox(height: AppSpace.lg),
      TextField(
        enabled: false,
        decoration: InputDecoration(labelText: 'Disabled while saving'),
      ),
    ],
  );
}

Widget _cardsSection(BuildContext context) {
  final c = context.colors;
  final TextTheme text = Theme.of(context).textTheme;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CardTag(icon: LucideIcons.sparkles, label: 'In plain words'),
            Text(
              'Your blood sugar average is slightly high. Cholesterol and '
              'kidney values look normal.',
              style: text.bodyMedium,
            ),
          ],
        ),
      ),
      _gap(AppSpace.cardGap),
      Container(
        padding: const EdgeInsets.all(AppSpace.card),
        decoration: BoxDecoration(
          color: c.surfaceModal,
          borderRadius: AppRadius.cardAll,
          border: Border.all(color: c.hairline),
        ),
        child: Text('Modal surface', style: text.bodyMedium),
      ),
      _gap(AppSpace.cardGap),
      AppCard(
        tone: CardTone.raised,
        child: Text('Raised card on surface2', style: text.bodyMedium),
      ),
      _gap(AppSpace.cardGap),
      AppCard(
        onTap: () {},
        semanticLabel: 'Tappable card',
        child: Row(
          children: [
            Expanded(child: Text('Tappable card', style: text.bodyMedium)),
            Icon(LucideIcons.chevronRight, size: AppSize.icon, color: c.text),
          ],
        ),
      ),
      _gap(AppSpace.cardGap),
      AiInsightCard(
        title: 'Your HbA1c has risen across 3 reports',
        body: '5.9 in March to 6.4 now. Worth raising with your doctor.',
        actionLabel: 'See HbA1c trend',
        onAction: () {},
      ),
      _gap(AppSpace.cardGap),
      AiInsightCard(
        title: 'Explaining your report',
        body: 'Your report stays saved while the explanation is prepared.',
        actionLabel: 'Explaining report',
        onAction: () {},
        loading: true,
      ),
      _gap(AppSpace.cardGap),
      SummaryRow(
        icon: const IconTile(icon: LucideIcons.fileText),
        title: 'Blood test, 18 Oct',
        subtitle: '2 values need attention',
        onTap: () {},
      ),
    ],
  );
}

Widget _tilesSection(BuildContext context) {
  return StatefulBuilder(
    builder: (context, setState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              IconTile(icon: LucideIcons.fileText),
              SizedBox(width: AppSpace.md),
              IconTile(icon: LucideIcons.pill),
              SizedBox(width: AppSpace.md),
              IconTile(
                icon: LucideIcons.qrCode,
                size: AppSize.emptyIconTile,
                iconSize: AppSize.emptyIcon,
                radius: AppRadius.emptyIcon,
              ),
            ],
          ),
          _gap(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TileButton(
                  icon: LucideIcons.upload,
                  label: 'Add a report',
                  onTap: () {},
                ),
              ),
              const SizedBox(width: AppSpace.gridGap),
              Expanded(
                child: TileButton(
                  icon: LucideIcons.pill,
                  label: 'Check medicines',
                  onTap: () {},
                ),
              ),
            ],
          ),
          _gap(),
          AppCard(
            child: ListRows(
              rows: [
                ListRow(title: 'Reminders', onTap: () {}),
                ListRow(
                  title: 'Blood test',
                  subtitle: '18 Oct 2026',
                  leading: const IconTile(
                    icon: LucideIcons.fileText,
                    depth: ClayDepth.flat,
                  ),
                  trailing: const StatusLabel(
                    status: ValueStatus.warn,
                    text: '2 need attention',
                  ),
                  onTap: () {},
                ),
                ListRow(
                  title: 'Take medicines',
                  subtitle: 'Every day at 8:00 am',
                  titleBold: true,
                  trailing: AppSwitch(
                    value: _rowSwitch,
                    label: 'Take medicines',
                    onChanged: (on) => setState(() => _rowSwitch = on),
                  ),
                ),
                ListRow(
                  title: 'Age',
                  trailing: Text(
                    '28',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
                ),
                ListRow(
                  title: 'Delete my data',
                  destructive: true,
                  trailing: const SizedBox.shrink(),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

Widget _bentoSection(BuildContext context) => BentoGrid(
  children: [
    BentoTile(
      span: 2,
      automated: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTag(icon: LucideIcons.sparkles, label: 'Automated insight'),
          Text(
            'A full-width tile',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpace.sm),
          const Text('Tiles keep a consistent gap and follow reading order.'),
        ],
      ),
    ),
    BentoTile(
      onTap: () {},
      semanticsLabel: 'Add a report',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconTile(icon: LucideIcons.filePlus2),
          const SizedBox(height: AppSpace.md),
          Text('Add a report', style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    ),
    const BentoTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: LucideIcons.chartNoAxesCombined),
          SizedBox(height: AppSpace.md),
          Text('See your trends'),
        ],
      ),
    ),
  ],
);

bool _rowSwitch = true;
bool _switchOn = true;

Widget _feedbackSection(BuildContext context) {
  return StatefulBuilder(
    builder: (context, setState) {
      final c = context.colors;
      final TextTheme text = Theme.of(context).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ProgressBar(value: 0.62, semanticLabel: 'Reading your report'),
          _gap(),
          const SkeletonBox(height: 56),
          _gap(AppSpace.md),
          const SkeletonCard(height: 88),
          _gap(),
          Row(
            children: [
              AppSwitch(
                value: _switchOn,
                label: 'Demo switch',
                onChanged: (on) => setState(() => _switchOn = on),
              ),
              const SizedBox(width: AppSpace.lg),
              const AppSwitch(
                value: false,
                label: 'Disabled switch',
                onChanged: null,
              ),
              const SizedBox(width: AppSpace.lg),
              const ScoreRing(value: 0.72, semanticLabel: 'Habit score 72'),
              const SizedBox(width: AppSpace.lg),
              Expanded(
                child: Text(
                  'Habit score 72',
                  style: text.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          _gap(),
          const QrCard(
            seed: 42,
            semanticLabel: 'QR code, valid for one doctor visit',
            size: 140,
          ),
          _gap(),
          const OfflineBanner(),
          GhostButton(
            label: 'Show toast',
            onPressed: () => showToast(context, 'Details saved'),
          ),
          _gap(AppSpace.md),
          Text(
            'Toast: text-coloured plate above the nav, 1.8 s.',
            style: text.bodySmall?.copyWith(color: c.muted),
          ),
        ],
      );
    },
  );
}

Widget _statusSection(BuildContext context) => Consumer(
  builder: (context, ref, _) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppBanner(),
      Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          GhostButton(
            label: 'Offline',
            compact: true,
            onPressed: () =>
                ref.read(appBannerProvider.notifier).setDeviceOffline(true),
          ),
          GhostButton(
            label: 'Retrying',
            compact: true,
            onPressed: () {
              ref.read(appBannerProvider.notifier)
                ..setDeviceOffline(false)
                ..setRetrying(true);
            },
          ),
          GhostButton(
            label: 'Update',
            compact: true,
            onPressed: () => ref
                .read(appBannerProvider.notifier)
                .setUpdate(
                  message: 'A new version is available',
                  onUpdate: () {},
                ),
          ),
          GhostButton(
            label: 'Info',
            compact: true,
            onPressed: () => ref
                .read(appBannerProvider.notifier)
                .showInfo('Your changes are saved.'),
          ),
          GhostButton(
            label: 'Clear',
            compact: true,
            onPressed: () {
              final controller = ref.read(appBannerProvider.notifier);
              controller
                ..setDeviceOffline(false)
                ..setRequestOffline(false)
                ..setOutboxOffline(false)
                ..setRetrying(false)
                ..setOutboxSyncing(false)
                ..clear(AppBannerKind.update)
                ..clear(AppBannerKind.info);
            },
          ),
        ],
      ),
      const SizedBox(height: AppSpace.lg),
      const AppDisclaimer(),
    ],
  ),
);

Widget _statesSection(BuildContext context) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      EmptyState(
        icon: LucideIcons.fileText,
        title: 'No reports yet',
        reason:
            'Add a lab report and we’ll explain every value in plain '
            'language.',
        action: PrimaryButton(
          label: 'Scan a report',
          icon: LucideIcons.camera,
          onPressed: () {},
        ),
        secondaryAction: GhostButton(
          label: 'Choose from gallery or files',
          icon: LucideIcons.upload,
          onPressed: () {},
        ),
      ),
      _gap(AppSpace.cardGap),
      ErrorCard(
        title: 'Couldn’t read this photo',
        message: 'The image was too blurry to find any values.',
        dataSafety: 'Nothing was saved, and your existing reports are safe.',
        onPrimary: () {},
        secondaryLabel: 'Choose another file',
        onSecondary: () {},
      ),
    ],
  );
}

Widget _wellnessStatesSection(BuildContext context) {
  final TextTheme text = Theme.of(context).textTheme;
  final WellnessDay zeroDay = _wellnessExample();
  final WellnessDay fastingDay = _wellnessExample(
    waterMl: 750,
    waterGoalMl: null,
    steps: 1200,
  );

  Widget stateLabel(String label) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.xs),
    child: Text(label, style: text.titleSmall),
  );

  QuickAddOption demoAction(String label) =>
      QuickAddOption(label: label, semanticsLabel: label, onTap: () {});

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Examples use sample values and do not save entries.',
        style: text.bodySmall?.copyWith(color: context.colors.muted),
      ),
      stateLabel('Zero'),
      WellnessHero(day: zeroDay, isZero: true),
      stateLabel('Partial progress'),
      HabitTile(
        icon: LucideIcons.droplet,
        title: 'Water',
        value: '750',
        detail: 'of 2,400 ml',
        progress: 750 / 2400,
        progressLabel: 'Water, 750 of 2,400 millilitres',
        actions: [demoAction('+250'), demoAction('+500')],
      ),
      stateLabel('Goal reached'),
      HabitTile(
        icon: LucideIcons.droplet,
        title: 'Water',
        value: '2,400',
        detail: 'of 2,400 ml',
        progress: 1,
        progressLabel: 'Water, 2,400 of 2,400 millilitres',
        goalReached: true,
        actions: [demoAction('+250'), demoAction('+500')],
      ),
      stateLabel('Fluid limit'),
      HabitTile(
        icon: LucideIcons.droplet,
        title: 'Water',
        value: '750',
        detail: 'ml logged today',
        fluidLimit: true,
        actions: [demoAction('+250'), demoAction('+500')],
      ),
      stateLabel('Pending sync'),
      HabitTile(
        icon: LucideIcons.footprints,
        title: 'Steps',
        value: '4,120',
        detail: 'of 6,000 steps',
        progress: 4120 / 6000,
        progressLabel: 'Steps, 4,120 of 6,000',
        pendingSync: true,
        actions: [demoAction('+500')],
      ),
      stateLabel('Loading'),
      const SkeletonCard(height: 112),
      stateLabel('Error'),
      ErrorCard(
        title: 'Wellness could not load',
        message: 'Your entries are safe on this device. Try again shortly.',
        dataSafety: 'No sample data is sent or saved.',
        onPrimary: () {},
        secondaryLabel: 'Close',
        onSecondary: () {},
      ),
      stateLabel('Check-in selected · Very low'),
      CheckInTile(
        value: const WellnessCheckIn(score: 1),
        onSave: (int score, String? note) async {},
      ),
      stateLabel('Sleep logged'),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sleep', style: text.titleSmall),
            const SizedBox(height: AppSpace.xs),
            Text('7 h logged today', style: text.titleMedium),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Duration only. No target or score.',
              style: text.bodySmall?.copyWith(color: context.colors.muted),
            ),
          ],
        ),
      ),
      stateLabel('Fasting day'),
      WellnessHero(day: fastingDay, isZero: false, fastingDay: true),
      stateLabel('Health Connect'),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Daily step totals only', style: text.bodyMedium),
            const SizedBox(height: AppSpace.sm),
            ListRows(
              rows: [
                for (final HealthConnectStatus status
                    in HealthConnectStatus.values)
                  ListRow(
                    title: _healthConnectStatusLabel(status),
                    subtitle: 'Read steps only',
                    trailing: AppSwitch(
                      value: status == HealthConnectStatus.connected,
                      label: 'Connect Health Connect',
                      onChanged: (_) {},
                    ),
                  ),
                const ListRow(title: 'Delete imported steps'),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}

WellnessDay _wellnessExample({
  int waterMl = 0,
  int? waterGoalMl = 2400,
  int steps = 0,
  int stepGoal = 6000,
  String? exerciseLabel,
  int exerciseMinutes = 0,
  int pendingSyncCount = 0,
  WellnessCheckIn? checkIn,
  int? sleepMinutes,
}) => WellnessDay(
  waterMl: waterMl,
  waterGoalMl: waterGoalMl,
  steps: steps,
  stepGoal: stepGoal,
  exerciseLabel: exerciseLabel,
  exerciseMinutes: exerciseMinutes,
  stepGoalNote: 'Starting goal.',
  pendingSyncCount: pendingSyncCount,
  checkIn: checkIn,
  sleepMinutes: sleepMinutes,
  date: '2026-12-01',
);

String _healthConnectStatusLabel(HealthConnectStatus status) =>
    switch (status) {
      HealthConnectStatus.connected => 'Connected',
      HealthConnectStatus.disconnected => 'Not connected',
      HealthConnectStatus.permissionDenied => 'Step access not granted',
      HealthConnectStatus.installRequired => 'Health Connect needs an update',
      HealthConnectStatus.unavailable => 'Unavailable on this device',
      HealthConnectStatus.unsupported => 'Not supported on this device',
    };

Widget _recoverySection(BuildContext context) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    ErrorState.notFound(onPrimary: () {}),
    _gap(AppSpace.cardGap),
    ErrorState.reportUnavailable(onPrimary: () {}),
    _gap(AppSpace.cardGap),
    ErrorState.serverError(onPrimary: () {}, onSecondary: () {}),
    _gap(AppSpace.cardGap),
    ErrorState.permissionDenied(onPrimary: () {}, onSecondary: () {}),
    _gap(AppSpace.cardGap),
    ErrorState.sessionExpired(onPrimary: () {}),
    _gap(AppSpace.cardGap),
    ErrorState.parseFailed(onPrimary: () {}, onSecondary: () {}),
    _gap(AppSpace.cardGap),
    SlowOperationHint(
      pending: true,
      onRetry: () {},
      child: const SkeletonCard(height: 96),
    ),
  ],
);

const List<NavItem> _navItems = <NavItem>[
  NavItem(icon: LucideIcons.home, label: 'Home'),
  NavItem(icon: LucideIcons.fileText, label: 'Reports'),
  NavItem(icon: LucideIcons.pill, label: 'Meds'),
  NavItem(icon: LucideIcons.heart, label: 'Wellness'),
  NavItem(icon: LucideIcons.menu, label: 'More'),
];

Widget _navSection(BuildContext context) {
  return StatefulBuilder(
    builder: (context, setState) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 362,
        child: FloatingNav(
          items: _navItems,
          selectedIndex: _navIndex,
          onSelected: (i) => setState(() => _navIndex = i),
        ),
      ),
    ),
  );
}

int _navIndex = 0;
