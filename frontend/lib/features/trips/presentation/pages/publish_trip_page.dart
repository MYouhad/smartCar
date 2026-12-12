import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';

import '../../../vehicles/presentation/vehicle_theme.dart';
import '../../domain/entities/trip.dart';
import 'trip_form.dart';

class PublishTripPage extends StatelessWidget {
  const PublishTripPage({super.key, this.isPreview = false, this.tripToEdit});

  final bool isPreview;
  final Trip? tripToEdit;

  @override
  Widget build(BuildContext context) => Theme(
        data: driverTheme(),
        child: Scaffold(
          drawer: const AppDrawer(),
          backgroundColor: driverSurface,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: TripForm(isPreview: isPreview, tripToEdit: tripToEdit),
              ),
            ),
          ),
        ),
      );
}
