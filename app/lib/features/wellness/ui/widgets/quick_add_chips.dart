/// Accessible preset actions for a Wellness tile.
library;

import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../theme/app_theme.dart';

class QuickAddOption {
  const QuickAddOption({
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;
}

class QuickAddChips extends StatelessWidget {
  const QuickAddChips({
    super.key,
    required this.options,
    this.pairedActions = false,
    this.equalWidth = false,
    this.fixedWidth,
  });

  final List<QuickAddOption> options;
  final bool pairedActions;
  final bool equalWidth;
  final double? fixedWidth;

  @override
  Widget build(BuildContext context) {
    if (pairedActions && options.length >= 2) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _chip(options[0], expanded: true)),
              const SizedBox(width: AppSpace.sm),
              Expanded(child: _chip(options[1], expanded: true)),
            ],
          ),
          if (options.length > 2) ...[
            const SizedBox(height: AppSpace.sm),
            _chip(options[2]),
          ],
        ],
      );
    }
    if (equalWidth && options.isNotEmpty) {
      // Use the viewport here so the chips can participate in the grid's
      // intrinsic-height layout without nesting a LayoutBuilder.
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = MediaQuery.sizeOf(context).width >= 360 * scale ? 2 : 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < options.length; i += columns) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            if (columns == 2 && i + 1 < options.length)
              Row(
                children: [
                  Expanded(child: _chip(options[i], expanded: true)),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(child: _chip(options[i + 1], expanded: true)),
                ],
              )
            else
              _chip(options[i], expanded: true),
          ],
        ],
      );
    }
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [for (final option in options) _chip(option)],
    );
  }

  Widget _chip(
    QuickAddOption option, {
    bool expanded = false,
    bool dense = false,
  }) => AppChip(
    label: option.label,
    semanticsLabel: option.semanticsLabel,
    large: true,
    expand: expanded,
    tapHaptic: true,
    compact: false,
    dense: dense,
    maxLines: null,
    onTap: option.onTap,
  );
}
