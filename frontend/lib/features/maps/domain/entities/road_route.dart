import 'map_location.dart';

class RoadRoute {
  const RoadRoute({
    required this.distanceMeters,
    required this.distanceKm,
    required this.durationSeconds,
    required this.durationMinutes,
    required this.points,
  });

  final double distanceMeters;
  final double distanceKm;
  final double durationSeconds;
  final int durationMinutes;
  final List<MapLocation> points;

  factory RoadRoute.fromJson(Map<String, dynamic> json) {
    final route = json['route'] as Map<String, dynamic>;
    final geometry = route['geometry'] as Map<String, dynamic>;
    if (geometry['type'] != 'LineString') {
      throw const FormatException(
          'Routing service returned unsupported geometry.');
    }
    final coordinates = geometry['coordinates'] as List<dynamic>;
    final points = coordinates.map((point) {
      final pair = point as List<dynamic>;
      if (pair.length < 2 || pair[0] is! num || pair[1] is! num) {
        throw const FormatException(
            'Routing service returned invalid geometry.');
      }
      final location = MapLocation(
        longitude: (pair[0] as num).toDouble(),
        latitude: (pair[1] as num).toDouble(),
      );
      if (!location.isValid) {
        throw const FormatException(
            'Routing service returned invalid coordinates.');
      }
      return location;
    }).toList(growable: false);
    final km = route['distanceKm'];
    final meters = route['distanceMeters'];
    // The routing API normally supplies both. Never convert an existing km value again.
    final distanceKm = km is num
        ? km.toDouble()
        : meters is num
            ? meters / 1000
            : null;
    if (points.length < 2 ||
        distanceKm == null ||
        !distanceKm.isFinite ||
        distanceKm < 0 ||
        route['durationSeconds'] is! num ||
        route['durationMinutes'] is! num) {
      throw const FormatException(
          'Routing service returned an incomplete route.');
    }
    return RoadRoute(
      distanceMeters: meters is num ? meters.toDouble() : distanceKm * 1000,
      distanceKm: distanceKm,
      durationSeconds: (route['durationSeconds'] as num).toDouble(),
      durationMinutes: (route['durationMinutes'] as num).toInt(),
      points: points,
    );
  }
}
