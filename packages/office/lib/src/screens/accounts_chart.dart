part of 'accounts_screens.dart';

/// Income and expenses beside each other through the days chosen, added up
/// from the journal, so they come to what the cards say. Nothing for a single
/// day, or with nothing earned or spent.
class _ProfitChart extends ConsumerWidget {
  final OfficeScope scope;
  final Accounts accounts;
  final DateTime from;
  final DateTime to;
  final ValueChanged<String> onOpen;

  const _ProfitChart({required this.scope, required this.accounts, required this.from, required this.to, required this.onOpen});

  // Told apart by colour-blind eyes too, in each theme (green beside red isn't).
  static Color _in(Brand brand) => brand.pick(LightColors.success, const Color(0xFF2FA866));
  static Color _out(Brand brand) => brand.pick(const Color(0xFFD9661A), const Color(0xFFE8701A));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = TimeUnit.of(from, to);
    if (unit.split(from, to).length < 2 || (accounts.income == 0 && accounts.expenses == 0)) return const SizedBox.shrink();
    final brand = context.brand;
    final query = (venueId: scope.venueId, code: null, from: from, to: to);
    final spans = ref.watch(ledgerProvider(query)).whenData((lines) => accounts.through(lines, from, to));

    Widget key(Color color, String name) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(name, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: brand.ink)),
        ]);

    void open(ProfitSpan s) => showAppDialog<void>(
          context: context,
          builder: (_) => DetailsDialog(icon: Icons.bar_chart_rounded, color: brand.accent, title: _spanName(unit, s), subtitle: 'Income and expenses', children: [
            DetailFacts([
              (formatBalance(s.income), 'Income'),
              (formatBalance(s.expenses), 'Expenses'),
              (formatBalance(s.profit), s.profit < 0 ? 'Loss' : 'Profit'),
            ]),
            for (final (kind, title) in const [(AccountKind.income, 'Income'), (AccountKind.expense, 'Expenses')])
              if (accounts.of(kind).any((a) => (s.byAccount[a.code] ?? 0) != 0)) ...[
                DetailHeading(title),
                DetailRows([
                  for (final a in [...accounts.of(kind)]..sort((x, y) => (s.byAccount[y.code] ?? 0).compareTo(s.byAccount[x.code] ?? 0)))
                    if ((s.byAccount[a.code] ?? 0) != 0) DetailRow(title: a.name, value: formatBalance(s.byAccount[a.code]!), onTap: () => onOpen(a.code)),
                ]),
              ],
            if (s.byAccount.values.every((n) => n == 0)) const DetailEmpty('Nothing earned or spent.'),
          ]),
        );

    void list(List<ProfitSpan> all) => showAppDialog<void>(
          context: context,
          builder: (_) => DetailsDialog(
              icon: Icons.bar_chart_rounded,
              color: brand.accent,
              title: 'Income and expenses',
              subtitle: '${formatDate(from)} to ${formatDate(to)}, ${unit.label}',
              children: [
                DetailRows([
                  for (final s in all)
                    DetailRow(
                      title: _spanName(unit, s),
                      subtitle: 'Income ${formatBalance(s.income)} · expenses ${formatBalance(s.expenses)}',
                      value: formatBalance(s.profit),
                      valueNote: s.profit < 0 ? 'Loss' : 'Profit',
                      onTap: () => open(s),
                    ),
                ]),
              ]),
        );

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: PosSection(
        title: 'Income and expenses',
        trailing: spans.hasValue ? ConsoleLink(label: 'All figures', onPressed: () => list(spans.requireValue)) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 16, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            key(_in(brand), 'Income'),
            key(_out(brand), 'Expenses'),
            Text(unit.label, style: TextStyle(fontSize: 12.5, color: brand.muted)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            height: 220,
            child: spans.when(
              loading: () => const Shimmer(child: SkeletonBox(height: 220)),
              error: (e, _) => EmptyNote(
                  icon: Icons.error_outline_rounded, message: friendlyError(e), actionLabel: 'Try again', onAction: () => ref.invalidate(ledgerProvider(query))),
              data: (all) => _PairBars(unit: unit, spans: all, onTap: open),
            ),
          ),
        ]),
      ),
    );
  }
}

