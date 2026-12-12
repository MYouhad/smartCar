import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/journey_api.dart';

const _blue = Color(0xff0061a7),
    _sky = Color(0xff0096ff),
    _ink = Color(0xff111d23);
TextStyle _type(double size, Color color, {bool bold = false}) =>
    GoogleFonts.plusJakartaSans(
        fontSize: size,
        height: 1.36,
        color: color,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500);

class SearchRadar extends StatelessWidget {
  const SearchRadar(
      {super.key,
      required this.ride,
      required this.requests,
      required this.responses,
      required this.onPrice,
      required this.onCancel,
      required this.onView,
      required this.online,
      required this.onDrivers});
  final RideData ride;
  final int requests, responses;
  final bool online;
  final ValueChanged<int>? onPrice;
  final VoidCallback onCancel, onView, onDrivers;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : _ink;
    final blue = dark ? const Color(0xff96d5ff) : _blue;
    final paper = dark ? const Color(0xff102433) : Colors.white;
    final pale = dark ? const Color(0xff19364c) : const Color(0xffe9f6fd);
    final soft = dark ? const Color(0xff203b51) : const Color(0xffe3f0f8);
    final narrow = MediaQuery.sizeOf(context).width < 365;
    final trip = ride['trip'];
    final int? negotiatedPrice = (ride['offered_price'] as num?)?.toInt();
    final int price =
        negotiatedPrice ?? ((trip['contributionDh'] as num?)?.ceil() ?? 0);
    final int seats = (ride['seatsBooked'] as num).toInt();
    final String origin = trip['origin'], destination = trip['destination'];
    final time =
        TimeOfDay.fromDateTime(DateTime.parse(trip['departureAt']).toLocal())
            .format(context);
    final hasReply = responses > 0;
    Widget stop(Color color, String text) => Row(children: [
          Icon(Icons.circle, color: color, size: 11),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: _type(14, ink, bold: true)))
        ]);
    Widget step(bool up) => IconButton.filled(
        tooltip: up ? 'Augmenter l’offre' : 'Diminuer l’offre',
        style: IconButton.styleFrom(
            backgroundColor: up ? _sky : soft,
            foregroundColor: up ? Colors.white : ink,
            minimumSize: const Size.square(46)),
        onPressed: negotiatedPrice == null ||
                onPrice == null ||
                (up ? price >= 999999 : price <= 1)
            ? null
            : () => onPrice!(
                up ? math.min(999999, price + 5) : math.max(1, price - 5)),
        icon: Icon(up ? Icons.add : Icons.remove));
    return ColoredBox(
        color: paper,
        child: ListView(
            key: const PageStorageKey('radar'),
            padding: EdgeInsets.zero,
            children: [
              AspectRatio(
                  aspectRatio: 1.04,
                  child: LayoutBuilder(builder: (context, box) {
                    final width = box.maxWidth;
                    final height = box.maxHeight;
                    Widget label(String text, double x, double y, Color dot) =>
                        Positioned(
                            left: x * width,
                            top: y * height,
                            child: Container(
                                constraints:
                                    BoxConstraints(maxWidth: width * .48),
                                padding: const EdgeInsets.symmetric(
                                    vertical: 5, horizontal: 9),
                                decoration: BoxDecoration(
                                    color: paper,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Colors.black12,
                                          blurRadius: 5,
                                          offset: Offset(0, 2))
                                    ]),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.circle, color: dot, size: 7),
                                      const SizedBox(width: 5),
                                      Flexible(
                                          child: Text(text,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style:
                                                  _type(11, ink, bold: true)))
                                    ])));
                    Widget marker(
                            double x, double y, IconData icon, Color color) =>
                        Positioned(
                            left: width * x - 16,
                            top: height * y - 16,
                            child: CircleAvatar(
                                radius: 16,
                                backgroundColor: color,
                                child:
                                    Icon(icon, size: 18, color: Colors.white)));
                    return Stack(fit: StackFit.expand, children: [
                      _RadarBackdrop(active: online && !hasReply, dark: dark),
                      marker(.345, .56, Icons.school_outlined, _blue),
                      marker(.76, .245, Icons.sports_score, _ink),
                      label(origin, .07, .39, _blue),
                      label(destination, .5, .1, const Color(0xffbd231a)),
                      Align(
                          alignment: const Alignment(0, -.94),
                          child: Material(
                              color: paper,
                              elevation: 3,
                              shadowColor: Colors.black26,
                              borderRadius: BorderRadius.circular(30),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 6),
                                  child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.circle,
                                            size: 10, color: blue),
                                        const SizedBox(width: 8),
                                        Flexible(
                                            child: Text(
                                                !online
                                                    ? 'Connexion interrompue'
                                                    : hasReply
                                                        ? 'Réponse reçue'
                                                        : 'Radar actif • Recherche en cours',
                                                style:
                                                    _type(12, ink, bold: true)))
                                      ])))),
                      Positioned(
                          left: 16,
                          bottom: 30,
                          child:
                              Text('Schéma du trajet', style: _type(11, ink))),
                      Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                              height: 24,
                              decoration: BoxDecoration(
                                  color: paper,
                                  borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(30))),
                              child: Center(
                                  child: Container(
                                      width: 48,
                                      height: 5,
                                      decoration: BoxDecoration(
                                          color: soft,
                                          borderRadius:
                                              BorderRadius.circular(12))))))
                    ]);
                  })),
              Padding(
                  padding: EdgeInsets.fromLTRB(
                      narrow ? 14 : 20, 10, narrow ? 14 : 20, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    Semantics(
                                        liveRegion: true,
                                        child: Text(
                                            hasReply
                                                ? 'Offres disponibles'
                                                : 'Recherche de votre trajet…',
                                            style: _type(18, ink, bold: true))),
                                    const SizedBox(height: 5),
                                    Text(
                                        hasReply
                                            ? 'Comparez les réponses avant de confirmer votre trajet.'
                                            : 'Votre offre a été envoyée. En attente des réponses des conducteurs.',
                                        style: _type(13, ink))
                                  ])),
                              const SizedBox(width: 10),
                              Material(
                                  color: pale,
                                  borderRadius: BorderRadius.circular(16),
                                  child: IconButton(
                                      tooltip: 'Conducteurs sollicités',
                                      onPressed: onDrivers,
                                      icon: Icon(Icons.radar,
                                          color: blue, size: 26)))
                            ]),
                        const SizedBox(height: 16),
                        Material(
                            color: pale,
                            borderRadius: BorderRadius.circular(22),
                            child: InkWell(
                                onTap: onDrivers,
                                borderRadius: BorderRadius.circular(22),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 11),
                                    child: Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        spacing: 8,
                                        children: [
                                          Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.sensors,
                                                    color: blue, size: 16),
                                                const SizedBox(width: 5),
                                                Flexible(
                                                    child: Text(
                                                        '$responses réponse${responses == 1 ? "" : "s"}',
                                                        style: _type(12, blue,
                                                            bold: true)))
                                              ]),
                                          Text(
                                              '$requests demande${requests == 1 ? "" : "s"} envoyée${requests == 1 ? "" : "s"}',
                                              style: _type(12, ink))
                                        ])))),
                        if (hasReply) ...[
                          const SizedBox(height: 14),
                          FilledButton(
                              onPressed: onView,
                              child: Text('Voir les offres ($responses)'))
                        ],
                        const SizedBox(height: 16),
                        Container(
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                                color: dark ? pale : const Color(0xfff0f9fe),
                                borderRadius: BorderRadius.circular(18)),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        Text(
                                            negotiatedPrice == null
                                                ? 'Part estimée automatiquement'
                                                : 'Votre offre',
                                            style: _type(16, ink, bold: true)),
                                        Text(
                                            negotiatedPrice == null
                                                ? 'Part par personne'
                                                : 'Prix proposé par siège',
                                            style: _type(12, ink))
                                      ]),
                                  const SizedBox(height: 10),
                                  Container(
                                      decoration: BoxDecoration(
                                          color: paper,
                                          borderRadius:
                                              BorderRadius.circular(36)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 6),
                                      child: Row(children: [
                                        if (negotiatedPrice != null)
                                          step(false),
                                        Expanded(
                                            child: Column(children: [
                                          Semantics(
                                              liveRegion: true,
                                              child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                      negotiatedPrice == null
                                                          ? '${(trip['contributionDh'] as num?)?.toDouble().toStringAsFixed(2) ?? '—'} DH'
                                                          : '$price DH',
                                                      style: _type(26, blue,
                                                          bold: true)))),
                                          Text(
                                              negotiatedPrice == null
                                                  ? 'par personne'
                                                  : 'par place',
                                              style: _type(11, ink))
                                        ])),
                                        if (negotiatedPrice != null) step(true)
                                      ])),
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    Icon(
                                        hasReply
                                            ? Icons.lock_outline
                                            : Icons.bolt,
                                        color: blue,
                                        size: 18),
                                    const SizedBox(width: 5),
                                    Expanded(
                                        child: Text(
                                            negotiatedPrice == null
                                                ? '${trip['estimatedTotalCostDh'] ?? '—'} DH de carburant estimés • ${trip['confirmedPassengerCount'] ?? 0} passagers confirmés • ${trip['totalOccupants'] ?? 1} occupants avec conducteur. La contribution évolue avec les confirmations et annulations.'
                                                : '$seats place${seats == 1 ? "" : "s"} • ${price * seats} DH au total\n${hasReply ? "Tarif fixé après la première réponse." : "Chaque modification est envoyée aux conducteurs."}',
                                            style: _type(12, ink)))
                                  ])
                                ])),
                        const SizedBox(height: 22),
                        Container(
                            decoration: BoxDecoration(
                                color: soft,
                                borderRadius: BorderRadius.circular(18)),
                            padding: const EdgeInsets.all(16),
                            child: Column(children: [
                              stop(_blue, origin),
                              Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: Row(children: [
                                    Icon(Icons.south, size: 14, color: ink),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text('Départ prévu à $time',
                                            style: _type(12, ink)))
                                  ])),
                              stop(const Color(0xffbc201b), destination)
                            ])),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                            style: FilledButton.styleFrom(
                                shape: const StadiumBorder(),
                                backgroundColor: const Color(0xffffdad5),
                                foregroundColor: const Color(0xff93000a)),
                            onPressed: onCancel,
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('Annuler la recherche'))
                      ]))
            ]));
  }
}

