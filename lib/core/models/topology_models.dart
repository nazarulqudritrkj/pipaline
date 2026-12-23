import 'dart:ui';

enum RevisionCode {
  rev0('Rev. 0'),
  rev1('Rev. 1');

  const RevisionCode(this.label);
  final String label;
}

enum AssetType {
  tank('Emergency Storage Tank'),
  pump('Transfer Pump'),
  humpusPump('Humpus Pump'),
  meteringSkid('Metering Skid'),
  berth('Berth / Jetty Area'),
  testPoint('Test Point'),
  connector('Sheet Connector');

  const AssetType(this.label);
  final String label;
}

enum MapLayerType {
  pipelines('Pipelines'),
  movs('MOV Valves'),
  tanks('Tanks & Equipment'),
  roads('Plant Roads'),
  annotations('CAD Annotations'),
  heatmap('Thermal / Pressure Heatmap');

  const MapLayerType(this.label);
  final String label;
}

enum RenderPerformanceMode {
  highVisual('High Visual (Shaders/Particles)'),
  engineeringCad('Engineering CAD (Vector + Grid)');

  const RenderPerformanceMode(this.label);
  final String label;
}

enum SimulationScenario {
  normal('Normal Operations'),
  valveClosure('MOV Closure'),
  pumpTrip('Pump Trip (PUMP-A / B)'),
  emergencyRouting('Emergency Routing -> F-8014/8015'),
  leakAlarm('Pipeline Leak / Pressure Drop');

  const SimulationScenario(this.label);
  final String label;
}

class SheetRevisionEntry {
  const SheetRevisionEntry({
    required this.code,
    required this.date,
    required this.description,
    required this.by,
  });

  final RevisionCode code;
  final String date;
  final String description;
  final String by;
}

class DrawingSheet {
  const DrawingSheet({
    required this.sheetId,
    required this.drawingNumber,
    required this.title,
    required this.referenceDrawing,
    required this.boundsMm,
    required this.focusMm,
    required this.recommendedZoom,
    required this.revisions,
    required this.connectorTags,
  });

  final String sheetId;
  final String drawingNumber;
  final String title;
  final String referenceDrawing;
  final Rect boundsMm;
  final Offset focusMm;
  final double recommendedZoom;
  final List<SheetRevisionEntry> revisions;
  final List<String> connectorTags;
}

class SheetConnector {
  const SheetConnector({
    required this.id,
    required this.tag,
    required this.fromSheetId,
    required this.toSheetId,
    required this.positionMm,
    required this.directionLabel,
  });

  final String id;
  final String tag;
  final String fromSheetId;
  final String toSheetId;
  final Offset positionMm;
  final String directionLabel;
}

class PipelineSegment {
  const PipelineSegment({
    required this.id,
    required this.lineTag,
    required this.spec,
    required this.diameterInches,
    required this.material,
    required this.lengthMm,
    required this.sheetId,
    required this.pointsMm,
    required this.connectedAssetIds,
    required this.upstreamMovIds,
    required this.nominalFlowM3h,
    required this.nominalPressureBar,
    this.isEmergencyRoute = false,
    this.fluidService = 'Hydrocarbon / Condensate',
  });

  final String id;
  final String lineTag;
  final String spec;
  final double diameterInches;
  final String material;
  final double lengthMm;
  final String sheetId;
  final List<Offset> pointsMm;
  final List<String> connectedAssetIds;
  final List<String> upstreamMovIds;
  final double nominalFlowM3h;
  final double nominalPressureBar;
  final bool isEmergencyRoute;
  final String fluidService;
}

class MovValve {
  const MovValve({
    required this.id,
    required this.tag,
    required this.sheetId,
    required this.positionMm,
    required this.connectedPipelineIds,
    this.isOpen = true,
    this.openingPercent = 100.0,
    this.rating = '20"-150LB',
  });

  final String id;
  final String tag;
  final String sheetId;
  final Offset positionMm;
  final List<String> connectedPipelineIds;
  final bool isOpen;
  final double openingPercent;
  final String rating;

  MovValve copyWith({
    bool? isOpen,
    double? openingPercent,
  }) {
    return MovValve(
      id: id,
      tag: tag,
      sheetId: sheetId,
      positionMm: positionMm,
      connectedPipelineIds: connectedPipelineIds,
      isOpen: isOpen ?? this.isOpen,
      openingPercent: openingPercent ?? this.openingPercent,
      rating: rating,
    );
  }
}

class IndustrialAsset {
  const IndustrialAsset({
    required this.id,
    required this.tag,
    required this.name,
    required this.type,
    required this.sheetId,
    required this.positionMm,
    required this.sizeMm,
    required this.spec,
    this.elevationOrCoord = 'placeholder/calibrated',
    this.connectedPipelineIds = const [],
  });

  final String id;
  final String tag;
  final String name;
  final AssetType type;
  final String sheetId;
  final Offset positionMm;
  final Size sizeMm;
  final String spec;
  final String elevationOrCoord;
  final List<String> connectedPipelineIds;
}

class RoadFeature {
  const RoadFeature({
    required this.id,
    required this.label,
    required this.sheetId,
    required this.startMm,
    required this.endMm,
    this.widthMm = 8000,
  });

  final String id;
  final String label;
  final String sheetId;
  final Offset startMm;
  final Offset endMm;
  final double widthMm;
}

class TelemetrySnapshot {
  const TelemetrySnapshot({
    required this.assetId,
    required this.timestamp,
    required this.pressureBar,
    required this.temperatureC,
    required this.flowRateM3h,
    required this.levelPercent,
    this.flowReversed = false,
    this.isAlarm = false,
    this.alarmMessage,
  });

  final String assetId;
  final DateTime timestamp;
  final double pressureBar;
  final double temperatureC;
  final double flowRateM3h;
  final double levelPercent;
  final bool flowReversed;
  final bool isAlarm;
  final String? alarmMessage;
}
