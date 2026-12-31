import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/brand.dart';

/// Every long list shows ten rows at a time, or as many as they choose.
const listPageSizes = [10, 25, 50, 100];

/// The page to show once a list of [before] rows has [now]: the first when it
/// was narrowed or widened (a search, a filter), the same (or the last there
/// is) when a row was only added or removed.
int pageAfterChange(int page, int size, int before, int now) {
  if ((now - before).abs() > 1) return 0;
  final last = now == 0 ? 0 : (now - 1) ~/ size;
  return page > last ? last : page;
}

/// The foot of a list shown a page at a time: '1–10 of 1,240' and the first,
/// previous, next and last page. With room ([wide]) and [onPageSize], how
/// many rows a page has.
class ListPager extends StatelessWidget {
  final int page;
  final int pageSize;
  final int total;
  final ValueChanged<int> onPage;
  final ValueChanged<int>? onPageSize;
  final List<int> pageSizes;
  final bool wide;

  const ListPager({
    super.key,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.onPage,
    this.onPageSize,
    this.pageSizes = listPageSizes,
    this.wide = false,
  });

  static final _number = NumberFormat.decimalPattern('en');

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final quiet = TextStyle(fontSize: 13.5, color: brand.body);
    final last = total == 0 ? 0 : (total - 1) ~/ pageSize;
    final from = total == 0 ? 0 : page * pageSize + 1;
    final to = page == last ? total : (page + 1) * pageSize;
    Widget button(String tooltip, IconData icon, bool on, int target) => IconButton(
          tooltip: tooltip,
          onPressed: on ? () => onPage(target) : null,
          icon: Icon(icon),
          visualDensity: wide ? null : VisualDensity.compact,
          padding: wide ? null : EdgeInsets.zero,
        );
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 16 : 14, 6, 8, 6),
      child: Row(children: [
        if (wide && onPageSize != null) ...[
          Text('Rows per page', style: quiet),
          const SizedBox(width: 10),
          DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: pageSize,
              isDense: true,
              borderRadius: BorderRadius.circular(12),
              style: quiet.copyWith(color: brand.ink, fontWeight: FontWeight.w600, fontFamily: brandFont),
              items: [for (final n in pageSizes) DropdownMenuItem(value: n, child: Text('$n'))],
              onChanged: (n) => n == null ? null : onPageSize!(n),
            ),
          ),
        ],
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text('${_number.format(from)}–${_number.format(to)} of ${_number.format(total)}',
                textAlign: wide ? TextAlign.right : TextAlign.left, style: quiet),
          ),
        ),
        const SizedBox(width: 8),
        if (last > 1) button('First page', Icons.first_page_rounded, page > 0, 0),
        button('Previous page', Icons.chevron_left_rounded, page > 0, page - 1),
        button('Next page', Icons.chevron_right_rounded, page < last, page + 1),
        if (last > 1) button('Last page', Icons.last_page_rounded, page < last, last),
      ]),
    );
  }
}

/// [items] a page at a time for a list that isn't a table: [builder] draws
/// the ones on the page, with the [ListPager] under them once there are more
/// than ten.
class PagedList<T> extends StatefulWidget {
  final List<T> items;
  final Widget Function(BuildContext context, List<T> page) builder;

  const PagedList({super.key, required this.items, required this.builder});

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

/// Keeps its page when it scrolls out of sight in a longer one.
class _PagedListState<T> extends State<PagedList<T>> with AutomaticKeepAliveClientMixin {
  int _page = 0;
  int _size = listPageSizes.first;

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(PagedList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _page = pageAfterChange(_page, _size, oldWidget.items.length, widget.items.length);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = widget.items;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      widget.builder(context, items.skip(_page * _size).take(_size).toList()),
      if (items.length > listPageSizes.first)
        ListPager(
          page: _page,
          pageSize: _size,
          total: items.length,
          wide: MediaQuery.sizeOf(context).width >= 700,
          onPage: (p) => setState(() => _page = p),
          onPageSize: (n) => setState(() {
            _size = n;
            _page = 0;
          }),
        ),
    ]);
  }
}
