import '../../../../app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PassengerFare extends StatelessWidget {
  const PassengerFare({
    super.key,
    required this.origin,
    required this.destination,
    required this.departure,
    required this.available,
    required this.seats,
    required this.contribution,
    required this.totalCost,
    required this.confirmedPassengers,
    required this.totalOccupants,
    required this.routeDistanceKm,
    required this.vehicleCategory,
    required this.fuelType,
    required this.fuelPriceDh,
    required this.fuelConsumption,
    required this.onSeats,
    required this.onSend,
    required this.options,
    this.driver,
    this.vehicle,
  });

  final String origin, destination, departure;
  final String? driver, vehicle, vehicleCategory, fuelType;
  final int available, seats, confirmedPassengers, totalOccupants;
  final double? contribution,
      totalCost,
      routeDistanceKm,
      fuelPriceDh,
      fuelConsumption;
  final ValueChanged<int> onSeats;
  final VoidCallback onSend;
  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : AppColors.onSurface;
    final muted =
        dark ? AppColors.onSurfaceVariant : AppColors.onSurfaceVariant;
    final purple = AppColors.inversePrimary;
    String money(double? amount) =>
        amount == null ? '—' : '${amount.toStringAsFixed(2)} DH';
    TextStyle type(double size, {bool bold = false, Color? color}) =>
        GoogleFonts.plusJakartaSans(
          fontSize: size,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color ?? ink,
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$origin  →  $destination', style: type(16, bold: true)),
            const SizedBox(height: 4),
            Text(departure, style: type(12, color: muted)),
            if (driver != null || vehicle != null) ...[
              const SizedBox(height: 4),
              Text([driver, vehicle].whereType<String>().join(' · '),
                  style: type(12, color: muted)),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Automatic cost sharing', style: type(17, bold: true)),
            const SizedBox(height: 10),
            _line(
                'Actual route distance',
                routeDistanceKm == null
                    ? '—'
                    : '${routeDistanceKm!.toStringAsFixed(2)} km',
                type),
            _line(
                'Vehicle profile',
                [vehicleCategory, fuelType]
                        .whereType<String>()
                        .join(' · ')
                        .isEmpty
                    ? '—'
                    : [vehicleCategory, fuelType]
                        .whereType<String>()
                        .join(' · '),
                type),
            _line(
                'Fuel profile',
                '${money(fuelPriceDh)}/L · ${fuelConsumption?.toStringAsFixed(1) ?? '—'} L/100 km',
                type),
            _line('Estimated total fuel cost', money(totalCost), type),
            _line('Confirmed passengers', '$confirmedPassengers', type),
            _line('Occupants including driver', '$totalOccupants', type),
            const Divider(height: 20),
            _line(
                'Estimated contribution per person', money(contribution), type,
                highlight: true),
            const SizedBox(height: 4),
            Text(
                'The driver is included in the split. The estimate changes automatically when a passenger confirms or cancels.',
                style: type(11, color: muted)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
                child: Text('Seats to reserve', style: type(14, bold: true))),
            IconButton(
              tooltip: 'Decrease seats',
              onPressed: seats <= 1 ? null : () => onSeats(seats - 1),
              icon: const Icon(Icons.remove_circle_outline),
            ),
            Text('$seats', style: type(16, bold: true)),
            IconButton(
              tooltip: 'Increase seats',
              onPressed: seats >= available ? null : () => onSeats(seats + 1),
              icon: const Icon(Icons.add_circle_outline),
            ),
          ]),
        ),
      ),
      ...options,
      const SizedBox(height: 10),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: purple),
        onPressed: available >= seats && contribution != null ? onSend : null,
        icon: const Icon(Icons.event_seat_outlined),
        label: Text('Request $seats seat${seats == 1 ? '' : 's'}'),
      ),
    ]);
  }

  Widget _line(String label, String value,
          TextStyle Function(double, {bool bold, Color? color}) type,
          {bool highlight = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: type(12))),
          Text(value,
              style: type(13,
                  bold: true,
                  color: highlight ? AppColors.inversePrimary : null)),
        ]),
      );
}
