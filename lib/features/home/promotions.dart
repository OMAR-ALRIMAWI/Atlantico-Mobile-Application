import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/localization.dart';

class Promotion {
  const Promotion(
    this.title,
    this.subtitle,
    this.action,
    this.route,
    this.photo,
  );
  final String title, subtitle, action, route, photo;
}

abstract final class PromotionFixtures {
  static const banners = [
    Promotion(
      'Your next great find\nis closer than you think.',
      'Give good things a second chapter.',
      'Discover now',
      '/search',
      'assets/photos/chair.jpg',
    ),
    Promotion(
      'Local experts.\nA little less hassle.',
      'Find the right help in your neighborhood.',
      'Find a professional',
      '/categories',
      'assets/photos/mechanic.jpg',
    ),
    Promotion(
      'Make room\nfor something new.',
      'Turn your unused items into possibilities.',
      'Start selling',
      '/create',
      'assets/photos/headphones.jpg',
    ),
  ];
}

class PromotionalCarousel extends StatefulWidget {
  const PromotionalCarousel({super.key});
  @override
  State<PromotionalCarousel> createState() => _PromotionalCarouselState();
}

class _PromotionalCarouselState extends State<PromotionalCarousel> {
  int page = 0;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SizedBox(
        height: 178,
        child: PageView(
          onPageChanged: (i) => setState(() => page = i),
          children: PromotionFixtures.banners
              .map(
                (p) => ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(p.photo, fit: BoxFit.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Tokens.purpleDark,
                              Color(0xDD142D4E),
                              Color(0x44142D4E),
                            ],
                            stops: [0, .58, 1],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            UiText(
                              p.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Tokens.white,
                                fontSize: 21,
                                height: 1.12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 7),
                            UiText(
                              p.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Tokens.white,
                                fontSize: 11,
                              ),
                            ),
                            const Spacer(),
                            SizedBox(
                              height: 33,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: Size.zero,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 17,
                                  ),
                                ),
                                onPressed: () => context.push(p.route),
                                child: UiText(
                                  p.action,
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 9),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          PromotionFixtures.banners.length,
          (i) => AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: i == page ? 18 : 5,
            height: 5,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: i == page
                  ? Tokens.primary
                  : Theme.of(context).dividerColor,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    ],
  );
}
