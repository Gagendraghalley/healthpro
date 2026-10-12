import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/sharing/xlsx_writer.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/price_utils.dart';
import '../../../shared/models/tournament_match.dart';
import '../../grounds/data/income_pdf.dart';
import '../logic/standings.dart';
import '../logic/tournament_stats.dart';
import '../providers/tournament_page.dart';

/// A tournament's fixtures, tables and report, as PDFs (to print or send)
/// and an Excel workbook (to work on), from its manager's Export. The rows
/// are the same in both; the PDFs are in the app's own font, like income
/// reports (IncomePdf).
class TournamentExport {
  static final _ink = PdfColor.fromInt(AppColors.ink.toARGB32());
  static final _muted = PdfColor.fromInt(AppColors.muted.toARGB32());
  static final _line = PdfColor.fromInt(AppColors.line.toARGB32());
  static final _peach = PdfColor.fromInt(AppColors.peach.toARGB32());

  // The rows, shared by the PDFs and the workbook.

  static const fixtureHeaders = [
    AppStrings.matchShort,
    AppStrings.day,
    AppStrings.kickOff,
    AppStrings.ground,
    AppStrings.roundLabel,
    AppStrings.home,
    AppStrings.score,
    AppStrings.away,
  ];

  static List<List<String>> fixtureRows(TournamentPage page) => [
        for (final m in page.matches)
          [
            '${m.number}',
            m.startsAt == null ? AppStrings.timeToBeConfirmed : AppStrings.dayLabel(BhutanTime.dayOf(m.startsAt!)),
            m.startsAt == null ? '' : AppStrings.clockTime(m.startsAt!),
            page.tournament.pitch(m.groundId)?.groundName ?? '',
            page.stageLabel(m),
            page.sideLabel(m, home: true),
            _score(m),
            page.sideLabel(m, home: false),
          ],
      ];

  static String _score(TournamentMatch m) => !m.isCompleted
      ? (m.isPostponed ? AppStrings.postponed : '')
      : [
          '${m.homeScore}–${m.awayScore}',
          if (m.wentToPenalties) '(${m.homePenalties}–${m.awayPenalties} ${AppStrings.pensShort})',
          if (m.extraTime && !m.wentToPenalties) AppStrings.aetShort,
        ].join(' ');

  static const tableHeaders = [
    AppStrings.positionShort,
    AppStrings.teamLabel,
    'P',
    'W',
    'D',
    'L',
    'GF',
    'GA',
    'GD',
    AppStrings.pointsHeading,
  ];

  /// Each table with its title: the groups', or the league's.
  static List<(String, List<StandingRow>)> tables(TournamentPage page) => [
        if (page.tournament.hasGroups)
          for (final g in page.groups)
            if (g.teamIds.isNotEmpty) (AppStrings.groupName(g.name), page.groupTable(g)),
        if (!page.tournament.hasGroups && page.matches.any((m) => m.stage == 'league'))
          (AppStrings.leagueTable, page.leagueTable),
      ];

  static List<List<Object>> tableRows(TournamentPage page, List<StandingRow> rows) => [
        for (final (i, r) in rows.indexed)
          [
            i + 1,
            r.tied ? '${page.teamName(r.teamId)} *' : page.teamName(r.teamId),
            r.played,
            r.won,
            r.drawn,
            r.lost,
            r.goalsFor,
            r.goalsAgainst,
            r.goalDifference,
            r.points,
          ],
      ];

  static const teamHeaders = [
    AppStrings.teamLabel,
    AppStrings.statusLabel,
    AppStrings.captain,
    AppStrings.phone,
    AppStrings.email,
    AppStrings.playersHeading,
    AppStrings.feeDue,
    AppStrings.feePaid,
    AppStrings.feeOwed,
  ];

