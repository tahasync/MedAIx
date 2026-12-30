/// One report (mockup `report`): a report-aware plain-language summary,
/// a card per parsed value, and the trend button. The original OCR text is
/// always one toggle away for checking uncertain extraction.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/api/api_client.dart';
import '../../../theme/ai_surface.dart';
import '../../../theme/app_theme.dart';
import '../../auth/data/session_errors.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/report_models.dart';
import '../data/reports_repository.dart';
import '../data/severity.dart';
import '../providers/reports_providers.dart';
import '../providers/trends_providers.dart';
import 'explainability_card.dart';

/// Below this OCR confidence the screen warns that numbers may be wrong.
const double kLowConfidence = 60;

class ReportScreen extends ConsumerStatefulWidget {
  const ReportScreen({super.key, required this.id});

  final int id;

  @override
  ConsumerState<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends ConsumerState<ReportScreen> {
  bool _showOriginal = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<LabReport> report = ref.watch(
      reportDetailProvider(widget.id),
    );
    final LabReport? value = report.valueOrNull;

    return AppScaffold(
      body: AppScreen(
        header: ScreenHeader(
          title: value?.title ?? 'Report',
          subtitle: value == null
              ? null
              : '${value.dateLabel} · ${value.dateSource == 'report' ? 'Extracted from report' : 'Date from upload'}',
          showBack: true,
        ),
        children: [
          StateSwitcher(
            child: report.when(
              skipLoadingOnRefresh: true,
              loading: () =>
                  const _ReportLoading(key: ValueKey<String>('report-loading')),
              error: (error, _) => isSessionExpired(error)
                  ? ErrorState.sessionExpired(
                      key: const ValueKey<String>('session-expired'),
                      onPrimary: () => ref
                          .read(authControllerProvider.notifier)
                          .expireSession(),
                    )
                  : error is ReportUnavailableException
                  ? ErrorState.reportUnavailable(
                      key: const ValueKey<String>('report-unavailable'),
                      onPrimary: () => context.popOrGo(AppRoutes.reports),
                    )
                  : error is RepositoryException &&
                        error.cause is ApiException &&
                        (error.cause! as ApiException).statusCode != null &&
                        (error.cause! as ApiException).statusCode! >= 500
                  ? ErrorState.serverError(
                      key: const ValueKey<String>('report-server-error'),
                      onPrimary: () =>
                          ref.invalidate(reportDetailProvider(widget.id)),
                      onSecondary: () => showSupportSheet(context),
                    )
                  : ErrorCard(
                      key: const ValueKey<String>('report-error'),
                      title: 'Couldn’t open this report',
                      message: error is RepositoryException
                          ? error.message
                          : 'Could not reach the MedAIx service.',
                      dataSafety:
                          'Your reports are still saved on your account.',
                      onPrimary: error is RepositoryException && !error.canRetry
                          ? null
                          : () =>
                                ref.invalidate(reportDetailProvider(widget.id)),
                      secondaryLabel: 'Back to reports',
                      onSecondary: () => context.popOrGo(AppRoutes.reports),
                    ),
              data: (r) => _ReportBody(
                key: const ValueKey<String>('report'),
                report: r,
                showOriginal: _showOriginal,
                onToggle: (original) =>
                    setState(() => _showOriginal = original),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportLoading extends StatelessWidget {
  const _ReportLoading({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SkeletonBox(height: 16, width: 112),
            SizedBox(height: AppSpace.md),
            SkeletonBox(height: 22, width: 240),
            SizedBox(height: AppSpace.sm),
            SkeletonBox(height: 16, width: 180),
          ],
        ),
      ),
      for (int i = 0; i < 3; i++) ...[
        const SizedBox(height: AppSpace.cardGap),
        const AppCard(
          child: Row(
            children: [
              SkeletonBox(height: 44, width: 44),
              SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 16, width: 120),
                    SizedBox(height: AppSpace.sm),
                    SkeletonBox(height: 20, width: 76),
                  ],
                ),
              ),
              SkeletonBox(height: 24, width: 82),
            ],
          ),
        ),
      ],
    ],
  );
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({
    super.key,
    required this.report,
    required this.showOriginal,
    required this.onToggle,
  });

  final LabReport report;
  final bool showOriginal;
  final ValueChanged<bool> onToggle;

  /// Marker the trend opens on: the first value needing attention, else
  /// the first value, else HbA1c.
  String get _trendMarker {
    for (final ReportValue v in report.values) {
      if (severityStatus(v.statusText) == ValueStatus.warn ||
          severityStatus(v.statusText) == ValueStatus.error) {
        return v.name;
      }
    }
    return report.values.firstOrNull?.name ?? kDefaultTrendMarker;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final TextTheme text = Theme.of(context).textTheme;
    final bool hasOriginal = report.originalText.trim().isNotEmpty;
    final bool lowConfidence =
        report.confidence != null && report.confidence! < kLowConfidence;
    final String plainRaw = report.hasValues ? report.summary : '';
    final String sourcePlain = plainRaw
        .split(RegExp(r'\r?\n'))
        .where((line) => !line.trimLeft().startsWith('-'))
        .join('\n')
        .trim();
    final String plain = [
      if (sourcePlain.isNotEmpty) sourcePlain,
      _reportFindings(report),
    ].join('\n\n');
    final int valuesRead = report.valuesRead ?? report.values.length;
    final String dateSource = report.dateSource == 'report'
        ? 'From the report'
        : 'From your upload';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (lowConfidence) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTag(
                  icon: LucideIcons.triangleAlert,
                  label: 'This photo was hard to read',
                  color: c.warn,
                ),
                Text(
                  'Some numbers may be wrong. Check them against your paper '
                  'report before acting on them.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
        ],
        if (report.parseNote != null) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTag(
                  icon: LucideIcons.info,
                  label: report.parseNote!,
                  color: c.muted,
                ),
                Text(
                  'The original photo is still available. Check any missing '
                  'numbers against the paper report.',
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
            final count = constraints.maxWidth >= 330 * scale
                ? 3
                : constraints.maxWidth >= 220 * scale
                ? 2
                : 1;
            final tiles = <Widget>[
              _ReportSummaryTile(
                key: const ValueKey<String>('report-values-read'),
                label: 'Values read',
                value: '$valuesRead',
              ),
              _ReportSummaryTile(
                key: const ValueKey<String>('report-needs-attention'),
                label: 'Need attention',
                value: '${report.attentionCount}',
              ),
              _ReportSummaryTile(
                key: const ValueKey<String>('report-date-source'),
                label: 'Date source',
                value: dateSource,
              ),
            ];
            return Column(
              children: [
                for (int start = 0; start < tiles.length; start += count) ...[
                  if (start > 0) const SizedBox(height: AppSpace.xs),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          int col = 0;
                          col < count && start + col < tiles.length;
                          col++
                        ) ...[
                          if (col > 0) const SizedBox(width: AppSpace.xs),
                          Expanded(child: tiles[start + col]),
                        ],
                        if (count == 2 && start == 2) ...[
                          const SizedBox(width: AppSpace.xs),
                          const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.cardGap),
        if (report.values.isEmpty && !showOriginal) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('No values recognized', style: text.titleMedium),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'We couldn’t read structured measurements from this scan. Upload or photograph a clearer, well-lit image of the printed lab table.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: AppSpace.md),
                PrimaryButton(
                  label: 'Upload clearer report',
                  onPressed: () => context.go(AppRoutes.upload),
                ),
              ],
            ),
          ),
        ] else if (report.values.isNotEmpty)
          AiSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardTag(
                  icon: LucideIcons.sparkles,
                  label: 'In plain words',
                ),
                Text(
                  plain.isEmpty
                      ? 'We couldn’t explain this report yet.'
                      : plain,
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        if (hasOriginal) ...[
          const SizedBox(height: AppSpace.cardGap),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: AppRadius.pill,
              border: Border.all(color: c.hairline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _ReportSegment(
                    label: report.values.isEmpty ? 'Recovery' : 'Plain words',
                    selected: !showOriginal,
                    onTap: () => onToggle(false),
                  ),
                ),
                Expanded(
                  child: _ReportSegment(
                    label: 'Original text',
                    selected: showOriginal,
                    onTap: () => onToggle(true),
                  ),
                ),
              ],
            ),
          ),
        ],
        StateSwitcher(
          child: showOriginal && hasOriginal
              ? Padding(
                  key: const ValueKey<String>('original'),
                  padding: const EdgeInsets.only(top: AppSpace.cardGap),
                  child: _OriginalCard(text: report.originalText),
                )
              : Column(
                  key: const ValueKey<String>('values'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final ReportValue v in report.values) ...[
                      const SizedBox(height: AppSpace.cardGap),
                      _ValueCard(
                        value: v,
                        confidence: report.confidence,
                        matchedTerms: report.matchedTerms,
                      ),
                    ],
                  ],
                ),
        ),
        if (report.values.isNotEmpty) ...[
          const SizedBox(height: AppSpace.cardGap),
          PrimaryButton(
            label: 'See how this changes',
            onPressed: () => context.go(
              report.values.isEmpty
                  ? AppRoutes.trends
                  : '${AppRoutes.trends}?marker=${Uri.encodeQueryComponent(_trendMarker)}',
            ),
          ),
          const SizedBox(height: AppSpace.cardGap),
          AppCard(
            child: ExplainabilityCard(
              reason:
                  '${report.attentionCount} of $valuesRead extracted values were flagged using their reference ranges. The displayed measurements remain exactly as read from the report.',
              provenance: '${report.title} · $dateSource · ${report.dateLabel}',
              confidence: report.confidence,
              matchedTerms: report.matchedTerms,
            ),
          ),
        ],
        const SizedBox(height: AppSpace.xl),
        const AppDisclaimer(),
      ],
    );
  }
}

