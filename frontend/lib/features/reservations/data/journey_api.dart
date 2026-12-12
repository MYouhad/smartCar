import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/services/firebase_auth_service.dart';

typedef RideData = Map<String, dynamic>;
final journeyApiProvider = Provider((ref) => JourneyApi(
    ref.watch(driverApiDioProvider), FirebaseAuthService().getIdToken));

class JourneyApi {
  JourneyApi(this.client, this.token);
  final Dio client;
  final Future<String?> Function() token;
  Future<dynamic> request(String path,
      {String method = 'GET', RideData? body, RideData? query}) async {
    final id = await token();
    if (id == null || id.isEmpty) throw StateError('Sign in again');
    return (await client.request<dynamic>(path,
            data: body,
            queryParameters: query,
            options: Options(
                method: method, headers: {'Authorization': 'Bearer $id'})))
        .data;
  }

  Future<List<RideData>> group(String id) async {
    final RideData current = await request('/reservations/$id');
    if (current['requestGroup'] == null ||
        ['CONFIRMED', 'COMPLETED'].contains(current['status'])) {
      return [current];
    }
    final rows = (await request('/reservations/me') as List).cast<RideData>();
    final siblings = rows.where(
        (r) => r['requestGroup'] == current['requestGroup'] && r['id'] != id);
    return [
      current,
      ...await Future.wait(siblings.map(
          (r) async => await request('/reservations/${r['id']}') as RideData))
    ];
  }

  Future<void> patch(String id, String action, RideData body) async {
    await request('/reservations/$id/$action', method: 'PATCH', body: body);
  }

  Future<RideData> directions({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) async =>
      (await request('/routes/directions', query: {
        'startLat': startLat,
        'startLng': startLng,
        'endLat': endLat,
        'endLng': endLng,
      })) as RideData;
}
