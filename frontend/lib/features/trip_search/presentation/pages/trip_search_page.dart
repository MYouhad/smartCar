import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../providers/trip_search_provider.dart';
import 'passenger_trip_details_page.dart';

class TripSearchPage extends ConsumerStatefulWidget {
  const TripSearchPage({super.key});

  @override
  ConsumerState<TripSearchPage> createState() => _TripSearchPageState();
}

class _TripSearchPageState extends ConsumerState<TripSearchPage> {
  final _departure = TextEditingController();
  final _destination = TextEditingController();
  final _minPrice = TextEditingController();
  final _maxPrice = TextEditingController();
  final _minSeats = TextEditingController();
  DateTime? _date;
  TimeOfDay? _time;
  bool _loading = false;
  String? _error;
  TripSearchPageResult? _result;

  @override
  void dispose() {
    _departure.dispose();
    _destination.dispose();
    _minPrice.dispose();
    _maxPrice.dispose();
    _minSeats.dispose();
    super.dispose();
  }

  int? _optionalInt(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : int.tryParse(text);
  }

  String? _dateQuery() {
    final date = _date;
    if (date == null) return null;
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String? _timeQuery() {
    final time = _time;
    if (time == null) return null;
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _search({int page = 1}) async {
    final departure = _departure.text.trim();
    final destination = _destination.text.trim();
    if (departure.isNotEmpty &&
        destination.isNotEmpty &&
        departure.toLowerCase() == destination.toLowerCase()) {
      setState(() => _error = 'Departure and destination must be different.');
      return;
    }

    final minPrice = _optionalInt(_minPrice);
    final maxPrice = _optionalInt(_maxPrice);
    if ((minPrice != null && minPrice < 0) ||
        (maxPrice != null && maxPrice < 0)) {
      setState(() => _error = 'Prices must be positive.');
      return;
    }
    if (minPrice != null && maxPrice != null && minPrice > maxPrice) {
      setState(() => _error = 'Minimum price cannot exceed maximum price.');
      return;
    }

    final filter = TripSearchFilter(
      departure: departure,
      destination: destination,
      date: _dateQuery(),
      time: _timeQuery(),
      minPrice: minPrice,
      maxPrice: maxPrice,
      minSeats: _optionalInt(_minSeats),
      page: page,
      limit: 20,
    );

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result =
          await ref.read(tripSearchRepositoryProvider).search(filter);
      if (!mounted) return;
      setState(() => _result = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date != null) setState(() => _date = date);
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
        context: context, initialTime: _time ?? TimeOfDay.now());
    if (time != null) setState(() => _time = time);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Search trips')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _TextField(controller: _departure, label: 'Departure'),
            const SizedBox(height: 10),
            _TextField(controller: _destination, label: 'Destination'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                    child: _TextField(
                        controller: _minPrice,
                        label: 'Min price',
                        number: true)),
                const SizedBox(width: 10),
                Expanded(
                    child: _TextField(
                        controller: _maxPrice,
                        label: 'Max price',
                        number: true)),
              ],
            ),
            const SizedBox(height: 10),
            _TextField(
                controller: _minSeats, label: 'Minimum seats', number: true),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.calendar_today),
                        label: Text(_date == null ? 'Date' : _dateQuery()!))),
                const SizedBox(width: 10),
                Expanded(
                    child: OutlinedButton.icon(
                        onPressed: _pickTime,
                        icon: const Icon(Icons.schedule),
                        label: Text(_time == null ? 'Time' : _timeQuery()!))),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton(
                onPressed: _loading ? null : _search,
                child: _loading
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Search')),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            if (result == null)
              const Text('Enter filters and search for available trips.')
            else if (result.items.isEmpty)
              const Text('No trips match these filters.')
            else
              ...result.items.map((trip) => _TripCard(trip: trip)),
            if (result != null && result.pagination.totalPages > 1)
              _Pagination(
                page: result.pagination.page,
                totalPages: result.pagination.totalPages,
                onPage: (page) => _search(page: page),
              ),
          ],
        ),
      ),
    );
  }
}

class _TextField extends StatelessWidget {
  const _TextField(
      {required this.controller, required this.label, this.number = false});
  final TextEditingController controller;
  final String label;
  final bool number;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration:
          InputDecoration(labelText: label, border: const OutlineInputBorder()),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});
  final SearchTripResult trip;

  @override
  Widget build(BuildContext context) {
    final price = trip.contributionDh;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${trip.origin} -> ${trip.destination}',
                      style: AppTypography.headlineSm),
                ),
                if (trip.matchScore != null)
                  Chip(
                    label: Text('Match ${trip.matchScore}%'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(trip.departureAt.toLocal().toString()),
            const SizedBox(height: 6),
            Text('${trip.availableSeats} seats available'),
            if (price != null) Text('$price DH'),
            if (trip.driver.fullName != null)
              Text('Driver: ${trip.driver.fullName}'),
            if (trip.vehicle != null)
              Text('${trip.vehicle!.make} ${trip.vehicle!.model}'),
            const SizedBox(height: 8),
            Text(
              'Payment: Cash. Pay the driver directly outside SmartCar.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => PassengerTripDetailsPage(trip: trip),
                      ),
                    );
                  },
                  child: const Text('View details'),
                ),
                FilledButton(
                  onPressed: trip.availableSeats > 0
                      ? () {
                          Navigator.of(context).push<void>(
                            MaterialPageRoute<void>(
                              builder: (_) => ReservationPage(
                                tripId: trip.id,
                                routeLabel:
                                    '${trip.origin} -> ${trip.destination}',
                                maximumSeats: trip.availableSeats,
                              ),
                            ),
                          );
                        }
                      : null,
                  child: const Text('Request reservation'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pagination extends StatelessWidget {
  const _Pagination(
      {required this.page, required this.totalPages, required this.onPage});
  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
            onPressed: page > 1 ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left)),
        Text('$page / $totalPages'),
        IconButton(
            onPressed: page < totalPages ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}
