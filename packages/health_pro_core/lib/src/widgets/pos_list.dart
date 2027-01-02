import 'package:flutter/material.dart';

import '../theme/brand.dart';
import 'dashboard_kit.dart';
import 'motion.dart';
import 'paging.dart';
import 'pinned_header.dart';
import 'serial_row.dart';
import 'shortcuts.dart';

/// The parts of a back-office list, shared by Sales & counter and Office's
/// Stock: the figures at the top, the tabs and search, and the table's panel.

/// The main key's fill: the theme's colour, a little lighter at the top left
/// and deeper at the bottom right.
LinearGradient posKeyFill(Brand brand) {
  final a = brand.accent;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(a, Colors.white, 0.08)!, Color.lerp(a, Colors.black, 0.3)!],
  );
}

/// A figure on a plain card: a small icon and the label, the value big
/// (counting up to [count] when given, written by [format]), and a note.
/// With [onTap] it lifts on hover and opens what's behind it.
class PosStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final num? count;
  final String Function(num value)? format;
  final String note;
  final Widget? trailing;

  /// How it went up to now, oldest first: a small line beside the figure. On a
  /// wide window only, and from three of them.
  final List<num>? spark;
  final VoidCallback? onTap;

  const PosStat({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    this.count,
    this.format,
    this.trailing,
    this.spark,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final tone = themeTone(context, BrandColors.orange);
    final line = spark != null && spark!.length >= 3 && spark!.any((v) => v != 0) && MediaQuery.sizeOf(context).width >= 1000 ? spark : null;
    final style = TextStyle(
        fontFamily: displayFont,
        fontSize: 22, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -0.25, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()]);
    final radius = BorderRadius.circular(16);
    final decoration = BoxDecoration(
      color: ink.card,
      borderRadius: radius,
      border: Border.all(color: brand.glassBorder),
      boxShadow: brand.isLight ? brand.cardShadow : null,
    );
    // On a phone the name needs its whole line, so a ring sits beside the figure,
    // and a trend beside the note: a long amount keeps its size.
    final phone = MediaQuery.sizeOf(context).width < 600;
    Widget aside(double height) =>
        ConstrainedBox(constraints: BoxConstraints(maxWidth: 84, maxHeight: height), child: FittedBox(fit: BoxFit.scaleDown, child: trailing));
    final figure = HoverReplay(order: 1, child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: count == null
          ? Text(value, maxLines: 1, style: style)
          : AnimatedCount(value: count!, format: format ?? AnimatedCount.whole, style: style),
    ));
    final about =
        HoverReplay(order: 2, child: Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: brand.muted)));
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          HoverPop(
              child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
                color: ink.dark ? ink.tint : tone.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: ink.dark ? brand.glassBorder : tone.withValues(alpha: 0.16))),
            child: Icon(icon, size: 16, color: ink.dark ? brand.muted : tone),
          )),
          const SizedBox(width: 10),
          Expanded(
            child: HoverReplay(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(label, maxLines: 1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: brand.muted)),
              ),
            ),
          ),
          // A trend, a ring: it shrinks to the line, never pushes it taller.
          if (trailing != null && !phone)
            aside(30)
          else if (onTap != null) HoverArrow(color: tone),
        ]),
        const SizedBox(height: 8),
        if (trailing != null && phone && trailing is! ConsoleTrend) Row(children: [Expanded(child: figure), const SizedBox(width: 6), aside(25)])
        else if (line != null) Row(children: [Expanded(child: figure), const SizedBox(width: 10), ConsoleSparkline(values: line, color: BrandColors.orange, height: 25)])
        else figure,
        const SizedBox(height: 2),
        if (phone && trailing is ConsoleTrend)
          Row(children: [Expanded(child: about), const SizedBox(width: 6), aside(18)])
        else
          about,
      ]),
    );
    final face = ClipRRect(
      borderRadius: radius,
      child: Stack(children: [
        if (!ink.dark) Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: cardWash(tone)))),
        Positioned(left: 0, right: 0, bottom: 0, child: HoverLine(color: tone)),
        body,
      ]),
    );
    if (onTap == null) return StepIn(child: DecoratedBox(decoration: decoration, child: face));
    // Painted on the ink, so the press shows on the card.
    return StepIn(child: HoverLift(
      radius: 16,
      lift: 4,
      tone: tone,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(decoration: decoration, child: InkWell(onTap: onTap, borderRadius: radius, hoverColor: tone.withValues(alpha: ink.dark ? 0.1 : 0.05), child: face)),
      ),
    ));
  }
}

