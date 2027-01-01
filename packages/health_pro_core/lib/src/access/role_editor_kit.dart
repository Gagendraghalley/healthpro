import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/brand.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/motion.dart';
import '../widgets/shortcuts.dart';
import 'access.dart';

/// A permission's picture, by its key; a key for one this doesn't know.
IconData permissionIcon(String key) => switch (key) {
      'venue.edit' => Icons.storefront_rounded,
      'venue.staff' => Icons.group_add_rounded,
      'venue.roles' || 'roles.manage' => Icons.admin_panel_settings_rounded,
      'venue.income' => Icons.trending_up_rounded,
      'gym.register' => Icons.person_add_alt_1_rounded,
      'gym.trainers' => Icons.sports_rounded,
      'gym.approve_joins' => Icons.how_to_reg_rounded,
      'gym.members' => Icons.groups_rounded,
      'gym.payments' => Icons.payments_rounded,
      'gym.check_in' => Icons.qr_code_scanner_rounded,
      'gym.plans' => Icons.sell_rounded,
      'gym.classes' => Icons.event_rounded,
      'gym.activity' => Icons.history_rounded,
      'gym.problems' => Icons.report_problem_rounded,
      'sales.counter' => Icons.point_of_sale_rounded,
      'sales.manage' => Icons.price_change_rounded,
      'sales.stock' => Icons.inventory_2_rounded,
      'office.bank' => Icons.account_balance_rounded,
      'office.accounts' => Icons.menu_book_rounded,
      'office.assets' => Icons.chair_rounded,
      'office.attendance' => Icons.event_available_rounded,
      'office.payroll' => Icons.request_quote_rounded,
      'users.manage' => Icons.manage_accounts_rounded,
      'masters.manage' => Icons.dataset_rounded,
      'venues.verify' => Icons.verified_rounded,
      'modules.manage' => Icons.toggle_on_rounded,
      'errors.view' => Icons.bug_report_rounded,
      'organisations.manage' => Icons.apartment_rounded,
      'plans.manage' => Icons.workspace_premium_rounded,
      'revenue.view' => Icons.savings_rounded,
      'revenue.record' => Icons.receipt_long_rounded,
      'reviews.manage' => Icons.reviews_rounded,
      _ => Icons.key_rounded,
    };

/// One part of Health Pro (the organisation, a module) and its permissions.
class PermissionArea {
  final String title;
  final IconData icon;
  final List<AppPermission> permissions;

  const PermissionArea({required this.title, required this.icon, required this.permissions});
}

enum _Show {
  all('All'),
  allowed('Allowed'),
  not('Not allowed');

  final String label;
  const _Show(this.label);
}

/// A role's page under its bar: what the role is ([about]) and how much it
/// allows, which stay in sight beside its permissions on a wide window (above
/// them on a narrow one); and the permissions by area, each with a switch,
/// with a search and All / Allowed / Not allowed.
class RoleEditorBody extends StatefulWidget {
  /// The page's own buttons, over everything.
  final Widget? actions;
  final List<Widget> about;
  final List<PermissionArea> areas;

  /// Nothing can be changed: ticks and crosses, not switches.
  final bool readOnly;
  final bool Function(AppPermission) allowed;

  /// Whether the signed-in user may give or take this one.
  final bool Function(AppPermission) canChange;

  /// Said under its description, if anything.
  final String? Function(AppPermission) note;
  final void Function(Iterable<AppPermission> permissions, bool allow) onChanged;

  const RoleEditorBody({
    super.key,
    this.actions,
    required this.about,
    required this.areas,
    required this.readOnly,
    required this.allowed,
    required this.canChange,
    required this.note,
    required this.onChanged,
  });

  @override
  State<RoleEditorBody> createState() => _RoleEditorBodyState();
}

class _RoleEditorBodyState extends State<RoleEditorBody> {
  final _search = TextEditingController();
  final _areaKeys = <String, GlobalKey>{};
  _Show _show = _Show.all;

