import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/shaders/pipeline_shader_loader.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../controllers/map_camera_controller.dart';
import '../state/digital_twin_state.dart';

/// Offscreen cache for static world-space layers (coastline, dikes, roads,
/// pipe shadows/casings/flanges, tank metallic shells) so 60 FPS ticks only
/// animate dynamic flow cores, particles, pumps, MOV states, and alarm rings.
class StaticLayerPictureCache {
  ui.Picture? _picture;
  Object? _cacheKey;

  ui.Picture getOrBuild({
    required Object key,
    required void Function(Canvas canvas) builder,
  }) {
    if (_picture != null && _cacheKey == key) {
      return _picture!;
    }
    _picture?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    builder(canvas);
    _picture = recorder.endRecording();
    _cacheKey = key;
    return _picture!;
  }

  void dispose() {
    _picture?.dispose();
    _picture = null;
    _cacheKey = null;
  }
}

class PipelineFlowPainter extends CustomPainter {
  PipelineFlowPainter({
    required this.state,
    required this.cameraOffsetMm,
    required this.zoom,
    required this.lodLevel,
    required this.animationValue,
    required this.staticCache,
  });

  final DigitalTwinState state;
  final Offset cameraOffsetMm;
  final double zoom;
  final MapLodLevel lodLevel;
  final double animationValue;
  final StaticLayerPictureCache staticCache;

