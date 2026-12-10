import 'map_location.dart';

class LiveDriverPosition {
  const LiveDriverPosition({required this.location, required this.updatedAt});
  final MapLocation location;
  final DateTime updatedAt;

  bool isFresh(
          {DateTime? now, Duration maxAge = const Duration(seconds: 60)}) =>
      (now ?? DateTime.now()).difference(updatedAt) <= maxAge;
}

bool shouldShowLiveDriverPosition(LiveDriverPosition? position,
        {DateTime? now}) =>
    position != null && position.isFresh(now: now);
