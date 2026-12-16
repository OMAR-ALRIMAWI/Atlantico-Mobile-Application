import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import 'category_catalog.dart';
import '../../core/localization.dart';

extension CategoryIconData on CategorySymbol {
  IconData get materialIcon => switch (this) {
    CategorySymbol.car => Icons.directions_car_rounded,
    CategorySymbol.property => Icons.apartment_rounded,
    CategorySymbol.vehicle => Icons.two_wheeler_rounded,
    CategorySymbol.parts => Icons.car_repair_rounded,
    CategorySymbol.hardware => Icons.handyman_rounded,
    CategorySymbol.shopping => Icons.shopping_bag_outlined,
    CategorySymbol.construction => Icons.construction_rounded,
    CategorySymbol.machinery => Icons.precision_manufacturing_rounded,
    CategorySymbol.services => Icons.home_repair_service_rounded,
    CategorySymbol.work => Icons.school_rounded,
    CategorySymbol.furniture => Icons.chair_rounded,
  };
}

/// Letgo-style home shortcuts: one horizontal queue, not a multi-row grid.
class CategoryShortcuts extends StatelessWidget {
  const CategoryShortcuts({super.key});

  @override
  Widget build(BuildContext context) {
    const itemWidth = 82.0;
    final style = Theme.of(context).textTheme.bodySmall!.copyWith(
      fontSize: 10,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );
    var labelHeight = 0.0;
    for (final category in CategoryCatalog.categories) {
      final painter = TextPainter(
        text: TextSpan(text: category.name, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: itemWidth);
      labelHeight = math.max(labelHeight, painter.height);
      painter.dispose();
    }
    return SizedBox(
      height: 54 + labelHeight,
      child: ListView.separated(
        key: const ValueKey('home-category-row'),
        scrollDirection: Axis.horizontal,
        itemCount: CategoryCatalog.categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final category = CategoryCatalog.categories[index];
          return SizedBox(
            width: itemWidth,
            child: InkWell(
              key: ValueKey('category-card-${category.id}'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => context.push('/categories/${category.id}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Tokens
                            .categoryTints[index % Tokens.categoryTints.length],
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        category.icon.materialIcon,
                        color: Tokens.purple,
                        size: 23,
                      ),
                    ),
                    const SizedBox(height: 8),
                    UiText(
                      category.name,
                      style: style,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class CategoryGrid extends StatelessWidget {
  const CategoryGrid({super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 700
          ? 4
          : box.maxWidth >= 480
          ? 3
          : 2;
      final labelWidth = (box.maxWidth - (columns - 1) * 12) / columns - 24;
      final style = Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: 13,
        height: 1.25,
        fontWeight: FontWeight.w600,
      );
      var labelHeight = 0.0;
      for (final category in CategoryCatalog.categories) {
        final painter = TextPainter(
          text: TextSpan(text: category.name, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: labelWidth);
        labelHeight = math.max(labelHeight, painter.height);
        painter.dispose();
      }
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: CategoryCatalog.categories.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: 90 + labelHeight,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemBuilder: (context, index) {
          final category = CategoryCatalog.categories[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('category-card-${category.id}'),
              onTap: () => context.push('/categories/${category.id}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Tokens
                            .categoryTints[index % Tokens.categoryTints.length],
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        category.icon.materialIcon,
                        color: Tokens.purple,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 10),
                    UiText(
                      category.name,
                      style: style,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
