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

class _Shifts extends ConsumerWidget {
  final VenueAccess access;

  const _Shifts({required this.access});

  String get _id => access.venue.id;

  Future<void> _close(BuildContext context, WidgetRef ref, SalesShift shift) async {
    final sales = await ref.read(shiftSalesProvider(shift.id).future);
    if (context.mounted) await closeShift(context, ref, shift, sales);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            final brand = context.brand;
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
                        OutlinedButton.icon(
                          onPressed: () => showDrawerPins(context, _id),
                          style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.pin_outlined, size: 18),
                          label: const Text('Drawer PINs'),
                        ),
                      if (counter && mine?.valueOrNull == null && !(mine?.isLoading ?? false))
                        FilledButton.icon(
                          onPressed: () => openShift(context, ref, _id),
                          style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.lock_open_rounded, size: 18),
                          label: const Text('Open my cash drawer'),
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
                  PosPanel(
                    child: closed.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: EmptyNote(icon: Icons.point_of_sale_rounded, art: Art3D.moneyBag, message: 'No closed cash drawers yet.'),
                          )
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const _ClosedHeader(),
                            for (final (i, s) in closed.indexed) ...[
                              if (i > 0) Divider(height: 1, color: brand.glassBorder),
                              _ClosedRow(shift: s),
                            ],
                          ]),
                  ),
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
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              style: TextStyle(
                  fontSize: strong ? 22 : 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: strong ? PosDisplay.strong(context) : ink.heading,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ),
      ]);
      const pad = EdgeInsets.fromLTRB(14, 12, 14, 12);
      return Expanded(
        child: strong
            ? PosDisplay(radius: 14, padding: pad, child: text)
            : Container(
                padding: pad,
                decoration: BoxDecoration(color: ink.tint, borderRadius: BorderRadius.circular(14), border: Border.all(color: brand.glassBorder)),
                child: text,
              ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: brand.glassBorder),
        boxShadow: ink.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const LiveDot(),
            const SizedBox(width: 12),
            PersonAvatar(name: shift.openerName ?? 'Staff', radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shift.openerName ?? 'Staff', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink.heading)),
                Text('Open since ${formatMoment(shift.openedAt)}', style: TextStyle(fontSize: 12.5, color: brand.muted)),
              ]),
            ),
            StatusChip(label: 'Open', color: brand.success, icon: Icons.lock_open_rounded),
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
          if (onClose != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onClose,
              style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
              icon: const Icon(Icons.lock_outline_rounded, size: 18),
              label: const Text('Close cash drawer'),
            ),
          ],
        ],
      ),
    );
  }
}

/// The widths of the closed cash drawers' columns.
abstract final class _Columns {
  static const wideFrom = 720.0;
  static const opened = 150.0;
  static const closed = 96.0;
  static const money = 104.0;
  static const result = 156.0;
}

/// The column names over the closed cash drawers, when there's room for a table.
class _ClosedHeader extends StatelessWidget {
  const _ClosedHeader();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < _Columns.wideFrom) return const SizedBox.shrink();
        return const Padding(
          padding: EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Row(children: [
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

/// A closed cash drawer: who, when, the cash expected and counted, whether it
/// matched, and its note.
class _ClosedRow extends StatelessWidget {
  final SalesShift shift;

  const _ClosedRow({required this.shift});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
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
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: who),
              SizedBox(width: _Columns.opened, child: Text(formatMoment(shift.openedAt), style: TextStyle(color: brand.muted, fontFeatures: figures))),
              SizedBox(width: _Columns.closed, child: Text(formatTime(shift.closedAt!), style: TextStyle(color: brand.muted, fontFeatures: figures))),
              SizedBox(width: _Columns.money, child: money(shift.expectedCash)),
              SizedBox(width: _Columns.money, child: money(shift.countedCash)),
              SizedBox(width: _Columns.result, child: Align(alignment: Alignment.centerRight, child: CashResultChip(shift.difference ?? 0))),
            ]),
            if (note != null) note,
          ]),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: who), const SizedBox(width: 8), CashResultChip(shift.difference ?? 0)]),
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 42),
            child: Text(
              '${formatMoment(shift.openedAt)} to ${formatTime(shift.closedAt!)} · expected ${formatNu(shift.expectedCash ?? 0)}, '
              'counted ${formatNu(shift.countedCash ?? 0)}',
              style: TextStyle(fontSize: 12.5, color: brand.muted, fontFeatures: figures),
            ),
          ),
          if (note != null) note,
        ]),
      );
    });
  }
}
