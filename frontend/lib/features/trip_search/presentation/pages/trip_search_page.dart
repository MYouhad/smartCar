import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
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
      context: context,
      initialTime: _time ?? TimeOfDay.now(),
    );
    if (time != null) setState(() => _time = time);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      backgroundColor: const Color(0xFF090710),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Find a Ride',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // inDrive-style Route Input Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF17132B),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF2E284D)),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: Color(0xFF22C55E),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DarkInput(
                          controller: _departure,
                          label: 'From (pickup)',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _DarkInput(
                          controller: _destination,
                          label: 'To (destination)',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF3A3263)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_rounded,
                              size: 16),
                          label: Text(_dateQuery() ?? 'Any date'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFF3A3263)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _pickTime,
                          icon: const Icon(Icons.schedule_rounded, size: 16),
                          label: Text(_timeQuery() ?? 'Any time'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _DarkInput(
                          controller: _minPrice,
                          label: 'Min DH',
                          number: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkInput(
                          controller: _maxPrice,
                          label: 'Max DH',
                          number: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkInput(
                          controller: _minSeats,
                          label: 'Seats',
                          number: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB4F14E),
                        foregroundColor: const Color(0xFF090710),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _loading ? null : () => _search(),
                      child: _loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF090710),
                              ),
                            )
                          : const Text(
                              'Find rides',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ],
            const SizedBox(height: 18),
            if (result == null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'Enter your route to see Smart-Matched rides.',
                    style: AppTypography.bodyMd
                        .copyWith(color: const Color(0xFFA7A1C4)),
                  ),
                ),
              )
            else if (result.items.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Text(
                    'No rides match these filters.',
                    style: AppTypography.bodyMd
                        .copyWith(color: const Color(0xFFA7A1C4)),
                  ),
                ),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${result.pagination.total} ride(s) · Ranked by Smart Match',
                  style: AppTypography.labelSm
                      .copyWith(color: const Color(0xFFBDB8D9)),
                ),
              ),
              ...result.items.map((trip) => _TripCard(trip: trip)),
            ],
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

class _DarkInput extends StatelessWidget {
  const _DarkInput({
    required this.controller,
    required this.label,
    this.number = false,
  });

  final TextEditingController controller;
  final String label;
  final bool number;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      style: const TextStyle(color: Colors.white, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFFA7A1C4), fontSize: 13),
        filled: true,
        fillColor: const Color(0xFF0E0B1A),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF2E284D)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primaryContainer),
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  const _TripCard({required this.trip});
  final SearchTripResult trip;

  @override
  Widget build(BuildContext context) {
    final price = trip.contributionDh;
    final driverName = trip.driver.fullName ?? 'SmartCar Driver';
    final initial =
        driverName.isNotEmpty ? driverName.characters.first.toUpperCase() : 'D';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17132B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2E284D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (trip.matchScore != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0x26B4F14E),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x66B4F14E)),
                  ),
                  child: Text(
                    'Match ${trip.matchScore}%',
                    style: AppTypography.labelSm.copyWith(
                      color: const Color(0xFFB4F14E),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF241E46),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  price != null ? '$price DH · Cash' : 'Cash',
                  style: AppTypography.labelSm.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  const SizedBox(height: 4),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: Color(0xFF22C55E),
                      shape: BoxShape.circle,
                    ),
                  ),
                  Container(
                    width: 1.5,
                    height: 18,
                    color: const Color(0xFF4B437A),
                  ),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      trip.origin,
                      style: AppTypography.labelMd.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      trip.destination,
                      style: AppTypography.labelMd.copyWith(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primary,
                child: Text(
                  initial,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            driverName,
                            style: AppTypography.labelSm
                                .copyWith(color: Colors.white),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (trip.driver.universityVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified_rounded,
                              size: 14, color: Color(0xFF22C55E)),
                        ],
                      ],
                    ),
                    Text(
                      '${trip.departureAt.toLocal().toString().split('.').first} · ${trip.availableSeats} seat(s)',
                      style: AppTypography.bodySm
                          .copyWith(color: const Color(0xFFA7A1C4)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (trip.matchReasons.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: trip.matchReasons
                  .map(
                    (reason) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF221D3D),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        reason,
                        style: const TextStyle(
                            color: Color(0xFFC2C1FF), fontSize: 11),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF3A3263)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => PassengerTripDetailsPage(trip: trip),
                      ),
                    );
                  },
                  child: const Text('Details'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFB4F14E),
                    foregroundColor: const Color(0xFF090710),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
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
                  child: const Text(
                    'Book',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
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
            color: Colors.white,
            onPressed: page > 1 ? () => onPage(page - 1) : null,
            icon: const Icon(Icons.chevron_left)),
        Text('$page / $totalPages',
            style: const TextStyle(color: Colors.white)),
        IconButton(
            color: Colors.white,
            onPressed: page < totalPages ? () => onPage(page + 1) : null,
            icon: const Icon(Icons.chevron_right)),
      ],
    );
  }
}
