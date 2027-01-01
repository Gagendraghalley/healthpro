import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:health_pro_core/health_pro_core.dart';

import '../data/sales_models.dart';
import '../data/sales_repository.dart';
import '../sales_permissions.dart';
import '../sales_routes.dart';
import '../shell/sales_navigation.dart';
import 'pos_kit.dart';
import 'sales_widgets.dart';

/// The point of sale, laid out like a till: the price list as keys by
/// category (found by name), the ticket being rung up beside it (behind a
/// bar on a phone) with the total on the till's display, the bill and the
/// bank QR to show the customer, then taking the payment: cash with the
/// change to give, or by QR with the journal number. A sale needs the
/// person's cash shift open.
class CounterScreen extends StatelessWidget {
  final String venueId;

  const CounterScreen({super.key, required this.venueId});

  @override
  Widget build(BuildContext context) => SalesStaffPage(
        venueId: venueId,
        title: 'Point of sale',
        permission: SalesPermission.counter,
        builder: (context, access) => _Counter(access: access),
      );
}

/// The counter's keys; [_payKeys] are Take payment's ways to pay, in order.
final _findKey = ShortcutKeys.character('/');
final _chargeKey = ShortcutKeys.key(LogicalKeyboardKey.f2, 'F2');
final _customKey = ShortcutKeys.key(LogicalKeyboardKey.f4, 'F4');
final _billKey = ShortcutKeys.key(LogicalKeyboardKey.f8, 'F8');
final _moreKey = ShortcutKeys.character('+', repeats: true);
final _lessKey = ShortcutKeys.character('-', repeats: true);
final _completeKey = ShortcutKeys.submit();
final _payKeys = [for (final w in _PayWay.values) ShortcutKeys.altDigit(w.index + 1)];

class _Counter extends ConsumerStatefulWidget {
  final VenueAccess access;

  const _Counter({required this.access});

  @override
  ConsumerState<_Counter> createState() => _CounterState();
}

class _CounterState extends ConsumerState<_Counter> {
  Cart _cart = Cart.empty;
  String _query = '';
  String? _category;
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _discount = TextEditingController();

  /// The discount typed is a percentage, not an amount.
  bool _percentOff = false;
  final _customer = TextEditingController();
  final _phone = TextEditingController();

  /// The organisation's member it's sold to: their name and phone go on it.
  CounterMember? _member;
  bool _charging = false;

  /// The line + and - change: the last one added to or changed.
  int _lastLine = 0;

  /// On a phone: the ticket in place of the price list.
  bool _ticket = false;

  String get _id => widget.access.venue.id;

  @override
  void dispose() {
    for (final c in [_search, _discount, _customer, _phone]) {
      c.dispose();
    }
    _searchFocus.dispose();
    super.dispose();
  }

  void _add(SalesItem item) {
    HapticFeedback.selectionClick();
    setState(() {
      _cart = _cart.add(item);
      _lastLine = _cart.lines.indexWhere((l) => l.itemId == item.id);
    });
  }

  void _setQuantity(int index, int quantity) => setState(() {
        _cart = _cart.setQuantity(index, quantity);
        // A line taken off: the last one left.
        _lastLine = quantity > 0 ? index : _cart.lines.length - 1;
        if (_cart.isEmpty) {
          _discount.clear();
          _percentOff = false;
          _ticket = false;
        }
      });

  /// + and -: [by] more of the last item. Never below 1: a key pressed by
  /// accident takes nothing off the ticket.
  void _stepLast(int by) {
    final quantity = _cart.lines[_lastLine].quantity + by;
    if (quantity >= 1) _setQuantity(_lastLine, quantity);
  }

  void _find() {
    setState(() => _ticket = false);
    _searchFocus.requestFocus();
  }

  void _setDiscount(String text, bool percent) => setState(() {
        final off = int.tryParse(text.trim()) ?? 0;
        _percentOff = percent;
        _cart = percent ? _cart.withDiscountPercent(off) : _cart.withDiscount(off);
      });

  void _clear() => setState(() {
        _cart = Cart.empty;
        _discount.clear();
        _percentOff = false;
        _customer.clear();
        _phone.clear();
        _member = null;
        _ticket = false;
      });

  /// A member picked for the sale (null: none); what was typed goes.
  void _setMember(CounterMember? member) => setState(() {
        _member = member;
        _customer.clear();
        _phone.clear();
      });

