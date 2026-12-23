import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/daylight_theme.dart';
import 'features/assets/widgets/asset_inspector_panel.dart';
import 'features/map/controllers/map_camera_controller.dart';
import 'features/map/widgets/interactive_map_canvas.dart';
import 'features/map/widgets/sheet_navigator_and_search.dart';
import 'features/report/widgets/inspection_report_drawer.dart';
import 'features/simulation/widgets/simulation_bar.dart';

void main() {
  runApp(const ProviderScope(child: ArunDigitalTwinApp()));
}

class ArunDigitalTwinApp extends StatelessWidget {
  const ArunDigitalTwinApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Arun Refinery Digital Twin — F-8014 & F-8015',
      debugShowCheckedModeBanner: false,
      theme: DaylightThemeTokens.buildMaterialTheme(),
      home: const DigitalTwinCommandScreen(),
    );
  }
}

class DigitalTwinCommandScreen extends StatefulWidget {
  const DigitalTwinCommandScreen({super.key});

  @override
  State<DigitalTwinCommandScreen> createState() =>
      _DigitalTwinCommandScreenState();
}

class _DigitalTwinCommandScreenState extends State<DigitalTwinCommandScreen> {
  final MapCameraController _cameraController = MapCameraController();

  @override
  void dispose() {
    _cameraController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveMapCanvas(cameraController: _cameraController),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SheetNavigatorAndSearch(
                cameraController: _cameraController,
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              bottom: 0,
              child: InspectionReportDrawer(
                cameraController: _cameraController,
              ),
            ),
            const Positioned.fill(
              child: AssetInspectorPanel(),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SimulationBar(),
            ),
          ],
        ),
      ),
    );
  }
}
