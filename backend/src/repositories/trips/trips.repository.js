const { Op } = require('sequelize');
const sequelize = require('../../config/database');
const {
  routeCompatibility,
  withinPickup,
  withinDestination,
} = require('../../services/trips/proximity');
const Review = require('../../models/review');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Booking = require('../../models/booking');
const TripPricingAdjustment = require('../../models/trip-pricing-adjustment');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId, requireOwnerId } = require('../driver-owner');
const { confirmedSeatCount, remainingSeats, findConfirmedBookings } = require('./trip-capacity');

function serialize(trip, confirmedBookings = [], passengerNames = new Map(), pricingHistory = []) {
  const {
    id, status, passengerRequestId, origin, destination, originLatitude, originLongitude,
    destinationLatitude, destinationLongitude, departureAt, vehicleId, seats,
    contributionDh, routeDistanceKm, vehicleCategory, fuelType, fuelPriceDh,
    fuelConsumptionLPer100Km, estimatedTotalCostDh, confirmedPassengerCount,
    totalOccupants, pricingFinalizedAt,
  } = trip;
  const confirmedSeats = confirmedSeatCount(confirmedBookings);
  return {
    id,
    status,
    passengerRequestId,
    confirmedPassengerNames: confirmedBookings
      .map((booking) => passengerNames.get(booking.passengerId))
      .filter(Boolean),
    details: {
      origin,
      destination,
      originLatitude,
      originLongitude,
      destinationLatitude,
      destinationLongitude,
      departureAt: departureAt.toISOString(),
      vehicleId,
      seats,
      availableSeats: remainingSeats(seats, confirmedSeats),
      confirmedSeats,
      contributionDh: contributionDh == null ? null : Number(contributionDh),
      routeDistanceKm: routeDistanceKm == null ? null : Number(routeDistanceKm),
      vehicleCategory,
      fuelType,
      fuelPriceDh: fuelPriceDh == null ? null : Number(fuelPriceDh),
      fuelConsumptionLPer100Km: fuelConsumptionLPer100Km == null
        ? null : Number(fuelConsumptionLPer100Km),
      estimatedTotalCostDh: estimatedTotalCostDh == null
        ? null : Number(estimatedTotalCostDh),
      confirmedPassengerCount: Number(confirmedPassengerCount || 0),
      totalOccupants: Number(totalOccupants || 1),
      pricingFinalizedAt: pricingFinalizedAt?.toISOString?.() ?? pricingFinalizedAt ?? null,
      pricingHistory,
      paymentMethod: 'CASH',
      paymentTiming: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
    },
  };
}

async function findPassengerNames(bookings, transaction) {
  if (!bookings.length) return new Map();
  const passengers = await User.findAll({
    where: { id: [...new Set(bookings.map((booking) => booking.passengerId))] },
    attributes: ['id', 'fullName'],
    transaction,
  });
  return new Map(passengers.map((passenger) => [passenger.id, passenger.fullName]));
}

async function serializeWithBookings(trip, transaction) {
  const bookings = await findConfirmedBookings([trip.id], transaction);
  const [names, history] = await Promise.all([
    findPassengerNames(bookings, transaction),
    TripPricingAdjustment.findAll({
      where: { tripId: trip.id }, order: [['createdAt', 'ASC']], transaction,
    }),
  ]);
  return serialize(trip, bookings, names, history.map(serializePricingAdjustment));
}

function serializePricingAdjustment(row) {
  return {
    id: row.id,
    reason: row.reason,
    previousContributionDh: row.previousContributionDh == null
      ? null : Number(row.previousContributionDh),
    contributionDh: Number(row.contributionDh),
    confirmedPassengerCount: Number(row.confirmedPassengerCount),
    totalOccupants: Number(row.totalOccupants),
    estimatedTotalCostDh: Number(row.estimatedTotalCostDh),
    createdAt: row.createdAt instanceof Date ? row.createdAt.toISOString() : row.createdAt,
  };
}

async function findRow(firebaseUid, id, transaction) {
  const driverId = await findOwnerId(firebaseUid, transaction);
  if (!driverId) return null;
  return Trip.findOne({
    where: { id, driverId },
    transaction,
    lock: transaction?.LOCK.UPDATE,
  });
}

