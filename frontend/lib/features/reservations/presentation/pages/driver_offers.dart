import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:maplibre/maplibre.dart';
import '../../data/journey_api.dart';
import 'journey_map.dart';

enum _Sort { recommended, price, departure, rating }

class DriverOffers extends StatefulWidget {
  const DriverOffers(
      {super.key,
      required this.rows,
      required this.available,
      required this.status,
      required this.online,
      required this.onProfile,
      required this.onChoose,
      required this.onRadar});
  final List<RideData> rows;
  final bool Function(RideData) available;
  final String Function(RideData) status;
  final bool online;
  final ValueChanged<RideData> onProfile, onChoose;
  final VoidCallback onRadar;
  @override
  State<DriverOffers> createState() => _DriverOffersState();
}

class _DriverOffersState extends State<DriverOffers> {
  _Sort sort = _Sort.recommended;
  bool get dark => Theme.of(context).brightness == Brightness.dark;
  Color get paper => dark ? const Color(0xff122737) : Colors.white;
  Color get ink => dark ? Colors.white : const Color(0xff111d23);
  Color get blue => dark ? const Color(0xff94d4ff) : const Color(0xff0061a7);
  Color get ice => dark ? const Color(0xff203b50) : const Color(0xffe9f6fd);
  Color get muted => dark ? const Color(0xffbed4e3) : const Color(0xff465464);
  TextStyle type(double size, {Color? color, bool strong = false}) =>
      GoogleFonts.plusJakartaSans(
          color: color ?? ink,
          fontSize: size,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
          height: 1.36);
  num fare(RideData r) => r['driver_price'];
  num delta(RideData r) =>
      num.parse((fare(r) - (r['offered_price'] as num)).toStringAsFixed(2));
  double stars(RideData r) => double.tryParse('${r["rating"]}') ?? -1;
  DateTime departure(RideData r) =>
      DateTime.parse(r['trip']['departureAt']).toLocal();
  int compare(RideData a, RideData b) {
    final active =
        (widget.available(a) ? 0 : 1).compareTo(widget.available(b) ? 0 : 1);
    if (active != 0) return active;
    final order = switch (sort) {
      _Sort.recommended =>
        delta(a).clamp(0, 999999).compareTo(delta(b).clamp(0, 999999)),
      _Sort.price => fare(a).compareTo(fare(b)),
      _Sort.departure => departure(a).compareTo(departure(b)),
      _Sort.rating => stars(b).compareTo(stars(a))
    };
    if (order != 0) return order;
    final rating = stars(b).compareTo(stars(a));
    if (rating != 0) return rating;
    return departure(a).compareTo(departure(b));
  }

