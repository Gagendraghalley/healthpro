import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../admin/billing_screen.dart' show SetOrganisationPlanDialog;
import '../masters/master_tabs.dart';
import '../masters/service_type_screens.dart' show ServiceTypeIcon;
import '../org_plans/billing_widgets.dart';
import '../org_plans/organisation_billing.dart';
import '../org_plans/organisation_plans.dart';
import '../payments/credit_report_settings.dart';
import '../utils/bhutan_time.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../utils/friendly_error.dart';
import '../venues/venue.dart';
import '../venues/venue_repository.dart';
import '../venues/venue_type.dart';
import '../venues/venue_widgets.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/common.dart';
import '../widgets/data_grid.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/motion.dart';
import '../widgets/page_actions.dart';
import '../widgets/searchable_dropdown.dart';
import '../widgets/shortcuts.dart';

import 'access.dart';
import 'access_repository.dart';
import 'permission_gate.dart';
import 'role_screens.dart' show refreshRoles;

/// Admin -> Master data -> Organisations: the businesses on Health Pro. Every venue belongs
/// to one; put a business's branches in one organisation, and its roles and
/// permissions are the same at all of them.
class AdminOrganisationsScreen extends ConsumerStatefulWidget {
  const AdminOrganisationsScreen({super.key});

  @override
  ConsumerState<AdminOrganisationsScreen> createState() => _AdminOrganisationsScreenState();
}

