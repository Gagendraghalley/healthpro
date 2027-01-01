import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

part 'shifts_details.dart';

/// Cash drawers of the last 90 days (at the counter, only the person's own),
/// as a POS reports them: open, closed, short and over in tiles; the open
/// ones lit, to close with the cash counted; the closed ones as a table with
/// the cash expected and counted. The owner and managers close a drawer
/// someone left open.
class ShiftsScreen extends StatelessWidget {
  final String venueId;

  const ShiftsScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Cash drawer',
        builder: (context, access) => _Shifts(access: access),
      );
}

/// The closed cash drawers by how the count came out.
enum _Result {
  all('All'),
  matched('Matched'),
  short('Short'),
  over('Over');

  const _Result(this.label);
  final String label;

  bool has(SalesShift s) => switch (this) {
        all => true,
        matched => (s.difference ?? 0) == 0,
        short => (s.difference ?? 0) < 0,
        over => (s.difference ?? 0) > 0,
      };
}

class _Shifts extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _Shifts({required this.access});

  @override
  ConsumerState<_Shifts> createState() => _ShiftsState();
}

class _ShiftsState extends ConsumerState<_Shifts> {
  final _search = TextEditingController();
  _Result _result = _Result.all;

  VenueAccess get access => widget.access;
  String get _id => access.venue.id;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _close(BuildContext context, WidgetRef ref, SalesShift shift) async {
    final sales = await ref.read(shiftSalesProvider(shift.id).future);
    if (context.mounted) await closeShift(context, ref, shift, sales);
  }

