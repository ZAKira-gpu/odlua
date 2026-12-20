import 'package:flutter/widgets.dart';

/// YouTube-style chrome visibility shared by the tab screens' top bars and
/// the bottom navigation bar: hidden while scrolling down, shown on scroll up.
final ValueNotifier<bool> navBarsVisible = ValueNotifier<bool>(true);

/// Returns a scroll handler bound to [notifier] (defaults to [navBarsVisible]).
/// Use with a [NotificationListener<ScrollUpdateNotification>].
bool Function(ScrollUpdateNotification) navScrollHandler([
  ValueNotifier<bool>? notifier,
]) {
  final target = notifier ?? navBarsVisible;
  return (ScrollUpdateNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final delta = n.scrollDelta ?? 0;
    if (n.metrics.pixels <= 12) {
      target.value = true;
    } else if (delta > 6) {
      target.value = false;
    } else if (delta < -6) {
      target.value = true;
    }
    return false;
  };
}

/// Shared-notifier handler (home tab, explore tab).
bool handleNavScroll(ScrollUpdateNotification n) => navScrollHandler()(n);

/// Collapses [child] vertically (and fades it) when the notifier is false.
/// [fromTop] = true for top bars, false for bottom bars.
class HideOnScroll extends StatelessWidget {
  const HideOnScroll({
    super.key,
    required this.child,
    this.fromTop = true,
    this.notifier,
  });

  final Widget child;
  final bool fromTop;
  final ValueNotifier<bool>? notifier;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: notifier ?? navBarsVisible,
      child: child,
      builder: (context, visible, child) => ClipRect(
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
          heightFactor: visible ? 1.0 : 0.0,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: visible ? 1.0 : 0.0,
            child: child,
          ),
        ),
      ),
    );
  }
}
