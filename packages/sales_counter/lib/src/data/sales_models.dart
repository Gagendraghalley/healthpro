import 'package:health_pro_core/health_pro_core.dart';

/// app_modules.key of Sales & counter (20261210000001_sales_counter.sql). Its
/// payments carry it as their module_key.
const salesModuleKey = 'sales_counter';

/// One thing on an organisation's price list: a product or a service.
class SalesItem {
  final String id;
  final String venueId;
  final String name;
  final String? category;
  final int price;
  final bool isActive;

  const SalesItem({
    required this.id,
    required this.venueId,
    required this.name,
    required this.price,
    this.category,
    this.isActive = true,
  });

  factory SalesItem.fromJson(Map<String, dynamic> json) => SalesItem(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        name: json['name'] as String,
        category: json['category'] as String?,
        price: (json['price'] as num).toInt(),
        isActive: json['is_active'] as bool? ?? true,
      );

  /// What sales_save_item takes.
  static Map<String, dynamic> details({required String name, String? category, required int price, bool isActive = true}) =>
      {'name': name.trim(), 'category': category?.trim() ?? '', 'price': price, 'is_active': isActive};
}

/// The price list by category (no category last, as 'Other'), each A to Z.
Map<String, List<SalesItem>> itemsByCategory(Iterable<SalesItem> items) {
  final groups = <String, List<SalesItem>>{};
  for (final i in items) {
    final c = (i.category ?? '').trim();
    groups.putIfAbsent(c.isEmpty ? 'Other' : c, () => []).add(i);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) => a == 'Other' ? 1 : (b == 'Other' ? -1 : a.toLowerCase().compareTo(b.toLowerCase())));
  return {
    for (final k in keys) k: groups[k]!..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  };
}

/// A line of a sale: the item's name and price as they were then.
class SaleLine {
  final String? itemId;
  final String name;
  final int unitPrice;
  final int quantity;

  const SaleLine({required this.name, required this.unitPrice, required this.quantity, this.itemId});

  int get total => unitPrice * quantity;

  factory SaleLine.fromJson(Map<String, dynamic> json) => SaleLine(
        itemId: json['item_id'] as String?,
        name: json['name'] as String,
        unitPrice: (json['unit_price'] as num).toInt(),
        quantity: (json['quantity'] as num).toInt(),
      );
}

/// A sale at the counter, its lines, and who sold it.
class Sale {
  final String id;
  final String venueId;
  final String shiftId;
  final int? receiptNo;
  final String? customerName;

  /// The organisation's member it was sold to; where its receipt goes.
  final String? memberId;
  final String? customerPhone;
  final int subtotal;
  final int discount;
  final int total;
  final PaymentMethod method;
  final String? reference;
  final bool isVoided;
  final String? voidReason;
  final DateTime? voidedAt;
  final String? soldBy;
  final String? sellerName;
  final DateTime createdAt;
  final List<SaleLine> lines;

  /// On credit: when it was paid, how and its reference (null while owed).
  final DateTime? creditPaidAt;
  final PaymentMethod? creditPaidMethod;
  final String? creditPaidReference;

  /// Its payment (payments.id), to mark a credit paid.
  final String? paymentId;

  const Sale({
    required this.id,
    required this.venueId,
    required this.shiftId,
    required this.subtotal,
    required this.total,
    required this.method,
    required this.createdAt,
    this.discount = 0,
    this.receiptNo,
    this.customerName,
    this.memberId,
    this.customerPhone,
    this.reference,
    this.isVoided = false,
    this.voidReason,
    this.voidedAt,
    this.soldBy,
    this.sellerName,
    this.lines = const [],
    this.creditPaidAt,
    this.creditPaidMethod,
    this.creditPaidReference,
    this.paymentId,
  });

  bool get onCredit => method == PaymentMethod.credit;

  /// On credit, not paid yet and not voided.
  bool get isOwed => onCredit && !isVoided && creditPaidAt == null;

  /// How it was paid, in a list: 'Credit · owed' until a credit is paid.
  String get methodText => !onCredit ? method.label : (isOwed ? 'Credit · owed' : 'Credit · paid');

