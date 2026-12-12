import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class PassengerFare extends StatelessWidget {
  const PassengerFare(
      {super.key,
      required this.origin,
      required this.destination,
      required this.departure,
      required this.available,
      required this.seats,
      required this.listed,
      required this.price,
      required this.onSeats,
      required this.onPrice,
      required this.onSend,
      required this.options,
      this.driver,
      this.vehicle});
  final String origin, destination, departure;
  final String? driver, vehicle;
  final int available, seats, price;
  final int? listed;
  final ValueChanged<int> onSeats, onPrice;
  final VoidCallback onSend;
  final List<Widget> options;

  Future<void> edit(BuildContext context) async {
    int input = price;
    final result = await showDialog<int>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, update) => AlertDialog(
                    title: const Text('Votre prix par place'),
                    content: TextFormField(
                        initialValue: price == 0 ? '' : '$price',
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6)
                        ],
                        decoration: const InputDecoration(
                            suffixText: 'DH', hintText: 'Montant'),
                        onChanged: (v) =>
                            update(() => input = int.tryParse(v) ?? 0)),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Annuler')),
                      FilledButton(
                          onPressed:
                              input > 0 ? () => Navigator.pop(c, input) : null,
                          child: const Text('Valider'))
                    ])));
    if (result != null && context.mounted) onPrice(result);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xff111d23);
    final muted = dark ? const Color(0xffd3e4f2) : const Color(0xff3f4753);
    final blue = dark ? const Color(0xff99d1ff) : const Color(0xff0061a7);
    final ice = dark ? const Color(0xff19364c) : const Color(0xffe9f6fd);
    final soft = dark ? const Color(0xff234358) : const Color(0xffe3f0f8);
    final surface = dark ? const Color(0xff112634) : Colors.white;
    final small = MediaQuery.sizeOf(context).width < 365;
    final padding = small ? 12.0 : 18.0;
    final ref = listed != null && listed! > 0 ? listed : null;
    final low = (price > 0 && price < 10) || (ref != null && ref < 10) ? 1 : 10;
    final high = math.max(60, math.max(price, ref ?? 0));
    final valid = price > 0 && seats <= available;
    final seatLabel = '$seats place${seats == 1 ? "" : "s"}';
    final advice = price < 1
        ? 'Saisissez un tarif positif'
        : ref == null
            ? 'Tarif libre'
            : price == ref
                ? 'Conforme au tarif annoncé'
                : price < ref
                    ? 'Offre inférieure au tarif annoncé'
                    : 'Offre supérieure au tarif annoncé';
    TextStyle type(double size, {Color? color, bool bold = false}) =>
        GoogleFonts.plusJakartaSans(
            fontSize: size,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            height: 1.35,
            color: color ?? ink);
    Widget panel(List<Widget> children,
            {double radius = 0, Color? fill, double? inset}) =>
        Container(
            padding: EdgeInsets.all(inset ?? padding),
            decoration: BoxDecoration(
                color: fill ?? surface,
                borderRadius: BorderRadius.circular(radius),
                boxShadow: fill == null
                    ? const [
                        BoxShadow(
                            color: Color(0x0e102e41),
                            blurRadius: 3,
                            offset: Offset(0, 2))
                      ]
                    : null),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children));
    Widget badge(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: ice, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: blue),
          const SizedBox(width: 5),
          Flexible(child: Text(label, style: type(11, color: blue, bold: true)))
        ]));
    Widget pair(String label, String value, {bool highlight = false}) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 6,
            runSpacing: 3,
            children: [
              Text(label, style: type(13, color: muted)),
              Text(value,
                  style: type(13, bold: true, color: highlight ? blue : ink))
            ]);
    Widget step(bool add) => IconButton.filledTonal(
        tooltip: add ? 'Augmenter le tarif' : 'Diminuer le tarif',
        style: IconButton.styleFrom(
            minimumSize: const Size.square(50),
            backgroundColor: soft,
            foregroundColor: blue),
        icon: Icon(add ? Icons.add : Icons.remove, size: 26),
        onPressed: (add ? price >= 999999 : price <= low)
            ? null
            : () => onPrice(add
                ? math.min(999999, price == 0 ? low : price + 5)
                : math.max(low, price - 5)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      panel([
        Wrap(alignment: WrapAlignment.spaceBetween, runSpacing: 6, children: [
          badge(Icons.verified_outlined, 'Trajet campus'),
          badge(Icons.directions_car_outlined,
              '$available place${available == 1 ? "" : "s"} disponible${available == 1 ? "" : "s"}')
        ]),
        const SizedBox(height: 12),
        Row(children: [
          CircleAvatar(
              radius: 17,
              backgroundColor: soft,
              child: Icon(Icons.near_me_outlined, color: blue, size: 18)),
          const SizedBox(width: 9),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text.rich(TextSpan(style: type(16, bold: true), children: [
                  TextSpan(text: origin),
                  TextSpan(text: '  →  ', style: TextStyle(color: blue)),
                  TextSpan(text: destination)
                ])),
                const SizedBox(height: 3),
                Text(departure, style: type(13, color: muted)),
                if (driver != null || vehicle != null)
                  Text([driver, vehicle].whereType<String>().join(' · '),
                      style: type(12, color: muted))
              ]))
        ])
      ], inset: 14),
      const SizedBox(height: 20),
      panel([
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Text('Votre tarif', style: type(19, bold: true)),
              badge(Icons.eco_outlined, 'Solidaire')
            ]),
        const SizedBox(height: 4),
        Text('Proposez un prix par place pour ce trajet universitaire.',
            style: type(13, color: muted)),
        const SizedBox(height: 18),
        panel([
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.stars_outlined, color: blue, size: 16),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text('TARIF ANNONCÉ',
                          style: type(11, bold: true, color: blue)))
                ]),
                Text(ref == null ? 'Non précisé' : '$ref DH / place',
                    style: type(13, bold: true))
              ]),
          const SizedBox(height: 5),
          Text(
              ref == null
                  ? 'Choisissez votre propre montant.'
                  : 'Prix indiqué par le conducteur pour ce trajet.',
              style: type(12, color: muted))
        ], fill: ice, inset: 14),
        const SizedBox(height: 18),
        Row(children: [
          step(false),
          Expanded(
              child: TextButton(
                  onPressed: () => edit(context),
                  child: Column(children: [
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(TextSpan(
                            text: price == 0 ? '—' : '$price',
                            style: type(32, bold: true),
                            children: [
                              TextSpan(
                                  text: ' DH',
                                  style: type(17, bold: true, color: blue))
                            ]))),
                    Text('/ place', style: type(12))
                  ]))),
          step(true)
        ]),
        const SizedBox(height: 9),
        Center(
            child: badge(
                price == ref ? Icons.check_circle_outline : Icons.info_outline,
                advice)),
        SliderTheme(
            data: SliderTheme.of(context).copyWith(
                trackHeight: 9,
                activeTrackColor: soft,
                inactiveTrackColor: soft,
                thumbColor: blue,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12)),
            child: Slider(
                value: price.clamp(low, high).toDouble(),
                min: low.toDouble(),
                max: high.toDouble(),
                semanticFormatterCallback: (v) =>
                    '${v.round()} dirhams par place',
                onChanged: (v) =>
                    onPrice(((v / 5).round() * 5).clamp(low, high)))),
        Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 6,
            spacing: 4,
            children: [
              Text('Min $low DH', style: type(11)),
              if (ref != null)
                Text('● Annoncé $ref DH',
                    style: type(11, bold: true, color: blue)),
              Text('Max $high DH', style: type(11))
            ]),
      ], radius: 32, inset: small ? 14 : 20),
      const SizedBox(height: 20),
      panel([
        Row(children: [
          Icon(Icons.account_balance_wallet_outlined, color: blue, size: 20),
          const SizedBox(width: 9),
          Expanded(
              child: Text('Résumé de votre offre', style: type(16, bold: true)))
        ]),
        Row(children: [
          Expanded(child: Text('Passagers', style: type(13))),
          IconButton(
              tooltip: 'Retirer un passager',
              onPressed: seats > 1 ? () => onSeats(seats - 1) : null,
              icon: const Icon(Icons.remove)),
          Text('$seats', style: type(15, bold: true)),
          IconButton(
              tooltip: 'Ajouter un passager',
              onPressed: seats < available ? () => onSeats(seats + 1) : null,
              icon: const Icon(Icons.add))
        ]),
        panel([
          if (ref != null) ...[
            pair('Tarif annoncé', '$ref DH / place'),
            const SizedBox(height: 9)
          ],
          pair('Votre tarif', '$price DH / place', highlight: true),
          const Divider(height: 24),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Total ($seatLabel)', style: type(13, bold: true)),
                Semantics(
                    liveRegion: true,
                    child: Text('${price * seats} DH',
                        style: type(20, color: blue, bold: true)))
              ]),
          Text('Paiement en espèces', style: type(11, color: blue))
        ], fill: ice, inset: 14),
        const SizedBox(height: 14),
        panel([
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lightbulb_outline, color: blue, size: 18),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    available == 0
                        ? 'Aucune place disponible.'
                        : 'Vous devrez accepter une réponse du conducteur pour confirmer votre réservation.',
                    style: type(13, color: muted)))
          ])
        ], fill: ice.withValues(alpha: .62), inset: 14),
        ...options
      ], inset: 14),
      const SizedBox(height: 20),
      if (ref != null) ...[
        FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: soft,
                foregroundColor: blue,
                shape: const StadiumBorder(),
                minimumSize: const Size.fromHeight(50),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
            onPressed: () => onPrice(ref),
            icon: const Icon(Icons.restart_alt),
            label: Text('Réinitialiser au tarif annoncé ($ref DH)',
                textAlign: TextAlign.center,
                style: type(14, color: blue, bold: true))),
        const SizedBox(height: 9)
      ],
      ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xff0096ff),
              foregroundColor: Colors.white,
              shadowColor: const Color(0xff0096ff),
              elevation: 6,
              shape: const StadiumBorder(),
              minimumSize: const Size.fromHeight(54)),
          onPressed: valid ? onSend : null,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward),
          label: Text('Envoyer mon offre',
              style: type(16, color: Colors.white, bold: true)))
    ]);
  }
}