  static List<List<Object?>> teamRows(TournamentPage page) => [
        for (final t in [...page.teams]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())))
          [
            t.name,
            AppStrings.teamStatusLabel(t.status, awaitsPayment: t.awaitsPayment(page.tournament)),
            t.captainName,
            t.captainPhone,
            t.captainEmail,
            t.players.length,
            t.feeDueNu,
            t.paidNu,
            t.owedNu,
          ],
      ];

  static const scorerHeaders = [AppStrings.player, AppStrings.teamLabel, AppStrings.goals];

  static List<List<Object>> scorerRows(TournamentPage page) => [
        for (final s in TournamentStats.topScorers(page.matches)) [s.playerName, page.teamName(s.teamId), s.goals],
      ];

  static const cardHeaders = [AppStrings.player, AppStrings.teamLabel, AppStrings.yellowCards, AppStrings.redCards];

  static List<List<Object>> cardRows(TournamentPage page) => [
        for (final c in TournamentStats.playerCards(page.matches)) [c.playerName, page.teamName(c.teamId), c.yellows, c.reds],
      ];

  // The files.

  /// Fixtures, tables, teams, scorers and cards, a sheet each.
  static Uint8List workbook(TournamentPage page) => XlsxWriter.build([
        XlsxSheet(name: AppStrings.fixtures, headers: fixtureHeaders, rows: fixtureRows(page)),
        for (final (title, rows) in tables(page))
          XlsxSheet(name: title, headers: tableHeaders, rows: tableRows(page, rows)),
        if (page.canManage) XlsxSheet(name: AppStrings.teams, headers: teamHeaders, rows: teamRows(page)),
        XlsxSheet(name: AppStrings.topScorers, headers: scorerHeaders, rows: scorerRows(page)),
        XlsxSheet(name: AppStrings.cardsLabel, headers: cardHeaders, rows: cardRows(page)),
      ]);

  static Future<Uint8List> fixturesPdf(TournamentPage page, {DateTime? now}) => _pdf(
        page,
        AppStrings.fixtures,
        now: now,
        build: () => [
          if (page.matches.isEmpty)
            pw.Text(AppStrings.noFixturesYet, style: pw.TextStyle(color: _muted))
          else
            _table(fixtureHeaders, fixtureRows(page), flex: const {5: 2, 7: 2}),
        ],
      );

  static Future<Uint8List> tablesPdf(TournamentPage page, {DateTime? now}) => _pdf(
        page,
        AppStrings.tables,
        now: now,
        build: () => [
          for (final (title, rows) in tables(page)) ...[
            _heading(title),
            _table(tableHeaders, [for (final r in tableRows(page, rows)) r.map((v) => '$v').toList()], flex: const {1: 4}),
            pw.SizedBox(height: 16),
          ],
          if (tables(page).isEmpty) pw.Text(AppStrings.noTablesYet, style: pw.TextStyle(color: _muted)),
        ],
      );

  /// Everything: winners, tables, results, scorers, cards and, for the
  /// manager, the teams and what they paid.
  static Future<Uint8List> reportPdf(TournamentPage page, {DateTime? now}) => _pdf(
        page,
        AppStrings.tournamentReport,
        now: now,
        build: () {
          final scorers = scorerRows(page);
          final cards = cardRows(page);
          return [
            if (page.awards.isNotEmpty) ...[
              _heading(AppStrings.winners),
              _table(
                const [AppStrings.awardHeading, AppStrings.winnerHeading],
                [
                  for (final a in page.awards)
                    [
                      AppStrings.awardLabel(a.kind, title: a.title),
                      AppStrings.awardWinner(
                          team: a.teamId == null ? null : page.teamName(a.teamId), player: a.playerName, note: a.note),
                    ],
                ],
                flex: const {1: 2},
              ),
              pw.SizedBox(height: 16),
            ],
            for (final (title, rows) in tables(page)) ...[
              _heading(title),
              _table(tableHeaders, [for (final r in tableRows(page, rows)) r.map((v) => '$v').toList()], flex: const {1: 4}),
              pw.SizedBox(height: 16),
            ],
            if (page.matches.isNotEmpty) ...[
              _heading(AppStrings.fixturesAndResults),
              _table(fixtureHeaders, fixtureRows(page), flex: const {5: 2, 7: 2}),
              pw.SizedBox(height: 16),
            ],
            if (scorers.isNotEmpty) ...[
              _heading(AppStrings.topScorers),
              _table(scorerHeaders, [for (final r in scorers) r.map((v) => '$v').toList()], flex: const {0: 2, 1: 2}),
              pw.SizedBox(height: 16),
            ],
            if (cards.isNotEmpty) ...[
              _heading(AppStrings.cardsLabel),
              _table(cardHeaders, [for (final r in cards) r.map((v) => '$v').toList()], flex: const {0: 2, 1: 2}),
              pw.SizedBox(height: 16),
            ],
            if (page.canManage && page.teams.isNotEmpty) ...[
              _heading(AppStrings.teamsAndPayments),
              _table(
                const [AppStrings.teamLabel, AppStrings.statusLabel, AppStrings.captain, AppStrings.feeDue, AppStrings.feePaid],
                [
                  for (final r in teamRows(page))
                    [
                      '${r[0]}',
                      '${r[1]}',
                      [r[2], r[3]].where((v) => v != null && '$v'.isNotEmpty).join(' · '),
                      PriceUtils.nu(r[6] as int),
                      PriceUtils.nu(r[7] as int),
                    ],
                ],
                flex: const {0: 2, 2: 2},
              ),
            ],
          ];
        },
      );

  static Future<Uint8List> _pdf(
    TournamentPage page,
    String what, {
    required List<pw.Widget> Function() build,
    DateTime? now,
  }) async {
    final t = page.tournament;
    final doc = pw.Document(
      title: '${t.name} $what',
      author: AppStrings.appName,
      creator: AppStrings.appName,
      theme: await IncomePdf.preloadFonts(),
    );
    final small = pw.TextStyle(color: _muted, fontSize: 9);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (context) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(AppStrings.reportMadeOn(BhutanTime.today(now: now)), style: small),
            pw.Text(AppStrings.pageOf(context.pageNumber, context.pagesCount), style: small),
          ],
        ),
      ),
      build: (context) => [
        pw.Text(t.name, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.SizedBox(height: 2),
        pw.Text(
          [what, AppStrings.tournamentDates(t.startsOn, t.endsOn), t.venueName].where((s) => s.isNotEmpty).join(' · '),
          style: pw.TextStyle(fontSize: 12, color: _muted),
        ),
        pw.SizedBox(height: 18),
        ...build(),
      ],
    ));
    return doc.save();
  }

  static pw.Widget _heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text(text, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _ink)),
      );

  /// A table with a peach heading row repeated on each page; [flex] gives
  /// some columns more room.
  static pw.Widget _table(List<String> headers, List<List<String>> rows, {Map<int, int> flex = const {}}) {
    pw.Widget cell(String text, {bool bold = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
          child: pw.Text(text, style: pw.TextStyle(fontSize: 9, color: _ink, fontWeight: bold ? pw.FontWeight.bold : null)),
        );
    return pw.Table(
      columnWidths: {for (final MapEntry(:key, :value) in flex.entries) key: pw.FlexColumnWidth(value.toDouble())},
      defaultColumnWidth: const pw.FlexColumnWidth(),
      border: pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _peach),
          repeat: true,
          children: [for (final h in headers) cell(h, bold: true)],
        ),
        for (final row in rows) pw.TableRow(children: [for (final text in row) cell(text)]),
      ],
    );
  }
}
