import 'package:flutter/material.dart';

import '../../../core/strings/app_strings.dart';

/// A count with − and + beside it, from [min] to [max]. [label] names what's
/// counted, for screen readers ('Match ball: 12').
class CountStepper extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final ValueChanged<int>? onChanged; // null: can't be changed now
  final String label;

  const CountStepper({
    super.key,
    required this.value,
    this.min = 0,
    required this.max,
    required this.onChanged,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: AppStrings.takeOneAway,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove_rounded),
          onPressed: onChanged != null && value > min ? () => onChanged(value - 1) : null,
        ),
        Semantics(
          label: AppStrings.itemCountLabel(label, value),
          excludeSemantics: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 32),
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 17,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: AppStrings.addOne,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add_rounded),
          onPressed: onChanged != null && value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
