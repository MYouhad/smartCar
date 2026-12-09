import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/trip_search_filter.dart';

class TripFilterSheet extends StatefulWidget {
  const TripFilterSheet({
    super.key,
    required this.initialFilter,
  });

  final TripSearchFilter initialFilter;

  @override
  State<TripFilterSheet> createState() => _TripFilterSheetState();
}

class _TripFilterSheetState extends State<TripFilterSheet> {
  String? _date;
  String? _timeFrom;
  String? _timeTo;
  double _maxPrice = 40;
  bool _useMaxPrice = false;
  int _minSeats = 1;

  @override
  void initState() {
    super.initState();
    _date = widget.initialFilter.date;
    _timeFrom = widget.initialFilter.timeFrom;
    _timeTo = widget.initialFilter.timeTo;
    if (widget.initialFilter.maxPrice != null) {
      _useMaxPrice = true;
      _maxPrice = widget.initialFilter.maxPrice!.toDouble().clamp(0, 40);
    }
    _minSeats = widget.initialFilter.minSeats;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _date != null ? DateTime.tryParse(_date!) ?? now : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _date =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _pickTime({required bool isFrom}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: isFrom ? 8 : 18, minute: 0),
    );
    if (picked != null) {
      final formatted =
          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      setState(() {
        if (isFrom) {
          _timeFrom = formatted;
        } else {
          _timeTo = formatted;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Filter Trips', style: AppTypography.headlineMd),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _date = null;
                      _timeFrom = null;
                      _timeTo = null;
                      _useMaxPrice = false;
                      _maxPrice = 40;
                      _minSeats = 1;
                    });
                  },
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Departure Date', style: AppTypography.labelMd),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today_rounded, size: 18),
                    label: Text(_date ?? 'Any date'),
                  ),
                ),
                if (_date != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => setState(() => _date = null),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Text('Departure Time Window', style: AppTypography.labelMd),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isFrom: true),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(_timeFrom != null ? 'From $_timeFrom' : 'From'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(isFrom: false),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(_timeTo != null ? 'To $_timeTo' : 'To'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _useMaxPrice
                        ? 'Max Contribution: ${_maxPrice.round()} DH'
                        : 'Max Contribution: Any',
                    style: AppTypography.labelMd,
                  ),
                ),
                Switch(
                  value: _useMaxPrice,
                  onChanged: (val) => setState(() => _useMaxPrice = val),
                ),
              ],
            ),
            if (_useMaxPrice)
              Slider(
                value: _maxPrice,
                min: 0,
                max: 40,
                divisions: 8,
                label: '${_maxPrice.round()} DH',
                onChanged: (val) => setState(() => _maxPrice = val),
              ),
            const SizedBox(height: 12),
            Text('Minimum Available Seats', style: AppTypography.labelMd),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [1, 2, 3, 4].map((seats) {
                return ChoiceChip(
                  label: Text('$seats+ seat${seats > 1 ? 's' : ''}'),
                  selected: _minSeats == seats,
                  onSelected: (_) => setState(() => _minSeats = seats),
                );
              }).toList(),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                ),
                onPressed: () {
                  Navigator.of(context).pop(
                    widget.initialFilter.copyWith(
                      date: _date,
                      clearDate: _date == null,
                      timeFrom: _timeFrom,
                      clearTimeFrom: _timeFrom == null,
                      timeTo: _timeTo,
                      clearTimeTo: _timeTo == null,
                      maxPrice: _useMaxPrice ? _maxPrice.round() : null,
                      clearMaxPrice: !_useMaxPrice,
                      minSeats: _minSeats,
                    ),
                  );
                },
                child: const Text('Apply Filters'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
