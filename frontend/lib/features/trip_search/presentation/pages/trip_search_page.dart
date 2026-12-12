import 'package:flutter/material.dart';

import '../../../reservations/presentation/pages/ride_journey.dart';

/// Existing route callers enter the fare flow directly.
class TripSearchPage extends StatelessWidget {
  const TripSearchPage({super.key, this.initialDestination});

  final String? initialDestination;

  @override
  Widget build(BuildContext context) =>
      RideJourney(destination: initialDestination ?? '');
}
