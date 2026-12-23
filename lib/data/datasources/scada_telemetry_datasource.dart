import 'dart:async';
import 'dart:math' as math;

import '../../core/models/topology_models.dart';
import 'arun_topology_data.dart';

/// Mock SCADA telemetry provider structured for drop-in replacement
/// with a real REST/WebSocket SCADA client.
class ScadaTelemetryDataSource {
  final _random = math.Random(42);

  Stream<Map<String, TelemetrySnapshot>> watchTelemetry({
    required SimulationScenario scenario,
    required Map<String, MovValve> movStates,
    required double timelineFactor,
  }) {
    return Stream.periodic(const Duration(milliseconds: 500), (tick) {
      return computeSnapshot(
        tick: tick,
        scenario: scenario,
        movStates: movStates,
        timelineFactor: timelineFactor,
      );
    });
  }

  Map<String, TelemetrySnapshot> computeSnapshot({
    required int tick,
    required SimulationScenario scenario,
    required Map<String, MovValve> movStates,
    required double timelineFactor,
  }) {
    final now = DateTime.now();
    final wave = math.sin((tick + timelineFactor * 20) * 0.25);
    final result = <String, TelemetrySnapshot>{};

    final pumpTripped = scenario == SimulationScenario.pumpTrip;
    final emergency = scenario == SimulationScenario.emergencyRouting;
    final leak = scenario == SimulationScenario.leakAlarm;

    // Asset telemetry
    for (final asset in ArunTopologyData.assets) {
      final isPump =
          asset.type == AssetType.pump || asset.type == AssetType.humpusPump;
      final isTank = asset.type == AssetType.tank;

      var flow = isPump ? (pumpTripped ? 0.0 : 450.0 + wave * 18.0) : 420.0;
      var pressure = pumpTripped ? 1.8 : 9.6 + wave * 0.3;
      var level = isTank ? (emergency ? 78.0 + (tick % 15) * 0.4 : 42.5 + wave * 1.2) : 0.0;
      var isAlarm = false;
      String? alarmMsg;

      if (pumpTripped && (asset.id == 'PUMP-A' || asset.id == 'PUMP-B')) {
        isAlarm = true;
        alarmMsg = 'PUMP TRIP: Low discharge pressure';
      } else if (leak && asset.id == 'METERING-SKID') {
        isAlarm = true;
        alarmMsg = 'HIGH DELTA-P: Suspected downstream leak';
      } else if (emergency && isTank) {
        isAlarm = true;
        alarmMsg = 'EMERGENCY ROUTING ACTIVE -> Filling ${asset.tag}';
      }

      result[asset.id] = TelemetrySnapshot(
        assetId: asset.id,
        timestamp: now,
        pressureBar: pressure,
        temperatureC: 38.5 + wave * 1.5,
        flowRateM3h: flow,
        levelPercent: level.clamp(0.0, 100.0),
        isAlarm: isAlarm,
        alarmMessage: alarmMsg,
      );
    }

    // Pipeline telemetry respecting MOV states & scenario
    for (final pipe in ArunTopologyData.pipelines) {
      final anyUpstreamClosed = pipe.upstreamMovIds.any((movId) {
        final mov = movStates[movId];
        return mov != null && !mov.isOpen;
      });

      var flow = pipe.nominalFlowM3h + wave * 12.0;
      var pressure = pipe.nominalPressureBar + wave * 0.25;
      var reversed = false;
      var isAlarm = false;
      String? alarmMsg;

      if (anyUpstreamClosed) {
        flow = 0.0;
        pressure = 1.2;
      } else if (pumpTripped && pipe.lineTag.contains('OF-65110')) {
        flow = 0.0;
        pressure = 2.1;
      } else if (emergency && pipe.isEmergencyRoute) {
        flow = pipe.nominalFlowM3h * 1.35;
        reversed = pipe.id == 'PIPE-PO-80151';
        isAlarm = true;
        alarmMsg = 'Emergency divert to F-8014 / F-8015';
      } else if (leak && pipe.id == 'PIPE-OF-65110-BA06') {
        flow = pipe.nominalFlowM3h * 0.55;
        pressure = 3.1;
        isAlarm = true;
        alarmMsg = 'LEAK DETECTED: Pressure drop on OF-65110-16"';
      }

      result[pipe.id] = TelemetrySnapshot(
        assetId: pipe.id,
        timestamp: now,
        pressureBar: pressure.clamp(0.0, 25.0),
        temperatureC: 36.0 + _random.nextDouble() * 2.0,
        flowRateM3h: flow.clamp(0.0, 1200.0),
        levelPercent: 100.0,
        flowReversed: reversed,
        isAlarm: isAlarm,
        alarmMessage: alarmMsg,
      );
    }

    return result;
  }
}