  /// What was allowed when [_show] was picked: a permission switched off
  /// under Allowed stays there to be switched back, until they pick again.
  Set<String> _allowedThen = const {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _pick(_Show show) => setState(() {
        _show = show;
        _allowedThen = {
          for (final a in widget.areas)
            for (final p in a.permissions)
              if (widget.allowed(p)) p.key,
        };
      });

  bool get _narrowed => _show != _Show.all || _search.text.trim().isNotEmpty;

  bool _matches(PermissionArea area, AppPermission p) {
    if (_show != _Show.all && _allowedThen.contains(p.key) != (_show == _Show.allowed)) return false;
    final words = _search.text.trim().toLowerCase();
    return words.isEmpty || '${p.name} ${p.description ?? ''} ${area.title}'.toLowerCase().contains(words);
  }

  void _clear() {
    _search.clear();
    _pick(_Show.all);
  }

  /// To an area's card, whole again if a search had narrowed it.
  void _goTo(PermissionArea area) {
    if (_narrowed) _clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _areaKeys[area.title]?.currentContext;
      if (at == null || !at.mounted) return;
      // A little down the page, clear of the top bar.
      Scrollable.ensureVisible(at, alignment: 0.14, duration: Motion.of(context, const Duration(milliseconds: 380)), curve: Motion.ease);
    });
  }

  @override
  Widget build(BuildContext context) {
    final padding = pagePadding(context);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth - padding.horizontal >= 900;
        final aside = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...widget.about,
            const SizedBox(height: 16),
            _AccessSummary(areas: widget.areas, allowed: widget.allowed, onArea: wide ? _goTo : null),
          ],
        );
        final permissions = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _permissions());
        return SingleChildScrollView(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.actions != null) widget.actions!,
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 2, child: _StaysInSight(clear: padding, child: aside)),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: permissions),
                  ],
                )
              else ...[aside, const SizedBox(height: 20), permissions],
            ],
          ),
        );
      },
    );
  }

  List<Widget> _permissions() {
    final shown = [
      for (final area in widget.areas) (area, [for (final p in area.permissions) if (_matches(area, p)) p]),
    ].where((a) => a.$2.isNotEmpty).toList();
    return [
      _Finder(search: _search, onSearch: () => setState(() {}), show: _show, onShow: _pick),
      const SizedBox(height: 16),
      for (final (i, (area, permissions)) in shown.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        _AreaCard(
          key: _areaKeys.putIfAbsent(area.title, GlobalKey.new),
          area: area,
          shown: permissions,
          readOnly: widget.readOnly,
          allowed: widget.allowed,
          canChange: widget.canChange,
          note: widget.note,
          onChanged: widget.onChanged,
          // All of an area only when all of it is in sight.
          wholeArea: !_narrowed,
        ),
      ],
      if (shown.isEmpty)
        SectionCard(
          child: EmptyNote(
            icon: Icons.search_off_rounded,
            title: 'No permission found',
            message: 'Try another word, or show all of them.',
            actionLabel: 'Show all',
            onAction: _clear,
          ),
        ),
    ];
  }
}

/// The search, and All / Allowed / Not allowed beside it (under it on a phone).
class _Finder extends StatelessWidget {
  final TextEditingController search;
  final VoidCallback onSearch;
  final _Show show;
  final ValueChanged<_Show> onShow;

  const _Finder({required this.search, required this.onSearch, required this.show, required this.onShow});

  @override
  Widget build(BuildContext context) {
    final field = FindShortcut(
      builder: (context, focus) => TextField(
        controller: search,
        focusNode: focus,
        onChanged: (_) => onSearch(),
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          hintText: 'Find a permission',
          suffixIcon: search.text.isEmpty
              ? ShortcutHint.inField(context, FindShortcut.keys.label)
              : IconButton(
                  tooltip: 'Clear the search',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    search.clear();
                    onSearch();
                  },
                ),
        ),
      ),
    );
    final picker = ConsoleRangePicker<_Show>(values: _Show.values, value: show, label: (s) => s.label, onChanged: onShow);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 560
          ? Row(children: [Expanded(child: field), const SizedBox(width: 12), picker])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                field,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: picker)),
              ],
            ),
    );
  }
}

/// How much the role allows: a ring for all of it, and a bar for each area
/// that goes to it ([onArea]; the ring alone where there's no room for them).
class _AccessSummary extends StatelessWidget {
  final List<PermissionArea> areas;
  final bool Function(AppPermission) allowed;
  final ValueChanged<PermissionArea>? onArea;

