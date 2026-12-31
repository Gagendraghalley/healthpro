import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'app_dialog.dart';
import 'dashboard_kit.dart';
import 'feedback.dart';
import 'motion.dart';
import 'paging.dart';
import 'pinned_header.dart';
import 'pos_list.dart';

// A data table in the manner of Material UI's data grid: a header row whose
// columns sort when tapped (up, down, then as it came), rows that light up
// under the mouse and open on a tap, and a footer with rows per page and
// the page's range. Columns that don't fit the width step aside, narrowest
// screens first, so a phone still gets a table and never a sideways scroll.

/// One column of a [DataGrid].
class GridColumn<T> {
  /// Names the column for [DataGrid.shows].
  final String key;
  final String label;

  /// Its share of the width left by fixed columns; or a fixed [width].
  final int flex;
  final double? width;

  /// The table's width from which it shows; under it, it steps aside.
  final double showFrom;

  /// What sorting by it compares; not sortable without one.
  final Comparable<Object?> Function(T row)? sortBy;

  /// Its contents, at the end of the cell rather than the start.
  final bool alignEnd;

  final Widget Function(BuildContext context, T row) cell;

  const GridColumn({
    required this.key,
    required this.label,
    required this.cell,
    this.flex = 1,
    this.width,
    this.showFrom = 0,
    this.sortBy,
    this.alignEnd = false,
  });

  /// The column at a row's end, without a name: its buttons ([GridOpenButton] to
  /// open it). It never steps aside, so a row can always be opened.
  factory GridColumn.actions({required Widget Function(BuildContext context, T row) cell, double width = 56}) =>
      GridColumn(key: 'action', label: '', width: width, alignEnd: true, cell: cell);
}

/// What opens a row, at its end: its page, or its details. A quiet arrow, as
/// in every back-office list ([PosTable]).
class GridOpenButton extends StatelessWidget {
  final VoidCallback? onPressed;

  const GridOpenButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Open',
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.chevron_right_rounded, size: 20, color: context.brand.muted),
      );
}

/// A row's details when it has no page of its own (a trainer, a request):
/// what a card used to show, and its buttons, in the app's dialog over the
/// table, its [icon] in the header.
Future<void> showRowDetails(BuildContext context,
    {required String title, required WidgetBuilder builder, IconData icon = Icons.info_outline_rounded}) {
  return showAppDialog<void>(
    context: context,
    builder: (context) => AppDialog(
      icon: icon,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      width: 640,
      scrollable: true,
      contentPadding: const EdgeInsets.only(top: 12, bottom: 8),
      // The card's own ink, not a message's softer one.
      content: DefaultTextStyle(style: Theme.of(context).textTheme.bodyMedium!, child: Builder(builder: builder)),
    ),
  );
}

/// [rows] as a table of [columns], a page at a time.
class DataGrid<T> extends StatefulWidget {
  final List<GridColumn<T>> columns;
  final List<T> rows;
  final ValueChanged<T>? onRowTap;

  /// Read out for a row that opens.
  final String Function(T row)? rowLabel;

  /// The page sizes on offer; the first is the start.
  final List<int> pageSizes;

  /// What the footer counts: 'accounts', 'members'.
  final String noun;

  /// Rows shown faded: turned off, hidden.
  final bool Function(T row)? dimmed;

  const DataGrid({
    super.key,
    required this.columns,
    required this.rows,
    this.onRowTap,
    this.rowLabel,
    this.pageSizes = listPageSizes,
    this.noun = 'rows',
    this.dimmed,
  });

  /// Whether the grid around [context] is showing the column [key] (a cell
  /// can carry what a hidden column would have said).
  static bool shows(BuildContext context, String key) =>
      context.dependOnInheritedWidgetOfExactType<_GridScope>()?.shown.contains(key) ?? true;

  @override
  State<DataGrid<T>> createState() => _DataGridState<T>();
}

class _DataGridState<T> extends State<DataGrid<T>> {
  /// The column sorted by, and which way; null as the rows came.
  String? _sortKey;
  bool _ascending = true;
  int _page = 0;
  late int _pageSize = widget.pageSizes.first;

  @override
  void didUpdateWidget(DataGrid<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = pageAfterChange(_page, _pageSize, oldWidget.rows.length, widget.rows.length);
  }

