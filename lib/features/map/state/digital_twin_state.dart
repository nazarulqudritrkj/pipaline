import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/topology_models.dart';
import '../../../core/models/unit_system.dart';
import '../../../data/datasources/arun_topology_data.dart';
import '../../../data/datasources/scada_telemetry_datasource.dart';
import '../spatial/spatial_index.dart';

class DigitalTwinState {
  const DigitalTwinState({
    required this.activeSheetId,
    required this.selectedRevision,
    required this.distanceUnit,
    required this.performanceMode,
    required this.visibleLayers,
    required this.movStates,
    required this.telemetry,
    required this.scenario,
    required this.isLive,
    required this.timelineFactor,
    required this.searchQuery,
    this.isCleanView = false,
    this.isReportOpen = false,
    this.selectedHit,
    this.highlightedPipelineIds = const {},
  });

  final String? activeSheetId; // null = All Sheets (BA-01..BA-09)
  final RevisionCode selectedRevision;
  final DistanceUnit distanceUnit;
  final RenderPerformanceMode performanceMode;
  final Set<MapLayerType> visibleLayers;
  final Map<String, MovValve> movStates;
  final Map<String, TelemetrySnapshot> telemetry;
  final SimulationScenario scenario;
  final bool isLive;
  final double timelineFactor;
  final String searchQuery;
  final bool isCleanView;
  final bool isReportOpen;
  final HitTestResult? selectedHit;
  final Set<String> highlightedPipelineIds;

  DigitalTwinState copyWith({
    String? Function()? activeSheetId,
    RevisionCode? selectedRevision,
    DistanceUnit? distanceUnit,
    RenderPerformanceMode? performanceMode,
    Set<MapLayerType>? visibleLayers,
    Map<String, MovValve>? movStates,
    Map<String, TelemetrySnapshot>? telemetry,
    SimulationScenario? scenario,
    bool? isLive,
    double? timelineFactor,
    String? searchQuery,
    bool? isCleanView,
    bool? isReportOpen,
    HitTestResult? Function()? selectedHit,
    Set<String>? highlightedPipelineIds,
  }) {
    return DigitalTwinState(
      activeSheetId: activeSheetId != null ? activeSheetId() : this.activeSheetId,
      selectedRevision: selectedRevision ?? this.selectedRevision,
      distanceUnit: distanceUnit ?? this.distanceUnit,
      performanceMode: performanceMode ?? this.performanceMode,
      visibleLayers: visibleLayers ?? this.visibleLayers,
      movStates: movStates ?? this.movStates,
      telemetry: telemetry ?? this.telemetry,
      scenario: scenario ?? this.scenario,
      isLive: isLive ?? this.isLive,
      timelineFactor: timelineFactor ?? this.timelineFactor,
      searchQuery: searchQuery ?? this.searchQuery,
      isCleanView: isCleanView ?? this.isCleanView,
      isReportOpen: isReportOpen ?? this.isReportOpen,
      selectedHit: selectedHit != null ? selectedHit() : this.selectedHit,
      highlightedPipelineIds:
          highlightedPipelineIds ?? this.highlightedPipelineIds,
    );
  }
}

class DigitalTwinController extends StateNotifier<DigitalTwinState> {
  DigitalTwinController()
      : _telemetrySource = ScadaTelemetryDataSource(),
        spatialIndex = SpatialGridIndex(),
        super(
          DigitalTwinState(
            activeSheetId: null,
            selectedRevision: RevisionCode.rev1,
            distanceUnit: DistanceUnit.mm,
            performanceMode: RenderPerformanceMode.highVisual,
            visibleLayers: {
              MapLayerType.pipelines,
              MapLayerType.movs,
              MapLayerType.tanks,
              MapLayerType.roads,
              MapLayerType.annotations,
            },
            movStates: {
              for (final m in ArunTopologyData.movs) m.id: m,
            },
            telemetry: const {},
            scenario: SimulationScenario.normal,
            isLive: true,
            timelineFactor: 0.0,
            searchQuery: '',
          ),
        ) {
    spatialIndex.rebuild(
      pipelines: ArunTopologyData.pipelines,
      movs: ArunTopologyData.movs,
      assets: ArunTopologyData.assets,
    );
    _refreshTelemetry(0);
    _timer = Timer.periodic(const Duration(milliseconds: 500), (t) {
      if (state.isLive) {
        _refreshTelemetry(t.tick);
      }
    });
  }

