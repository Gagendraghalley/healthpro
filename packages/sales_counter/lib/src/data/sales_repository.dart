import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:health_pro_core/health_pro_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'gst_report.dart';
import 'sales_models.dart';

/// Every Supabase call of Sales & counter. Reads go to the tables (Row Level
/// Security decides what each person sees: their own sales and shifts at the
/// counter, all of them with sales.manage); writes go through the
/// permission-checked functions of 20261210000001_sales_counter.sql (and
/// 20261210000002_sales_drawer_pins.sql: drawer PINs).
class SalesRepository {
  SalesRepository(this._client);
  final SupabaseClient _client;

  static const _sale =
      '*, lines:sale_lines(item_id, name, unit_price, quantity, gst_exempt), seller:profiles!sales_sold_by_fkey(full_name)';
  static const _shift = '*, credit_cash, cash_paid_out, opener:profiles!sales_shifts_opened_by_fkey(full_name), '
      'closer:profiles!sales_shifts_closed_by_fkey(full_name)';

  Future<List<SalesItem>> items(String venueId) async {
    final rows = await everyRow((from, to) => _client.from('sales_items').select().eq('venue_id', venueId).order('name', ascending: true).order('id').range(from, to));
    return rows.map(SalesItem.fromJson).toList();
  }

  Future<String> saveItem(String venueId, Map<String, dynamic> details, {String? itemId}) async =>
      await _client.rpc('sales_save_item', params: {'venue_id': venueId, 'item_id': itemId, 'details': details}) as String;

  /// New items typed in Excel, all of them or none ([items] as [saveItem]'s
  /// details, each with its 'row'; 20261231000018_excel_import.sql).
  Future<void> importItems(String venueId, List<Map<String, dynamic>> items) =>
      _client.rpc('sales_import_items', params: {'venue_id': venueId, 'items': items});

  Future<void> deleteItem(String itemId) => _client.rpc('sales_delete_item', params: {'item_id': itemId});

  /// [venueId]'s categories, A to Z (20270101000004_sales_categories.sql).
  Future<List<SalesCategory>> categories(String venueId) async {
    final rows = await everyRow((from, to) => _client.from('sales_categories').select('id, name').eq('venue_id', venueId).order('name', ascending: true).order('id').range(from, to));
    return [for (final r in rows) SalesCategory(id: r['id'] as String, name: r['name'] as String)];
  }

  /// A new one, or another name for [categoryId]: its items follow.
  Future<void> saveCategory(String venueId, String name, {String? categoryId}) =>
      _client.rpc('sales_save_category', params: {'venue_id': venueId, 'category_id': categoryId, 'name': name});

  Future<void> deleteCategory(String categoryId) => _client.rpc('sales_delete_category', params: {'category_id': categoryId});

  /// GST at [venueId]'s organisation (20261222000001_sales_gst.sql).
  Future<SalesGst> gst(String venueId) async =>
      SalesGst.fromJson(Map<String, dynamic>.from(await _client.rpc('sales_gst', params: {'venue_id': venueId}) as Map));

  /// What a GST return needs for [period] (20270101000005_gst_reports.sql).
  Future<GstReport> gstReport(String venueId, GstPeriod period) async => GstReport.fromJson(Map<String, dynamic>.from(
      await _client.rpc('sales_gst_report', params: {'venue_id': venueId, 'from_on': period.fromIso, 'to_on': period.toIso}) as Map));

  /// The receipts behind it, the latest first.
  Future<List<GstReceipt>> gstReceipts(String venueId, GstPeriod period) async {
    final rows = await everyRow((from, to) async => [
          for (final r in await _client.rpc('sales_gst_lines',
              params: {'venue_id': venueId, 'from_on': period.fromIso, 'to_on': period.toIso}).range(from, to) as List)
            Map<String, dynamic>.from(r as Map),
        ]);
    return rows.map(GstReceipt.fromJson).toList();
  }

  /// A supplier's tax invoice ([purchaseId] null: a new one).
  Future<void> saveGstPurchase(String venueId, Map<String, dynamic> details, {String? purchaseId}) =>
      _client.rpc('sales_save_gst_purchase', params: {'venue_id': venueId, 'purchase_id': purchaseId, 'details': details});

