/// Keyboard-safe sheets for custom Wellness entries.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../data/wellness_constants.dart';
import '../data/wellness_repository.dart';
import 'widgets/quick_add_chips.dart';

class MovementEntry {
  const MovementEntry({required this.activity, required this.minutes});

  final String activity;
  final int minutes;
}

Future<int?> showWaterSheet(BuildContext context) => showModalBottomSheet<int>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  sheetAnimationStyle: AnimationStyle(
    duration: AppMotion.of(context, AppMotion.normal),
    reverseDuration: AppMotion.of(context, AppMotion.normal),
  ),
  builder: (_) => const _WaterSheet(),
);

Future<int?> showStepsSheet(BuildContext context) => showModalBottomSheet<int>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  sheetAnimationStyle: AnimationStyle(
    duration: AppMotion.of(context, AppMotion.normal),
    reverseDuration: AppMotion.of(context, AppMotion.normal),
  ),
  builder: (_) => const _StepsSheet(),
);

Future<MovementEntry?> showMovementSheet(BuildContext context) =>
    showModalBottomSheet<MovementEntry>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.of(context, AppMotion.normal),
        reverseDuration: AppMotion.of(context, AppMotion.normal),
      ),
      builder: (_) => const _MovementSheet(),
    );

Future<int?> showSleepSheet(BuildContext context) => showModalBottomSheet<int>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _SleepSheet(),
);

Future<void> showWellnessDaySheet(BuildContext context, WellnessDay day) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.of(context, AppMotion.normal),
        reverseDuration: AppMotion.of(context, AppMotion.normal),
      ),
      builder: (_) => _WellnessDaySheet(day: day),
    );

class _WellnessDaySheet extends StatelessWidget {
  const _WellnessDaySheet({required this.day});

  final WellnessDay day;

