import 'package:flutter/material.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/icon_tile.dart';

/// 'Available for work' on/off switch (B5). [onChanged] is null while saving.
class AvailabilitySwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const AvailabilitySwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final color = value ? context.palette.success : context.palette.muted;

    return Card(
      color: value ? Color.alphaBlend(context.palette.success.withValues(alpha: 0.06), context.palette.surface) : context.palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: value ? context.palette.success.withValues(alpha: 0.35) : context.palette.line),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        activeTrackColor: context.palette.success,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        secondary: IconTile(icon: value ? Icons.work_rounded : Icons.work_off_outlined, color: color, size: 48),
        title: Text(
          value ? AppStrings.availableForWork : AppStrings.notAvailable,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(value ? AppStrings.availableHint : AppStrings.notAvailableHint),
      ),
    );
  }
}