  /// Enter in the search: the item named exactly, or the only one found, goes on the ticket.
  void _addFound(List<SalesItem> shown) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return;
    final exact = shown.where((i) => i.name.toLowerCase() == q);
    final pick = exact.isNotEmpty ? exact.first : (shown.length == 1 ? shown.first : null);
    if (pick == null) return;
    _add(pick);
    _search.clear();
    setState(() => _query = '');
    _searchFocus.requestFocus();
  }

  /// The ticket as the till charges it: with the organisation's GST, once known.
  Cart get _till => _cart.withGstRate(ref.read(salesGstProvider(_id)).valueOrNull?.rate ?? 0);

  Future<void> _addCustom() async {
    final line = await showAppDialog<CartLine>(context: context, builder: (_) => _CustomLineDialog(withGst: _till.withGst));
    if (line != null) {
      setState(() {
        _cart = _cart.addCustom(line.name, line.price, quantity: line.quantity, gstExempt: line.gstExempt);
        _lastLine = _cart.lines.length - 1;
      });
    }
  }

  void _showCustomer() =>
      showCustomerBill(context, venueId: _id, place: widget.access.venue.name, cart: _till, customer: _member?.fullName ?? _customer.text);

  /// After a refused sale: GST and the price list again, and the ticket's
  /// items at their prices now, so its total is what the database charges.
  Future<void> _reprice() async {
    ref.invalidate(salesGstProvider(_id));
    ref.invalidate(salesItemsProvider(_id));
    try {
      final items = await ref.read(salesItemsProvider(_id).future);
      await ref.read(salesGstProvider(_id).future);
      if (mounted) setState(() => _cart = _cart.repriced(items));
    } catch (_) {
      // Offline: the ticket stays as it was; the next try says so again.
    }
  }

  Future<void> _charge() async {
    if (_cart.isEmpty || _charging) return;
    if (!_till.discountFits) {
      showFeedback(context, "A discount can't take the whole price.", problem: true);
      return;
    }
    // A walk-in's phone, for their receipt on WhatsApp: '+97517123456'.
    String? phone() => _member != null ? null : Validators.normalizePhone(_phone.text.trim());
    if (_member == null && _phone.text.trim().isNotEmpty && phone() == null) {
      showFeedback(context, "Enter the customer's phone number, e.g. 17123456.", problem: true);
      return;
    }
    final pay = await showAppDialog<_Payment>(
      context: context,
      builder: (_) => _PayDialog(
        venueId: _id,
        cart: () => _till,
        member: () => _member,
        percentOff: () => _percentOff,
        discount: _discount,
        name: _customer,
        phone: _phone,
        onMember: _setMember,
        onDiscount: _setDiscount,
      ),
    );
    if (!mounted) return;
    setState(() {}); // What was typed there shows on the ticket.
    if (pay == null) return;
    final cart = _till; // With the customer and discount given while paying.
    setState(() => _charging = true);
    final repo = ref.read(salesRepositoryProvider);
    Sale? sale;
    final ok = await runAction(context, () async {
      final id = await repo.recordSale(_id, cart,
          method: pay.method,
          credit: pay.credit,
          reference: pay.reference,
          customerName: _member == null ? _customer.text : null,
          customerPhone: phone(),
          memberId: _member?.id);
      sale = await repo.sale(id);
    });
    if (!mounted) return;
    setState(() => _charging = false);
    if (!ok) {
      await _reprice();
      return;
    }
    UiSounds.play(UiSound.sale);
    refreshSales(ref, _id);
    _clear();
    if (sale != null) await showSale(context, ref, sale!, canVoid: false, title: 'Sale recorded', cashGiven: pay.cashGiven);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Point of sale',
      body: AsyncValueView<SalesShift?>(
        value: ref.watch(myOpenShiftProvider(_id)),
        onRetry: () => ref.invalidate(myOpenShiftProvider(_id)),
        data: (shift) => shift == null ? _closed(context) : _open(context, shift),
      ),
    );
  }

  /// No shift open: the till is locked (its display dark, a lock on it), the
  /// three steps to start, and the key that opens it.
  Widget _closed(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    Widget step(int n, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: brand.accent.withValues(alpha: brand.isLight ? 0.1 : 0.2), shape: BoxShape.circle),
            child: Text('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: brand.accentText)),
          ),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: ink.body)),
        ]);
    return ListView(
      padding: pagePadding(context, top: 48),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: FadeSlideIn(
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: ink.card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: brand.glassBorder),
                  boxShadow: ink.shadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PosDisplay(
                      radius: null,
                      padding: const EdgeInsets.fromLTRB(28, 28, 28, 26),
                      child: Row(children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                          child: Icon(Icons.lock_rounded, size: 28, color: PosDisplay.strong(context)),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            PosEyebrow('COUNTER LOCKED', color: PosDisplay.soft(context)),
                            const SizedBox(height: 4),
                            Text("Your cash drawer isn't open",
                                style: TextStyle(fontFamily: displayFont, fontSize: 22, height: 1.2, fontWeight: FontWeight.w800, color: PosDisplay.strong(context))),
                          ]),
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 22, 28, 26),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Count the cash in the drawer and open it here. Every sale you ring up goes on it; when you close it, '
                            'you count the cash again and see whether it matches.',
                            style: TextStyle(color: brand.muted, height: 1.45),
                          ),
                          const SizedBox(height: 18),
                          Wrap(spacing: 20, runSpacing: 10, children: [
                            step(1, 'Count the cash'),
                            step(2, 'Type your PIN'),
                            step(3, 'Start selling'),
                          ]),
                          const SizedBox(height: 24),
                          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            SizedBox(
                              width: 260,
                              child: PosPrimaryButton(
                                label: 'Open cash drawer',
                                icon: Icons.lock_open_rounded,
                                height: 54,
                                onPressed: () => openShift(context, ref, _id),
                              ),
                            ),
                            if (widget.access.can(SalesPermission.manage))
                              TextButton(
                                onPressed: () => context.go(SalesRoutes.overviewFor(_id)),
                                child: const Text('See the sales overview'),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _open(BuildContext context, SalesShift shift) {
    final items = ref.watch(salesItemsProvider(_id));
    ref.watch(salesGstProvider(_id));
    final cart = _till;
    final shiftSales = ref.watch(shiftSalesProvider(shift.id)).valueOrNull ?? const <Sale>[];
    final drawer = _DrawerButton(
      shift: shift,
      sales: shiftSales,
      onClose: () => closeShift(context, ref, shift, shiftSales),
      onAll: () => context.go(SalesRoutes.shiftsFor(_id)),
    );
    final ready = !cart.isEmpty && !_charging;
    final page = LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 960;
      final catalogue = AsyncValueView<List<SalesItem>>(
        value: items,
        onRetry: () => ref.invalidate(salesItemsProvider(_id)),
        data: (all) => _Catalogue(
          items: all.where((i) => i.isActive).toList(),
          cart: cart,
          query: _query,
          category: _category,
          search: _search,
          searchFocus: _searchFocus,
          canManage: widget.access.can(SalesPermission.manage),
          venueId: _id,
          drawer: drawer,
          onQuery: (q) => setState(() => _query = q),
          onSubmit: _addFound,
          onCategory: (cat) => setState(() => _category = cat),
          onAdd: _add,
          onCustom: _addCustom,
        ),
      );
      Widget ticket({required bool till}) => _Ticket(
            cart: cart,
            discount: _discount,
            percentOff: _percentOff,
            customer: _customer,
            phone: _phone,
            member: _member,
            venueId: _id,
            onMember: _setMember,
            charging: _charging,
            till: till,
            onQuantity: _setQuantity,
            onDiscount: _setDiscount,
            onClear: _clear,
            onCharge: _charge,
            onShowCustomer: _showCustomer,
            onBack: till ? null : () => setState(() => _ticket = false),
          );
      if (wide) {
        // A till: the keys on the left, the ticket as a full-height panel on the right.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: Padding(padding: pagePadding(context, top: 16, bottom: 0).copyWith(right: 20), child: catalogue)),
            SizedBox(width: c.maxWidth >= 1280 ? 420 : 380, child: ticket(till: true)),
          ],
        );
      }
      final showTicket = _ticket && !cart.isEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.dropdown),
              switchInCurve: Motion.ease,
              layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
              child: showTicket
                  ? KeyedSubtree(key: const ValueKey('ticket'), child: ticket(till: false))
                  : Padding(key: const ValueKey('items'), padding: pagePadding(context, top: 12, bottom: 0), child: catalogue),
            ),
          ),
          _TicketBar(
            cart: cart,
            charging: _charging,
            showingTicket: showTicket,
            onToggle: () => setState(() => _ticket = !_ticket),
            onCharge: _charge,
          ),
        ],
      );
    });
    return PageShortcuts(
      title: 'Point of sale',
      shortcuts: [
        PageShortcut(_findKey, 'Find an item', _find),
        PageShortcut(_chargeKey, 'Charge', ready && cart.discountFits ? _charge : null),
        PageShortcut(_customKey, 'Something else, not on the list', _charging ? null : _addCustom),
        PageShortcut(_billKey, 'Show the customer their bill', ready ? _showCustomer : null),
        PageShortcut(_moreKey, 'One more of the last item', ready ? () => _stepLast(1) : null),
        PageShortcut(_lessKey, 'One less of the last item', ready ? () => _stepLast(-1) : null),
      ],
      guides: [
        (
          title: 'Taking the payment',
          keys: [
            for (final w in _PayWay.values) (_payKeys[w.index].label, w.label),
            (_completeKey.label, 'Complete the sale'),
            ('Esc', 'Back to the sale'),
          ],
        ),
      ],
      child: page,
    );
  }
}

/// The person's cash drawer, as a till shows it: open since when, the cash
/// that should be in it and how many sales. Its menu has the figures, every
/// cash drawer, and closing this one.
class _DrawerButton extends StatelessWidget {
  final SalesShift shift;
  final List<Sale> sales;
  final VoidCallback onClose;
  final VoidCallback onAll;

  const _DrawerButton({required this.shift, required this.sales, required this.onClose, required this.onAll});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final summary = summarizeSales(sales);
    final drawer = expectedCash(shift, sales);
    const figures = [FontFeature.tabularFigures()];
    Widget fact(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: brand.muted))),
            const SizedBox(width: 16),
            Text(value, style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading, fontFeatures: figures)),
          ]),
        );
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Your cash drawer',
      position: PopupMenuPosition.under,
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem<VoidCallback>(
          enabled: false,
          child: SizedBox(
            width: 240,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              fact('Sales', '${summary.count}'),
              fact('Taken', formatNu(summary.total)),
              fact('Cash in the drawer', formatNu(drawer)),
            ]),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<VoidCallback>(value: onAll, child: const _MenuRow(icon: Icons.history_rounded, label: 'All cash drawers')),
        if (PagePrinter.available)
          PopupMenuItem<VoidCallback>(
            value: () => showReceiptPrinterSetup(context),
            child: const _MenuRow(icon: Icons.print_outlined, label: 'Receipt printer'),
          ),
        PopupMenuItem<VoidCallback>(value: onClose, child: const _MenuRow(icon: Icons.lock_outline_rounded, label: 'Close cash drawer')),
      ],
      child: Container(
        // As tall as the search beside it.
        height: 48,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
        decoration: BoxDecoration(
          color: ink.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: brand.glassBorder),
          boxShadow: brand.isLight ? brand.cardShadow : null,
        ),
        child: Row(children: [
          // The till, its light on: open.
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: brand.success.withValues(alpha: brand.isLight ? 0.1 : 0.16), borderRadius: BorderRadius.circular(10)),
            child: Stack(alignment: Alignment.center, children: [
              Icon(Icons.point_of_sale_rounded, size: 19, color: brand.readable(brand.success)),
              const Positioned(right: 5, top: 5, child: LiveDot(size: 7)),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Cash drawer open since ${formatTime(shift.openedAt)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: ink.heading)),
                Text(
                  '${formatNu(drawer)} in the drawer · ${summary.count} ${summary.count == 1 ? 'sale' : 'sales'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: brand.muted, fontFeatures: figures),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.expand_more_rounded, color: brand.muted),
        ]),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MenuRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, size: 20, color: ConsoleInk.of(context).heading),
        const SizedBox(width: 12),
        Text(label),
      ]);
}

/// The price list as a till's keys: a search (Enter rings up what it finds)
/// beside the cash drawer, the categories as coloured tabs, the items as
/// colour-coded keys, and a key for something not on it.
class _Catalogue extends StatelessWidget {
  final List<SalesItem> items;
  final Cart cart;
  final String query;
  final String? category;
  final TextEditingController search;
  final FocusNode searchFocus;
  final bool canManage;
  final String venueId;
  final Widget drawer;
  final ValueChanged<String> onQuery;
  final ValueChanged<List<SalesItem>> onSubmit;
  final ValueChanged<String?> onCategory;
  final ValueChanged<SalesItem> onAdd;
  final VoidCallback onCustom;

