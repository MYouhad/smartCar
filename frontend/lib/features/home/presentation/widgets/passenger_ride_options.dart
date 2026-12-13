import 'package:flutter/material.dart';

/// The two directions stay explicit: request a driver or browse published rides.
class PassengerRideOptions extends StatelessWidget {
  const PassengerRideOptions(
      {super.key, required this.onRequest, required this.onExplore});
  final VoidCallback onRequest, onExplore;
  Widget _option(BuildContext context,
          {required IconData icon,
          required String title,
          required String description,
          required String action,
          required VoidCallback onTap,
          required bool primary,
          required bool wide}) =>
      Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: const Color(0xff28183B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(icon, size: 22, color: const Color(0xffC6AAFF)),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(title,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)))
                  ]),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                      constraints: BoxConstraints(minHeight: wide ? 40 : 0),
                      child: Text(description,
                          style: const TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: Color(0xffB9ADC9)))),
                  const SizedBox(height: 12),
                  if (primary)
                    FilledButton(
                        onPressed: onTap,
                        style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xff7040C8),
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(44)),
                        child: Text(action))
                  else
                    OutlinedButton(
                        onPressed: onTap,
                        style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xffC6AAFF),
                            minimumSize: const Size.fromHeight(44),
                            side: const BorderSide(color: Color(0xff45325B))),
                        child: Text(action)),
                ])),
      );
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final request = _option(context,
            icon: Icons.route_outlined,
            title: 'Request a Ride',
            description:
                'Send a ride request and let available drivers find you.',
            action: 'Request a Ride',
            onTap: onRequest,
            primary: false,
            wide: box.maxWidth >= 600);
        final explore = _option(context,
            icon: Icons.directions_car_outlined,
            title: 'Search a Trip',
            description: 'Explore available rides published by drivers.',
            action: 'Search Trips',
            onTap: onExplore,
            primary: true,
            wide: box.maxWidth >= 600);
        // At 600+: 2 * ((availableWidth - 16) / 2) + 16 = availableWidth.
        if (box.maxWidth >= 600) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: explore),
            const SizedBox(width: 16),
            Expanded(child: request)
          ]);
        }
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [explore, const SizedBox(height: 12), request]);
      });
}
