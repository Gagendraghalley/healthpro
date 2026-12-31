import 'dart:math' as math;

import 'package:health_pro_core/health_pro_core.dart';

import 'office_models.dart' show AssetCategory;

int _int(Object? v) => (v as num?)?.round() ?? 0;
DateTime? _day(Object? v) => v == null ? null : BhutanTime.parseDate(v as String);
String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// What a purchase is for: the kind of expense its invoice is. Assets go
/// into the asset register when they are received.
enum PurchaseCategory {
  assets('equipment', 'Assets', 'Go into the asset register when received'),
  supplies('supplies', 'Supplies & goods to sell', 'Used up or sold: towels, cleaning, drinks... Kept in the branch\'s stock when received'),
  service('maintenance', 'Repairs & services', 'Work done by someone else'),
  other('other', 'Other', 'Anything else');

  const PurchaseCategory(this.value, this.label, this.hint);
  final String value;
  final String label;
  final String hint;

  static PurchaseCategory from(String? value) => values.firstWhere((c) => c.value == value, orElse: () => other);
}

/// The papers of a purchase, in the order they come, and the database's
/// function that records each after the order.
enum PurchaseStep {
  salesOrder('office_confirm_purchase', 'Supplier\'s sales order'),
  invoice('office_invoice_purchase', 'Purchase invoice'),
  received('office_receive_purchase', 'Received voucher'),
  returned('office_return_purchase', 'Purchase return'),
  salesReturn('office_credit_purchase_return', 'Supplier\'s sales return');

  const PurchaseStep(this.function, this.label);
  final String function;
  final String label;
}

/// Who the organisation buys from (office_suppliers).
class Supplier {
  final String id;
  final String name;
  final String? contact;
  final String? phone;
  final String? address;
  final String? tpn;

  const Supplier({required this.id, required this.name, this.contact, this.phone, this.address, this.tpn});

  factory Supplier.fromJson(Map<String, dynamic> json) => Supplier(
        id: json['id'] as String,
        name: json['name'] as String,
        contact: _text(json['contact']),
        phone: _text(json['phone']),
        address: _text(json['address']),
        tpn: _text(json['tpn']),
      );
}

/// One item of a purchase: as ordered, as the supplier agreed, and how many
/// came and went back.
class PurchaseLine {
  final String id;
  final String name;
  final AssetCategory? assetCategory;
  final double? depreciationRate;

  /// Goes into the branch's stock when received (supplies).
  final bool toStock;

  /// Bought to sell: into Sales & counter's stock, on the price list at
  /// [sellPrice] when it isn't there yet.
  final bool toSell;
  final int? sellPrice;
  final int quantity;
  final int unitPrice;
  final int? agreedQuantity;
  final int? agreedPrice;
  final int received;
  final int returned;

  const PurchaseLine({
    required this.id,
    required this.name,
    this.assetCategory,
    this.depreciationRate,
    this.toStock = false,
    this.toSell = false,
    this.sellPrice,
    required this.quantity,
    required this.unitPrice,
    this.agreedQuantity,
    this.agreedPrice,
    this.received = 0,
    this.returned = 0,
  });

  factory PurchaseLine.fromJson(Map<String, dynamic> json) => PurchaseLine(
        id: json['id'] as String,
        name: json['name'] as String,
        assetCategory: json['asset_category'] == null ? null : AssetCategory.from(json['asset_category'] as String),
        depreciationRate: (json['depreciation_rate'] as num?)?.toDouble(),
        toStock: json['to_stock'] as bool? ?? false,
        toSell: json['to_sell'] as bool? ?? false,
        sellPrice: (json['sell_price'] as num?)?.toInt(),
        quantity: _int(json['quantity']),
        unitPrice: _int(json['unit_price']),
        agreedQuantity: (json['agreed_quantity'] as num?)?.toInt(),
        agreedPrice: (json['agreed_price'] as num?)?.toInt(),
        received: _int(json['received']),
        returned: _int(json['returned']),
      );

  /// As agreed once the supplier confirmed, else as ordered.
  int get count => agreedQuantity ?? quantity;
  int get price => agreedPrice ?? unitPrice;
  int get amount => count * price;

  int get toCome => math.max(count - received, 0);
  int get canReturn => received - returned;
}

/// A received voucher (GRN-0001) or a purchase return (PR-0001).
class PurchaseVoucher {
  final String id;
  final bool isReturn;
  final int number;
  final DateTime day;
  final String person;

