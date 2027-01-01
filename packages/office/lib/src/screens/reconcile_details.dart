part of 'bank_screens.dart';

// The dialogs of Bank reconciliation: what is behind each card, a line of
// either side (match, record, note), a match, and the reports.

String _signedChhetrum(int net) => net >= 0 ? '+ ${formatChhetrum(net)}' : '- ${formatChhetrum(-net)}';

Widget _saidRow(BuildContext context, BankStatementLine l, {VoidCallback? onTap, Widget? leading}) => DetailRow(
      leading: leading,
      title: l.title,
      subtitle: [formatShortDate(l.onDay), 'Bank', l.kind.label, if (l.numbers.isNotEmpty) l.numbers, if (l.note case final v?) v].join(' · '),
      value: _signedChhetrum(l.net),
      onTap: onTap,
    );

Widget _bookedRow(BuildContext context, BookLine l, {VoidCallback? onTap, Widget? leading}) => DetailRow(
      leading: leading,
      title: l.line.details,
      subtitle: [formatShortDate(l.line.onDay), 'Book', if (l.line.reference.isNotEmpty) l.line.reference, if (l.line.branch case final v?) v, if (l.note case final v?) v].join(' · '),
      value: _signedChhetrum(l.net),
      onTap: onTap,
    );

/// The two balances, each brought to the same figure.
class _WorkingDetails extends StatelessWidget {
  final DateTime month;
  final Reconciliation all;

  const _WorkingDetails({required this.month, required this.all});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final f = all.figures;
    final left = f.unexplained;
    return DetailsDialog(
      icon: Icons.balance_outlined,
      color: brand.accent,
      title: 'How the balances agree',
      subtitle: 'At the end of ${formatMonth(month)}',
      children: [
        const DetailHeading('The bank'),
        DetailBox([
          DetailLine('Balance on the statement', f.statement == null ? 'Not given' : formatChhetrum(f.statement!), bold: true),
          for (final e in byReason(all.bookOnly, bookOnlyReason).entries)
            DetailLine(e.key, _signedChhetrum(e.value.fold(0, (s, l) => s + l.net)), note: detailCount(e.value.length, 'line'), indent: true),
          const Divider(height: 14),
          DetailLine('Adjusted bank balance', f.adjustedBank == null ? '' : formatChhetrum(f.adjustedBank!), bold: true, total: true),
        ]),
        const DetailHeading('Your book'),
        DetailBox([
          DetailLine('Balance in the bank book', formatChhetrum(f.book), bold: true),
          for (final e in byReason(all.bankOnly, bankOnlyReason).entries)
            DetailLine(e.key, _signedChhetrum(e.value.fold(0, (s, l) => s + l.net)), note: detailCount(e.value.length, 'line'), indent: true),
          if (f.rounding != 0) DetailLine('Rounding', _signedChhetrum(f.rounding), note: 'the book is in whole Ngultrum', indent: true),
          const Divider(height: 14),
          DetailLine('Adjusted book balance', formatChhetrum(f.adjustedBook + f.rounding), bold: true, total: true),
        ]),
        const SizedBox(height: 12),
        DetailNote(
          icon: left == 0 ? Icons.check_circle_rounded : Icons.info_outline_rounded,
          color: left == 0 ? brand.success : brand.warning,
          text: left == null
              ? 'Give the balance the statement ends with to compare the two.'
              : left == 0
                  ? 'The two agree.'
                  : '${formatChhetrum(left.abs())} is unexplained. Check that every line of the statement is here, and its closing balance. '
                      'If you started in the middle, a cheque or deposit from before then may still have been on its way: open it from a line\'s matches, or start earlier.',
        ),
      ],
    );
  }
}

class _MatchedDetails extends StatelessWidget {
  final DateTime month;
  final Reconciliation all;
  final void Function(BankMatch) onOpen;

  const _MatchedDetails({required this.month, required this.all, required this.onOpen});