class _RadarBackdrop extends StatefulWidget {
  const _RadarBackdrop({required this.active, required this.dark});
  final bool active, dark;
  @override
  State<_RadarBackdrop> createState() => _RadarBackdropState();
}

class _RadarBackdropState extends State<_RadarBackdrop>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400));
  void sync() {
    if (widget.active && !MediaQuery.disableAnimationsOf(context)) {
      if (!pulse.isAnimating) pulse.repeat(reverse: true);
    } else {
      pulse.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    sync();
  }

  @override
  void didUpdateWidget(_RadarBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(painter: _RadarPainter(pulse, widget.dark)));
}

class _RadarPainter extends CustomPainter {
  _RadarPainter(this.pulse, this.dark) : super(repaint: pulse);
  final Animation<double> pulse;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 390, size.height / 375);
    canvas.drawColor(dark ? const Color(0xff193348) : const Color(0xffe9f6fd),
        BlendMode.src);
    final paint = Paint()..color = _blue.withAlpha(15);
    for (int x = 0; x < 400; x += 30) {
      for (int y = 0; y < 400; y += 30) {
        canvas.drawCircle(Offset(x.toDouble(), y.toDouble()), 1, paint);
      }
    }
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final road in [
      Path()
        ..moveTo(60, -10)
        ..lineTo(105, 400),
      Path()
        ..moveTo(268, -10)
        ..quadraticBezierTo(238, 200, 292, 410),
      Path()
        ..moveTo(-5, 188)
        ..quadraticBezierTo(266, 208, 400, 182),
      Path()
        ..moveTo(28, 68)
        ..lineTo(370, 130),
      Path()
        ..moveTo(45, 320)
        ..quadraticBezierTo(130, 300, 370, 316),
      Path()
        ..moveTo(90, 235)
        ..lineTo(410, 290)
    ]) {
      canvas.drawPath(
          road,
          paint
            ..strokeWidth = 9
            ..color = dark ? Colors.white10 : const Color(0xffd9e7f0));
      canvas.drawPath(
          road,
          paint
            ..strokeWidth = 6
            ..color = dark ? const Color(0xff335064) : Colors.white);
    }
    paint.style = PaintingStyle.fill;
    for (int i = 4; i > 0; i--) {
      canvas.drawCircle(const Offset(135, 210), i * (33 + 5 * pulse.value),
          paint..color = _sky.withAlpha(18 + (4 - i) * 7));
    }
    final path = Path()
      ..moveTo(135, 210)
      ..lineTo(220, 165)
      ..lineTo(296, 92);
    final metric = path.computeMetrics().first;
    paint
      ..style = PaintingStyle.stroke
      ..color = dark ? Colors.lightBlueAccent : _blue
      ..strokeWidth = 4;
    for (double d = 0; d < metric.length; d += 13) {
      canvas.drawPath(metric.extractPath(d, d + 7), paint);
    }
  }

  @override
  bool shouldRepaint(_RadarPainter oldDelegate) =>
      dark != oldDelegate.dark || pulse != oldDelegate.pulse;
}
