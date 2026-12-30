import 'package:material_ui/material_ui.dart';

import '../../../theme/app_theme.dart';

/// A compact, screen-reader friendly disclosure explaining the displayed
/// deterministic status and where its source data came from.
class ExplainabilityCard extends StatelessWidget {
  const ExplainabilityCard({
    super.key,
    required this.reason,
    this.provenance,
    this.confidence,
    this.triggeringValue,
    this.matchedTerms = const <Map<String, String>>[],
  });

  final String reason;
  final String? provenance;
  final double? confidence;
  final String? triggeringValue;
  final List<Map<String, String>> matchedTerms;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: key,
    title: const Text('Why this insight?'),
    subtitle: const Text('Explainable AI · how this was derived'),
    minTileHeight: 56,
    childrenPadding: const EdgeInsets.fromLTRB(
      AppSpace.md,
      0,
      AppSpace.md,
      AppSpace.md,
    ),
    children: [
      if (triggeringValue != null)
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Triggering value: $triggeringValue',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: Text(reason, style: Theme.of(context).textTheme.bodySmall),
      ),
      if (confidence != null) ...[
        const SizedBox(height: AppSpace.sm),
        Semantics(
          label: 'OCR confidence ${confidence!.round()} percent',
          child: Chip(label: Text('Scan confidence ${confidence!.round()}%')),
        ),
      ],
      if (matchedTerms.isNotEmpty || _standardGlossary.isNotEmpty) ...[
        const SizedBox(height: AppSpace.sm),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('Glossary terms used'),
        ),
        for (final term in _glossary)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${term['original_term']}: ${term['plain_language']}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
      if (provenance != null) ...[
        const SizedBox(height: AppSpace.sm),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Source: $provenance',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
      const SizedBox(height: AppSpace.sm),
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('This is an informational explanation, not a diagnosis.'),
      ),
    ],
  );

  List<Map<String, String>> get _glossary {
    const List<Map<String, String>> defaults = <Map<String, String>>[
      <String, String>{'original_term': 'HB', 'plain_language': 'Hemoglobin'},
      <String, String>{'original_term': 'HCT', 'plain_language': 'Hematocrit'},
      <String, String>{
        'original_term': 'MCV',
        'plain_language': 'Mean Corpuscular Volume',
      },
    ];
    final Map<String, Map<String, String>> terms =
        <String, Map<String, String>>{
          for (final term in defaults) term['original_term']!: term,
          for (final term in matchedTerms)
            if (term['original_term'] != null) term['original_term']!: term,
        };
    return terms.values.take(6).toList();
  }

  static const List<Map<String, String>> _standardGlossary =
      <Map<String, String>>[
        <String, String>{'original_term': 'HB', 'plain_language': 'Hemoglobin'},
      ];
}

/// Status-based range visualization keeps the printed numeric text intact.
class RangeGaugeBar extends StatelessWidget {
  const RangeGaugeBar({
    super.key,
    required this.status,
    required this.label,
    this.value,
  });
  final String status;
  final String label;
  final String? value;

  static const double _markerDiameter = 12;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bool low = status.toLowerCase().contains('low');
    final bool high = status.toLowerCase().contains('high');
    final double marker = _markerPosition(low: low, high: high);
    return Semantics(
      label:
          'Range indicator: ${low
              ? 'below'
              : high
              ? 'above'
              : 'within'} reference range. $label',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: _markerDiameter,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: c.warn.withValues(alpha: .42),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          flex: 2,
                          child: Container(
                            height: 8,
                            color: c.ok.withValues(alpha: .48),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Container(
                            height: 8,
                            decoration: BoxDecoration(
                              color: c.warn.withValues(alpha: .42),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Positioned(
                      left: (box.maxWidth * marker - _markerDiameter / 2).clamp(
                        0.0,
                        box.maxWidth - _markerDiameter,
                      ),
                      top: 0,
                      child: Container(
                        width: _markerDiameter,
                        height: _markerDiameter,
                        decoration: BoxDecoration(
                          color: c.text,
                          border: Border.all(color: c.surface, width: 2),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
  }

  double _markerPosition({required bool low, required bool high}) {
    final double? measured = value == null
        ? null
        : double.tryParse(
            RegExp(r'-?\d+(?:\.\d+)?').firstMatch(value!)?.group(0) ?? '',
          );
    final RegExpMatch? range = RegExp(
      r'(-?\d+(?:\.\d+)?)\s*[–-]\s*(-?\d+(?:\.\d+)?)',
    ).firstMatch(label);
    if (measured == null || range == null) {
      return low
          ? .15
          : high
          ? .85
          : .5;
    }
    final double minimum = double.parse(range.group(1)!);
    final double maximum = double.parse(range.group(2)!);
    final double span = (maximum - minimum).abs();
    if (span <= 0) return .5;
    if (measured < minimum) {
      final double overflow = ((minimum - measured) / span).clamp(0.0, 1.0);
      return .25 - .25 * overflow;
    }
    if (measured > maximum) {
      final double overflow = ((measured - maximum) / span).clamp(0.0, 1.0);
      return .75 + .25 * overflow;
    }
    return .25 + .5 * ((measured - minimum) / span).clamp(0.0, 1.0);
  }
}
