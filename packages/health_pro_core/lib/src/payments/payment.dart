import '../utils/bhutan_time.dart';
import '../utils/formatters.dart';

/// payments.method: how money reached the venue. [credit] is paid later:
/// owed until it is marked paid (a package or a counter sale only). mBoB is
/// a bank transfer: payments recorded as 'mbob' before read as [bank].
enum PaymentMethod {
  cash('cash', 'Cash'),
  bank('bank', 'Bank transfer'),
  other('other', 'Other'),
  credit('credit', 'Credit');

  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

  /// How money can actually arrive: everything but [credit] (expenses,
  /// Health Pro's own income, paying a credit off).
  static const received = [cash, bank, other];

  static PaymentMethod from(String value) => value == 'mbob'
      ? PaymentMethod.bank
      : PaymentMethod.values.firstWhere((m) => m.value == value, orElse: () => PaymentMethod.other);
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

  /// A payment on credit: the day it is to be paid by (null on older ones).
  final DateTime? dueOn;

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
    this.dueOn,
  });

  bool get isCompleted => status == 'completed';

  /// On credit and not paid yet (a voided one is owed no more).
  bool get isOwed => method == PaymentMethod.credit && isCompleted && creditPaidAt == null;

  /// How it was paid, in a list: 'Cash', 'Credit · paid'; while owed,
  /// 'Credit · due 15 Jan' (creditDueText).
  String get methodText => method != PaymentMethod.credit
      ? method.label
      : isOwed
          ? 'Credit · ${creditDueText(dueOn)}'
          : 'Credit · paid';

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
        dueOn: json['due_on'] == null ? null : BhutanTime.parseDate(json['due_on'] as String),
      );
}

/// Where an unpaid credit due on [dueOn] stands: 'due 15 Jan', 'overdue
/// 15 Jan' once the day has passed, 'owed' without a date.
String creditDueText(DateTime? dueOn) => dueOn == null
    ? 'owed'
    : dueOn.isBefore(BhutanTime.today())
        ? 'overdue ${formatShortDate(dueOn)}'
        : 'due ${formatShortDate(dueOn)}';
