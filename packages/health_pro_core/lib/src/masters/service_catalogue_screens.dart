import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../access/access.dart';
import '../access/permission_gate.dart';
import '../router/core_routes.dart';
import '../theme/brand.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_page.dart';
import '../widgets/art3d.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/searchable_dropdown.dart';
import '../widgets/serial_row.dart';
import '../widgets/shortcuts.dart';
import 'master_tabs.dart';
import 'service_catalogue.dart';

/// Admin -> Master data -> Services offered: the groups of services (Fitness &
/// Gyms...) and the services in each (Personal Training...), which owners
/// tick on My services for their places. Only the team adds them. Who
/// offers what shows the places that ticked each, where they are (a
/// dzongkhag at a time), so the team knows what is offered around Thimphu
/// and elsewhere. One in use is turned off rather than deleted.
class ServicesOfferedScreen extends ConsumerStatefulWidget {
  const ServicesOfferedScreen({super.key});

  @override
  ConsumerState<ServicesOfferedScreen> createState() => _ServicesOfferedScreenState();
}

class _ServicesOfferedScreenState extends ConsumerState<ServicesOfferedScreen> {
  bool _whoOffers = false;

  /// Who offers what: one dzongkhag, or all (null).
  String? _dzongkhag;

  Future<void> _editCategory(ServiceCategory? category) async {
    final saved = await showAppDialog<bool>(context: context, builder: (_) => _CategoryDialog(category: category));
    if (saved == true) ref.invalidate(serviceCatalogueProvider);
  }

