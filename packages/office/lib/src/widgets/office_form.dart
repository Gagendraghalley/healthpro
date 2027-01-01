import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/books.dart';
import '../data/office_repository.dart';
import 'office_widgets.dart';

/// A form in a dialog: checks itself, saves, and closes with true.
abstract class OfficeFormState<W extends ConsumerStatefulWidget> extends ConsumerState<W> {
  final form = GlobalKey<FormState>();
  bool saving = false;

  Future<void> submit(Future<void> Function() action, String done) async {
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    final ok = await runAction(context, action, success: done);
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget dialog({
    required IconData icon,
    required String title,
    required String subtitle,
    required String save,
    required VoidCallback onSave,
    required List<Widget> children,
    double width = 560,
    Widget? footerStart,
  }) =>
      PageShortcuts(
        shortcuts: [PageShortcut(OfficeKeys.save, save, saving ? null : onSave)],
        child: AppDialog(
          scrollable: true,
          icon: icon,
          title: Text(title),
          subtitle: subtitle,
          width: width,
          busy: saving,
          footerStart: footerStart,
          content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
            FilledButton(onPressed: saving ? null : onSave, child: ShortcutLabel(save, OfficeKeys.save.label)),
          ],
        ),
      );

  Widget day(String label, DateTime? value, ValueChanged<DateTime?> onChanged, {DateTime? first, DateTime? last, bool required = true}) {
    final today = BhutanTime.today();
    return OfficeDateField(
      label: label,
      value: value,
      required: required,
      clearable: !required,
      firstDate: first ?? DateTime(today.year - 2),
      lastDate: last ?? today,
      onChanged: (d) => setState(() => onChanged(d)),
    );
  }

  Widget text(TextEditingController c, String label, {int max = 60, bool required = false, String? hint, int maxLines = 1}) => TextFormField(
        controller: c,
        maxLength: max,
        minLines: 1,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: required ? '$label *' : label, hintText: hint, counterText: ''),
        validator: required ? (v) => (v ?? '').trim().length < 2 ? 'Fill this in' : null : null,
      );
}

const formGap = SizedBox(height: 14);

/// A whole number of items, from [min] to [max].
class CountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final int min;
  final int max;
  final VoidCallback onChanged;

  const CountField({super.key, required this.controller, required this.label, this.min = 0, this.max = 100000, required this.onChanged});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => onChanged(),
        decoration: InputDecoration(labelText: label),
        validator: (v) => Validators.wholeNumber(v, min: min, max: max),
      );
}

/// Cash can come out of a counter's open drawer: which one, or the office's
/// own cash. Nothing when no drawer is open at [branchId].
class DrawerField extends ConsumerWidget {
  final String venueId;
  final String branchId;
  final String? value;
  final ValueChanged<String?> onChanged;

  const DrawerField({super.key, required this.venueId, required this.branchId, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drawers = [for (final d in ref.watch(openDrawersProvider(venueId)).valueOrNull ?? const <OpenDrawer>[]) if (d.venueId == branchId) d];
    if (drawers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: DropdownButtonFormField<String?>(
        initialValue: drawers.any((d) => d.id == value) ? value : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'The cash came from', helperText: 'A drawer then expects that much less when it is closed', helperMaxLines: 2),
        items: [
          const DropdownMenuItem(value: null, child: Text('The office\'s cash')),
          for (final d in drawers)
            DropdownMenuItem(value: d.id, child: Text('${d.opener}\'s drawer · ${formatNu(d.cash)}', overflow: TextOverflow.ellipsis)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

/// Which branch, or every one ([all]: null).
class BranchField extends StatelessWidget {
  final List<Venue> branches;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final bool all;

  const BranchField({super.key, required this.branches, required this.value, required this.onChanged, this.label = 'Branch', this.all = false});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: DropdownButtonFormField<String?>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              if (all) const DropdownMenuItem(value: null, child: Text('Every branch')),
              for (final b in branches) DropdownMenuItem(value: b.id, child: Text(b.name, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: onChanged,
          ),
        ),
      );
}