  bool _matches(SalesShift s) {
    final q = _search.text.trim().toLowerCase();
    return q.isEmpty || [s.openerName, s.closerName, s.note].any((t) => (t ?? '').toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final manage = access.can(SalesPermission.manage);
    final counter = access.can(SalesPermission.counter);
    final mine = counter ? ref.watch(myOpenShiftProvider(_id)) : null;
    return AppPage(
      title: 'Cash drawer',
      body: RefreshIndicator(
        onRefresh: () async {
          refreshSales(ref, _id);
          await ref.read(salesShiftsProvider(_id).future);
        },
        child: AsyncValueView<List<SalesShift>>(
          value: ref.watch(salesShiftsProvider(_id)),
          onRetry: () => ref.invalidate(salesShiftsProvider(_id)),
          data: (shifts) {
            final open = shifts.where((s) => s.isOpen).toList();
            final closed = shifts.where((s) => !s.isOpen).toList();
            final short = closed.where((s) => (s.difference ?? 0) < 0).toList();
            final over = closed.where((s) => (s.difference ?? 0) > 0).toList();
            final found = closed.where(_matches).toList();
            final shown = found.where(_result.has).toList();
            // By month, in the order they come (the latest first).
            final months = <DateTime, List<SalesShift>>{};
            for (final s in shown) {
              final at = BhutanTime.toBhutan(s.openedAt);
              (months[DateTime(at.year, at.month)] ??= []).add(s);
            }
            final searched = _search.text.trim().isNotEmpty;
            final line = Divider(height: 1, thickness: 1, color: context.brand.glassBorder);
            final me = ref.watch(currentUserIdProvider);
            // Each number is a summary; a tap shows all that's behind it.
            void details(Widget dialog) => showAppDialog<void>(context: context, builder: (_) => dialog);
            return LayoutBuilder(
              builder: (context, c) => ListView(
                padding: pagePadding(context, top: 16, bottom: 40),
                children: [
                  PageActions(
                    text: manage
                        ? 'Every cash drawer at ${access.venue.name}, the last 90 days.'
                        : 'Your cash drawers at ${access.venue.name}, the last 90 days.',
                    stretch: false,
                    children: [
                      // Only the owner sets who may open and close a drawer.
                      if (access.role == VenueRole.owner)
                        ButtonShortcut(
                          'D',
                          label: 'Drawer PINs',
                          child: OutlinedButton.icon(
                            onPressed: () => showDrawerPins(context, _id),
                            style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                            icon: const Icon(Icons.pin_outlined, size: 18),
                            label: ShortcutLabel('Drawer PINs', 'D'),
                          ),
                        ),
                      if (counter && mine?.valueOrNull == null && !(mine?.isLoading ?? false))
                        ButtonShortcut(
                          'O',
                          label: 'Open my cash drawer',
                          child: FilledButton.icon(
                            onPressed: () => openShift(context, ref, _id),
                            style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                            icon: const Icon(Icons.lock_open_rounded, size: 18),
                            label: ShortcutLabel('Open my cash drawer', 'O'),
                          ),
                        ),
                    ],
                  ),
                  ConsoleCells(
                    columns: c.maxWidth >= 900 ? 4 : 2,
                    spacing: 12,
                    children: [
                      PosStat(
                        icon: Icons.lock_open_rounded,
                        label: 'Open now',
                        value: '${open.length}',
                        note: open.isEmpty ? 'None open' : 'At the counter',
                        onTap: () => details(_OpenNowDetails(open: open)),
                      ),
                      PosStat(
                        icon: Icons.lock_outline_rounded,
                        label: 'Closed',
                        value: '${closed.length}',
                        note: 'The last 90 days',
                        onTap: () => details(_ClosedDetails(closed: closed)),
                      ),
                      PosStat(
                        icon: Icons.error_outline_rounded,
                        label: 'Short',
                        value: formatNu(short.fold<int>(0, (n, s) => n - s.difference!)),
                        note: short.isEmpty ? 'Every count matched or over' : '${short.length} cash ${short.length == 1 ? 'drawer' : 'drawers'}',
                        onTap: () => details(_DifferenceDetails(drawers: short, short: true)),
                      ),
                      PosStat(
                        icon: Icons.add_circle_outline_rounded,
                        label: 'Over',
                        value: formatNu(over.fold<int>(0, (n, s) => n + s.difference!)),
                        note: over.isEmpty ? 'None over' : '${over.length} cash ${over.length == 1 ? 'drawer' : 'drawers'}',
                        onTap: () => details(_DifferenceDetails(drawers: over, short: false)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  if (open.isNotEmpty) ...[
                    PosGroupHeader(title: 'Open now', count: open.length),
                    for (final s in open)
                      _OpenDrawer(shift: s, onClose: manage || s.openedBy == me ? () => _close(context, ref, s) : null),
                    const SizedBox(height: 10),
                  ],
                  PosGroupHeader(title: 'Closed', count: closed.length),
                  if (closed.isEmpty)
                    const PosPanel(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: EmptyNote(icon: Icons.point_of_sale_rounded, art: Art3D.moneyBag, message: 'No closed cash drawers yet.'),
                      ),
                    )
                  else ...[
                    PosFinder(
                      search: _search,
                      hint: manage ? 'Person or note' : 'Find by note',
                      onSearch: () => setState(() {}),
                      tabs: [
                        for (final v in _Result.values)
                          PosCategoryTab(label: v.label, count: found.where(v.has).length, selected: _result == v, onTap: () => setState(() => _result = v)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (shown.isEmpty)
                      EmptyState(
                        icon: searched ? Icons.search_off_rounded : Icons.point_of_sale_rounded,
                        title: searched ? 'No cash drawer found' : 'None here',
                        message: searched
                            ? 'No closed cash drawer matches "${_search.text.trim()}".'
                            : switch (_result) {
                                _Result.short => 'No count came out short in the last 90 days.',
                                _Result.over => 'No count came out over in the last 90 days.',
                                _ => 'No count matched exactly in the last 90 days.',
                              },
                        actionLabel: searched ? 'Clear the search' : null,
                        onAction: searched ? () => setState(_search.clear) : null,
                      )
                    else
                      PosPanel(
                        padding: EdgeInsets.zero,
                        child: PinnedHeader(
                          header: const _ClosedHeader(),
                          child: PagedList(
                            key: ValueKey(_result),
                            items: [for (final m in months.entries) for (final s in m.value) (m.key, s)].indexed.toList(),
                            builder: (context, page) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              for (final (n, (i, (month, s))) in page.indexed) ...[
                                if (n == 0 || page[n - 1].$2.$1 != month) ...[
                                  if (n > 0) line,
                                  _MonthBand(month: month, drawers: months[month]!),
                                ],
                                line,
                                _ClosedRow(serial: i + 1, shift: s),
                              ],
                              line,
                            ]),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// An open cash drawer, lit like the counter's: who, since when, what it
/// started with, its sales and the cash it should hold; and closing it.
class _OpenDrawer extends ConsumerWidget {
  final SalesShift shift;
  final VoidCallback? onClose;

  const _OpenDrawer({required this.shift, this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    // Its drawer, from its sales so far.
    final sales = ref.watch(shiftSalesProvider(shift.id)).valueOrNull;
    // The cash it should hold shows on the till's display; the rest on white.
    Widget figure(String label, String value, {bool strong = false}) {
      final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: strong ? PosDisplay.soft(context) : brand.muted)),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: strong ? PosDisplay.strong(context) : ink.heading,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]);
      const pad = EdgeInsets.fromLTRB(14, 10, 14, 10);
      return Expanded(
        child: strong
            ? PosDisplay(radius: 12, padding: pad, child: text)
            : Container(
                padding: pad,
                decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(12), border: Border.all(color: brand.glassBorder)),
                child: text,
              ),
      );
    }
    final close = onClose == null
        ? null
        : OutlinedButton.icon(
            onPressed: onClose,
            style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: const Text('Close cash drawer'),
          );
    final card = LayoutBuilder(builder: (context, c) {
      // Closing it sits beside the name; under the figures on a phone.
      final wide = c.maxWidth >= 560;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            PersonAvatar(name: shift.openerName ?? 'Staff', radius: 19),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shift.openerName ?? 'Staff',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink.heading)),
                const SizedBox(height: 2),
                Row(children: [
                  const SizedBox(width: 3),
                  const LiveDot(size: 7),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('Open since ${formatMoment(shift.openedAt)}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
                  ),
                ]),
              ]),
            ),
            if (wide && close != null) ...[const SizedBox(width: 12), close],
          ]),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, c) {
            final started = figure('Started with', formatNu(shift.openingCash));
            final count = figure('Sales', sales == null ? '…' : '${summarizeSales(sales).count}');
            final drawer = figure('Should be in the drawer', sales == null ? '…' : formatNu(expectedCash(shift, sales)), strong: true);
            // On a phone the cash in the drawer gets a row of its own.
            if (c.maxWidth < 480) {
              return Column(children: [
                Row(children: [started, const SizedBox(width: 10), count]),
                const SizedBox(height: 10),
                Row(children: [drawer]),
              ]);
            }
            return Row(children: [started, const SizedBox(width: 10), count, const SizedBox(width: 10), drawer]);
          }),
          if (shift.note != null) ...[
            const SizedBox(height: 10),
            Text(shift.note!, style: TextStyle(color: ink.body, fontStyle: FontStyle.italic)),
          ],
          if (!wide && close != null) ...[const SizedBox(height: 12), close],
        ],
      );
    });
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PosPanel(padding: const EdgeInsets.all(16), child: card),
    );
  }
}

/// The widths of the closed cash drawers' columns.
abstract final class _Columns {
  static const wideFrom = 920.0;
  static const opened = 144.0;
  static const closed = 136.0;
  static const money = 100.0;
  static const result = 152.0;
}

/// The column names over the closed cash drawers, when there's room for a table.
class _ClosedHeader extends StatelessWidget {
  const _ClosedHeader();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < _Columns.wideFrom) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.fromLTRB(SerialHeading.inset, 13, 18, 13),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.brand.glassBorder))),
          child: const Row(children: [
            SizedBox(width: SerialHeading.width, child: SerialHeading()),
            SizedBox(width: PosTable.serialWidth - SerialHeading.inset - SerialHeading.width),
            Expanded(child: PosColumnName('Who')),
            SizedBox(width: _Columns.opened, child: PosColumnName('Opened')),
            SizedBox(width: _Columns.closed, child: PosColumnName('Closed')),
            SizedBox(width: _Columns.money, child: PosColumnName('Expected', align: TextAlign.right)),
            SizedBox(width: _Columns.money, child: PosColumnName('Counted', align: TextAlign.right)),
            SizedBox(width: _Columns.result, child: PosColumnName('Result', align: TextAlign.right)),
          ]),
        );
      });
}

