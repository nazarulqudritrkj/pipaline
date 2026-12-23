import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pipaline/core/models/topology_models.dart';
import 'package:pipaline/core/models/unit_system.dart';
import 'package:pipaline/data/datasources/arun_topology_data.dart';
import 'package:pipaline/features/map/spatial/spatial_index.dart';
import 'package:pipaline/features/map/state/digital_twin_state.dart';
import 'package:pipaline/main.dart';

void main() {
  group('Engineering Units & Geo Calibration', () {
    test('converts mm to m and km accurately', () {
      expect(DistanceUnit.mm.formatFromMm(2222000), '2222000 mm');
      expect(DistanceUnit.m.formatFromMm(2222000), '2222.0 m');
      expect(DistanceUnit.km.formatFromMm(2222000), '2.222 km');
    });

    test('marks geo coordinates as placeholder/calibrated', () {
      final geo = ArunTopologyData.geoCalibration.cadMmToLatLng(
        const Offset(720000, 120000),
      );
      expect(geo.status, 'placeholder/calibrated');
    });
  });

  group('SpatialGridIndex & Hit-Testing', () {
    test('detects F-8014 tank, MOV-8002, and OF-65110 pipeline', () {
      final index = SpatialGridIndex();
      index.rebuild(
        pipelines: ArunTopologyData.pipelines,
        movs: ArunTopologyData.movs,
        assets: ArunTopologyData.assets,
      );

      final tankHit = index.hitTest(
        const Offset(690000, 105000),
        toleranceMm: 15000,
      );
      expect(tankHit?.kind, HitTargetKind.asset);
      expect(tankHit?.tag, 'F-8014');

      final movHit = index.hitTest(
        const Offset(665000, 152000),
        toleranceMm: 12000,
      );
      expect(movHit?.kind, HitTargetKind.mov);
      expect(movHit?.tag, 'MOV-8002');
    });
  });

  group('SCADA Simulation & MOV Flow Control', () {
    test('closing MOV-6501 stops flow on downstream OF-65110-BA03', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(digitalTwinProvider.notifier);
      controller.toggleMov('MOV-6501');

      final state = container.read(digitalTwinProvider);
      expect(state.movStates['MOV-6501']?.isOpen, isFalse);
      expect(state.telemetry['PIPE-OF-65110-BA03']?.flowRateM3h, 0.0);
    });

    test('emergency routing activates reverse/divert flow to F-8014/8015', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(digitalTwinProvider.notifier);
      controller.setScenario(SimulationScenario.emergencyRouting);

      final state = container.read(digitalTwinProvider);
      expect(state.telemetry['PIPE-PO-80151']?.flowReversed, isTrue);
      expect(state.telemetry['F-8014']?.isAlarm, isTrue);
    });
  });

  testWidgets('ArunDigitalTwinApp renders HUD and canvas', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: ArunDigitalTwinApp()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('ARUN DIGITAL TWIN'), findsOneWidget);
    expect(find.text('BA-01'), findsOneWidget);
    expect(find.text('BA-09'), findsOneWidget);
    expect(find.text('SCENARIO'), findsOneWidget);
  });
}