  final ScadaTelemetryDataSource _telemetrySource;
  final SpatialGridIndex spatialIndex;
  Timer? _timer;

  void _refreshTelemetry(int tick) {
    final snap = _telemetrySource.computeSnapshot(
      tick: tick,
      scenario: state.scenario,
      movStates: state.movStates,
      timelineFactor: state.timelineFactor,
    );
    state = state.copyWith(telemetry: snap);
  }

  void setActiveSheet(String? sheetId) {
    state = state.copyWith(activeSheetId: () => sheetId);
  }

  void setRevision(RevisionCode rev) {
    state = state.copyWith(selectedRevision: rev);
  }

  void setDistanceUnit(DistanceUnit unit) {
    state = state.copyWith(distanceUnit: unit);
  }

  void togglePerformanceMode() {
    final next = state.performanceMode == RenderPerformanceMode.highVisual
        ? RenderPerformanceMode.engineeringCad
        : RenderPerformanceMode.highVisual;
    state = state.copyWith(performanceMode: next);
  }

  void toggleLayer(MapLayerType layer) {
    final next = Set<MapLayerType>.from(state.visibleLayers);
    if (!next.add(layer)) {
      next.remove(layer);
    }
    state = state.copyWith(visibleLayers: next);
  }

  void selectHit(HitTestResult? hit) {
    if (hit == null) {
      state = state.copyWith(
        selectedHit: () => null,
        highlightedPipelineIds: const {},
      );
      return;
    }

    final connected = <String>{};
    if (hit.kind == HitTargetKind.pipeline) {
      connected.add(hit.id);
    } else if (hit.kind == HitTargetKind.mov) {
      final mov = state.movStates[hit.id];
      if (mov != null) connected.addAll(mov.connectedPipelineIds);
    } else if (hit.kind == HitTargetKind.asset) {
      final asset = ArunTopologyData.assets
          .where((a) => a.id == hit.id)
          .firstOrNull;
      if (asset != null) connected.addAll(asset.connectedPipelineIds);
    }

    state = state.copyWith(
      selectedHit: () => hit,
      highlightedPipelineIds: connected,
    );
  }

  void toggleMov(String movId) {
    final current = state.movStates[movId];
    if (current == null) return;
    final nextOpen = !current.isOpen;
    final updated = Map<String, MovValve>.from(state.movStates)
      ..[movId] = current.copyWith(
        isOpen: nextOpen,
        openingPercent: nextOpen ? 100.0 : 0.0,
      );
    state = state.copyWith(movStates: updated);
    _refreshTelemetry(1);
  }

  void setScenario(SimulationScenario scenario) {
    var updatedMovs = Map<String, MovValve>.from(state.movStates);
    if (scenario == SimulationScenario.valveClosure) {
      final m = updatedMovs['MOV-6501'];
      if (m != null) {
        updatedMovs['MOV-6501'] = m.copyWith(isOpen: false, openingPercent: 0.0);
      }
    } else if (scenario == SimulationScenario.normal) {
      updatedMovs = {
        for (final m in ArunTopologyData.movs)
          m.id: m.copyWith(isOpen: true, openingPercent: 100.0),
      };
    } else if (scenario == SimulationScenario.emergencyRouting) {
      for (final id in ['MOV-8002', 'MOV-8003', 'MOV-8004', 'MOV-8020', 'MOV-8023']) {
        final m = updatedMovs[id];
        if (m != null) {
          updatedMovs[id] = m.copyWith(isOpen: true, openingPercent: 100.0);
        }
      }
    }
    state = state.copyWith(scenario: scenario, movStates: updatedMovs);
    _refreshTelemetry(1);
  }

  void setLiveMode(bool live) {
    state = state.copyWith(isLive: live);
    if (live) _refreshTelemetry(1);
  }

  void setTimelineFactor(double factor) {
    state = state.copyWith(
      isLive: false,
      timelineFactor: factor.clamp(0.0, 1.0),
    );
    _refreshTelemetry((factor * 40).round());
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void toggleCleanView() {
    final next = !state.isCleanView;
    state = state.copyWith(
      isCleanView: next,
      isReportOpen: next ? false : state.isReportOpen,
    );
  }

  void toggleReportDrawer() {
    state = state.copyWith(isReportOpen: !state.isReportOpen);
  }

  void setReportOpen(bool open) {
    state = state.copyWith(isReportOpen: open);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final digitalTwinProvider =
    StateNotifierProvider<DigitalTwinController, DigitalTwinState>((ref) {
  return DigitalTwinController();
});