  /// The supplier's delivery voucher, or their sales return (credit note).
  final String? supplierRef;
  final String? note;
  final List<({String lineId, String name, int quantity, int unitPrice})> lines;

  /// A return the supplier has taken back: when, for how much, and how much
  /// of it they paid back.
  final DateTime? creditedOn;
  final int credited;
  final int refunded;
  final PaymentMethod? refundMethod;
  final String? refundReference;

  const PurchaseVoucher({
    required this.id,
    required this.isReturn,
    required this.number,
    required this.day,
    required this.person,
    this.supplierRef,
    this.note,
    this.lines = const [],
    this.creditedOn,
    this.credited = 0,
    this.refunded = 0,
    this.refundMethod,
    this.refundReference,
  });

  factory PurchaseVoucher.fromJson(Map<String, dynamic> json) => PurchaseVoucher(
        id: json['id'] as String,
        isReturn: json['kind'] == 'returned',
        number: _int(json['voucher_no']),
        day: _day(json['on_day'])!,
        person: json['person'] as String,
        supplierRef: _text(json['supplier_ref']),
        note: _text(json['note']),
        lines: [
          for (final l in json['lines'] as List)
            (lineId: l['line_id'] as String, name: l['name'] as String, quantity: _int(l['quantity']), unitPrice: _int(l['unit_price'])),
        ],
        creditedOn: _day(json['credited_on']),
        credited: _int(json['credited']),
        refunded: _int(json['refunded']),
        refundMethod: json['refund_method'] == null ? null : PaymentMethod.from(json['refund_method'] as String),
        refundReference: _text(json['refund_reference']),
      );

  String get code => '${isReturn ? 'PR' : 'GRN'}-${'$number'.padLeft(4, '0')}';
  int get items => lines.fold(0, (n, l) => n + l.quantity);
  int get value => lines.fold(0, (n, l) => n + l.quantity * l.unitPrice);

  /// Sent back, and the supplier hasn't credited it yet.
  bool get waiting => isReturn && creditedOn == null;
}

/// One line of the invoice in Expenses: paid, or on credit.
class PurchasePayment {
  final String id;
  final int voucherNo;
  final int amount;
  final int returned;
  final PaymentMethod method;
  final DateTime? dueOn;
  final DateTime? paidAt;
  final PaymentMethod? paidMethod;
  final String? paidReference;

  const PurchasePayment({
    required this.id,
    this.voucherNo = 0,
    required this.amount,
    this.returned = 0,
    required this.method,
    this.dueOn,
    this.paidAt,
    this.paidMethod,
    this.paidReference,
  });

  factory PurchasePayment.fromJson(Map<String, dynamic> json) => PurchasePayment(
        id: json['id'] as String,
        voucherNo: _int(json['voucher_no']),
        amount: _int(json['amount']),
        returned: _int(json['returned']),
        method: PaymentMethod.from(json['method'] as String),
        dueOn: _day(json['due_on']),
        paidAt: json['paid_at'] == null ? null : DateTime.parse(json['paid_at'] as String),
        paidMethod: json['paid_method'] == null ? null : PaymentMethod.from(json['paid_method'] as String),
        paidReference: _text(json['paid_reference']),
      );

  bool get isOwed => method == PaymentMethod.credit && paidAt == null;
}

/// Where a purchase stands.
enum PurchaseStatus {
  ordered('Waiting for the supplier'),
  confirmed('Confirmed'),
  partReceived('Part received'),
  toInvoice('Invoice to come'),
  toPay('To pay'),
  returning('Return with the supplier'),
  completed('Completed'),
  cancelled('Cancelled');

  const PurchaseStatus(this.label);
  final String label;

  bool get isOpen => this != completed && this != cancelled;
}

/// A purchase from its order (PO-0001) to the end.
class PurchaseOrder {
  final String id;
  final String venueId;
  final int number;
  final String supplierId;
  final PurchaseCategory category;
  final DateTime orderedOn;
  final DateTime? expectedOn;
  final String? note;
  final String? orderedBy;
  final bool cancelled;
  final DateTime? confirmedOn;
  final String? salesOrderNo;
  final DateTime? invoicedOn;
  final String? invoiceNo;
  final int extra;
  final int discount;
  final int? invoiceTotal;
  final List<PurchaseLine> lines;
  final List<PurchaseVoucher> vouchers;
  final List<PurchasePayment> payments;