  Future<void> _editOffering(List<ServiceCategory> categories, {ServiceOffering? offering, String? categoryId}) async {
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (_) => _OfferingDialog(categories: categories, offering: offering, categoryId: categoryId),
    );
    if (saved == true) {
      ref.invalidate(serviceCatalogueProvider);
      ref.invalidate(servicesOfferedProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PermissionGate(
      title: 'Services offered',
      permission: PlatformPermission.masters,
      builder: (context, access) => AppPage(
        title: 'Master data',
        floatingActionButton: _whoOffers
            ? null
            : ButtonShortcut(
              'N',
              label: 'Add a group',
              child: FloatingActionButton.extended(
                  onPressed: () => _editCategory(null),
                  icon: const Icon(Icons.add_rounded),
                  label: ShortcutLabel('Add a group', 'N'),
                ),
            ),
        body: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(servicesOfferedProvider);
            return ref.refresh(serviceCatalogueProvider.future);
          },
          child: ListView(
            padding: pagePadding(context, bottom: 96),
            children: [
              MasterTabs(access: access, route: CoreRoutes.adminServicesOffered),
              Text(
                'The services organisations offer, in groups. Owners tick the ones their places offer on My services; '
                'they can\'t add their own, so add any that are missing here.',
                style: TextStyle(color: context.brand.muted),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, icon: Icon(Icons.list_alt_rounded), label: Text('Groups and services')),
                    ButtonSegment(value: true, icon: Icon(Icons.place_outlined), label: Text('Who offers what')),
                  ],
                  selected: {_whoOffers},
                  onSelectionChanged: (v) => setState(() => _whoOffers = v.first),
                ),
              ),
              const SizedBox(height: 16),
              AsyncValueView<List<ServiceCategory>>(
                value: ref.watch(serviceCatalogueProvider),
                onRetry: () => ref.invalidate(serviceCatalogueProvider),
                data: (categories) {
                  if (categories.isEmpty) {
                    return const EmptyState(icon: Icons.category_outlined, title: 'No groups yet');
                  }
                  final offered = ref.watch(servicesOfferedProvider);
                  if (_whoOffers) {
                    return AsyncValueView<List<ServiceOffered>>(
                      value: offered,
                      onRetry: () => ref.invalidate(servicesOfferedProvider),
                      data: (rows) => _WhoOffers(
                        categories: categories,
                        rows: rows,
                        dzongkhag: _dzongkhag,
                        onDzongkhag: (d) => setState(() => _dzongkhag = d),
                      ),
                    );
                  }
                  final counts = <String, int>{};
                  for (final r in offered.valueOrNull ?? const <ServiceOffered>[]) {
                    counts[r.offeringId] = (counts[r.offeringId] ?? 0) + 1;
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final c in categories)
                        _CategoryCard(
                          category: c,
                          counts: counts,
                          onEdit: () => _editCategory(c),
                          onAdd: () => _editOffering(categories, categoryId: c.id),
                          onOpen: (o) => _editOffering(categories, offering: o),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One group: its name and status, Change and Add a service, and its
/// services with what they cover and how many places offer each.
class _CategoryCard extends StatelessWidget {
  final ServiceCategory category;
  final Map<String, int> counts;
  final VoidCallback onEdit;
  final VoidCallback onAdd;
  final ValueChanged<ServiceOffering> onOpen;

  const _CategoryCard(
      {required this.category, required this.counts, required this.onEdit, required this.onAdd, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final c = category;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Opacity(
        opacity: c.isActive ? 1 : 0.6,
        child: SectionCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: brand.ink)),
                        if (c.description != null)
                          Text(c.description!, style: TextStyle(color: brand.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                  if (!c.isActive) StatusChip(label: 'Off', color: brand.muted),
                  IconButton(tooltip: 'Change ${c.name}', icon: const Icon(Icons.edit_outlined), onPressed: onEdit),
                ],
              ),
              const SizedBox(height: 6),
              if (c.offerings.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: EmptyNote(icon: Icons.medical_services_outlined, art: Art3D.cardFileBox, message: 'No services in this group yet.'),
                ),
              for (final (i, o) in c.offerings.indexed)
                SerialRow(serial: i + 1, child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  dense: true,
                  leading: Icon(o.isActive ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                      color: o.isActive ? brand.success : brand.muted),
                  title: Text(o.name,
                      style: TextStyle(fontWeight: FontWeight.w700, color: o.isActive ? brand.ink : brand.muted)),
                  subtitle: o.description == null ? null : Text(o.description!),
                  trailing: Text(
                    switch (counts[o.id] ?? 0) { 0 => 'No places', 1 => '1 place', final n => '$n places' },
                    style: TextStyle(color: brand.muted, fontSize: 12.5),
                  ),
                  onTap: () => onOpen(o),
                )),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add a service'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who offers what, in one dzongkhag or all: each service with the places
/// that ticked it, and where they are.
class _WhoOffers extends StatelessWidget {
  final List<ServiceCategory> categories;
  final List<ServiceOffered> rows;
  final String? dzongkhag;
  final ValueChanged<String?> onDzongkhag;

  const _WhoOffers({required this.categories, required this.rows, required this.dzongkhag, required this.onDzongkhag});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final dzongkhags = {for (final r in rows) if (r.dzongkhag.isNotEmpty) r.dzongkhag}.toList()..sort();
    final shown = [for (final r in rows) if (dzongkhag == null || r.dzongkhag == dzongkhag) r];
    final places = {for (final r in shown) r.venueId}.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: SearchableDropdown<String>(
                value: dzongkhag ?? '',
                decoration: const InputDecoration(labelText: 'Dzongkhag', prefixIcon: Icon(Icons.place_outlined)),
                options: [const DropdownOption('', 'All dzongkhags'), for (final d in dzongkhags) DropdownOption(d, d)],
                onChanged: (d) => onDzongkhag(d == null || d.isEmpty ? null : d),
              ),
            ),
            Text('$places ${places == 1 ? 'place' : 'places'} · ${shown.length} services ticked',
                style: TextStyle(color: brand.muted)),
          ],
        ),
        const SizedBox(height: 16),
        if (shown.isEmpty)
          EmptyState(
            icon: Icons.place_outlined,
            title: 'No services ticked yet',
            message: dzongkhag == null ? 'Owners tick theirs on My services.' : 'No place in $dzongkhag has ticked any.',
          ),
        for (final c in categories)
          if (shown.any((r) => r.categoryId == c.id)) ...[
            SectionTitle(c.name),
            for (final o in c.offerings)
              if (shown.any((r) => r.offeringId == o.id))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                            child: Text(o.name, style: TextStyle(fontWeight: FontWeight.w800, color: brand.ink)),
                          ),
                          Text('${shown.where((r) => r.offeringId == o.id).length}',
                              style: TextStyle(fontWeight: FontWeight.w800, color: brand.muted)),
                        ]),
                        const SizedBox(height: 6),
                        for (final r in shown.where((r) => r.offeringId == o.id))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(children: [
                              Icon(Icons.storefront_outlined, size: 16, color: brand.muted),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  [r.venueName, r.place, if (r.organisationName != null && r.organisationName != r.venueName) r.organisationName!]
                                      .join(' · '),
                                  style: TextStyle(color: brand.body),
                                ),
                              ),
                              if (!r.isVerified) StatusChip(label: 'Being verified', color: brand.warning),
                            ]),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
      ],
    );
  }
}

/// Adds a group, or changes one ([category]). Pops true when saved or deleted.
class _CategoryDialog extends ConsumerStatefulWidget {
  final ServiceCategory? category;

  const _CategoryDialog({this.category});

