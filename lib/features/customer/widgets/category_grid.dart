import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/models/service_category.dart';
import '../../../shared/widgets/category_icon.dart';
import '../../../web/web_layout.dart';

/// Grid of service categories with icons (C1). Three tiles a row, so the
/// usual six fit on the first screen; two, with bigger icons, when the phone
/// is narrow or set to large text. Each row grows to fit its longest name.
class CategoryGrid extends StatelessWidget {
  final List<ServiceCategory> categories;
  final ValueChanged<ServiceCategory> onTap;

  const CategoryGrid({super.key, required this.categories, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 18.5;
    final narrow = MediaQuery.sizeOf(context).width < 340;
    // A wide browser window: the usual six in one row.
    final wide = WebLayout.isWide(context);
    final perRow = wide ? 6 : (largeText || narrow ? 2 : 3);
    final gap = wide ? 14.0 : 10.0;

    return Column(
      children: [
        for (var i = 0; i < categories.length; i += perRow)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + perRow; j++) ...[
                    if (j > i) SizedBox(width: gap),
                    Expanded(
                      child: j < categories.length
                          ? _CategoryTile(category: categories[j], onTap: onTap, compact: perRow != 2)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final ServiceCategory category;
  final ValueChanged<ServiceCategory> onTap;
  final bool compact;

  const _CategoryTile({required this.category, required this.onTap, required this.compact});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: () => onTap(category),
        child: Padding(
          padding: compact
              ? const EdgeInsets.fromLTRB(Space.xs, Space.md, Space.xs, 14)
              : const EdgeInsets.fromLTRB(Space.sm, 22, Space.sm, 18),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CategoryIcon(name: category.icon, size: compact ? 52 : 60),
              SizedBox(height: compact ? 10 : 14),
              Text(
                category.name,
                textAlign: TextAlign.center,
                style: (compact ? text.titleSmall : text.titleMedium)?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              // The Dzongkha name, once an admin has filled in service_categories.name_dz.
              if (category.nameDz case final dz? when dz.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  dz,
                  textAlign: TextAlign.center,
                  style: AppTheme.dzongkha(TextStyle(color: p.muted, fontSize: compact ? 14 : 15)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