  Future<void> deleteGstPurchase(String purchaseId) => _client.rpc('sales_delete_gst_purchase', params: {'purchase_id': purchaseId});

  /// The owner turns GST on or off for the organisation (every branch), with
  /// its TPN, its rate in whole percent, whether membership fees have it too,
  /// and whether counter prices have it in them (null keeps any of them;
  /// 20270101000007_gst_in_prices.sql).
  Future<void> setGst(String venueId, {required bool registered, String? gstNumber, int? percent, bool? memberships, bool? included}) =>
      _client.rpc('sales_set_gst', params: {
        'venue_id': venueId,
        'registered': registered,
        'gst_number': gstNumber?.trim() ?? '',
        'gst_rate': percent,
        'memberships': memberships,
        'included': included,
      });

  /// What raising every counter price by GST would do (20270101000008_raise_prices_by_gst.sql).
  Future<GstPrices> gstPrices(String venueId) async =>
      GstPrices.fromJson(Map<String, dynamic>.from(await _client.rpc('sales_gst_prices', params: {'venue_id': venueId}) as Map));

  /// Raises them by [rate]% and turns prices include GST on; [again] when it
  /// was done before.
  Future<void> raisePricesByGst(String venueId, {required int rate, bool again = false}) =>
      _client.rpc('sales_raise_prices_by_gst', params: {'venue_id': venueId, 'rate': rate, 'again': again});

  /// Sales from [from] up to (not including) [to], newest first.
  Future<List<Sale>> sales(String venueId, {required DateTime from, required DateTime to}) async {
    final rows = await everyRow((first, last) => _client
        .from('sales')
        .select(_sale)
        .eq('venue_id', venueId)
        .gte('created_at', from.toUtc().toIso8601String())
        .lt('created_at', to.toUtc().toIso8601String())
        .order('created_at', ascending: false)
        .order('id')
        .range(first, last));
    return rows.map(Sale.fromJson).toList();
  }

  Future<Sale> sale(String saleId) async => Sale.fromJson(await _client.from('sales').select(_sale).eq('id', saleId).single());

  Future<List<Sale>> shiftSales(String shiftId) async {
    final rows = await everyRow((from, to) =>
        _client.from('sales').select(_sale).eq('shift_id', shiftId).order('created_at', ascending: false).order('id').range(from, to));
    return rows.map(Sale.fromJson).toList();
  }

  /// The signed-in person's open shift at [venueId], if any.
  Future<SalesShift?> myOpenShift(String venueId, String userId) async {
    final row = await _client
        .from('sales_shifts')
        .select(_shift)
        .eq('venue_id', venueId)
        .eq('opened_by', userId)
        .isFilter('closed_at', null)
        .maybeSingle();
    return row == null ? null : SalesShift.fromJson(row);
  }

  /// The last 90 days of shifts they may see, newest first.
  Future<List<SalesShift>> shifts(String venueId) async {
    final since = DateTime.now().toUtc().subtract(const Duration(days: 90));
    final rows = await everyRow((from, to) => _client
        .from('sales_shifts')
        .select(_shift)
        .eq('venue_id', venueId)
        .gte('opened_at', since.toIso8601String())
        .order('opened_at', ascending: false)
        .order('id')
        .range(from, to));
    return rows.map(SalesShift.fromJson).toList();
  }

  /// Opens the caller's cash drawer with their own [pin]; its id. A missing,
  /// wrong or locked PIN throws a [StateError] that says so (and the tries
  /// left).
  Future<String> openShift(String venueId, int openingCash, String pin) async {
    final answer = Map<String, dynamic>.from(
        await _client.rpc('sales_open_shift', params: {'venue_id': venueId, 'opening_cash': openingCash, 'pin': pin}) as Map);
    final id = answer['shift_id'] as String?;
    if (id == null) throw StateError(drawerPinRefusal(answer));
    return id;
  }

