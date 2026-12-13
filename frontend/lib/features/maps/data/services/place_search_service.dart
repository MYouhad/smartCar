import 'dart:math' as math;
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
    double? nearbyKm,
  }) async {
    final normalized = query.trim().toLowerCase();
    if (normalized.length < 2) return const [];
    final cacheKey = '${near?.latitude.toStringAsFixed(2)}:'
        '${near?.longitude.toStringAsFixed(2)}:$nearbyKm:$normalized';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    final params = <String, dynamic>{
      'q': query.trim(),
      'limit': nearbyKm == null ? 8 : 24,
      'lang': 'fr',
      'bbox': '-13.2,27.6,-0.9,35.95',
    };
    if (near != null) {
      params['lat'] = near.latitude;
      params['lon'] = near.longitude;
      params['zoom'] = nearbyKm == null ? 14 : 9;
      if (nearbyKm != null) {
        final delta = nearbyKm / 6371;
        final lat = delta * 180 / math.pi;
        final lon = math.asin(
                (math.sin(delta) / math.cos(near.latitude * math.pi / 180))
                    .clamp(-1, 1)) *
            180 /
            math.pi;
        params['bbox'] = [
          (near.longitude - lon).clamp(-180, 180),
          (near.latitude - lat).clamp(-90, 90),
          (near.longitude + lon).clamp(-180, 180),
          (near.latitude + lat).clamp(-90, 90)
        ].join(',');
      }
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
        final feature = row.cast<String, dynamic>();
        final place = PlaceSuggestion.fromPhotonFeature(feature);
        final key = '${place.name.toLowerCase()}:'
            '${place.location.latitude.toStringAsFixed(5)}:'
            '${place.location.longitude.toStringAsFixed(5)}';
        if (nearbyKm != null &&
            near != null &&
            place.distanceFrom(near) > nearbyKm) {
          continue;
        }
        if (place.name.isNotEmpty && seen.add(key)) places.add(place);
      } on FormatException {
        continue;
      }
    }
    // Keep intercity destinations searchable when the local query is sparse.
    if (nearbyKm != null &&
        near != null &&
        (places.length < 5 ||
            !places.any((p) => p.name.toLowerCase() == normalized))) {
      try {
        final wider = await search(query, near: near, cancelToken: cancelToken);
        for (final place in wider) {
          if (place.distanceFrom(near) > nearbyKm) places.add(place);
        }
      } on DioException catch (error) {
        if (places.isEmpty || CancelToken.isCancel(error)) rethrow;
      }
    }
    final q = normalized;
    final educationQuery = RegExp(
      r'\b(universit|university|facult|faculty|ecole|school|lycee|college|institut)\w*\b',
    ).hasMatch(q);
    places.sort((a, b) {
      if (nearbyKm != null && near != null) {
        final localA = a.distanceFrom(near) <= nearbyKm;
        final localB = b.distanceFrom(near) <= nearbyKm;
        if (localA != localB) return localA ? -1 : 1;
      }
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
