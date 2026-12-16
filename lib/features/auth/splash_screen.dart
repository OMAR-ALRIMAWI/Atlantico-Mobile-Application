import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import 'opening_particles.g.dart';
import '../../core/localization.dart';

/// One short reveal after the native, color-only launch surface.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  bool preparing = false;
  late final ImageProvider openingLogo;
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  late final reveal = CurvedAnimation(
    parent: controller,
    curve: const Interval(.25, .85, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) context.go('/login');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (preparing) return;
    preparing = true;
    _startWhenVisible();
  }

  Future<void> _waitForNativeSurface() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await const MethodChannel(
        'com.atlantiko/startup',
      ).invokeMethod<void>('waitUntilVisible');
    } on MissingPluginException {
      // Widget tests and non-Android hosts have no native launch overlay.
    } on PlatformException catch (error) {
      if (mounted) debugPrint('Startup visibility handshake: ${error.code}');
    }
  }

  Future<void> _startWhenVisible() async {
    // Paint plain charcoal first. Preparing the resized image does not sample
    // pixels or block the first frame; it only prevents an invisible reveal.
    openingLogo = ResizeImage.resizeIfNeeded(
      (270 * MediaQuery.devicePixelRatioOf(context)).ceil(),
      null,
      const AssetImage('assets/branding/atlantiko.png'),
    );
    await Future.wait<void>([
      precacheImage(openingLogo, context),
      WidgetsBinding.instance.waitUntilFirstFrameRasterized,
      _waitForNativeSurface(),
    ]);
    if (mounted) controller.forward();
  }

  @override
  void dispose() {
    reveal.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const ValueKey('opening-screen'),
    backgroundColor: Tokens.white,
    body: Center(
      child: RepaintBoundary(
        child: SizedBox(
          width: 300,
          height: 150,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                key: const ValueKey('opening-particles'),
                size: const Size(300, 150),
                painter: _SandPainter(controller),
              ),
              FadeTransition(
                key: const ValueKey('opening-logo'),
                opacity: reveal,
                child: Image(
                  image: openingLogo,
                  width: 270,
                  semanticLabel: 'Atlantiko',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SandPainter extends CustomPainter {
  _SandPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static final orangeIndices = [
    for (var i = 0; i < openingParticles.length; i++)
      if (openingParticles[i].$2.r > openingParticles[i].$2.g) i,
  ];
  static final tealIndices = [
    for (var i = 0; i < openingParticles.length; i++)
      if (openingParticles[i].$2.r <= openingParticles[i].$2.g) i,
  ];
  final orangePoints = Float32List(orangeIndices.length * 2);
  final tealPoints = Float32List(tealIndices.length * 2);
  static final starts = List.generate(openingParticles.length, (i) {
    final random = math.Random(i * 17);
    return Offset(random.nextDouble(), random.nextDouble());
  });

  @override
  void paint(Canvas canvas, Size size) {
    final progress = animation.value;
    if (progress == 0 || progress >= .9) return;
    final gather = const Interval(
      0,
      .75,
      curve: Curves.easeOutCubic,
    ).transform(progress);
    final alpha =
        const Interval(0, .12).transform(progress) *
        (1 - const Interval(.5, .9).transform(progress));
    final logoRect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 270,
      height: 270 / openingLogoAspect,
    );
    final paint = Paint()
      ..strokeWidth = 2.4 + (1 - gather) * 1.2
      ..strokeCap = StrokeCap.round;
    void batch(List<int> indices, Float32List points, Color color) {
      for (var j = 0; j < indices.length; j++) {
        final i = indices[j];
        final target = openingParticles[i].$1;
        final start = starts[i];
        final startX = start.dx * size.width;
        final startY = start.dy * size.height;
        points[j * 2] =
            startX +
            (logoRect.left + target.dx * logoRect.width - startX) * gather;
        points[j * 2 + 1] =
            startY +
            (logoRect.top + target.dy * logoRect.height - startY) * gather;
      }
      paint.color = color.withValues(alpha: alpha);
      canvas.drawRawPoints(ui.PointMode.points, points, paint);
    }

    // Two draw calls instead of one per grain; reuse point buffers every frame.
    batch(orangeIndices, orangePoints, Tokens.orange);
    batch(tealIndices, tealPoints, Tokens.teal);
  }

  @override
  bool shouldRepaint(_SandPainter oldDelegate) =>
      oldDelegate.animation != animation;
}

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Welcome to Atlantiko')),
    body: PageBody(
      children: [
        const Brand(width: 180),
        const SizedBox(height: 32),
        UiText(
          'A neighborhood of possibilities.',
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 24),
        ...[
          (
            Icons.search,
            'Discover nearby',
            'Browse services and pre-loved finds in Kinshasa.',
          ),
          (
            Icons.handshake_outlined,
            'Connect with confidence',
            'Read reviews and agree the details in a conversation.',
          ),
          (
            Icons.camera_alt_outlined,
            'Make room for something new',
            'Share photos and publish your first listing.',
          ),
        ].map(
          (p) => ListTile(
            leading: Icon(p.$1, color: Tokens.primary),
            title: UiText(p.$2),
            subtitle: UiText(p.$3),
          ),
        ),
        const SizedBox(height: 30),
        FilledButton(
          onPressed: () => context.go('/register'),
          child: const UiText('Create an account'),
        ),
        TextButton(
          onPressed: () => context.go('/home'),
          child: const UiText('Explore Atlantiko'),
        ),
      ],
    ),
  );
}