class _ReportSummaryTile extends StatelessWidget {
  const _ReportSummaryTile({
    super.key,
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 82),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpace.sm,
      vertical: AppSpace.md,
    ),
    decoration: BoxDecoration(
      color: context.colors.surface2,
      borderRadius: AppRadius.cardAll,
      border: Border.all(color: context.colors.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          softWrap: true,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
        ),
      ],
    ),
  );
}

class _ReportSegment extends StatelessWidget {
  const _ReportSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: AppRadius.pill,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        decoration: BoxDecoration(
          color: selected ? context.colors.primary : context.colors.surface2,
          borderRadius: AppRadius.pill,
          border: Border.all(
            color: selected ? context.colors.primary : context.colors.hairline,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: selected ? context.colors.onPrimary : context.colors.text,
          ),
        ),
      ),
    ),
  );
}

/// Mockup value card: bold name + status, h2 value, muted explanation.
class _ValueCard extends StatelessWidget {
  const _ValueCard({
    required this.value,
    this.confidence,
    this.matchedTerms = const [],
  });

  final ReportValue value;
  final double? confidence;
  final List<Map<String, String>> matchedTerms;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final TextTheme text = Theme.of(context).textTheme;
    return AppCard(
      semanticLabel:
          '${value.name}, ${value.value}, ${value.statusText}. '
          '${value.explanation}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  value.name,
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: AppSpace.lg),
              Flexible(
                child: StatusLabel(
                  status: severityStatus(value.statusText),
                  text: severityLabel(value.statusText),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(value.value, style: text.titleLarge),
          if (value.unitCorrected) ...[
            const SizedBox(height: AppSpace.xs),
            CardTag(
              icon: LucideIcons.info,
              label: 'Unit corrected from the scan',
              color: c.muted,
            ),
          ],
          if (value.rangeLabel != null) ...[
            const SizedBox(height: AppSpace.xs),
            RangeGaugeBar(
              status: value.statusText,
              label: value.rangeLabel!,
              value: value.value,
            ),
          ],
          const SizedBox(height: AppSpace.xs),
          Text(
            value.explanation,
            style: text.bodySmall?.copyWith(color: c.muted),
          ),
          if (severityStatus(value.statusText) != ValueStatus.ok) ...[
            const SizedBox(height: AppSpace.xs),
            ExplainabilityCard(
              reason: _rangeComparison(value),
              confidence: confidence,
              triggeringValue: value.rangeLabel == null
                  ? value.value
                  : '${value.value} · ${value.rangeLabel}',
              matchedTerms: matchedTerms,
            ),
          ],
        ],
      ),
    );
  }
}