  const _Catalogue({
    required this.items,
    required this.cart,
    required this.query,
    required this.category,
    required this.search,
    required this.searchFocus,
    required this.canManage,
    required this.venueId,
    required this.drawer,
    required this.onQuery,
    required this.onSubmit,
    required this.onCategory,
    required this.onAdd,
    required this.onCustom,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final groups = itemsByCategory(items);
    final q = query.trim().toLowerCase();
    final shown = [
      for (final e in groups.entries)
        if (category == null || e.key == category)
          for (final i in e.value)
            if (q.isEmpty || i.name.toLowerCase().contains(q) || (i.category ?? '').toLowerCase().contains(q)) i,
    ];
    final inCart = {for (final l in cart.lines) if (l.itemId != null) l.itemId!: l.quantity};
    final searchField = DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: brand.isLight ? brand.cardShadow : null),
      child: TextField(
        controller: search,
        focusNode: searchFocus,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search_rounded),
          hintText: 'Find an item',
          suffixIcon: query.isEmpty
              ? ShortcutHint.inField(context, _findKey.label)
              : IconButton(
                  tooltip: 'Clear the search',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    search.clear();
                    onQuery('');
                  },
                ),
        ),
        onChanged: onQuery,
        onSubmitted: (_) => onSubmit(shown),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 760
              ? Row(children: [Expanded(child: searchField), const SizedBox(width: 12), SizedBox(width: 330, child: drawer), if (ShortcutHint.shows(context)) const ShortcutsButton()])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  drawer,
                  const SizedBox(height: 10),
                  Row(children: [Expanded(child: searchField), if (ShortcutHint.shows(context)) const ShortcutsButton()]),
                ]),
        ),
        if (groups.length > 1) ...[
          const SizedBox(height: 14),
          TabKeys(
            tabs: [
              PosCategoryTab(label: 'All', count: items.length, selected: category == null, onTap: () => onCategory(null)),
              for (final k in groups.keys)
                PosCategoryTab(label: k, count: groups[k]!.length, selected: category == k, onTap: () => onCategory(k)),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (items.isEmpty) ...[
          Text(
            canManage
                ? 'No items yet. Add what you sell, or ring up something else below.'
                : 'No items yet: ask the owner to add what you sell. You can still ring up something else.',
            style: TextStyle(color: brand.muted),
          ),
          if (canManage)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.go(SalesRoutes.itemsFor(venueId, add: true)),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add an item'),
              ),
            ),
          const SizedBox(height: 8),
        ] else if (shown.isEmpty) ...[
          Text('No item matches "${query.trim()}".', style: TextStyle(color: brand.muted)),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 560;
            return ListView.separated(
              // Room at the sides and top for a row's shadow and lift.
              padding: const EdgeInsets.fromLTRB(2, 4, 2, 16),
              itemCount: shown.length + 1,
              separatorBuilder: (_, __) => SizedBox(height: compact ? 8 : 10),
              itemBuilder: (context, i) {
                if (i == shown.length) return _CustomRow(compact: compact, onTap: onCustom);
                final item = shown[i];
                return _ItemRow(
                  item: item,
                  count: inCart[item.id] ?? 0,
                  compact: compact,
                  showCategory: category == null,
                  onTap: () => onAdd(item),
                );
              },
            );
          }),
        ),
      ],
    );
  }
}

/// An item on the counter, a row to press: its initials, its name with its
/// category and stock under it, its price, and an add sign; once it's on the
/// ticket, outlined in the theme's colour, its initials lit and how many in
/// place of the add sign.
class _ItemRow extends StatelessWidget {
  final SalesItem item;
  final int count;
  final bool compact;

  /// Off when one category is picked: every row would say the same.
  final bool showCategory;
  final VoidCallback onTap;

