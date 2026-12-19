import 'package:flutter/widgets.dart';

/// YouTube-style chrome visibility shared by the home top bar and the
/// bottom navigation bar: hidden while scrolling down, shown on scroll up.
final ValueNotifier<bool> navBarsVisible = ValueNotifier<bool>(true);

/// Feed this from a [NotificationListener<ScrollUpdateNotification>].
bool handleNavScroll(ScrollUpdateNotification n) {
  if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
  final delta = n.scrollDelta ?? 0;
  if (n.metrics.pixels <= 12) {
    navBarsVisible.value = true;
  } else if (delta > 6) {
    navBarsVisible.value = false;
  } else if (delta < -6) {
    navBarsVisible.value = true;
  }
  return false;
}

/// Collapses [child] vertically (and slides it away) when [navBarsVisible]
/// is false. [fromTop] = true for top bars, false for bottom bars.
class HideOnScroll extends StatelessWidget {
  const HideOnScroll({super.key, required this.child, this.fromTop = true});

  final Widget child;
  final bool fromTop;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: navBarsVisible,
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