  @override
  Widget build(BuildContext context) => DetailsDialog(
        icon: Icons.link_rounded,
        color: context.brand.success,
        title: 'Matched',
        subtitle: formatMonth(month),
        children: [
          DetailFacts([for (final h in MatchHow.values) ('${all.matches.where((m) => m.how == h).length}', h.label)]),
          const DetailHeading('Every match'),
          if (all.matches.isEmpty)
            const DetailEmpty('Nothing is matched yet.')
          else
            DetailRows([
              for (final m in all.matches)
                DetailRow(
                  title: m.title,
                  subtitle: [formatShortDate(m.onDay), m.how.label, if (m.by case final v?) v].join(' · '),
                  value: _signedChhetrum(m.net),
                  onTap: () {
                    Navigator.pop(context);
                    onOpen(m);
                  },
                ),
            ]),
        ],
      );
}

class _UnmatchedDetails extends StatelessWidget {
  final DateTime month;
  final Reconciliation all;
  final void Function(BankStatementLine) onBank;
  final void Function(BookLine) onBook;

  const _UnmatchedDetails({required this.month, required this.all, required this.onBank, required this.onBook});

  @override
  Widget build(BuildContext context) {
    final f = all.figures;
    void open(VoidCallback then) {
      Navigator.pop(context);
      then();
    }

    return DetailsDialog(
      icon: Icons.link_off_rounded,
      color: context.brand.warning,
      title: 'Unmatched',
      subtitle: 'At the end of ${formatMonth(month)}, months before included',
      children: [
        DetailFacts([
          (_signedChhetrum(f.bankIn - f.bankOut), 'At the bank only'),
          (_signedChhetrum(f.bookIn - f.bookOut), 'In the book only'),
        ]),
        if (all.unmatched == 0) const DetailEmpty('Everything is matched.'),
        for (final e in byReason(all.bankOnly, bankOnlyReason).entries) ...[
          DetailHeading(e.key, trailing: detailCount(e.value.length, 'line')),
          DetailRows([for (final l in e.value) _saidRow(context, l, onTap: () => open(() => onBank(l)))]),
        ],
        for (final e in byReason(all.bookOnly, bookOnlyReason).entries) ...[
          DetailHeading(e.key, trailing: detailCount(e.value.length, 'line')),
          DetailRows([for (final l in e.value) _bookedRow(context, l, onTap: () => open(() => onBook(l)))]),
        ],
      ],
    );
  }
}

/// Money with chhetrum in a form.
class _ChhetrumField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool negative;

  const _ChhetrumField({required this.controller, required this.label, this.negative = false});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.numberWithOptions(decimal: true, signed: negative),
        decoration: InputDecoration(labelText: '$label *', prefixText: 'Nu. ', hintText: '1250.50'),
        validator: (v) {
          final n = parseChhetrum(v ?? '');
          if (n == null) return 'An amount like 1250 or 1250.50';
          return !negative && n <= 0 ? 'More than 0' : null;
        },
      );
}

String _plainChhetrum(int amount) => amount % 100 == 0 ? '${amount ~/ 100}' : (amount / 100).toStringAsFixed(2);

/// The balance the statement ends the month with.
class _StatementBalanceDialog extends ConsumerStatefulWidget {
  final BankAccount account;
  final DateTime month;
  final int? value;

  /// What the bank printed beside the month's last line.
  final int? suggested;

  const _StatementBalanceDialog({required this.account, required this.month, this.value, this.suggested});

  @override
  ConsumerState<_StatementBalanceDialog> createState() => _StatementBalanceDialogState();
}

class _StatementBalanceDialogState extends OfficeFormState<_StatementBalanceDialog> {
  late final _balance = TextEditingController(text: switch (widget.value ?? widget.suggested) { null => '', final v => _plainChhetrum(v) });