/// A month in the closed cash drawers: its name, how many, and how their
/// counts came out together.
class _MonthBand extends StatelessWidget {
  final DateTime month;
  final List<SalesShift> drawers;

  const _MonthBand({required this.month, required this.drawers});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final short = drawers.fold<int>(0, (n, s) => (s.difference ?? 0) < 0 ? n - s.difference! : n);
    final over = drawers.fold<int>(0, (n, s) => (s.difference ?? 0) > 0 ? n + s.difference! : n);
    final result = [if (short > 0) '${formatNu(short)} short', if (over > 0) '${formatNu(over)} over'];
    return ColoredBox(
      color: ink.tint,
      child: LayoutBuilder(builder: (context, c) {
        final side = c.maxWidth >= _Columns.wideFrom ? 18.0 : 14.0;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: side, vertical: 10),
          child: Row(children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: formatMonth(month), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink.heading)),
                  TextSpan(
                      text: '   ${drawers.length} ${drawers.length == 1 ? 'drawer' : 'drawers'}', style: TextStyle(fontSize: 12.5, color: brand.muted)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.6),
              child: Text(result.isEmpty ? 'All matched' : result.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink.body, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        );
      }),
    );
  }
}

/// A closed cash drawer: who, when, the cash expected and counted, whether it
/// matched, and its note.
class _ClosedRow extends StatelessWidget {
  /// Its serial number, from 1.
  final int serial;
  final SalesShift shift;