  const _ItemRow({required this.item, required this.count, required this.compact, required this.showCategory, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final picked = count > 0;
    final r = compact ? 14.0 : 16.0;
    final badge = compact ? 32.0 : 36.0;
    final group = showCategory ? (item.category ?? '').trim() : '';
    final stock = item.stockText;
    final small = TextStyle(fontSize: compact ? 12 : 12.5, height: 1.3, fontWeight: FontWeight.w500, color: brand.muted);
    return Pressable(
      child: HoverLift(
        radius: r,
        lift: 2,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.hover),
          curve: Motion.ease,
          decoration: BoxDecoration(
            color: picked ? Color.alphaBlend(brand.accent.withValues(alpha: brand.isLight ? 0.05 : 0.1), ink.card) : ink.card,
            borderRadius: BorderRadius.circular(r),
            boxShadow: brand.isLight ? brand.cardShadow : null,
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(r),
            // In the light a softer edge: its tint, lit initials and badge already say it's picked.
            border: Border.all(
                color: picked ? (brand.isLight ? brand.accent.withValues(alpha: 0.6) : brand.accent) : brand.glassBorder,
                width: picked ? 1.6 : 1),
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: BorderRadius.circular(r),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 62 : 70),
                child: Padding(
                  padding: compact ? const EdgeInsets.fromLTRB(12, 10, 12, 10) : const EdgeInsets.fromLTRB(14, 12, 16, 12),
                  child: Row(children: [
                    PosMonogram(name: item.name, size: compact ? 38 : 44, lit: picked),
                    SizedBox(width: compact ? 12 : 14),
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(item.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: compact ? 14 : 15, height: 1.25, fontWeight: FontWeight.w700, color: ink.heading)),
                        if (group.isNotEmpty || stock != null) ...[
                          const SizedBox(height: 2),
                          Row(children: [
                            if (group.isNotEmpty) Flexible(child: Text(group, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
                            if (group.isNotEmpty && stock != null) Text('  ·  ', style: small),
                            // Never stops the sale: the shelf knows better than the book.
                            if (stock != null)
                              Text(stock,
                                  style: small.copyWith(
                                      fontWeight: FontWeight.w600, color: item.inStock! > 0 ? brand.muted : brand.readable(brand.danger))),
                          ]),
                        ],
                      ]),
                    ),
                    const SizedBox(width: 12),
                    Text(formatNu(item.price),
                        style: TextStyle(
                            fontSize: compact ? 14.5 : 16,
                            fontWeight: FontWeight.w700,
                            color: picked ? brand.accentText : ink.heading,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                    SizedBox(width: compact ? 12 : 18),
                    // One width for both, so the prices stay in line down the list.
                    SizedBox(
                      width: badge + 8,
                      child: Center(
                        child: picked
                            ? PopIn(
                                key: ValueKey(count),
                                child: Container(
                                  constraints: BoxConstraints(minWidth: badge),
                                  height: badge - 6,
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(color: brand.accent, borderRadius: BorderRadius.circular(badge / 2)),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('×$count',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                            fontFeatures: [FontFeature.tabularFigures()])),
                                  ),
                                ),
                              )
                            : _AddBadge(size: badge),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The add sign of a row on the counter, in a soft round of the theme's colour.
class _AddBadge extends StatelessWidget {
  final double size;

  const _AddBadge({required this.size});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: brand.accent.withValues(alpha: brand.isLight ? 0.1 : 0.2), shape: BoxShape.circle),
      child: Icon(Icons.add_rounded, color: brand.accentText, size: size * 0.6),
    );
  }
}

/// The last row, for something not on the price list: a dashed outline, an add sign.
class _CustomRow extends StatelessWidget {
  final bool compact;
  final VoidCallback onTap;

  const _CustomRow({required this.compact, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final r = compact ? 14.0 : 16.0;
    return Pressable(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(r),
          child: CustomPaint(
            painter: PosDashedOutline(color: brand.fieldBorder, radius: r),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: compact ? 62 : 70),
              child: Padding(
                padding: compact ? const EdgeInsets.fromLTRB(12, 10, 12, 10) : const EdgeInsets.fromLTRB(14, 12, 16, 12),
                child: Row(children: [
                  _AddBadge(size: compact ? 38 : 44),
                  SizedBox(width: compact ? 12 : 14),
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Something else',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: compact ? 14 : 15, fontWeight: FontWeight.w700, color: brand.accentText)),
                      const SizedBox(height: 2),
                      Text('Not on the list',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: compact ? 12 : 12.5, color: brand.muted)),
                    ]),
                  ),
                  ShortcutHint(_customKey.label),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ticket being rung up, as a till's order panel: its lines with their
/// steppers, a customer (one of the organisation's members from a dropdown,
/// or a walk-in's name and phone) and a discount behind their own keys, the
/// total, the bill and QR to show the customer, and (at a [till]) the button
/// that takes the money. [onBack] on a phone.
class _Ticket extends StatefulWidget {
  final Cart cart;
  final TextEditingController discount;
  final bool percentOff;
  final TextEditingController customer;
  final TextEditingController phone;
  final CounterMember? member;
  final String venueId;
  final ValueChanged<CounterMember?> onMember;
  final bool charging;
  final bool till;
  final void Function(int index, int quantity) onQuantity;
  final void Function(String text, bool percent) onDiscount;
  final VoidCallback onClear;
  final VoidCallback onCharge;
  final VoidCallback onShowCustomer;
  final VoidCallback? onBack;

  const _Ticket({
    required this.cart,
    required this.discount,
    required this.percentOff,
    required this.customer,
    required this.phone,
    required this.member,
    required this.venueId,
    required this.onMember,
    required this.charging,
    required this.till,
    required this.onQuantity,
    required this.onDiscount,
    required this.onClear,
    required this.onCharge,
    required this.onShowCustomer,
    this.onBack,
  });

  @override
  State<_Ticket> createState() => _TicketState();
}

class _TicketState extends State<_Ticket> {
  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final cart = widget.cart;
    final enabled = !widget.charging;
    const figures = [FontFeature.tabularFigures()];
    Widget money(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: brand.muted, fontWeight: FontWeight.w500))),
            Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color ?? ink.heading, fontFeatures: figures)),
          ]),
        );
    // 'TOTAL' (and what came off) and the figure, in [soft] and [strong].
    Widget totalRow(Color soft, Color strong) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            PosEyebrow('TOTAL', color: soft),
            if ((cart.discount > 0 && cart.discountFits) || cart.withGst) ...[
              const SizedBox(height: 2),
              Text(
                  [
                    if (cart.discount > 0 && cart.discountFits) '${formatNu(cart.discount)} off',
                    if (cart.withGst) 'incl. GST',
                  ].join(' · '),
                  style: TextStyle(fontSize: 12.5, color: soft, fontFeatures: figures)),
            ],
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(formatNu(cart.total),
                  maxLines: 1,
                  style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: 26, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.3, color: strong, fontFeatures: figures)),
            ),
          ),
        ]);
    // A small square key in the header: the bill for the customer.
    Widget headerKey({required IconData icon, required String tip, required VoidCallback? onTap}) => Tooltip(
          message: tip,
          child: Material(
            color: ink.tint,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: brand.glassBorder)),
                child: Icon(icon, size: 20, color: ink.heading),
              ),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: ink.card,
        border: widget.till ? Border(left: BorderSide(color: brand.glassBorder)) : null,
        // In the light a soft green lift off the keys (a grey one read as a band down its edge).
        boxShadow: widget.till
            ? [
                brand.isLight
                    ? const BoxShadow(color: Color(0x1217502F), blurRadius: 24, spreadRadius: -6, offset: Offset(-6, 0))
                    : BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 28, offset: const Offset(-8, 0)),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The panel runs up under the page's see-through top bar; its header starts below it.
          Padding(
            padding: EdgeInsets.fromLTRB(widget.onBack == null ? 20 : 8, MediaQuery.paddingOf(context).top + 16, 16, 10),
            child: Row(children: [
              if (widget.onBack != null) ...[
                IconButton(tooltip: 'Add more items', icon: const Icon(Icons.arrow_back_rounded), onPressed: widget.onBack),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Current sale', style: TextStyle(fontFamily: displayFont, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.15, color: ink.heading)),
                  const SizedBox(height: 1),
                  Text(cart.isEmpty ? 'Nothing rung up yet' : '${cart.count} ${cart.count == 1 ? 'item' : 'items'}',
                      style: TextStyle(fontSize: 12.5, color: brand.muted)),
                ]),
              ),
              if (!cart.isEmpty) ...[
                headerKey(
                  icon: Icons.qr_code_2_rounded,
                  tip: shortcutTip(context, 'Show the customer: their bill and the QR code to pay', _billKey.label),
                  onTap: enabled ? widget.onShowCustomer : null,
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: enabled ? widget.onClear : null,
                  style: TextButton.styleFrom(foregroundColor: brand.danger, minimumSize: const Size(0, 40)),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                  label: const Text('Clear'),
                ),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: _SaleOptions(
              cart: cart,
              discount: widget.discount,
              percentOff: widget.percentOff,
              name: widget.customer,
              phone: widget.phone,
              member: widget.member,
              venueId: widget.venueId,
              enabled: enabled,
              onMember: widget.onMember,
              onDiscount: widget.onDiscount,
              onTyped: () => setState(() {}),
            ),
          ),
          Divider(height: 1, color: brand.glassBorder),
          Expanded(
            child: cart.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(color: ink.tint, shape: BoxShape.circle),
                          child: Icon(Icons.shopping_basket_outlined, size: 32, color: brand.muted),
                        ),
                        const SizedBox(height: 12),
                        Text('No items yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink.heading)),
                        const SizedBox(height: 4),
                        Text('Tap an item to add it to the sale.', textAlign: TextAlign.center, style: TextStyle(color: brand.muted)),
                      ]),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                    itemCount: cart.lines.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: brand.glassBorder),
                    itemBuilder: (context, i) => _TicketLine(
                      key: ValueKey(cart.lines[i].itemId ?? 'other-$i-${cart.lines[i].name}'),
                      line: cart.lines[i],
                      enabled: enabled,
                      noGst: cart.withGst && cart.lines[i].gstExempt,
                      onQuantity: (q) => widget.onQuantity(i, q),
                    ),
                  ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: brand.glassBorder))),
            padding: EdgeInsets.fromLTRB(16, 12, 16, widget.till ? 18 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(children: [
                    money('Subtotal', formatNu(cart.subtotal)),
                    if (cart.discount > 0)
                      money(cart.discountLabel, '− ${formatNu(cart.discount)}', color: cart.discountFits ? brand.success : brand.danger),
                    if (cart.withGst) money('GST ${cart.gstRate}%', formatNu(cart.gst)),
                  ]),
                ),
                const SizedBox(height: 10),
                // What's to pay: the till's display in the dark; in the light a
                // quiet well, so the Charge key under it is the one dark bar.
                if (brand.isLight)
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: BoxDecoration(
                      color: LightColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: brand.glassBorder),
                    ),
                    child: totalRow(brand.muted, brand.ink),
                  )
                else
                  PosDisplay(
                    padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                    radius: 14,
                    child: totalRow(PosDisplay.soft(context), PosDisplay.strong(context)),
                  ),
                if (widget.till) ...[
                  const SizedBox(height: 12),
                  _ChargeButton(cart: cart, charging: widget.charging, onCharge: widget.onCharge),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Who the sale is for and its discount, each behind its own key: on the
/// ticket, and on Take payment for what was forgotten there.
class _SaleOptions extends StatefulWidget {
  final Cart cart;
  final TextEditingController discount;
  final bool percentOff;
  final TextEditingController name;
  final TextEditingController phone;
  final CounterMember? member;
  final String venueId;
  final bool enabled;

  /// Off while the customer is asked for elsewhere on the same page.
  final bool withCustomer;
  final bool checkPhone;
  final ValueChanged<CounterMember?> onMember;
  final void Function(String text, bool percent) onDiscount;
  final VoidCallback onTyped;

  const _SaleOptions({
    required this.cart,
    required this.discount,
    required this.percentOff,
    required this.name,
    required this.phone,
    required this.member,
    required this.venueId,
    required this.onMember,
    required this.onDiscount,
    required this.onTyped,
    this.enabled = true,
    this.withCustomer = true,
    this.checkPhone = false,
  });

  @override
  State<_SaleOptions> createState() => _SaleOptionsState();
}

class _SaleOptionsState extends State<_SaleOptions> {
  bool _customerOpen = false;
  bool _discountOpen = false;

  @override
  void didUpdateWidget(_SaleOptions old) {
    super.didUpdateWidget(old);
    // A new sale starts with both closed.
    if (widget.cart.isEmpty && !old.cart.isEmpty) {
      _discountOpen = false;
      if (widget.name.text.isEmpty && widget.phone.text.isEmpty && widget.member == null) _customerOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    final typed = widget.phone.text.trim();
    final name = widget.member?.fullName ??
        switch (widget.name.text.trim()) { '' => typed.isEmpty ? '' : formatPhone(Validators.normalizePhone(typed) ?? typed), final n => n };
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        if (widget.withCustomer) ...[
          Expanded(
            child: _OptionKey(
              icon: Icons.person_outline_rounded,
              label: name.isEmpty ? 'Add customer' : name,
              set: name.isNotEmpty,
              open: _customerOpen,
              onTap: widget.enabled ? () => setState(() => _customerOpen = !_customerOpen) : null,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: _OptionKey(
            icon: Icons.local_offer_outlined,
            label: cart.discount == 0
                ? 'Add discount'
                : '${cart.discountPercent > 0 ? '${cart.discountPercent}% · ' : ''}${formatNu(cart.discount)} off',
            set: cart.discount > 0,
            open: _discountOpen,
            onTap: widget.enabled ? () => setState(() => _discountOpen = !_discountOpen) : null,
          ),
        ),
      ]),
      const SizedBox(height: 12),
      AnimatedSize(
        duration: Motion.of(context, Motion.dropdown),
        curve: Motion.ease,
        alignment: Alignment.topCenter,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_customerOpen && widget.withCustomer)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: widget.member != null
                  ? _ChosenMember(member: widget.member!, onRemove: widget.enabled ? () => widget.onMember(null) : null)
                  : _CustomerFields(
                      venueId: widget.venueId,
                      name: widget.name,
                      phone: widget.phone,
                      enabled: widget.enabled,
                      checkPhone: widget.checkPhone,
                      onMember: widget.onMember,
                      onTyped: widget.onTyped,
                      onDone: () => setState(() => _customerOpen = false),
                    ),
            ),
          if (_discountOpen)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _DiscountField(cart: cart, controller: widget.discount, percent: widget.percentOff, onChanged: widget.onDiscount),
            ),
        ]),
      ),
    ]);
  }
}