  @override
  void dispose() {
    _balance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.account_balance_outlined,
        title: 'Bank statement balance',
        subtitle: '${widget.account.title}, at the end of ${formatDate(monthEnd(widget.month))}',
        save: 'Save',
        width: 440,
        onSave: () => submit(
            () => ref.read(officeRepositoryProvider).setStatementBalance(widget.account.id, widget.month, parseChhetrum(_balance.text)!), 'Saved'),
        children: [
          _ChhetrumField(controller: _balance, label: 'Closing balance', negative: true),
          FormHint(widget.suggested == null
              ? 'The closing balance on the bank\'s statement. Put - before it when the account is overdrawn.'
              : 'The last line of the statement says ${formatChhetrum(widget.suggested!)}.'),
        ],
      );
}

/// A line of the statement typed in, or put right.
class _LineForm extends ConsumerStatefulWidget {
  final BankAccount account;
  final DateTime first;
  final DateTime month;
  final BankStatementLine? line;

  const _LineForm({required this.account, required this.first, required this.month, this.line});

  @override
  ConsumerState<_LineForm> createState() => _LineFormState();
}

class _LineFormState extends OfficeFormState<_LineForm> {
  late final BankStatementLine? _old = widget.line;
  late DateTime? _on = _old?.onDay ?? _start;
  late bool _in = (_old?.moneyIn ?? 1) > 0;
  late StatementKind _kind = _old?.kind ?? StatementKind.other;
  late final _amount = TextEditingController(text: _old == null ? '' : _plainChhetrum(_old.net.abs()));
  late final _text = TextEditingController(text: _old?.description ?? '');
  late final _ref = TextEditingController(text: _old?.reference ?? '');
  late final _cheque = TextEditingController(text: _old?.chequeNo ?? '');

  DateTime get _start {
    final end = monthEnd(widget.month);
    final today = BhutanTime.today();
    final day = end.isAfter(today) ? today : end;
    return day.isBefore(widget.first) ? widget.first : day;
  }

  @override
  void dispose() {
    for (final c in [_amount, _text, _ref, _cheque]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final kind = _kind == StatementKind.other ? StatementKind.guess(_text.text, isIn: _in, cheque: _cheque.text.trim().isNotEmpty) : _kind;
    submit(
        () => ref.read(officeRepositoryProvider).saveStatementLine(
            widget.account.id,
            {
              'on_day': isoDay(_on!),
              'kind': kind.value,
              'description': _text.text.trim(),
              'reference': _ref.text.trim(),
              'cheque_no': _cheque.text.trim(),
              'money_in': _in ? parseChhetrum(_amount.text)! : 0,
              'money_out': _in ? 0 : parseChhetrum(_amount.text)!,
            },
            lineId: _old?.id),
        _old == null ? 'Added to the statement' : 'Saved');
  }

  @override
  Widget build(BuildContext context) => dialog(
        icon: Icons.receipt_long_outlined,
        title: _old == null ? 'Add a statement line' : 'Change the statement line',
        subtitle: '${widget.account.title}: as the bank\'s statement has it.',
        save: _old == null ? 'Add' : 'Save',
        onSave: _save,
        children: [
          Wrap(spacing: 8, children: [
            for (final (isIn, label) in const [(true, 'Money in'), (false, 'Money out')])
              ChoiceChip(label: Text(label), selected: _in == isIn, onSelected: (_) => setState(() => _in = isIn)),
          ]),
          formGap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: day('Day', _on, (d) => _on = d, first: widget.first)),
            const SizedBox(width: 12),
            Expanded(child: _ChhetrumField(controller: _amount, label: 'Amount')),
          ]),
          formGap,
          text(_text, 'Particulars', max: 200, hint: 'As the bank wrote it'),
          formGap,
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: text(_ref, 'Reference no.')),
            const SizedBox(width: 12),
            Expanded(child: text(_cheque, 'Cheque no.', max: 30)),
          ]),
          formGap,
          DropdownButtonFormField<StatementKind>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Type', helperText: 'Other: worked out from the particulars'),
            items: [for (final k in StatementKind.values) DropdownMenuItem(value: k, child: Text(k.label))],
            onChanged: (k) => setState(() => _kind = k ?? _kind),
          ),
        ],
      );
}

