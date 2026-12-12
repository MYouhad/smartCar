import 'dart:math' as math;

import 'map_location.dart';

class PlaceSuggestion {
  const PlaceSuggestion({
    required this.name,
    required this.address,
    required this.location,
    required this.category,
    required this.importance,
    required this.searchText,
  });

  final String name;
  final String address;
  final MapLocation location;
  final String category;
  final double importance;
  final String searchText;

  factory PlaceSuggestion.fromPhotonFeature(Map<String, dynamic> feature) {
    final geometry = feature['geometry'] is Map
        ? (feature['geometry'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final coordinates = geometry['coordinates'];
    final properties = feature['properties'] is Map
        ? (feature['properties'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    if (coordinates is! List || coordinates.length < 2) {
      throw const FormatException('Invalid place coordinates.');
    }
    if (coordinates[0] is! num || coordinates[1] is! num) {
      throw const FormatException('Invalid place coordinates.');
    }
    final longitude = (coordinates[0] as num).toDouble();
    final latitude = (coordinates[1] as num).toDouble();
    final location = MapLocation(
      latitude: latitude,
      longitude: longitude,
    );
    if (!location.isValid) {
      throw const FormatException('Invalid place coordinates.');
    }
    final name = '${properties['name'] ?? ''}'.trim().isNotEmpty
        ? '${properties['name']}'.trim()
        : '${properties['street'] ?? properties['city'] ?? ''}'.trim();
    final secondary = [
      properties['street'],
      properties['district'],
      properties['city'],
      properties['state'],
    ]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty && part != name)
        .toSet()
        .join(', ');
    return PlaceSuggestion(
      name: name,
      address: secondary,
      location: location,
      category:
          '${properties['osm_key'] ?? ''} ${properties['osm_value'] ?? ''}'
              .toLowerCase(),
      importance: (properties['importance'] as num?)?.toDouble() ?? 0,
      searchText: [
        name,
        properties['street'],
        properties['district'],
        properties['city'],
        properties['state'],
        properties['country'],
      ].whereType<String>().join(' ').toLowerCase(),
    );
  }

  double distanceFrom(MapLocation? origin) {
    if (origin == null) return double.infinity;
    const radiusKm = 6371.0;
    final dLat = _radians(location.latitude - origin.latitude);
    final dLon = _radians(location.longitude - origin.longitude);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_radians(origin.latitude)) *
            math.cos(_radians(location.latitude)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return radiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _radians(double degrees) => degrees * math.pi / 180;
}