  const _ClosedRow({required this.serial, required this.shift});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    // Its time only, unless it was closed on another day.
    final from = BhutanTime.toBhutan(shift.openedAt);
    final to = BhutanTime.toBhutan(shift.closedAt!);
    final sameDay = from.year == to.year && from.month == to.month && from.day == to.day;
    final closedAt = sameDay ? formatTime(shift.closedAt!) : formatMoment(shift.closedAt!);
    final closer = shift.closerName != null && shift.closerName != shift.openerName ? 'Closed by ${shift.closerName}' : null;
    final who = Row(children: [
      PersonAvatar(name: shift.openerName ?? 'Staff', radius: 16),
      const SizedBox(width: 10),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(shift.openerName ?? 'Staff', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading)),
          if (closer != null) Text(closer, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: brand.muted)),
        ]),
      ),
    ]);
    final note = shift.note == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 6, left: 42),
            child: Text(shift.note!, style: TextStyle(color: ink.body, fontStyle: FontStyle.italic, fontSize: 13)),
          );
    Text money(int? v) => Text(formatNu(v ?? 0), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: figures));
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= _Columns.wideFrom) {
        final row = Padding(
          padding: const EdgeInsets.fromLTRB(PosTable.serialWidth, 12, 18, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: who),
              SizedBox(width: _Columns.opened, child: Text(formatMoment(shift.openedAt), style: TextStyle(color: brand.muted, fontFeatures: figures))),
              SizedBox(width: _Columns.closed, child: Text(closedAt, style: TextStyle(color: brand.muted, fontFeatures: figures))),
              SizedBox(width: _Columns.money, child: money(shift.expectedCash)),
              SizedBox(width: _Columns.money, child: money(shift.countedCash)),
              SizedBox(width: _Columns.result, child: Align(alignment: Alignment.centerRight, child: CashResultChip(shift.difference ?? 0))),
            ]),
            if (note != null) note,
          ]),
        );
        return SerialRow(serial: serial, inTable: true, child: row);
      }
      final row = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: who), const SizedBox(width: 8), CashResultChip(shift.difference ?? 0)]),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 42),
            child: Text(
              '${formatMoment(shift.openedAt)} to $closedAt\n'
              'Expected ${formatNu(shift.expectedCash ?? 0)} · counted ${formatNu(shift.countedCash ?? 0)}',
              style: TextStyle(fontSize: 12.5, height: 1.45, color: brand.muted, fontFeatures: figures),
            ),
          ),
          if (note != null) note,
        ]),
      );
      return SerialRow(serial: serial, child: row);
    });
  }
}