  const _AccessSummary({required this.areas, required this.allowed, required this.onArea});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final all = areas.fold(0, (n, a) => n + a.permissions.length);
    final on = areas.fold(0, (n, a) => n + a.permissions.where(allowed).length);
    final inAreas = areas.where((a) => a.permissions.any(allowed)).length;
    return ConsoleCard(
      icon: Icons.verified_user_rounded,
      title: 'Access summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Its line is drawn half outside it.
              Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.all(4),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Filling(
                      to: all == 0 ? 0 : on / all,
                      builder: (value) => CircularProgressIndicator(
                        value: value,
                        strokeWidth: 8,
                        strokeCap: StrokeCap.round,
                        color: brand.accent,
                        backgroundColor: brand.accent.withValues(alpha: 0.12),
                      ),
                    ),
                    Center(
                      child: Text('$on', style: TextStyle(color: brand.ink, fontSize: 22, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      all > 0 && on == all ? 'Everything is allowed' : (on == 0 ? 'Nothing is allowed yet' : '$on of $all permissions'),
                      style: TextStyle(color: brand.ink, fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      on == 0 ? 'Switch on what this role may do.' : 'In $inAreas of ${areas.length} ${areas.length == 1 ? 'area' : 'areas'}',
                      style: TextStyle(color: brand.muted, fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onArea != null) ...[
            const SizedBox(height: 14),
            for (final area in areas) _AreaLine(area: area, on: area.permissions.where(allowed).length, onTap: () => onArea!(area)),
          ],
        ],
      ),
    );
  }
}

/// An area in the summary: its name, how many of its permissions are
/// allowed, and a bar of the share.
class _AreaLine extends StatelessWidget {
  final PermissionArea area;
  final int on;
  final VoidCallback onTap;

  const _AreaLine({required this.area, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final all = area.permissions.length;
    return Semantics(
      button: true,
      label: '$on of $all allowed in ${area.title}. Go to it',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
          child: Row(
            children: [
              Icon(area.icon, size: 18, color: on == 0 ? brand.muted : brand.accentText),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(area.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: brand.ink, fontSize: 13.5, fontWeight: FontWeight.w600)),
                        ),
                        Text('$on/$all', style: TextStyle(color: brand.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _Filling(
                      to: all == 0 ? 0 : on / all,
                      builder: (value) => LinearProgressIndicator(
                        value: value,
                        minHeight: 5,
                        borderRadius: BorderRadius.circular(4),
                        color: brand.accent,
                        backgroundColor: brand.accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Runs from the last share to the new one as permissions are switched.
class _Filling extends StatelessWidget {
  final double to;
  final Widget Function(double value) builder;

  const _Filling({required this.to, required this.builder});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: to),
        duration: Motion.of(context, const Duration(milliseconds: 420)),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => builder(value),
      );
}

/// An area's permissions in a card: how many are allowed, all of them in one
/// tap, and a row for each.
class _AreaCard extends StatelessWidget {
  final PermissionArea area;
  final List<AppPermission> shown;
  final bool readOnly;
  final bool wholeArea;
  final bool Function(AppPermission) allowed;
  final bool Function(AppPermission) canChange;
  final String? Function(AppPermission) note;
  final void Function(Iterable<AppPermission>, bool) onChanged;

  const _AreaCard({
    super.key,
    required this.area,
    required this.shown,
    required this.readOnly,
    required this.wholeArea,
    required this.allowed,
    required this.canChange,
    required this.note,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final on = area.permissions.where(allowed).length;
    final mine = readOnly ? const <AppPermission>[] : area.permissions.where(canChange).toList();
    final allOn = mine.every(allowed);
    return StepIn(
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: brand.accent.withValues(alpha: 0.05),
              // As tall without its button as with it.
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
              child: Row(
                children: [
                  ToneBadge(icon: area.icon, color: brand.highlight, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(area.title, style: TextStyle(color: brand.ink, fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                        const SizedBox(height: 1),
                        Text('$on of ${area.permissions.length} allowed', style: TextStyle(color: brand.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  if (wholeArea && mine.length > 1)
                    TextButton(
                      onPressed: () => onChanged(mine, !allOn),
                      child: Text(allOn ? 'Clear all' : 'Allow all', semanticsLabel: '${allOn ? 'Clear' : 'Allow'} all in ${area.title}'),
                    ),
                ],
              ),
            ),
            for (final p in shown) ...[
              Divider(height: 1, color: brand.glassBorder),
              _PermissionRow(
                permission: p,
                on: allowed(p),
                readOnly: readOnly,
                note: note(p),
                onChanged: canChange(p) ? (on) => onChanged([p], on) : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A permission: its picture (in colour when allowed), what it lets them do,
/// and its switch; the whole row switches it.
class _PermissionRow extends StatelessWidget {
  final AppPermission permission;
  final bool on;
  final bool readOnly;
  final String? note;

  /// Null: theirs to see, not to change.
  final ValueChanged<bool>? onChanged;

  const _PermissionRow({required this.permission, required this.on, required this.readOnly, required this.note, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final tone = on ? brand.accent : brand.muted;
    final mark = AnimatedContainer(
      duration: Motion.of(context, const Duration(milliseconds: 180)),
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: tone.withValues(alpha: on ? 0.14 : 0.08), borderRadius: BorderRadius.circular(11)),
      child: Icon(permissionIcon(permission.key), size: 19, color: on ? brand.accentText : brand.muted),
    );
    final title = Text(permission.name, style: TextStyle(color: brand.ink, fontSize: 15, fontWeight: FontWeight.w600));
    final about = [
      if (permission.description != null) Text(permission.description!, style: TextStyle(color: brand.muted, fontSize: 13, height: 1.35)),
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(note!, style: TextStyle(color: brand.readable(brand.warning), fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
    ];
    final subtitle = about.isEmpty ? null : Column(crossAxisAlignment: CrossAxisAlignment.start, children: about);
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 4);
    if (readOnly) {
      return ListTile(
        contentPadding: padding,
        leading: mark,
        title: title,
        subtitle: subtitle,
        trailing: Icon(
          on ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
          color: on ? brand.success : brand.muted,
          semanticLabel: on ? 'Allowed' : 'Not allowed',
        ),
      );
    }
    return SwitchListTile(contentPadding: padding, secondary: mark, title: title, subtitle: subtitle, value: on, onChanged: onChanged);
  }
}

/// A line of explanation with an icon and, maybe, an action, on a soft tint.
class RoleNotice extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const RoleNotice({super.key, required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: brand.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: brand.accent.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: brand.accentText),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: TextStyle(color: brand.body, fontSize: 13.5, height: 1.4))),
            ],
          ),
          if (action != null) Align(alignment: Alignment.centerRight, child: action!),
        ],
      ),
    );
  }
}

/// The page's bottom bar: how many changes aren't saved yet, with Discard,
/// and Save: as wide as its words on a wide screen, the whole width on a
/// phone. As tall as what's in it, no more (a Scaffold's bottom bar may take
/// the whole height, and the page body would get none).
class RoleSaveBar extends StatelessWidget {
  final String label;
  final int changes;
  final VoidCallback? onPressed;
  final VoidCallback? onDiscard;

  const RoleSaveBar({super.key, required this.label, required this.changes, required this.onPressed, required this.onDiscard});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final unsaved = Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: brand.warning, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            changes == 1 ? '1 change not saved' : '$changes changes not saved',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: brand.ink, fontSize: 14, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 6),
        TextButton(onPressed: onDiscard, child: const Text('Discard')),
      ],
    );
    final save = SubmitButton(label, onPressed: onPressed);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 700;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: wide ? pageGutter(context) : 16, vertical: 10),
          child: wide
              ? Row(children: [Expanded(child: changes > 0 ? unsaved : const SizedBox.shrink()), SizedBox(width: 260, child: save)])
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [if (changes > 0) unsaved, save],
                ),
        );
      },
    );
  }
}

/// Moves [child], the shorter column of a [Row], down with the page so it
/// stays in sight beside the longer one; one taller than the window goes on
/// scrolling until its end shows. [clear] is the room the page's bars take.
class _StaysInSight extends SingleChildRenderObjectWidget {
  final EdgeInsets clear;

