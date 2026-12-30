import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../theme/app_theme.dart';
import '../../data/wellness_repository.dart';

class CheckInTile extends StatefulWidget {
  const CheckInTile({super.key, this.value, required this.onSave});

  final WellnessCheckIn? value;
  final Future<void> Function(int score, String? note) onSave;

  @override
  State<CheckInTile> createState() => _CheckInTileState();
}

class _CheckInTileState extends State<CheckInTile> {
  late int? _score = widget.value?.score;
  late final TextEditingController _note = TextEditingController(
    text: widget.value?.note ?? '',
  );
  bool _saving = false;

  @override
  void didUpdateWidget(covariant CheckInTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _score = widget.value?.score;
      _note.text = widget.value?.note ?? '';
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _saveScore(int score) async {
    if (_saving) return;
    setState(() {
      _score = score;
      _saving = true;
    });
    await widget.onSave(
      score,
      _note.text.trim().isEmpty ? null : _note.text.trim(),
    );
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _save() async {
    final int? score = _score;
    if (score != null) await _saveScore(score);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Check in', style: text.titleSmall),
        const SizedBox(height: AppSpace.xs),
        Text('How are you feeling today?', style: text.bodySmall),
        const SizedBox(height: AppSpace.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - AppSpace.sm) / 2;
            return Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (int score = 1; score <= _moods.length; score++)
                  SizedBox(
                    width: width,
                    child: _MoodOption(
                      score: score,
                      label: _moods[score - 1],
                      selected: _score == score,
                      onTap: () => _saveScore(score),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.md),
        TextField(
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Optional note',
            helperText: 'Only you can see this. It is not a health assessment.',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_note.text.length >= 160)
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_note.text.length}/200',
              style: text.bodySmall?.copyWith(color: context.colors.muted),
            ),
          ),
        if (_score == 1) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            'If you would like, consider reaching out to someone you trust.',
            style: text.bodySmall?.copyWith(color: context.colors.muted),
          ),
        ],
        const SizedBox(height: AppSpace.sm),
        PrimaryButton(
          label: _saving
              ? 'Saving'
              : _score == null
              ? 'Save check-in'
              : 'Save note',
          onPressed: _score == null || _saving ? null : _save,
        ),
      ],
    );
  }
}

class _MoodOption extends StatelessWidget {
  const _MoodOption({
    required this.score,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final int score;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: ExcludeSemantics(
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.cardAll,
        child: Container(
          constraints: const BoxConstraints(minWidth: 76, minHeight: 48),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.xs,
            vertical: AppSpace.xs,
          ),
          decoration: BoxDecoration(
            color: context.colors.surface2,
            borderRadius: AppRadius.cardAll,
            border: Border.all(
              color: selected
                  ? context.colors.primary
                  : context.colors.outlineStrong,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_moodIcons[score - 1], size: AppSize.iconSmall),
              Text(
                label,
                softWrap: true,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

const List<String> _moods = <String>[
  'Very low',
  'Low',
  'Okay',
  'Good',
  'Great',
];
const List<IconData> _moodIcons = <IconData>[
  Icons.sentiment_very_dissatisfied,
  Icons.sentiment_dissatisfied,
  Icons.sentiment_neutral,
  Icons.sentiment_satisfied,
  Icons.sentiment_very_satisfied,
];
