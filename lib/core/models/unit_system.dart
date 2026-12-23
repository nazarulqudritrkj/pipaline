import 'dart:ui';

/// Engineering unit system derived from PP Ass Dwgs-A4.pdf Note 1:
/// "ALL DIMENSION ARE IN MILLIMETERS UNLESS OTHERWISE NOTED."
enum DistanceUnit {
  mm('mm', 1.0),
  m('m', 0.001),
  km('km', 0.000001);

  const DistanceUnit(this.symbol, this.factorFromMm);
  final String symbol;
  final double factorFromMm;

  double convertFromMm(double valueMm) => valueMm * factorFromMm;

  String formatFromMm(double valueMm, {int? decimals}) {
    final converted = convertFromMm(valueMm);
    final places = decimals ??
        switch (this) {
          DistanceUnit.mm => 0,
          DistanceUnit.m => 1,
          DistanceUnit.km => 3,
        };
    return '${converted.toStringAsFixed(places)} $symbol';
  }
}

/// Ground Control Point (GCP) for calibrating local plant CAD coordinates (mm)
/// to geographic WGS84 coordinates (marked as placeholder/calibrated).
class GroundControlPoint {
  const GroundControlPoint({
    required this.id,
    required this.label,
    required this.cadMm,
    required this.latitude,
    required this.longitude,
    this.status = 'placeholder/calibrated',
  });

  final String id;
  final String label;
  final Offset cadMm;
  final double latitude;
  final double longitude;
  final String status;
}

class GeoCalibration {
  const GeoCalibration({
    required this.gcps,
    this.crsLabel = 'Local Plant Grid (mm) -> WGS84 [placeholder/calibrated]',
  });

  final List<GroundControlPoint> gcps;
  final String crsLabel;

  /// Linearly interpolates approximate lat/lng from CAD mm using two anchor GCPs.
  ({double lat, double lng, String status}) cadMmToLatLng(Offset cadMm) {
    if (gcps.length < 2) {
      return (lat: 5.2240, lng: 97.0810, status: 'placeholder/calibrated');
    }
    final a = gcps[0];
    final b = gcps[1];
    final dx = (b.cadMm.dx - a.cadMm.dx).abs() < 1e-6 ? 1.0 : (b.cadMm.dx - a.cadMm.dx);
    final dy = (b.cadMm.dy - a.cadMm.dy).abs() < 1e-6 ? 1.0 : (b.cadMm.dy - a.cadMm.dy);
    final tx = (cadMm.dx - a.cadMm.dx) / dx;
    final ty = (cadMm.dy - a.cadMm.dy) / dy;
    return (
      lat: a.latitude + ty * (b.latitude - a.latitude),
      lng: a.longitude + tx * (b.longitude - a.longitude),
      status: 'placeholder/calibrated',
    );
  }
}
