const crypto = require('crypto');

function createPassengerMemoryStore({
  users = [],
  vehicles = [],
  trips = [],
  bookings = [],
  reviews = [],
} = {}) {
  const userMap = new Map(users.map((u) => [u.id, { ...u }]));
  const uidToUserId = new Map(users.map((u) => [u.firebaseUid, u.id]));
  const vehicleMap = new Map(vehicles.map((v) => [v.id, { ...v }]));
  const tripMap = new Map(trips.map((t) => [t.id, { ...t }]));
  const bookingMap = new Map(bookings.map((b) => [b.id, { ...b }]));
  const reviewMap = new Map(reviews.map((r) => [r.id, { ...r }]));

  function cloneState() {
    return {
      trips: new Map([...tripMap.entries()].map(([k, v]) => [k, { ...v }])),
      bookings: new Map([...bookingMap.entries()].map(([k, v]) => [k, { ...v }])),
      reviews: new Map([...reviewMap.entries()].map(([k, v]) => [k, { ...v }])),
    };
  }

  function restoreState(snapshot) {
    tripMap.clear();
    for (const [k, v] of snapshot.trips) tripMap.set(k, v);
    bookingMap.clear();
    for (const [k, v] of snapshot.bookings) bookingMap.set(k, v);
    reviewMap.clear();
    for (const [k, v] of snapshot.reviews) reviewMap.set(k, v);
  }

  async function transaction(operation) {
    const snapshot = cloneState();
    const tx = { LOCK: { UPDATE: 'UPDATE' } };
    try {
      return await operation(tx);
    } catch (error) {
      restoreState(snapshot);
      throw error;
    }
  }

  function makeTripHandle(trip) {
    return {
      ...trip,
      async update(changes) {
        const updated = { ...tripMap.get(trip.id), ...changes, updatedAt: new Date() };
        tripMap.set(trip.id, updated);
        Object.assign(this, updated);
        return this;
      },
    };
  }

  function makeBookingHandle(booking) {
    return {
      ...booking,
      async update(changes) {
        const updated = { ...bookingMap.get(booking.id), ...changes, updatedAt: new Date() };
        bookingMap.set(booking.id, updated);
        Object.assign(this, updated);
        return this;
      },
    };
  }

  function getDriverRatingMap(driverIds) {
    const map = new Map();
    for (const driverId of driverIds) {
      const driverReviews = [...reviewMap.values()].filter((r) => r.driverId === driverId);
      if (driverReviews.length > 0) {
        const avg = driverReviews.reduce((s, r) => s + Number(r.rating), 0) / driverReviews.length;
        map.set(driverId, {
          averageRating: Number(avg.toFixed(2)),
          reviewCount: driverReviews.length,
        });
      }
    }
    return map;
  }

  function serializeSearchTrip(trip, currentUserId, ratingStats) {
    const driver = userMap.get(trip.driverId) || null;
    const vehicle = vehicleMap.get(trip.vehicleId) || null;
    return {
      id: trip.id,
      status: trip.status,
      origin: trip.origin,
      destination: trip.destination,
      departureAt: trip.departureAt instanceof Date ? trip.departureAt.toISOString() : trip.departureAt,
      availableSeats: Number(trip.seats),
      contributionDh: trip.contributionDh === null || trip.contributionDh === undefined ? null : Number(trip.contributionDh),
      paymentMethod: 'CASH',
      isOwnTrip: Boolean(currentUserId && trip.driverId === currentUserId),
      driver: driver ? {
        id: driver.id,
        fullName: driver.fullName,
        photoUrl: null,
        university: driver.university,
        universityVerified: Boolean(driver.universityVerified),
        averageRating: ratingStats?.averageRating ?? null,
        reviewCount: ratingStats?.reviewCount ?? 0,
      } : null,
      vehicle: vehicle ? {
        id: vehicle.id,
        make: vehicle.make,
        model: vehicle.model,
        color: vehicle.color,
        year: vehicle.year ?? null,
        passengerCapacity: Number(vehicle.passengerCapacity),
      } : null,
    };
  }

  function serializeBooking(booking, reviewedTripIds = new Set()) {
    const trip = tripMap.get(booking.tripId) || null;
    const driver = trip ? userMap.get(trip.driverId) || null : null;
    const vehicle = trip ? vehicleMap.get(trip.vehicleId) || null : null;
    const passenger = userMap.get(booking.passengerId) || null;
    const hasReviewed = trip ? reviewedTripIds.has(trip.id) : false;
    const isCompletedTrip = trip?.status === 'completed';
    const effectiveStatus = (booking.status === 'CONFIRMED' && isCompletedTrip) ? 'COMPLETED' : booking.status;

    return {
      id: booking.id,
      tripId: booking.tripId,
      passengerId: booking.passengerId,
      seatsBooked: Number(booking.seatsBooked),
      status: effectiveStatus,
      rawStatus: booking.status,
      createdAt: booking.createdAt.toISOString(),
      updatedAt: booking.updatedAt.toISOString(),
      paymentInfo: {
        method: 'CASH',
        note: 'Cash payment directly to the driver outside the app. No electronic payment.',
      },
      canCancel: ['PENDING', 'CONFIRMED'].includes(booking.status) && trip?.status === 'published',
      hasReviewed,
      canReview: ['CONFIRMED', 'COMPLETED'].includes(effectiveStatus) && isCompletedTrip && !hasReviewed,
      passenger: passenger ? {
        id: passenger.id,
        fullName: passenger.fullName,
        university: passenger.university,
        universityVerified: Boolean(passenger.universityVerified),
      } : undefined,
      trip: trip ? {
        id: trip.id,
        driverId: trip.driverId,
        origin: trip.origin,
        destination: trip.destination,
        departureAt: trip.departureAt instanceof Date ? trip.departureAt.toISOString() : trip.departureAt,
        availableSeats: Number(trip.seats),
        contributionDh: trip.contributionDh === null || trip.contributionDh === undefined ? null : Number(trip.contributionDh),
        status: trip.status,
        driver: driver ? {
          id: driver.id,
          fullName: driver.fullName,
          university: driver.university,
          universityVerified: Boolean(driver.universityVerified),
        } : undefined,
        vehicle: vehicle ? {
          id: vehicle.id,
          make: vehicle.make,
          model: vehicle.model,
          color: vehicle.color,
          year: vehicle.year ?? null,
          passengerCapacity: Number(vehicle.passengerCapacity),
        } : undefined,
      } : undefined,
    };
  }

  function serializeReview(review) {
    const reviewer = userMap.get(review.reviewerId) || null;
    return {
      id: review.id,
      tripId: review.tripId,
      bookingId: review.bookingId ?? null,
      reviewerId: review.reviewerId,
      driverId: review.driverId,
      rating: Number(review.rating),
      comment: review.comment ?? null,
      reviewerName: reviewer?.fullName || 'Student',
      createdAt: review.createdAt.toISOString(),
    };
  }

  const tripSearchRepository = {
    async searchPublishedTrips(firebaseUid, filters) {
      const currentUserId = uidToUserId.get(firebaseUid) || null;
      const now = Date.now();
      const filtered = [...tripMap.values()].filter((trip) => {
        if (trip.status !== 'published') return false;
        if (Number(trip.seats) < (filters.minSeats ?? 1)) return false;
        const depMs = Date.parse(trip.departureAt);
        if (depMs <= now) return false;
        if (filters.excludeMine && currentUserId && trip.driverId === currentUserId) return false;
        if (filters.origin && !trip.origin.toLowerCase().includes(filters.origin.toLowerCase())) return false;
        if (filters.destination && !trip.destination.toLowerCase().includes(filters.destination.toLowerCase())) return false;
        if (filters.date && new Date(depMs).toISOString().slice(0, 10) !== filters.date) return false;
        const hhmm = new Date(depMs).toISOString().slice(11, 16);
        if (filters.timeFrom && hhmm < filters.timeFrom) return false;
        if (filters.timeTo && hhmm > filters.timeTo) return false;
        if (filters.maxPrice !== undefined && trip.contributionDh !== null && Number(trip.contributionDh) > filters.maxPrice) return false;
        return true;
      }).sort((a, b) => Date.parse(a.departureAt) - Date.parse(b.departureAt));

      const ratingMap = getDriverRatingMap([...new Set(filtered.map((t) => t.driverId))]);
      return filtered.map((t) => serializeSearchTrip(t, currentUserId, ratingMap.get(t.driverId)));
    },

    async getPassengerTripDetails(firebaseUid, tripId) {
      const trip = tripMap.get(tripId);
      if (!trip) return null;
      const currentUserId = uidToUserId.get(firebaseUid) || null;
      const ratingMap = getDriverRatingMap([trip.driverId]);
      const recentReviews = [...reviewMap.values()]
        .filter((r) => r.driverId === trip.driverId)
        .sort((a, b) => b.createdAt - a.createdAt)
        .slice(0, 5)
        .map(serializeReview);

      let myBooking = null;
      if (currentUserId) {
        const found = [...bookingMap.values()]
          .filter((b) => b.tripId === tripId && b.passengerId === currentUserId && ['PENDING', 'CONFIRMED', 'COMPLETED'].includes(b.status))
          .sort((a, b) => b.createdAt - a.createdAt)[0];
        if (found) {
          myBooking = {
            id: found.id,
            status: found.status,
            seatsBooked: Number(found.seatsBooked),
            createdAt: found.createdAt.toISOString(),
          };
        }
      }

      return {
        ...serializeSearchTrip(trip, currentUserId, ratingMap.get(trip.driverId)),
        paymentInfo: {
          method: 'CASH',
          note: 'Cash payment directly to the driver outside the app. No electronic payment.',
        },
        recentReviews,
        myBooking,
      };
    },
  };

  const reservationsRepository = {
    transaction,
    async resolveUserId(firebaseUid) {
      const id = uidToUserId.get(firebaseUid);
      if (!id) throw Object.assign(new Error('SmartCar user profile not found'), { statusCode: 404, publicMessage: 'SmartCar user profile not found' });
      return id;
    },
    async findTripForUpdate(tripId) {
      const trip = tripMap.get(tripId);
      return trip ? makeTripHandle(trip) : null;
    },
    async findBookingForUpdate(bookingId) {
      const booking = bookingMap.get(bookingId);
      return booking ? makeBookingHandle(booking) : null;
    },
    async findActiveBookingForPassenger(tripId, passengerId) {
      const found = [...bookingMap.values()].find(
        (b) => b.tripId === tripId && b.passengerId === passengerId && ['PENDING', 'CONFIRMED'].includes(b.status),
      );
      return found ? makeBookingHandle(found) : null;
    },
    async createBooking({ tripId, passengerId, seatsBooked }) {
      const now = new Date();
      const booking = {
        id: crypto.randomUUID(),
        tripId,
        passengerId,
        seatsBooked,
        status: 'PENDING',
        createdAt: now,
        updatedAt: now,
      };
      bookingMap.set(booking.id, booking);
      return serializeBooking(booking);
    },
    async updateBookingStatus(booking, status) {
      await booking.update({ status });
      return serializeBooking(bookingMap.get(booking.id));
    },
    async listForPassenger(firebaseUid, scope = 'all') {
      const passengerId = uidToUserId.get(firebaseUid);
      if (!passengerId) return [];
      const reviewedTripIds = new Set(
        [...reviewMap.values()].filter((r) => r.reviewerId === passengerId).map((r) => r.tripId),
      );
      const all = [...bookingMap.values()]
        .filter((b) => b.passengerId === passengerId)
        .sort((a, b) => b.createdAt - a.createdAt)
        .map((b) => serializeBooking(b, reviewedTripIds));

      if (scope === 'upcoming') {
        return all.filter((r) => ['PENDING', 'CONFIRMED'].includes(r.status) && ['published', 'in_progress'].includes(r.trip?.status));
      }
      if (scope === 'history') {
        return all.filter((r) => ['CANCELLED', 'REJECTED', 'COMPLETED'].includes(r.status) || ['completed', 'cancelled'].includes(r.trip?.status));
      }
      return all;
    },
    async listForDriver(firebaseUid, { status, tripId } = {}) {
      const driverId = uidToUserId.get(firebaseUid);
      if (!driverId) return [];
      return [...bookingMap.values()]
        .filter((b) => {
          const trip = tripMap.get(b.tripId);
          if (!trip || trip.driverId !== driverId) return false;
          if (status && b.status !== status) return false;
          if (tripId && b.tripId !== tripId) return false;
          return true;
        })
        .sort((a, b) => b.createdAt - a.createdAt)
        .map((b) => serializeBooking(b));
    },
  };

  const reviewsRepository = {
    transaction,
    async resolveUserId(firebaseUid) {
      return reservationsRepository.resolveUserId(firebaseUid);
    },
    async findTrip(tripId) {
      return tripMap.get(tripId) || null;
    },
    async findEligibleBooking(tripId, reviewerId) {
      return [...bookingMap.values()].find(
        (b) => b.tripId === tripId && b.passengerId === reviewerId && ['CONFIRMED', 'COMPLETED'].includes(b.status),
      ) || null;
    },
    async findExistingReview(tripId, reviewerId) {
      return [...reviewMap.values()].find(
        (r) => r.tripId === tripId && r.reviewerId === reviewerId,
      ) || null;
    },
    async createReview({ tripId, bookingId, reviewerId, driverId, rating, comment }) {
      const now = new Date();
      const review = {
        id: crypto.randomUUID(),
        tripId,
        bookingId: bookingId || null,
        reviewerId,
        driverId,
        rating,
        comment: comment ? String(comment).trim() : null,
        createdAt: now,
        updatedAt: now,
      };
      reviewMap.set(review.id, review);
      return serializeReview(review);
    },
    async listByDriver(driverId) {
      const list = [...reviewMap.values()]
        .filter((r) => r.driverId === driverId)
        .sort((a, b) => b.createdAt - a.createdAt)
        .map(serializeReview);
      const count = list.length;
      const averageRating = count > 0
        ? Number((list.reduce((s, r) => s + r.rating, 0) / count).toFixed(2))
        : null;
      return { driverId, averageRating, reviewCount: count, reviews: list };
    },
    async listByTrip(tripId) {
      return [...reviewMap.values()]
        .filter((r) => r.tripId === tripId)
        .sort((a, b) => b.createdAt - a.createdAt)
        .map(serializeReview);
    },
    async listMine(firebaseUid) {
      const reviewerId = uidToUserId.get(firebaseUid);
      if (!reviewerId) return [];
      return [...reviewMap.values()]
        .filter((r) => r.reviewerId === reviewerId)
        .sort((a, b) => b.createdAt - a.createdAt)
        .map(serializeReview);
    },
  };

  return {
    tripSearchRepository,
    reservationsRepository,
    reviewsRepository,
    _trips: tripMap,
  };
}

module.exports = { createPassengerMemoryStore };
