import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_provider.dart';
import '../utils/formatters.dart';

/// Organisation plans: what Health Pro offers organisations that join it, a
/// section of cards on the Welcome page. The team keeps it all (Admin ->
/// Organisation plans, 'plans.manage'): the section's words and button, and
/// each plan's look, price, points and button; up to 4 plans show at once.
/// Nothing is billed in the app: the cards only say what Health Pro
/// charges. See supabase/migrations/20261208000001.

/// How often a plan's price is paid.
enum PlanPeriod {
  month('month', 'Each month', '/ month'),
  quarter('quarter', 'Each 3 months', '/ 3 months'),
  halfYear('half_year', 'Each 6 months', '/ 6 months'),
  year('year', 'Each year', '/ year'),
  once('once', 'One time', 'one time');

  /// As the database keeps it.
  final String key;

  /// As the admin's form offers it.
  final String label;

  /// After the price on the card.
  final String suffix;

  const PlanPeriod(this.key, this.label, this.suffix);

  static PlanPeriod of(String? key) => values.firstWhere((p) => p.key == key, orElse: () => month);
}

/// The icons a plan can have, by the key the database keeps.
abstract final class OrganisationPlanIcons {
  static const all = <String, (IconData, String)>{
    'storefront': (Icons.storefront_rounded, 'Shop'),
    'growth': (Icons.trending_up_rounded, 'Growth'),
    'building': (Icons.apartment_rounded, 'Building'),
    'branches': (Icons.domain_rounded, 'Branches'),
    'star': (Icons.star_rounded, 'Star'),
    'premium': (Icons.workspace_premium_rounded, 'Premium'),
    'rocket': (Icons.rocket_launch_rounded, 'Rocket'),
    'bolt': (Icons.bolt_rounded, 'Bolt'),
    'gift': (Icons.card_giftcard_rounded, 'Gift'),
    'handshake': (Icons.handshake_rounded, 'Handshake'),
    'heart': (Icons.favorite_rounded, 'Heart'),
    'fitness': (Icons.fitness_center_rounded, 'Fitness'),
    'pool': (Icons.pool_rounded, 'Pool'),
    'spa': (Icons.spa_rounded, 'Wellness'),
    'shield': (Icons.verified_user_rounded, 'Shield'),
  };

  /// For a plan with none of its own, by its place in the row.
  static const byPlace = ['storefront', 'growth', 'building', 'branches'];

  static IconData of(String? key, int place) => (all[key] ?? all[byPlace[place % byPlace.length]]!).$1;
}

class OrganisationPlan {
  final String id;
  final String name;

  /// Who it's for ('For one small place'), or null.
  final String? tagline;

  /// One of [OrganisationPlanIcons.all], or null (by its place in the row).
  final String? icon;

  /// A tab on the card's top ('Most popular'), or null.
  final String? badge;

  /// Ngultrum each [period]: 0 is free, null is "Ask us".
  final num? price;

  /// What it cost before, struck through beside [price], or null.
  final num? comparePrice;
  final PlanPeriod period;

  /// A small line under the price, or null.
  final String? priceNote;
  final List<String> features;

  /// What it doesn't include, crossed out.
  final List<String> excluded;

  /// The button's words, or null ('Get started').
  final String? buttonLabel;

  /// Where the button goes (https, mailto: or tel:), or null (Register your organisation).
  final String? buttonLink;

  /// The one that stands out, deep green (at most one).
  final bool featured;

  /// On the Welcome page.
  final bool active;
  final int sortOrder;

  const OrganisationPlan({
    required this.id,
    required this.name,
    this.tagline,
    this.icon,
    this.badge,
    this.price,
    this.comparePrice,
    this.period = PlanPeriod.month,
    this.priceNote,
    this.features = const [],
    this.excluded = const [],
    this.buttonLabel,
    this.buttonLink,
    this.featured = false,
    this.active = true,
    this.sortOrder = 100,
  });

  static String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;
  static num? _num(Object? value) => value is String ? num.tryParse(value) : value as num?;
  static List<String> _list(Object? value) => [for (final f in (value as List?) ?? const []) '$f'];

  factory OrganisationPlan.fromJson(Map<String, dynamic> json) => OrganisationPlan(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        tagline: _text(json['tagline']),
        icon: _text(json['icon']),
        badge: _text(json['badge']),
        price: _num(json['price']),
        comparePrice: _num(json['compare_price']),
        period: PlanPeriod.of(json['billing_period'] as String?),
        priceNote: _text(json['price_note']),
        features: _list(json['features']),
        excluded: _list(json['excluded']),
        buttonLabel: _text(json['button_label']),
        buttonLink: _text(json['button_link']),
        featured: json['featured'] as bool? ?? false,
        active: json['active'] as bool? ?? true,
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 100,
      );

  bool get isFree => price == 0;

  /// The price as the card shows it: 'Nu. 1,500', 'Free' or 'Ask us'.
  String get priceLabel => price == null ? 'Ask us' : (isFree ? 'Free' : formatNu(price!));

  /// What follows a paid price ('/ month', 'one time'); none for free or "Ask us".
  String? get periodLabel => price == null || isFree ? null : period.suffix;

  /// What it cost before ('Nu. 2,000'), when more than the price now.
  String? get comparePriceLabel =>
      comparePrice != null && price != null && comparePrice! > price! ? formatNu(comparePrice!) : null;

  /// The button's words.
  String get buttonText => buttonLabel ?? 'Get started';

  /// Where the button goes, when not to Register your organisation.
  Uri? get buttonUri => buttonLink == null ? null : Uri.tryParse(buttonLink!);
}

