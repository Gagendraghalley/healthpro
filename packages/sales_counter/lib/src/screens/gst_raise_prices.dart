part of 'gst_settings_screen.dart';

/// Every counter price raised by GST, looked over first: what each costs now
/// and after. Raising them also turns Counter prices include GST on. True
/// when it was done.
class _RaisePrices extends ConsumerStatefulWidget {
  final String venueId;

  const _RaisePrices({required this.venueId});

  @override
  ConsumerState<_RaisePrices> createState() => _RaisePricesState();
}

class _RaisePricesState extends ConsumerState<_RaisePrices> {
  bool _saving = false;

  Future<void> _raise(GstPrices p) async {
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(salesRepositoryProvider).raisePricesByGst(widget.venueId, rate: p.rate, again: p.raisedAt != null),
        success: 'Prices raised: they include GST now');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(gstPricesProvider(widget.venueId));
    final p = value.valueOrNull;
    final brand = context.brand;
    final many = p != null && {for (final i in p.items) i.branch}.length > 1;
    return PosDialog(
      icon: Icons.trending_up_rounded,
      title: 'Raise prices by GST',
      subtitle: p == null ? null : 'By ${p.rate}%, to the nearest Ngultrum, at every branch.',
      width: 520,
      busy: _saving,
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PosPrimaryButton(
          label: p == null || p.items.isEmpty ? 'Raise' : 'Raise ${detailCount(p.items.length, 'price')}',
          submits: true,
          expand: false,
          height: 44,
          busy: _saving,
          onPressed: p == null || p.items.isEmpty ? null : () => _raise(p),
        ),
      ],
      child: AsyncValueView<GstPrices>(
        value: value,
        onRetry: () => ref.invalidate(gstPricesProvider(widget.venueId)),
        data: (p) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (p.raisedAt != null)
            DetailNote(
                icon: Icons.warning_amber_rounded,
                color: brand.warning,
                text: 'These prices were already raised by GST on ${formatDate(BhutanTime.toBhutan(p.raisedAt!))}. Doing it again raises them a second time.'),
          if (p.items.isEmpty)
            const DetailEmpty('There are no prices to raise in Items & stock.')
          else ...[
            DetailNote(
                icon: Icons.info_outline_rounded,
                color: brand.muted,
                text: 'Counter prices include GST is turned on with it, so customers pay the new price and nothing is added on top. '
                    'It can\'t be undone in one go: export Items & stock to Excel first to keep the old prices.'),
            if (p.exempt > 0) DetailNote(icon: Icons.money_off_rounded, color: brand.muted, text: '${detailCount(p.exempt, 'item')} marked No GST: left as ${p.exempt == 1 ? 'it is' : 'they are'}.'),
            const DetailHeading('New prices'),
            DetailRows([
              for (final i in p.items) DetailRow(title: i.name, subtitle: [if (many) i.branch, 'Now ${formatNu(i.price)}'].join(' · '), value: formatNu(i.newPrice)),
            ]),
          ],
        ]),
      ),
    );
  }
}
