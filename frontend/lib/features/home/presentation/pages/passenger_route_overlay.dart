import '../../../../app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';
import '../../../maps/domain/entities/road_route.dart';

/// Project the road geometry in the same Flutter overlay as the map pins.
/// Reading the camera makes this layer follow pan, zoom and rotation.
class PassengerRouteOverlay extends StatefulWidget {
  const PassengerRouteOverlay({super.key, required this.route});
  final RoadRoute route;
  @override
  State<PassengerRouteOverlay> createState() => _PassengerRouteOverlayState();
}

class _PassengerRouteOverlayState extends State<PassengerRouteOverlay> {
  late List<Geographic> coordinates;
  void _projectablePoints() {
    coordinates = [
      for (final p in widget.route.points)
        Geographic(lat: p.latitude, lon: p.longitude)
    ];
  }

  @override
  void initState() {
    super.initState();
    _projectablePoints();
  }

  @override
  void didUpdateWidget(PassengerRouteOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.route != widget.route) _projectablePoints();
  }

  @override
  Widget build(BuildContext context) {
    final controller = MapController.maybeOf(context);
    if (controller == null || CameraPosition.maybeOf(context) == null) {
      return const SizedBox.shrink();
    }
    final points = controller.toScreenLocations(coordinates);
    return IgnorePointer(
        child: ClipRect(
            child: CustomPaint(
                size: Size.infinite, painter: PassengerRoutePainter(points))));
  }
}

class PassengerRoutePainter extends CustomPainter {
  const PassengerRoutePainter(this.points);
  final List<Offset> points;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final path = Path()..addPolygon(points, false);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        path,
        brush
          ..color = const Color(0xff3D1877)
          ..strokeWidth = 9);
    canvas.drawPath(
        path,
        brush
          ..color = AppColors.inversePrimary
          ..strokeWidth = 5);
  }

  @override
  bool shouldRepaint(PassengerRoutePainter oldDelegate) =>
      points != oldDelegate.points;
}
