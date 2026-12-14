import '../../../../app/theme/app_colors.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/journey_api.dart';
import 'journey_map.dart';

const _background = AppColors.surface;
const _surface = AppColors.surfaceContainerLow;
const _raised = AppColors.surfaceContainerHigh;
const _accent = AppColors.inversePrimary;
const _text = AppColors.onSurface;
const _muted = AppColors.onSurfaceVariant;

class ConfirmedRide extends StatefulWidget {
  const ConfirmedRide(
      {super.key,
      required this.ride,
      required this.onChat,
      required this.onSend,
      required this.onCancel,
      required this.online});
  final RideData ride;
  final VoidCallback onChat, onCancel;
  final Future<void> Function(String) onSend;
  final bool online;
  @override
  State<ConfirmedRide> createState() => _ConfirmedRideState();
}

class _ConfirmedRideState extends State<ConfirmedRide> {
  final message =
      TextEditingController(text: 'Je vous attends au point de rendez-vous.');
  bool sending = false;
  int camera = 0;
  Timer? expiry;
  double? firstDistance;
  RideData get r => widget.ride;
  RideData get trip => r['trip'];
  String get pickup => r['pickup_address'] ?? trip['origin'];
  String get destination => r['destination_address'] ?? trip['destination'];
  String get name => trip['driver']?['fullName'] ?? 'Conducteur';
  String get reference => r['id'].toString().split('-').first.toUpperCase();
  bool get arrived => r['arrivedAt'] != null;
  double get total {
    final accepted = (r['accepted_price'] as num?)?.toDouble();
    return accepted == null
        ? ((trip['contributionDh'] as num?)?.toDouble() ?? 0)
        : accepted * (r['seatsBooked'] as num).toInt();
  }

  Color get ink => _text;
  Color get blue => _accent;
  Color get paper => _background;
  Color get pale => _surface;
  Color get muted => _muted;
  bool get fresh {
    final stamp = DateTime.tryParse(r['location']?['updatedAt'] ?? '');
    return stamp != null &&
        DateTime.now().difference(stamp) < const Duration(minutes: 1);
  }

  bool get live => widget.online && fresh;
  double? get distance =>
      live ? (r['route']?['meters'] as num?)?.toDouble() : null;
  String get departure => DateFormat('dd/MM/yyyy · HH:mm')
      .format(DateTime.parse(trip['departureAt']).toLocal());
  @override
  void initState() {
    super.initState();
    track();
  }

  @override
  void didUpdateWidget(ConfirmedRide oldWidget) {
    super.didUpdateWidget(oldWidget);
    track();
  }

  void track() {
    expiry?.cancel();
    if (!fresh) return;
    final end = DateTime.parse(r['location']['updatedAt'])
        .add(const Duration(minutes: 1));
    expiry = Timer(end.difference(DateTime.now()), () {
      if (mounted) setState(() {});
    });
    if (distance != null && distance! > 0) {
      firstDistance ??= distance;
    }
  }

  @override
  void dispose() {
    expiry?.cancel();
    message.dispose();
    super.dispose();
  }