/// A back-office panel: a card like the counter's ticket, its rows clipped to
/// its corners.
class PosPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const PosPanel({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(12, 12, 12, 8)});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: padding,
      decoration: BoxDecoration(
        color: ink.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.brand.glassBorder),
        boxShadow: ink.shadow,
      ),
      child: child,
    );
  }
}

/// A part of a back-office page: a card with its title, what it covers ([note]) or a
/// way to more ([trailing]) at the right, and a line under them. [flush]
/// for a table that runs to the card's edges.
class PosSection extends StatelessWidget {
  final String title;
  final String? note;
  final Widget? trailing;
  final bool flush;
  final Widget child;

  const PosSection({super.key, required this.title, required this.child, this.note, this.trailing, this.flush = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return PosPanel(
      padding: EdgeInsets.zero,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: EdgeInsets.fromLTRB(18, 4, trailing == null ? 18 : 8, 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: brand.glassBorder))),
          child: Row(children: [
            Expanded(
              child: Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.1, color: ink.heading)),
            ),
            if (note != null) Text(note!, style: TextStyle(fontSize: 12.5, color: brand.muted)),
            if (trailing != null) trailing!,
          ]),
        ),
        flush ? child : Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 16), child: child),
      ]),
    );
  }
}

/// An item's initials on its key, as a till shows an item without a photo:
/// quiet grey, filled in the theme's colour when [lit] (on the ticket).
class PosMonogram extends StatelessWidget {
  final String name;
  final double size;
  final bool lit;

  const PosMonogram({super.key, required this.name, this.size = 36, this.lit = false});

  /// 'DP' from 'Day pass', 'PT' from 'Personal training (1 hr)', 'TO' from 'Towels'.
  static String initials(String name) {
    final words = [
      for (final w in name.trim().split(RegExp(r'\s+')))
        if (w.isNotEmpty && RegExp(r'^[\p{L}\p{N}]', unicode: true).hasMatch(w)) w,
    ];
    if (words.isEmpty) return '•';
    if (words.length == 1) return words.first.characters.take(2).toString().toUpperCase();
    return '${words[0].characters.first}${words[1].characters.first}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return AnimatedContainer(
      duration: Motion.of(context, Motion.hover),
      curve: Motion.ease,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: lit ? posKeyFill(brand) : null,
        color: lit ? null : ink.tint,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: lit ? Colors.transparent : brand.glassBorder),
      ),
      child: Text(initials(name),
          maxLines: 1,
          style: TextStyle(fontSize: size * 0.34, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: lit ? Colors.white : brand.muted)),
    );
  }
}

/// An icon in a quiet square at the start of a line, where initials would say
/// less: an asset's kind, money in or out.
class PosIconMark extends StatelessWidget {
  final IconData icon;

  const PosIconMark(this.icon, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
            color: ConsoleInk.of(context).tint, borderRadius: BorderRadius.circular(11), border: Border.all(color: context.brand.glassBorder)),
        child: Icon(icon, size: 18, color: context.brand.muted),
      );
}