class _AdminOrganisationsScreenState extends ConsumerState<AdminOrganisationsScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      title: 'Organisations',
      permission: PlatformPermission.organisations,
      builder: (context, access) => AppPage(
        title: 'Master data',
        floatingActionButton: ButtonShortcut(
          'N',
          label: 'New organisation',
          child: FloatingActionButton.extended(
            onPressed: () => _new(access.can(PlatformPermission.revenueRecord)),
            icon: const Icon(Icons.add_business_outlined),
            label: ShortcutLabel('New organisation', 'N'),
          ),
        ),
        body: AsyncValueView<List<Organisation>>(
          value: ref.watch(organisationsProvider),
          onRetry: () => ref.invalidate(organisationsProvider),
          data: (all) {
            final words = _search.toLowerCase();
            final shown = words.isEmpty
                ? all
                : [for (final o in all) if ('${o.name} ${o.description ?? ''}'.toLowerCase().contains(words)) o];
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(organisationsProvider),
              child: ListView(
                padding: pagePadding(context, bottom: 96),
                children: [
                  MasterTabs(access: access, route: CoreRoutes.adminOrganisations),
                  const FormHint(
                    'Every branch belongs to an organisation: the business that runs it. A newly registered one gets one of its '
                    'own, named after it. Put a business\'s branches in one organisation, and its roles and '
                    'permissions are the same at all of them.',
                  ),
                  const SizedBox(height: 12),
                  FindShortcut(
                    builder: (context, focus) => TextField(
                      focusNode: focus,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: 'Find an organisation',
                        suffixIcon: _search.isEmpty ? FindShortcut.hint(context) : null,
                      ),
                      onChanged: (v) => setState(() => _search = v.trim()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (shown.isEmpty)
                    EmptyState(
                      icon: Icons.apartment_rounded,
                      title: all.isEmpty ? 'No organisations yet' : 'None match "$_search"',
                    )
                  else
                    _OrganisationsTable(
                      organisations: shown,
                      onOpen: (o) => context.push(CoreRoutes.adminOrganisationFor(o.id)),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// [canSetPlan]: the dialog offers the plan it goes on.
  Future<void> _new(bool canSetPlan) async {
    final draft =
        await showAppDialog<_OrganisationDraft>(context: context, builder: (_) => _OrganisationDialog(canSetPlan: canSetPlan));
    if (draft == null || !mounted) return;
    String? id;
    await runAction(context, () async {
      id = await ref
          .read(accessRepositoryProvider)
          .saveOrganisation(name: draft.name, description: draft.description, serviceType: draft.serviceType);
      if (draft.planId != null) await ref.read(organisationBillingRepositoryProvider).putOnPlan(id!, draft.planId!);
    }, success: 'Organisation made');
    // Made, even if its plan wasn't set (the error says so): open it.
    if (id == null || !mounted) return;
    ref.invalidate(organisationsProvider);
    ref.invalidate(organisationBillingProvider);
    context.push(CoreRoutes.adminOrganisationFor(id!));
  }
}

/// Organisations as a table: the organisation, its service type and how
/// many venues it runs.
class _OrganisationsTable extends ConsumerWidget {
  final List<Organisation> organisations;
  final ValueChanged<Organisation> onOpen;

  const _OrganisationsTable({required this.organisations, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    final types = ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[];
    String venues(Organisation o) => o.venueCount == 1 ? '1 branch' : '${o.venueCount} branches';
    String? typeName(Organisation o) => o.serviceType == null ? null : venueTypeName(types, o.serviceType!);
    return DataGrid<Organisation>(
      rows: organisations,
      noun: 'organisations',
      rowLabel: (o) => 'Open ${o.name}',
      dimmed: (o) => o.venueCount == 0,
      onRowTap: onOpen,
      columns: [
        GridColumn(
          key: 'organisation',
          label: 'Organisation',
          flex: 5,
          sortBy: (o) => o.name.toLowerCase(),
          cell: (context, o) {
            final tint = context.colors.primary;
            final carry = [
              if (!DataGrid.shows(context, 'type') && typeName(o) != null) typeName(o)!,
              if (!DataGrid.shows(context, 'venues')) venues(o),
              if (o.description != null) o.description!,
            ];
            return Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: tint.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(11)),
                  child: Icon(Icons.apartment_rounded, color: tint, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(o.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
                      if (carry.isNotEmpty)
                        Text(carry.join(' · '),
                            maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        GridColumn(
          key: 'type',
          label: 'Service type',
          flex: 2,
          showFrom: 760,
          sortBy: (o) => (typeName(o) ?? '').toLowerCase(),
          cell: (context, o) {
            final type = o.serviceType == null ? null : venueTypeOf(types, o.serviceType!);
            if (type == null) return Text(typeName(o) ?? '—', style: TextStyle(color: brand.muted));
            return Row(
              children: [
                ServiceTypeIcon(type: type, size: 28),
                const SizedBox(width: 8),
                Expanded(child: Text(type.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body))),
              ],
            );
          },
        ),
        GridColumn(
          key: 'venues',
          label: 'Branches',
          width: 110,
          showFrom: 560,
          alignEnd: true,
          sortBy: (o) => o.venueCount,
          cell: (context, o) => Text(venues(o), style: TextStyle(color: brand.body, fontWeight: FontWeight.w600)),
        ),
        GridColumn.actions(cell: (context, o) => GridOpenButton(onPressed: () => onOpen(o))),
      ],
    );
  }
}

/// One organisation: its name, its venues (bring one in, or move one to
/// another organisation), and the way to its roles.
class AdminOrganisationScreen extends ConsumerWidget {
  final String organisationId;

  const AdminOrganisationScreen({super.key, required this.organisationId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PermissionGate(
      title: 'Organisation',
      permission: PlatformPermission.organisations,
      builder: (context, access) => AsyncValueView<List<Organisation>>(
        value: ref.watch(organisationsProvider),
        onRetry: () => ref.invalidate(organisationsProvider),
        data: (all) {
          final org = all.where((o) => o.id == organisationId).firstOrNull;
          if (org == null) {
            return const AppPage(
              title: 'Organisation',
              body: EmptyState(icon: Icons.search_off_rounded, title: 'This organisation no longer exists'),
            );
          }
          final venues = ref.watch(organisationVenuesProvider(org.id));
          return AppPage(
            title: org.name,
            body: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(organisationsProvider);
                ref.invalidate(organisationVenuesProvider(org.id));
              },
              child: ListView(
                padding: pagePadding(context, bottom: 48),
                children: [
                  PageActions(
                    children: [
                      ButtonShortcut(
                        'E',
                        label: 'Edit',
                        child: OutlinedButton.icon(
                          onPressed: () => _edit(context, ref, org),
                          style: OutlinedButton.styleFrom(minimumSize: PageActions.buttonSize),
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          label: ShortcutLabel('Edit', 'E'),
                        ),
                      ),
                      if (org.venueCount == 0)
                        ButtonShortcut.remove(
                          label: 'Delete organisation',
                          child: OutlinedButton.icon(
                            onPressed: () => _delete(context, ref, org),
                            style: OutlinedButton.styleFrom(
                                minimumSize: PageActions.buttonSize, foregroundColor: context.brand.danger),
                            icon: const Icon(Icons.delete_outline_rounded, size: 20),
                            label: ShortcutLabel('Delete organisation', WindowKeys.remove.label),
                          ),
                        ),
                    ],
                  ),
                  SectionCard(
                    child: Row(
                      children: [
                        Icon(Icons.apartment_rounded, color: context.colors.primary, size: 28),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(org.name, style: context.text.titleLarge),
                              if (org.serviceType != null)
                                Text(
                                  venueTypeName(ref.watch(venueTypesProvider).valueOrNull ?? const [], org.serviceType!),
                                  style: TextStyle(color: context.brand.muted, fontWeight: FontWeight.w600),
                                ),
                              if (org.description != null) Text(org.description!, style: TextStyle(color: context.brand.body)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SectionTitle(
                    'Branches',
                    trailing: ButtonShortcut(
                      'N',
                      label: 'Add a branch',
                      child: TextButton.icon(
                        onPressed: () => _bringIn(context, ref, org),
                        icon: const Icon(Icons.add_rounded),
                        label: ShortcutLabel('Add a branch', 'N'),
                      ),
                    ),
                  ),
                  AsyncValueView<List<Venue>>(
                    value: venues,
                    loading: const LoadingSkeleton.rows(),
                    onRetry: () => ref.invalidate(organisationVenuesProvider(org.id)),
                    data: (list) => list.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
                            child: FormHint('No branches. Add one: it leaves the organisation it is in now.'),
                          )
                        : _VenuesTable(venues: list, onMove: (v) => _moveOut(context, ref, org, v)),
                  ),
                  if (access.can(PlatformPermission.revenue)) ...[
                    const SectionTitle('Health Pro plan'),
                    _PlanCard(organisationId: org.id, canEdit: access.can(PlatformPermission.revenueRecord)),
                  ],
                  const SectionTitle('Receivables and payables'),
                  _CreditReportTile(organisationId: org.id),
                  if (access.can(PlatformPermission.users) || access.can(PlatformPermission.roles))
                    const SectionTitle('People and roles'),
                  if (access.can(PlatformPermission.users))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: MenuTile(
                        icon: Icons.people_alt_outlined,
                        title: 'Its people',
                        subtitle: 'Everyone who works at its branches, and their roles',
                        onTap: () => context.push(CoreRoutes.adminUsersFor(org.id)),
                      ),
                    ),
                  if (access.can(PlatformPermission.roles))
                    MenuTile(
                      icon: Icons.verified_user_outlined,
                      title: 'Roles and permissions',
                      subtitle: "Its own roles, and what Health Pro's roles allow at its branches",
                      onTap: () => context.push(CoreRoutes.adminRolesFor(org.id)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Organisation org) async {
    final draft = await showAppDialog<_OrganisationDraft>(context: context, builder: (_) => _OrganisationDialog(current: org));
    if (draft == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref
          .read(accessRepositoryProvider)
          .saveOrganisation(
              organisationId: org.id, name: draft.name, description: draft.description, serviceType: draft.serviceType),
      success: 'Saved',
    );
    if (ok) {
      ref.invalidate(organisationsProvider);
      ref.invalidate(organisationRolesProvider(org.id));
      ref.invalidate(myVenuesProvider);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, Organisation org) async {
    final sure = await confirmAction(
      context,
      title: 'Delete ${org.name}?',
      message: 'Its own roles, and what it changed in Health Pro\'s, go with it.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !context.mounted) return;
    final ok = await runAction(context, () => ref.read(accessRepositoryProvider).deleteOrganisation(org.id),
        success: 'Deleted');
    if (ok && context.mounted) {
      ref.invalidate(organisationsProvider);
      context.pop();
    }
  }

  /// Brings a venue in from another organisation.
  Future<void> _bringIn(BuildContext context, WidgetRef ref, Organisation org) async {
    final venueId = await showAppDialog<String>(
      context: context,
      builder: (_) => _ChooseDialog(
        title: 'Add a branch to ${org.name}',
        label: 'Branch',
        hint: 'It leaves the organisation it is in now. Its staff keep Health Pro roles, as ${org.name} has them; '
            'staff on its old organisation\'s own roles need other roles first.',
        options: (ref) => [
          for (final v in ref.watch(allVenuesProvider).valueOrNull ?? const <Venue>[])
            if (v.organisationId != org.id) DropdownOption(v.id, v.name, detail: v.place),
        ],
        confirmLabel: 'Add',
      ),
    );
    if (venueId == null || !context.mounted) return;
    await _move(context, ref, venueId, org.id, success: 'Added to ${org.name}');
  }

  /// Moves [venue] to another organisation.
  Future<void> _moveOut(BuildContext context, WidgetRef ref, Organisation org, Venue venue) async {
    final target = await showAppDialog<String>(
      context: context,
      builder: (_) => _ChooseDialog(
        title: 'Move ${venue.name}',
        label: 'To organisation',
        hint: 'Its roles become as the new organisation has them.',
        options: (ref) => [
          for (final o in ref.watch(organisationsProvider).valueOrNull ?? const <Organisation>[])
            if (o.id != org.id) DropdownOption(o.id, o.name, detail: o.venueCount == 1 ? '1 branch' : '${o.venueCount} branches'),
        ],
        confirmLabel: 'Move',
      ),
    );
    if (target == null || !context.mounted) return;
    await _move(context, ref, venue.id, target, success: 'Moved');
  }

  Future<void> _move(BuildContext context, WidgetRef ref, String venueId, String organisationId,
      {required String success}) async {
    final ok = await runAction(
      context,
      () => ref.read(accessRepositoryProvider).setVenueOrganisation(venueId, organisationId),
      success: success,
    );
    if (!ok) return;
    ref.invalidate(organisationsProvider);
    ref.invalidate(organisationVenuesProvider);
    ref.invalidate(allVenuesProvider);
    ref.invalidate(organisationRolesProvider);
    ref.invalidate(venueProvider(venueId));
    refreshRoles(ref);
  }
}

/// An organisation's venues: the venue, where, and whether it's verified;
/// each can move to another organisation.
class _VenuesTable extends StatelessWidget {
  final List<Venue> venues;
  final ValueChanged<Venue> onMove;

  const _VenuesTable({required this.venues, required this.onMove});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return DataGrid<Venue>(
      rows: venues,
      noun: 'branches',
      columns: [
        GridColumn(
          key: 'venue',
          label: 'Branch',
          flex: 4,
          sortBy: (v) => v.name.toLowerCase(),
          cell: (context, v) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(v.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
              if (!DataGrid.shows(context, 'place'))
                Text(v.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.muted, fontSize: 13)),
              if (!DataGrid.shows(context, 'status'))
                Padding(padding: const EdgeInsets.only(top: 4), child: VerificationChip(status: v.verificationStatus)),
            ],
          ),
        ),
        GridColumn(
          key: 'place',
          label: 'Where',
          flex: 3,
          showFrom: 700,
          sortBy: (v) => v.place.toLowerCase(),
          cell: (context, v) => Text(v.place, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: brand.body)),
        ),
        GridColumn(
          key: 'status',
          label: 'Status',
          width: 136,
          showFrom: 520,
          sortBy: (v) => v.verificationStatus,
          cell: (context, v) => VerificationChip(status: v.verificationStatus),
        ),
        GridColumn(
          key: 'move',
          label: '',
          width: 48,
          alignEnd: true,
          cell: (context, v) => IconButton(
            tooltip: 'Move to another organisation',
            icon: Icon(Icons.drive_file_move_outline, color: brand.muted),
            onPressed: () => onMove(v),
          ),
        ),
      ],
    );
  }
}

class _OrganisationDraft {
  final String name;
  final String? description;
  final String serviceType;

  /// The plan a new one goes on from today, if chosen.
  final String? planId;

  const _OrganisationDraft(this.name, this.description, this.serviceType, [this.planId]);
}

/// Whether its receivables and payables show every bank account together or
/// each on its own; a tap changes it.
class _CreditReportTile extends ConsumerWidget {
  final String organisationId;

  const _CreditReportTile({required this.organisationId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(creditReportSettingsProvider(organisationId));
    final settings = value.valueOrNull;
    return MenuTile(
      icon: Icons.account_balance_outlined,
      title: settings == null ? 'Bank accounts' : 'Bank accounts: ${settings.byAccount ? 'shown separately' : 'shown together'}',
      subtitle: settings == null
          ? (value.hasError ? friendlyError(value.error!) : 'Loading...')
          : 'How the two reports show its ${settings.accounts.length == 1 ? '1 bank account' : '${settings.accounts.length} bank accounts'}, '
              'and which one sales, memberships and expenses use',
      onTap: settings == null || !settings.canEdit
          ? null
          : () => showCreditReportSettings(context, organisationId: organisationId, settings: settings),
    );
  }
}

/// The organisation's plan and where it stands, with Set plan; its invoices
/// are under Admin -> Plans & invoices.
class _PlanCard extends ConsumerWidget {
  final String organisationId;
  final bool canEdit;

  const _PlanCard({required this.organisationId, required this.canEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brand = context.brand;
    return AsyncValueView<List<OrganisationBilling>>(
      value: ref.watch(organisationBillingProvider),
      loading: const LoadingSkeleton.rows(),
      onRetry: () => ref.invalidate(organisationBillingProvider),
      data: (all) {
        final org = all.where((o) => o.organisationId == organisationId).firstOrNull;
        if (org == null) return const SizedBox.shrink();
        return SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(child: Text(org.planTitle, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
                PlanStandingChip(standing: org.standing),
              ]),
              if (org.hasPlan) Text(org.priceLabel, style: TextStyle(color: brand.body)),
              const SizedBox(height: 4),
              Text(planStandingLine(org, BhutanTime.today()), style: TextStyle(color: planStandingColor(context, org.standing))),
              const SizedBox(height: 12),
              Wrap(spacing: 10, runSpacing: 10, children: [
                if (canEdit)
                  ButtonShortcut(
                    'L',
                    label: org.hasPlan ? 'Change plan' : 'Set plan',
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final saved = await showAppDialog<bool>(context: context, builder: (_) => SetOrganisationPlanDialog(organisation: org));
                        if (saved == true) ref.invalidate(organisationBillingProvider);
                      },
                      icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                      label: ShortcutLabel(org.hasPlan ? 'Change plan' : 'Set plan', 'L'),
                    ),
                  ),
                ButtonShortcut(
                  'I',
                  label: org.openInvoices == 0 ? 'Plans & invoices' : '${org.openInvoices} open ${org.openInvoices == 1 ? 'invoice' : 'invoices'}',
                  child: TextButton.icon(
                    onPressed: () => context.push(CoreRoutes.adminBilling),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: ShortcutLabel(org.openInvoices == 0 ? 'Plans & invoices' : '${org.openInvoices} open ${org.openInvoices == 1 ? 'invoice' : 'invoices'}', 'I'),
                  ),
                ),
              ]),
            ],
          ),
        );
      },
    );
  }
}

/// An organisation's name, its service type (one has to be chosen) and
/// what it is.
class _OrganisationDialog extends ConsumerStatefulWidget {
  final Organisation? current;

  /// A new one: offer the plan it goes on.
  final bool canSetPlan;

  const _OrganisationDialog({this.current, this.canSetPlan = false});

  @override
  ConsumerState<_OrganisationDialog> createState() => _OrganisationDialogState();
}

class _OrganisationDialogState extends ConsumerState<_OrganisationDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.current?.name ?? '');
  late final _description = TextEditingController(text: widget.current?.description ?? '');
  late String? _type = widget.current?.serviceType;
  String? _plan;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.business_outlined,
      title: Text(widget.current == null ? 'New organisation' : 'Edit organisation'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Druk Fitness Pvt Ltd'),
                validator: (v) => (v ?? '').trim().length < 2 ? "Enter the organisation's name" : null,
              ),
              const SizedBox(height: 8),
              _typeField(),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'About it'),
              ),
              if (widget.current == null && widget.canSetPlan) _planField(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          widget.current == null ? 'Make' : 'Save',
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            final about = _description.text.trim();
            Navigator.pop(context, _OrganisationDraft(_name.text.trim(), about.isEmpty ? null : about, _type!, _plan));
          },
        ),
      ],
    );
  }

  /// The Health Pro plan a new one goes on from today, or none yet.
  Widget _planField() {
    final plans = ref.watch(allOrganisationPlansProvider).valueOrNull ?? const <OrganisationPlan>[];
    return DropdownButtonFormField<String?>(
      key: ValueKey('plans-${plans.length}'),
      initialValue: _plan,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Health Pro plan',
        helperText: 'From today, at its price. Change it, or its price, under Plans & invoices.',
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('None yet')),
        for (final p in plans)
          DropdownMenuItem(
            value: p.id,
            child: Text([p.name, p.priceLabel, if (p.periodLabel != null) p.periodLabel!, if (!p.active) '(hidden)'].join(' ')),
          ),
      ],
      onChanged: (v) => setState(() => _plan = v),
    );
  }

  /// Its service type: the ones in use (and its own, if turned off since).
  Widget _typeField() {
    final all = ref.watch(venueTypesProvider);
    final types = [for (final t in all.valueOrNull ?? const <VenueType>[]) if (t.isActive || t.key == widget.current?.serviceType) t];
    return DropdownButtonFormField<String>(
      // Built again once the types arrive, to show the one it has.
      key: ValueKey(types.length),
      initialValue: types.any((t) => t.key == _type) ? _type : null,
      isExpanded: true,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: 'Service type *',
        helperText: all.isLoading ? 'Loading the service types…' : 'What it runs: Gym, Swimming Pool, Wellness Centre...',
      ),
      items: [
        for (final t in types)
          DropdownMenuItem(
            value: t.key,
            child: Row(children: [ServiceTypeIcon(type: t, size: 26), const SizedBox(width: 10), Flexible(child: Text(t.name))]),
          ),
      ],
      onChanged: (v) => setState(() => _type = v),
      validator: (v) => v == null ? 'Choose its service type' : null,
    );
  }
}

/// Choose one of [options] (read as they load); pops its value.
class _ChooseDialog extends ConsumerStatefulWidget {
  final String title;
  final String label;
  final String hint;
  final List<DropdownOption<String>> Function(WidgetRef ref) options;
  final String confirmLabel;

  const _ChooseDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.options,
    required this.confirmLabel,
  });

  @override
  ConsumerState<_ChooseDialog> createState() => _ChooseDialogState();
}

class _ChooseDialogState extends ConsumerState<_ChooseDialog> {
  final _form = GlobalKey<FormState>();
  String? _value;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      icon: Icons.tune_rounded,
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FormHint(widget.hint),
              const SizedBox(height: 14),
              SearchableDropdown<String>(
                value: _value,
                decoration: InputDecoration(labelText: '${widget.label} *'),
                options: widget.options(ref),
                onChanged: (v) => setState(() => _value = v),
                validator: (v) => v == null ? 'Choose one' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(
          widget.confirmLabel,
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, _value);
          },
        ),
      ],
    );
  }
}