  const PurchaseOrder({
    required this.id,
    required this.venueId,
    required this.number,
    required this.supplierId,
    required this.category,
    required this.orderedOn,
    this.expectedOn,
    this.note,
    this.orderedBy,
    this.cancelled = false,
    this.confirmedOn,
    this.salesOrderNo,
    this.invoicedOn,
    this.invoiceNo,
    this.extra = 0,
    this.discount = 0,
    this.invoiceTotal,
    this.lines = const [],
    this.vouchers = const [],
    this.payments = const [],
  });

  factory PurchaseOrder.fromJson(Map<String, dynamic> json) => PurchaseOrder(
        id: json['id'] as String,
        venueId: json['venue_id'] as String,
        number: _int(json['order_no']),
        supplierId: json['supplier_id'] as String,
        category: PurchaseCategory.from(json['category'] as String?),
        orderedOn: _day(json['ordered_on'])!,
        expectedOn: _day(json['expected_on']),
        note: _text(json['note']),
        orderedBy: _text(json['ordered_by']),
        cancelled: json['cancelled_at'] != null,
        confirmedOn: _day(json['confirmed_on']),
        salesOrderNo: _text(json['sales_order_no']),
        invoicedOn: _day(json['invoiced_on']),
        invoiceNo: _text(json['invoice_no']),
        extra: _int(json['extra']),
        discount: _int(json['discount']),
        invoiceTotal: (json['invoice_total'] as num?)?.toInt(),
        lines: [for (final l in json['lines'] as List) PurchaseLine.fromJson(Map<String, dynamic>.from(l as Map))],
        vouchers: [for (final v in json['vouchers'] as List) PurchaseVoucher.fromJson(Map<String, dynamic>.from(v as Map))],
        payments: [for (final p in json['payments'] as List) PurchasePayment.fromJson(Map<String, dynamic>.from(p as Map))],
      );

  String get code => 'PO-${'$number'.padLeft(4, '0')}';

  /// What the items come to: as agreed, or as ordered before that.
  int get itemsTotal => lines.fold(0, (n, l) => n + l.amount);

  /// The invoice, or what the items come to before it.
  int get total => invoiceTotal ?? itemsTotal;

  List<PurchaseVoucher> get receipts => [for (final v in vouchers) if (!v.isReturn) v];
  List<PurchaseVoucher> get returns => [for (final v in vouchers) if (v.isReturn) v];

  int get received => lines.fold(0, (n, l) => n + l.received);
  int get toCome => lines.fold(0, (n, l) => n + l.toCome);
  int get canReturn => lines.fold(0, (n, l) => n + l.canReturn);

  int get credited => returns.fold(0, (n, v) => n + v.credited);
  int get owed => payments.fold(0, (n, p) => n + (p.isOwed ? p.amount : 0));

  /// What it cost in the end: the invoice less what the supplier credited.
  int get cost => cancelled ? 0 : total - credited;

  PurchasePayment? get toPay => payments.where((p) => p.isOwed).firstOrNull;

  bool get canCancel => !cancelled && invoicedOn == null && received == 0;

  PurchaseStatus get status {
    if (cancelled) return PurchaseStatus.cancelled;
    if (confirmedOn == null) return PurchaseStatus.ordered;
    if (returns.any((r) => r.waiting)) return PurchaseStatus.returning;
    if (toCome > 0) return received > 0 ? PurchaseStatus.partReceived : PurchaseStatus.confirmed;
    if (invoicedOn == null) return PurchaseStatus.toInvoice;
    return owed > 0 ? PurchaseStatus.toPay : PurchaseStatus.completed;
  }
}

/// The organisation's suppliers and purchases (office_purchases).
class Purchases {
  final List<Supplier> suppliers;
  final List<PurchaseOrder> orders;

  const Purchases({this.suppliers = const [], this.orders = const []});

  factory Purchases.fromJson(Map<String, dynamic> json) => Purchases(
        suppliers: [for (final s in json['suppliers'] as List) Supplier.fromJson(Map<String, dynamic>.from(s as Map))],
        orders: [for (final o in json['orders'] as List) PurchaseOrder.fromJson(Map<String, dynamic>.from(o as Map))],
      );

  Supplier? supplier(String id) => suppliers.where((s) => s.id == id).firstOrNull;
  String supplierName(PurchaseOrder o) => supplier(o.supplierId)?.name ?? 'Supplier';
}