/// A category or a list's tab: its name and how many ([count], left out where it isn't known); the one chosen
/// filled in the theme's colour, the rest plain outlines.
class PosCategoryTab extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  const PosCategoryTab({super.key, required this.label, this.count, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final text = selected ? Colors.white : ink.heading;
    // The open tab has no key to show: there's nowhere to go.
    final keys = selected ? null : TabKeys.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.hover),
        curve: Motion.ease,
        decoration: ShapeDecoration(
          // A gradient either way: a ShapeDecoration can't hold a colour and a
          // gradient at once, which animating from one to the other would need.
          gradient: selected ? posKeyFill(brand) : LinearGradient(colors: [ink.card, ink.card]),
          shape: StadiumBorder(side: BorderSide(color: selected ? Colors.transparent : brand.glassBorder)),
          shadows: selected
              ? [BoxShadow(color: brand.accent.withValues(alpha: 0.28), blurRadius: 14, spreadRadius: -6, offset: const Offset(0, 6))]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, count == null && (keys == null || !ShortcutHint.shows(context)) ? 16 : 8, 0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: text)),
                // Its height, in a Wrap too.
                const SizedBox(height: 42),
                if (count != null) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 24),
                  height: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white.withValues(alpha: 0.2) : ink.tint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text('$count',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800, color: selected ? Colors.white : brand.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                ),
                ],
                if (keys != null) ShortcutHint(keys),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Finding something in a back-office list: tabs ([PosCategoryTab]) and the
/// search beside them (above them where there's no room).
class PosFinder extends StatelessWidget {
  final TextEditingController search;
  final String hint;
  final VoidCallback onSearch;
  final List<Widget> tabs;

  /// After the search: how the list is sorted or shown.
  final List<Widget> trailing;
  final FocusNode? focus;

  /// The key that goes to the search, shown in it, where the page answers it
  /// ([PageShortcuts]); without one, / does ([FindShortcut]).
  final String? shortcut;

  /// The search's width beside the tabs; narrower where [trailing] needs the room.
  final double? searchWidth;

  /// The page has another row of tabs, with the plain digits: these take Shift ([TabKeys]).
  final bool secondTabs;

  const PosFinder(
      {super.key, required this.search, required this.hint, required this.onSearch, required this.tabs, this.trailing = const [], this.focus, this.shortcut, this.searchWidth, this.secondTabs = false});

  @override
  Widget build(BuildContext context) => shortcut != null
      ? _build(context, focus, shortcut!)
      : FindShortcut(focus: focus, builder: (context, focus) => _build(context, focus, FindShortcut.keys.label));

  Widget _build(BuildContext context, FocusNode? focus, String shortcut) {
    final field = TextField(
      controller: search,
      focusNode: focus,
      onChanged: (_) => onSearch(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        hintText: hint,
        suffixIcon: search.text.isEmpty
            ? ShortcutHint.inField(context, shortcut)
            : IconButton(
                tooltip: 'Clear the search',
                icon: const Icon(Icons.close_rounded, size: 18),
                onPressed: () {
                  search.clear();
                  onSearch();
                },
              ),
      ),
    );
    if (tabs.isEmpty) return Align(alignment: Alignment.centerLeft, child: SizedBox(width: 340, child: field));
    final row = TabKeys(tabs: tabs, second: secondTabs);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 760
          ? Row(children: [
              // The tabs stop at the search when they scroll, their glow uncut above and below.
              Expanded(child: ClipRect(clipper: const _SidesOnly(), child: row)),
              const SizedBox(width: 16),
              SizedBox(width: searchWidth ?? (c.maxWidth >= 960 ? 340 : 280), child: field),
              for (final t in trailing) ...[const SizedBox(width: 10), t],
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (trailing.isEmpty)
                field
              else
                Row(children: [Expanded(child: field), for (final t in trailing) ...[const SizedBox(width: 10), t]]),
              const SizedBox(height: 12),
              row,
            ]),
    );
  }
}

/// Cuts at the left and right only.
class _SidesOnly extends CustomClipper<Rect> {
  const _SidesOnly();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-4, -24, size.width, size.height + 24);

  @override
  bool shouldReclip(_SidesOnly oldClipper) => false;
}

/// A column name over a back-office table.
class PosColumnName extends StatelessWidget {
  final String text;
  final TextAlign align;

  const PosColumnName(this.text, {super.key, this.align = TextAlign.left});

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1, color: context.brand.muted));
}