/// A plan as the team fills it in.
class OrganisationPlanDraft {
  final String name;
  final String tagline;
  final String? icon;
  final String badge;
  final num? price;
  final num? comparePrice;
  final PlanPeriod period;
  final String priceNote;
  final List<String> features;
  final List<String> excluded;
  final String buttonLabel;
  final String buttonLink;
  final bool featured;
  final bool active;
  final int sortOrder;

  const OrganisationPlanDraft({
    required this.name,
    this.tagline = '',
    this.icon,
    this.badge = '',
    this.price,
    this.comparePrice,
    this.period = PlanPeriod.month,
    this.priceNote = '',
    this.features = const [],
    this.excluded = const [],
    this.buttonLabel = '',
    this.buttonLink = '',
    this.featured = false,
    this.active = true,
    this.sortOrder = 100,
  });

  static List<String> _lines(List<String> lines) => [for (final l in lines) if (l.trim().isNotEmpty) l.trim()];

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'tagline': tagline.trim(),
        'icon': icon,
        'badge': badge.trim(),
        'price': price,
        'compare_price': comparePrice,
        'billing_period': period.key,
        'price_note': priceNote.trim(),
        'features': _lines(features),
        'excluded': _lines(excluded),
        'button_label': buttonLabel.trim(),
        'button_link': buttonLink.trim(),
        'featured': featured,
        'active': active,
        'sort_order': sortOrder,
      };
}

/// The section on the Welcome page: whether it shows, its words, and its
/// button to Register your organisation.
class OrganisationPlansPage {
  final bool visible;
  final String eyebrow;
  final String title;

  /// How [title] ends, in colour, or null.
  final String? accent;
  final String? intro;

  /// The button's words, or null for no button.
  final String? buttonLabel;

  const OrganisationPlansPage({
    this.visible = true,
    this.eyebrow = 'FOR ORGANISATIONS',
    this.title = 'Plans for your organisation',
    this.accent = 'your organisation',
    this.intro = 'Run your gym, pool, studio or centre on Health Pro: members, packages, check-in and payments in one place.',
    this.buttonLabel = 'Register your organisation',
  });

  factory OrganisationPlansPage.fromJson(Map<String, dynamic> json) => OrganisationPlansPage(
        visible: json['visible'] as bool? ?? true,
        eyebrow: OrganisationPlan._text(json['eyebrow']) ?? 'FOR ORGANISATIONS',
        title: OrganisationPlan._text(json['title']) ?? 'Plans for your organisation',
        accent: OrganisationPlan._text(json['accent']),
        intro: OrganisationPlan._text(json['intro']),
        buttonLabel: OrganisationPlan._text(json['button_label']),
      );

  Map<String, dynamic> toJson() => {
        'visible': visible,
        'eyebrow': eyebrow.trim(),
        'title': title.trim(),
        'accent': accent?.trim() ?? '',
        'intro': intro?.trim() ?? '',
        'button_label': buttonLabel?.trim() ?? '',
      };

  /// [accent] when the heading ends with it, so the page can colour it.
  String? get titleAccent => accent != null && title.endsWith(accent!) ? accent : null;
}

/// Supabase's order() puts the highest first unless told `ascending: true`.
class OrganisationPlanRepository {
  final SupabaseClient _client;

  const OrganisationPlanRepository(this._client);

  /// The plans that show on the Welcome page, in order: anyone may read them.
  Future<List<OrganisationPlan>> shown() async {
    final rows = await _client
        .from('organisation_plans')
        .select()
        .eq('active', true)
        .order('sort_order', ascending: true)
        .order('name', ascending: true)
        .limit(4);
    return rows.map(OrganisationPlan.fromJson).toList();
  }

  /// Every plan, hidden ones too, in order ('plans.manage').
  Future<List<OrganisationPlan>> all() async {
    final rows = await _client.from('organisation_plans').select().order('sort_order', ascending: true).order('name', ascending: true);
    return rows.map(OrganisationPlan.fromJson).toList();
  }

  /// The section's words: anyone may read them.
  Future<OrganisationPlansPage> page() async {
    final row = await _client.from('organisation_plans_page').select().maybeSingle();
    return row == null ? const OrganisationPlansPage() : OrganisationPlansPage.fromJson(row);
  }

  /// Adds a plan ([id] null) or changes one; returns its id ('plans.manage').
  Future<String> save(String? id, OrganisationPlanDraft draft) async =>
      await _client.rpc('save_organisation_plan', params: {'plan_id': id, 'details': draft.toJson()}) as String;

  /// Puts the plans in this order, the first first ('plans.manage').
  Future<void> reorder(List<String> ids) => _client.rpc('set_organisation_plan_order', params: {'plan_ids': ids});

  /// Takes a plan away for good ('plans.manage').
  Future<void> delete(String id) => _client.rpc('delete_organisation_plan', params: {'plan_id': id});

  /// Changes the section ('plans.manage').
  Future<void> savePage(OrganisationPlansPage page) =>
      _client.rpc('save_organisation_plans_page', params: {'details': page.toJson()});
}

final organisationPlanRepositoryProvider =
    Provider<OrganisationPlanRepository>((ref) => OrganisationPlanRepository(ref.watch(supabaseProvider)));

/// The plans the Welcome page shows.
final shownOrganisationPlansProvider =
    FutureProvider<List<OrganisationPlan>>((ref) => ref.watch(organisationPlanRepositoryProvider).shown());

/// The section's words.
final organisationPlansPageProvider =
    FutureProvider<OrganisationPlansPage>((ref) => ref.watch(organisationPlanRepositoryProvider).page());

/// Admin -> Organisation plans: every plan.
final allOrganisationPlansProvider =
    FutureProvider<List<OrganisationPlan>>((ref) => ref.watch(organisationPlanRepositoryProvider).all());
