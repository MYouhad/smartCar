import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';

import '../../domain/entities/map_location.dart';
import '../../domain/entities/place_suggestion.dart';

class PlaceSearchService {
  PlaceSearchService([Dio? client]) : _client = client ?? Dio();

  final Dio _client;
  final Map<String, List<PlaceSuggestion>> _cache = {};

  Future<List<PlaceSuggestion>> search(
    String query, {
    MapLocation? near,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.length < 2) return const [];
    final cacheKey = '${near?.latitude.toStringAsFixed(2)}:'
        '${near?.longitude.toStringAsFixed(2)}:$normalized';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final params = <String, dynamic>{
      'q': query.trim(),
      'limit': 8,
      'lang': 'fr',
      'bbox': '-13.2,27.6,-0.9,35.95',
    };
    if (near != null) {
      params['lat'] = near.latitude;
      params['lon'] = near.longitude;
      params['zoom'] = 14;
    }
    final response = await _client.get<Map<String, dynamic>>(
      'https://photon.komoot.io/api/',
      queryParameters: params,
      cancelToken: cancelToken,
      options: Options(
        headers: {
          if (!kIsWeb) 'User-Agent': 'SmartCar/1.0 (location search)',
          'Accept': 'application/json',
        },
        sendTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final rows = response.data?['features'] as List? ?? const [];
    final places = <PlaceSuggestion>[];
    final seen = <String>{};
    for (final row in rows) {
      if (row is! Map) continue;
      try {
        final feature = row is Map ? row.cast<String, dynamic>() : null;
        if (feature == null) continue;
        final place = PlaceSuggestion.fromPhotonFeature(feature);
        final key = '${place.name.toLowerCase()}:'
            '${place.location.latitude.toStringAsFixed(5)}:'
            '${place.location.longitude.toStringAsFixed(5)}';
        if (place.name.isNotEmpty && seen.add(key)) places.add(place);
      } on FormatException {
        continue;
      }
    }
    final q = normalized;
    final educationQuery = RegExp(
      r'\b(universit|university|facult|faculty|ecole|school|lycee|college|institut)\w*\b',
    ).hasMatch(q);
    places.sort((a, b) {
      final aName = a.name.toLowerCase();
      final bName = b.name.toLowerCase();
      final aExact = aName == q ? 0 : 1;
      final bExact = bName == q ? 0 : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);
      final aMatch = a.searchText.contains(q) ? 0 : 1;
      final bMatch = b.searchText.contains(q) ? 0 : 1;
      if (aMatch != bMatch) return aMatch.compareTo(bMatch);
      if (educationQuery) {
        final aEducation = _isEducation(a.category) ? 0 : 1;
        final bEducation = _isEducation(b.category) ? 0 : 1;
        if (aEducation != bEducation) {
          return aEducation.compareTo(bEducation);
        }
      }
      if (near != null) {
        final distance = a.distanceFrom(near).compareTo(b.distanceFrom(near));
        if (distance != 0) return distance;
      }
      return b.importance.compareTo(a.importance);
    });
    final result = List<PlaceSuggestion>.unmodifiable(places);
    if (_cache.length >= 80) _cache.remove(_cache.keys.first);
    _cache[cacheKey] = result;
    return result;
  }

  bool _isEducation(String category) =>
      category.contains('education') ||
      category.contains('university') ||
      category.contains('school') ||
      category.contains('college');
}