  /// '12 Dec 2026, by Cash': when and how a credit was paid.
  String? get creditPaidLine => creditPaidAt == null
      ? null
      : '${formatDate(BhutanTime.toBhutan(creditPaidAt!))}, by ${creditPaidMethod?.label ?? 'Other'}'
          '${creditPaidReference == null ? '' : ' (Ref. $creditPaidReference)'}';

  /// '3 items' or 'Day pass' or 'Bottled water and 2 more'.
  String get summary {
    if (lines.isEmpty) return 'Sale';
    if (lines.length == 1) return lines.first.quantity == 1 ? lines.first.name : '${lines.first.quantity} × ${lines.first.name}';
    return '${lines.first.name} and ${lines.length - 1} more';
  }

  int get itemCount => lines.fold(0, (n, l) => n + l.quantity);

  /// A sales row with `lines:sale_lines(*)` and `seller:profiles!sales_sold_by_fkey(full_name)`.
  factory Sale.fromJson(Map<String, dynamic> json) => Sale(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        shiftId: json['shift_id'] as String,
        receiptNo: (json['receipt_no'] as num?)?.toInt(),
        customerName: json['customer_name'] as String?,
        memberId: json['member_id'] as String?,
        customerPhone: json['customer_phone'] as String?,
        subtotal: (json['subtotal'] as num).toInt(),
        discount: (json['discount'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num).toInt(),
        method: PaymentMethod.from(json['method'] as String),
        reference: json['reference'] as String?,
        isVoided: json['status'] == 'voided',
        voidReason: json['void_reason'] as String?,
        voidedAt: json['voided_at'] == null ? null : DateTime.parse(json['voided_at'] as String),
        soldBy: json['sold_by'] as String?,
        sellerName: (json['seller'] as Map<String, dynamic>?)?['full_name'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        lines: [for (final l in (json['lines'] as List? ?? const [])) SaleLine.fromJson(l as Map<String, dynamic>)],
        creditPaidAt: json['credit_paid_at'] == null ? null : DateTime.parse(json['credit_paid_at'] as String),
        creditPaidMethod: json['credit_paid_method'] == null ? null : PaymentMethod.from(json['credit_paid_method'] as String),
        creditPaidReference: json['credit_paid_reference'] as String?,
        paymentId: json['payment_id'] as String?,
      );
}

/// One person's time at the counter.
class SalesShift {
  final String id;
  final String venueId;
  final String? openedBy;
  final String? openerName;
  final DateTime openedAt;
  final int openingCash;
  final DateTime? closedAt;
  final String? closerName;
  final int? expectedCash;
  final int? countedCash;
  final String? note;

  /// Credit paid in cash into this drawer (credit_cash(shift)).
  final int creditCash;

  const SalesShift({
    required this.id,
    required this.venueId,
    required this.openedAt,
    required this.openingCash,
    this.openedBy,
    this.openerName,
    this.closedAt,
    this.closerName,
    this.expectedCash,
    this.countedCash,
    this.note,
    this.creditCash = 0,
  });

  bool get isOpen => closedAt == null;

  /// Counted less expected, once closed: below 0 when cash was short.
  int? get difference => countedCash == null || expectedCash == null ? null : countedCash! - expectedCash!;

  /// A sales_shifts row with `opener:profiles!sales_shifts_opened_by_fkey(full_name)` and
  /// `closer:profiles!sales_shifts_closed_by_fkey(full_name)`.
  factory SalesShift.fromJson(Map<String, dynamic> json) => SalesShift(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        openedBy: json['opened_by'] as String?,
        openerName: (json['opener'] as Map<String, dynamic>?)?['full_name'] as String?,
        openedAt: DateTime.parse(json['opened_at'] as String),
        openingCash: (json['opening_cash'] as num).toInt(),
        closedAt: json['closed_at'] == null ? null : DateTime.parse(json['closed_at'] as String),
        closerName: (json['closer'] as Map<String, dynamic>?)?['full_name'] as String?,
        expectedCash: (json['expected_cash'] as num?)?.toInt(),
        countedCash: (json['counted_cash'] as num?)?.toInt(),
        note: json['note'] as String?,
        creditCash: (json['credit_cash'] as num?)?.toInt() ?? 0,
      );
}

/// The cash an open shift should hold: what it started with, its cash
/// sales (voided ones gave the money back) and credit paid in cash into it.
/// As sales_expected_cash() works it out.
int expectedCash(SalesShift shift, Iterable<Sale> sales) =>
    shift.openingCash +
    shift.creditCash +
    sales.where((s) => s.shiftId == shift.id && !s.isVoided && s.method == PaymentMethod.cash).fold(0, (n, s) => n + s.total);

// ─── The cart ──────────────────────────────────────────────────────────────

/// A line in the counter's cart, before it's sold.
class CartLine {
  /// From the price list; null for something typed in.
  final String? itemId;
  final String name;
  final int price;
  final int quantity;

  const CartLine({required this.name, required this.price, required this.quantity, this.itemId});

  int get total => price * quantity;

  CartLine withQuantity(int q) => CartLine(itemId: itemId, name: name, price: price, quantity: q);

  /// For sales_record_sale: the database prices list items itself.
  Map<String, dynamic> toJson() =>
      itemId != null ? {'item_id': itemId, 'quantity': quantity} : {'name': name, 'price': price, 'quantity': quantity};
}

/// What's being rung up at the counter.
class Cart {
  final List<CartLine> lines;
  final int discount;

  const Cart({this.lines = const [], this.discount = 0});

  static const empty = Cart();

  bool get isEmpty => lines.isEmpty;
  int get subtotal => lines.fold(0, (n, l) => n + l.total);
  int get count => lines.fold(0, (n, l) => n + l.quantity);

  /// What they pay: never below 0 (the database refuses a discount of it all).
  int get total => subtotal - discount < 0 ? 0 : subtotal - discount;

  /// One more of [item]: its line grows, or a new line.
  Cart add(SalesItem item) {
    final i = lines.indexWhere((l) => l.itemId == item.id);
    if (i < 0) return Cart(lines: [...lines, CartLine(itemId: item.id, name: item.name, price: item.price, quantity: 1)], discount: discount);
    return setQuantity(i, lines[i].quantity + 1);
  }

  /// Something not on the price list.
  Cart addCustom(String name, int price, {int quantity = 1}) =>
      Cart(lines: [...lines, CartLine(name: name.trim(), price: price, quantity: quantity)], discount: discount);

  /// Line [index] to [quantity]; 0 or less takes it out.
  Cart setQuantity(int index, int quantity) {
    final next = [...lines];
    if (quantity <= 0) {
      next.removeAt(index);
    } else {
      next[index] = next[index].withQuantity(quantity > 1000 ? 1000 : quantity);
    }
    return Cart(lines: next, discount: next.isEmpty ? 0 : discount);
  }

  Cart withDiscount(int amount) => Cart(lines: lines, discount: amount < 0 ? 0 : amount);

  /// The discount leaves something to pay.
  bool get discountFits => discount < subtotal || (discount == 0 && subtotal == 0);
}

/// The notes a customer is likely to hand over for [total], above it: the
/// next round Nu. 50, 100, 500 and 1,000, at most [count]. Exact is apart.
List<int> quickCash(int total, {int count = 3}) {
  if (total <= 0) return const [];
  final amounts = <int>{
    for (final note in const [50, 100, 500, 1000]) ((total + note - 1) ~/ note) * note,
    (total ~/ 1000 + 1) * 1000,
  }..removeWhere((a) => a <= total);
  return (amounts.toList()..sort()).take(count).toList();
}

/// Where the organisation is paid by QR: the bank-issued QR image and the
/// account it pays into, as the owner set them in Membership settings
/// (gym_settings, readable by anyone signed in; the image is in the public
/// gym-payment-qr bucket). Read only: Sales & counter never changes them.
class CounterPayQr {
  final String? qrImageUrl;
  final String bankName;
  final String accountNumber;
  final String accountName;

  const CounterPayQr({this.qrImageUrl, this.bankName = '', this.accountNumber = '', this.accountName = ''});

  bool get hasImage => qrImageUrl != null && qrImageUrl!.isNotEmpty;
  bool get hasAccount => accountNumber.isNotEmpty;

  /// '2001 2345 6789': easier to read out and type.
  String get spacedNumber => accountNumber.replaceAllMapped(RegExp(r'.{4}(?=.)'), (m) => '${m[0]} ');

  /// From a gym_settings row; [imageUrl] turns its payment_qr_path into a link. Null when there's neither.
  static CounterPayQr? fromSettings(Map<String, dynamic>? row, String? Function(String path) imageUrl) {
    if (row == null) return null;
    final path = (row['payment_qr_path'] as String?)?.trim() ?? '';
    final pay = CounterPayQr(
      qrImageUrl: path.isEmpty ? null : imageUrl(path),
      bankName: (row['bank_name'] as String?)?.trim() ?? '',
      accountNumber: (row['account_number'] as String?)?.trim() ?? '',
      accountName: (row['account_name'] as String?)?.trim() ?? '',
    );
    return pay.hasImage || pay.hasAccount ? pay : null;
  }
}

/// 'Pema' from 'Pema Dema'.
String firstWord(String name) => name.trim().split(RegExp(r'\s+')).first;

/// A Bhutan number as people say it ('17123456'); any other as it is.
String localPhone(String phone) => phone.startsWith('+975') ? phone.substring(4) : phone;

/// One of the organisation's members, chosen at the till to sell to
/// (sales_members): their receipt can go to their phone.
class CounterMember {
  final String id;
  final String fullName;
  final String code;
  final String phone;

  const CounterMember({required this.id, required this.fullName, required this.code, required this.phone});

  factory CounterMember.fromJson(Map<String, dynamic> json) => CounterMember(
        id: json['id'] as String,
        fullName: json['full_name'] as String,
        code: json['code'] as String,
        phone: json['phone'] as String,
      );
}

/// [sale]'s receipt from [place] as a WhatsApp message, laid out as the
/// printed one: the place, its number and date, the customer, each line, the
/// sums, the total, how it was paid and a thank-you.
String saleMessage(String place, Sale sale) {
  const rule = '------------------------------';
  return [
    '*$place*',
    'Sales receipt${sale.receiptNo == null ? '' : ' No. ${sale.receiptNo}'}',
    '${formatDate(BhutanTime.toBhutan(sale.createdAt))}, ${formatTime(sale.createdAt)}',
    if (sale.customerName != null) 'Customer: ${sale.customerName}',
    rule,
    for (final l in sale.lines) '${l.name}\n   ${l.quantity} × ${formatNu(l.unitPrice)} = ${formatNu(l.total)}',
    rule,
    if (sale.discount > 0) ...['Subtotal: ${formatNu(sale.subtotal)}', 'Discount: -${formatNu(sale.discount)}'],
    '*TOTAL: ${formatNu(sale.total)}*${sale.isVoided ? ' (voided)' : ''}',
    if (sale.onCredit) ...[
      'On credit${sale.reference == null ? '' : ' (${sale.reference})'}',
      sale.creditPaidLine == null ? (sale.isVoided ? '' : '*To pay: ${formatNu(sale.total)}*') : 'Paid: ${sale.creditPaidLine}',
    ] else
      'Paid by: ${sale.method.label}${sale.reference == null ? '' : ' (Ref. ${sale.reference})'}',
    rule,
    'Thank you! Please come again.',
  ].join('\n');
}

/// [sale]'s receipt from [place] (how to reach it: [contact]) as this
/// device's receipt printer prints it; [cashGiven] (just rung up, in cash)
/// adds the cash and change.
PrintedReceipt salePrinted(String place, Sale sale, {int? cashGiven, String? contact}) => PrintedReceipt(
      place: place,
      contact: contact,
      title: 'Sales receipt',
      number: sale.receiptNo == null ? '-' : '${sale.receiptNo}',
      at: sale.createdAt,
      details: [
        if (sale.sellerName != null) ('Cashier', firstWord(sale.sellerName!)),
        if (sale.customerName != null) ('Customer', sale.customerName!),
        if (sale.customerPhone != null) ('Phone', localPhone(sale.customerPhone!)),
      ],
      items: [for (final l in sale.lines) (name: l.name, quantity: l.quantity, unitPrice: l.unitPrice)],
      sums: sale.discount > 0 ? [('Subtotal', formatNu(sale.subtotal)), ('Discount', '- ${formatNu(sale.discount)}')] : const [],
      total: sale.total,
      payment: [
        ('Paid with', sale.onCredit ? 'Credit (pay later)' : sale.method.label),
        if (sale.reference != null) (sale.onCredit ? 'Note' : 'Reference', sale.reference!),
        if (sale.creditPaidLine != null) ('Credit paid', sale.creditPaidLine!),
        if (sale.isOwed) ('To pay', formatNu(sale.total)),
        if (cashGiven != null && cashGiven >= sale.total && sale.method == PaymentMethod.cash && !sale.isVoided) ...[
          ('Cash received', formatNu(cashGiven)),
          ('Change', formatNu(cashGiven - sale.total)),
        ],
      ],
      note: sale.isVoided ? 'Voided${sale.voidReason == null ? '' : ': ${sale.voidReason}'}' : null,
    );

// ─── Reports ───────────────────────────────────────────────────────────────

/// The periods the sales pages look at, to [today] (Bhutan dates).
enum SalesPeriod {
  today('Today', 'today'),
  week('7D', 'the last 7 days'),
  month('Month', 'this month'),
  quarter('90D', 'the last 90 days');

  const SalesPeriod(this.label, this.description);

  /// On the period picker.
  final String label;
  final String description;

  /// Its first day.
  DateTime from(DateTime today) => switch (this) {
        SalesPeriod.today => today,
        SalesPeriod.week => DateTime(today.year, today.month, today.day - 6),
        SalesPeriod.month => DateTime(today.year, today.month, 1),
        SalesPeriod.quarter => DateTime(today.year, today.month, today.day - 89),
      };
}

/// One item's sales in a period.
class ItemSales {
  final String name;
  final int quantity;
  final int amount;

  const ItemSales({required this.name, required this.quantity, required this.amount});
}

/// Sales added up: voided ones are counted apart and left out of the rest.
class SalesSummary {
  final int total;
  final int count;
  final int discounts;
  final int voided;
  final Map<PaymentMethod, int> byMethod;

  /// Best sellers first, by takings.
  final List<ItemSales> items;

  /// What of the sales on credit is not paid yet.
  final int owed;

  const SalesSummary({
    required this.total,
    required this.count,
    required this.discounts,
    required this.voided,
    required this.byMethod,
    required this.items,
    this.owed = 0,
  });

  int get average => count == 0 ? 0 : (total / count).round();
}

SalesSummary summarizeSales(Iterable<Sale> sales) {
  var total = 0;
  var count = 0;
  var discounts = 0;
  var voided = 0;
  var owed = 0;
  final byMethod = <PaymentMethod, int>{};
  final items = <String, (int, int)>{};
  for (final s in sales) {
    if (s.isVoided) {
      voided++;
      continue;
    }
    total += s.total;
    count++;
    discounts += s.discount;
    byMethod[s.method] = (byMethod[s.method] ?? 0) + s.total;
    if (s.isOwed) owed += s.total;
    for (final l in s.lines) {
      final (q, a) = items[l.name] ?? (0, 0);
      items[l.name] = (q + l.quantity, a + l.total);
    }
  }
  final ranked = [for (final e in items.entries) ItemSales(name: e.key, quantity: e.value.$1, amount: e.value.$2)]
    ..sort((a, b) => b.amount != a.amount ? b.amount.compareTo(a.amount) : a.name.compareTo(b.name));
  return SalesSummary(
      total: total, count: count, discounts: discounts, voided: voided, byMethod: byMethod, items: ranked, owed: owed);
}

/// Sales (not voided) in [from] to [to] (Bhutan dates, both included).
Iterable<Sale> salesBetween(Iterable<Sale> sales, DateTime from, DateTime to) => sales.where((s) {
      final day = BhutanTime.dateOnly(BhutanTime.toBhutan(s.createdAt));
      return !day.isBefore(from) && !day.isAfter(to);
    });

/// Takings on each of the [days] days to [today], oldest first.
List<int> dailyTakings(Iterable<Sale> sales, DateTime today, int days) {
  final totals = List.filled(days, 0);
  final first = DateTime(today.year, today.month, today.day - (days - 1));
  for (final s in sales) {
    if (s.isVoided) continue;
    final i = BhutanTime.daysBetween(first, BhutanTime.dateOnly(BhutanTime.toBhutan(s.createdAt)));
    if (i >= 0 && i < days) totals[i] += s.total;
  }
  return totals;
}

/// The signed-in person's own cash drawer PIN at an organisation
/// (20261210000002_sales_drawer_pins.sql): whether the owner has set it, and
/// until when it's locked after too many wrong tries.
class DrawerPinStatus {
  final bool isSet;
  final DateTime? lockedUntil;

  const DrawerPinStatus({required this.isSet, this.lockedUntil});

  factory DrawerPinStatus.fromJson(Map<String, dynamic> json) => DrawerPinStatus(
        isSet: json['set'] == true,
        lockedUntil: json['locked_until'] == null ? null : DateTime.parse(json['locked_until'] as String),
      );

  bool get isLocked => lockedUntil != null && lockedUntil!.isAfter(DateTime.now());
}

/// Someone who sells at an organisation, as the owner sees their PIN: when it
/// was set (null: not yet) and until when it's locked.
class DrawerPin {
  final String userId;
  final String name;
  final String roleName;
  final DateTime? setAt;
  final DateTime? lockedUntil;

  const DrawerPin({required this.userId, required this.name, required this.roleName, this.setAt, this.lockedUntil});

  factory DrawerPin.fromJson(Map<String, dynamic> json) => DrawerPin(
        userId: json['user_id'] as String,
        name: (json['full_name'] as String?)?.trim().isNotEmpty == true ? json['full_name'] as String : 'Staff',
        roleName: json['role_name'] as String? ?? '',
        setAt: json['pin_set_at'] == null ? null : DateTime.parse(json['pin_set_at'] as String),
        lockedUntil: json['locked_until'] == null ? null : DateTime.parse(json['locked_until'] as String),
      );

  bool get isSet => setAt != null;
  bool get isLocked => lockedUntil != null && lockedUntil!.isAfter(DateTime.now());
}

/// What to tell someone whose cash drawer didn't open: sales_open_shift's
/// answer ({"error": "no_pin" | "wrong_pin" | "locked", ...}).
String drawerPinRefusal(Map<String, dynamic> answer) {
  switch (answer['error']) {
    case 'no_pin':
      return "You don't have a cash drawer PIN yet. Ask the owner to set one.";
    case 'wrong_pin':
      final left = (answer['tries_left'] as num?)?.toInt() ?? 0;
      return left == 1 ? 'Wrong PIN. 1 try left before it locks for 15 minutes.' : 'Wrong PIN. $left tries left.';
    case 'locked':
      final minutes = (answer['minutes'] as num?)?.toInt() ?? 15;
      return 'Too many wrong PINs. Try again in $minutes ${minutes == 1 ? 'minute' : 'minutes'}, or ask the owner for a new PIN.';
    default:
      return "The cash drawer didn't open. Please try again.";
  }
}

/// Why [pin] can't be a cash drawer PIN, or null when it can: 4 digits, not
/// one digit four times (1111) or a run (1234, 9876). The database checks the same.
String? drawerPinProblem(String pin) {
  if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) return 'A PIN is 4 digits.';
  if (RegExp(r'^(\d)\1{3}$').hasMatch(pin) || '0123456789'.contains(pin) || '9876543210'.contains(pin)) {
    return "Choose a PIN that's harder to guess (not 1111 or 1234).";
  }
  return null;
}