/// What an open line can be matched to, nearest first: the other side's lines
/// of the same direction, and its own side's opposite of the same money (a
/// reversal). A line of any amount can be ticked, several together.
class _Choices extends StatelessWidget {
  final int net;
  final List<BankStatementLine> bank;
  final List<BookLine> book;
  final Set<String> chosen;
  final void Function(String key) onToggle;

  const _Choices({required this.net, required this.bank, required this.book, required this.chosen, required this.onToggle});

  static const shown = 40;

  static List<T> _nearest<T>(List<T> all, int net, DateTime day, int Function(T) netOf, DateTime Function(T) dayOf) {
    int rank(T l) => ((netOf(l) - net).abs() < 100 ? 0 : 100000) + (dayOf(l).difference(day).inDays).abs();
    return [...all]..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  static List<BookLine> bookFor(Reconciliation all, BankStatementLine l) => _nearest(
      [for (final k in all.book) if (k.matchId == null && !k.later && k.net.sign == l.net.sign) k], l.net, l.onDay, (k) => k.net, (k) => k.line.onDay);

  static List<BankStatementLine> bankFor(Reconciliation all, BookLine l) => _nearest(
      [for (final b in all.statement) if (b.matchId == null && !b.later && b.net.sign == l.net.sign) b], l.net, l.line.onDay, (b) => b.net, (b) => b.onDay);

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    Widget mark(String key) =>
        Icon(chosen.contains(key) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, color: chosen.contains(key) ? brand.accent : brand.muted, size: 22);
    final rows = [
      for (final l in bank.take(shown)) _saidRow(context, l, leading: mark(l.id), onTap: () => onToggle(l.id)),
      for (final l in book.take(shown)) _bookedRow(context, l, leading: mark(l.key), onTap: () => onToggle(l.key)),
    ];
    if (rows.isEmpty) return const DetailEmpty('Nothing on the other side it could be.');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      DetailRows(rows),
      if (bank.length > shown || book.length > shown)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('The nearest $shown are shown.', style: TextStyle(fontSize: 12.5, color: brand.muted))),
    ]);
  }
}

/// How the ticked lines compare with the line being matched.
Widget _tally(BuildContext context, int net, int chosen) {
  final brand = context.brand;
  final apart = net - chosen;
  final same = apart.abs() < 100;
  return Padding(
    padding: const EdgeInsets.only(top: 10),
    child: DetailNote(
      icon: same ? Icons.check_circle_rounded : Icons.info_outline_rounded,
      color: same ? brand.success : brand.warning,
      text: same ? 'The same money${apart == 0 ? '' : ', but for the chhetrum'}.' : 'Ticked ${_signedChhetrum(chosen)}: ${formatChhetrum(apart.abs())} apart.',
    ),
  );
}

/// Saves a note on a line of either side; [quick] ones fill it in.
class _NoteField extends StatelessWidget {
  final TextEditingController controller;
  final List<String> quick;
  final VoidCallback? onSave;

  const _NoteField({required this.controller, required this.quick, required this.onSave});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [for (final q in quick) ActionChip(label: Text(q), onPressed: onSave == null ? null : () => controller.text = q)]),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextField(controller: controller, maxLength: 200, decoration: const InputDecoration(labelText: 'Note', counterText: ''))),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: WithShortcut(
              keys: OfficeKeys.saveNote,
              label: 'Save note',
              onPressed: onSave,
              child: OutlinedButton(onPressed: onSave, child: ShortcutLabel('Save note', OfficeKeys.saveNote.label)),
            ),
          ),
        ]),
      ]);
}

/// The parts both line dialogs share: ticking, matching and noting.
abstract class _OpenLineState<W extends ConsumerStatefulWidget> extends ConsumerState<W> {
  final chosen = <String>{};
  bool saving = false;

  void toggle(String key) => setState(() => chosen.contains(key) ? chosen.remove(key) : chosen.add(key));

