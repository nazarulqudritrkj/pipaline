import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/shaders/pipeline_shader_loader.dart';
import '../../../core/theme/daylight_theme.dart';
import '../../../core/theme/responsive_layout.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../controllers/map_camera_controller.dart';
import '../painters/pipeline_flow_painter.dart';
import '../state/digital_twin_state.dart';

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
  final StaticLayerPictureCache _staticCache = StaticLayerPictureCache();
  final FocusNode _focusNode = FocusNode();

  Offset _flyStartMm = Offset.zero;
  Offset _flyEndMm = Offset.zero;
  double _flyStartZoom = MapCameraController.fitReferenceZoom;
  double _flyEndZoom = MapCameraController.fitReferenceZoom;

  Offset? _lastFocalPoint;
  double _baseZoom = MapCameraController.fitReferenceZoom;
  Size _lastViewport = const Size(1280, 720);
  Offset? _lastDoubleTapPos;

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
      duration: const Duration(milliseconds: 520),
    )..addListener(() {
        final t = Curves.easeInOutCubic.transform(_flyController.value);
        widget.cameraController.setCameraImmediate(
          Offset.lerp(_flyStartMm, _flyEndMm, t)!,
          _flyStartZoom + (_flyEndZoom - _flyStartZoom) * t,
        );
      });

    widget.cameraController.attachFlyTo(_flyTo);
    widget.cameraController.addListener(_onCameraChanged);
  }

  void _onCameraChanged() {
    if (mounted) setState(() {});
  }

  void _flyTo(Offset targetMm, double targetZoom) {
    _flyStartMm = widget.cameraController.centerMm;
    _flyEndMm = targetMm;
    _flyStartZoom = widget.cameraController.zoom;
    _flyEndZoom = targetZoom;
    _flyController.forward(from: 0);
  }

  @override
  void dispose() {
    widget.cameraController.removeListener(_onCameraChanged);
    _flowController.dispose();
    _flyController.dispose();
    _staticCache.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _handleTap(TapUpDetails details, Size viewport) {
    _focusNode.requestFocus();
    final worldMm = widget.cameraController.screenToWorld(
      details.localPosition,
      viewport,
    );
    final controller = ref.read(digitalTwinProvider.notifier);
    final toleranceMm = 20.0 / widget.cameraController.zoom;
    final hit = controller.spatialIndex.hitTest(worldMm, toleranceMm: toleranceMm);
    controller.selectHit(hit);
  }

  void _handleDoubleTap(Size viewport) {
    final anchor = _lastDoubleTapPos ??
        Offset(viewport.width / 2, viewport.height / 2);
    final targetWorld = widget.cameraController.screenToWorld(anchor, viewport);
    final nextZoom = (widget.cameraController.zoom * 1.8)
        .clamp(MapCameraController.minZoom, MapCameraController.maxZoom);
    _flyTo(targetWorld, nextZoom);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.add) {
      widget.cameraController.zoomIn(_lastViewport);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      widget.cameraController.zoomOut(_lastViewport);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0 ||
        key == LogicalKeyboardKey.numpad0 ||
        key == LogicalKeyboardKey.keyR) {
      widget.cameraController.fitToView();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      ref.read(digitalTwinProvider.notifier).selectHit(null);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(digitalTwinProvider);
    final cam = widget.cameraController;
    final layout = ResponsiveLayout.of(context);
    final bottomOffset = state.isCleanView ? 16.0 : layout.bottomBarClearance;

    return Focus(
      focusNode: _focusNode,
      autofocus: false,
      onKeyEvent: _handleKeyEvent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Size(constraints.maxWidth, constraints.maxHeight);
          _lastViewport = viewport;

          return Stack(
            children: [
              Listener(
                onPointerSignal: (signal) {
                  if (signal is PointerScrollEvent) {
                    final factor = signal.scrollDelta.dy < 0 ? 1.15 : 0.87;
                    cam.zoomAtScreenPoint(
                      factor: factor,
                      anchorScreenPos: signal.localPosition,
                      viewport: viewport,
                    );
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) => _handleTap(details, viewport),
                  onDoubleTapDown: (d) => _lastDoubleTapPos = d.localPosition,
                  onDoubleTap: () => _handleDoubleTap(viewport),
                  onScaleStart: (details) {
                    _lastFocalPoint = details.localFocalPoint;
                    _baseZoom = cam.zoom;
                  },
                  onScaleUpdate: (details) {
                    if (_lastFocalPoint == null) return;
                    final delta = details.localFocalPoint - _lastFocalPoint!;
                    _lastFocalPoint = details.localFocalPoint;

                    if ((details.scale - 1.0).abs() > 0.01) {
                      final nextZoom = (_baseZoom * details.scale).clamp(
                        MapCameraController.minZoom,
                        MapCameraController.maxZoom,
                      );
                      final factor = nextZoom / cam.zoom;
                      cam.zoomAtScreenPoint(
                        factor: factor,
                        anchorScreenPos: details.localFocalPoint,
                        viewport: viewport,
                      );
                    }
                    cam.panByScreenDelta(delta);
                  },
                  child: AnimatedBuilder(
                    animation: _flowController,
                    builder: (context, _) {
                      return RepaintBoundary(
                        child: CustomPaint(
                          size: viewport,
                          painter: PipelineFlowPainter(
                            state: state,
                            cameraOffsetMm: cam.centerMm,
                            zoom: cam.zoom,
                            lodLevel: cam.lodLevel,
                            animationValue: _flowController.value,
                            staticCache: _staticCache,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              // Scale Bar & Calibrated WGS84 readout (hidden in Clean View)
              if (!state.isCleanView)
                Positioned(
                  left: layout.isCompact ? 10 : 16,
                  bottom: bottomOffset,
                  child: _ScaleBarHud(
                    zoom: cam.zoom,
                    lodLevel: cam.lodLevel,
                    state: state,
                    cameraMm: cam.centerMm,
                    compact: layout.isCompact,
                  ),
                ),
              // Draggable Radar Minimap (hidden on phones & in Clean View)
              if (!state.isCleanView && layout.showMinimap)
                Positioned(
                  right: 78,
                  bottom: bottomOffset,
                  child: _RadarMinimap(
                    cameraMm: cam.centerMm,
                    zoom: cam.zoom,
                    viewport: viewport,
                    mapSize: layout.minimapSize,
                    onPanToWorld: (targetMm) =>
                        cam.setCameraImmediate(targetMm, cam.zoom),
                  ),
                ),
              // Floating Zoom Cluster (always accessible on every device)
              Positioned(
                right: layout.isCompact ? 10 : 16,
                bottom: bottomOffset,
                child: _FloatingZoomCluster(
                  zoomPercent: cam.zoomPercent,
                  compact: layout.isCompact,
                  onZoomIn: () => cam.zoomIn(viewport),
                  onZoomOut: () => cam.zoomOut(viewport),
                  onFitToView: cam.fitToView,
                  onCadScale: cam.setCadScale,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FloatingZoomCluster extends StatelessWidget {
  const _FloatingZoomCluster({
    required this.zoomPercent,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onFitToView,
    required this.onCadScale,
    this.compact = false,
  });

  final int zoomPercent;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onFitToView;
  final VoidCallback onCadScale;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final width = compact ? 42.0 : 50.0;
    final btnHeight = compact ? 32.0 : 36.0;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: DaylightThemeTokens.surfaceHud,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DaylightThemeTokens.borderSubtle),
        boxShadow: DaylightThemeTokens.hudShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomButton(
            icon: Icons.add,
            tooltip: 'Zoom In (+)',
            width: width,
            height: btnHeight,
            onPressed: onZoomIn,
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Tooltip(
              message: 'Current Zoom Level',
              child: Text(
                '$zoomPercent%',
                style: TextStyle(
                  color: DaylightThemeTokens.textPrimary,
                  fontSize: compact ? 9.5 : 10.5,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          _ZoomButton(
            icon: Icons.remove,
            tooltip: 'Zoom Out (-)',
            width: width,
            height: btnHeight,
            onPressed: onZoomOut,
          ),
          const Divider(height: 1),
          _ZoomButton(
            icon: Icons.fit_screen,
            tooltip: 'Fit to View (0 / R)',
            width: width,
            height: btnHeight,
            onPressed: onFitToView,
          ),
          if (!compact) ...[
            const Divider(height: 1),
            _ZoomButton(
              icon: Icons.straighten,
              tooltip: '1:1 CAD Inspection Scale',
              width: width,
              height: btnHeight,
              onPressed: onCadScale,
            ),
          ],
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.width = 50,
    this.height = 36,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: width,
          height: height,
          child: Icon(
            icon,
            size: 18,
            color: DaylightThemeTokens.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _RadarMinimap extends StatelessWidget {
  const _RadarMinimap({
    required this.cameraMm,
    required this.zoom,
    required this.viewport,
    required this.onPanToWorld,
    this.mapSize = const Size(216, 78),
  });

  final Offset cameraMm;
  final double zoom;
  final Size viewport;
  final void Function(Offset targetMm) onPanToWorld;
  final Size mapSize;

  static const Rect _worldSpan = Rect.fromLTWH(0, 0, 2550000, 720000);

  Offset _miniToWorld(Offset localPos) {
    final nx = (localPos.dx / mapSize.width).clamp(0.0, 1.0);
    final ny = (localPos.dy / mapSize.height).clamp(0.0, 1.0);
    return Offset(
      _worldSpan.left + nx * _worldSpan.width,
      _worldSpan.top + ny * _worldSpan.height,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Click or drag to pan viewport',
      child: GestureDetector(
        onTapDown: (d) => onPanToWorld(_miniToWorld(d.localPosition)),
        onPanUpdate: (d) => onPanToWorld(_miniToWorld(d.localPosition)),
        child: Container(
          width: mapSize.width,
          height: mapSize.height,
          decoration: BoxDecoration(
            color: DaylightThemeTokens.surfaceHud,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: DaylightThemeTokens.borderSubtle),
            boxShadow: DaylightThemeTokens.hudShadow,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: CustomPaint(
              painter: _MinimapPainter(
                cameraMm: cameraMm,
                zoom: zoom,
                viewport: viewport,
                worldSpan: _worldSpan,
              ),
            ),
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
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = DaylightThemeTokens.canvasBackground,
    );

    Offset toMini(Offset world) => Offset(
          ((world.dx - worldSpan.left) / worldSpan.width) * size.width,
          ((world.dy - worldSpan.top) / worldSpan.height) * size.height,
        );

    final pipePaint = Paint()
      ..color = DaylightThemeTokens.pipePrimary.withValues(alpha: 0.85)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    for (final pipe in ArunTopologyData.pipelines) {
      if (pipe.pointsMm.length < 2) continue;
      final first = toMini(pipe.pointsMm.first);
      final path = Path()..moveTo(first.dx, first.dy);
      for (var i = 1; i < pipe.pointsMm.length; i++) {
        final p = toMini(pipe.pointsMm[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, pipePaint);
    }

    final viewW =
        ((viewport.width / zoom / worldSpan.width) * size.width).clamp(12.0, size.width);
    final viewH =
        ((viewport.height / zoom / worldSpan.height) * size.height).clamp(10.0, size.height);
    final center = toMini(cameraMm);

    final frameRect = Rect.fromCenter(center: center, width: viewW, height: viewH);
    canvas.drawRect(
      frameRect,
      Paint()..color = DaylightThemeTokens.pipePrimary.withValues(alpha: 0.14),
    );
    canvas.drawRect(
      frameRect,
      Paint()
        ..color = DaylightThemeTokens.pipePrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _MinimapPainter oldDelegate) =>
      oldDelegate.cameraMm != cameraMm || oldDelegate.zoom != zoom;
}

class _ScaleBarHud extends StatelessWidget {
  const _ScaleBarHud({
    required this.zoom,
    required this.lodLevel,
    required this.state,
    required this.cameraMm,
    this.compact = false,
  });

  final double zoom;
  final MapLodLevel lodLevel;
  final DigitalTwinState state;
  final Offset cameraMm;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final barPx = compact ? 54.0 : 92.0;
    final barMm = barPx / zoom;
    final geo = ArunTopologyData.geoCalibration.cadMmToLatLng(cameraMm);

    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: DaylightThemeTokens.surfaceHud,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DaylightThemeTokens.borderSubtle),
        boxShadow: DaylightThemeTokens.hudShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: barPx,
                height: 3.5,
                decoration: BoxDecoration(
                  color: DaylightThemeTokens.pipePrimary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                state.distanceUnit.formatFromMm(barMm),
                style: TextStyle(
                  color: DaylightThemeTokens.textPrimary,
                  fontSize: compact ? 10 : 11,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace',
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: DaylightThemeTokens.surfaceChip,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: DaylightThemeTokens.borderSubtle),
                  ),
                  child: Text(
                    'LOD: ${lodLevel.name.toUpperCase()}',
                    style: const TextStyle(
                      color: DaylightThemeTokens.textSecondary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (!compact) ...[
            const SizedBox(height: 4),
            Text(
              'WGS84: ${geo.lat.toStringAsFixed(4)}, ${geo.lng.toStringAsFixed(4)} [${geo.status}]',
              style: const TextStyle(
                color: DaylightThemeTokens.textSecondary,
                fontSize: 10,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }
}