  const _StaysInSight({required this.clear, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderStaysInSight(Scrollable.of(context).position, clear);

  @override
  void updateRenderObject(BuildContext context, _RenderStaysInSight renderObject) => renderObject
    ..position = Scrollable.of(context).position
    ..clear = clear;
}

class _RenderStaysInSight extends RenderProxyBox {
  ScrollPosition _position;
  EdgeInsets _clear;

  _RenderStaysInSight(this._position, this._clear);

  set position(ScrollPosition value) {
    if (value == _position) return;
    if (attached) _position.removeListener(markNeedsPaint);
    _position = value;
    if (attached) _position.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  set clear(EdgeInsets value) {
    if (value == _clear) return;
    _clear = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _position.removeListener(markNeedsPaint);
    super.detach();
  }

  /// How far down it is from its place in the row.
  Offset get _shift {
    final row = parent;
    if (row is! RenderBox || !_position.hasPixels || !_position.hasViewportDimension) return Offset.zero;
    final room = row.size.height - size.height;
    if (room <= 0) return Offset.zero;
    final rowTop = RenderAbstractViewport.of(row).getOffsetToReveal(row, 0).offset;
    final tooTall = size.height - (_position.viewportDimension - _clear.vertical);
    final down = _position.pixels - rowTop + _clear.top - (tooTall > 0 ? tooTall : 0);
    return Offset(0, down.clamp(0, room).toDouble());
  }

  @override
  void paint(PaintingContext context, Offset offset) => super.paint(context, offset + _shift);

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final shift = _shift;
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
        offset: _shift,
        position: position,
        hitTest: (result, at) => super.hitTest(result, position: at),
      );
}
