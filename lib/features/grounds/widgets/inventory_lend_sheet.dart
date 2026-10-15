import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/bhutan_time.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/inventory_item.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/info_note.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/sheet_title.dart';
import '../data/inventory_repository.dart';
import '../providers/inventory_providers.dart';
import 'count_stepper.dart';
import 'inventory_icon.dart';

enum _BackBy { afterGame, tonight, none }

/// Lending balls, bibs and the rest to a team (or anyone): who, what and
/// how many (only what's on the shelf), and when it should be back. Those
/// playing today are offered first: picking one fills in their team, phone
/// and the end of their game.
class InventoryLendSheet extends ConsumerStatefulWidget {
  final String venueId;
  final Inventory inventory;
  final String? itemId; // to start with one of these chosen

  const InventoryLendSheet({super.key, required this.venueId, required this.inventory, this.itemId});

  @override
  ConsumerState<InventoryLendSheet> createState() => _InventoryLendSheetState();
}

class _InventoryLendSheetState extends ConsumerState<InventoryLendSheet> {
  final _formKey = GlobalKey<FormState>();
  final _borrower = TextEditingController();
  final _phone = TextEditingController();
  late final Map<String, int> _take = {if (widget.itemId case final id?) id: 1};
  PlayingToday? _player;
  _BackBy _backBy = _BackBy.tonight;
  bool _tried = false; // Lend was tapped once: show what's missing
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _borrower.dispose();
    _phone.dispose();
    super.dispose();
  }

  int get _total => _take.values.fold(0, (a, b) => a + b);

  void _pick(PlayingToday p) => setState(() {
        _player = p;
        _borrower.text = p.borrower;
        _phone.text = p.phone?.replaceFirst(AppConstants.countryCode, '') ?? '';
        _backBy = _BackBy.afterGame;
      });

  DateTime? get _dueAt => switch (_backBy) {
        _BackBy.afterGame => _player?.endsAt,
        _BackBy.tonight => BhutanTime.at(BhutanTime.today(), 24),
        _BackBy.none => null,
      };

  Future<void> _lend() async {
    if (_saving) return;
    setState(() => _tried = true);
    final formOk = _formKey.currentState!.validate();
    if (!formOk || _total == 0) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      if (!formOk) revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final borrower = _borrower.text.trim();
    final phone = _phone.text.orNull;
    try {
      await ref.read(inventoryRepositoryProvider).lend(
            venueId: widget.venueId,
            items: [for (final e in _take.entries) if (e.value > 0) (itemId: e.key, quantity: e.value)],
            borrower: borrower,
            phone: phone == null ? null : PhoneUtils.toInternational(phone),
            bookingId: _player?.bookingId,
            dueAt: _dueAt,
          );
      invalidateInventory(ref.invalidate, widget.venueId);
      navigator.pop();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(AppStrings.lentToDone(borrower))));
    } catch (e) {
      if (!mounted) return;
      final short = e is PostgrestException && e.code == 'KH451';
      if (short) invalidateInventory(ref.invalidate, widget.venueId);
      setState(() => _error = short ? AppStrings.notEnoughOnShelf : ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final playing = ref.watch(playingTodayProvider(widget.venueId)).valueOrNull ?? const [];
    final onShelf = [for (final i in widget.inventory.items) if (i.available > 0) i]
      ..sort((a, b) => InventoryCategory.all.indexOf(a.kindKey).compareTo(InventoryCategory.all.indexOf(b.kindKey)));
    final player = _player;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetTitle(AppStrings.lendToTeam),
              const SizedBox(height: 8),
              const RequiredNote(),
              if (playing.isNotEmpty) ...[
                Text(AppStrings.playingToday, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final t in playing)
                      ChoiceChip(
                        label: Text('${AppStrings.clockTime(t.startsAt)} · ${t.borrower}'),
                        selected: player == t,
                        onSelected: (_) => _pick(t),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _borrower,
                maxLength: 100,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  label: RequiredLabel(AppStrings.lentTo),
                  hintText: AppStrings.lentToHint,
                  counterText: '',
                ),
                // Typed over: no longer the team picked above.
                onChanged: (text) {
                  if (player != null && text.trim() != player.borrower) {
                    setState(() {
                      _player = null;
                      if (_backBy == _BackBy.afterGame) _backBy = _BackBy.tonight;
                    });
                  }
                },
                validator: (v) => (v?.trim() ?? '').isEmpty ? AppStrings.enterBorrower : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: PhoneUtils.inputFormatters,
                decoration: const InputDecoration(
                  labelText: AppStrings.callerPhone,
                  hintText: AppStrings.mobileHint,
                  prefixText: '${AppConstants.countryCode} ',
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty || PhoneUtils.isValidMobile(v!) ? null : AppStrings.invalidMobile,
              ),
              const SizedBox(height: 20),
              const SectionHeader(AppStrings.whatTheyTake, required: true),
              const SizedBox(height: 4),
              if (onShelf.isEmpty)
                const InfoNote(icon: inventoryCardIcon, text: AppStrings.nothingToLend)
              else
                for (final item in onShelf)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(inventoryIcon(item.category), color: p.muted),
                    title: Text(item.name),
                    subtitle: Text(AppStrings.onShelfCount(item.available)),
                    trailing: CountStepper(
                      value: _take[item.id] ?? 0,
                      max: item.available,
                      label: item.name,
                      onChanged: (n) => setState(() => _take[item.id] = n),
                    ),
                  ),
              if (_tried && _total == 0) const InlineError(AppStrings.chooseSomethingToLend),
              const SizedBox(height: 16),
              Text(AppStrings.backBy, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (player != null)
                    ChoiceChip(
                      label: Text(AppStrings.backAfterGame(player.endsAt)),
                      selected: _backBy == _BackBy.afterGame,
                      onSelected: (_) => setState(() => _backBy = _BackBy.afterGame),
                    ),
                  ChoiceChip(
                    label: const Text(AppStrings.backTonight),
                    selected: _backBy == _BackBy.tonight,
                    onSelected: (_) => setState(() => _backBy = _BackBy.tonight),
                  ),
                  ChoiceChip(
                    label: const Text(AppStrings.backNoTime),
                    selected: _backBy == _BackBy.none,
                    onSelected: (_) => setState(() => _backBy = _BackBy.none),
                  ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: _total == 0 ? AppStrings.lend : AppStrings.lendCount(_total),
                isLoading: _saving,
                onPressed: onShelf.isEmpty ? null : _lend,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
