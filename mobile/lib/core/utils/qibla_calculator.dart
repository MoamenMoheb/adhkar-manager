import 'dart:math' as math;

class QiblaCalculator {
  static const double kaabaLat = 21.422487;
  static const double kaabaLng = 39.826206;

  /// Great-circle initial bearing from [lat],[lng] to the Kaaba in degrees [0, 360).
  static double bearingToKaaba(double lat, double lng) {
    const double rad = math.pi / 180.0;
    const double deg = 180.0 / math.pi;

    final double lat1 = lat * rad;
    final double lng1 = lng * rad;
    const double lat2 = kaabaLat * rad;
    const double lng2 = kaabaLng * rad;
    final double dLng = lng2 - lng1;

    final double y = math.sin(dLng) * math.cos(lat2);
    final double x = math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);

    final double bearing = (math.atan2(y, x) * deg + 360.0) % 360.0;
    return bearing;
  }

  /// Haversine surface distance from [lat],[lng] to the Kaaba in kilometers.
  static double distanceToKaabaKm(double lat, double lng) {
    const double earthRadiusKm = 6371.0088;
    const double rad = math.pi / 180.0;

    final double dLat = (kaabaLat - lat) * rad;
    final double dLng = (kaabaLng - lng) * rad;
    final double lat1 = lat * rad;
    const double lat2 = kaabaLat * rad;

    final double sinDLat = math.sin(dLat / 2.0);
    final double sinDLng = math.sin(dLng / 2.0);
    final double a = sinDLat * sinDLat +
        math.cos(lat1) * math.cos(lat2) * sinDLng * sinDLng;
    final double c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(1.0 - a));
    return earthRadiusKm * c;
  }

  /// Shortest signed rotation angle from [headingDeg] to [targetDeg] in (-180, 180].
  /// Positive means rotate clockwise (right); negative means rotate counter-clockwise (left).
  static double signedDeltaDegrees(double headingDeg, double targetDeg) {
    return (targetDeg - headingDeg + 540.0) % 360.0 - 180.0;
  }

  /// Generates [steps + 1] geodesic (great-circle) [lat, lng] coordinates from user to the Kaaba.
  static List<List<double>> greatCirclePathToKaaba(
    double lat,
    double lng, {
    int steps = 48,
  }) {
    const double rad = math.pi / 180.0;
    const double deg = 180.0 / math.pi;

    final double lat1 = lat * rad;
    final double lng1 = lng * rad;
    const double lat2 = kaabaLat * rad;
    const double lng2 = kaabaLng * rad;

    final double x1 = math.cos(lat1) * math.cos(lng1);
    final double y1 = math.cos(lat1) * math.sin(lng1);
    final double z1 = math.sin(lat1);

    final double x2 = math.cos(lat2) * math.cos(lng2);
    final double y2 = math.cos(lat2) * math.sin(lng2);
    final double z2 = math.sin(lat2);

    final double dot = (x1 * x2 + y1 * y2 + z1 * z2).clamp(-1.0, 1.0);
    final double omega = math.acos(dot);

    if (omega < 1e-6) {
      return [
        [lat, lng],
        [kaabaLat, kaabaLng],
      ];
    }

    final double sinOmega = math.sin(omega);
    final List<List<double>> points = [];
    for (int i = 0; i <= steps; i++) {
      final double t = i / steps;
      final double a = math.sin((1.0 - t) * omega) / sinOmega;
      final double b = math.sin(t * omega) / sinOmega;
      final double x = a * x1 + b * x2;
      final double y = a * y1 + b * y2;
      final double z = a * z1 + b * z2;

      final double pLat = math.atan2(z, math.sqrt(x * x + y * y)) * deg;
      final double pLng = math.atan2(y, x) * deg;
      points.add([pLat, pLng]);
    }
    return points;
  }
}