  Future<void> act(Future<void> Function() action, String done) async {
    setState(() => saving = true);
    final ok = await runAction(context, action, success: done);
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context, true);
  }

  /// Another dialog on top; when it changed something, this one closes too.
  Future<void> over(Widget dialog) async {
    final done = await showAppDialog<bool>(context: context, builder: (_) => dialog);
    if (done == true && mounted) Navigator.pop(context, true);
  }
}

class _StatementLineDialog extends ConsumerStatefulWidget {
  final BankAccount account;
  final List<BankAccount> others;
  final List<Venue> branches;
  final BankStatementLine line;
  final Reconciliation all;
  final BookLine? suggested;
  final String? problem;

  const _StatementLineDialog(
      {required this.account, required this.others, required this.branches, required this.line, required this.all, this.suggested, this.problem});

  @override
  ConsumerState<_StatementLineDialog> createState() => _StatementLineDialogState();
}

class _StatementLineDialogState extends _OpenLineState<_StatementLineDialog> {
  late final _note = TextEditingController(text: widget.line.note ?? '');
  late final _book = _Choices.bookFor(widget.all, widget.line);

  /// The same money the other way on the statement: it was reversed.
  late final _reversed = [
    for (final b in widget.all.statement) if (b.matchId == null && !b.later && b.id != widget.line.id && b.net == -widget.line.net) b,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.suggested != null) chosen.add(widget.suggested!.key);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final l = widget.line;
    final repo = ref.read(officeRepositoryProvider);
    final locked = widget.all.finished || l.later;
    final book = [for (final k in _book) if (chosen.contains(k.key)) k];
    final bank = [for (final b in _reversed) if (chosen.contains(b.id)) b];
    // What the ticked lines should come to: the book's, less a reversal's.
    final sum = book.fold<int>(0, (s, k) => s + k.net) - bank.fold<int>(0, (s, b) => s + b.net);
    final same = chosen.isNotEmpty && (l.net - sum).abs() < (book.isEmpty ? 1 : 100);
    final change = saving ? null : () => over(_LineForm(account: widget.account, first: widget.all.start!, month: l.onDay, line: l));
    final remove = saving
        ? null
        : () async {
            final sure = await confirmAction(context,
                title: 'Remove this statement line?', message: '${l.title}, ${formatChhetrum(l.net.abs())}. Only when it isn\'t on the bank\'s statement.',
                confirmLabel: 'Remove', destructive: true);
            if (sure && mounted) await act(() => repo.deleteStatementLine(l.id), 'Removed');
          };
    final addToBook = saving || !widget.account.isActive
        ? null
        : () => l.plainEntry != null
            ? act(() => repo.addToBook(l.id, {'kind': l.plainEntry!.value}), 'Added to the book')
            : over(_EntryDialog(account: widget.account, others: widget.others, branches: widget.branches, statement: l));
    final addLabel = l.plainEntry != null ? 'Add to the book as ${l.plainEntry!.label.toLowerCase()}' : 'Add to the book';
    return AppDialog(
      scrollable: true,
      icon: Icons.receipt_long_outlined,
      title: Text(l.title),
      subtitle: ['On the bank\'s statement', formatDate(l.onDay), l.kind.label, if (l.numbers.isNotEmpty) l.numbers].join(' · '),
      width: 600,
      busy: saving,
      footerStart: locked
          ? null
          : Row(mainAxisSize: MainAxisSize.min, children: [
              WithShortcut(
                keys: OfficeKeys.change,
                label: 'Change this line',
                onPressed: change,
                child: IconButton(
                    tooltip: shortcutTip(context, 'Change this line', OfficeKeys.change.label), onPressed: change, icon: const Icon(Icons.edit_outlined)),
              ),
              WithShortcut(
                keys: WindowKeys.remove,
                label: 'Remove this line',
                onPressed: remove,
                child: IconButton(
                    tooltip: shortcutTip(context, 'Remove this line', WindowKeys.remove.label),
                    color: brand.danger,
                    onPressed: remove,
                    icon: const Icon(Icons.delete_outline_rounded)),
              ),
            ]),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${l.moneyIn > 0 ? 'Money in' : 'Money out'} ${formatChhetrum(l.net.abs())}', style: listType(context).strong.copyWith(fontSize: 20)),
        const SizedBox(height: 10),
        if (widget.problem != null) DetailNote(icon: Icons.warning_amber_rounded, color: brand.warning, text: widget.problem!),
        if (locked)
          DetailNote(icon: Icons.lock_outline_rounded, text: l.later ? 'It is matched in a later month. Undo that there.' : 'This month is finished.')
        else ...[
          const DetailHeading('Not in the book yet?'),
          Align(
            alignment: Alignment.centerLeft,
            child: WithShortcut(
              keys: OfficeKeys.add,
              label: addLabel,
              onPressed: addToBook,
              child: OutlinedButton.icon(
                  onPressed: addToBook, icon: const Icon(Icons.playlist_add_rounded, size: 18), label: ShortcutLabel(addLabel, OfficeKeys.add.label)),
            ),
          ),
          DetailHeading('Already in the book?', trailing: 'Tick one, or several that add up'),
          _Choices(net: l.net, bank: _reversed, book: _book, chosen: chosen, onToggle: toggle),
          if (chosen.isNotEmpty) _tally(context, l.net, sum),
          const DetailHeading('Or note why it differs'),
          _NoteField(
              controller: _note,
              quick: const ['The bank\'s mistake, to be put right', 'To be checked'],
              onSave: saving ? null : () => act(() => repo.noteLine(widget.account.id, l.id, _note.text), 'Saved')),
        ],
      ]),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
        if (!locked)
          SubmitButton(
            'Match',
            onPressed: saving || !same
                ? null
                : () => act(() => repo.matchLines(widget.account.id, [(bank: [l, ...bank], book: book)], how: MatchHow.manual), 'Matched'),
          ),
      ],
    );
  }
}