  /// Up, then down, then as the rows came: as Material UI's grid does.
  void _sortBy(GridColumn<T> column) => setState(() {
        _page = 0;
        if (_sortKey != column.key) {
          _sortKey = column.key;
          _ascending = true;
        } else if (_ascending) {
          _ascending = false;
        } else {
          _sortKey = null;
        }
      });

  List<T> get _sorted {
    final column = widget.columns.where((c) => c.key == _sortKey && c.sortBy != null).firstOrNull;
    if (column == null) return widget.rows;
    final rows = widget.rows;
    final keys = [for (final r in rows) column.sortBy!(r)];
    // By position, so it's stable: rows that tie keep the order they came in.
    final order = List.generate(rows.length, (i) => i)
      ..sort((a, b) {
        final c = keys[a].compareTo(keys[b]);
        return c != 0 ? (_ascending ? c : -c) : a.compareTo(b);
      });
    return [for (final i in order) rows[i]];
  }

  @override
  Widget build(BuildContext context) {
    final line = Divider(height: 1, thickness: 1, color: context.brand.glassBorder);
    return StepIn(
      child: PosPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
        builder: (context, box) {
          final shown = [for (final c in widget.columns) if (box.maxWidth >= c.showFrom) c];
          final rows = _sorted;
          final total = rows.length;
          final page = rows.skip(_page * _pageSize).take(_pageSize).toList();
          final wide = box.maxWidth >= 480;
          return _GridScope(
            shown: {for (final c in shown) c.key},
            child: PinnedHeader(
              header: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Header<T>(columns: shown, wide: wide, sortKey: _sortKey, ascending: _ascending, onSort: _sortBy),
                line,
              ]),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // A new page or order cross-fades in.
                  AnimatedSwitcher(
                    duration: Motion.of(context, Motion.dropdown),
                    switchInCurve: Motion.ease,
                    switchOutCurve: Motion.easeIn,
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                    child: Column(
                      key: ValueKey('$_page-$_pageSize-$_sortKey-$_ascending'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, row) in page.indexed) ...[
                          if (i > 0) line,
                          _Row<T>(
                            columns: shown,
                            // Counts on across pages, in the order shown.
                            serial: _page * _pageSize + i + 1,
                            wide: wide,
                            row: row,
                            label: widget.rowLabel?.call(row),
                            dimmed: widget.dimmed?.call(row) ?? false,
                            onTap: widget.onRowTap == null ? null : () => widget.onRowTap!(row),
                          ),
                        ],
                      ],
                    ),
                  ),
                  line,
                  // A short list: just how many; no pages to turn.
                  if (total <= widget.pageSizes.first)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      child: Text('$total ${total == 1 ? _singular(widget.noun) : widget.noun}', style: TextStyle(fontSize: 13.5, color: context.brand.muted)),
                    )
                  else
                    ListPager(
                      page: _page,
                      pageSize: _pageSize,
                      total: total,
                      pageSizes: widget.pageSizes,
                      wide: wide,
                      onPage: (p) => setState(() => _page = p),
                      onPageSize: (n) => setState(() {
                        _pageSize = n;
                        _page = 0;
                      }),
                    ),
                ],
              ),
            ),
          );
        },
      ),
      ),
      ),
    );
  }
}

class _GridScope extends InheritedWidget {
  final Set<String> shown;

  const _GridScope({required this.shown, required super.child});

  @override
  bool updateShouldNotify(_GridScope old) => old.shown.length != shown.length || !old.shown.containsAll(shown);
}

/// The cells of a row (or the header) laid out by their columns, after the
/// serial number column ([serial]) that every wide table starts with. A
/// phone has no room to spare for it: its rows start with what they show.
Widget _cells<T>(List<GridColumn<T>> columns, bool wide, Widget serial, Widget Function(GridColumn<T> c) cell) => Row(
      children: [
        if (wide) SizedBox(width: 64, child: serial),
        for (final c in columns)
          if (c.width != null)
            SizedBox(width: c.width, child: cell(c))
          else
            Expanded(flex: c.flex, child: cell(c)),
      ],
    );

/// 'accounts' -> 'account', 'packages' -> 'package', 'classes' -> 'class',
/// 'people' -> 'person', 'staff' stays.
String _singular(String noun) {
  if (noun.endsWith('people')) return '${noun.substring(0, noun.length - 6)}person';
  for (final end in const ['sses', 'xes', 'ches', 'shes']) {
    if (noun.endsWith(end)) return noun.substring(0, noun.length - 2);
  }
  return noun.endsWith('s') ? noun.substring(0, noun.length - 1) : noun;
}

