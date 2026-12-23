import 'dart:math' as math;
import 'dart:ui';

import '../../../core/models/topology_models.dart';

enum HitTargetKind { pipeline, mov, asset }

class HitTestResult {
  const HitTestResult({
    required this.kind,
    required this.id,
    required this.tag,
    required this.distanceMm,
  });

  final HitTargetKind kind;
  final String id;
  final String tag;
  final double distanceMm;
}

/// Uniform-grid spatial index in CAD world coordinates (mm) for O(1) average
/// hit-testing and viewport culling across 9 drawing sheets (~2.222 km span).
class SpatialGridIndex {
  SpatialGridIndex({
    this.cellSizeMm = 100000.0,
  });

  final double cellSizeMm;
  final Map<int, List<PipelineSegment>> _pipelineCells = {};
  final Map<int, List<MovValve>> _movCells = {};
  final Map<int, List<IndustrialAsset>> _assetCells = {};

  void rebuild({
    required List<PipelineSegment> pipelines,
    required List<MovValve> movs,
    required List<IndustrialAsset> assets,
  }) {
    _pipelineCells.clear();
    _movCells.clear();
    _assetCells.clear();

    for (final pipe in pipelines) {
      if (pipe.pointsMm.isEmpty) continue;
      final bounds = _polylineBounds(pipe.pointsMm).inflate(20000);
      for (final key in _keysForRect(bounds)) {
        _pipelineCells.putIfAbsent(key, () => []).add(pipe);
      }
    }

    for (final mov in movs) {
      final bounds = Rect.fromCenter(
        center: mov.positionMm,
        width: 24000,
        height: 24000,
      );
      for (final key in _keysForRect(bounds)) {
        _movCells.putIfAbsent(key, () => []).add(mov);
      }
    }

    for (final asset in assets) {
      final bounds = Rect.fromCenter(
        center: asset.positionMm,
        width: math.max(asset.sizeMm.width, 30000),
        height: math.max(asset.sizeMm.height, 30000),
      );
      for (final key in _keysForRect(bounds)) {
        _assetCells.putIfAbsent(key, () => []).add(asset);
      }
    }
  }

  HitTestResult? hitTest(Offset worldMm, {required double toleranceMm}) {
    final key = _cellKey(
      (worldMm.dx / cellSizeMm).floor(),
      (worldMm.dy / cellSizeMm).floor(),
    );

    HitTestResult? best;

    // 1. Check MOVs first (highest interaction priority)
    for (final mov in _movCells[key] ?? const <MovValve>[]) {
      final d = (mov.positionMm - worldMm).distance;
      if (d <= toleranceMm && (best == null || d < best.distanceMm)) {
        best = HitTestResult(
          kind: HitTargetKind.mov,
          id: mov.id,
          tag: mov.tag,
          distanceMm: d,
        );
      }
    }
    if (best != null) return best;

    // 2. Check Industrial Assets (Tanks, Pumps, Skids, Berth, Test Points)
    for (final asset in _assetCells[key] ?? const <IndustrialAsset>[]) {
      final rect = Rect.fromCenter(
        center: asset.positionMm,
        width: math.max(asset.sizeMm.width, toleranceMm),
        height: math.max(asset.sizeMm.height, toleranceMm),
      );
      if (rect.contains(worldMm)) {
        final d = (asset.positionMm - worldMm).distance;
        if (best == null || d < best.distanceMm) {
          best = HitTestResult(
            kind: HitTargetKind.asset,
            id: asset.id,
            tag: asset.tag,
            distanceMm: d,
          );
        }
      }
    }
    if (best != null) return best;

    // 3. Check Pipeline polylines
    for (final pipe in _pipelineCells[key] ?? const <PipelineSegment>[]) {
      final d = _distanceToPolyline(worldMm, pipe.pointsMm);
      if (d <= toleranceMm && (best == null || d < best.distanceMm)) {
        best = HitTestResult(
          kind: HitTargetKind.pipeline,
          id: pipe.id,
          tag: pipe.lineTag,
          distanceMm: d,
        );
      }
    }

    return best;
  }

  Iterable<int> _keysForRect(Rect rect) sync* {
    final minX = (rect.left / cellSizeMm).floor();
    final maxX = (rect.right / cellSizeMm).floor();
    final minY = (rect.top / cellSizeMm).floor();
    final maxY = (rect.bottom / cellSizeMm).floor();
    for (var gx = minX; gx <= maxX; gx++) {
      for (var gy = minY; gy <= maxY; gy++) {
        yield _cellKey(gx, gy);
      }
    }
  }

  int _cellKey(int gx, int gy) => Object.hash(gx, gy);

  static Rect _polylineBounds(List<Offset> pts) {
    var minX = pts.first.dx;
    var maxX = pts.first.dx;
    var minY = pts.first.dy;
    var maxY = pts.first.dy;
    for (final p in pts) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  static double _distanceToPolyline(Offset p, List<Offset> pts) {
    if (pts.length < 2) return double.infinity;
    var minDist = double.infinity;
    for (var i = 0; i < pts.length - 1; i++) {
      final d = _distanceToSegment(p, pts[i], pts[i + 1]);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  static double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lenSq = ab.dx * ab.dx + ab.dy * ab.dy;
    if (lenSq < 1e-9) return (p - a).distance;
    final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / lenSq)
        .clamp(0.0, 1.0);
    final proj = Offset(a.dx + t * ab.dx, a.dy + t * ab.dy);
    return (p - proj).distance;
  }
}