/// A [PosColumnName] that sorts by its column when pressed: an arrow says
/// which way ([up], or down) while the list is [sorted] by it.
class PosSortName extends StatelessWidget {
  final String text;
  final bool sorted;
  final bool up;
  final bool right;
  final VoidCallback onTap;

  const PosSortName(this.text, {super.key, required this.sorted, required this.up, required this.onTap, this.right = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$text, ${sorted ? (up ? 'sorted ascending' : 'sorted descending') : 'sort'}',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start, children: [
              Flexible(child: PosColumnName(text, align: right ? TextAlign.right : TextAlign.left)),
              if (sorted) ...[
                const SizedBox(width: 4),
                Icon(up ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 14, color: ConsoleInk.of(context).heading),
              ],
            ]),
          ),
        ),
      );
}

/// A quiet dot and a word: the usual ([on]), or over with (hollow), so what
/// needs doing stands out in its coloured chip.
class PosQuietStatus extends StatelessWidget {
  final String label;
  final bool on;

  const PosQuietStatus(this.label, {super.key, this.on = true});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: on ? brand.success : Colors.transparent,
          shape: BoxShape.circle,
          border: on ? null : Border.all(color: brand.muted, width: 1.5),
        ),
      ),
      const SizedBox(width: 7),
      Flexible(
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: on ? ConsoleInk.of(context).body : brand.muted)),
      ),
    ]);
  }
}

/// A column of a [PosTable]: its name, its [width] (none: what is left), and
/// what sorting by it compares (none: it doesn't sort).
class PosColumn<T> {
  final String label;
  final double? width;
  final bool right;

  /// Only where the table is [PosTable.fullFrom] wide or more.
  final bool fullOnly;
  final Comparable<Object?> Function(T row)? sortBy;

  const PosColumn(this.label, {this.width, this.right = false, this.fullOnly = false, this.sortBy});
}

/// A back-office list as one table: column names (pressed, they sort: up,
/// down, then back), then the rows in bands as they come, each band with its
/// name, how many and a total; one plain list while sorted. [row] draws a
/// line, its cells as wide as the [columns]; on a phone (not wide) there are
/// no column names and they fold under the first. Ten at a time: give it a key
/// of the tab and search to start again from the top.
class PosTable<T> extends StatefulWidget {
  /// The width of the arrow that ends each row, and the padding around one: at
  /// its start, the room for its serial number ([SerialRow]).
  static const openWidth = 34.0;
  static const serialWidth = 76.0;
  static const rowPadding = EdgeInsets.fromLTRB(serialWidth, 10, 14, 10);
  static const wideFrom = 780.0;
  static const fullFrom = 960.0;

  /// One of them, for a band's count: 'item'.
  final String noun;
  final List<T> rows;
  final List<PosColumn<T>> columns;

  /// The band a row is in and that band's total; none for one plain list.
  final String Function(T row)? band;
  final String Function(List<T> rows)? bandTotal;
  final Widget Function(T row, bool wide, bool full) row;

  /// The row open beside the list ([SidePanelLayout]): lit, with a bar at its start.
  final bool Function(T row)? selected;

  /// A row's own key, for it to be found again ([SidePanelLayout.keepInPlace]).
  final Key Function(T row)? rowKey;

  const PosTable({
    super.key,
    required this.noun,
    required this.rows,
    required this.columns,
    this.band,
    this.bandTotal,
    required this.row,
    this.selected,
    this.rowKey,
  });

  @override
  State<PosTable<T>> createState() => _PosTableState<T>();
}

class _PosTableState<T> extends State<PosTable<T>> {
  int _page = 0;
  int _size = listPageSizes.first;
  String? _by;
  bool _up = true;

  @override
  void didUpdateWidget(PosTable<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = pageAfterChange(_page, _size, oldWidget.rows.length, widget.rows.length);
  }

  void _sort(String by) => setState(() {
        _page = 0;
        if (_by != by) {
          _by = by;
          _up = true;
        } else if (_up) {
          _up = false;
        } else {
          _by = null;
          _up = true;
        }
      });

