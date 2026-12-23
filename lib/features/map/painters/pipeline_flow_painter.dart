import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/shaders/pipeline_shader_loader.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../state/digital_twin_state.dart';

class PipelineFlowPainter extends CustomPainter {
  PipelineFlowPainter({
    required this.state,
    required this.cameraOffsetMm,
    required this.zoom,
    required this.animationValue,
  });

  final DigitalTwinState state;
  final Offset cameraOffsetMm;
  final double zoom;
  final double animationValue;

  @override
  void paint(Canvas canvas, Size size) {
    final isCad = state.performanceMode == RenderPerformanceMode.engineeringCad;
    final bgColor = isCad ? const Color(0xFF0B1118) : const Color(0xFF070D14);

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = bgColor,
    );

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(zoom);
    canvas.translate(-cameraOffsetMm.dx, -cameraOffsetMm.dy);

    final visibleWorldRect = _computeVisibleWorldRect(size);

    _drawCoordinateGrid(canvas, visibleWorldRect, isCad);
    _drawJettyCoastline(canvas, isCad);

    if (state.visibleLayers.contains(MapLayerType.roads)) {
      _drawRoads(canvas, visibleWorldRect);
    }
    if (state.visibleLayers.contains(MapLayerType.heatmap) && !isCad) {
      _drawHeatmap(canvas, visibleWorldRect);
    }
    if (state.visibleLayers.contains(MapLayerType.pipelines)) {
      _drawPipelines(canvas, visibleWorldRect, isCad);
    }
    if (state.visibleLayers.contains(MapLayerType.tanks)) {
      _drawAssets(canvas, visibleWorldRect, isCad);
    }
    if (state.visibleLayers.contains(MapLayerType.movs)) {
      _drawMovs(canvas, visibleWorldRect);
    }
    if (state.visibleLayers.contains(MapLayerType.annotations)) {
      _drawConnectorsAndSheetBoxes(canvas, visibleWorldRect);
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

  void _drawCoordinateGrid(Canvas canvas, Rect worldRect, bool isCad) {
    const step = 100000.0; // 100 m grid
    final startX = (worldRect.left / step).floor() * step;
    final startY = (worldRect.top / step).floor() * step;

    final gridPaint = Paint()
      ..color = isCad
          ? const Color(0xFF1D2D3D)
          : const Color(0xFF122130)
      ..strokeWidth = 1.0 / zoom;

    for (var x = startX; x <= worldRect.right; x += step) {
      canvas.drawLine(
        Offset(x, worldRect.top),
        Offset(x, worldRect.bottom),
        gridPaint,
      );
    }
    for (var y = startY; y <= worldRect.bottom; y += step) {
      canvas.drawLine(
        Offset(worldRect.left, y),
        Offset(worldRect.right, y),
        gridPaint,
      );
    }
  }

  void _drawJettyCoastline(Canvas canvas, bool isCad) {
    final shorePath = Path()
      ..moveTo(2220000, -50000)
      ..quadraticBezierTo(2280000, 260000, 2320000, 480000)
      ..quadraticBezierTo(2340000, 610000, 2300000, 780000)
      ..lineTo(2700000, 780000)
      ..lineTo(2700000, -50000)
      ..close();

    canvas.drawPath(
      shorePath,
      Paint()
        ..color = isCad
            ? const Color(0xFF0E1D2B)
            : const Color(0xFF081A2C),
    );
    canvas.drawPath(
      shorePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 / zoom
        ..color = const Color(0xFF1F6E8C),
    );
  }

  void _drawRoads(Canvas canvas, Rect worldRect) {
    final roadPaint = Paint()
      ..color = const Color(0xFF283442)
      ..strokeWidth = 10.0 / zoom
      ..strokeCap = StrokeCap.square;

    final centerLinePaint = Paint()
      ..color = const Color(0xFF607489)
      ..strokeWidth = 1.2 / zoom;

    for (final road in ArunTopologyData.roads) {
      if (state.activeSheetId != null && road.sheetId != state.activeSheetId) {
        continue;
      }
      canvas.drawLine(road.startMm, road.endMm, roadPaint);
      canvas.drawLine(road.startMm, road.endMm, centerLinePaint);

      if (zoom > 0.0007) {
        _drawWorldLabel(
          canvas,
          road.label,
          Offset(road.startMm.dx, road.endMm.dy + 12000),
          color: const Color(0xFF8FA6BD),
          fontSize: 10,
        );
      }
    }
  }

  void _drawHeatmap(Canvas canvas, Rect worldRect) {
    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final telem = state.telemetry[pipe.id];
      final pressure = telem?.pressureBar ?? pipe.nominalPressureBar;
      final ratio = (pressure / 12.0).clamp(0.0, 1.0);
      final color = Color.lerp(
        const Color(0xFF00E5FF),
        const Color(0xFFFF5252),
        ratio,
      )!
          .withValues(alpha: 0.16);

      final path = _buildPath(pipe.pointsMm);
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

  void _drawPipelines(Canvas canvas, Rect worldRect, bool isCad) {
    final program = isCad ? null : PipelineShaderLoader.program;

    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final isSheetDimmed =
          state.activeSheetId != null && pipe.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == pipe.id ||
          state.highlightedPipelineIds.contains(pipe.id);

      final telem = state.telemetry[pipe.id];
      final flow = telem?.flowRateM3h ?? pipe.nominalFlowM3h;
      final isAlarm = telem?.isAlarm ?? false;
      final reversed = telem?.flowReversed ?? false;

      final baseColor = isAlarm
          ? const Color(0xFFFF4D4F)
          : pipe.lineTag.contains('HWC-2')
              ? const Color(0xFF38BDF8)
              : pipe.lineTag.contains('IC-')
                  ? const Color(0xFFF59E0B)
                  : const Color(0xFF22D3EE);

      final strokePx = (pipe.diameterInches >= 24 ? 4.5 : 3.0) +
          (isSelected ? 2.5 : 0.0);

      final path = _buildPath(pipe.pointsMm);

      // Outer glow in High Visual mode
      if (!isCad && !isSheetDimmed) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = (strokePx + 6.0) / zoom
            ..color = baseColor.withValues(alpha: isSelected ? 0.35 : 0.14),
        );
      }

      final pipePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = strokePx / zoom
        ..color = baseColor.withValues(alpha: isSheetDimmed ? 0.22 : 0.92);

      if (program != null && !isSheetDimmed && flow > 0.5) {
        final shader = program.fragmentShader();
        shader.setFloat(0, 800.0);
        shader.setFloat(1, 600.0);
        shader.setFloat(2, animationValue * 6.28318);
        shader.setFloat(3, (reversed ? -1.0 : 1.0) * (flow / 300.0));
        shader.setFloat(4, isAlarm ? 1.0 : 0.0);
        shader.setFloat(5, baseColor.r);
        shader.setFloat(6, baseColor.g);
        shader.setFloat(7, baseColor.b);
        shader.setFloat(8, 0.95);
        shader.setFloat(9, 1.0);
        shader.setFloat(10, 1.0);
        shader.setFloat(11, 1.0);
        shader.setFloat(12, 1.0);
        pipePaint.shader = shader;
      }

      canvas.drawPath(path, pipePaint);

      // Directional particle dots along polyline
      if (!isCad && !isSheetDimmed && flow > 0.5) {
        _drawFlowParticles(
          canvas,
          pipe.pointsMm,
          flow: flow,
          reversed: reversed,
          color: isAlarm ? const Color(0xFFFFD166) : Colors.white,
        );
      }

      // LOD label
      if (zoom > 0.00055 && !isSheetDimmed) {
        final mid = _polylineMidpoint(pipe.pointsMm);
        final lenText = state.distanceUnit.formatFromMm(pipe.lengthMm);
        _drawWorldLabel(
          canvas,
          '${pipe.lineTag} ($lenText)',
          mid + const Offset(0, -10000),
          color: isSelected ? Colors.white : const Color(0xFF9ED8E6),
          fontSize: isSelected ? 11 : 9.5,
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

    final speedFactor = (flow / 350.0).clamp(0.3, 2.5);
    final phaseShift =
        (animationValue * speedFactor) * (reversed ? -1.0 : 1.0);
    const particleCount = 6;

    final dotPaint = Paint()..color = color.withValues(alpha: 0.92);
    final radius = 3.2 / zoom;

    for (var i = 0; i < particleCount; i++) {
      var t = (i / particleCount + phaseShift) % 1.0;
      if (t < 0) t += 1.0;
      final pos = _pointAtPolylineFraction(points, totalLen, t);
      canvas.drawCircle(pos, radius, dotPaint);
    }
  }

  void _drawAssets(Canvas canvas, Rect worldRect, bool isCad) {
    for (final asset in ArunTopologyData.assets) {
      final isSheetDimmed =
          state.activeSheetId != null && asset.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == asset.id;
      final telem = state.telemetry[asset.id];
      final isAlarm = telem?.isAlarm ?? false;

      if (isAlarm && !isCad) {
        _drawAlarmPulse(canvas, asset.positionMm, asset.sizeMm.width * 0.7);
      }

      switch (asset.type) {
        case AssetType.tank:
          final radius = asset.sizeMm.width / 2;
          final level = (telem?.levelPercent ?? 42.0) / 100.0;
          canvas.drawCircle(
            asset.positionMm,
            radius,
            Paint()
              ..color = const Color(0xFF0F2436)
                  .withValues(alpha: isSheetDimmed ? 0.3 : 0.95),
          );
          // Fill level arc
          canvas.drawArc(
            Rect.fromCircle(center: asset.positionMm, radius: radius * 0.85),
            math.pi / 2 - math.pi * level,
            math.pi * 2 * level,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 5.0 / zoom
              ..color = isAlarm
                  ? const Color(0xFFFF5252)
                  : const Color(0xFF10B981),
          );
          canvas.drawCircle(
            asset.positionMm,
            radius,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (isSelected ? 3.5 : 2.0) / zoom
              ..color = isSelected
                  ? Colors.amberAccent
                  : const Color(0xFF38BDF8)
                      .withValues(alpha: isSheetDimmed ? 0.3 : 1.0),
          );
          break;

        case AssetType.pump:
        case AssetType.humpusPump:
          final r = 7000.0;
          final isRunning = (telem?.flowRateM3h ?? 0.0) > 1.0;
          canvas.save();
          canvas.translate(asset.positionMm.dx, asset.positionMm.dy);
          if (isRunning && !isCad) {
            canvas.rotate(animationValue * math.pi * 2);
          }
          canvas.drawCircle(
            Offset.zero,
            r,
            Paint()
              ..color = isAlarm
                  ? const Color(0xFF7F1D1D)
                  : const Color(0xFF113547),
          );
          canvas.drawLine(
            Offset(-r * 0.7, 0),
            Offset(r * 0.7, 0),
            Paint()
              ..color = isRunning ? const Color(0xFF34D399) : Colors.grey
              ..strokeWidth = 2.0 / zoom,
          );
          canvas.drawLine(
            Offset(0, -r * 0.7),
            Offset(0, r * 0.7),
            Paint()
              ..color = isRunning ? const Color(0xFF34D399) : Colors.grey
              ..strokeWidth = 2.0 / zoom,
          );
          canvas.restore();
          break;

        case AssetType.meteringSkid:
        case AssetType.berth:
          final rect = Rect.fromCenter(
            center: asset.positionMm,
            width: asset.sizeMm.width,
            height: asset.sizeMm.height,
          );
          canvas.drawRect(
            rect,
            Paint()
              ..color = asset.type == AssetType.berth
                  ? const Color(0xFF163A54)
                  : const Color(0xFF1E293B),
          );
          canvas.drawRect(
            rect,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = (isSelected ? 3.0 : 1.6) / zoom
              ..color = isSelected
                  ? Colors.amberAccent
                  : const Color(0xFF60A5FA),
          );
          break;

        case AssetType.testPoint:
        case AssetType.connector:
          canvas.drawCircle(
            asset.positionMm,
            5000,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8 / zoom
              ..color = const Color(0xFFFBBF24),
          );
          break;
      }

      if (zoom > 0.00035 || asset.type == AssetType.tank || asset.type == AssetType.berth) {
        _drawWorldLabel(
          canvas,
          asset.tag,
          asset.positionMm + Offset(0, asset.sizeMm.height / 2 + 10000),
          color: isSelected ? Colors.amberAccent : Colors.white,
          fontSize: asset.type == AssetType.tank ? 12 : 10,
        );
      }
    }
  }

  void _drawMovs(Canvas canvas, Rect worldRect) {
    for (final mov in state.movStates.values) {
      final isSheetDimmed =
          state.activeSheetId != null && mov.sheetId != state.activeSheetId;
      final isSelected = state.selectedHit?.id == mov.id;
      final color = mov.isOpen
          ? const Color(0xFF10B981)
          : const Color(0xFFEF4444);

      final r = 6500.0;
      canvas.drawCircle(
        mov.positionMm,
        r,
        Paint()
          ..color = const Color(0xFF0B141E)
              .withValues(alpha: isSheetDimmed ? 0.35 : 0.95),
      );
      canvas.drawCircle(
        mov.positionMm,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (isSelected ? 3.2 : 2.0) / zoom
          ..color = (isSelected ? Colors.amberAccent : color)
              .withValues(alpha: isSheetDimmed ? 0.35 : 1.0),
      );

      if (zoom > 0.00075 && !isSheetDimmed) {
        _drawWorldLabel(
          canvas,
          '${mov.tag} [${mov.isOpen ? "OPEN" : "CLOSED"}]',
          mov.positionMm + const Offset(0, -11000),
          color: color,
          fontSize: 9.5,
        );
      }
    }
  }

  void _drawConnectorsAndSheetBoxes(Canvas canvas, Rect worldRect) {
    for (final sheet in ArunTopologyData.sheets) {
      if (state.activeSheetId != null && sheet.sheetId != state.activeSheetId) {
        continue;
      }
      if (sheet.sheetId == 'BA-01') continue; // Overall sheet spans all
      canvas.drawRect(
        sheet.boundsMm,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0 / zoom
          ..color = const Color(0xFF2B4358).withValues(alpha: 0.45),
      );
      if (zoom > 0.00035) {
        _drawWorldLabel(
          canvas,
          sheet.drawingNumber,
          sheet.boundsMm.topLeft + const Offset(15000, 12000),
          color: const Color(0xFF6B8BAE),
          fontSize: 10,
        );
      }
    }

    if (zoom > 0.0007) {
      for (final conn in ArunTopologyData.connectors) {
        canvas.drawCircle(
          conn.positionMm,
          3500,
          Paint()..color = const Color(0xFFA78BFA),
        );
        _drawWorldLabel(
          canvas,
          conn.tag,
          conn.positionMm + const Offset(0, -9000),
          color: const Color(0xFFC4B5FD),
          fontSize: 9,
        );
      }
    }
  }

  void _drawAlarmPulse(Canvas canvas, Offset center, double baseRadius) {
    for (var i = 0; i < 3; i++) {
      final t = (animationValue + i / 3.0) % 1.0;
      final r = baseRadius * (0.7 + t * 1.1);
      final alpha = (1.0 - t) * 0.65;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2 / zoom
          ..color = const Color(0xFFFF4D4F).withValues(alpha: alpha),
      );
    }
  }

  void _drawWorldLabel(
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

  static Path _buildPath(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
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
        oldDelegate.state != state;
  }
}
