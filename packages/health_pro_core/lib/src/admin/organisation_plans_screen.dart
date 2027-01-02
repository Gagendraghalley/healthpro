import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/permission_gate.dart';
import '../masters/master_tabs.dart';
import '../org_plans/organisation_plans.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import '../utils/money_input.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/motion.dart';
import '../widgets/page_actions.dart';
import '../widgets/shortcuts.dart';

final _addKey = ShortcutKeys.character('N');

/// Admin -> Master data -> Organisation plans: the Welcome page's section for organisations,
/// all of it kept here. The section (whether it shows, its words and its
/// button), then the plans in their order (move one up or down), each with
/// its name, icon, badge, price, points and button. Up to 4 plans show at
/// once, and one can stand out. Nothing is billed in the app: the cards only
/// say what Health Pro charges.
class AdminOrganisationPlansScreen extends ConsumerWidget {
  const AdminOrganisationPlansScreen({super.key});

  static void _refresh(WidgetRef ref) {
    ref.invalidate(allOrganisationPlansProvider);
    ref.invalidate(shownOrganisationPlansProvider);
    ref.invalidate(organisationPlansPageProvider);
  }

  static Future<void> _edit(BuildContext context, WidgetRef ref, OrganisationPlan? plan, {int nextOrder = 100}) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => OrganisationPlanDialog(plan: plan, nextOrder: nextOrder),
    );
    if (saved == true) _refresh(ref);
  }

  static Future<void> _editPage(BuildContext context, WidgetRef ref, OrganisationPlansPage page) async {
    final saved = await showAppDialog<bool>(context: context, builder: (_) => OrganisationPlansPageDialog(page: page));
    if (saved == true) _refresh(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PermissionGate(
      title: 'Organisation plans',
      permission: PlatformPermission.plans,
      builder: (context, access) => AppPage(
        title: 'Master data',
        body: AsyncValueView<List<OrganisationPlan>>(
          value: ref.watch(allOrganisationPlansProvider),
          onRetry: () => ref.invalidate(allOrganisationPlansProvider),
          data: (plans) {
            final page = ref.watch(organisationPlansPageProvider).valueOrNull ?? const OrganisationPlansPage();
            final nextOrder = plans.isEmpty ? 10 : (plans.map((p) => p.sortOrder).reduce((a, b) => a > b ? a : b) + 10).clamp(0, 10000);
            final shown = plans.where((p) => p.active).length;
            return ListView(
              padding: pagePadding(context),
              children: [
                MasterTabs(access: access, route: CoreRoutes.adminPlans),
                PageActions(
                  text: 'The section for organisations on the welcome page: its words, and the plans in this order. Up to 4 '
                      'plans show at once ($shown showing now). The app bills nothing: the cards only say what Health Pro '
                      'charges.',
                  bottom: 12,
                  children: [
                    PageShortcuts(
                      group: PageShortcuts.ownPage,
                      shortcuts: [PageShortcut(_addKey, 'Add a plan', () => _edit(context, ref, null, nextOrder: nextOrder))],
                      child: FilledButton.icon(
                        onPressed: () => _edit(context, ref, null, nextOrder: nextOrder),
                        style: FilledButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: ShortcutLabel('Add a plan', _addKey.label),
                      ),
                    ),
                    ButtonShortcut(
                      'W',
                      label: "The section's words",
                      child: OutlinedButton.icon(
                        onPressed: () => _editPage(context, ref, page),
                        style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                        icon: const Icon(Icons.edit_note_rounded, size: 20),
                        label: ShortcutLabel("The section's words", 'W'),
                      ),
                    ),
                  ],
                ),
                _PageCard(page: page, shown: shown, onEdit: () => _editPage(context, ref, page)),
                const SizedBox(height: 18),
                if (plans.isEmpty)
                  const EmptyState(
                    icon: Icons.workspace_premium_outlined,
                    title: 'No plans yet',
                    message: 'Add one to show organisations what Health Pro offers them. Until then the welcome page leaves '
                        'the section out.',
                  )
                else
                  _PlanList(plans: plans, onEdit: (plan) => _edit(context, ref, plan)),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The plans in their order. A move shows at once: the card pressed glides
/// over the one beside it, which takes its place, and every other card (and
/// the page) stays still, while the new order is saved behind them. Quick presses each
/// count, and are saved one after another, the last order last. If it can't
/// be saved, the cards glide back and a message says why.
class _PlanList extends ConsumerStatefulWidget {
  final List<OrganisationPlan> plans;
  final ValueChanged<OrganisationPlan> onEdit;

  const _PlanList({required this.plans, required this.onEdit});

  @override
  ConsumerState<_PlanList> createState() => _PlanListState();
}

class _PlanListState extends ConsumerState<_PlanList> {
  late List<OrganisationPlan> _plans = widget.plans;

  /// The order the database has.
  late List<String> _saved;
  bool _saving = false;

  /// The plan moved last: its card passes over the others.
  String? _moved;
  final _glides = <String, GlobalKey<_GlideState>>{};

  List<String> get _ids => [for (final p in _plans) p.id];

  @override
  void initState() {
    super.initState();
    _saved = _ids;
  }

  @override
  void didUpdateWidget(_PlanList old) {
    super.didUpdateWidget(old);
    if (identical(old.plans, widget.plans)) return;
    // While a move is being saved, the order on screen is the newer one.
    _plans = _saving ? _inOrder(widget.plans, _ids) : widget.plans;
    _saved = [for (final p in widget.plans) p.id];
    _glides.removeWhere((id, _) => !_saved.contains(id));
  }

  /// [plans] in the order of [ids]; any not in it go last.
  static List<OrganisationPlan> _inOrder(List<OrganisationPlan> plans, List<String> ids) => [
        for (final id in ids) ...plans.where((p) => p.id == id),
        ...plans.where((p) => !ids.contains(p.id)),
      ];

  /// How far down each card sits.
  Map<String, double> _tops() {
    final tops = <String, double>{};
    var y = 0.0;
    for (final id in _ids) {
      tops[id] = y;
      y += _glides[id]?.currentContext?.size?.height ?? 0;
    }
    return tops;
  }

  /// Puts the cards in this order, each gliding from where it was.
  void _place(List<OrganisationPlan> plans) {
    final before = _tops();
    setState(() => _plans = plans);
    if (reduceMotion(context)) return;
    final after = _tops();
    for (final id in _ids) {
      final by = (before[id] ?? 0) - (after[id] ?? 0);
      if (by != 0) _glides[id]?.currentState?.from(by);
    }
  }

  /// Moves the plan at [at] one place up ([by] -1) or down (1).
  void _move(int at, int by) {
    final plans = [..._plans];
    final plan = plans.removeAt(at);
    plans.insert(at + by, plan);
    _moved = plan.id;
    _place(plans);
    _save();
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    // Kept from here, so leaving the page doesn't lose the last move.
    final repository = ref.read(organisationPlanRepositoryProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final danger = context.brand.danger;
    try {
      while (!listEquals(_ids, _saved)) {
        final ids = _ids;
        await repository.reorder(ids);
        _saved = ids;
      }
    } catch (e) {
      if (mounted) _place(_inOrder(_plans, _saved));
      if (messenger.mounted) messenger.showSnackBar(feedbackBar(friendlyError(e), problem: true, color: danger));
    } finally {
      _saving = false;
    }
    try {
      container.invalidate(allOrganisationPlansProvider);
      container.invalidate(shownOrganisationPlansProvider);
    } on StateError {
      // The app closed meanwhile: nothing left to refresh.
    }
  }

  @override
  Widget build(BuildContext context) {
    return _CardColumn(
      onTop: _plans.indexWhere((p) => p.id == _moved),
      children: [
        for (final (i, plan) in _plans.indexed)
          _Glide(
            key: _glides.putIfAbsent(plan.id, GlobalKey<_GlideState>.new),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _PlanRow(
                plan: plan,
                place: i,
                onTap: () => widget.onEdit(plan),
                onUp: i == 0 ? null : () => _move(i, -1),
                onDown: i == _plans.length - 1 ? null : () => _move(i, 1),
              ),
            ),
          ),
      ],
    );
  }
}

/// A column that draws the child at [onTop] over the others (-1: none).
class _CardColumn extends Column {
  final int onTop;

  const _CardColumn({required this.onTop, required super.children}) : super(crossAxisAlignment: CrossAxisAlignment.stretch);

  @override
  RenderFlex createRenderObject(BuildContext context) => _RenderCardColumn(onTop, textDirection: getEffectiveTextDirection(context));

  @override
  void updateRenderObject(BuildContext context, covariant _RenderCardColumn renderObject) {
    super.updateRenderObject(context, renderObject);
    renderObject.onTop = onTop;
  }
}

class _RenderCardColumn extends RenderFlex {
  int _onTop;

  _RenderCardColumn(this._onTop, {super.textDirection})
      : super(direction: Axis.vertical, crossAxisAlignment: CrossAxisAlignment.stretch);

  set onTop(int value) {
    if (value == _onTop) return;
    _onTop = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final cards = getChildrenAsList();
    void draw(RenderBox card) => context.paintChild(card, offset + (card.parentData! as FlexParentData).offset);
    for (final (i, card) in cards.indexed) {
      if (i != _onTop) draw(card);
    }
    if (_onTop >= 0 && _onTop < cards.length) draw(cards[_onTop]);
  }
}

/// Glides its child from where it was to its new place. Moved again on the
/// way, it carries on from where it is.
class _Glide extends StatefulWidget {
  final Widget child;

  const _Glide({super.key, required this.child});

  @override
  State<_Glide> createState() => _GlideState();
}

class _GlideState extends State<_Glide> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: Motion.drop, value: 1);
  double _from = 0;

  double get _offset => _from * (1 - Motion.easeInOut.transform(_run.value));

  /// Starts [by] away from its new place (below it when positive).
  void from(double by) {
    _from = _offset + by;
    _run.forward(from: 0);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _run,
      builder: (context, child) => Transform.translate(offset: Offset(0, _offset), child: child),
      child: widget.child,
    );
  }
}

/// A rounded panel, as the admin pages' rows.
class _Panel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _Panel({required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    return Material(
      color: ink.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.brand.glassBorder),
            boxShadow: ink.shadow,
          ),
          child: child,
        ),
      ),
    );
  }
}

Widget _pill(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
    );

/// The section as the welcome page shows it: whether it shows, and its words.
class _PageCard extends StatelessWidget {
  final OrganisationPlansPage page;
  final int shown;
  final VoidCallback onEdit;

  const _PageCard({required this.page, required this.shown, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    final (String status, Color color) = !page.visible
        ? ('Section hidden', ink.body)
        : shown == 0
            ? ('Shows once a plan does', brand.warning)
            : ('On the welcome page', brand.success);
    return _Panel(
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('THE SECTION', style: TextStyle(color: ink.body, fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              ),
              _pill(status, color),
            ],
          ),
          const SizedBox(height: 10),
          Text(page.eyebrow, style: TextStyle(color: brand.success, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          const SizedBox(height: 4),
          Text(page.title, style: TextStyle(color: ink.heading, fontFamily: displayFont, fontSize: 18, fontWeight: FontWeight.w800)),
          if (page.intro != null) ...[
            const SizedBox(height: 4),
            Text(page.intro!, style: TextStyle(color: ink.body, fontSize: 13.5, height: 1.45)),
          ],
          const SizedBox(height: 8),
          Text(page.buttonLabel == null ? 'No button' : 'Button: ${page.buttonLabel} (to Register your organisation)',
              style: TextStyle(color: ink.body, fontSize: 12.5)),
        ],
      ),
    );
  }
}

/// One plan: its icon, name and line, badge, price, points, button, whether
/// it stands out and shows; move it up or down, or tap to change it.
class _PlanRow extends StatelessWidget {
  final OrganisationPlan plan;
  final int place;
  final VoidCallback onTap;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  const _PlanRow({required this.plan, required this.place, required this.onTap, this.onUp, this.onDown});

  @override
  Widget build(BuildContext context) {
    final ink = ConsoleInk.of(context);
    final brand = context.brand;
    return _Panel(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(shape: BoxShape.circle, color: brand.success.withValues(alpha: 0.12)),
            child: Icon(OrganisationPlanIcons.of(plan.icon, place), color: brand.success, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(plan.name, style: TextStyle(color: ink.heading, fontSize: 15.5, fontWeight: FontWeight.w700)),
                    if (plan.badge != null) _pill(plan.badge!, brand.warning),
                    if (plan.featured) _pill('Stands out', brand.success),
                    plan.active ? _pill('Showing', brand.success) : _pill('Hidden', ink.body),
                  ],
                ),
                if (plan.tagline != null) ...[
                  const SizedBox(height: 2),
                  Text(plan.tagline!, style: TextStyle(color: ink.body, fontSize: 13)),
                ],
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    children: [
                      if (plan.comparePriceLabel != null)
                        TextSpan(
                          text: '${plan.comparePriceLabel}  ',
                          style: TextStyle(color: ink.body, fontSize: 13, decoration: TextDecoration.lineThrough),
                        ),
                      TextSpan(text: plan.priceLabel, style: TextStyle(color: ink.heading, fontFamily: displayFont, fontSize: 18, fontWeight: FontWeight.w800)),
                      if (plan.periodLabel != null) TextSpan(text: ' ${plan.periodLabel}', style: TextStyle(color: ink.body, fontSize: 13)),
                    ],
                  ),
                ),
                if (plan.priceNote != null) Text(plan.priceNote!, style: TextStyle(color: ink.body, fontSize: 12.5)),
                if (plan.features.isNotEmpty || plan.excluded.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    [...plan.features.map((f) => '✓ $f'), ...plan.excluded.map((f) => '✗ $f')].join('   '),
                    style: TextStyle(color: ink.body, fontSize: 13, height: 1.45),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  'Button: ${plan.buttonText} → ${plan.buttonLink ?? 'Register your organisation'}',
                  style: TextStyle(color: ink.body, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Column(
            children: [
              IconButton(tooltip: 'Move up', onPressed: onUp, icon: const Icon(Icons.arrow_upward_rounded)),
              IconButton(tooltip: 'Move down', onPressed: onDown, icon: const Icon(Icons.arrow_downward_rounded)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A heading for a group of the form's fields.
class _Group extends StatelessWidget {
  final String text;

  const _Group(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(text, style: TextStyle(color: context.brand.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
      );
}

/// How the price is set: an amount, free, or "Ask us".
enum _PriceKind { amount, free, ask }

/// Add a plan, or change or delete one.
class OrganisationPlanDialog extends ConsumerStatefulWidget {
  final OrganisationPlan? plan;

  /// A new plan's place: after the others.
  final int nextOrder;

  const OrganisationPlanDialog({super.key, this.plan, this.nextOrder = 100});

  @override
  ConsumerState<OrganisationPlanDialog> createState() => _OrganisationPlanDialogState();
}

class _OrganisationPlanDialogState extends ConsumerState<OrganisationPlanDialog> {
  final _form = GlobalKey<FormState>();
  late final OrganisationPlan? _plan = widget.plan;
  late final _name = TextEditingController(text: _plan?.name ?? '');
  late final _tagline = TextEditingController(text: _plan?.tagline ?? '');
  late final _badge = TextEditingController(text: _plan?.badge ?? '');
  late final _price = MoneyController(text: (_plan?.price ?? 0) > 0 ? '${_plan!.price!.round()}' : '');
  late final _was = MoneyController(text: _plan?.comparePrice == null ? '' : '${_plan!.comparePrice!.round()}');
  late final _note = TextEditingController(text: _plan?.priceNote ?? '');
  late final _features = TextEditingController(text: (_plan?.features ?? const []).join('\n'));
  late final _excluded = TextEditingController(text: (_plan?.excluded ?? const []).join('\n'));
  late final _buttonLabel = TextEditingController(text: _plan?.buttonLabel ?? '');
  late final _buttonLink = TextEditingController(text: _plan?.buttonLink ?? '');
  late String? _icon = _plan?.icon;
  late _PriceKind _kind = switch (_plan?.price) {
    null when _plan != null => _PriceKind.ask,
    0 => _PriceKind.free,
    _ => _PriceKind.amount,
  };
  late PlanPeriod _period = _plan?.period ?? PlanPeriod.month;
  late bool _toLink = _plan?.buttonLink != null;
  late bool _featured = _plan?.featured ?? false;
  late bool _active = _plan?.active ?? true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _tagline, _badge, _price, _was, _note, _features, _excluded, _buttonLabel, _buttonLink]) {
      c.dispose();
    }
    super.dispose();
  }

  static List<String> _lines(String text) => [for (final l in text.split('\n')) if (l.trim().isNotEmpty) l.trim()];

  static String? _points(String? v) {
    final lines = _lines(v ?? '');
    if (lines.length > 10) return 'Up to 10 lines';
    if (lines.any((l) => l.length > 100)) return 'Up to 100 letters a line';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final editing = _plan != null;
    final brand = context.brand;
    return AppDialog(
      icon: Icons.layers_outlined,
      title: Text(editing ? 'Change ${_plan.name}' : 'Add a plan'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ---- The card's top ----
                TextFormField(
                  controller: _name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Standard'),
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.length < 2) return 'Enter the name';
                    if (text.length > 40) return 'Up to 40 letters';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _tagline,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: "Who it's for", hintText: 'e.g. For one small place'),
                ),
                TextFormField(
                  controller: _badge,
                  maxLength: 24,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Badge', hintText: 'e.g. Most popular, Launch offer (empty: none)'),
                ),
                const _Group('ICON'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('By its place'),
                      selected: _icon == null,
                      onSelected: (_) => setState(() => _icon = null),
                    ),
                    for (final MapEntry(key: key, value: (icon, label)) in OrganisationPlanIcons.all.entries)
                      ChoiceChip(
                        avatar: Icon(icon, size: 18),
                        label: Text(label),
                        selected: _icon == key,
                        onSelected: (_) => setState(() => _icon = key),
                      ),
                  ],
                ),

                // ---- The price ----
                const _Group('PRICE'),
                SegmentedButton<_PriceKind>(
                  segments: const [
                    ButtonSegment(value: _PriceKind.amount, label: Text('Price')),
                    ButtonSegment(value: _PriceKind.free, label: Text('Free')),
                    ButtonSegment(value: _PriceKind.ask, label: Text('Ask us')),
                  ],
                  selected: {_kind},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _kind = s.first),
                ),
                if (_kind == _PriceKind.amount) ...[
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _price,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(labelText: 'Price *', prefixText: 'Nu. '),
                          validator: (v) {
                            final n = parseMoney(v);
                            if (n == null || n <= 0) return 'Enter the price';
                            if (n > 10000000) return 'Up to Nu. 10,000,000';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<PlanPeriod>(
                          initialValue: _period,
                          decoration: const InputDecoration(labelText: 'Paid'),
                          items: [for (final p in PlanPeriod.values) DropdownMenuItem(value: p, child: Text(p.label))],
                          onChanged: (p) => setState(() => _period = p ?? _period),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _was,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Price it was', prefixText: 'Nu. ', hintText: 'Struck through beside the price'),
                    validator: (v) {
                      final was = parseMoney(v);
                      if (was == null) return null;
                      final now = _price.amount ?? 0;
                      return was <= now ? 'More than the price, or empty' : null;
                    },
                  ),
                ],
                if (_kind != _PriceKind.ask) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _note,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Note under the price', hintText: 'e.g. First month free'),
                  ),
                ],
                FormHint(switch (_kind) {
                  _PriceKind.amount => 'The card shows the price in Ngultrum and how often it is paid.',
                  _PriceKind.free => 'The card shows "Free".',
                  _PriceKind.ask => 'The card shows "Ask us", for a price you agree with each organisation.',
                }),

                // ---- What's in it ----
                const _Group("WHAT'S IN IT"),
                TextFormField(
                  controller: _features,
                  minLines: 3,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: 'Included',
                    hintText: 'One a line: Members and check-in, Packages and payments...',
                    alignLabelWithHint: true,
                  ),
                  validator: _points,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _excluded,
                  minLines: 2,
                  maxLines: 10,
                  decoration: const InputDecoration(
                    labelText: 'Not included',
                    hintText: 'One a line, crossed out under the ticks',
                    alignLabelWithHint: true,
                  ),
                  validator: _points,
                ),

                // ---- The button ----
                const _Group('BUTTON'),
                TextFormField(
                  controller: _buttonLabel,
                  maxLength: 30,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: "Button's words", hintText: 'Empty: Get started'),
                ),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Register your organisation')),
                    ButtonSegment(value: true, label: Text('A link')),
                  ],
                  selected: {_toLink},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _toLink = s.first),
                ),
                if (_toLink) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _buttonLink,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Link *', hintText: 'https://..., mailto:... or tel:...'),
                    validator: (v) {
                      final link = (v ?? '').trim();
                      if (!RegExp(r'^(https://|mailto:|tel:)').hasMatch(link)) return 'Starts with https://, mailto: or tel:';
                      if (link.length > 300) return 'Up to 300 letters';
                      return null;
                    },
                  ),
                ],

                // ---- On the page ----
                const _Group('ON THE PAGE'),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Stands out'),
                  subtitle: Text(_featured ? 'Deep green, its button lime (any other loses this)' : 'A white card'),
                  value: _featured,
                  onChanged: (v) => setState(() => _featured = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('On the welcome page'),
                  subtitle: Text(_active ? 'Organisations see it (up to 4 show at once)' : 'Hidden, kept here'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (editing)
          ButtonShortcut.remove(
            label: 'Delete',
            child: TextButton(
              onPressed: _saving ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: brand.danger),
              child: ShortcutLabel('Delete', WindowKeys.remove.label),
            ),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(editing ? 'Save' : 'Add', onPressed: _saving ? null : _save),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final amount = _kind == _PriceKind.amount;
    final ok = await runAction(
      context,
      () => ref.read(organisationPlanRepositoryProvider).save(
            _plan?.id,
            OrganisationPlanDraft(
              name: _name.text,
              tagline: _tagline.text,
              icon: _icon,
              badge: _badge.text,
              price: switch (_kind) {
                _PriceKind.amount => _price.amount!,
                _PriceKind.free => 0,
                _PriceKind.ask => null,
              },
              comparePrice: amount ? _was.amount : null,
              period: amount ? _period : PlanPeriod.month,
              priceNote: _kind == _PriceKind.ask ? '' : _note.text,
              features: _lines(_features.text),
              excluded: _lines(_excluded.text),
              buttonLabel: _buttonLabel.text,
              buttonLink: _toLink ? _buttonLink.text : '',
              featured: _featured,
              active: _active,
              sortOrder: _plan?.sortOrder ?? widget.nextOrder,
            ),
          ),
      success: _plan == null ? 'Added' : 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final plan = _plan!;
    final sure = await confirmAction(
      context,
      title: 'Delete ${plan.name}?',
      message: 'It goes for good. To take it off the welcome page for now, turn "On the welcome page" off instead.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(organisationPlanRepositoryProvider).delete(plan.id), success: 'Deleted');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}

/// The section's words: whether it shows, the small line above the heading,
/// the heading and how it ends in colour, a line under it, and its button.
class OrganisationPlansPageDialog extends ConsumerStatefulWidget {
  final OrganisationPlansPage page;

  const OrganisationPlansPageDialog({super.key, required this.page});

  @override
  ConsumerState<OrganisationPlansPageDialog> createState() => _OrganisationPlansPageDialogState();
}

class _OrganisationPlansPageDialogState extends ConsumerState<OrganisationPlansPageDialog> {
  final _form = GlobalKey<FormState>();
  late final _eyebrow = TextEditingController(text: widget.page.eyebrow);
  late final _title = TextEditingController(text: widget.page.title);
  late final _accent = TextEditingController(text: widget.page.accent ?? '');
  late final _intro = TextEditingController(text: widget.page.intro ?? '');
  late final _button = TextEditingController(text: widget.page.buttonLabel ?? '');
  late bool _visible = widget.page.visible;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_eyebrow, _title, _accent, _intro, _button]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.text_fields_rounded,
      title: const Text("The section's words"),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show the section'),
                  subtitle: Text(_visible ? 'On the welcome page, with the plans that show' : 'Hidden, plans and all'),
                  value: _visible,
                  onChanged: (v) => setState(() => _visible = v),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _eyebrow,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Small line above the heading *', hintText: 'e.g. FOR ORGANISATIONS'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Enter it' : null,
                ),
                TextFormField(
                  controller: _title,
                  maxLength: 80,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Heading *', hintText: 'e.g. Plans for your organisation'),
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the heading' : null,
                ),
                TextFormField(
                  controller: _accent,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Words in colour', hintText: 'How the heading ends, e.g. your organisation'),
                  validator: (v) {
                    final accent = (v ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
                    final title = _title.text.trim().replaceAll(RegExp(r'\s+'), ' ');
                    return accent.isEmpty || title.endsWith(accent) ? null : 'Must be how the heading ends';
                  },
                ),
                TextFormField(
                  controller: _intro,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Line under the heading', alignLabelWithHint: true),
                ),
                TextFormField(
                  controller: _button,
                  maxLength: 40,
                  decoration: const InputDecoration(labelText: 'Button', hintText: 'Empty: no button'),
                ),
                const FormHint('The button opens Register your organisation.'),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton('Save', onPressed: _saving ? null : _save),
      ],
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(organisationPlanRepositoryProvider).savePage(
            OrganisationPlansPage(
              visible: _visible,
              eyebrow: _eyebrow.text,
              title: _title.text.trim().replaceAll(RegExp(r'\s+'), ' '),
              accent: _accent.text.trim().replaceAll(RegExp(r'\s+'), ' '),
              intro: _intro.text,
              buttonLabel: _button.text,
            ),
          ),
      success: 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }
}
