import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../masters/service_catalogue.dart';
import '../theme/brand.dart';
import '../widgets/art3d.dart';
import '../widgets/common.dart';
import '../widgets/dashboard_kit.dart';
import '../widgets/feedback.dart';
import '../widgets/form_fields.dart';
import '../widgets/motion.dart';
import '../widgets/searchable_dropdown.dart';
import '../widgets/shortcuts.dart';
import 'venue.dart';

/// Register your services (My services, for whoever keeps a branch's
/// details, venue.edit; owners always): choose a group (Fitness & Gyms...),
/// the place (one of their branches) and tick the services it offers there.
/// The groups and services come from the Health Pro team (Master data); an
/// organisation never types its own. Under it, what the place offers now.
class RegisterServicesCard extends ConsumerStatefulWidget {
  /// The branches they may change, in their order.
  final List<MyVenue> branches;

  const RegisterServicesCard({super.key, required this.branches});

  @override
  ConsumerState<RegisterServicesCard> createState() => _RegisterServicesCardState();
}

class _RegisterServicesCardState extends ConsumerState<RegisterServicesCard> {
  String? _categoryId;
  late String _venueId = widget.branches.first.venue.id;

  /// The ticks being changed; null shows what the place offers now.
  Set<String>? _ticked;
  bool _saving = false;

  @override
  void didUpdateWidget(RegisterServicesCard old) {
    super.didUpdateWidget(old);
    if (!widget.branches.any((b) => b.venue.id == _venueId)) {
      _venueId = widget.branches.first.venue.id;
      _ticked = null;
    }
  }

  void _chooseCategory(String? id) => setState(() {
        _categoryId = id;
        _ticked = null;
      });

  void _chooseVenue(String? id) {
    if (id == null) return;
    setState(() {
      _venueId = id;
      _ticked = null;
    });
  }

  Future<void> _save(ServiceCategory category, Set<String> ticked) async {
    setState(() => _saving = true);
    final ok = await runAction(
      context,
      () => ref.read(serviceCatalogueRepositoryProvider).setVenueServices(_venueId, category.id, ticked),
      success: 'Your ${category.name} services are saved',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      ref.invalidate(venueServicesProvider(_venueId));
      setState(() => _ticked = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final categories = [
      for (final c in ref.watch(serviceCatalogueProvider).valueOrNull ?? const <ServiceCategory>[])
        if (c.isActive && c.activeOfferings.isNotEmpty) c,
    ];
    final offered = ref.watch(venueServicesProvider(_venueId));
    final has = offered.valueOrNull ?? const <String>{};
    final category = categories.where((c) => c.id == _categoryId).firstOrNull;
    final ticked = _ticked ?? {
      if (category != null)
        for (final o in category.activeOfferings)
          if (has.contains(o.id)) o.id,
    };
    final saved = {
      if (category != null)
        for (final o in category.activeOfferings)
          if (has.contains(o.id)) o.id,
    };
    final changed = category != null && (ticked.length != saved.length || !ticked.containsAll(saved));
    final branch = widget.branches.firstWhere((b) => b.venue.id == _venueId);

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: ConsoleCard(
        icon: Icons.playlist_add_check_rounded,
        title: 'Register your services',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Choose a group, then tick what your place offers in it. Members see them on your page.',
              style: TextStyle(color: brand.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, c) {
              final group = SearchableDropdown<String>(
                value: category?.id,
                hint: 'Choose a group',
                decoration: const InputDecoration(labelText: 'Service group', prefixIcon: Icon(Icons.category_outlined)),
                options: [for (final c in categories) DropdownOption(c.id, c.name, detail: '${c.activeOfferings.length} services')],
                onChanged: _saving ? null : _chooseCategory,
              );
              final place = SearchableDropdown<String>(
                value: _venueId,
                decoration: const InputDecoration(labelText: 'Select your place', prefixIcon: Icon(Icons.place_outlined)),
                options: [for (final b in widget.branches) DropdownOption(b.venue.id, b.venue.name, detail: b.venue.place)],
                onChanged: _saving || widget.branches.length < 2 ? null : _chooseVenue,
              );
              if (c.maxWidth < 620) return Column(children: [group, const SizedBox(height: 12), place]);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: group),
                const SizedBox(width: 12),
                Expanded(child: place),
              ]);
            }),
            if (category != null) ...[
              const SizedBox(height: 16),
              Text('Services you provide for ${category.name}',
                  style: TextStyle(fontWeight: FontWeight.w700, color: brand.ink)),
              const SizedBox(height: 4),
              for (final o in category.activeOfferings)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: ticked.contains(o.id),
                  title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: o.description == null ? null : Text(o.description!),
                  onChanged: _saving || !offered.hasValue
                      ? null
                      : (v) => setState(() => _ticked = {...ticked}..removeWhere((id) => id == o.id)..addAll([if (v == true) o.id])),
                ),
              const SizedBox(height: 4),
              const FormHint("Can't find a service? Only the Health Pro team adds them: ask them to."),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: SubmitButton(
                  'Save services',
                  icon: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check_rounded, size: 18),
                  onPressed: _saving || !changed ? null : () => _save(category, ticked),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _Offered(branch: branch, categories: categories, has: has, loading: !offered.hasValue, onOpen: _chooseCategory),
          ],
        ),
      ),
    );
  }
}

/// What [branch] offers now, by group; tap a group to change it.
class _Offered extends StatelessWidget {
  final MyVenue branch;
  final List<ServiceCategory> categories;
  final Set<String> has;
  final bool loading;
  final ValueChanged<String> onOpen;

  const _Offered(
      {required this.branch, required this.categories, required this.has, required this.loading, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final groups = [
      for (final c in categories)
        if (c.offerings.any((o) => has.contains(o.id))) (c, [for (final o in c.offerings) if (has.contains(o.id)) o]),
    ];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: brand.ink.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: brand.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${branch.venue.name} offers', style: TextStyle(fontWeight: FontWeight.w800, color: brand.ink)),
          const SizedBox(height: 8),
          if (loading)
            const LoadingSkeleton.rows()
          else if (groups.isEmpty)
            const EmptyNote(icon: Icons.checklist_rounded, art: Art3D.clipboard, message: 'No services yet. Choose a group above and tick yours.')
          else
            for (final (c, list) in groups)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => onOpen(c.id),
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(c.name, style: TextStyle(fontWeight: FontWeight.w700, color: brand.body, fontSize: 13)),
                          const SizedBox(width: 4),
                          Icon(Icons.edit_outlined, size: 14, color: brand.muted),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final o in list)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(Icons.check_circle_rounded, size: 16, color: brand.success),
                            label: Text(o.isActive ? o.name : '${o.name} (no longer listed)'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