  /// Rows that compare the same stay in the order they came.
  List<T> get _rows {
    final sortBy = widget.columns.where((c) => c.label == _by).firstOrNull?.sortBy;
    if (sortBy == null) return widget.rows;
    final keyed = [for (final (n, r) in widget.rows.indexed) (n, sortBy(r), r)]
      ..sort((a, b) {
        final c = a.$2.compareTo(b.$2);
        return c == 0 ? a.$1.compareTo(b.$1) : (_up ? c : -c);
      });
    return [for (final k in keyed) k.$3];
  }

  /// [on] null where no row is ever lit.
  Widget _lit(Brand brand, {Key? key, required bool? on, required Widget child}) => on == null
      ? KeyedSubtree(key: key, child: child)
      : Semantics(
          key: key,
          selected: on,
          child: Ink(
            color: on ? brand.accent.withValues(alpha: brand.isLight ? 0.08 : 0.14) : null,
            child: Stack(children: [
              child,
              if (on) Positioned(left: 0, top: 0, bottom: 0, width: 3, child: ColoredBox(color: brand.accent)),
            ]),
          ),
        );

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final line = Divider(height: 1, thickness: 1, color: brand.glassBorder);
    final rows = _rows;
    final shown = rows.skip(_page * _size).take(_size).toList();
    final bands = <String, List<T>>{};
    final bandOf = _by == null ? widget.band : null;
    if (bandOf != null) {
      for (final r in rows) {
        (bands[bandOf(r)] ??= []).add(r);
      }
    }

    Widget name(PosColumn<T> c) {
      final label = c.sortBy == null
          ? PosColumnName(c.label, align: c.right ? TextAlign.right : TextAlign.left)
          : PosSortName(c.label, sorted: _by == c.label, up: _up, right: c.right, onTap: () => _sort(c.label));
      return c.width == null ? Expanded(child: label) : SizedBox(width: c.width, child: label);
    }

    return PosPanel(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= PosTable.wideFrom;
          final full = c.maxWidth >= PosTable.fullFrom;
          Widget band(String title) => Container(
                color: ink.tint,
                padding: EdgeInsets.fromLTRB(wide ? 18 : 14, 9, wide ? 14 + PosTable.openWidth : 14, 9),
                // The total goes under the name where they don't fit (a phone, large text).
                child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 2, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text(title,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink.heading)),
                    ),
                    const SizedBox(width: 8),
                    Text('${bands[title]!.length} ${widget.noun}${bands[title]!.length == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 12.5, color: brand.muted)),
                  ]),
                  Text(widget.bandTotal?.call(bands[title]!) ?? '',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700, color: ink.body, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              );
          final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (n, r) in shown.indexed) ...[
              if (n > 0) line,
              if (bandOf != null && (n == 0 || bandOf(shown[n - 1]) != bandOf(r))) ...[band(bandOf(r)), line],
              // Counts on across pages, in the order shown.
              _lit(
                brand,
                key: widget.rowKey?.call(r),
                on: widget.selected?.call(r),
                child: SerialRow(serial: _page * _size + n + 1, inTable: wide, child: widget.row(r, wide, full)),
              ),
            ],
            if (rows.length > listPageSizes.first) ...[
              line,
              ListPager(
                page: _page,
                pageSize: _size,
                total: rows.length,
                wide: c.maxWidth >= 480,
                onPage: (p) => setState(() => _page = p),
                onPageSize: (n) => setState(() {
                  _size = n;
                  _page = 0;
                }),
              ),
            ],
          ]);
          if (!wide) return list;
          return PinnedHeader(
            header: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(SerialHeading.inset, 0, 14, 0),
                child: Row(children: [
                  const SizedBox(width: SerialHeading.width, child: SerialHeading()),
                  const SizedBox(width: PosTable.serialWidth - SerialHeading.inset - SerialHeading.width),
                  for (final c in widget.columns) if (full || !c.fullOnly) name(c),
                  const SizedBox(width: PosTable.openWidth, height: 40),
                ]),
              ),
              line,
            ]),
            child: list,
          );
        }),
      ),
    );
  }
}