  Widget card(Widget child, {double padding = 16, Key? key}) => Container(
      key: key,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
          color: paper,
          borderRadius: BorderRadius.circular(5),
          boxShadow: const [
            BoxShadow(
                blurRadius: 16, offset: Offset(0, 4), color: Color(0x0e0061a7))
          ]),
      child: child);
  Widget tag(String label, {IconData? icon, bool accent = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: accent && !dark ? const Color(0xffd3e7ff) : ice,
          borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 15, color: blue),
          const SizedBox(width: 5)
        ],
        Flexible(child: Text(label, style: type(11, strong: true)))
      ]));
  Widget line(IconData icon, String text) => Row(children: [
        Icon(icon, color: blue, size: 17),
        const SizedBox(width: 7),
        Expanded(child: Text(text, style: type(13, strong: true)))
      ]);
  Widget summary(RideData r) {
    final trip = r['trip'];
    final count = r['seatsBooked'];
    return card(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        CircleAvatar(
            radius: 16,
            backgroundColor: ice,
            child: Icon(Icons.directions_car_outlined, size: 18, color: blue)),
        const SizedBox(width: 8),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('TRAJET CAMPUS', style: type(11, color: muted)),
          Text('${trip["origin"]} → ${trip["destination"]}',
              style: type(16, strong: true))
        ])),
        IconButton(
            tooltip: 'Retour au radar',
            onPressed: widget.onRadar,
            icon: Icon(Icons.radar, color: blue))
      ]),
      const SizedBox(height: 10),
      Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          decoration: BoxDecoration(
              color: ice, borderRadius: BorderRadius.circular(22)),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              runSpacing: 5,
              children: [
                Text('Offre : ${r["offered_price"]} DH / siège',
                    style: type(12, color: blue, strong: true)),
                Text('$count passager${count == 1 ? "" : "s"}', style: type(12))
              ])),
      const SizedBox(height: 10),
      Text('Départ : ${r["pickup_address"] ?? trip["origin"]}', style: type(13))
    ]));
  }

  Widget preview(RideData r) {
    final points = <Geographic>[];
    for (final key in ['pickup', 'destination']) {
      final lat = r['${key}_latitude'], lon = r['${key}_longitude'];
      if (lat is num && lon is num) {
        points.add(Geographic(lat: lat.toDouble(), lon: lon.toDouble()));
      }
    }
    final map = rideMapsAvailable && points.length == 2;
    return card(
        Material(
            color: paper,
            child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: Icon(Icons.map_outlined, color: blue),
                title: Text(map ? 'Aperçu carte' : 'Aperçu du trajet',
                    style: type(14, strong: true)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  if (map)
                    SizedBox(
                        height: 205,
                        child: MapLibreMap(
                            options: MapOptions(
                                style: MapStyle.url(
                                    'https://tiles.openfreemap.org/styles/positron'),
                                initCamera: CameraUpdate.points(points,
                                    padding: const EdgeInsets.all(40))),
                            children: [
                              WidgetLayer(markers: [
                                for (int i = 0; i < 2; i++)
                                  Marker(
                                      point: points[i],
                                      size: const Size.square(36),
                                      child: Icon(
                                          i == 0
                                              ? Icons.trip_origin
                                              : Icons.location_on,
                                          size: 32,
                                          color: const Color(0xff0061a7),
                                          semanticLabel: i == 0
                                              ? 'Départ'
                                              : 'Destination'))
                              ])
                            ])),
                  line(Icons.trip_origin,
                      r['pickup_address'] ?? r['trip']['origin']),
                  const SizedBox(height: 8),
                  line(Icons.location_on_outlined,
                      r['destination_address'] ?? r['trip']['destination']),
                  const SizedBox(height: 10),
                  Text(
                      'La position du conducteur sera visible après confirmation s’il la partage.',
                      style: type(12, color: muted))
                ])),
        padding: 0);
  }

  Widget offer(RideData r) {
    final t = r['trip'], d = t['driver'], v = t['vehicle'];
    final String name = d?['fullName'] ?? 'Conducteur';
    final seats = t['availableSeats'];
    final valid = widget.available(r);
    final diff = delta(r);
    final price = fare(r);
    final label = !valid
        ? widget.status(r)
        : diff == 0
            ? 'A accepté votre tarif'
            : 'Contre-offre du conducteur';
    final model = v == null
        ? 'Véhicule non précisé'
        : '${v["make"]} ${v["model"]}${v["color"] == null ? "" : " • ${v["color"]}"}';
    return card(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                flex: 2,
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: tag(label,
                        icon: !valid
                            ? Icons.timer_off_outlined
                            : diff == 0
                                ? Icons.check_circle_outline
                                : Icons.swap_horiz,
                        accent: diff == 0))),
            const SizedBox(width: 8),
            Flexible(
                flex: 1,
                fit: FlexFit.loose,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('$price DH',
                          style: type(21, color: blue, strong: true)),
                      Text('/ siège', style: type(11, color: muted))
                    ]))
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Stack(clipBehavior: Clip.none, children: [
              CircleAvatar(
                  radius: 26,
                  backgroundColor: ice,
                  child: Text(
                      name.trim().isEmpty
                          ? '–'
                          : name.trim().characters.first.toUpperCase(),
                      style: type(22, color: blue, strong: true))),
              if (d?['universityVerified'] == true)
                Positioned(
                    bottom: -2,
                    right: -3,
                    child: Icon(Icons.verified,
                        color: blue,
                        semanticLabel: 'Université vérifiée',
                        size: 21))
            ]),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(name, style: type(17, strong: true)),
                  if (d?['university'] != null)
                    Text(d['university'], style: type(12, color: muted)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 9, runSpacing: 4, children: [
                    Text(stars(r) < 0 ? 'Pas encore noté' : '★ ${r["rating"]}',
                        style: type(12, color: blue, strong: true)),
                    if (r['trips'] != null)
                      Text('${r["trips"]} trajets',
                          style: type(12, color: muted))
                  ])
                ]))
          ]),
          const SizedBox(height: 14),
          if (diff != 0) ...[
            tag('${diff > 0 ? "+" : ""}$diff DH par siège par rapport à votre offre',
                icon: Icons.info_outline),
            const SizedBox(height: 8)
          ],
          Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                  color: ice, borderRadius: BorderRadius.circular(22)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    line(Icons.directions_car_outlined, model),
                    const SizedBox(height: 8),
                    line(Icons.schedule,
                        'Départ le ${DateFormat("dd/MM à HH:mm").format(departure(r))}'),
                    const SizedBox(height: 8),
                    Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          Text(
                              '$seats place${seats == 1 ? "" : "s"} libre${seats == 1 ? "" : "s"}',
                              style: type(12, color: muted)),
                          Text('Total : ${price * r["seatsBooked"]} DH',
                              style: type(13, color: blue, strong: true))
                        ])
                  ])),
          const SizedBox(height: 16),
          Row(children: [
            TextButton(
                style: TextButton.styleFrom(
                    backgroundColor: ice,
                    foregroundColor: ink,
                    minimumSize: const Size(68, 48)),
                onPressed: () => widget.onProfile(r),
                child: const Text('Profil')),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        minimumSize: const Size(0, 48)),
                    onPressed: valid && widget.online
                        ? () => widget.onChoose(r)
                        : null,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: Text(
                        !valid
                            ? widget.status(r)
                            : diff == 0
                                ? 'Accepter l’offre'
                                : 'Accepter à $price DH',
                        textAlign: TextAlign.center)))
          ])
        ]),
        key: ValueKey(r['id']));
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows.where((r) => r['driver_price'] != null).toList()
      ..sort(compare);
    final count = rows.where(widget.available).length;
    final first = widget.rows.first;
    return ListView(
        padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width < 360 ? 12 : 20,
            10,
            MediaQuery.sizeOf(context).width < 360 ? 12 : 20,
            24),
        children: [
          Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              runSpacing: 6,
              children: [
                Semantics(
                    liveRegion: true,
                    child: Text(
                        '$count offre${count == 1 ? "" : "s"} disponible${count == 1 ? "" : "s"}',
                        style: type(13, strong: true))),
                tag(widget.online ? 'En direct' : 'Hors connexion',
                    icon: widget.online ? Icons.sensors : Icons.wifi_off)
              ]),
          const SizedBox(height: 14),
          summary(first),
          const SizedBox(height: 16),
          preview(first),
          const SizedBox(height: 10),
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final item in _Sort.values)
                  Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                          selected: sort == item,
                          selectedColor: const Color(0xff0061a7),
                          backgroundColor: paper,
                          checkmarkColor: Colors.white,
                          shape: const StadiumBorder(),
                          side: BorderSide.none,
                          label: Text(
                              [
                                'Recommandé',
                                'Prix le plus bas',
                                'Départ le plus tôt',
                                'Mieux noté'
                              ][item.index],
                              style: type(13,
                                  strong: true,
                                  color: sort == item ? Colors.white : ink)),
                          onSelected: (_) => setState(() => sort = item)))
              ])),
          if (count == 0) ...[
            const SizedBox(height: 14),
            card(Column(children: [
              Text('Aucune offre disponible pour le moment.', style: type(14)),
              TextButton(
                  onPressed: widget.onRadar,
                  child: const Text('Retour à la recherche'))
            ]))
          ],
          for (final r in rows) ...[const SizedBox(height: 14), offer(r)]
        ]);
  }
}