/// The OCR text as read, selectable so it can be copied or checked.
class _OriginalCard extends StatelessWidget {
  const _OriginalCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final TextTheme theme = Theme.of(context).textTheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CardTag(icon: LucideIcons.fileSearch, label: 'Original text'),
          SelectableText(text, style: theme.bodyMedium),
        ],
      ),
    );
  }
}

String _reportFindings(LabReport report) {
  final List<ReportValue> attention = report.values
      .where(
        (value) =>
            severityStatus(value.statusText) == ValueStatus.warn ||
            severityStatus(value.statusText) == ValueStatus.error,
      )
      .toList();
  final int inRange = report.values
      .where((value) => severityStatus(value.statusText) == ValueStatus.ok)
      .length;
  final int unrated = report.values.length - attention.length - inRange;
  final String start = 'We read ${report.values.length} measurements. ';
  final String unratedText = unrated == 0
      ? ''
      : ' $unrated could not be compared with a reference range.';
  if (attention.isEmpty) {
    return '$start$inRange were within the printed reference ranges.$unratedText Compare the values with the original report.';
  }
  final String flagged = attention
      .take(3)
      .map(
        (value) =>
            '${value.name} (${value.value}, ${value.statusText.toLowerCase()})',
      )
      .join('; ');
  final String inRangeText = inRange == 0
      ? ''
      : ' $inRange ${inRange == 1 ? 'measurement was' : 'measurements were'} within the printed ranges.';
  return '$start${attention.length} ${attention.length == 1 ? 'was' : 'were'} outside the printed reference range: $flagged.$inRangeText$unratedText Check these values against the original report; this is not a diagnosis.';
}

String _rangeComparison(ReportValue value) {
  final String lower = value.statusText.toLowerCase();
  final RegExpMatch? range = RegExp(
    r'(-?\d+(?:\.\d+)?)\s*[–-]\s*(-?\d+(?:\.\d+)?)',
  ).firstMatch(value.rangeLabel ?? '');
  if (range == null) return value.explanation;
  final String low = range.group(1)!;
  final String high = range.group(2)!;
  final String bound = lower.contains('high')
      ? 'upper bound $high'
      : lower.contains('low')
      ? 'lower bound $low'
      : 'range $low–$high';
  return 'Compared ${value.value} with the printed $bound. The status follows the report’s reference range; it is not a diagnosis.';
}