/// A discount, by amount or by percentage of the subtotal.
class _DiscountField extends StatelessWidget {
  final Cart cart;
  final TextEditingController controller;
  final bool percent;
  final void Function(String text, bool percent) onChanged;

  const _DiscountField({required this.cart, required this.controller, required this.percent, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            key: const ValueKey('discount'),
            controller: controller,
            autofocus: controller.text.isEmpty,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(percent ? 3 : 8)],
            onChanged: (text) => onChanged(text, percent),
            decoration: InputDecoration(
              isDense: true,
              labelText: 'Discount',
              hintText: '0',
              prefixText: percent ? null : 'Nu. ',
              suffixText: percent ? '%' : null,
              helperText: percent && cart.discount > 0 && cart.discountFits ? '${formatNu(cart.discount)} off ${formatNu(cart.subtotal)}' : null,
              errorText: cart.discountFits ? null : "A discount can't take the whole price",
            ),
          ),
        ),
        const SizedBox(width: 8),
        for (final (label, isPercent) in const [('Nu.', false), ('%', true)])
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 4),
            child: ChoiceChip(
              label: Text(label),
              tooltip: isPercent ? 'Discount by percentage' : 'Discount by amount',
              showCheckmark: false,
              selected: percent == isPercent,
              // 100 off is not 100%: start again in the other.
              onSelected: (_) {
                if (percent == isPercent) return;
                controller.clear();
                onChanged('', isPercent);
              },
            ),
          ),
      ]);
}

/// A soft key on the ticket: who the sale is for, or its discount; tinted
/// once it's set, and opening its field below.
class _OptionKey extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool set;
  final bool open;
  final VoidCallback? onTap;

  const _OptionKey({required this.icon, required this.label, required this.set, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final active = set || open;
    final color = active ? brand.accentText : ink.heading;
    return Material(
      color: active ? brand.accent.withValues(alpha: brand.isLight ? 0.08 : 0.16) : ink.tint,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 12, right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: active ? brand.accent.withValues(alpha: 0.4) : brand.glassBorder),
          ),
          child: Row(children: [
            Icon(icon, size: 19, color: active ? brand.accentText : brand.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: color)),
            ),
            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: brand.muted),
          ]),
        ),
      ),
    );
  }
}

/// The member the sale is for: their name, card code and phone, and taking
/// them off it.
class _ChosenMember extends StatelessWidget {
  final CounterMember member;
  final VoidCallback? onRemove;

  const _ChosenMember({required this.member, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
      decoration: BoxDecoration(
        color: brand.accent.withValues(alpha: brand.isLight ? 0.06 : 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.accent.withValues(alpha: 0.4)),
      ),
      child: Row(children: [
        PosMonogram(name: member.fullName, lit: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(member.fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
            Text('Member · ${member.code} · ${formatPhone(member.phone)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: brand.muted)),
          ]),
        ),
        IconButton(tooltip: 'Remove member', icon: const Icon(Icons.close_rounded, size: 20), onPressed: onRemove),
      ]),
    );
  }
}

/// Who the sale is for: one of the organisation's members from a dropdown
/// (searched by name, card code or phone), or a walk-in's name and phone,
/// both optional. The phone is where the receipt can go on WhatsApp.
class _CustomerFields extends ConsumerWidget {
  final String venueId;
  final TextEditingController name;
  final TextEditingController phone;
  final bool enabled;

  /// A sale on credit: the name must be given.
  final bool needed;

  /// Says when the phone typed isn't one.
  final bool checkPhone;
  final ValueChanged<CounterMember?> onMember;
  final VoidCallback onTyped;
  final VoidCallback onDone;

  const _CustomerFields({
    required this.venueId,
    required this.name,
    required this.phone,
    required this.enabled,
    required this.onMember,
    required this.onTyped,
    required this.onDone,
    this.needed = false,
    this.checkPhone = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final found = ref.watch(counterMembersProvider(venueId));
    final members = found.valueOrNull ?? const <CounterMember>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchableDropdown<String>(
          options: [for (final m in members) DropdownOption(m.id, m.fullName, detail: '${m.code} · ${localPhone(m.phone)}')],
          onChanged: enabled && members.isNotEmpty
              ? (id) {
                  final m = members.where((m) => m.id == id).firstOrNull;
                  if (m != null) onMember(m);
                }
              : null,
          hint: found.isLoading
              ? 'Loading members…'
              : found.hasError
                  ? "Members couldn't load"
                  : members.isEmpty
                      ? 'No members yet'
                      : 'Choose a member',
          searchHint: 'Name, card code or phone',
          decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.badge_outlined, size: 20), labelText: 'Member'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Divider(color: brand.glassBorder)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text('or a walk-in customer', style: TextStyle(fontSize: 12, color: brand.muted, fontWeight: FontWeight.w600)),
            ),
            Expanded(child: Divider(color: brand.glassBorder)),
          ]),
        ),
        TextField(
          controller: name,
          enabled: enabled,
          maxLength: 100,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) => onTyped(),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
            labelText: needed ? 'Name *' : 'Name (optional)',
            counterText: '',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: phone,
          enabled: enabled,
          maxLength: 20,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.done,
          onChanged: (_) => onTyped(),
          onSubmitted: (_) => onDone(),
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.phone_outlined, size: 20),
            errorText: checkPhone && phone.text.trim().isNotEmpty && Validators.normalizePhone(phone.text.trim()) == null
                ? 'A phone number, e.g. 17123456'
                : null,
            labelText: 'Phone (optional)',
            helperText: 'Their receipt can go to it on WhatsApp.',
            counterText: '',
          ),
        ),
      ],
    );
  }
}

/// A ticket line: its name and price each, a stepper, and its total.
class _TicketLine extends StatelessWidget {
  final CartLine line;
  final bool enabled;
  final ValueChanged<int> onQuantity;

  /// GST is charged, but not on this line (it's exempt).
  final bool noGst;

  const _TicketLine({super.key, required this.line, required this.enabled, required this.onQuantity, this.noGst = false});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    const figures = [FontFeature.tabularFigures()];
    final last = line.quantity == 1;
    Widget step(IconData icon, String tip, int to, {Color? color}) => Tooltip(
          message: tip,
          child: InkWell(
            onTap: enabled ? () => onQuantity(to) : null,
            customBorder: const CircleBorder(),
            child: SizedBox(width: 34, height: 34, child: Icon(icon, size: 18, color: color ?? ink.heading)),
          ),
        );
    return FadeSlideIn(
      offset: 10,
      duration: Motion.dropdown,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(line.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ink.heading)),
              const SizedBox(height: 2),
              Text('${formatNu(line.price)} each${noGst ? ' · no GST' : ''}',
                  style: TextStyle(fontSize: 12.5, color: brand.muted, fontFeatures: figures)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: ink.tint,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: brand.glassBorder),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              step(last ? Icons.delete_outline_rounded : Icons.remove_rounded, last ? 'Take it off' : 'One less', line.quantity - 1,
                  color: last ? brand.danger : null),
              SizedBox(
                width: 28,
                child: Text('${line.quantity}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink.heading, fontFeatures: figures)),
              ),
              step(Icons.add_rounded, 'One more', line.quantity + 1),
            ]),
          ),
          SizedBox(
            width: 88,
            child: Text(formatNu(line.total),
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ink.heading, fontFeatures: figures)),
          ),
        ]),
      ),
    );
  }
}

class _ChargeButton extends StatelessWidget {
  final Cart cart;
  final bool charging;
  final VoidCallback onCharge;
  final bool compact;