  @override
  void paint(Canvas canvas, Size size) {
    final isCad = state.performanceMode == RenderPerformanceMode.engineeringCad;
    final clean = state.isCleanView;

    // 1. Warm alabaster / drafting paper background
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = (isCad || clean)
            ? DaylightThemeTokens.canvasBackground
            : DaylightThemeTokens.canvasPaperTint,
    );

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-cameraOffsetMm.dx, -cameraOffsetMm.dy);

    final visibleWorldRect = _computeVisibleWorldRect(size);

    // 2. Coordinate grid (hidden in Clean View for uncluttered presentation)
    if (!clean) {
      _drawCoordinateGrid(canvas, visibleWorldRect);
    }

    // 3. Cached static world layers
    final cacheKey = Object.hash(
      state.activeSheetId,
      isCad,
      clean,
      lodLevel,
      !clean && state.visibleLayers.contains(MapLayerType.roads),
      clean || state.visibleLayers.contains(MapLayerType.pipelines),
      clean || state.visibleLayers.contains(MapLayerType.tanks),
      !clean && state.visibleLayers.contains(MapLayerType.annotations),
    );
    final staticPicture = staticCache.getOrBuild(
      key: cacheKey,
      builder: (c) => _paintStaticWorld(c, isCad, clean),
    );
    canvas.drawPicture(staticPicture);

    // 4. Optional translucent pressure/thermal heatmap
    if (!clean && state.visibleLayers.contains(MapLayerType.heatmap) && !isCad) {
      _drawHeatmap(canvas);
    }

    // 5. Dynamic pipelines (always shown in Clean View with crisp line codes)
    if (clean || state.visibleLayers.contains(MapLayerType.pipelines)) {
      _drawDynamicPipelines(canvas, isCad, clean: clean);
    }

    // 6. Dynamic asset overlays (in Clean View: tanks F-8014/F-8015 + code only)
    if (clean || state.visibleLayers.contains(MapLayerType.tanks)) {
      _drawDynamicAssets(canvas, isCad, clean: clean);
    }

    // 7. MOV bow-tie actuator symbols & status labels (hidden in Clean View)
    if (!clean && state.visibleLayers.contains(MapLayerType.movs)) {
      _drawMovs(canvas);
    }

    // 8. Annotations & Sheet Connectors (hidden in Clean View)
    if (!clean && state.visibleLayers.contains(MapLayerType.annotations)) {
      _drawDynamicAnnotations(canvas);
    }

    canvas.restore();
  }

  Rect _computeVisibleWorldRect(Size size) {
    final halfW = (size.width / 2) / zoom;
    final halfH = (size.height / 2) / zoom;
    return Rect.fromCenter(
      center: cameraOffsetMm,
      width: halfW * 2,
      height: halfH * 2,
    );
  }

  void _drawCoordinateGrid(Canvas canvas, Rect worldRect) {
    const minorStep = 50000.0; // 50 m
    const majorStep = 200000.0; // 200 m

    final startX = (worldRect.left / minorStep).floor() * minorStep;
    final startY = (worldRect.top / minorStep).floor() * minorStep;

    final minorPaint = Paint()
      ..color = DaylightThemeTokens.gridMinor
      ..strokeWidth = 0.8 / zoom;
    final majorPaint = Paint()
      ..color = DaylightThemeTokens.gridMajor
      ..strokeWidth = 1.2 / zoom;

    if (lodLevel != MapLodLevel.far) {
      for (var x = startX; x <= worldRect.right; x += minorStep) {
        if ((x % majorStep).abs() < 1.0) continue;
        canvas.drawLine(
          Offset(x, worldRect.top),
          Offset(x, worldRect.bottom),
          minorPaint,
        );
      }
      for (var y = startY; y <= worldRect.bottom; y += minorStep) {
        if ((y % majorStep).abs() < 1.0) continue;
        canvas.drawLine(
          Offset(worldRect.left, y),
          Offset(worldRect.right, y),
          minorPaint,
        );
      }
    }

    final mStartX = (worldRect.left / majorStep).floor() * majorStep;
    final mStartY = (worldRect.top / majorStep).floor() * majorStep;
    for (var x = mStartX; x <= worldRect.right; x += majorStep) {
      canvas.drawLine(
        Offset(x, worldRect.top),
        Offset(x, worldRect.bottom),
        majorPaint,
      );
    }
    for (var y = mStartY; y <= worldRect.bottom; y += majorStep) {
      canvas.drawLine(
        Offset(worldRect.left, y),
        Offset(worldRect.right, y),
        majorPaint,
      );
    }
  }

  /// Paints static world geometry into the offscreen Picture cache.
  void _paintStaticWorld(Canvas canvas, bool isCad, bool clean) {
    if (!clean) {
      _drawJettyCoastline(canvas);

      if (state.visibleLayers.contains(MapLayerType.roads)) {
        _drawStaticRoads(canvas);
      }

      if (state.visibleLayers.contains(MapLayerType.tanks)) {
        _drawTankBundDike(canvas, isCad);
      }
    }

    if (clean || state.visibleLayers.contains(MapLayerType.pipelines)) {
      _drawStaticPipelineShells(canvas, isCad);
    }

    if (clean || state.visibleLayers.contains(MapLayerType.tanks)) {
      _drawStaticTankAndSkidBodies(canvas, isCad, clean: clean);
    }

    if (!clean && state.visibleLayers.contains(MapLayerType.annotations)) {
      _drawSheetBoxes(canvas);
    }
  }

  void _drawJettyCoastline(Canvas canvas) {
    final shorePath = Path()
      ..moveTo(2220000, -100000)
      ..quadraticBezierTo(2280000, 260000, 2320000, 480000)
      ..quadraticBezierTo(2340000, 610000, 2300000, 860000)
      ..lineTo(2750000, 860000)
      ..lineTo(2750000, -100000)
      ..close();

    canvas.drawPath(
      shorePath,
      Paint()..color = DaylightThemeTokens.seaFill,
    );
    canvas.drawPath(
      shorePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2800
        ..color = DaylightThemeTokens.seaStroke.withValues(alpha: 0.7),
    );
  }

  void _drawStaticRoads(Canvas canvas) {
    for (final road in ArunTopologyData.roads) {
      if (state.activeSheetId != null && road.sheetId != state.activeSheetId) {
        continue;
      }
      canvas.drawLine(
        road.startMm,
        road.endMm,
        Paint()
          ..color = DaylightThemeTokens.roadEdge
          ..strokeWidth = road.widthMm + 2200
          ..strokeCap = StrokeCap.butt,
      );
      canvas.drawLine(
        road.startMm,
        road.endMm,
        Paint()
          ..color = DaylightThemeTokens.roadFill
          ..strokeWidth = road.widthMm
          ..strokeCap = StrokeCap.butt,
      );
      final totalLen = (road.endMm - road.startMm).distance;
      final dir = (road.endMm - road.startMm) / math.max(totalLen, 1.0);
      final dashPaint = Paint()
        ..color = DaylightThemeTokens.roadCenter
        ..strokeWidth = 800;
      for (var d = 0.0; d < totalLen; d += 12000) {
        final p1 = road.startMm + dir * d;
        final p2 = road.startMm + dir * math.min(d + 6000, totalLen);
        canvas.drawLine(p1, p2, dashPaint);
      }
    }
  }

  void _drawTankBundDike(Canvas canvas, bool isCad) {
    if (state.activeSheetId != null &&
        state.activeSheetId != 'BA-04' &&
        state.activeSheetId != 'BA-01') {
      return;
    }
    final dikeRect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(650000, 68000, 800000, 148000),
      const Radius.circular(6000),
    );
    if (!isCad) {
      canvas.drawRRect(
        dikeRect.shift(const Offset(2600, 2600)),
        Paint()..color = DaylightThemeTokens.shadowSoft,
      );
    }
    canvas.drawRRect(
      dikeRect,
      Paint()..color = DaylightThemeTokens.dikeFill,
    );
    canvas.drawRRect(
      dikeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2200
        ..color = DaylightThemeTokens.dikeBorder,
    );
    canvas.drawRRect(
      dikeRect.deflate(3200),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 900
        ..color = Colors.white.withValues(alpha: 0.7),
    );
  }

  /// Multi-layer static pipe geometry: contact shadow -> outer sleeve/casing ->
  /// metallic body -> specular highlight, with rounded elbows & flange ticks.
  void _drawStaticPipelineShells(Canvas canvas, bool isCad) {
    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final isDimmed =
          state.activeSheetId != null && pipe.sheetId != state.activeSheetId;
      final roundedPath = _buildRoundedPolylinePath(pipe.pointsMm, 12000);
      final widthMm = _diameterToWorldWidth(pipe.diameterInches);
      final isCementLined = pipe.material.toLowerCase().contains('cement');
      final alpha = isDimmed ? 0.25 : 1.0;

      // Layer 1: Soft contact shadow offset southeast
      if (!isCad && !isDimmed) {
        canvas.save();
        canvas.translate(1400, 1800);
        canvas.drawPath(
          roundedPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = widthMm + 2200
            ..color = DaylightThemeTokens.shadowPipe,
        );
        canvas.restore();
      }

      // Layer 2: Crisp white outer casing/sleeve to separate crossing lines on light bg
      canvas.drawPath(
        roundedPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = widthMm + 2800
          ..color = Colors.white.withValues(alpha: isDimmed ? 0.35 : 0.96),
      );

      // Layer 3: Outer jacket / double-casing cue for cement-lined pipe
      if (isCementLined && !isDimmed) {
        canvas.drawPath(
          roundedPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = widthMm + 1200
            ..color = DaylightThemeTokens.pipeCement.withValues(alpha: 0.35),
        );
      }

      // Layer 4: Metallic pipe body
      canvas.drawPath(
        roundedPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = widthMm
          ..color = const Color(0xFF94A3B8).withValues(alpha: alpha),
      );

      // Layer 5: Specular highlight along center ridge
      if (!isCad && !isDimmed) {
        canvas.drawPath(
          roundedPath,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = widthMm * 0.42
            ..color = Colors.white.withValues(alpha: 0.55),
        );
      }

      // Flange / weld markers & support shoes at medium/near LOD
      if (lodLevel != MapLodLevel.far && !isDimmed) {
        _drawPipeFlangesAndSupports(canvas, pipe.pointsMm, widthMm);
      }
    }
  }

  void _drawPipeFlangesAndSupports(
    Canvas canvas,
    List<Offset> points,
    double widthMm,
  ) {
    final flangePaint = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 900;
    final supportPaint = Paint()
      ..color = const Color(0xFF64748B)
      ..strokeWidth = 1400;

    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final len = (b - a).distance;
      if (len < 15000) continue;
      final dir = (b - a) / len;
      final normal = Offset(-dir.dy, dir.dx);
      final flangeHalf = widthMm * 0.85;

      for (final dist in [9000.0, len - 9000.0]) {
        final c = a + dir * dist;
        canvas.drawLine(
          c - normal * flangeHalf,
          c + normal * flangeHalf,
          flangePaint,
        );
      }

      if (lodLevel == MapLodLevel.near) {
        for (var d = 45000.0; d < len - 25000.0; d += 45000.0) {
          final c = a + dir * d;
          canvas.drawLine(
            c - normal * (flangeHalf * 1.15),
            c + normal * (flangeHalf * 1.15),
            supportPaint,
          );
        }
      }
    }
  }

  void _drawStaticTankAndSkidBodies(
    Canvas canvas,
    bool isCad, {
    required bool clean,
  }) {
    for (final asset in ArunTopologyData.assets) {
      if (clean && asset.type != AssetType.tank) continue;
      final isDimmed =
          state.activeSheetId != null && asset.sheetId != state.activeSheetId;
      final alpha = isDimmed ? 0.3 : 1.0;

      if (asset.type == AssetType.tank) {
        final radius = asset.sizeMm.width / 2;
        final center = asset.positionMm;

        if (!isCad && !isDimmed) {
          canvas.drawCircle(
            center + const Offset(3200, 3800),
            radius,
            Paint()..color = DaylightThemeTokens.shadowSoft,
          );
        }

        final shellPaint = Paint()
          ..shader = ui.Gradient.radial(
            center - Offset(radius * 0.3, radius * 0.32),
            radius * 1.35,
            [
              DaylightThemeTokens.tankSteelLight.withValues(alpha: alpha),
              DaylightThemeTokens.tankSteelMid.withValues(alpha: alpha),
              DaylightThemeTokens.tankSteelDark.withValues(alpha: alpha),
            ],
            const [0.0, 0.58, 1.0],
          );
        canvas.drawCircle(center, radius, shellPaint);

        canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1700
            ..color = const Color(0xFF334155).withValues(alpha: alpha),
        );

        canvas.drawCircle(
          center,
          radius * 0.72,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 800
            ..color = const Color(0xFF64748B).withValues(alpha: alpha * 0.5),
        );
        canvas.drawCircle(
          center,
          radius * 0.16,
          Paint()
            ..color = const Color(0xFF94A3B8).withValues(alpha: alpha * 0.6),
        );

        if (lodLevel == MapLodLevel.near && !isDimmed) {
          canvas.drawCircle(
            center + Offset(radius * 0.42, -radius * 0.35),
            2400,
            Paint()
              ..color = const Color(0xFF475569)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 650,
          );
          final ladderTop = center + Offset(radius * 0.78, -radius * 0.28);
          final ladderBottom = center + Offset(radius * 0.78, radius * 0.28);
          final ladderPaint = Paint()
            ..color = const Color(0xFF475569)
            ..strokeWidth = 550;
          canvas.drawLine(ladderTop, ladderBottom, ladderPaint);
          canvas.drawLine(
            ladderTop + const Offset(1500, 0),
            ladderBottom + const Offset(1500, 0),
            ladderPaint,
          );
        }
      } else if (asset.type == AssetType.meteringSkid ||
          asset.type == AssetType.berth) {
        final rect = Rect.fromCenter(
          center: asset.positionMm,
          width: asset.sizeMm.width,
          height: asset.sizeMm.height,
        );
        if (!isCad && !isDimmed) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              rect.shift(const Offset(1800, 2200)),
              const Radius.circular(2200),
            ),
            Paint()..color = DaylightThemeTokens.shadowSoft,
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2200)),
          Paint()
            ..color = (asset.type == AssetType.berth
                    ? const Color(0xFFCCE7F5)
                    : const Color(0xFFE2E8F0))
                .withValues(alpha: alpha),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2200)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1400
            ..color = (asset.type == AssetType.berth
                    ? DaylightThemeTokens.seaStroke
                    : const Color(0xFF475569))
                .withValues(alpha: alpha),
        );
      } else if (asset.type == AssetType.pump ||
          asset.type == AssetType.humpusPump) {
        final baseRect = Rect.fromCenter(
          center: asset.positionMm,
          width: asset.sizeMm.width * 1.15,
          height: asset.sizeMm.height * 0.95,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(baseRect, const Radius.circular(1400)),
          Paint()..color = const Color(0xFFCBD5E1).withValues(alpha: alpha),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(baseRect, const Radius.circular(1400)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 900
            ..color = const Color(0xFF475569).withValues(alpha: alpha),
        );
      }
    }
  }

  void _drawSheetBoxes(Canvas canvas) {
    for (final sheet in ArunTopologyData.sheets) {
      if (state.activeSheetId != null && sheet.sheetId != state.activeSheetId) {
        continue;
      }
      if (sheet.sheetId == 'BA-01') continue;
      canvas.drawRect(
        sheet.boundsMm,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 900
          ..color = const Color(0xFF94A3B8).withValues(alpha: 0.42),
      );
    }
  }

  void _drawHeatmap(Canvas canvas) {
    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final telem = state.telemetry[pipe.id];
      final pressure = telem?.pressureBar ?? pipe.nominalPressureBar;
      final ratio = (pressure / 12.0).clamp(0.0, 1.0);
      final color = Color.lerp(
        DaylightThemeTokens.pipePrimary,
        DaylightThemeTokens.statusAlarm,
        ratio,
      )!
          .withValues(alpha: 0.14);

      final path = _buildRoundedPolylinePath(pipe.pointsMm, 12000);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 22.0 / zoom
          ..color = color,
      );
    }
  }

  void _drawDynamicPipelines(
    Canvas canvas,
    bool isCad, {
    required bool clean,
  }) {
    final program = (isCad || clean) ? null : PipelineShaderLoader.program;

    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final isDimmed =
          state.activeSheetId != null && pipe.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == pipe.id ||
          state.highlightedPipelineIds.contains(pipe.id);

      final telem = state.telemetry[pipe.id];
      final flow = telem?.flowRateM3h ?? pipe.nominalFlowM3h;
      final isAlarm = telem?.isAlarm ?? false;
      final reversed = telem?.flowReversed ?? false;

      final Color coreColor;
      if (isAlarm) {
        coreColor = DaylightThemeTokens.statusAlarm;
      } else if (flow < 0.5) {
        coreColor = DaylightThemeTokens.statusClosed;
      } else if (pipe.lineTag.contains('HWC-2')) {
        coreColor = DaylightThemeTokens.pipeActiveAlt;
      } else if (pipe.lineTag.contains('IC-')) {
        coreColor = DaylightThemeTokens.pipeSecondary;
      } else {
        coreColor = DaylightThemeTokens.pipePrimary;
      }

      final path = _buildRoundedPolylinePath(pipe.pointsMm, 12000);
      final widthMm = _diameterToWorldWidth(pipe.diameterInches);

      if (isSelected) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = widthMm + 6200
            ..color =
                DaylightThemeTokens.selectionAccent.withValues(alpha: 0.28),
        );
      }

      final corePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = widthMm * 0.58
        ..color = coreColor.withValues(alpha: isDimmed ? 0.22 : 0.94);

      if (program != null && !isDimmed && flow > 0.5) {
        final shader = program.fragmentShader();
        shader.setFloat(0, 800.0);
        shader.setFloat(1, 600.0);
        shader.setFloat(2, animationValue * 6.28318);
        shader.setFloat(3, (reversed ? -1.0 : 1.0) * (flow / 300.0));
        shader.setFloat(4, isAlarm ? 1.0 : 0.0);
        shader.setFloat(5, coreColor.r);
        shader.setFloat(6, coreColor.g);
        shader.setFloat(7, coreColor.b);
        shader.setFloat(8, 0.95);
        shader.setFloat(9, 1.0);
        shader.setFloat(10, 1.0);
        shader.setFloat(11, 1.0);
        shader.setFloat(12, 1.0);
        corePaint.shader = shader;
      }

      canvas.drawPath(path, corePaint);

      if (!clean && !isCad && !isDimmed && flow > 0.5) {
        _drawFlowParticles(
          canvas,
          pipe.pointsMm,
          flow: flow,
          reversed: reversed,
          color: Colors.white,
        );
      } else if (!clean && lodLevel != MapLodLevel.far && !isDimmed && flow > 0.5) {
        _drawStaticFlowArrow(canvas, pipe.pointsMm, coreColor, reversed);
      }

      if (!isDimmed && (clean || isSelected || lodLevel == MapLodLevel.near)) {
        final mid = _polylineMidpoint(pipe.pointsMm);
        final labelText = clean
            ? pipe.lineTag
            : '${pipe.lineTag} · ${state.distanceUnit.formatFromMm(pipe.lengthMm)}';
        _drawBadgeLabel(
          canvas,
          labelText,
          mid + Offset(0, -math.max(widthMm * 1.8, 12000.0)),
          textColor: DaylightThemeTokens.textPrimary,
          bgColor: Colors.white.withValues(alpha: 0.94),
          borderColor: isSelected
              ? DaylightThemeTokens.selectionAccent
              : DaylightThemeTokens.borderSubtle,
          fontSize: isSelected ? 10.5 : (clean ? 9.6 : 9.2),
        );
      }
    }
  }

  void _drawFlowParticles(
    Canvas canvas,
    List<Offset> points, {
    required double flow,
    required bool reversed,
    required Color color,
  }) {
    final totalLen = _polylineLength(points);
    if (totalLen < 1.0) return;

    final speedFactor = (flow / 350.0).clamp(0.3, 2.2);
    final phaseShift =
        (animationValue * speedFactor) * (reversed ? -1.0 : 1.0);
    const particleCount = 6;
    final radius = 2.6 / zoom;
    final dotPaint = Paint()..color = color.withValues(alpha: 0.95);

    for (var i = 0; i < particleCount; i++) {
      var t = (i / particleCount + phaseShift) % 1.0;
      if (t < 0) t += 1.0;
      final pos = _pointAtPolylineFraction(points, totalLen, t);
      canvas.drawCircle(pos, radius, dotPaint);
    }
  }

  void _drawStaticFlowArrow(
    Canvas canvas,
    List<Offset> points,
    Color color,
    bool reversed,
  ) {
    final total = _polylineLength(points);
    if (total < 20000) return;
    final mid = _pointAtPolylineFraction(points, total, 0.5);
    final ahead = _pointAtPolylineFraction(
      points,
      total,
      reversed ? 0.45 : 0.55,
    );
    final angle = math.atan2(ahead.dy - mid.dy, ahead.dx - mid.dx);
    const arrowSize = 6.0;
    canvas.save();
    canvas.translate(mid.dx, mid.dy);
    canvas.rotate(angle);
    final arrow = Path()
      ..moveTo(arrowSize / zoom, 0)
      ..lineTo(-arrowSize / zoom, -arrowSize * 0.6 / zoom)
      ..lineTo(-arrowSize / zoom, arrowSize * 0.6 / zoom)
      ..close();
    canvas.drawPath(arrow, Paint()..color = color);
    canvas.restore();
  }

  void _drawDynamicAssets(
    Canvas canvas,
    bool isCad, {
    required bool clean,
  }) {
    for (final asset in ArunTopologyData.assets) {
      if (clean && asset.type != AssetType.tank) continue;
      final isDimmed =
          state.activeSheetId != null && asset.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == asset.id;
      final telem = state.telemetry[asset.id];
      final isAlarm = !clean && (telem?.isAlarm ?? false);

      if (isAlarm && !isCad) {
        _drawAlarmPulse(canvas, asset.positionMm, asset.sizeMm.width * 0.72);
      }

      if (asset.type == AssetType.tank) {
        final radius = asset.sizeMm.width / 2;
        final level = (telem?.levelPercent ?? 42.0) / 100.0;

        if (!clean) {
          canvas.drawArc(
            Rect.fromCircle(center: asset.positionMm, radius: radius + 3400),
            -math.pi / 2,
            math.pi * 2 * level,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2400
              ..strokeCap = StrokeCap.round
              ..color = isAlarm
                  ? DaylightThemeTokens.statusAlarm
                  : DaylightThemeTokens.pipeActiveAlt,
          );
        }

        if (isSelected) {
          canvas.drawCircle(
            asset.positionMm,
            radius + 6200,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5 / zoom
              ..color = DaylightThemeTokens.selectionAccent,
          );
        }

        _drawBadgeLabel(
          canvas,
          clean
              ? asset.tag
              : '${asset.tag} · ${(level * 100).toStringAsFixed(0)}%',
          asset.positionMm + Offset(0, -radius - 11000),
          textColor: DaylightThemeTokens.textPrimary,
          bgColor: Colors.white.withValues(alpha: 0.96),
          borderColor: isAlarm
              ? DaylightThemeTokens.statusAlarm
              : isSelected
                  ? DaylightThemeTokens.selectionAccent
                  : DaylightThemeTokens.borderStrong,
          fontSize: 10.5,
        );
      } else if (asset.type == AssetType.pump ||
          asset.type == AssetType.humpusPump) {
        final isRunning = (telem?.flowRateM3h ?? 0.0) > 1.0;
        const r = 5600.0;
        final vibOffset = (!isCad && isRunning)
            ? Offset(math.sin(animationValue * 40) * 280, 0)
            : Offset.zero;
        canvas.save();
        canvas.translate(
          asset.positionMm.dx + vibOffset.dx,
          asset.positionMm.dy + vibOffset.dy,
        );
        if (isRunning && !isCad) {
          canvas.rotate(animationValue * math.pi * 2);
        }
        canvas.drawCircle(
          Offset.zero,
          r,
          Paint()
            ..color = isAlarm
                ? DaylightThemeTokens.statusAlarm
                : isRunning
                    ? DaylightThemeTokens.statusOpen
                    : const Color(0xFF94A3B8),
        );
        final impellerPaint = Paint()
          ..color = Colors.white
          ..strokeWidth = 1100;
        canvas.drawLine(
          const Offset(-r * 0.65, 0),
          const Offset(r * 0.65, 0),
          impellerPaint,
        );
        canvas.drawLine(
          const Offset(0, -r * 0.65),
          const Offset(0, r * 0.65),
          impellerPaint,
        );
        canvas.restore();

        if (!isDimmed && (lodLevel != MapLodLevel.far || isSelected)) {
          _drawBadgeLabel(
            canvas,
            asset.tag,
            asset.positionMm + Offset(0, asset.sizeMm.height * 0.8 + 4500),
            textColor: DaylightThemeTokens.textPrimary,
            bgColor: Colors.white.withValues(alpha: 0.9),
            borderColor: isSelected
                ? DaylightThemeTokens.selectionAccent
                : DaylightThemeTokens.borderSubtle,
            fontSize: 9.2,
          );
        }
      } else if (asset.type == AssetType.testPoint) {
        canvas.drawCircle(
          asset.positionMm,
          4400,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.fill,
        );
        canvas.drawCircle(
          asset.positionMm,
          4400,
          Paint()
            ..color = DaylightThemeTokens.statusClosed
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1600,
        );
        if (lodLevel == MapLodLevel.near || isSelected) {
          _drawBadgeLabel(
            canvas,
            asset.tag,
            asset.positionMm + const Offset(0, -10000),
            textColor: DaylightThemeTokens.textPrimary,
            bgColor: Colors.white.withValues(alpha: 0.92),
            borderColor: DaylightThemeTokens.statusClosed,
            fontSize: 8.8,
          );
        }
      } else if (asset.type == AssetType.berth ||
          asset.type == AssetType.meteringSkid) {
        if (isSelected) {
          final rect = Rect.fromCenter(
            center: asset.positionMm,
            width: asset.sizeMm.width + 6000,
            height: asset.sizeMm.height + 6000,
          );
          canvas.drawRect(
            rect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.5 / zoom
              ..color = DaylightThemeTokens.selectionAccent,
          );
        }
        _drawBadgeLabel(
          canvas,
          asset.tag,
          asset.positionMm + Offset(0, asset.sizeMm.height / 2 + 10000),
          textColor: DaylightThemeTokens.textPrimary,
          bgColor: Colors.white.withValues(alpha: 0.92),
          borderColor: asset.type == AssetType.berth
              ? DaylightThemeTokens.seaStroke
              : DaylightThemeTokens.borderStrong,
          fontSize: 9.8,
        );
      }
    }
  }

  /// Renders MOV valves as bow-tie + actuator stem symbols with clear open/closed color.
  void _drawMovs(Canvas canvas) {
    for (final mov in state.movStates.values) {
      final isDimmed =
          state.activeSheetId != null && mov.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == mov.id;
      final statusColor = mov.isOpen
          ? DaylightThemeTokens.statusOpen
          : DaylightThemeTokens.statusClosed;

      const s = 5400.0;
      final p = mov.positionMm;

      final bowTie = Path()
        ..moveTo(p.dx - s, p.dy - s * 0.65)
        ..lineTo(p.dx + s, p.dy + s * 0.65)
        ..lineTo(p.dx + s, p.dy - s * 0.65)
        ..lineTo(p.dx - s, p.dy + s * 0.65)
        ..close();

      if (isSelected) {
        canvas.drawCircle(
          p,
          s * 1.6,
          Paint()
            ..color =
                DaylightThemeTokens.selectionAccent.withValues(alpha: 0.22),
        );
      }

      canvas.drawPath(
        bowTie,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2600
          ..color = Colors.white,
      );
      canvas.drawPath(
        bowTie,
        Paint()..color = statusColor.withValues(alpha: isDimmed ? 0.3 : 0.95),
      );
      canvas.drawLine(
        p,
        Offset(p.dx, p.dy - s * 1.15),
        Paint()
          ..color = DaylightThemeTokens.textPrimary
              .withValues(alpha: isDimmed ? 0.3 : 1.0)
          ..strokeWidth = 1000,
      );
      canvas.drawCircle(
        Offset(p.dx, p.dy - s * 1.25),
        1900,
        Paint()..color = statusColor.withValues(alpha: isDimmed ? 0.3 : 1.0),
      );

      if (!isDimmed && (lodLevel != MapLodLevel.far || isSelected)) {
        _drawBadgeLabel(
          canvas,
          '${mov.tag} · ${mov.isOpen ? "OPEN" : "CLOSED"}',
          p + const Offset(0, -14500),
          textColor: statusColor,
          bgColor: Colors.white.withValues(alpha: 0.94),
          borderColor: statusColor.withValues(alpha: 0.65),
          fontSize: 8.8,
        );
      }
    }
  }

  void _drawDynamicAnnotations(Canvas canvas) {
    if (lodLevel != MapLodLevel.far) {
      for (final road in ArunTopologyData.roads) {
        if (state.activeSheetId != null && road.sheetId != state.activeSheetId) {
          continue;
        }
        _drawWorldText(
          canvas,
          road.label,
          Offset(road.startMm.dx, road.endMm.dy + 11000),
          color: DaylightThemeTokens.textSecondary,
          fontSize: 9.2,
        );
      }

      for (final sheet in ArunTopologyData.sheets) {
        if (state.activeSheetId != null && sheet.sheetId != state.activeSheetId) {
          continue;
        }
        if (sheet.sheetId == 'BA-01') continue;
        _drawWorldText(
          canvas,
          sheet.drawingNumber,
          sheet.boundsMm.topLeft + const Offset(48000, 14000),
          color: DaylightThemeTokens.textMuted,
          fontSize: 9.5,
        );
      }
    }

    if (lodLevel == MapLodLevel.near) {
      for (final conn in ArunTopologyData.connectors) {
        canvas.drawCircle(
          conn.positionMm,
          3600,
          Paint()..color = DaylightThemeTokens.connectorPurple,
        );
        _drawBadgeLabel(
          canvas,
          conn.tag,
          conn.positionMm + const Offset(0, -10000),
          textColor: DaylightThemeTokens.connectorPurple,
          bgColor: Colors.white.withValues(alpha: 0.92),
          borderColor:
              DaylightThemeTokens.connectorPurple.withValues(alpha: 0.5),
          fontSize: 8.6,
        );
      }
    }
  }

  void _drawAlarmPulse(Canvas canvas, Offset center, double baseRadius) {
    for (var i = 0; i < 3; i++) {
      final t = (animationValue + i / 3.0) % 1.0;
      final r = baseRadius * (0.7 + t * 1.1);
      final alpha = (1.0 - t) * 0.45;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 / zoom
          ..color = DaylightThemeTokens.statusAlarm.withValues(alpha: alpha),
      );
    }
  }

  void _drawBadgeLabel(
    Canvas canvas,
    String text,
    Offset worldPos, {
    required Color textColor,
    required Color bgColor,
    required Color borderColor,
    required double fontSize,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: textColor,
          fontSize: fontSize / zoom,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final padX = 5.0 / zoom;
    final padY = 2.2 / zoom;
    final rect = Rect.fromCenter(
      center: worldPos,
      width: painter.width + padX * 2,
      height: painter.height + padY * 2,
    );
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(3.5 / zoom));
    canvas.drawRRect(rrect, Paint()..color = bgColor);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8 / zoom
        ..color = borderColor,
    );
    painter.paint(
      canvas,
      Offset(worldPos.dx - painter.width / 2, worldPos.dy - painter.height / 2),
    );
  }

  void _drawWorldText(
    Canvas canvas,
    String text,
    Offset worldPos, {
    required Color color,
    required double fontSize,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize / zoom,
          fontWeight: FontWeight.w600,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(worldPos.dx - painter.width / 2, worldPos.dy - painter.height / 2),
    );
  }

  static Path _buildRoundedPolylinePath(List<Offset> points, double maxRadius) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    if (points.length == 2) {
      path.lineTo(points.last.dx, points.last.dy);
      return path;
    }

    for (var i = 1; i < points.length - 1; i++) {
      final prev = points[i - 1];
      final curr = points[i];
      final next = points[i + 1];
      final v1 = prev - curr;
      final v2 = next - curr;
      final l1 = v1.distance;
      final l2 = v2.distance;
      if (l1 < 1e-3 || l2 < 1e-3) {
        path.lineTo(curr.dx, curr.dy);
        continue;
      }
      final r = math.min(maxRadius, math.min(l1, l2) * 0.45);
      final pStart = curr + (v1 / l1) * r;
      final pEnd = curr + (v2 / l2) * r;
      path.lineTo(pStart.dx, pStart.dy);
      path.quadraticBezierTo(curr.dx, curr.dy, pEnd.dx, pEnd.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    return path;
  }

  static double _diameterToWorldWidth(double inches) {
    if (inches >= 42) return 9600;
    if (inches >= 24) return 7600;
    if (inches >= 20) return 6600;
    if (inches >= 16) return 5600;
    if (inches >= 12) return 4600;
    return 3200; // 4"
  }

  static Offset _polylineMidpoint(List<Offset> pts) {
    if (pts.length == 1) return pts.first;
    final total = _polylineLength(pts);
    return _pointAtPolylineFraction(pts, total, 0.5);
  }

  static double _polylineLength(List<Offset> pts) {
    var total = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      total += (pts[i + 1] - pts[i]).distance;
    }
    return total;
  }

  static Offset _pointAtPolylineFraction(
    List<Offset> pts,
    double totalLen,
    double fraction,
  ) {
    var target = totalLen * fraction;
    for (var i = 0; i < pts.length - 1; i++) {
      final segLen = (pts[i + 1] - pts[i]).distance;
      if (target <= segLen || i == pts.length - 2) {
        final localT = segLen < 1e-6 ? 0.0 : (target / segLen).clamp(0.0, 1.0);
        return ui.Offset.lerp(pts[i], pts[i + 1], localT)!;
      }
      target -= segLen;
    }
    return pts.last;
  }

  @override
  bool shouldRepaint(covariant PipelineFlowPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.cameraOffsetMm != cameraOffsetMm ||
        oldDelegate.zoom != zoom ||
        oldDelegate.lodLevel != lodLevel ||
        oldDelegate.state != state;
  }
}
