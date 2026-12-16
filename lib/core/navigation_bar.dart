import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'localization.dart';
import 'theme.dart';

const mainSectionPaths = [
  '/home',
  '/messages',
  '/create',
  '/my-ads',
  '/profile',
];

class FloatingMarketNavigation extends StatelessWidget {
  const FloatingMarketNavigation({super.key, required this.path});
  final String path;
  @override
  Widget build(BuildContext context) {
    final destinations = [
      ('/home', context.tr('Home'), Icons.home_rounded),
      ('/messages', context.tr('Chat'), Icons.chat_bubble_rounded),
      ('/create', context.tr('Sell'), Icons.camera_alt_rounded),
      ('/my-ads', context.tr('My Listings'), Icons.grid_view_rounded),
      ('/profile', context.tr('Account'), Icons.person_rounded),
    ];
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          var labelHeight = 0.0;
          final itemWidth = ((constraints.maxWidth - 10) / destinations.length)
              .clamp(1.0, double.infinity);
          for (final destination in destinations) {
            final painter = TextPainter(
              text: TextSpan(
                text: destination.$2,
                style: DefaultTextStyle.of(
                  context,
                ).style.copyWith(fontSize: 9, fontWeight: FontWeight.w800),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout(maxWidth: itemWidth);
            if (painter.height > labelHeight) labelHeight = painter.height;
            painter.dispose();
          }
          final requiredHeight = 52 + labelHeight + 8;
          return Container(
            height: requiredHeight > 76 ? requiredHeight.ceilToDouble() : 76,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(25),
              border: Border.all(color: Theme.of(context).dividerColor),
              boxShadow: [
                BoxShadow(
                  color: Tokens.ink.withValues(alpha: .12),
                  blurRadius: 20,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: destinations.asMap().entries.map((entry) {
                final i = entry.key;
                final d = entry.value;
                final active =
                    path == d.$1 || (i == 0 && path.startsWith('/categories/'));
                return Expanded(
                  child: Semantics(
                    selected: active,
                    button: true,
                    label: d.$2,
                    child: InkWell(
                      key: ValueKey('nav-$i'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        if (active) return;
                        ScaffoldMessenger.of(context).hideCurrentSnackBar();
                        context.go(d.$1);
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (i == 2)
                            Transform.translate(
                              offset: const Offset(0, -8),
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Tokens.primary,
                                  border: Border.all(
                                    color: Theme.of(
                                      context,
                                    ).scaffoldBackgroundColor,
                                    width: 4,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Tokens.primary.withValues(
                                        alpha: .25,
                                      ),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                child: Icon(d.$3, color: Tokens.ink, size: 25),
                              ),
                            )
                          else
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: active
                                    ? Tokens.primary.withValues(alpha: .09)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                d.$3,
                                size: 23,
                                color: active
                                    ? Tokens.primary
                                    : Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          Transform.translate(
                            offset: Offset(0, i == 2 ? -6 : 0),
                            child: Text(
                              d.$2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: active
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                                color: active || i == 2
                                    ? Tokens.primary
                                    : Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }
}