  @override
  ConsumerState<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends ConsumerState<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late final _description = TextEditingController(text: widget.category?.description ?? '');
  late final _order = TextEditingController(text: '${widget.category?.sortOrder ?? 100}');
  late bool _active = widget.category?.isActive ?? true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _description, _order]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(serviceCatalogueRepositoryProvider).saveCategory(
            widget.category?.id,
            name: _name.text,
            description: _description.text,
            sortOrder: int.tryParse(_order.text) ?? 100,
            active: _active,
          ),
      success: widget.category == null ? 'Added' : 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final c = widget.category!;
    final sure = await confirmAction(
      context,
      title: 'Delete ${c.name}?',
      message: 'Only a group with no services can be deleted. Turn one with services off instead.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(serviceCatalogueRepositoryProvider).deleteCategory(c.id), success: 'Deleted');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.category != null;
    return AppDialog(
      icon: Icons.folder_outlined,
      title: Text(editing ? 'Change ${widget.category!.name}' : 'Add a group'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Fitness & Gyms'),
                  validator: (v) => _nameError(v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'What it is (optional)'),
                ),
                const SizedBox(height: 6),
                _OrderField(controller: _order),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('In use'),
                  subtitle: Text(_active ? 'Owners can choose it' : 'Hidden; places keep what they ticked'),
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
              style: TextButton.styleFrom(foregroundColor: context.brand.danger),
              child: ShortcutLabel('Delete', WindowKeys.remove.label),
            ),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(editing ? 'Save' : 'Add', onPressed: _saving ? null : _save),
      ],
    );
  }
}

/// Adds a service ([categoryId]'s group to start with), or changes one
/// ([offering]). Pops true when saved or deleted.
class _OfferingDialog extends ConsumerStatefulWidget {
  final List<ServiceCategory> categories;
  final ServiceOffering? offering;
  final String? categoryId;

  const _OfferingDialog({required this.categories, this.offering, this.categoryId});

  @override
  ConsumerState<_OfferingDialog> createState() => _OfferingDialogState();
}

class _OfferingDialogState extends ConsumerState<_OfferingDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.offering?.name ?? '');
  late final _description = TextEditingController(text: widget.offering?.description ?? '');
  late final _order = TextEditingController(text: '${widget.offering?.sortOrder ?? 100}');
  late String? _categoryId = widget.offering?.categoryId ?? widget.categoryId;
  late bool _active = widget.offering?.isActive ?? true;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _description, _order]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(serviceCatalogueRepositoryProvider).saveOffering(
            widget.offering?.id,
            categoryId: _categoryId!,
            name: _name.text,
            description: _description.text,
            sortOrder: int.tryParse(_order.text) ?? 100,
            active: _active,
          ),
      success: widget.offering == null ? 'Added' : 'Saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final o = widget.offering!;
    final sure = await confirmAction(
      context,
      title: 'Delete ${o.name}?',
      message: 'Only a service no place offers can be deleted. Turn one in use off instead.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!sure || !mounted) return;
    setState(() => _saving = true);
    final ok = await runAction(context, () => ref.read(serviceCatalogueRepositoryProvider).deleteOffering(o.id), success: 'Deleted');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.offering != null;
    return AppDialog(
      icon: Icons.medical_services_outlined,
      title: Text(editing ? 'Change ${widget.offering!.name}' : 'Add a service'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableDropdown<String>(
                  value: _categoryId,
                  decoration: const InputDecoration(labelText: 'Group *'),
                  options: [for (final c in widget.categories) DropdownOption(c.id, c.name)],
                  onChanged: (id) => setState(() => _categoryId = id),
                  validator: (id) => id == null ? 'Choose the group' : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  autofocus: !editing,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name *', hintText: 'e.g. Personal Training'),
                  validator: (v) => _nameError(v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _description,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'What it covers',
                    hintText: 'e.g. 1-on-1 fitness coaching (in-gym or at-home)',
                  ),
                ),
                const SizedBox(height: 6),
                _OrderField(controller: _order),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('In use'),
                  subtitle: Text(_active ? 'Owners can tick it' : 'Hidden; places that ticked it keep it'),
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
              style: TextButton.styleFrom(foregroundColor: context.brand.danger),
              child: ShortcutLabel('Delete', WindowKeys.remove.label),
            ),
          ),
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const ShortcutLabel('Cancel', WindowKeys.close)),
        SubmitButton(editing ? 'Save' : 'Add', onPressed: _saving ? null : _save),
      ],
    );
  }
}

String? _nameError(String? v) {
  final text = (v ?? '').trim();
  if (text.length < 2) return 'Enter the name';
  if (text.length > 80) return 'Up to 80 letters';
  return null;
}

/// Where it comes in its list: smaller first.
class _OrderField extends StatelessWidget {
  final TextEditingController controller;

  const _OrderField({required this.controller});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Order', hintText: 'Smaller comes first'),
            validator: (v) => (int.tryParse(v ?? '') ?? -1) > 10000 ? 'Up to 10000' : null,
          ),
          const SizedBox(height: 4),
          const FormHint('Smaller numbers come first.'),
        ],
      );
}
