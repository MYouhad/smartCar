import '../../../maps/domain/entities/map_location.dart';
import '../../../maps/domain/entities/place_suggestion.dart';
import '../../../maps/domain/entities/road_route.dart';
import 'search_trips.dart';
import 'trip_search_filter.dart';

/// The passenger's itinerary is independent of any driver's published ride.
class PassengerSearch {
  const PassengerSearch(
      {required this.origin,
      required this.destination,
      required this.route,
      required this.userId,
      this.departureAt});
  final MapLocation origin;
  final PlaceSuggestion destination;
  final RoadRoute route;
  final String? userId;
  final DateTime? departureAt;
  static const pickupRadiusKm = 60.0;
  static const destinationRadiusKm = 2.0;

  double get estimatedFuelCostDh {
    const consumptionPer100Km = 7.0;
    const gasolineDhPerLiter = 15.67;
    final cost =
        route.distanceKm * consumptionPer100Km * gasolineDhPerLiter / 100;
    return (cost * 100).round() / 100;
  }

  double pickupDistance(SearchTripResult ride) {
    final lat = ride.originLatitude, lon = ride.originLongitude;
    if (lat == null || lon == null) return double.infinity;
    final point = MapLocation(latitude: lat, longitude: lon);
    if (!point.isValid) return double.infinity;
    return PlaceSuggestion(
            name: ride.origin,
            address: '',
            location: point,
            category: '',
            importance: 0,
            searchText: ride.origin)
        .distanceFrom(origin);
  }

  bool matches(SearchTripResult ride,
      {required int seats, double? budget, DateTime? departure}) {
    final price = ride.contributionDh;
    if (price == null ||
        !price.isFinite ||
        price < 0 ||
        (budget != null && price > budget) ||
        ride.availableSeats < seats ||
        (userId != null && userId == ride.driver.id) ||
        !ride.departureAt.isAfter(DateTime.now()) ||
        (ride.routeCompatible != true && pickupDistance(ride) > pickupRadiusKm)) {
      return false;
    }
    if (departure != null &&
        ride.departureAt.millisecondsSinceEpoch ~/ 60000 !=
            departure.millisecondsSinceEpoch ~/ 60000) {
      return false;
    }
    return matchesDestination(ride, destination);
  }

  static bool matchesDestination(
      SearchTripResult ride, PlaceSuggestion destination) {
    final lat = ride.destinationLatitude, lon = ride.destinationLongitude;
    if (lat != null && lon != null) {
      if (ride.routeCompatible == true) return true;
      final end = MapLocation(latitude: lat, longitude: lon);
      return end.isValid &&
          destination.distanceFrom(end) <= destinationRadiusKm;
    }
    return ride.destination
        .toLowerCase()
        .contains(destination.name.toLowerCase());
  }

  TripSearchFilter filter(int page,
      {required int seats, double? budget, DateTime? departure}) {
    final utc = departure?.toUtc().toIso8601String();
    return TripSearchFilter(
        page: page,
        limit: 50,
        minSeats: seats,
        originPoint: origin,
        destinationPoint: destination.location,
        destination: destination.name.length <= 255 ? destination.name : null,
        maxPrice: budget,
        date: utc?.substring(0, 10),
        time: utc?.substring(11, 16));
  }
}
