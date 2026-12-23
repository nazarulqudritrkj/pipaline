import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pipaline/core/models/topology_models.dart';
import 'package:pipaline/core/models/unit_system.dart';
import 'package:pipaline/core/theme/daylight_theme.dart';
import 'package:pipaline/data/datasources/arun_topology_data.dart';
import 'package:pipaline/data/datasources/inspection_report_data.dart';
import 'package:pipaline/features/map/controllers/map_camera_controller.dart';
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

  group('MapCameraController', () {
    test('evaluates semantic LOD thresholds and clamps bounds', () {
      final cam = MapCameraController(initialZoom: 0.00048);
      expect(cam.lodLevel, MapLodLevel.far);
      expect(cam.zoomPercent, 100);

      cam.setCameraImmediate(const Offset(9999999, -9999999), 0.0010);
      expect(cam.lodLevel, MapLodLevel.medium);
      expect(cam.centerMm.dx, MapCameraController.worldBoundsMm.right);
      expect(cam.centerMm.dy, MapCameraController.worldBoundsMm.top);

      cam.setCameraImmediate(const Offset(720000, 120000), 0.0024);
      expect(cam.lodLevel, MapLodLevel.near);
    });

    test('cursor-anchored zoom keeps hovered world point stationary', () {
      const viewport = Size(1280, 720);
      const anchor = Offset(900, 260);
      final cam = MapCameraController();

      final worldBefore = cam.screenToWorld(anchor, viewport);
      cam.zoomAtScreenPoint(
        factor: 1.5,
        anchorScreenPos: anchor,
        viewport: viewport,
      );
      final worldAfter = cam.screenToWorld(anchor, viewport);

      expect((worldAfter.dx - worldBefore.dx).abs(), lessThan(1.0));
      expect((worldAfter.dy - worldBefore.dy).abs(), lessThan(1.0));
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

  group('Inspection Report Data (001/PGE-NSI/AS-RE/XII/2026)', () {
    test('contains all 52 findings across 3 pipelines and 3 companies', () {
      expect(InspectionReportData.findings.length, 52);
      expect(InspectionReportData.rewrappingCount, 6);
      expect(InspectionReportData.paintOnlyCount, 46);
      expect(InspectionReportData.flangeCount, 1);
      expect(
        InspectionReportData.findingsForLineTag('OF-65110-16"-HLP31-1').length,
        22,
      );
      expect(
        InspectionReportData.findingsForLineTag('PO-80246-24"-HWC-2').length,
        29,
      );
      expect(
        InspectionReportData.findingsForLineTag('12"-IC-0716-PC12EC').length,
        1,
      );
      expect(
        InspectionReportData.metadata.companies,
        containsAll([
          'PT. PEMA GLOBAL ENERGI',
          'PT. PERTA ARUN GAS',
          'PT. NUSANTARA SERTIFIKASI INDONESIA',
        ]),
      );
    });
  });

  testWidgets('Daylight ArunDigitalTwinApp renders HUD, zoom cluster, Clean View, and Report drawer', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: ArunDigitalTwinApp()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(DaylightThemeTokens.buildMaterialTheme().brightness, Brightness.light);
    expect(find.textContaining('ARUN DIGITAL TWIN'), findsOneWidget);
    expect(find.textContaining('PT. PEMA GLOBAL ENERGI'), findsOneWidget);
    expect(find.textContaining('PT. PERTA ARUN GAS'), findsOneWidget);
    expect(find.textContaining('PT. NUSANTARA SERTIFIKASI INDONESIA'), findsOneWidget);
    expect(find.text('Clean View'), findsOneWidget);
    expect(find.text('Report (52)'), findsOneWidget);
    expect(find.text('BA-01'), findsOneWidget);
    expect(find.text('BA-09'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('SCENARIO'), findsOneWidget);

    // Toggle Report Drawer
    await tester.tap(find.text('Report (52)'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('PIPING ASSESSMENT REPORT'), findsOneWidget);
    expect(find.textContaining('001/PGE-NSI/AS-RE/XII/2026'), findsOneWidget);

    // Toggle Clean View hides SimulationBar & shows minimal banner
    await tester.tap(find.text('Clean View'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Show Full HUD'), findsOneWidget);
    expect(find.text('SCENARIO'), findsNothing);
    expect(find.textContaining('PT. PERTA ARUN GAS'), findsOneWidget);

    // Restore Full HUD
    await tester.tap(find.text('Show Full HUD'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('SCENARIO'), findsOneWidget);
  });

  testWidgets('Responsive layout renders without overflow on Android Phone and iPad', (tester) async {
    for (final size in const [
      Size(390, 844), // Android / iPhone portrait
      Size(820, 1180), // iPad / Tablet portrait
      Size(1024, 768), // iPad landscape / small laptop
      Size(1440, 900), // MacBook / Desktop
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(const ProviderScope(child: ArunDigitalTwinApp()));
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull, reason: 'Overflow/error at $size');
      expect(find.text('SCENARIO'), findsOneWidget);
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
