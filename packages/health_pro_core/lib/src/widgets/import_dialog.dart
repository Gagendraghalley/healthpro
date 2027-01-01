import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import '../utils/import_template.dart';
import '../utils/save_file.dart';
import '../utils/spreadsheet.dart';
import 'app_dialog.dart';
import 'dashboard_kit.dart';
import 'details_dialog.dart';
import 'feedback.dart';
import 'page_actions.dart';
import 'shortcuts.dart';

/// Lets the person choose an Excel file on this device (null: none chosen).
final pickExcelFileProvider = Provider<Future<XFile?> Function()>((ref) => () => openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Excel',
        extensions: ['xlsx'],
        mimeTypes: [Spreadsheet.mimeType],
        uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
      ),
    ]));

/// 'Import from Excel', beside a list's Add button, by I too.
/// [compact]: the icon alone.
class ImportButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool compact;

  static final keys = ShortcutKeys.character('I');

  const ImportButton({super.key, required this.onPressed, this.compact = false});

  @override
  Widget build(BuildContext context) => PageShortcuts(
        group: PageShortcuts.ownPage,
        shortcuts: [PageShortcut(keys, 'Import from Excel', onPressed)],
        child: compact
            ? IconButton(
                tooltip: shortcutTip(context, 'Import from Excel', keys.label),
                onPressed: onPressed,
                icon: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.upload_file_outlined, size: 20), ShortcutHint(keys.label)]),
              )
            : Tooltip(
                message: shortcutTip(context, 'Import from Excel', keys.label),
                child: OutlinedButton.icon(
                  onPressed: onPressed,
                  style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                  icon: const Icon(Icons.upload_file_outlined, size: 18),
                  label: ShortcutLabel('Import', keys.label),
                ),
              ),
      );
}

/// New items from Excel: download [template], fill it in, choose it. Shows
/// what it will add, or what to put right row by row; nothing is saved until
/// every row is right. Closes with true once [save] is done.
class ImportDialog extends ConsumerStatefulWidget {
  final String title;
  final String subtitle;
  final ImportTemplate template;

  /// The template's file name, without .xlsx.
  final String fileName;

  /// What only the page can tell: a name that is taken, a missing price.
  final List<ImportProblem> Function(List<ImportRow> rows) check;

  /// How a row shows before it is imported.
  final ({String title, String subtitle, String value}) Function(ImportRow row) describe;
  final Future<void> Function(List<ImportRow> rows) save;

  const ImportDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.template,
    required this.fileName,
    required this.check,
    required this.describe,
    required this.save,
  });

  @override
  ConsumerState<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<ImportDialog> {
  static final _downloadKey = ShortcutKeys.character('D');
  static final _chooseKey = ShortcutKeys.character('F');

  String? _file;
  String? _refused;
  List<ImportRow> _rows = const [];
  List<ImportProblem> _problems = const [];
  bool _saving = false;

  bool get _ready => _rows.isNotEmpty && _problems.isEmpty;
  String _items(int n) => '$n ${n == 1 ? widget.template.noun : '${widget.template.noun}s'}';

  Future<void> _download() async {
    try {
      await saveFile(context, widget.template.toXlsx(), name: safeFileName('${widget.fileName}.xlsx'), mimeType: Spreadsheet.mimeType);
    } catch (e) {
      if (mounted) setState(() => _refused = friendlyError(e));
    }
  }

  Future<void> _choose() async {
    String? name, refused;
    var rows = const <ImportRow>[];
    var problems = const <ImportProblem>[];
    try {
      final file = await ref.read(pickExcelFileProvider)();
      if (file == null) return;
      name = file.name;
      if (await file.length() > ImportTemplate.maxBytes) throw const ImportRefused('This file is too big (5 MB at most).');
      final read = widget.template.read(await file.readAsBytes());
      rows = read.rows;
      problems = [...read.problems, ...widget.check(rows)]..sort((a, b) => a.row.compareTo(b.row));
    } on ImportRefused catch (e) {
      refused = e.message;
    } catch (_) {
      refused = 'The file could not be opened. Close it in Excel and choose it again.';
    }
    if (!mounted) return;
    setState(() {
      _file = name;
      _refused = refused;
      _rows = rows;
      _problems = problems;
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _refused = null;
    });
    try {
      await widget.save(_rows);
      if (!mounted) return;
      showFeedback(context, '${_items(_rows.length)} imported');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _refused = friendlyError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    Widget step(int n, String title, String text, Widget button) => Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: brand.accent.withValues(alpha: 0.14),
              child: Text('$n', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.accentText)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: ConsoleInk.of(context).heading)),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(fontSize: 13, color: brand.muted)),
                const SizedBox(height: 10),
                button,
              ]),
            ),
          ]),
        );
    Widget note(IconData icon, Color color, String text) => Semantics(
          liveRegion: true,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: brand.readable(color)))),
          ]),
        );
    final badRows = {for (final p in _problems) p.row}.length;
    return AppDialog(
      scrollable: true,
      icon: Icons.upload_file_outlined,
      title: Text(widget.title),
      subtitle: widget.subtitle,
      width: 580,
      busy: _saving,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        step(
          1,
          'Download the template',
          'Fill in one ${widget.template.noun} a row in Excel. Keep the heading row as it is.',
          WithShortcut(
            keys: _downloadKey,
            label: 'Download template',
            onPressed: _saving ? null : _download,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _download,
              icon: const Icon(Icons.file_download_outlined, size: 18),
              label: ShortcutLabel('Download template', _downloadKey.label),
            ),
          ),
        ),
        step(
          2,
          'Choose the filled template',
          _file ?? 'Only this template (.xlsx) can be imported.',
          WithShortcut(
            keys: _chooseKey,
            label: 'Choose file',
            onPressed: _saving ? null : _choose,
            child: OutlinedButton.icon(
              onPressed: _saving ? null : _choose,
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: ShortcutLabel(_file == null ? 'Choose file' : 'Choose another file', _chooseKey.label),
            ),
          ),
        ),
        if (_refused != null) note(Icons.error_outline_rounded, brand.danger, _refused!),
        if (_problems.isNotEmpty) ...[
          note(Icons.warning_amber_rounded, brand.danger,
              'Nothing is imported yet. Put ${badRows == 1 ? 'this row' : 'these $badRows rows'} right in Excel, save, and choose the file again.'),
          const SizedBox(height: 12),
          DetailRows([for (final p in _problems) DetailRow(title: 'Row ${p.row}', subtitle: p.message)]),
        ] else if (_ready) ...[
          if (_refused != null) const SizedBox(height: 12),
          if (_refused == null) note(Icons.check_circle_rounded, brand.success, '${_items(_rows.length)} ready to import'),
          const SizedBox(height: 12),
          DetailRows([
            for (final r in _rows)
              if (widget.describe(r) case final d) DetailRow(title: d.title, subtitle: d.subtitle, value: d.value),
          ]),
        ],
      ]),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(_ready ? 'Import ${_items(_rows.length)}' : 'Import', onPressed: _ready && !_saving ? _save : null),
      ],
    );
  }
}
