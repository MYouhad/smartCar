import '../../../maps/domain/entities/map_location.dart';

class TripSearchFilter {
  const TripSearchFilter({
    this.originPoint,
    this.destinationPoint,
    this.departure,
    this.destination,
    this.date,
    this.time,
    this.minPrice,
    this.maxPrice,
    this.minSeats,
    this.page = 1,
    this.limit = 20,
  });

  final MapLocation? originPoint, destinationPoint;
  final String? departure;
  final String? destination;
  final String? date;
  final String? time;
  final int? minPrice;
  final num? maxPrice;
  final int? minSeats;
  final int page;
  final int limit;

  Map<String, dynamic> toQuery() => <String, dynamic>{
        if (originPoint != null) ...{
          'originLatitude': originPoint!.latitude,
          'originLongitude': originPoint!.longitude
        },
        if (destinationPoint != null) ...{
          'destinationLatitude': destinationPoint!.latitude,
          'destinationLongitude': destinationPoint!.longitude
        },
        if (departure?.trim().isNotEmpty == true)
          'departure': departure!.trim(),
        if (destination?.trim().isNotEmpty == true)
          'destination': destination!.trim(),
        if (date?.isNotEmpty == true) 'date': date,
        if (time?.isNotEmpty == true) 'time': time,
        if (minPrice != null) 'minPrice': minPrice,
        if (maxPrice != null) 'maxPrice': maxPrice,
        if (minSeats != null) 'minSeats': minSeats,
        'page': page,
        'limit': limit,
      };
}