const _cellPadding = EdgeInsets.symmetric(horizontal: 8);
const _rowPadding = EdgeInsets.symmetric(horizontal: 10);

class _Header<T> extends StatelessWidget {
  final List<GridColumn<T>> columns;
  final bool wide;
  final String? sortKey;
  final bool ascending;
  final ValueChanged<GridColumn<T>> onSort;

  const _Header({required this.columns, required this.wide, required this.sortKey, required this.ascending, required this.onSort});

  @override
  Widget build(BuildContext context) {
    // 'Sl. No.' (a phone has no serial column), centred over the numbers.
    final serial = Semantics(
      label: 'Serial number',
      excludeSemantics: true,
      child: const Center(child: PosColumnName('Sl. No.')),
    );
    return Padding(
      padding: _rowPadding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: _cells<T>(
          columns,
          wide,
          serial,
          (c) => Padding(
            padding: _cellPadding,
            child: c.sortBy == null
                ? Align(alignment: c.alignEnd ? Alignment.centerRight : Alignment.centerLeft, child: PosColumnName(c.label))
                : PosSortName(c.label, sorted: sortKey == c.key, up: ascending, right: c.alignEnd, onTap: () => onSort(c)),
          ),
        ),
      ),
    );
  }
}

/// A row: lights up under the mouse, and opens on a tap.
class _Row<T> extends StatefulWidget {
  final List<GridColumn<T>> columns;

  /// Its place in the table, from 1.
  final int serial;
  final bool wide;
  final T row;
  final String? label;
  final bool dimmed;
  final VoidCallback? onTap;

  const _Row({required this.columns, required this.serial, required this.wide, required this.row, this.label, this.dimmed = false, this.onTap});

  @override
  State<_Row<T>> createState() => _RowState<T>();
}

class _RowState<T> extends State<_Row<T>> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    // What a row is stands out; the rest of its line is plainer.
    final text = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: ink.body, fontFeatures: const [FontFeature.tabularFigures()]);
    final row = AnimatedContainer(
      duration: Motion.hover,
      curve: Motion.ease,
      color: brand.accent.withValues(alpha: _hover && widget.onTap != null ? (brand.isLight ? 0.04 : 0.08) : 0),
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          padding: _rowPadding,
          constraints: const BoxConstraints(minHeight: 58),
          child: _cells<T>(
            widget.columns,
            widget.wide,
            _SerialBadge(serial: widget.serial, lit: _hover),
            (c) => Padding(
              padding: _cellPadding.add(const EdgeInsets.symmetric(vertical: 10)),
              child: Align(
                alignment: c.alignEnd ? Alignment.centerRight : Alignment.centerLeft,
                child: DefaultTextStyle.merge(
                  style: c == widget.columns.first ? text.copyWith(color: ink.heading) : text,
                  child: c.cell(context, widget.row),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final content = widget.dimmed
        ? AnimatedOpacity(opacity: 0.62, duration: Motion.of(context, Motion.dropdown), child: row)
        : row;
    return Semantics(
      button: widget.onTap != null,
      label: widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        // As the page builds itself up, the rows come in one after another.
        child: StepIn(offset: 10, child: content),
      ),
    );
  }
}

/// A row's serial number: plain and quiet in the light theme (in a tile it
/// looked like a button), in a small rounded tile in the dark; taking the
/// brand's colour, in its tile, while the mouse is over its row, so a row is
/// easy to follow across a wide table.
class _SerialBadge extends StatelessWidget {
  final int serial;
  final bool lit;

  const _SerialBadge({required this.serial, required this.lit});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tint = brand.highlight;
    return Center(
      child: AnimatedContainer(
        duration: Motion.hover,
        curve: Motion.ease,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 28),
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(
          color: lit ? tint.withValues(alpha: 0.12) : (brand.isLight ? Colors.transparent : brand.subtle),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
              color: lit
                  ? tint.withValues(alpha: 0.4)
                  : (brand.isLight ? Colors.transparent : brand.fieldBorder.withValues(alpha: 0.7))),
        ),
        // Sized to the number, at least the tile's square, and centred in it.
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: AnimatedDefaultTextStyle(
            duration: Motion.hover,
            style: TextStyle(
              fontFamily: brandFont,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              height: 1,
              color: lit ? tint : (brand.isLight ? brand.muted : brand.body),
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            child: Text('$serial', maxLines: 1),
          ),
        ),
      ),
    );
  }
}
