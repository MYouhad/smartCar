const { Op } = require('sequelize');
const sequelize = require('../../config/database');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Booking = require('../../models/booking');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId, requireOwnerId } = require('../driver-owner');
const { confirmedSeatCount, remainingSeats, findConfirmedBookings } = require('./trip-capacity');

function serialize(trip, confirmedBookings = [], passengerNames = new Map()) {
  const { id, status, origin, destination, departureAt, vehicleId, seats, contributionDh } = trip;
  const confirmedSeats = confirmedSeatCount(confirmedBookings);
  return {
    id,
    status,
    confirmedPassengerNames: confirmedBookings
      .map((booking) => passengerNames.get(booking.passengerId))
      .filter(Boolean),
    details: {
      origin,
      destination,
      departureAt: departureAt.toISOString(),
      vehicleId,
      seats,
      availableSeats: remainingSeats(seats, confirmedSeats),
      confirmedSeats,
      contributionDh,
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
  return serialize(trip, bookings, await findPassengerNames(bookings, transaction));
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
  const passengerNames = await findPassengerNames(bookings);
  return trips.map((trip) => serialize(
    trip,
    bookings.filter((booking) => booking.tripId === trip.id),
    passengerNames,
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
      departureAt,
      seats: calculateAvailableSeats(trip),
      capacity: Number(trip.seats),
      contributionDh: contribution,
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
    } : null,
  };
}

async function search(filters) {
  const where = {
    status: 'published',
    departureAt: { [Op.gt]: new Date() },
  };

  const departure = filters.departure || filters.origin;
  const originLike = departure ? containsLike(departure) : undefined;
  const destinationLike = filters.destination ? containsLike(filters.destination) : undefined;
  if (originLike) where.origin = originLike;
  if (destinationLike) where.destination = destinationLike;
  if (filters.date) {
    const start = new Date(`${filters.date}T00:00:00.000Z`);
    const end = new Date(start);
    end.setUTCDate(end.getUTCDate() + 1);
    if (!Number.isFinite(start.getTime())) where.departureAt = { [Op.gt]: new Date() };
    else where.departureAt = { [Op.gt]: new Date(), [Op.gte]: start, [Op.lt]: end };
  }

  const trips = await Trip.findAll({
    where,
    include: [
      {
        model: Vehicle,
        as: 'vehicle',
        required: true,
        where: { verificationStatus: 'APPROVED' },
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity', 'verificationStatus'],
      },
      {
        model: User,
        as: 'driver',
        required: true,
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
      {
        model: Booking,
        as: 'bookings',
        required: false,
        attributes: ['seatsBooked', 'status'],
      },
    ],
    order: [['departureAt', 'ASC']],
  });

  const minPrice = filters.minPrice;
  const maxPrice = filters.maxPrice;
  const minSeats = filters.minSeats;
  const filtered = trips.filter((trip) => {
    const response = publicTripResponse(trip);
    const price = response.details.contributionDh;
    if (minPrice != null && (price == null || price < minPrice)) return false;
    if (maxPrice != null && (price == null || price > maxPrice)) return false;
    if (minSeats != null && response.details.seats < minSeats) return false;

    if (filters.time) {
      const time = trip.departureAt.toISOString().slice(11, 16);
      if (time !== filters.time) return false;
    }
    return true;
  });

  const page = Number(filters.page || 1);
  const limit = Number(filters.limit || 20);
  const offset = (page - 1) * limit;
  const items = filtered.slice(offset, offset + limit).map(publicTripResponse);

  return {
    items,
    pagination: {
      page,
      limit,
      total: filtered.length,
      totalPages: Math.ceil(filtered.length / limit),
    },
  };
}

async function findPassengerTrip(id) {
  const trip = await Trip.findOne({
    where: {
      id,
      status: 'published',
      departureAt: { [Op.gt]: new Date() },
    },
    include: [
      {
        model: Vehicle,
        as: 'vehicle',
        required: true,
        where: { verificationStatus: 'APPROVED' },
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity', 'verificationStatus'],
      },
      {
        model: User,
        as: 'driver',
        required: true,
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