class _BookLineDialog extends ConsumerStatefulWidget {
  final String venueId;
  final BankAccount account;
  final List<BankAccount> others;
  final List<Venue> branches;
  final BookLine line;
  final Reconciliation all;
  final BankStatementLine? suggested;
  final String? problem;

  const _BookLineDialog(
      {required this.venueId, required this.account, required this.others, required this.branches, required this.line, required this.all, this.suggested, this.problem});

  @override
  ConsumerState<_BookLineDialog> createState() => _BookLineDialogState();
}

class _BookLineDialogState extends _OpenLineState<_BookLineDialog> {
  late final _note = TextEditingController(text: widget.line.note ?? '');
  late final _bank = _Choices.bankFor(widget.all, widget.line);
  late final _reversed = [
    for (final k in widget.all.book) if (k.matchId == null && !k.later && k.key != widget.line.key && k.net == -widget.line.net) k,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.suggested != null) chosen.add(widget.suggested!.id);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final k = widget.line;
    final l = k.line;
    final repo = ref.read(officeRepositoryProvider);
    final locked = widget.all.finished || k.later;
    final bank = [for (final b in _bank) if (chosen.contains(b.id)) b];
    final book = [for (final b in _reversed) if (chosen.contains(b.key)) b];
    final sum = bank.fold<int>(0, (s, b) => s + b.net) - book.fold<int>(0, (s, b) => s + b.net);
    final same = chosen.isNotEmpty && (k.net - sum).abs() < (bank.isEmpty ? 1 : 100);
    final changeLabel = l.canMove ? 'Move account' : 'Change entry';
    final change = saving
        ? null
        : () => over(l.canMove
            ? _MoveDialog(venueId: widget.venueId, line: l, from: widget.account, accounts: widget.others)
            : _EntryDialog(account: widget.account, others: widget.others, line: l, branches: widget.branches));
    return AppDialog(
      scrollable: true,
      icon: Icons.menu_book_outlined,
      title: Text(l.details),
      subtitle: ['In your bank book', formatDate(l.onDay), if (l.reference.isNotEmpty) l.reference, if (l.branch case final v?) v].join(' · '),
      width: 600,
      busy: saving,
      // The same forms as the Bank book's.
      footerStart: locked
          ? null
          : WithShortcut(
              keys: OfficeKeys.change,
              label: changeLabel,
              onPressed: change,
              child: TextButton.icon(
                  onPressed: change,
                  icon: Icon(l.canMove ? Icons.swap_horiz_rounded : Icons.edit_outlined, size: 18),
                  label: ShortcutLabel(changeLabel, OfficeKeys.change.label)),
            ),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${l.moneyIn > 0 ? 'Money in' : 'Money out'} ${formatChhetrum(k.net.abs())}', style: listType(context).strong.copyWith(fontSize: 20)),
        const SizedBox(height: 10),
        if (widget.problem != null) DetailNote(icon: Icons.warning_amber_rounded, color: brand.warning, text: widget.problem!),
        if (locked)
          DetailNote(icon: Icons.lock_outline_rounded, text: k.later ? 'The bank showed it in a later month, and it is matched there.' : 'This month is finished.')
        else ...[
          DetailHeading('On the statement?', trailing: 'Tick one, or several that add up'),
          _Choices(net: k.net, bank: _bank, book: _reversed, chosen: chosen, onToggle: toggle),
          if (chosen.isNotEmpty) _tally(context, k.net, sum),
          const DetailHeading('Or note why the bank hasn\'t shown it'),
          _NoteField(
              controller: _note,
              quick: [l.moneyIn > 0 ? 'Not credited by the bank yet' : 'Cheque not presented yet', 'Wrong entry, to be checked'],
              onSave: saving ? null : () => act(() => repo.noteLine(widget.account.id, l.id, _note.text, source: l.source), 'Saved')),
        ],
      ]),
      actions: [
        TextButton(onPressed: saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
        if (!locked)
          SubmitButton(
            'Match',
            onPressed: saving || !same
                ? null
                : () => act(() => repo.matchLines(widget.account.id, [(bank: bank, book: [k, ...book])], how: MatchHow.manual), 'Matched'),
          ),
      ],
    );
  }
}