async function list(firebaseUid) {
  const driverId = await findOwnerId(firebaseUid);
  if (!driverId) return [];
  const trips = await Trip.findAll({ where: { driverId } });
  if (!trips.length) return [];
  const bookings = await findConfirmedBookings(trips.map((trip) => trip.id));
  const [passengerNames, history] = await Promise.all([
    findPassengerNames(bookings),
    TripPricingAdjustment.findAll({
      where: { tripId: trips.map((trip) => trip.id) }, order: [['createdAt', 'ASC']],
    }),
  ]);
  const byTrip = new Map();
  for (const row of history) {
    const rows = byTrip.get(row.tripId) || [];
    rows.push(serializePricingAdjustment(row));
    byTrip.set(row.tripId, rows);
  }
  return trips.map((trip) => serialize(
    trip,
    bookings.filter((booking) => booking.tripId === trip.id),
    passengerNames,
    byTrip.get(trip.id) || [],
  ));
}

async function find(firebaseUid, id, transaction) {
  const trip = await findRow(firebaseUid, id, transaction);
  return trip ? serializeWithBookings(trip, transaction) : undefined;
}

async function create(firebaseUid, details, transaction) {
  const driverId = await requireOwnerId(firebaseUid, transaction);
  return serialize(await Trip.create({ ...details, driverId }, { transaction }));
}

async function update(firebaseUid, id, details, transaction) {
  const trip = await findRow(firebaseUid, id, transaction);
  return trip
    ? serializeWithBookings(await trip.update(details, { transaction }), transaction)
    : undefined;
}

async function setStatus(firebaseUid, id, status, transaction) {
  const trip = await findRow(firebaseUid, id, transaction);
  if (!trip) return undefined;
  if (status === 'in_progress' || status === 'completed') {
    const participants = await Booking.findAll({
      where: { tripId: id, status: 'CONFIRMED' }, attributes: ['id', 'passengerId'], transaction,
    });
    for (const participant of participants) {
      require('../../services/reservations/ride-notifications')(
        transaction, participant.passengerId, participant.id, status);
    }
    const field = status === 'completed' ? 'completedAt' : 'startedAt';
    await Booking.update({ [field]: new Date() }, {
      where: { tripId: id, status: 'CONFIRMED' }, transaction,
    });
  }
  if (status === 'cancelled') {
    await Booking.update({ status: 'CANCELLED' }, {
      where: { tripId: id, status: { [Op.in]: ['PENDING', 'CONFIRMED'] } },
      transaction,
    });
  }
  return serializeWithBookings(await trip.update({ status }, { transaction }), transaction);
}

function transaction(operation) {
  return sequelize.transaction(operation);
}

function escapeLike(value) {
  return String(value).trim().replace(/[\\%_]/g, '\\$&');
}

function containsLike(value) {
  const escaped = escapeLike(value);
  return escaped ? { [Op.like]: `%${escaped}%` } : undefined;
}

function calculateAvailableSeats(trip) {
  return remainingSeats(trip.seats, confirmedSeatCount(trip.bookings || []));
}

function publicTripResponse(trip) {
  const departureAt = trip.departureAt.toISOString();
  const vehicle = trip.vehicle;
  const driver = trip.driver;
  const contribution = trip.contributionDh == null ? null : Number(trip.contributionDh);
  return {
    id: trip.id,
    status: trip.status,
    details: {
      origin: trip.origin,
      destination: trip.destination,
      originLatitude: trip.originLatitude,
      originLongitude: trip.originLongitude,
      destinationLatitude: trip.destinationLatitude,
      destinationLongitude: trip.destinationLongitude,
      departureAt,
      seats: calculateAvailableSeats(trip),
      capacity: Number(trip.seats),
      contributionDh: contribution,
      routeDistanceKm: trip.routeDistanceKm == null ? null : Number(trip.routeDistanceKm),
      vehicleCategory: trip.vehicleCategory ?? vehicle?.vehicleType ?? null,
      fuelType: trip.fuelType ?? vehicle?.fuelType ?? null,
      fuelPriceDh: trip.fuelPriceDh == null ? null : Number(trip.fuelPriceDh),
      fuelConsumptionLPer100Km: trip.fuelConsumptionLPer100Km == null
        ? null : Number(trip.fuelConsumptionLPer100Km),
      estimatedTotalCostDh: trip.estimatedTotalCostDh == null
        ? null : Number(trip.estimatedTotalCostDh),
      confirmedPassengerCount: Number(trip.confirmedPassengerCount || 0),
      totalOccupants: Number(trip.totalOccupants || 1),
      pricingFinalizedAt: trip.pricingFinalizedAt ?? null,
      paymentMethod: 'CASH',
      paymentTiming: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
    },
    driver: {
      id: driver?.id,
      fullName: driver?.fullName || null,
      university: driver?.university || null,
      universityVerified: driver?.universityVerified === true,
    },
    vehicle: vehicle ? {
      id: vehicle.id,
      make: vehicle.make,
      model: vehicle.model,
      color: vehicle.color,
      year: vehicle.year,
      passengerCapacity: vehicle.passengerCapacity,
      verificationStatus: vehicle.verificationStatus,
      vehicleType: vehicle.vehicleType ?? null,
      fuelType: vehicle.fuelType ?? null,
    } : null,
  };
}

