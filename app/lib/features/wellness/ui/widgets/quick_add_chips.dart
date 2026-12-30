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
      return Row(
        children: [
          for (int index = 0; index < options.length; index++) ...[
            if (index > 0) const SizedBox(width: AppSpace.sm),
            Expanded(child: _chip(options[index], expanded: true, dense: true)),
          ],
        ],
      );
    }
    if (fixedWidth != null) {
      return Wrap(
        spacing: AppSpace.sm,
        runSpacing: AppSpace.sm,
        children: [
          for (final QuickAddOption option in options)
            SizedBox(width: fixedWidth, child: _chip(option, expanded: true)),
        ],
      );
    }
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [for (final QuickAddOption option in options) _chip(option)],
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
    compact: true,
    dense: dense,
    maxLines: option.label.contains('\n') ? 2 : 1,
    onTap: option.onTap,
  );
}