  const _ChargeButton({required this.cart, required this.charging, required this.onCharge, this.compact = false});

  @override
  Widget build(BuildContext context) => PosPrimaryButton(
        label: cart.isEmpty ? 'Charge' : 'Charge ${formatNu(cart.total)}',
        icon: Icons.payments_rounded,
        // The app's standard button height; a little less on the phone's bar.
        height: compact ? 48 : 52,
        shortcut: _chargeKey.label,
        busy: charging,
        onPressed: cart.isEmpty || !cart.discountFits ? null : onCharge,
      );
}

/// On a phone, under the price list: how many items (tap to see the ticket,
/// or go back to the items), and Charge with the total.
class _TicketBar extends StatelessWidget {
  final Cart cart;
  final bool charging;
  final bool showingTicket;
  final VoidCallback onToggle;
  final VoidCallback onCharge;

  const _TicketBar({required this.cart, required this.charging, required this.showingTicket, required this.onToggle, required this.onCharge});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Container(
      decoration: BoxDecoration(
        color: ink.card,
        border: Border(top: BorderSide(color: brand.glassBorder)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: brand.isLight ? 0.06 : 0.3), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(children: [
            Expanded(
              flex: 2,
              child: Material(
                color: ink.tint,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: cart.isEmpty ? null : onToggle,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: brand.glassBorder)),
                    child: Row(children: [
                      Stack(clipBehavior: Clip.none, children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(color: ink.card, borderRadius: BorderRadius.circular(10), border: Border.all(color: brand.glassBorder)),
                          child: Icon(showingTicket ? Icons.grid_view_rounded : Icons.receipt_long_rounded, color: brand.accentText, size: 20),
                        ),
                        if (!cart.isEmpty)
                          Positioned(
                            right: -7,
                            top: -7,
                            child: PopIn(
                              key: ValueKey(cart.count),
                              child: Container(
                                constraints: const BoxConstraints(minWidth: 20),
                                height: 20,
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: brand.accent, borderRadius: BorderRadius.circular(10)),
                                child: Text('${cart.count}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white)),
                              ),
                            ),
                          ),
                      ]),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(
                            showingTicket ? 'Add more' : (cart.isEmpty ? 'Nothing yet' : 'See the sale'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: brand.muted),
                          ),
                          Text('${cart.count} ${cart.count == 1 ? 'item' : 'items'}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800, color: ink.heading)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(flex: 3, child: _ChargeButton(cart: cart, charging: charging, onCharge: onCharge, compact: true)),
          ]),
        ),
      ),
    );
  }
}

/// How the sale was paid, from [_PayDialog].
typedef _Payment = ({PaymentMethod method, String reference, int? cashGiven, CreditTerms? credit});

/// The ways to pay on [_PayDialog]'s keys: [split] is by more than one of
/// them, with what is left, if anything, on credit.
enum _PayWay {
  cash(PaymentMethod.cash, 'Cash'),
  bank(PaymentMethod.bank, 'Bank transfer'),
  credit(PaymentMethod.credit, 'Credit'),
  split(PaymentMethod.credit, 'Split payment'),
  other(PaymentMethod.other, 'Other');

  const _PayWay(this.method, this.label);
  final PaymentMethod method;
  final String label;

  IconData get icon => this == split ? Icons.call_split_rounded : methodIcon(method);
}

/// Taking the money, as a till does: the total, how they pay, then the cash
/// handed over on a number pad (or the keyboard) with quick notes and the
/// change to give, or the organisation's bank QR with the amount and the
/// journal number. At a computer the pad sits beside the total. Credit (pay
/// later), and a split with some left on credit, need the day it is to
/// be paid by and the customer, who owes it. The customer and a discount
/// forgotten on the ticket are added here, and stay on it.
class _PayDialog extends StatefulWidget {
  final String venueId;

  /// The ticket as it is now: what is changed here changes there.
  final Cart Function() cart;
  final CounterMember? Function() member;
  final bool Function() percentOff;
  final TextEditingController discount;
  final TextEditingController name;
  final TextEditingController phone;
  final ValueChanged<CounterMember?> onMember;
  final void Function(String text, bool percent) onDiscount;

  const _PayDialog({
    required this.venueId,
    required this.cart,
    required this.member,
    required this.percentOff,
    required this.discount,
    required this.name,
    required this.phone,
    required this.onMember,
    required this.onDiscount,
  });

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  _PayWay _way = _PayWay.cash;
  PaymentMethod get _method => _way.method;
  bool get _split => _way == _PayWay.split;

  /// A split's parts, by method; the day all on credit is due.
  CreditTerms _terms = const CreditTerms();
  DateTime? _dueOn;
  String _given = '';
  final _reference = TextEditingController();

  /// The window's own focus, where the cash is typed ([_onKey]).
  final _pad = FocusNode();
  bool _finished = false;

  Cart get _cart => widget.cart();
  int get _total => _cart.total;

  /// Who it is for: the member, or the walk-in's name.
  String? get _customer =>
      widget.member()?.fullName ?? (widget.name.text.trim().isEmpty ? null : widget.name.text.trim());

  /// Nobody was on the ticket: credit asks for them where it needs them, and
  /// keeps the fields there while they are typed.
  late final bool _cameWithout = _customer == null;
  bool get _askHere => _cameWithout && _onCredit;

  bool get _phoneWrong {
    final typed = widget.phone.text.trim();
    return widget.member() == null && typed.isNotEmpty && Validators.normalizePhone(typed) == null;
  }

  void _setMember(CounterMember? member) {
    widget.onMember(member);
    setState(() {});
  }
  int? get _cash => int.tryParse(_given);
  bool get _short => _method == PaymentMethod.cash && _cash != null && _cash! < _total;

  /// Some of it, or all, is to be paid later.
  bool get _onCredit => _split ? _terms.paid.isNotEmpty && _terms.restOf(_total) > 0 : _way == _PayWay.credit;

  /// Credit with nobody on the ticket to owe it.
  bool get _nobodyOwes => _onCredit && _customer == null;

  /// Something is still missing before the sale can be completed.
  bool get _notReady =>
      _short || _nobodyOwes || _phoneWrong || !_cart.discountFits || (_way == _PayWay.credit && _dueOn == null) || (_split && _terms.problemWith(_total) != null);

  @override
  void initState() {
    super.initState();
    _cameWithout; // As the ticket was when this opened.
  }

  @override
  void dispose() {
    _reference.dispose();
    _pad.dispose();
    super.dispose();
  }

  void _choose(_PayWay way) => setState(() {
        if (way != _way) _terms = const CreditTerms();
        _way = way;
      });

  void _tender(int amount) => setState(() => _given = '$amount');

  /// A key on the pad: digits, back one digit, or clear.
  void _key(String key) => setState(() {
        if (key == _Keypad.back) {
          _given = _given.isEmpty ? '' : _given.substring(0, _given.length - 1);
        } else if (key == _Keypad.clear) {
          _given = '';
        } else {
          final next = '$_given$key'.replaceFirst(RegExp(r'^0+(?=\d)'), '');
          if (next.length <= 8) _given = next;
        }
      });

  void _done() {
    if (_notReady || _finished) return;
    _finished = true;
    final cash = _method == PaymentMethod.cash;
    Navigator.pop<_Payment>(context, (
      method: _split ? _terms.methodOf(_total) : _method,
      reference: cash || (_split && !_onCredit) ? '' : _reference.text.trim(),
      cashGiven: cash ? _cash : null,
      credit: _split ? _terms : _onCredit ? CreditTerms(dueOn: _dueOn) : null,
    ));
  }

