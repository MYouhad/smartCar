import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/live_trip_location_service.dart';
import '../providers/maps_provider.dart';

/// Dev4-owned lifecycle bridge for a host that already knows the active trip.
class LiveTripPublisherHost extends ConsumerStatefulWidget {
  const LiveTripPublisherHost({
    required this.tripId,
    required this.isActive,
    required this.child,
    this.onUnavailable,
    super.key,
  });

  final String tripId;
  final bool isActive;
  final Widget child;
  final ValueChanged<Object>? onUnavailable;

  @override
  ConsumerState<LiveTripPublisherHost> createState() =>
      _LiveTripPublisherHostState();
}

class _LiveTripPublisherHostState extends ConsumerState<LiveTripPublisherHost> {
  String? _startedTripId;
  LiveTripLocationService? _activeService;
  Future<void> _pendingStop = Future<void>.value();

  @override
  void didUpdateWidget(covariant LiveTripPublisherHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.tripId != widget.tripId ||
            (oldWidget.isActive && !widget.isActive)) &&
        _activeService != null) {
      final previous = _activeService!;
      _activeService = null;
      _startedTripId = null;
      _pendingStop = previous.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(liveTripLocationServiceProvider(widget.tripId));
    if (widget.isActive && _startedTripId != widget.tripId) {
      _startedTripId = widget.tripId;
      _activeService = service;
      final tripId = widget.tripId;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _pendingStop;
        if (!mounted || !widget.isActive || widget.tripId != tripId) return;
        try {
          await service.startPublishing(tripId);
        } catch (error) {
          if (mounted && widget.tripId == tripId) {
            widget.onUnavailable?.call(error);
          }
        }
      });
    }
    return widget.child;
  }

  @override
  void dispose() {
    if (_startedTripId != null && _activeService != null) {
      _pendingStop = _activeService!.stop();
      unawaited(_pendingStop);
    }
    super.dispose();
  }
}