String _spanName(TimeUnit unit, ProfitSpan s) => switch (unit) {
      TimeUnit.day => formatDate(s.from),
      TimeUnit.week => s.from == s.to ? formatDate(s.from) : '${formatShortDate(s.from)} to ${formatDate(s.to)}',
      TimeUnit.month => formatMonth(s.from),
      TimeUnit.year => '${s.from.year}',
    };

/// A pair of bars for each span over faint lines with their amounts. Under the
/// mouse a pair lights up and says its figures; a tap opens them.
class _PairBars extends StatelessWidget {
  final TimeUnit unit;
  final List<ProfitSpan> spans;
  final ValueChanged<ProfitSpan> onTap;

  const _PairBars({required this.unit, required this.spans, required this.onTap});

  static const _side = 42.0;
  static const _foot = 24.0;
  static const _head = 8.0;

  String _label(ProfitSpan s) => switch (unit) {
        TimeUnit.day || TimeUnit.week => formatShortDate(s.from),
        TimeUnit.month => formatMonth(s.from).substring(0, 3),
        TimeUnit.year => '${s.from.year}',
      };

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final most = spans.fold(0, (m, s) => math.max(m, math.max(s.income, s.expenses)));
    final step = niceStep(most / 4);
    final steps = math.max(1, (most / step).ceil());
    final small = TextStyle(fontSize: 11, height: 1.2, color: brand.muted, fontFeatures: const [FontFeature.tabularFigures()]);
    return LayoutBuilder(builder: (context, c) {
      final plot = c.maxHeight - _foot - _head;
      final slot = (c.maxWidth - _side) / spans.length;
      final bar = ((slot * 0.72 - 2) / 2).clamp(2.0, 22.0);
      // Every label, or every few when they would touch.
      final every = math.max(1, ((unit == TimeUnit.month ? 30 : 46) / slot).ceil());

      Widget column(int amount, Color color, double t) => Container(
            width: bar,
            // Less than nothing (more given back than taken) has no bar; its figure says so.
            height: amount <= 0 ? 0 : math.max(2.0, plot * amount / (step * steps) * t),
            decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
          );

      return Stack(children: [
        for (var i = 0; i <= steps; i++) ...[
          Positioned(left: _side, right: 0, bottom: _foot + plot * i / steps, child: Container(height: 1, color: brand.glassBorder)),
          Positioned(
            left: 0,
            width: _side - 8,
            bottom: _foot + plot * i / steps - 7,
            height: 14,
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(compactNu(step * i), style: small)),
          ),
        ],
        Positioned.fill(
          left: _side,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(Object.hashAll([for (final s in spans) Object.hash(s.from, s.income, s.expenses)])),
            tween: Tween(begin: 0, end: 1),
            duration: Motion.of(context, Motion.chart),
            curve: Motion.ease,
            builder: (context, t, _) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, s) in spans.indexed)
                Expanded(
                  child: Tooltip(
                    message: '${_spanName(unit, s)}\nIncome ${formatBalance(s.income)}\nExpenses ${formatBalance(s.expenses)}\n'
                        '${s.profit < 0 ? 'Loss' : 'Profit'} ${formatNu(s.profit.abs())}',
                    child: InkWell(
                      onTap: () => onTap(s),
                      borderRadius: BorderRadius.circular(8),
                      hoverColor: brand.accent.withValues(alpha: 0.08),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          column(s.income, _ProfitChart._in(brand), t),
                          const SizedBox(width: 2),
                          column(s.expenses, _ProfitChart._out(brand), t),
                        ]),
                        SizedBox(
                          height: _foot,
                          child: i % every == 0
                              ? OverflowBox(
                                  maxWidth: 60,
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Text(_label(s), maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling, style: small),
                                  ),
                                )
                              : null,
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]);
    });
  }
}