  /// Typing at a till: digits, Backspace and Delete on the cash; Enter completes.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_method != PaymentMethod.cash || event is KeyUpEvent) return KeyEventResult.ignored;
    // Typing in a field (the customer, the discount) is that field's.
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null && (focused.widget is EditableText || focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      _done();
    } else if (key == LogicalKeyboardKey.backspace) {
      _key(_Keypad.back);
    } else if (key == LogicalKeyboardKey.delete) {
      _key(_Keypad.clear);
    } else if (event.character != null && RegExp(r'^\d$').hasMatch(event.character!)) {
      _key(event.character!);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// At a computer, the width of the till's display down the left.
  static const _side = 270.0;

  String get _itemsNote {
    final cart = _cart;
    return '${cart.count} ${cart.count == 1 ? 'item' : 'items'}${cart.discount > 0 ? ' · ${formatNu(cart.discount)} off' : ''}'
        '${cart.withGst ? ' · incl. ${formatNu(cart.gst)} GST' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final header = Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Take payment', style: TextStyle(fontFamily: displayFont, fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: ink.heading)),
          if (wide) Text('Choose how they pay, then complete the sale.', style: TextStyle(fontSize: 12.5, color: brand.muted)),
        ]),
      ),
      IconButton(tooltip: 'Back to the sale', icon: const Icon(Icons.close_rounded, size: 20), visualDensity: VisualDensity.compact, onPressed: () => Navigator.pop(context)),
    ]);
    final options = _SaleOptions(
      cart: _cart,
      discount: widget.discount,
      percentOff: widget.percentOff(),
      name: widget.name,
      phone: widget.phone,
      member: widget.member(),
      venueId: widget.venueId,
      withCustomer: !_askHere,
      checkPhone: true,
      onMember: _setMember,
      onDiscount: (text, percent) {
        widget.onDiscount(text, percent);
        setState(() {});
      },
      onTyped: () => setState(() {}),
    );
    final details = AnimatedSize(
      duration: Motion.of(context, Motion.dropdown),
      curve: Motion.ease,
      alignment: Alignment.topCenter,
      child: _details(context, wide),
    );
    final complete = PosPrimaryButton(
      label: _way == _PayWay.credit ? 'Complete sale on credit' : 'Complete sale',
      icon: Icons.check_circle_rounded,
      height: wide ? 50 : 52,
      shortcut: _completeKey.label,
      onPressed: _notReady ? null : _done,
    );
    final window = Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: wide ? 24 : 12, vertical: wide ? 24 : 16),
      clipBehavior: Clip.antiAlias,
      child: Focus(
        focusNode: _pad,
        autofocus: true,
        onKeyEvent: _onKey,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 820 : 500),
          // The button stays at the bottom, whatever is open above it.
          child: wide
              // The till's display down the left (what's to pay and the
              // ticket), the ways to pay and the cash at the right.
              ? Stack(children: [
                  const Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _side,
                    child: PosDisplay(radius: null, padding: EdgeInsets.zero, child: SizedBox.expand()),
                  ),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: _side,
                      child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: _summary(context)),
                    ),
                    Expanded(
                      child: _pinned(
                        top: Padding(padding: const EdgeInsets.fromLTRB(20, 14, 12, 10), child: header),
                        bottom: Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 18), child: complete),
                        child: Padding(
                          // Room under the last keys for their edge.
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 3),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              options,
                              const PosEyebrow('HOW THEY PAY'),
                              const SizedBox(height: 8),
                              _methodKeys(columns: 5, height: 64),
                              const SizedBox(height: 14),
                              details,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ]),
                ])
              : _pinned(
                  bottom: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 16), child: complete),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        const SizedBox(height: 6),
                        _due(),
                        const SizedBox(height: 12),
                        options,
                        _methodKeys(columns: 2, height: 52),
                        const SizedBox(height: 12),
                        details,
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
    return PageShortcuts(
      shortcuts: [
        for (final w in _PayWay.values)
          PageShortcut(_payKeys[w.index], w.label, () {
            _choose(w);
            // Out of a field that may be gone, so cash can be typed at once.
            _pad.requestFocus();
          }),
        PageShortcut(_completeKey, 'Complete the sale', _notReady ? null : _done),
      ],
      child: window,
    );
  }

  /// [child], scrolling when it is too tall, with [top] and [bottom] always in view.
  Widget _pinned({required Widget child, required Widget bottom, Widget? top}) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (top != null) top,
        Flexible(child: SingleChildScrollView(child: child)),
        bottom,
      ]);

  /// At a computer, on the till's display: what's to pay, big, and the
  /// ticket under it (the first lines, then how many more).
  Widget _summary(BuildContext context) {
    final cart = _cart;
    final strong = PosDisplay.strong(context);
    final soft = PosDisplay.soft(context);
    final rule = Container(height: 1, color: PosDisplay.rule(context));
    const figures = [FontFeature.tabularFigures()];
    const shown = 6;
    Widget money(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(label, style: TextStyle(color: soft))),
            Text(value, style: TextStyle(fontWeight: FontWeight.w700, color: strong, fontFeatures: figures)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PosEyebrow('TO PAY', color: soft),
      const SizedBox(height: 6),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(formatNu(_total),
            maxLines: 1,
            style: TextStyle(fontFamily: displayFont, fontSize: 36, height: 1.05, fontWeight: FontWeight.w700, letterSpacing: -0.7, color: strong, fontFeatures: figures)),
      ),
      const SizedBox(height: 6),
      Text(_itemsNote, style: TextStyle(fontSize: 13, color: soft, fontFeatures: figures)),
      const SizedBox(height: 16),
      rule,
      const SizedBox(height: 12),
      for (final l in cart.lines.take(shown))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Container(
              constraints: const BoxConstraints(minWidth: 28),
              height: 24,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Text('${l.quantity}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: strong, fontFeatures: figures)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: strong)),
            ),
            const SizedBox(width: 10),
            Text(formatNu(l.total), style: TextStyle(fontWeight: FontWeight.w700, color: strong, fontFeatures: figures)),
          ]),
        ),
      if (cart.lines.length > shown)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('and ${cart.lines.length - shown} more', style: TextStyle(color: soft)),
        ),
      if (cart.discount > 0 || cart.withGst) ...[
        const SizedBox(height: 12),
        rule,
        const SizedBox(height: 10),
        money('Subtotal', formatNu(cart.subtotal)),
        if (cart.discount > 0) money(cart.discountLabel, '− ${formatNu(cart.discount)}'),
        if (cart.withGst) money('GST ${cart.gstRate}%', formatNu(cart.gst)),
      ],
    ]);
  }

  /// On a phone: what's to pay, on the till's display.
  Widget _due() {
    final soft = PosDisplay.soft(context);
    return PosDisplay(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            PosEyebrow('TO PAY', color: soft),
            const SizedBox(height: 2),
            Text(_itemsNote, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: soft)),
          ]),
        ),
        const SizedBox(width: 12),
        Text(formatNu(_total),
            style: TextStyle(
                fontFamily: displayFont,
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.25,
                color: PosDisplay.strong(context),
                fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }

  Widget _methodKeys({required int columns, required double height}) => LayoutBuilder(builder: (context, c) {
        const gap = 8.0;
        final width = (c.maxWidth - (columns - 1) * gap) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final w in _PayWay.values)
            _MethodTile(way: w, width: width, height: height, selected: _way == w, onTap: () => _choose(w)),
        ]);
      });

  Widget _details(BuildContext context, bool wide) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    if (_method == PaymentMethod.cash) {
      final cash = _cash;
      final tone = _short ? brand.danger : brand.success;
      final notes = [null, ...quickCash(_total)];
      Widget figure(String label, String value, Color color) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: brand.muted)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontFamily: displayFont,
                      fontSize: 23,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]);
      return Column(
        key: const ValueKey('cash'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The till's display: the cash handed over, and beside it the change
          // (or what is still to pay), always there so nothing moves while typing.
          AnimatedContainer(
            duration: Motion.of(context, Motion.hover),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: ink.tint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cash == null ? brand.glassBorder : brand.accent.withValues(alpha: 0.55)),
            ),
            child: Row(children: [
              Expanded(child: figure('Cash received', formatNu(cash ?? 0), cash == null ? brand.muted : ink.heading)),
              Container(width: 1, height: 36, margin: const EdgeInsets.symmetric(horizontal: 14), color: brand.glassBorder),
              Expanded(
                child: figure(_short ? 'Still to pay' : 'Change to give', cash == null ? '–' : formatNu((cash - _total).abs()),
                    cash == null ? brand.muted : brand.readable(tone)),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            for (final (i, a) in notes.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _NoteKey(
                  label: a == null ? 'Exact' : formatNu(a),
                  note: wide,
                  selected: cash != null && cash == (a ?? _total),
                  onTap: () => _tender(a ?? _total),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          _Keypad(keyHeight: wide ? 42 : 44, onKey: _key),
        ],
      );
    }
    final reference = TextField(
      controller: _reference,
      maxLength: 100,
      decoration: InputDecoration(
        labelText: switch (_method) {
          PaymentMethod.bank => 'Journal number',
          PaymentMethod.credit => 'Note (optional)',
          _ => 'Reference',
        },
        hintText: _method == PaymentMethod.credit ? 'e.g. Pays on Friday' : null,
        helperText: _method == PaymentMethod.other || _method == PaymentMethod.credit
            ? null
            : 'From the payment message on their phone',
        counterText: '',
      ),
    );
    if (_method == PaymentMethod.other) return KeyedSubtree(key: const ValueKey('other'), child: reference);
    if (_method == PaymentMethod.credit) {
      final tone = _nobodyOwes ? brand.danger : brand.warning;
      return Column(
        key: ValueKey(_way),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_split)
            SplitPaymentFields(
              total: _total,
              bankQr: (part) => PayQrPanel(venueId: widget.venueId, amount: part, size: wide ? 170 : 150),
              restText: (rest) =>
                  '${_customer ?? 'The customer'} pays ${formatNu(rest)} later. It shows as owed in Receipts until it is marked paid.',
              onChanged: (terms) => setState(() => _terms = terms),
            ),
          if (_split && _nobodyOwes) const SizedBox(height: 14),
          if (!_split || _nobodyOwes) Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 16, 10),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: brand.isLight ? 0.08 : 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tone.withValues(alpha: 0.3)),
            ),
            child: Row(children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: tone.withValues(alpha: brand.isLight ? 0.14 : 0.22), borderRadius: BorderRadius.circular(10)),
                child: Icon(_nobodyOwes ? Icons.person_add_alt_rounded : Icons.schedule_rounded, size: 20, color: brand.readable(tone)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _nobodyOwes
                      ? 'Choose the member or type a name: a sale on credit needs who owes it.'
                      : '$_customer pays ${formatNu(_total)} later. It shows as owed in Receipts until it is marked paid.',
                  style: TextStyle(fontWeight: FontWeight.w600, color: brand.readable(tone)),
                ),
              ),
            ]),
          ),
          if (_askHere) ...[
            const SizedBox(height: 14),
            widget.member() != null
                ? _ChosenMember(member: widget.member()!, onRemove: () => _setMember(null))
                : _CustomerFields(
                    venueId: widget.venueId,
                    name: widget.name,
                    phone: widget.phone,
                    enabled: true,
                    needed: true,
                    checkPhone: true,
                    onMember: _setMember,
                    onTyped: () => setState(() {}),
                    onDone: () => FocusScope.of(context).unfocus(),
                  ),
          ],
          if (!_split) ...[
            const SizedBox(height: 14),
            CreditDueField(value: _dueOn, onChanged: (d) => setState(() => _dueOn = d)),
          ],
          if (_onCredit) ...[const SizedBox(height: 14), reference],
        ],
      );
    }
    return Column(
      key: ValueKey(_method),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PayQrPanel(venueId: widget.venueId, amount: _total, size: wide ? 190 : 170),
        const SizedBox(height: 14),
        reference,
      ],
    );
  }
}

