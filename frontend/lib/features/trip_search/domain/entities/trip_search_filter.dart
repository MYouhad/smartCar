class TripSearchFilter {
  const TripSearchFilter({
    this.origin = '',
    this.destination = '',
    this.date,
    this.timeFrom,
    this.timeTo,
    this.maxPrice,
    this.minSeats = 1,
    this.excludeMine = false,
  });

  final String origin;
  final String destination;
  final String? date;
  final String? timeFrom;
  final String? timeTo;
  final int? maxPrice;
  final int minSeats;
  final bool excludeMine;

  bool get hasActiveFilters =>
      origin.trim().isNotEmpty ||
      destination.trim().isNotEmpty ||
      (date != null && date!.isNotEmpty) ||
      (timeFrom != null && timeFrom!.isNotEmpty) ||
      (timeTo != null && timeTo!.isNotEmpty) ||
      maxPrice != null ||
      minSeats > 1;

  TripSearchFilter copyWith({
    String? origin,
    String? destination,
    String? date,
    bool clearDate = false,
    String? timeFrom,
    bool clearTimeFrom = false,
    String? timeTo,
    bool clearTimeTo = false,
    int? maxPrice,
    bool clearMaxPrice = false,
    int? minSeats,
    bool? excludeMine,
  }) {
    return TripSearchFilter(
      origin: origin ?? this.origin,
      destination: destination ?? this.destination,
      date: clearDate ? null : (date ?? this.date),
      timeFrom: clearTimeFrom ? null : (timeFrom ?? this.timeFrom),
      timeTo: clearTimeTo ? null : (timeTo ?? this.timeTo),
      maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
      minSeats: minSeats ?? this.minSeats,
      excludeMine: excludeMine ?? this.excludeMine,
    );
  }

  Map<String, dynamic> toQueryParameters() {
    final params = <String, dynamic>{
      'minSeats': minSeats,
      if (excludeMine) 'excludeMine': true,
    };
    if (origin.trim().isNotEmpty) params['origin'] = origin.trim();
    if (destination.trim().isNotEmpty) {
      params['destination'] = destination.trim();
    }
    if (date != null && date!.isNotEmpty) params['date'] = date;
    if (timeFrom != null && timeFrom!.isNotEmpty) params['timeFrom'] = timeFrom;
    if (timeTo != null && timeTo!.isNotEmpty) params['timeTo'] = timeTo;
    if (maxPrice != null) params['maxPrice'] = maxPrice;
    return params;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TripSearchFilter &&
        other.origin == origin &&
        other.destination == destination &&
        other.date == date &&
        other.timeFrom == timeFrom &&
        other.timeTo == timeTo &&
        other.maxPrice == maxPrice &&
        other.minSeats == minSeats &&
        other.excludeMine == excludeMine;
  }

  @override
  int get hashCode => Object.hash(
        origin,
        destination,
        date,
        timeFrom,
        timeTo,
        maxPrice,
        minSeats,
        excludeMine,
      );
}