/// The lines of a match, and undoing it.
class _MatchDialog extends ConsumerStatefulWidget {
  final BankMatch match;
  final bool finished;

  const _MatchDialog({required this.match, required this.finished});

  @override
  ConsumerState<_MatchDialog> createState() => _MatchDialogState();
}

class _MatchDialogState extends _OpenLineState<_MatchDialog> {
  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    Future<void> undo() async {
      final sure = await confirmAction(context,
          title: 'Undo this match?', message: 'Its lines are not matched any more. You can match them again.', confirmLabel: 'Undo match', destructive: true);
      if (sure && mounted) await act(() => ref.read(officeRepositoryProvider).undoMatch(m.id), 'Match undone');
    }

    return AppDialog(
      scrollable: true,
      icon: Icons.link_rounded,
      title: Text(m.cancels ? 'Cancel each other out' : 'Matched'),
      subtitle: [m.how.label, if (m.by case final v?) v, formatMoment(m.at)].join(' · '),
      width: 560,
      busy: saving,
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (m.statement.isNotEmpty) ...[
          const DetailHeading('On the bank\'s statement'),
          DetailRows([for (final l in m.statement) _saidRow(context, l)]),
        ],
        if (m.book.isNotEmpty) ...[
          const DetailHeading('In your book'),
          DetailRows([for (final l in m.book) _bookedRow(context, l)]),
        ],
        if (m.rounding != 0) ...[
          const SizedBox(height: 10),
          DetailNote(icon: Icons.info_outline_rounded, text: '${formatChhetrum(m.rounding.abs())} apart: the book is in whole Ngultrum.'),
        ],
        if (m.how == MatchHow.added && !widget.finished) ...[
          const SizedBox(height: 10),
          const DetailNote(icon: Icons.info_outline_rounded, text: 'Undoing leaves the entry in the book. Remove it there if it is wrong.'),
        ],
      ]),
      actions: [
        if (!widget.finished)
          RemoveButton(label: 'Undo match', icon: Icons.link_off_rounded, onPressed: saving ? null : undo),
        FilledButton(onPressed: saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Close', WindowKeys.close)),
      ],
    );
  }
}

