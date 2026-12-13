import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../maps/data/services/place_search_service.dart';
import '../../maps/domain/entities/map_location.dart';
import '../../maps/domain/entities/place_suggestion.dart';
import '../../maps/presentation/pages/trip_map_page.dart';

final journeyPlaceSearchProvider = Provider((ref) => PlaceSearchService());

class JourneyLocationField extends ConsumerStatefulWidget {
  const JourneyLocationField(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      this.enabled = true});
  final String label;
  final PlaceSuggestion? value;
  final ValueChanged<PlaceSuggestion?> onChanged;
  final bool enabled;
  @override
  ConsumerState<JourneyLocationField> createState() =>
      _JourneyLocationFieldState();
}

class _JourneyLocationFieldState extends ConsumerState<JourneyLocationField> {
  final _text = TextEditingController();
  Timer? _debounce;
  CancelToken? _cancel;
  int _generation = 0;
  bool _loading = false;
  String? _error;
  List<PlaceSuggestion> _places = [];
  @override
  void dispose() {
    _debounce?.cancel();
    _cancel?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _choose(PlaceSuggestion place) {
    _generation++;
    _debounce?.cancel();
    _cancel?.cancel();
    _text.text = place.name;
    setState(() {
      _places = [];
      _error = null;
      _loading = false;
    });
    widget.onChanged(place);
    FocusScope.of(context).unfocus();
  }

  void _search(String query) {
    widget.onChanged(null);
    _debounce?.cancel();
    _cancel?.cancel();
    final generation = ++_generation;
    setState(() {
      _places = [];
      _error = null;
      _loading = query.trim().length >= 2;
    });
    if (!_loading) return;
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final cancel = _cancel = CancelToken();
      try {
        final places = await ref
            .read(journeyPlaceSearchProvider)
            .search(query, cancelToken: cancel);
        if (mounted && generation == _generation) {
          setState(() {
            _places = places;
            _error = places.isEmpty
                ? 'No locations found. Try another address or choose on the map.'
                : null;
          });
        }
      } catch (error) {
        if (mounted &&
            generation == _generation &&
            !(error is DioException && CancelToken.isCancel(error))) {
          setState(() => _error =
              'Location search unavailable. Try again or use the map.');
        }
      } finally {
        if (mounted && generation == _generation) {
          setState(() => _loading = false);
        }
      }
    });
  }

  Future<void> _map() async {
    final point = await Navigator.of(context).push<MapLocation>(
        MaterialPageRoute(builder: (_) => const TripMapPage()));
    if (!mounted || point == null) return;
    final name =
        '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
    _choose(PlaceSuggestion(
        name: name,
        address: 'Selected on map',
        location: point,
        category: '',
        importance: 0,
        searchText: name));
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(
            controller: _text,
            enabled: widget.enabled,
            maxLength: 255,
            onChanged: _search,
            decoration: InputDecoration(
                labelText: widget.label,
                hintText: 'University, city or address',
                prefixIcon: Icon(widget.label == 'Pickup'
                    ? Icons.trip_origin
                    : Icons.location_on_outlined),
                suffixIcon: IconButton(
                    tooltip: 'Choose ${widget.label} on map',
                    onPressed: widget.enabled ? _map : null,
                    icon: const Icon(Icons.map_outlined))),
            validator: (_) => widget.value == null
                ? 'Select a location from the results or map.'
                : null),
        if (_loading) const LinearProgressIndicator(),
        if (widget.value?.address.isNotEmpty == true)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(widget.value!.address,
                  style: Theme.of(context).textTheme.bodySmall)),
        if (_error != null)
          TextButton(
              onPressed: () => _search(_text.text), child: Text(_error!)),
        for (final place in _places)
          ListTile(
              dense: true,
              leading: const Icon(Icons.place_outlined),
              title: Text(place.name),
              subtitle: Text(place.address),
              onTap: widget.enabled ? () => _choose(place) : null),
      ]);
}