  TextStyle type(double size, {bool bold = false, Color? color}) =>
      GoogleFonts.plusJakartaSans(
          fontSize: size,
          height: 1.34,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          color: color ?? ink);
  void toast(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> share() async {
    final summary =
        'SmartCar · #$reference\n$pickup → $destination\n$departure\nConducteur : $name\n${total.toStringAsFixed(2)} DH · Contribution estimée par personne';
    final copy = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: const Text('Partager le trajet'),
                content: SelectableText(summary),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Fermer')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Copier les détails'))
                ]));
    if (copy == true) {
      await Clipboard.setData(ClipboardData(text: summary));
      if (mounted) toast('Détails copiés pour le partage.');
    }
  }

  Future<void> send() async {
    final text = message.text.trim();
    if (sending || text.isEmpty) return;
    setState(() => sending = true);
    try {
      await widget.onSend(text);
      if (mounted) {
        message.clear();
        toast('Message envoyé.');
      }
    } catch (_) {
      if (mounted) toast('Envoi impossible. Réessayez.');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Widget box(Widget child,
          {bool white = false, double padding = 14, double radius = 20}) =>
      Container(
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
              color: white ? _raised : pale,
              border: Border.all(color: _accent.withAlpha(42)),
              borderRadius: BorderRadius.circular(radius)),
          child: child);
  Widget badge(String label, IconData icon) => box(
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: blue, size: 15),
        const SizedBox(width: 5),
        Flexible(child: Text(label, style: type(11, bold: true)))
      ]),
      white: true,
      padding: 8);
  Widget mapPanel() {
    final endpoints = journeyEndpointsFromRide(r);
    final hasCoordinates =
        endpoints.pickup != null || endpoints.destination != null;
    final showMap = hasCoordinates || live;
    return SizedBox(
        height: showMap ? 365 : 245,
        child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: _surface),
              if (showMap)
                JourneyMap(
                    key: ValueKey((camera, live, hasCoordinates)),
                    ride: r,
                    moving: false,
                    embedded: true,
                    accentColor: _accent,
                    fullRoute: true)
              else
                Center(
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 45, 24, 52),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          CircleAvatar(
                              radius: 25,
                              backgroundColor: _accent,
                              child: Icon(
                                  arrived
                                      ? Icons.check
                                      : Icons.location_on_outlined,
                                  color: Colors.white,
                                  size: 27)),
                          const SizedBox(height: 10),
                          Text(
                              hasCoordinates
                                  ? pickup
                                  : 'Les coordonnées de prise en charge et de destination ne sont pas disponibles. La carte ne peut pas être affichée.',
                              style: type(16, bold: true),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center)
                        ]))),
              Positioned(
                  left: 12,
                  right: 12,
                  top: 12,
                  child: Row(children: [
                    Flexible(
                        child: badge(
                            live
                                ? 'Trajet confirmé • Suivi direct'
                                : 'Trajet confirmé',
                            Icons.verified_outlined)),
                    const SizedBox(width: 8),
                    Material(
                        shape: const CircleBorder(),
                        color: paper,
                        child: IconButton(
                            tooltip: 'Partager le trajet',
                            onPressed: share,
                            icon: Icon(Icons.share_outlined,
                                color: blue, size: 20)))
                  ])),
              Positioned(
                  bottom: 32,
                  left: 12,
                  right: 12,
                  child: Row(children: [
                    Expanded(
                        child: box(
                            Row(children: [
                              Icon(Icons.near_me_outlined,
                                  color: blue, size: 19),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(
                                      arrived
                                          ? 'Arrivée signalée par $name'
                                          : live
                                              ? 'Position partagée • $name'
                                              : 'Départ prévu • $departure',
                                      style: type(12, bold: true),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis))
                            ]),
                            white: true,
                            padding: 12,
                            radius: 16)),
                    if (showMap) ...[
                      const SizedBox(width: 8),
                      Material(
                          shape: const CircleBorder(),
                          color: paper,
                          child: IconButton(
                              tooltip: 'Recentrer la carte',
                              onPressed: () => setState(() => camera++),
                              icon: Icon(Icons.my_location, color: blue)))
                    ]
                  ]))
            ])));
  }

  Widget status() {
    final route = live ? r['route'] : null;
    final num? seconds = route?['seconds'];
    final meters = distance;
    final progress = arrived
        ? 1.0
        : meters != null && firstDistance != null
            ? (1 - meters / firstDistance!).clamp(0.0, 1.0)
            : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              arrived
                  ? 'Au point de rendez-vous'
                  : live
                      ? 'Suivi GPS actif'
                      : 'En attente du conducteur',
              style: type(12, bold: true, color: blue)),
          const SizedBox(height: 5),
          Semantics(
              liveRegion: true,
              child: Text(
                  arrived
                      ? 'Votre conducteur est arrivé !'
                      : live
                          ? 'Suivez votre conducteur'
                          : 'Votre trajet est confirmé !',
                  style: type(21, bold: true))),
          const SizedBox(height: 6),
          Text(
              arrived
                  ? 'Arrivée signalée à ${DateFormat("HH:mm").format(DateTime.parse(r["arrivedAt"]).toLocal())}.'
                  : live
                      ? 'Point de rendez-vous : $pickup.'
                      : r['location']?['updatedAt'] != null
                          ? 'Dernière position connue : ${DateFormat("HH:mm").format(DateTime.parse(r["location"]["updatedAt"]).toLocal())}. Position GPS ancienne; ETA indisponible.'
                          : widget.online
                              ? 'La position de $name apparaîtra dès qu’elle sera partagée.'
                              : 'Suivi indisponible. Vérifiez votre connexion.',
              style: type(13, color: muted))
        ])),
        if (!arrived && seconds != null) ...[
          const SizedBox(width: 10),
          box(
              Column(children: [
                Icon(Icons.schedule, color: blue),
                Text('${(seconds / 60).ceil()} min',
                    style: type(17, color: blue, bold: true)),
                Text('ETA estimée', style: type(10, color: muted)),
                if (meters != null)
                  Text('${(meters / 1000).toStringAsFixed(1)} km',
                      style: type(12))
              ]),
              padding: 11)
        ]
      ]),
      if (progress != null) ...[
        const SizedBox(height: 15),
        LinearProgressIndicator(
            value: progress,
            color: _accent,
            backgroundColor: pale,
            borderRadius: BorderRadius.circular(9),
            minHeight: 7),
        const SizedBox(height: 5),
        Text(
            arrived
                ? 'Arrivée confirmée'
                : '${(progress * 100).round()} % de la distance parcourue depuis le début du suivi',
            style: type(11, color: blue))
      ]
    ]);
  }

  Widget driver() {
    final d = trip['driver'], v = trip['vehicle'];
    final String? plate = v?['registrationNumber'];
    return box(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          CircleAvatar(
              backgroundColor: paper,
              radius: 25,
              child: Text(
                  name.trim().isEmpty
                      ? '–'
                      : name.trim().characters.first.toUpperCase(),
                  style: type(21, bold: true, color: blue))),
          if (d?['universityVerified'] == true)
            Positioned(
                bottom: -3,
                right: -2,
                child: Icon(Icons.verified,
                    size: 20, semanticLabel: 'Vérifié', color: blue))
        ]),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: type(17, bold: true)),
          Wrap(spacing: 6, runSpacing: 4, children: [
            Text(r['rating'] == null ? 'Pas encore noté' : '★ ${r["rating"]}',
                style: type(12, color: blue, bold: true)),
            if (r['trips'] != null)
              Text('(${r["trips"]} trajets)', style: type(12))
          ]),
          if (d?['university'] != null)
            Text(d['university'], style: type(12, color: muted)),
          if (d?['universityVerified'] == true)
            Text('Université vérifiée', style: type(11, color: blue))
        ]))
      ]),
      const SizedBox(height: 14),
      if (v != null)
        box(
            Row(children: [
              Icon(Icons.directions_car_outlined, color: blue),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                        [v['make'], v['model'], v['color']]
                            .whereType<String>()
                            .join(' • '),
                        style: type(13, bold: true)),
                    if (plate != null)
                      SelectableText(plate,
                          style: type(14, bold: true, color: blue))
                  ]))
            ]),
            white: true,
            padding: 12),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
            child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    foregroundColor: _accent,
                    side: BorderSide(color: _accent.withAlpha(150)),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    minimumSize: const Size(0, 48)),
                onPressed: null,
                icon: const Icon(Icons.phone_outlined, size: 18),
                label: const Text('Appeler'))),
        const SizedBox(width: 8),
        Expanded(
            child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _background,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    minimumSize: const Size(0, 48)),
                onPressed: widget.onChat,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Message')))
      ]),
      const SizedBox(height: 6),
      Text('Numéro non communiqué', style: type(11, color: muted)),
      const SizedBox(height: 12),
      TextField(
          controller: message,
          style: type(13),
          enabled: !sending,
          maxLength: 500,
          maxLines: 2,
          minLines: 1,
          decoration: InputDecoration(
              counterText: '',
              hintText: 'Message au conducteur',
              filled: true,
              fillColor: paper,
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none),
              prefixIcon:
                  Icon(Icons.quickreply_outlined, color: blue, size: 18),
              suffixIcon: IconButton(
                  onPressed: sending || !widget.online ? null : send,
                  tooltip: 'Envoyer au conducteur',
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(Icons.send_outlined, color: blue, size: 20))))
    ]));
  }

  Widget details() {
    Widget stop(String title, String place, Color color) => Row(children: [
          Icon(Icons.circle, size: 11, color: color),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title, style: type(11, color: muted)),
                Text(place, style: type(15, bold: true))
              ]))
        ]);
    return box(
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 8,
          runSpacing: 5,
          children: [
            Text('Détails de la course réservée', style: type(14, bold: true)),
            Text('Trajet #$reference', style: type(12, color: blue))
          ]),
      const SizedBox(height: 14),
      stop('Prise en charge', pickup, _accent),
      const SizedBox(height: 12),
      stop('Dépose', destination, blue),
      const SizedBox(height: 12),
      Text('Départ prévu • $departure', style: type(12, color: muted)),
      const SizedBox(height: 12),
      box(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.payments_outlined, color: blue, size: 19),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(
                      r['accepted_price'] == null
                          ? 'Part estimée par personne'
                          : 'Tarif convenu fixe',
                      style: type(12))),
              Text('${total.toStringAsFixed(2)} DH',
                  style: type(18, color: blue, bold: true))
            ]),
            if (r['accepted_price'] == null) ...[
              Text(
                  'Actual route · ${(trip['routeDistanceKm'] as num?)?.toDouble().toStringAsFixed(2) ?? '—'} km',
                  style: type(12, color: muted)),
              Text(
                  'Vehicle · ${trip['vehicleCategory'] ?? '—'} · ${trip['fuelType'] ?? '—'}',
                  style: type(12, color: muted)),
              Text(
                  'Fuel profile · ${(trip['fuelPriceDh'] as num?)?.toDouble().toStringAsFixed(2) ?? '—'} DH/L · ${(trip['fuelConsumptionLPer100Km'] as num?)?.toDouble().toStringAsFixed(1) ?? '—'} L/100 km',
                  style: type(12, color: muted)),
              Text(
                  'Coût total estimé · ${((trip['estimatedTotalCostDh'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} DH',
                  style: type(12, color: muted)),
              Text(
                  '${trip['confirmedPassengerCount'] ?? 0} passagers confirmés · ${trip['totalOccupants'] ?? 1} occupants avec conducteur',
                  style: type(12, color: muted)),
            ] else
              Text(
                  '${r["seatsBooked"]} × ${r["accepted_price"]} DH • Paiement en espèces',
                  style: type(12, color: muted)),
            if ((trip['pricingHistory'] as List<dynamic>?)?.isNotEmpty ==
                true) ...[
              const SizedBox(height: 8),
              Text('Historique des ajustements', style: type(12, bold: true)),
              for (final item
                  in (trip['pricingHistory'] as List<dynamic>).reversed.take(4))
                Text(
                  '${item['reason']} · ${item['previousContributionDh'] == null ? 'estimation initiale' : '${((item['previousContributionDh'] as num).toDouble()).toStringAsFixed(2)} → ${((item['contributionDh'] as num).toDouble()).toStringAsFixed(2)} DH / personne'}',
                  style: type(11, color: muted),
                ),
            ],
          ]),
          white: true,
          padding: 12)
    ]));
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
      color: _background,
      child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            mapPanel(),
            Transform.translate(
                offset: const Offset(0, -20),
                child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    decoration: BoxDecoration(
                        color: paper,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(30))),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                              child: Container(
                                  height: 6,
                                  width: 50,
                                  decoration: BoxDecoration(
                                      color: _raised,
                                      borderRadius:
                                          BorderRadius.circular(10)))),
                          const SizedBox(height: 18),
                          status(),
                          const SizedBox(height: 20),
                          driver(),
                          const SizedBox(height: 16),
                          details(),
                          if (r['canCancel'] == true) ...[
                            const SizedBox(height: 12),
                            TextButton.icon(
                                style: TextButton.styleFrom(
                                    foregroundColor:
                                        Theme.of(context).colorScheme.error),
                                onPressed: widget.onCancel,
                                icon: const Icon(Icons.close),
                                label: const Text('Annuler le trajet'))
                          ]
                        ])))
          ]));
}
