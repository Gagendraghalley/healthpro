/// payments.method: how money reached the venue. [credit] is paid later:
/// owed until it is marked paid (a package or a counter sale only).
enum PaymentMethod {
  mbob('mbob', 'mBoB'),
  cash('cash', 'Cash'),
  bank('bank', 'Bank transfer'),
  other('other', 'Other'),
  credit('credit', 'Credit');

  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

  /// How money can actually arrive: everything but [credit] (expenses,
  /// Health Pro's own income, paying a credit off).
  static const received = [mbob, cash, bank, other];

  static PaymentMethod from(String value) =>
      PaymentMethod.values.firstWhere((m) => m.value == value, orElse: () => PaymentMethod.other);
}

/// One payment at a venue, in any module: a gym fee today. Written only by
/// the database's functions (e.g. when gym staff confirm a membership).
class Payment {
  final String id;
  final String? userId;
  final String venueId;
  final String moduleKey;
  final String? referenceId;
  final int amount;
  final PaymentMethod method;
  final String? reference;
  final String status;
  final DateTime createdAt;

  /// The venue's receipt number (1, 2, 3... per venue).
  final int? receiptNo;

  /// From profiles, when the reader may see it (the venue's staff).
  final String? payerName;

  /// A payment on credit: when it was paid, and how (null while it is owed).
  final DateTime? creditPaidAt;
  final PaymentMethod? creditPaidMethod;

  const Payment({
    required this.id,
    required this.venueId,
    required this.moduleKey,
    required this.amount,
    required this.method,
    required this.status,
    required this.createdAt,
    this.userId,
    this.referenceId,
    this.reference,
    this.receiptNo,
    this.payerName,
    this.creditPaidAt,
    this.creditPaidMethod,
  });

  bool get isCompleted => status == 'completed';

  /// On credit and not paid yet (a voided one is owed no more).
  bool get isOwed => method == PaymentMethod.credit && isCompleted && creditPaidAt == null;

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
        id: json['id'] as String,
        userId: json['user_id'] as String?,
        venueId: json['venue_id'] as String,
        moduleKey: json['module_key'] as String,
        referenceId: json['reference_id'] as String?,
        amount: (json['amount'] as num).toInt(),
        method: PaymentMethod.from(json['method'] as String),
        reference: json['reference'] as String?,
        status: json['status'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        receiptNo: (json['receipt_no'] as num?)?.toInt(),
        // Their account's name, or the name written down for payers without
        // one (a gym's walk-in members).
        payerName: (json['payer'] as Map<String, dynamic>?)?['full_name'] as String? ?? json['payer_name'] as String?,
        creditPaidAt: json['credit_paid_at'] == null ? null : DateTime.parse(json['credit_paid_at'] as String),
        creditPaidMethod: json['credit_paid_method'] == null ? null : PaymentMethod.from(json['credit_paid_method'] as String),
      );
}
