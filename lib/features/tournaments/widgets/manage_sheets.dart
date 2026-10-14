import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/sharing/file_sharer.dart';
import '../../../core/sharing/xlsx_writer.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/tournament.dart';
import '../../../shared/widgets/app_sheet.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/icon_tile.dart';
import '../../../shared/widgets/photo_picker.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/tournament_export.dart';
import '../data/tournament_repository.dart';
import '../providers/tournament_page.dart';

// The manager's sheets on Running a tournament: an announcement, a
// document, the exports, and the next season.

Future<T?> _sheet<T>(BuildContext context, Widget child) => showAppSheet<T>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

/// Posts an announcement; every team that registered hears it. True once posted.
Future<bool?> showAnnouncementSheet(BuildContext context, {required String tournamentId}) =>
    _sheet(context, _AnnouncementSheet(tournamentId: tournamentId));

class _AnnouncementSheet extends ConsumerStatefulWidget {
  final String tournamentId;

  const _AnnouncementSheet({required this.tournamentId});

  @override
  ConsumerState<_AnnouncementSheet> createState() => _AnnouncementSheetState();
}

class _AnnouncementSheetState extends ConsumerState<_AnnouncementSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _saving = false;
  bool _titleMissing = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final title = _title.text.orNull;
    if (title == null) {
      setState(() => _titleMissing = true);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(tournamentRepositoryProvider)
          .postAnnouncement(widget.tournamentId, title: title, body: _body.text.orNull);
      navigator.pop(true);
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.announcementPosted)));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.postAnnouncement),
          const SizedBox(height: 4),
          Text(AppStrings.announcementHint, style: TextStyle(color: context.palette.inkSoft)),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              label: const RequiredLabel(AppStrings.announcementTitle),
              errorText: _titleMissing ? AppStrings.announcementTitleNeeded : null,
            ),
            onChanged: (_) {
              if (_titleMissing) setState(() => _titleMissing = false);
            },
          ),
          TextField(
            controller: _body,
            maxLength: 2000,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: AppStrings.announcementBody, alignLabelWithHint: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FormError(_error!),
          ],
          const SizedBox(height: 16),
          PrimaryButton(label: AppStrings.post, isLoading: _saving, onPressed: _post),
        ],
      ),
    );
  }
}

/// Adds a rules document: a PDF, a photo, or a link. True once added.
Future<bool?> showDocumentSheet(BuildContext context, {required String tournamentId}) =>
    _sheet(context, _DocumentSheet(tournamentId: tournamentId));

class _DocumentSheet extends ConsumerStatefulWidget {
  final String tournamentId;

  const _DocumentSheet({required this.tournamentId});

  @override
  ConsumerState<_DocumentSheet> createState() => _DocumentSheetState();
}

class _DocumentSheetState extends ConsumerState<_DocumentSheet> {
  final _title = TextEditingController();
  final _link = TextEditingController();
  String _type = DocumentType.pdf;
  Uint8List? _file;
  String? _fileName;
  bool _saving = false;
  bool _titleMissing = false;
  bool _sourceMissing = false; // no file chosen, or no https:// link
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    if (_type == DocumentType.image) {
      final photo = await pickPhoto(context);
      if (photo != null) {
        setState(() {
          _sourceMissing = false;
          _file = photo;
          _fileName = AppStrings.photoChosen;
        });
      }
      return;
    }
    try {
      final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (file == null) return;
      if ((await file.length() ?? 0) > 10 * 1024 * 1024) {
        setState(() => _error = AppStrings.fileTooBig);
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _sourceMissing = false;
        _file = bytes;
        _fileName = file.name;
        _error = null;
        if (_title.text.trim().isEmpty) _title.text = file.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      });
    } catch (e) {
      setState(() => _error = ErrorMessages.from(e));
    }
  }

  Future<void> _save() async {
    final title = _title.text.orNull;
    final link = _link.text.trim();
    final sourceMissing = _type == DocumentType.link ? !link.startsWith('https://') : _file == null;
    if (title == null || sourceMissing) {
      setState(() {
        _titleMissing = title == null;
        _sourceMissing = sourceMissing;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(tournamentRepositoryProvider);
    final navigator = Navigator.of(context);
    try {
      final file = _file;
      final url = _type == DocumentType.link
          ? link
          : await repo.uploadFile(
              file!,
              extension: _type == DocumentType.pdf ? 'pdf' : 'jpg',
              contentType: _type == DocumentType.pdf ? 'application/pdf' : 'image/jpeg',
            );
      await repo.addDocument(widget.tournamentId, title: title, url: url, fileType: _type);
      navigator.pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.addDocument),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                  value: DocumentType.pdf, label: Text(AppStrings.pdf), icon: Icon(Icons.picture_as_pdf_outlined)),
              ButtonSegment(value: DocumentType.image, label: Text(AppStrings.photo), icon: Icon(Icons.image_outlined)),
              ButtonSegment(value: DocumentType.link, label: Text(AppStrings.link), icon: Icon(Icons.link_rounded)),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _file = null;
              _fileName = null;
              _sourceMissing = false;
            }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              label: const RequiredLabel(AppStrings.documentTitle),
              hintText: AppStrings.documentTitleHint,
              errorText: _titleMissing ? AppStrings.documentTitleNeeded : null,
            ),
            onChanged: (_) {
              if (_titleMissing) setState(() => _titleMissing = false);
            },
          ),
          if (_type == DocumentType.link)
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                label: const RequiredLabel(AppStrings.link),
                hintText: 'https://',
                errorText: _sourceMissing ? AppStrings.linkNeeded : null,
              ),
              onChanged: (_) {
                if (_sourceMissing) setState(() => _sourceMissing = false);
              },
            )
          else ...[
            OutlinedButton.icon(
              icon: Icon(_type == DocumentType.pdf ? Icons.upload_file_rounded : Icons.add_a_photo_outlined),
              label: _fileName != null
                  ? Text(_fileName!)
                  : RequiredLabel(_type == DocumentType.pdf ? AppStrings.choosePdf : AppStrings.choosePhoto),
              onPressed: _pick,
            ),
            if (_sourceMissing && _file == null) const InlineError(AppStrings.chooseFileFirst),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            FormError(_error!),
          ],
          const SizedBox(height: 16),
          PrimaryButton(label: AppStrings.addDocument, isLoading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}