/// A way to pay, as a big key: plain, outlined in the theme's colour when
/// chosen; icon and name side by side when the key is short.
class _MethodTile extends StatelessWidget {
  final _PayWay way;
  final double width;
  final double height;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTile({required this.way, required this.width, required this.height, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final tone = brand.accent;
    final short = height < 60;
    final icon = AnimatedContainer(
      duration: Motion.of(context, Motion.hover),
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        gradient: selected ? posKeyFill(brand) : null,
        color: selected ? null : ink.tint,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(way.icon, size: 17, color: selected ? Colors.white : brand.muted),
    );
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(way.label,
          maxLines: 1, style: TextStyle(fontSize: short ? 14 : 12.5, fontWeight: FontWeight.w700, color: selected ? brand.accentText : ink.heading)),
    );
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: brand.isLight && !selected ? brand.cardShadow : null),
        child: Material(
          color: selected ? tone.withValues(alpha: brand.isLight ? 0.06 : 0.14) : ink.card,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.hover),
              padding: EdgeInsets.symmetric(horizontal: short ? 10 : 6),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: selected ? tone : brand.glassBorder, width: selected ? 1.5 : 1),
              ),
              child: short
                  ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [icon, const SizedBox(width: 10), Flexible(child: label)])
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      // Its keys beside the icon, at a computer.
                      if (ShortcutHint.shows(context))
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(width: 8), Keycaps(_payKeys[way.index].label)]),
                        )
                      else
                        icon,
                      const SizedBox(height: 5),
                      label,
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A quick amount of cash: exact, or the next note up; a banknote beside it
/// when there's room ([note]).
class _NoteKey extends StatelessWidget {
  final String label;
  final bool note;
  final bool selected;
  final VoidCallback onTap;

  const _NoteKey({required this.label, required this.note, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    return Material(
      color: selected ? brand.accent.withValues(alpha: brand.isLight ? 0.08 : 0.2) : ink.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.hover),
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? brand.accent : brand.fieldBorder, width: selected ? 1.5 : 1),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (note) ...[
                Icon(Icons.payments_outlined, size: 16, color: selected ? brand.accentText : brand.muted),
                const SizedBox(width: 6),
              ],
              Text(label,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700, color: selected ? brand.accentText : ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A till's number pad: 1 to 9, 00, 0 and back (held, it clears).
class _Keypad extends StatelessWidget {
  static const back = 'back';
  static const clear = 'clear';
  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['00', '0', back],
  ];

  final double keyHeight;
  final ValueChanged<String> onKey;

  const _Keypad({required this.keyHeight, required this.onKey});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final ink = ConsoleInk.of(context);
    final light = brand.isLight;
    // Raised like a till's keys: white on a firmer edge below, in the light.
    Widget key(String k) => DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: light
                ? [
                    BoxShadow(color: brand.fieldBorder, offset: const Offset(0, 1)),
                    BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 4)),
                  ]
                : null,
          ),
          child: Material(
            // Back is the odd one out: flat and quiet, not a number.
            color: light && k != back ? ink.card : ink.tint,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                HapticFeedback.selectionClick();
                onKey(k);
              },
              onLongPress: k == back ? () => onKey(clear) : null,
              child: Container(
                height: keyHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: brand.glassBorder)),
                child: k == back
                    ? Tooltip(message: 'Back a digit (hold to clear)', child: Icon(Icons.backspace_outlined, size: 19, color: brand.muted))
                    : Text(k,
                        style: TextStyle(
                            fontFamily: displayFont,
                            fontSize: 18, fontWeight: FontWeight.w700, color: ink.heading, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
          ),
        );
    return Column(children: [
      for (final (i, row) in _rows.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        Row(children: [
          for (final (j, k) in row.indexed) ...[
            if (j > 0) const SizedBox(width: 8),
            Expanded(child: key(k)),
          ],
        ]),
      ],
    ]);
  }
}

/// Something not on the price list: its name, price and how many, and with
/// GST charged, whether it is exempt.
class _CustomLineDialog extends StatefulWidget {
  final bool withGst;

  const _CustomLineDialog({this.withGst = false});

  @override
  State<_CustomLineDialog> createState() => _CustomLineDialogState();
}

class _CustomLineDialogState extends State<_CustomLineDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  bool _noGst = false;

  @override
  void dispose() {
    for (final c in [_name, _price, _quantity]) {
      c.dispose();
    }
    super.dispose();
  }

  void _add() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      CartLine(
          name: _name.text.trim(),
          price: int.parse(_price.text.trim()),
          quantity: int.parse(_quantity.text.trim()),
          gstExempt: widget.withGst && _noGst),
    );
  }

  /// One more or one less, from 1 to 1,000.
  void _step(int by) => setState(() => _quantity.text = '${((int.tryParse(_quantity.text.trim()) ?? 1) + by).clamp(1, 1000)}');

  @override
  Widget build(BuildContext context) {
    final quantity = int.tryParse(_quantity.text.trim()) ?? 1;
    return PosDialog(
      icon: Icons.add_rounded,
      title: 'Something else',
      subtitle: "Not in Items & stock: say what it is and what it costs. It's sold this once.",
      width: 440,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        PosPrimaryButton(label: 'Add to sale', submits: true, expand: false, height: 48, onPressed: _add),
      ],
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'What is it? *', hintText: 'A swim cap, a locker for the day...'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Name what you are selling' : null,
            ),
            const SizedBox(height: 4),
            MoneyField(controller: _price, label: 'Price *', min: 1, large: true),
            const SizedBox(height: 16),
            // How many, with a till's minus and plus either side.
            TextFormField(
              controller: _quantity,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontFamily: displayFont, fontSize: 20, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()]),
              onChanged: (_) => setState(() {}),
              onFieldSubmitted: (_) => _add(),
              decoration: InputDecoration(
                labelText: 'How many *',
                prefixIcon: IconButton(tooltip: 'One less', icon: const Icon(Icons.remove_rounded), onPressed: quantity > 1 ? () => _step(-1) : null),
                suffixIcon: IconButton(tooltip: 'One more', icon: const Icon(Icons.add_rounded), onPressed: () => _step(1)),
              ),
              validator: (v) => Validators.wholeNumber(v, min: 1, max: 1000, what: 'How many'),
            ),
            if (widget.withGst) ...[
              const SizedBox(height: 14),
              NoGstSwitch(value: _noGst, onChanged: (v) => setState(() => _noGst = v)),
            ],
          ],
        ),
      ),
    );
  }
}
