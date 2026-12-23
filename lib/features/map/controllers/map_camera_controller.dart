import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Semantic Level-of-Detail (LOD) bands based on camera zoom (px per mm).
enum MapLodLevel {
  /// Far overview: clean polylines + primary nodes only.
  far,

  /// Medium operational view: flow arrows + MOV / tank tags.
  medium,

  /// Close engineering inspection: specs, diameter/material, flanges, ladders.
  near,
}

/// Manages camera position (world mm), zoom (px/mm), bounds clamping,
/// cursor-anchored zooming, and LOD threshold evaluation.
class MapCameraController extends ChangeNotifier {
  MapCameraController({
    Offset initialCenterMm = const Offset(950000, 260000),
    double initialZoom = 0.00048,
  })  : _centerMm = initialCenterMm,
        _zoom = initialZoom.clamp(minZoom, maxZoom);

  static const double minZoom = 0.00018;
  static const double maxZoom = 0.012;

  /// Reference "100%" baseline zoom showing the full Arun layout comfortably.
  static const double fitReferenceZoom = 0.00048;

  /// Close 1:1 CAD inspection preset zoom.
  static const double cadOneToOneZoom = 0.0032;

  /// Allowed world panning bounds (in mm) with generous margin around BA-01..BA-09.
  static const Rect worldBoundsMm = Rect.fromLTRB(
    -250000,
    -250000,
    2750000,
    950000,
  );

  Offset _centerMm;
  double _zoom;
  void Function(Offset targetMm, double targetZoom)? _flyToCallback;

  Offset get centerMm => _centerMm;
  double get zoom => _zoom;

  /// Normalized zoom percentage relative to the Fit-to-View baseline.
  int get zoomPercent => ((_zoom / fitReferenceZoom) * 100).round();

  MapLodLevel get lodLevel {
    if (_zoom < 0.00060) return MapLodLevel.far;
    if (_zoom < 0.00145) return MapLodLevel.medium;
    return MapLodLevel.near;
  }

  void attachFlyTo(void Function(Offset targetMm, double targetZoom) cb) {
    _flyToCallback = cb;
  }

  void flyTo(Offset targetMm, double targetZoom) {
    final clampedTarget = _clampCenter(targetMm);
    final clampedZoom = targetZoom.clamp(minZoom, maxZoom);
    if (_flyToCallback != null) {
      _flyToCallback!(clampedTarget, clampedZoom);
    } else {
      setCameraImmediate(clampedTarget, clampedZoom);
    }
  }

  void setCameraImmediate(Offset newCenterMm, double newZoom) {
    final nextCenter = _clampCenter(newCenterMm);
    final nextZoom = newZoom.clamp(minZoom, maxZoom);
    if (nextCenter == _centerMm && nextZoom == _zoom) return;
    _centerMm = nextCenter;
    _zoom = nextZoom;
    notifyListeners();
  }

  void panByScreenDelta(Offset screenDelta) {
    final worldDelta = Offset(screenDelta.dx / _zoom, screenDelta.dy / _zoom);
    setCameraImmediate(_centerMm - worldDelta, _zoom);
  }

  /// Zooms smoothly while keeping the world point under [anchorScreenPos] fixed.
  void zoomAtScreenPoint({
    required double factor,
    required Offset anchorScreenPos,
    required Size viewport,
  }) {
    final nextZoom = (_zoom * factor).clamp(minZoom, maxZoom);
    if ((nextZoom - _zoom).abs() < 1e-9) return;

    final worldBefore = screenToWorld(anchorScreenPos, viewport);
    final halfW = viewport.width / 2;
    final halfH = viewport.height / 2;
    final nextCenter = Offset(
      worldBefore.dx - (anchorScreenPos.dx - halfW) / nextZoom,
      worldBefore.dy - (anchorScreenPos.dy - halfH) / nextZoom,
    );
    setCameraImmediate(nextCenter, nextZoom);
  }

  void zoomIn(Size viewport) {
    zoomAtScreenPoint(
      factor: 1.25,
      anchorScreenPos: Offset(viewport.width / 2, viewport.height / 2),
      viewport: viewport,
    );
  }

  void zoomOut(Size viewport) {
    zoomAtScreenPoint(
      factor: 0.80,
      anchorScreenPos: Offset(viewport.width / 2, viewport.height / 2),
      viewport: viewport,
    );
  }

  void fitToView() {
    flyTo(const Offset(1160000, 290000), fitReferenceZoom);
  }

  void setCadScale() {
    flyTo(_centerMm, cadOneToOneZoom);
  }

  Offset screenToWorld(Offset localPos, Size viewport) {
    final dx = (localPos.dx - viewport.width / 2) / _zoom + _centerMm.dx;
    final dy = (localPos.dy - viewport.height / 2) / _zoom + _centerMm.dy;
    return Offset(dx, dy);
  }

  static Offset _clampCenter(Offset c) {
    return Offset(
      c.dx.clamp(worldBoundsMm.left, worldBoundsMm.right),
      c.dy.clamp(worldBoundsMm.top, worldBoundsMm.bottom),
    );
  }
}