/// Fixtures, tables or the full report as a PDF, or everything as an Excel
/// workbook, to the share sheet.
Future<void> showExportSheet(BuildContext context, {required TournamentPage page}) => showAppSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ExportSheet(page: page),
    );

class _ExportSheet extends ConsumerStatefulWidget {
  final TournamentPage page;

  const _ExportSheet({required this.page});

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  String? _making; // which one is being made

  Future<void> _export(String what, Future<Uint8List> Function() make,
      {required String extension, required String mime}) async {
    setState(() => _making = what);
    final messenger = ScaffoldMessenger.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    try {
      final bytes = await make();
      final name = widget.page.tournament.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim().replaceAll(' ', '_');
      await ref.read(fileSharerProvider).share(bytes,
          fileName: '${name.isEmpty ? 'tournament' : name}_${what.toLowerCase().replaceAll(' ', '_')}.$extension',
          mimeType: mime,
          origin: origin);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(ErrorMessages.from(e))));
    } finally {
      if (mounted) setState(() => _making = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    Widget option(IconData icon, String title, String hint, VoidCallback onTap) => ListTile(
          leading: IconTile(icon: icon),
          title: Text(title),
          subtitle: Text(hint),
          trailing: _making == title
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : null,
          onTap: _making == null ? onTap : null,
        );
    const pdf = 'application/pdf';
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: SheetTitle(AppStrings.export)),
            option(
                Icons.event_note_outlined,
                AppStrings.fixtures,
                AppStrings.exportFixturesHint,
                () => _export(AppStrings.fixtures, () => TournamentExport.fixturesPdf(page),
                    extension: 'pdf', mime: pdf)),
            option(Icons.table_chart_outlined, AppStrings.tables, AppStrings.exportTablesHint,
                () => _export(AppStrings.tables, () => TournamentExport.tablesPdf(page), extension: 'pdf', mime: pdf)),
            option(
                Icons.description_outlined,
                AppStrings.tournamentReport,
                AppStrings.exportReportHint,
                () => _export(AppStrings.tournamentReport, () => TournamentExport.reportPdf(page),
                    extension: 'pdf', mime: pdf)),
            option(
                Icons.grid_on_rounded,
                AppStrings.excelWorkbook,
                AppStrings.exportExcelHint,
                () => _export(AppStrings.excelWorkbook, () async => TournamentExport.workbook(page),
                    extension: 'xlsx', mime: XlsxWriter.mimeType)),
          ],
        ),
      ),
    );
  }
}

/// The next season's days and name. Returns the new season's ID.
Future<String?> showNextSeasonSheet(BuildContext context, {required Tournament tournament}) =>
    _sheet(context, _NextSeasonSheet(tournament: tournament));

class _NextSeasonSheet extends ConsumerStatefulWidget {
  final Tournament tournament;

  const _NextSeasonSheet({required this.tournament});

  @override
  ConsumerState<_NextSeasonSheet> createState() => _NextSeasonSheetState();
}

class _NextSeasonSheetState extends ConsumerState<_NextSeasonSheet> {
  // A year on, on the same weekdays.
  late DateTime _first = widget.tournament.startsOn.add(const Duration(days: 364));
  late DateTime _last = widget.tournament.endsOn.add(const Duration(days: 364));
  late final _season = TextEditingController(text: '${_first.year}');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _season.dispose();
    super.dispose();
  }

  Future<void> _pick(bool first) async {
    final d = await showDatePicker(
      context: context,
      initialDate: first ? _first : _last,
      firstDate: BhutanTime.today(),
      lastDate: BhutanTime.today().add(const Duration(days: 1000)),
    );
    if (d == null) return;
    final day = DateTime.utc(d.year, d.month, d.day);
    setState(() {
      if (first) {
        final length = _last.difference(_first);
        _first = day;
        _last = day.add(length);
      } else {
        _last = day.isBefore(_first) ? _first : day;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final id = await ref
          .read(tournamentRepositoryProvider)
          .startNextSeason(widget.tournament.id, firstDay: _first, lastDay: _last, season: _season.text.orNull);
      navigator.pop(id);
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetTitle(AppStrings.nextSeason),
          const SizedBox(height: 4),
          Text(AppStrings.nextSeasonExplained, style: TextStyle(color: context.palette.inkSoft)),
          const SizedBox(height: 16),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_outlined),
                  title: const Text(AppStrings.firstDay),
                  subtitle: Text(AppStrings.dayLabel(_first), style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _pick(true),
                ),
                ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text(AppStrings.lastDay),
                  subtitle: Text(AppStrings.dayLabel(_last), style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => _pick(false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _season,
            maxLength: 20,
            decoration: const InputDecoration(labelText: AppStrings.seasonName),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            FormError(_error!),
          ],
          const SizedBox(height: 12),
          PrimaryButton(label: AppStrings.startNextSeason, isLoading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
