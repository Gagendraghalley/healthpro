part of 'bank_screens.dart';

// What's behind each card of the bank book (all accounts, and one account's
// book): the card is the summary, a tap opens the whole of it.

/// What a line is, as a heading: 'Memberships', 'Salaries', 'Cash deposited'.
String _lineKind(BankLine l) => switch (l.source) {
      BankLineSource.payment => switch (l.kind) { 'sale' => 'Counter sales', 'membership' => 'Memberships', _ => 'Payments' },
      BankLineSource.expense => l.expenseKind?.label ?? 'Expenses',
      BankLineSource.entry => l.entryKind?.label ?? 'Entries',
    };

IconData _lineIcon(BankLine l) => switch (l.source) {
      BankLineSource.payment => l.kind == 'sale' ? Icons.point_of_sale_outlined : Icons.card_membership_outlined,
      BankLineSource.expense => Icons.receipt_long_outlined,
      BankLineSource.entry => switch (l.entryKind) {
          BankEntryKind.transferIn || BankEntryKind.transferOut => Icons.swap_horiz_rounded,
          BankEntryKind.charges => Icons.account_balance_outlined,
          BankEntryKind.deposit || BankEntryKind.withdrawal => Icons.payments_outlined,
          _ => Icons.edit_note_rounded,
        },
    };

/// '+ Nu. 500' or '- Nu. 200'.
String _signed(BankLine l) => l.moneyIn > 0 ? '+ ${formatNu(l.moneyIn)}' : '- ${formatNu(l.moneyOut)}';

/// Day-of-the-month labels, every fifth: '1', '5', '10'... (weekdays for a
/// week or less).
String _dayLabel(DateTime day, int days) =>
    days <= 7 ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day.weekday - 1] : (day.day == 1 || day.day % 5 == 0 ? '${day.day}' : '');

/// A bank line as a row: its kind, the particulars, the date, reference and
/// branch, and the money.
Widget _lineRow(BuildContext context, BankLine l, {BankAccount? account, String? branch, VoidCallback? onTap}) {
  final brand = context.brand;
  final tone = l.moneyIn > 0 ? brand.success : brand.danger;
  return DetailRow(
    leading: account != null
        ? BankBadge(account: account, size: 34)
        : CircleAvatar(radius: 17, backgroundColor: tone.withValues(alpha: 0.1), child: Icon(_lineIcon(l), size: 17, color: brand.readable(tone))),
    title: l.details,
    subtitle: <String>[formatShortDate(l.onDay), _lineKind(l), l.reference, if (branch != null) branch].where((s) => s.isNotEmpty).join(' · '),
    value: _signed(l),
    valueColor: brand.readable(tone),
    onTap: onTap,
  );
}

/// What the open accounts hold: where it is, this month's in and out, and
/// every account, each opening its book ([onOpen]).
class _InTheBankDetails extends StatelessWidget {
  final BankBalances balances;
  final void Function(BankAccount) onOpen;

