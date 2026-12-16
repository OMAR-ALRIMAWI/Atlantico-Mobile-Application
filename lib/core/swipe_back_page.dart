import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Root-tab gestures yield to descendant horizontal scrollables and editors.
class MainSectionSwipe extends StatefulWidget {
  const MainSectionSwipe({
    super.key,
    required this.child,
    required this.onSwipe,
  });
  final Widget child;
  final ValueChanged<int> onSwipe;
  @override
  State<MainSectionSwipe> createState() => _MainSectionSwipeState();
}

class _MainSectionSwipeState extends State<MainSectionSwipe> {
  double distance = 0;
  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.translucent,
    gestures: {
      HorizontalDragGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
            () => HorizontalDragGestureRecognizer(
              supportedDevices: {
                PointerDeviceKind.touch,
                PointerDeviceKind.unknown,
              },
            ),
            (recognizer) => recognizer
              ..dragStartBehavior = DragStartBehavior.down
              ..gestureSettings = const DeviceGestureSettings(touchSlop: 24)
              ..onStart = (_) {
                distance = 0;
              }
              ..onUpdate = (details) {
                distance += details.delta.dx;
              }
              ..onEnd = (details) {
                if (MediaQuery.viewInsetsOf(context).bottom > 0) return;
                final velocity = details.velocity.pixelsPerSecond.dx;
                if (distance.abs() >= 65 ||
                    (distance.abs() >= 25 && velocity.abs() >= 600)) {
                  widget.onSwipe(distance < 0 ? 1 : -1);
                }
              },
          ),
    },
    child: widget.child,
  );
}

/// A normal Material page with a touch-only, bidirectional back gesture.
class SwipeBackPage<T> extends Page<T> {
  const SwipeBackPage({super.key, super.name, required this.child});

  final Widget child;

  @override
  Route<T> createRoute(BuildContext context) => _SwipeBackRoute<T>(this);
}

class _SwipeBackRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _SwipeBackRoute(SwipeBackPage<T> page) : super(settings: page);

  final _direction = ValueNotifier<int>(0);
  NavigatorState? _gestureNavigator;
  bool _finishing = false;

  @override
  bool get maintainState => true;

  @override
  Widget buildContent(BuildContext context) =>
      _EdgeSwipe(route: this, child: (settings as SwipeBackPage<T>).child);

  // The Cupertino edge recognizer would compete with the app's left edge.
  // Android keeps its system predictive-back route support.
  @override
  bool get popGestureEnabled =>
      navigator != null &&
      Theme.of(navigator!.context).platform != TargetPlatform.iOS &&
      !isFirst &&
      !willHandlePopInternally &&
      popDisposition == RoutePopDisposition.pop &&
      animation?.status == AnimationStatus.completed &&
      !_finishing;

  bool get canStartSwipe =>
      isCurrent &&
      navigator?.userGestureInProgress == false &&
      !isFirst &&
      !willHandlePopInternally &&
      popDisposition == RoutePopDisposition.pop &&
      animation?.status == AnimationStatus.completed &&
      !_finishing;

  void startSwipe(int direction) {
    if (!canStartSwipe) return;
    final nav = navigator!;
    _gestureNavigator = nav;
    _direction.value = direction;
    nav.didStartUserGesture();
  }

  void updateSwipe(double signedDistance) {
    if (_gestureNavigator == null || _finishing) return;
    controller!.value = (1 - signedDistance).clamp(.01, 1.0);
  }

  Future<void> finishSwipe({
    required bool cancelled,
    required double velocity,
    required double width,
  }) async {
    final nav = _gestureNavigator;
    if (nav == null || _finishing) return;
    _finishing = true;
    final animation = controller!;
    final progress = 1 - animation.value;
    final forwardFling = velocity >= 600 && progress * width >= 40;
    final crossedThreshold = progress >= .30 && velocity >= -350;
    try {
      if (!cancelled && (crossedThreshold || forwardFling) && isCurrent) {
        // maybePop honours PopScope and GoRouter's navigator page bookkeeping.
        await nav.maybePop<T>();
      }
      if (_gestureNavigator != nav) return;
      if (isActive) {
        await animation
            .animateTo(
              1,
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      } else if (animation.isAnimating) {
        await animation
            .animateBack(
              0,
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
            )
            .orCancel;
      }
    } on TickerCanceled {
      // The router can replace the page during an authentication redirect.
    } finally {
      if (_gestureNavigator == nav) {
        _gestureNavigator = null;
        _finishing = false;
        _direction.value = 0;
        if (nav.mounted) nav.didStopUserGesture();
      }
    }
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => ValueListenableBuilder<int>(
    valueListenable: _direction,
    child: child,
    builder: (context, direction, content) {
      if (direction == 0) {
        return super.buildTransitions(
          context,
          animation,
          secondaryAnimation,
          content!,
        );
      }
      return SlideTransition(
        key: const ValueKey('app-swipe-transition'),
        position: animation.drive(
          Tween(begin: Offset(direction.toDouble(), 0), end: Offset.zero),
        ),
        transformHitTests: false,
        child: content,
      );
    },
  );

  @override
  void dispose() {
    final nav = _gestureNavigator;
    _gestureNavigator = null;
    if (nav != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (nav.mounted) nav.didStopUserGesture();
      });
    }
    _direction.dispose();
    super.dispose();
  }
}