/// Every report, each to Excel or print.
class _ReportsDialog extends ConsumerWidget {
  final OfficeScope scope;
  final BankAccount account;
  final DateTime month;
  final Reconciliation all;

  const _ReportsDialog({required this.scope, required this.account, required this.month, required this.all});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(officeRepositoryProvider);
    final end = monthEnd(month);
    String file(String title) => '$title ${account.bankShort} ${account.accountNumber} ${isoDay(month).substring(0, 7)}';
    String print(ReconReport r) => officePrintHtml(
          organisation: scope.organisationName,
          title: r.title,
          subtitle: '${account.bankLabel} · ${account.accountName} · A/c ${account.accountNumber}',
          details: [
            ('Month', formatMonth(month)),
            ('Status', all.finished ? 'Finished${all.finishedBy == null ? '' : ' by ${all.finishedBy}'}' : 'Not finished'),
          ],
          tables: [(heading: null, columns: r.columns, rows: r.printed, footer: r.footer, numeric: r.money)],
          signatures: r.title == 'Bank Reconciliation Statement' ? const ['Prepared by', 'Checked by'] : const [],
        );

    Future<void> printed(Future<String> Function() html) async {
      try {
        final page = await html();
        if (context.mounted) await printOfficePage(context, () => page);
      } catch (e) {
        if (context.mounted) showFeedback(context, friendlyError(e), problem: true);
      }
    }

    Widget row(String title, String about, Future<Spreadsheet> Function() sheet, Future<String> Function() html) {
      final type = listType(context);
      return Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          child: Row(children: [
            // The whole name on a phone too.
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: type.strong), Text(about, style: type.small)]),
            ),
            IconButton(tooltip: 'Print $title', onPressed: () => printed(html), icon: const Icon(Icons.print_outlined, size: 20)),
            ExportButton(compact: true, shortcut: false, fileName: file(title), load: sheet),
          ]),
        );
    }

    Widget report(String title, String about, Future<ReconReport> Function() load) => row(title, about, () async => (await load()).sheet, () async => print(await load()));

    Future<BankBook> book() => repo.bankBook(account.id, from: month, to: end);
    return DetailsDialog(
      icon: Icons.summarize_outlined,
      color: context.brand.accent,
      title: 'Reports',
      subtitle: '${account.title} · ${formatMonth(month)}',
      children: [
        DetailRows([
          report('Bank Reconciliation Statement', 'The two balances, and all that is between them', () async => reconciliationStatement(all, month)),
          report('Bank Transaction Statement', 'The bank\'s lines of the month', () async => bankTransactions(all, month)),
          row('Cash Book Statement', 'Your bank book for the month', () async => _bookSheet(account, await book(), month, end),
              () async => _bookPrint(scope, account, await book(), formatMonth(month), month)),
          report('Matched Transaction Report', 'What is in both, and who matched it', () async => matchedReport(all)),
          report('Unmatched Transaction Report', 'What is on one side only, and why', () async => unmatchedReport(all)),
          report('Bank Charges Report', 'What the bank charged', () async => chargesReport(all, month)),
          report('Monthly Reconciliation Summary', 'Every month from the first', () async => monthlySummary(await repo.reconciliationMonths(account.id))),
          report('Bank Balance Difference Report', 'Why the two balances differ, by reason', () async => balanceDifference(all)),
          report('Reconciliation Audit Report', 'Who did what, and when', () async => auditReport(await repo.reconciliationAudit(account.id))),
        ]),
      ],
    );
  }
}