  const _InTheBankDetails({required this.balances, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final open = [...balances.open]..sort((a, b) => b.balance.compareTo(a.balance));
    final total = balances.total;
    final held = open.fold(0, (s, a) => s + (a.balance > 0 ? a.balance : 0));
    final monthIn = open.fold(0, (s, a) => s + a.monthIn);
    final monthOut = open.fold(0, (s, a) => s + a.monthOut);
    final closed = balances.accounts.length - open.length;
    return DetailsDialog(
      icon: Icons.account_balance_outlined,
      color: brand.accent,
      title: 'In the bank',
      subtitle: 'Today, ${formatDate(BhutanTime.today())}',
      children: [
        DetailFacts([
          (formatBalance(total), 'In all'),
          ('${open.length}', open.length == 1 ? 'Open account' : 'Open accounts'),
          (formatBalance(monthIn - monthOut), 'Net this month'),
        ]),
        if (balances.unfiled > 0)
          DetailNote(
            icon: Icons.move_to_inbox_outlined,
            text: '${detailCount(balances.unfiled, 'mBoB or bank line')} in no account yet, so not counted here.',
          ),
        if (closed > 0)
          DetailNote(icon: Icons.block_rounded, text: '${detailCount(closed, 'closed account')} left out.', color: brand.muted),
        const DetailHeading('Where it is'),
        for (final a in open)
          DetailShare(
            icon: Icons.account_balance_outlined,
            label: a.account.title,
            note: a.account.accountName,
            value: formatBalance(a.balance),
            share: DetailShare.of(a.balance > 0 ? a.balance : 0, held),
            color: brand.accent,
          ),
        DetailHeading('This month', trailing: formatMonth(BhutanTime.today())),
        DetailBox([
          DetailLine('Money in', '+ ${formatNu(monthIn)}'),
          DetailLine('Money out', '- ${formatNu(monthOut)}'),
          const Divider(height: 14),
          DetailLine('Net', formatBalance(monthIn - monthOut), bold: true, total: true),
        ]),
        const DetailHeading('Every account', trailing: 'Tap one for its book'),
        DetailRows([
          for (final a in balances.accounts)
            DetailRow(
              leading: BankBadge(account: a.account, size: 36),
              title: a.account.bankLabel,
              subtitle: [a.account.accountName, a.account.masked, if (!a.account.isActive) 'Closed'].join(' · '),
              value: formatBalance(a.balance),
              valueColor: a.balance < 0 ? brand.readable(brand.danger) : null,
              valueNote: a.lastOn == null ? null : 'last ${formatShortDate(a.lastOn!)}',
              onTap: () {
                Navigator.pop(context);
                onOpen(a.account);
              },
            ),
        ]),
      ],
    );
  }
}

/// This month's money in ([incoming]) or out across the open accounts: by
/// account, by what it was, day by day, and every line (read from each
/// account's book), each opening its account's book ([onOpen]).
class _BankMonthDetails extends ConsumerWidget {
  final bool incoming;
  final BankBalances balances;
  final void Function(BankAccount) onOpen;

  const _BankMonthDetails({required this.incoming, required this.balances, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final tone = incoming ? brand.success : brand.danger;
    final today = BhutanTime.today();
    final from = monthOf(today);
    final open = balances.open;
    final total = open.fold(0, (s, a) => s + (incoming ? a.monthIn : a.monthOut));
    final books = [for (final a in open) ref.watch(bankBookProvider((accountId: a.account.id, from: from, to: today)))];
    final loading = books.any((b) => !b.hasValue && !b.hasError);
    final failed = books.any((b) => b.hasError && !b.hasValue);
    int amount(BankLine l) => incoming ? l.moneyIn : l.moneyOut;
    final lines = [
      for (final (i, b) in books.indexed)
        for (final l in b.valueOrNull?.lines ?? const <BankLine>[])
          if (amount(l) > 0) (account: open[i].account, line: l),
    ]..sort((a, b) => b.line.onDay.compareTo(a.line.onDay));
    final largest = lines.isEmpty ? null : lines.map((x) => amount(x.line)).reduce((a, b) => b > a ? b : a);
    final byDay = List.filled(today.day, 0);
    for (final x in lines) {
      if (x.line.onDay.month == today.month && x.line.onDay.year == today.year) byDay[x.line.onDay.day - 1] += amount(x.line);
    }
    final byAccount = [...open]..sort((a, b) => (incoming ? b.monthIn - a.monthIn : b.monthOut - a.monthOut));
    return DetailsDialog(
      icon: incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
      color: tone,
      title: incoming ? 'Money in' : 'Money out',
      subtitle: formatMonth(today),
      children: [
        DetailFacts([
          (formatNu(total), 'In all'),
          (loading ? '…' : '${lines.length}', lines.length == 1 ? 'Line' : 'Lines'),
          (largest == null ? '–' : formatNu(largest), 'Largest'),
        ]),
        const DetailHeading('By account'),
        for (final a in byAccount)
          DetailShare(
            icon: Icons.account_balance_outlined,
            label: a.account.title,
            note: a.account.accountName,
            value: formatNu(incoming ? a.monthIn : a.monthOut),
            share: DetailShare.of(incoming ? a.monthIn : a.monthOut, total),
            color: tone,
          ),
        if (loading)
          const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()))
        else if (failed)
          const DetailEmpty("Couldn't load the lines. Close this and try again.")
        else if (lines.isEmpty)
          DetailEmpty('No money ${incoming ? 'came in' : 'went out'} this month.')
        else ...[
          const DetailHeading('What it was'),
          for (final (kind, sum, count) in detailTotals(lines, (x) => _lineKind(x.line), (x) => amount(x.line)))
            DetailShare(
              icon: Icons.label_outline_rounded,
              label: kind,
              note: detailCount(count, 'line'),
              value: formatNu(sum),
              share: DetailShare.of(sum, total),
              color: tone,
            ),
          const DetailHeading('Day by day'),
          DetailBars(
            bars: [
              for (var d = 0; d < today.day; d++)
                () {
                  final day = DateTime(today.year, today.month, d + 1);
                  return (label: _dayLabel(day, today.day), tip: '${formatShortDate(day)}: ${formatNu(byDay[d])}', value: byDay[d]);
                }(),
            ],
            selected: today.day - 1,
            color: tone,
            empty: 'Nothing this month.',
          ),
          DetailHeading('Every line', trailing: 'Newest first'),
          DetailRows([
            for (final x in lines)
              _lineRow(context, x.line, account: x.account, onTap: () {
                Navigator.pop(context);
                onOpen(x.account);
              }),
          ]),
        ],
      ],
    );
  }
}