function scoreTextMatch(candidate, query) {
  if (!query) return 0;
  const normalizedCandidate = String(candidate || '').trim().toLowerCase();
  const normalizedQuery = String(query).trim().toLowerCase();
  if (!normalizedCandidate || !normalizedQuery) return 0;
  if (normalizedCandidate === normalizedQuery) return 15;
  if (normalizedCandidate.startsWith(normalizedQuery)) return 10;
  if (normalizedCandidate.includes(normalizedQuery)) return 5;
  return 0;
}

function computeSmartMatch(response, filters, passengerProfile) {
  let score = 0;
  const reasons = [];

  const departureQuery = (filters.departure || filters.origin || '').trim();
  const destinationQuery = (filters.destination || '').trim();
  const routeScore =
    scoreTextMatch(response.details.origin, departureQuery) +
    scoreTextMatch(response.details.destination, destinationQuery);
  if (routeScore > 0) {
    score += routeScore;
    if (routeScore >= 20) reasons.push('Exact route match');
  } else if (!departureQuery && !destinationQuery) {
    score += 15;
  }

  const passengerUni = passengerProfile?.university?.trim().toLowerCase();
  const driverUni = response.driver?.university?.trim().toLowerCase();
  if (passengerUni && driverUni && passengerUni === driverUni) {
    score += 25;
    reasons.push('Same university');
  } else if (response.driver?.universityVerified) {
    score += 10;
    reasons.push('Verified university driver');
  }

  const hoursUntilDeparture = Math.max(
    0,
    (Date.parse(response.details.departureAt) - Date.now()) / (1000 * 60 * 60),
  );
  if (hoursUntilDeparture <= 24) {
    score += 20;
    reasons.push('Departing soon');
  } else if (hoursUntilDeparture <= 72) {
    score += 12;
  } else if (hoursUntilDeparture <= 168) {
    score += 6;
  }

  const minSeats = Number(filters.minSeats || 1);
  if (response.details.seats >= minSeats) {
    score += Math.min(15, 5 + (response.details.seats - minSeats) * 3);
  }

  const price = response.details.contributionDh;
  if (price != null) {
    score += Math.max(0, Math.round(15 * (1 - Math.min(price, 40) / 40)));
    if (price <= 15) reasons.push('Low contribution');
  } else {
    score += 10;
  }

  return {
    matchScore: Math.min(100, score),
    matchReasons: reasons,
  };
}