/// Keeps edge swipes out of galleries, horizontal controls and text editing.
class SwipeBackExclusion extends StatelessWidget {
  const SwipeBackExclusion({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final region = context.dependOnInheritedWidgetOfExactType<_SwipeRegion>();
    return region == null
        ? child
        : Listener(
            onPointerDown: (event) => region.exclude(event.pointer),
            child: child,
          );
  }
}

class _SwipeRegion extends InheritedWidget {
  const _SwipeRegion({required this.exclude, required super.child});

  final ValueChanged<int> exclude;

  @override
  bool updateShouldNotify(_SwipeRegion oldWidget) =>
      exclude != oldWidget.exclude;
}

class _EdgeSwipe extends StatefulWidget {
  const _EdgeSwipe({required this.route, required this.child});

  final _SwipeBackRoute<dynamic> route;
  final Widget child;

  @override
  State<_EdgeSwipe> createState() => _EdgeSwipeState();
}

class _EdgeSwipeState extends State<_EdgeSwipe> {
  final _excluded = <int>{};
  double _distance = 0;

  void _exclude(int pointer) {
    // Descendant listeners receive the down event before this recognizer.
    _excluded.add(pointer);
    scheduleMicrotask(() => _excluded.remove(pointer));
  }

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (kIsWeb ||
        (platform != TargetPlatform.android &&
            platform != TargetPlatform.iOS)) {
      return widget.child;
    }
    final systemEdges = MediaQuery.systemGestureInsetsOf(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          gestures: {
            _InwardDrag: GestureRecognizerFactoryWithHandlers<_InwardDrag>(
              _InwardDrag.new,
              (recognizer) {
                recognizer.directionFor = (event) {
                  if (keyboardOpen ||
                      _excluded.contains(event.pointer) ||
                      !widget.route.canStartSwipe) {
                    return 0;
                  }
                  final box = context.findRenderObject()! as RenderBox;
                  final x = box.globalToLocal(event.position).dx;
                  const edge = 32.0;
                  if (x >= systemEdges.left && x < systemEdges.left + edge) {
                    return 1;
                  }
                  final fromRight = width - x;
                  if (fromRight >= systemEdges.right &&
                      fromRight < systemEdges.right + edge) {
                    return -1;
                  }
                  return 0;
                };
                recognizer
                  ..onStart = (_) {
                    _distance = recognizer.startDistance();
                    widget.route.startSwipe(recognizer.direction);
                    widget.route.updateSwipe(_distance / width);
                  }
                  ..onUpdate = (details) {
                    _distance += details.delta.dx * recognizer.direction;
                    widget.route.updateSwipe(_distance / width);
                  }
                  ..onEnd = (details) {
                    unawaited(
                      widget.route.finishSwipe(
                        cancelled: recognizer.pointerCancelled,
                        velocity:
                            details.velocity.pixelsPerSecond.dx *
                            recognizer.direction,
                        width: width,
                      ),
                    );
                  }
                  ..onCancel = () => unawaited(
                    widget.route.finishSwipe(
                      cancelled: true,
                      velocity: 0,
                      width: width,
                    ),
                  );
              },
            ),
          },
          child: _SwipeRegion(exclude: _exclude, child: widget.child),
        );
      },
    );
  }
}

class _InwardDrag extends HorizontalDragGestureRecognizer {
  _InwardDrag()
    : super(
        supportedDevices: {PointerDeviceKind.touch, PointerDeviceKind.unknown},
      ) {
    onlyAcceptDragOnThreshold = true;
    gestureSettings = const DeviceGestureSettings(touchSlop: 10);
  }

  late int Function(PointerDownEvent) directionFor;
  int direction = 0;
  bool pointerCancelled = false;
  double initialDistance = 0;
  Offset? _origin;
  int? _pointer;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      event is PointerDownEvent &&
      _pointer == null &&
      directionFor(event) != 0 &&
      super.isPointerAllowed(event);

  @override
  void addAllowedPointer(PointerDownEvent event) {
    direction = directionFor(event);
    _origin = event.position;
    _pointer = event.pointer;
    initialDistance = 0;
    pointerCancelled = false;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerCancelEvent) pointerCancelled = true;
    final origin = _origin;
    if (origin != null && event is PointerMoveEvent) {
      final delta = event.position - origin;
      final inward = delta.dx * direction;
      if (inward < -8 || (delta.dy.abs() > 10 && delta.dy.abs() > inward)) {
        rejectGesture(event.pointer);
        return;
      }
      initialDistance = inward;
    }
    super.handleEvent(event);
  }

  double startDistance() {
    _origin = null;
    return initialDistance;
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _pointer = null;
    _origin = null;
  }
}
