import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shaders/pipeline_shader_loader.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../painters/pipeline_flow_painter.dart';
import '../state/digital_twin_state.dart';

class MapCameraController {
  void Function(Offset targetMm, double targetZoom)? _flyToCallback;

  void attach(void Function(Offset targetMm, double targetZoom) cb) {
    _flyToCallback = cb;
  }

  void flyTo(Offset targetMm, double targetZoom) {
    _flyToCallback?.call(targetMm, targetZoom);
  }
}

class InteractiveMapCanvas extends ConsumerStatefulWidget {
  const InteractiveMapCanvas({
    super.key,
    required this.cameraController,
  });

  final MapCameraController cameraController;

  @override
  ConsumerState<InteractiveMapCanvas> createState() =>
      _InteractiveMapCanvasState();
}

class _InteractiveMapCanvasState extends ConsumerState<InteractiveMapCanvas>
    with TickerProviderStateMixin {
  late final AnimationController _flowController;
  late final AnimationController _flyController;

  Offset _cameraMm = const Offset(950000, 260000);
  double _zoom = 0.00048;

  Offset _flyStartMm = Offset.zero;
  Offset _flyEndMm = Offset.zero;
  double _flyStartZoom = 0.00048;
  double _flyEndZoom = 0.00048;

  Offset? _lastFocalPoint;
  double _baseZoom = 0.00048;

  @override
  void initState() {
    super.initState();
    PipelineShaderLoader.load();

    _flowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _flyController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..addListener(() {
        final t = Curves.easeInOutCubic.transform(_flyController.value);
        setState(() {
          _cameraMm = Offset.lerp(_flyStartMm, _flyEndMm, t)!;
          _zoom = _flyStartZoom + (_flyEndZoom - _flyStartZoom) * t;
        });
      });

    widget.cameraController.attach(_flyTo);
  }

  void _flyTo(Offset targetMm, double targetZoom) {
    _flyStartMm = _cameraMm;
    _flyEndMm = targetMm;
    _flyStartZoom = _zoom;
    _flyEndZoom = targetZoom.clamp(0.00018, 0.012);
    _flyController.forward(from: 0);
  }

  @override
  void dispose() {
    _flowController.dispose();
    _flyController.dispose();
    super.dispose();
  }

  Offset _screenToWorld(Offset localPos, Size viewport) {
    final dx = (localPos.dx - viewport.width / 2) / _zoom + _cameraMm.dx;
    final dy = (localPos.dy - viewport.height / 2) / _zoom + _cameraMm.dy;
    return Offset(dx, dy);
  }

  void _handleTap(TapUpDetails details, Size viewport) {
    final worldMm = _screenToWorld(details.localPosition, viewport);
    final controller = ref.read(digitalTwinProvider.notifier);
    final toleranceMm = 18.0 / _zoom;
    final hit = controller.spatialIndex.hitTest(worldMm, toleranceMm: toleranceMm);
    controller.selectHit(hit);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(digitalTwinProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);

        return Stack(
          children: [
            Listener(
              onPointerSignal: (signal) {
                if (signal is PointerScrollEvent) {
                  final factor = signal.scrollDelta.dy < 0 ? 1.14 : 0.88;
                  setState(() {
                    _zoom = (_zoom * factor).clamp(0.00018, 0.012);
                  });
                }
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleTap(details, viewport),
                onScaleStart: (details) {
                  _lastFocalPoint = details.localFocalPoint;
                  _baseZoom = _zoom;
                },
                onScaleUpdate: (details) {
                  if (_lastFocalPoint == null) return;
                  final delta = details.localFocalPoint - _lastFocalPoint!;
                  _lastFocalPoint = details.localFocalPoint;

                  setState(() {
                    _zoom = (_baseZoom * details.scale).clamp(0.00018, 0.012);
                    _cameraMm -= Offset(delta.dx / _zoom, delta.dy / _zoom);
                  });
                },
                child: AnimatedBuilder(
                  animation: _flowController,
                  builder: (context, _) {
                    return RepaintBoundary(
                      child: CustomPaint(
                        size: viewport,
                        painter: PipelineFlowPainter(
                          state: state,
                          cameraOffsetMm: _cameraMm,
                          zoom: _zoom,
                          animationValue: _flowController.value,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // Radar Minimap (bottom-right above simulation bar)
            Positioned(
              right: 16,
              bottom: 84,
              child: _RadarMinimap(
                cameraMm: _cameraMm,
                zoom: _zoom,
                viewport: viewport,
                onJump: (targetMm) => _flyTo(targetMm, math.max(_zoom, 0.0012)),
              ),
            ),
            // Scale & Calibration HUD badge
            Positioned(
              left: 16,
              bottom: 84,
              child: _ScaleBarHud(
                zoom: _zoom,
                state: state,
                cameraMm: _cameraMm,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RadarMinimap extends StatelessWidget {
  const _RadarMinimap({
    required this.cameraMm,
    required this.zoom,
    required this.viewport,
    required this.onJump,
  });

  final Offset cameraMm;
  final double zoom;
  final Size viewport;
  final void Function(Offset targetMm) onJump;

  static const Rect _worldSpan = Rect.fromLTWH(0, 0, 2550000, 720000);

  @override
  Widget build(BuildContext context) {
    const mapSize = Size(210, 76);

    return GestureDetector(
      onTapDown: (details) {
        final nx = (details.localPosition.dx / mapSize.width).clamp(0.0, 1.0);
        final ny = (details.localPosition.dy / mapSize.height).clamp(0.0, 1.0);
        onJump(
          Offset(
            _worldSpan.left + nx * _worldSpan.width,
            _worldSpan.top + ny * _worldSpan.height,
          ),
        );
      },
      child: Container(
        width: mapSize.width,
        height: mapSize.height,
        decoration: BoxDecoration(
          color: const Color(0xCC0A131E),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF1E3A5F)),
        ),
        child: CustomPaint(
          painter: _MinimapPainter(
            cameraMm: cameraMm,
            zoom: zoom,
            viewport: viewport,
            worldSpan: _worldSpan,
          ),
        ),
      ),
    );
  }
}

class _MinimapPainter extends CustomPainter {
  _MinimapPainter({
    required this.cameraMm,
    required this.zoom,
    required this.viewport,
    required this.worldSpan,
  });

  final Offset cameraMm;
  final double zoom;
  final Size viewport;
  final Rect worldSpan;

  @override
  void paint(Canvas canvas, Size size) {
    Offset toMini(Offset world) => Offset(
          ((world.dx - worldSpan.left) / worldSpan.width) * size.width,
          ((world.dy - worldSpan.top) / worldSpan.height) * size.height,
        );

    final pipePaint = Paint()
      ..color = const Color(0xFF22D3EE).withValues(alpha: 0.75)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;

    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final path = Path()..moveTo(toMini(pipe.pointsMm.first).dx, toMini(pipe.pointsMm.first).dy);
      for (var i = 1; i < pipe.pointsMm.length; i++) {
        final p = toMini(pipe.pointsMm[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, pipePaint);
    }

    final viewW = (viewport.width / zoom / worldSpan.width) * size.width;
    final viewH = (viewport.height / zoom / worldSpan.height) * size.height;
    final center = toMini(cameraMm);

    canvas.drawRect(
      Rect.fromCenter(center: center, width: viewW, height: viewH),
      Paint()
        ..color = Colors.amberAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter oldDelegate) =>
      oldDelegate.cameraMm != cameraMm || oldDelegate.zoom != zoom;
}

class _ScaleBarHud extends StatelessWidget {
  const _ScaleBarHud({
    required this.zoom,
    required this.state,
    required this.cameraMm,
  });

  final double zoom;
  final DigitalTwinState state;
  final Offset cameraMm;

  @override
  Widget build(BuildContext context) {
    const barPx = 90.0;
    final barMm = barPx / zoom;
    final geo = ArunTopologyData.geoCalibration.cadMmToLatLng(cameraMm);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC0A131E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF1E3A5F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(width: barPx, height: 3, color: const Color(0xFF38BDF8)),
              const SizedBox(width: 8),
              Text(
                state.distanceUnit.formatFromMm(barMm),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'WGS84: ${geo.lat.toStringAsFixed(4)}, ${geo.lng.toStringAsFixed(4)} [${geo.status}]',
            style: const TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 10,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