  @override
  Widget build(BuildContext context) {
    final DateTime? date = DateTime.tryParse(day.date ?? '');
    final String title = date == null
        ? 'Daily summary'
        : _weekdayNames[date.weekday - 1];
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.screen,
        AppSpace.md,
        AppSpace.screen,
        AppSpace.xxl + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: AppSpace.lg),
          Text('${formatThousands(day.waterMl)} ml'),
          Text('${formatThousands(day.steps)} steps'),
          if (day.checkIn != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text('Check-in: ${_moodLabel(day.checkIn!.score)}'),
            if (day.checkIn!.note?.isNotEmpty == true) Text(day.checkIn!.note!),
          ],
          if (day.sleepMinutes != null)
            Text('Sleep: ${_sleepLabel(day.sleepMinutes!)}'),
          Text(
            day.exerciseLabel == null
                ? 'No movement logged'
                : '${day.exerciseLabel} · ${day.exerciseMinutes} min',
          ),
          const SizedBox(height: AppSpace.md),
          Text(day.dailyTip, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

const List<String> _weekdayNames = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String _moodLabel(int score) => const <String>[
  'Very low',
  'Low',
  'Okay',
  'Good',
  'Great',
][score.clamp(1, 5) - 1];

String _sleepLabel(int minutes) {
  final int hours = minutes ~/ 60;
  final int remainder = minutes % 60;
  if (minutes == 0) return '0 min';
  if (hours == 0) return '$remainder min';
  return remainder == 0 ? '$hours h' : '$hours h $remainder min';
}

class _WaterSheet extends StatefulWidget {
  const _WaterSheet();

  @override
  State<_WaterSheet> createState() => _WaterSheetState();
}

class _WaterSheetState extends State<_WaterSheet> {
  final TextEditingController _input = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _setPreset(int amount) => setState(() {
    _input.text = amount.toString();
    _error = null;
  });

  void _add() {
    final int? amount = int.tryParse(_input.text.trim());
    if (amount == null || amount < 1 || amount > 2000) {
      setState(() => _error = 'Enter 1 to 2,000 ml');
      return;
    }
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) => _SheetContent(
    title: 'Add water',
    children: [
      QuickAddChips(
        options: [
          for (final int amount in const [kWaterStepMl, 500])
            QuickAddOption(
              label: '$amount ml',
              semanticsLabel: 'Use preset $amount millilitres',
              onTap: () => _setPreset(amount),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.lg),
      TextField(
        key: const ValueKey<String>('wellness-water-input'),
        controller: _input,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Millilitres',
          errorText: _error,
        ),
        onChanged: (_) => setState(() => _error = null),
      ),
      const SizedBox(height: AppSpace.lg),
      PrimaryButton(label: 'Add', onPressed: _add),
    ],
  );
}

class _StepsSheet extends StatefulWidget {
  const _StepsSheet();

  @override
  State<_StepsSheet> createState() => _StepsSheetState();
}

class _StepsSheetState extends State<_StepsSheet> {
  final TextEditingController _input = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _setPreset(int amount) => setState(() {
    _input.text = amount.toString();
    _error = null;
  });

  void _add() {
    final int? amount = int.tryParse(_input.text.trim());
    if (amount == null || amount < 1 || amount > 50000) {
      setState(() => _error = 'Enter 1 to 50,000 steps');
      return;
    }
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) => _SheetContent(
    title: 'Add steps',
    children: [
      QuickAddChips(
        options: [
          for (final int amount in const [1000, 500])
            QuickAddOption(
              label: formatThousands(amount),
              semanticsLabel: 'Use preset ${formatThousands(amount)} steps',
              onTap: () => _setPreset(amount),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.lg),
      TextField(
        key: const ValueKey<String>('wellness-steps-input'),
        controller: _input,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Steps to add',
          errorText: _error,
        ),
        onChanged: (_) => setState(() => _error = null),
      ),
      const SizedBox(height: AppSpace.lg),
      PrimaryButton(label: 'Add', onPressed: _add),
    ],
  );
}

class _MovementSheet extends StatefulWidget {
  const _MovementSheet();

  @override
  State<_MovementSheet> createState() => _MovementSheetState();
}

class _MovementSheetState extends State<_MovementSheet> {
  final TextEditingController _activity = TextEditingController();
  final TextEditingController _minutes = TextEditingController(text: '10');
  String? _activityError;
  String? _minutesError;

  @override
  void dispose() {
    _activity.dispose();
    _minutes.dispose();
    super.dispose();
  }

  void _setDuration(int minutes) => setState(() {
    _minutes.text = minutes.toString();
    _minutesError = null;
  });

  void _add() {
    final String activity = _activity.text.trim();
    final int? minutes = int.tryParse(_minutes.text.trim());
    setState(() {
      _activityError = activity.isEmpty || activity.length > 40
          ? 'Enter an activity name up to 40 characters.'
          : null;
      _minutesError = minutes == null || minutes < 1 || minutes > 480
          ? 'Enter 1 to 480 minutes'
          : null;
    });
    if (_activityError != null || _minutesError != null) return;
    Navigator.of(
      context,
    ).pop(MovementEntry(activity: activity, minutes: minutes!));
  }

  @override
  Widget build(BuildContext context) => _SheetContent(
    title: 'Log movement',
    children: [
      TextField(
        key: const ValueKey<String>('wellness-movement-activity'),
        controller: _activity,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Activity',
          hintText: 'For example, cycling',
          errorText: _activityError,
        ),
        onChanged: (_) => setState(() => _activityError = null),
      ),
      const SizedBox(height: AppSpace.lg),
      Text('Duration', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: AppSpace.sm),
      QuickAddChips(
        equalWidth: true,
        options: [
          for (final int minutes in const [10, 20, 30])
            QuickAddOption(
              label: '$minutes min',
              semanticsLabel: 'Use $minutes minutes',
              onTap: () => _setDuration(minutes),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.lg),
      TextField(
        key: const ValueKey<String>('wellness-movement-minutes'),
        controller: _minutes,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Custom minutes',
          errorText: _minutesError,
        ),
        onChanged: (_) => setState(() => _minutesError = null),
      ),
      const SizedBox(height: AppSpace.lg),
      PrimaryButton(label: 'Add', onPressed: _add),
    ],
  );
}

class _SleepSheet extends StatefulWidget {
  const _SleepSheet();

  @override
  State<_SleepSheet> createState() => _SleepSheetState();
}

class _SleepSheetState extends State<_SleepSheet> {
  final TextEditingController _minutes = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  void _add() {
    final int? value = int.tryParse(_minutes.text.trim());
    if (value == null || value < 1 || value > 1440) {
      setState(() => _error = 'Enter 1 to 1,440 minutes');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => _SheetContent(
    title: 'Log sleep',
    children: [
      TextField(
        key: const ValueKey<String>('wellness-sleep-minutes'),
        controller: _minutes,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Sleep duration in minutes',
          errorText: _error,
        ),
        onChanged: (_) => setState(() => _error = null),
      ),
      const SizedBox(height: AppSpace.lg),
      PrimaryButton(label: 'Add', onPressed: _add),
    ],
  );
}

class _SheetContent extends StatelessWidget {
  const _SheetContent({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AnimatedPadding(
    duration: AppMotion.of(context, AppMotion.normal),
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpace.screen,
          AppSpace.md,
          AppSpace.screen,
          AppSpace.screen + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            const SizedBox(height: AppSpace.lg),
            ...children,
          ],
        ),
      ),
    ),
  );
}