/// One account's balance over the days shown: brought forward, what came in
/// and went out by kind, the balance at the end, and day by day.
class _BookBalanceDetails extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final BankAccount account;
  final BankBook book;
  final DateTime from;
  final DateTime to;
  final String period;

  const _BookBalanceDetails({
    required this.title,
    required this.icon,
    required this.color,
    required this.account,
    required this.book,
    required this.from,
    required this.to,
    required this.period,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final start = from.isBefore(account.openingOn) ? account.openingOn : from;
    final days = BhutanTime.daysBetween(start, to) + 1;
    final ins = detailTotals([for (final l in book.lines) if (l.moneyIn > 0) l], _lineKind, (l) => l.moneyIn);
    final outs = detailTotals([for (final l in book.lines) if (l.moneyOut > 0) l], _lineKind, (l) => l.moneyOut);
    // The balance at the end of each day.
    final ends = <(DateTime, int)>[];
    var balance = book.opening;
    for (var i = 0; i < days; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      for (final l in book.lines) {
        if (l.onDay == day) balance += l.net;
      }
      ends.add((day, balance));
    }
    final low = ends.isEmpty ? null : ends.reduce((a, b) => b.$2 < a.$2 ? b : a);
    final high = ends.isEmpty ? null : ends.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final active = {for (final l in book.lines) l.onDay}.length;
    final change = book.closing - book.opening;
    return DetailsDialog(
      icon: icon,
      color: color,
      title: title,
      subtitle: '${account.title} · $period',
      children: [
        DetailFacts([
          (formatBalance(book.opening), 'Brought forward'),
          ('${change < 0 ? '-' : '+'} ${formatNu(change.abs())}', 'Change'),
          (formatBalance(book.closing), 'Balance at the end'),
        ]),
        DetailNote(
          icon: Icons.info_outline_rounded,
          text: 'The account was added on ${formatDate(account.openingOn)} with ${formatBalance(account.openingBalance)}.',
          color: brand.muted,
        ),
        const DetailHeading('How it adds up'),
        DetailBox([
          DetailLine('Brought forward', formatBalance(book.opening), note: 'start of ${formatShortDate(start)}', bold: true),
          DetailLine('Money in', '+ ${formatNu(book.moneyIn)}', bold: true),
          for (final (kind, sum, count) in ins) DetailLine(kind, '+ ${formatNu(sum)}', note: detailCount(count, 'line'), indent: true),
          DetailLine('Money out', '- ${formatNu(book.moneyOut)}', bold: true),
          for (final (kind, sum, count) in outs) DetailLine(kind, '- ${formatNu(sum)}', note: detailCount(count, 'line'), indent: true),
          const Divider(height: 14),
          DetailLine('Balance', formatBalance(book.closing),
              note: 'end of ${formatShortDate(to)}',
              bold: true,
              total: true,
              color: book.closing < 0 ? brand.readable(brand.danger) : null),
        ]),
        if (days <= 62 && days > 1) ...[
          const DetailHeading('Day by day', trailing: 'The balance each evening'),
          DetailBars(
            bars: [for (final (day, b) in ends) (label: _dayLabel(day, days), tip: '${formatShortDate(day)}: ${formatBalance(b)}', value: b)],
            selected: ends.length - 1,
            color: brand.accent,
            downColor: brand.danger,
            empty: 'Nothing in the account these days.',
          ),
          const SizedBox(height: 14),
          DetailFacts([
            (formatBalance(low!.$2), 'Lowest: ${formatShortDate(low.$1)}'),
            (formatBalance(high!.$2), 'Highest: ${formatShortDate(high.$1)}'),
            ('$active of $days', 'Days with a line'),
          ]),
        ],
      ],
    );
  }
}