async function search(filters, { firebaseUid } = {}) {
  const where = {
    passengerRequestId: null,
    status: 'published',
    departureAt: { [Op.gt]: new Date() },
  };

  const departure = filters.departure || filters.origin;
  const originLike = departure ? containsLike(departure) : undefined;
  const destinationLike = filters.destination ? containsLike(filters.destination) : undefined;
  const origin = filters.originLatitude == null ? null :
    { latitude: filters.originLatitude, longitude: filters.originLongitude };
  const destination = filters.destinationLatitude == null ? null :
    { latitude: filters.destinationLatitude, longitude: filters.destinationLongitude, name: filters.destination };
  // Narrow the SQL scan before applying spherical distance and pagination.
  if (origin) where.originLatitude = { [Op.between]: [origin.latitude - .55, origin.latitude + .55] };
  else if (originLike) where.origin = originLike;
  if (!destination && destinationLike) where.destination = destinationLike;
  if (filters.date) {
    const start = new Date(`${filters.date}T00:00:00.000Z`);
    const end = new Date(start);
    end.setUTCDate(end.getUTCDate() + 1);
    if (!Number.isFinite(start.getTime())) where.departureAt = { [Op.gt]: new Date() };
    else where.departureAt = { [Op.gt]: new Date(), [Op.gte]: start, [Op.lt]: end };
  }

  const passengerProfile = firebaseUid
    ? await User.findOne({
        where: { firebaseUid },
        attributes: ['id', 'university'],
        raw: true,
      })
    : null;

  if (passengerProfile) where.driverId = { [Op.ne]: passengerProfile.id };
  const trips = await Trip.findAll({
    where,
    include: [
      {
        model: Vehicle,
        as: 'vehicle',
        required: true,
        where: { verificationStatus: 'APPROVED' },
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity', 'verificationStatus', 'vehicleType', 'fuelType'],
      },
      {
        model: User,
        as: 'driver',
        required: true,
        where: { status: { [Op.ne]: 'SUSPENDED' } },
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
      {
        model: Booking,
        as: 'bookings',
        required: false,
        attributes: ['seatsBooked', 'status'],
      },
    ],
    order: [['departureAt', 'ASC'], ['id', 'ASC']],
  });

  const minPrice = filters.minPrice;
  const maxPrice = filters.maxPrice;
  const minSeats = filters.minSeats ?? 1;
  const filteredResponses = [];
  for (const trip of trips) {
    let routeMatch = null;
    if (origin && destination) {
      routeMatch = routeCompatibility(origin, destination, trip);
      if (!routeMatch) continue;
    } else {
      if (origin && !withinPickup(origin, trip)) continue;
      if (destination && !withinDestination(destination, trip)) continue;
    }
    const response = publicTripResponse(trip);
    const price = response.details.contributionDh;
    if (minPrice != null && (price == null || price < minPrice)) continue;
    if (maxPrice != null && (price == null || price > maxPrice)) continue;
    if (minSeats != null && response.details.seats < minSeats) continue;

    if (filters.time) {
      const time = trip.departureAt.toISOString().slice(11, 16);
      if (time !== filters.time) continue;
    }

    const match = computeSmartMatch(response, filters, passengerProfile);
    filteredResponses.push({
      ...response,
      ...match,
      ...(routeMatch && { routeMatch }),
    });
  }

  const useSmartSort = filters.smartMatch !== false && (filters.sort || 'smart') === 'smart';
  if (useSmartSort) {
    filteredResponses.sort((a, b) => {
      if (b.matchScore !== a.matchScore) return b.matchScore - a.matchScore;
      return Date.parse(a.details.departureAt) - Date.parse(b.details.departureAt);
    });
  } else if (filters.sort === 'price') {
    filteredResponses.sort((a, b) => {
      const priceA = a.details.contributionDh ?? Number.MAX_SAFE_INTEGER;
      const priceB = b.details.contributionDh ?? Number.MAX_SAFE_INTEGER;
      if (priceA !== priceB) return priceA - priceB;
      return Date.parse(a.details.departureAt) - Date.parse(b.details.departureAt);
    });
  }

  const page = Number(filters.page || 1);
  const limit = Number(filters.limit || 20);
  const offset = (page - 1) * limit;
  const items = filteredResponses.slice(offset, offset + limit);

  if (items.length) {
    const ratings = await Review.findAll({
      where: { revieweeId: [...new Set(items.map(item => item.driver.id))] },
      attributes: ['revieweeId', [sequelize.fn('AVG', sequelize.col('rating')), 'average']],
      group: ['reviewee_id'], raw: true,
    });
    const byDriver = new Map(ratings.map(r => [r.revieweeId, Number(r.average)]));
    for (const item of items) item.driver.rating = byDriver.get(item.driver.id) ?? null;
  }
  if (process.env.NODE_ENV === 'development') {
    console.debug('[trips/search]', { geographic: Boolean(origin || destination), candidates: trips.length,
      matches: filteredResponses.length, page, returned: items.length, minSeats,
      scheduled: Boolean(filters.date || filters.time), budget: maxPrice != null });
  }
  return {
    items,
    pagination: {
      page,
      limit,
      total: filteredResponses.length,
      totalPages: Math.ceil(filteredResponses.length / limit),
    },
  };
}

async function findPassengerTrip(id) {
  const trip = await Trip.findOne({
    where: {
      id,
      passengerRequestId: null,
      status: 'published',
      departureAt: { [Op.gt]: new Date() },
    },
    include: [
      {
        model: Vehicle,
        as: 'vehicle',
        required: true,
        where: { verificationStatus: 'APPROVED' },
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity', 'verificationStatus', 'vehicleType', 'fuelType'],
      },
      {
        model: User,
        as: 'driver',
        required: true,
        where: { status: { [Op.ne]: 'SUSPENDED' } },
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
      {
        model: Booking,
        as: 'bookings',
        required: false,
        attributes: ['seatsBooked', 'status'],
      },
    ],
  });
  return trip ? publicTripResponse(trip) : null;
}

module.exports = { tripsRepository: { list, find, search, findPassengerTrip, create, update, setStatus, transaction } };