  /// The caller's own PIN at [venueId]: set or not, locked or not.
  Future<DrawerPinStatus> myPin(String venueId) async =>
      DrawerPinStatus.fromJson(Map<String, dynamic>.from(await _client.rpc('sales_my_pin', params: {'venue_id': venueId}) as Map));

  /// For the owner: everyone who sells at [venueId] and their PIN.
  Future<List<DrawerPin>> drawerPins(String venueId) async {
    final rows = await _client.rpc('sales_drawer_pins', params: {'venue_id': venueId}) as List;
    return [for (final r in rows) DrawerPin.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  /// The owner sets [userId]'s PIN (their own too).
  Future<void> setPin(String venueId, String userId, String pin) =>
      _client.rpc('sales_set_pin', params: {'venue_id': venueId, 'user_id': userId, 'pin': pin});

  /// The owner removes [userId]'s PIN: no drawer opens for them until a new one is set.
  Future<void> removePin(String venueId, String userId) =>
      _client.rpc('sales_remove_pin', params: {'venue_id': venueId, 'user_id': userId});

  /// Closes [shiftId] with the closer's own [pin]: counted less expected
  /// (below 0 when cash is short). A missing, wrong or locked PIN throws a
  /// [StateError] that says so, and the drawer stays open.
  Future<int> closeShift(String shiftId, int countedCash, String pin, {String? note}) async {
    final answer = Map<String, dynamic>.from(await _client.rpc('sales_close_shift',
        params: {'shift_id': shiftId, 'counted_cash': countedCash, 'pin': pin, 'note': note}) as Map);
    final difference = answer['difference'] as num?;
    if (difference == null) throw StateError(drawerPinRefusal(answer));
    return difference.toInt();
  }

  /// The sale's id. The database refuses it when its total (GST and all)
  /// isn't the [cart]'s: the price list or GST changed meanwhile.
  Future<String> recordSale(
    String venueId,
    Cart cart, {
    required PaymentMethod method,
    String? reference,
    String? customerName,
    String? customerPhone,
    String? memberId,
    CreditTerms? credit,
  }) async =>
      await _client.rpc('sales_record_sale', params: {
        'venue_id': venueId,
        'details': {
          'lines': [for (final l in cart.lines) l.toJson()],
          'discount': cart.discount,
          if (cart.discountPercent > 0) 'discount_percent': cart.discountPercent,
          'expected_total': cart.total,
          'method': CreditTerms.wireMethod(method, credit),
          'reference': reference?.trim() ?? '',
          'customer_name': customerName?.trim() ?? '',
          'customer_phone': customerPhone?.trim() ?? '',
          'member_id': memberId ?? '',
          if (credit != null) 'credit': credit.toJson(),
        },
      }) as String;

  /// Every member of the organisation (every branch's), by name: the till's
  /// customer dropdown.
  Future<List<CounterMember>> members(String venueId) async {
    final rows = await everyRow((from, to) async => [
          for (final r in await _client.rpc('sales_members', params: {'venue_id': venueId}).range(from, to) as List) Map<String, dynamic>.from(r as Map),
        ]);
    return rows.map(CounterMember.fromJson).toList();
  }

  Future<void> voidSale(String saleId, String reason) =>
      _client.rpc('sales_void_sale', params: {'sale_id': saleId, 'reason': reason});

  /// The organisation's bank QR and account for paying by QR at the counter,
  /// as its owner set them in Membership settings; null if neither is set.
  Future<CounterPayQr?> payQr(String venueId) async {
    final row = await _client
        .from('gym_settings')
        .select('bank_name, account_number, account_name, payment_qr_path')
        .eq('venue_id', venueId)
        .maybeSingle();
    return CounterPayQr.fromSettings(row, (path) => _client.storage.from('gym-payment-qr').getPublicUrl(path));
  }
}

final salesRepositoryProvider = Provider<SalesRepository>((ref) => SalesRepository(ref.watch(supabaseProvider)));

/// A branch's price list. Read again each time a page opens: Stock and received
/// purchases (the office package) add items and change what is left.
final salesItemsProvider =
    FutureProvider.autoDispose.family<List<SalesItem>, String>((ref, venueId) => ref.watch(salesRepositoryProvider).items(venueId));

final salesCategoriesProvider =
    FutureProvider.autoDispose.family<List<SalesCategory>, String>((ref, venueId) => ref.watch(salesRepositoryProvider).categories(venueId));

/// GST at a branch's organisation: whether the till charges it, and the TPN.
final salesGstProvider =
    FutureProvider.family<SalesGst, String>((ref, venueId) => ref.watch(salesRepositoryProvider).gst(venueId));

typedef GstQuery = ({String venueId, GstPeriod period});

/// Read again each time the page opens: sales go on at the counter.
final gstReportProvider =
    FutureProvider.autoDispose.family<GstReport, GstQuery>((ref, q) => ref.watch(salesRepositoryProvider).gstReport(q.venueId, q.period));
final gstPricesProvider =
    FutureProvider.autoDispose.family<GstPrices, String>((ref, venueId) => ref.watch(salesRepositoryProvider).gstPrices(venueId));
final gstReceiptsProvider =
    FutureProvider.autoDispose.family<List<GstReceipt>, GstQuery>((ref, q) => ref.watch(salesRepositoryProvider).gstReceipts(q.venueId, q.period));

/// A venue's sales over Bhutan days [from] to [to], both included.
final salesProvider = FutureProvider.family<List<Sale>, ({String venueId, DateTime from, DateTime to})>(
  (ref, q) => ref.watch(salesRepositoryProvider).sales(
        q.venueId,
        from: _midnightUtc(q.from),
        to: _midnightUtc(DateTime(q.to.year, q.to.month, q.to.day + 1)),
      ),
);

/// The moment Bhutan [date] starts, in UTC.
DateTime _midnightUtc(DateTime date) => DateTime.utc(date.year, date.month, date.day).subtract(BhutanTime.offset);

/// The sales of the 90 days to today: what the overview and history work from.
({String venueId, DateTime from, DateTime to}) recentSalesQuery(String venueId, DateTime today) =>
    (venueId: venueId, from: SalesPeriod.quarter.from(today), to: today);

final myOpenShiftProvider = FutureProvider.family<SalesShift?, String>((ref, venueId) async {
  final me = ref.watch(currentUserIdProvider);
  if (me == null) return null;
  return ref.watch(salesRepositoryProvider).myOpenShift(venueId, me);
});

/// The signed-in person's own cash drawer PIN at an organisation.
final myDrawerPinProvider = FutureProvider.family<DrawerPinStatus, String>((ref, venueId) {
  ref.watch(currentUserIdProvider);
  return ref.watch(salesRepositoryProvider).myPin(venueId);
});

/// For the owner: everyone who sells at an organisation and their PIN.
final drawerPinsProvider =
    FutureProvider.family<List<DrawerPin>, String>((ref, venueId) => ref.watch(salesRepositoryProvider).drawerPins(venueId));

final salesShiftsProvider =
    FutureProvider.family<List<SalesShift>, String>((ref, venueId) => ref.watch(salesRepositoryProvider).shifts(venueId));

/// The organisation's bank QR for paying at the counter; null until it's set.
final counterPayQrProvider =
    FutureProvider.family<CounterPayQr?, String>((ref, venueId) => ref.watch(salesRepositoryProvider).payQr(venueId));

/// The organisation's members, for the till's customer dropdown.
final counterMembersProvider = FutureProvider.autoDispose.family<List<CounterMember>, String>(
    (ref, venueId) => ref.watch(salesRepositoryProvider).members(venueId));

final shiftSalesProvider =
    FutureProvider.family<List<Sale>, String>((ref, shiftId) => ref.watch(salesRepositoryProvider).shiftSales(shiftId));

/// After a sale, a void or a shift: everything that shows them reloads.
void refreshSales(WidgetRef ref, String venueId) {
  ref.invalidate(salesProvider);
  ref.invalidate(myOpenShiftProvider(venueId));
  ref.invalidate(salesShiftsProvider(venueId));
  ref.invalidate(shiftSalesProvider);
  ref.invalidate(venuePaymentsProvider);
  ref.invalidate(salesItemsProvider(venueId)); // How many are left.
}