/// One account's money in ([incoming]) or out over the days shown: by what
/// it was, by branch, day by day, and every line, each opening to move or
/// change it ([onOpen]).
class _BookFlowDetails extends StatelessWidget {
  final bool incoming;
  final BankAccount account;
  final BankBook book;
  final DateTime from;
  final DateTime to;
  final String period;
  final OfficeScope scope;
  final void Function(BankLine) onOpen;

  const _BookFlowDetails({
    required this.incoming,
    required this.account,
    required this.book,
    required this.from,
    required this.to,
    required this.period,
    required this.scope,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = incoming ? brand.success : brand.danger;
    int amount(BankLine l) => incoming ? l.moneyIn : l.moneyOut;
    final lines = [for (final l in book.lines) if (amount(l) > 0) l]..sort((a, b) => b.onDay.compareTo(a.onDay));
    final total = incoming ? book.moneyIn : book.moneyOut;
    final largest = lines.isEmpty ? null : lines.reduce((a, b) => amount(b) > amount(a) ? b : a);
    final start = from.isBefore(account.openingOn) ? account.openingOn : from;
    final days = BhutanTime.daysBetween(start, to) + 1;
    final branches = scope.manyBranches ? detailTotals([for (final l in lines) if (l.branch != null) l], (l) => l.branch!, amount) : const [];
    return DetailsDialog(
      icon: incoming ? Icons.south_west_rounded : Icons.north_east_rounded,
      color: tone,
      title: incoming ? 'Money in' : 'Money out',
      subtitle: '${account.title} · $period',
      children: [
        DetailFacts([
          (formatNu(total), 'In all'),
          ('${lines.length}', lines.length == 1 ? 'Line' : 'Lines'),
          (largest == null ? '–' : formatNu(amount(largest)), largest == null ? 'Largest' : 'Largest: ${formatShortDate(largest.onDay)}'),
        ]),
        if (lines.isEmpty)
          DetailEmpty('No money ${incoming ? 'came in' : 'went out'} in $period.')
        else ...[
          const DetailHeading('What it was'),
          for (final (kind, sum, count) in detailTotals(lines, _lineKind, amount))
            DetailShare(
              icon: Icons.label_outline_rounded,
              label: kind,
              note: detailCount(count, 'line'),
              value: formatNu(sum),
              share: DetailShare.of(sum, total),
              color: tone,
            ),
          if (branches.isNotEmpty) ...[
            const DetailHeading('By branch'),
            for (final (branch, sum, count) in branches)
              DetailShare(
                icon: Icons.store_mall_directory_outlined,
                label: branch,
                note: detailCount(count, 'line'),
                value: formatNu(sum),
                share: DetailShare.of(sum, total),
                color: tone,
              ),
          ],
          if (days <= 62 && days > 1) ...[
            const DetailHeading('Day by day'),
            DetailBars(
              bars: [
                for (var i = 0; i < days; i++)
                  () {
                    final day = DateTime(start.year, start.month, start.day + i);
                    final sum = lines.where((l) => l.onDay == day).fold(0, (s, l) => s + amount(l));
                    return (label: _dayLabel(day, days), tip: '${formatShortDate(day)}: ${formatNu(sum)}', value: sum);
                  }(),
              ],
              color: tone,
              empty: 'Nothing these days.',
            ),
          ],
          const DetailHeading('Every line', trailing: 'Tap one to move or change it'),
          DetailRows([
            for (final l in lines)
              _lineRow(context, l, branch: scope.manyBranches ? l.branch : null, onTap: () {
                Navigator.pop(context);
                onOpen(l);
              }),
          ]),
        ],
      ],
    );
  }
}

/// For the Overview's In the bank: the same details as the bank book's card.
Widget officeInTheBankDetails({required BankBalances balances, required void Function(BankAccount) onOpen}) =>
    _InTheBankDetails(balances: balances, onOpen: onOpen);
