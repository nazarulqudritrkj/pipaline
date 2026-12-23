import 'package:flutter/material.dart';

enum DeviceViewportClass {
  /// Phones (Android / iPhone portrait & small landscape)
  compact,

  /// Tablets / iPad
  medium,

  /// Desktop / MacBook / Ultrawide monitors
  expanded,
}

/// Centralized responsive breakpoints & safe panel sizing for all form factors.
class ResponsiveLayout {
  const ResponsiveLayout._(this.size, this.viewportClass);

  final Size size;
  final DeviceViewportClass viewportClass;

  static ResponsiveLayout of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return fromSize(size);
  }

  static ResponsiveLayout fromSize(Size size) {
    final w = size.width;
    if (w < 600) {
      return ResponsiveLayout._(size, DeviceViewportClass.compact);
    }
    if (w < 1024) {
      return ResponsiveLayout._(size, DeviceViewportClass.medium);
    }
    return ResponsiveLayout._(size, DeviceViewportClass.expanded);
  }

  bool get isCompact => viewportClass == DeviceViewportClass.compact;
  bool get isMedium => viewportClass == DeviceViewportClass.medium;
  bool get isExpanded => viewportClass == DeviceViewportClass.expanded;

  bool get showMinimap => !isCompact;

  Size get minimapSize =>
      isMedium ? const Size(164, 60) : const Size(216, 78);

  double get bottomBarClearance => isCompact ? 70.0 : 86.0;

  double get inspectorWidth =>
      isCompact ? (size.width - 24).clamp(260.0, 560.0) : (isMedium ? 330.0 : 340.0);

  double get reportDrawerWidth =>
      isCompact ? (size.width - 16).clamp(280.0, 580.0) : (isMedium ? 370.0 : 420.0);

  double get topDrawerMargin => isCompact ? 78.0 : 120.0;
}
