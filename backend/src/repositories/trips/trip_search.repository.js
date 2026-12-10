const { Op, fn, col } = require('sequelize');
const Trip = require('../../models/trip');
const Vehicle = require('../../models/vehicle');
const Booking = require('../../models/booking');
const Review = require('../../models/review');
const { User } = require('../../services/authentication/authentication.service');
const { findOwnerId } = require('../driver-owner');

async function getDriverRatingMap(driverIds) {
  if (!driverIds.length) return new Map();
  const rows = await Review.findAll({
    where: { driverId: { [Op.in]: driverIds } },
    attributes: [
      'driverId',
      [fn('AVG', col('rating')), 'averageRating'],
      [fn('COUNT', col('id')), 'reviewCount'],
    ],
    group: ['driverId'],
    raw: true,
  });

  const map = new Map();
  for (const row of rows) {
    map.set(row.driverId, {
      averageRating: row.averageRating ? Number(Number(row.averageRating).toFixed(2)) : null,
      reviewCount: Number(row.reviewCount || 0),
    });
  }
  return map;
}

function serializeSearchTrip(trip, currentUserId, ratingStats) {
  const driver = trip.driver || null;
  const vehicle = trip.vehicle || null;
  return {
    id: trip.id,
    status: trip.status,
    origin: trip.origin,
    destination: trip.destination,
    departureAt: trip.departureAt instanceof Date ? trip.departureAt.toISOString() : trip.departureAt,
    availableSeats: Number(trip.seats),
    contributionDh: trip.contributionDh === null || trip.contributionDh === undefined
      ? null
      : Number(trip.contributionDh),
    paymentMethod: 'CASH',
    paymentTiming: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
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
      year: vehicle.year,
      passengerCapacity: Number(vehicle.passengerCapacity),
    } : null,
  };
}

async function searchPublishedTrips(firebaseUid, filters) {
  const currentUserId = await findOwnerId(firebaseUid);
  const now = new Date();
  const where = {
    status: 'published',
    seats: { [Op.gte]: filters.minSeats ?? 1 },
    departureAt: { [Op.gt]: now },
  };

  if (filters.excludeMine && currentUserId) {
    where.driverId = { [Op.ne]: currentUserId };
  }

  if (filters.origin) {
    where.origin = { [Op.like]: `%${filters.origin}%` };
  }

  if (filters.destination) {
    where.destination = { [Op.like]: `%${filters.destination}%` };
  }

  if (filters.date) {
    const startOfDay = new Date(`${filters.date}T00:00:00.000Z`);
    const endOfDay = new Date(`${filters.date}T23:59:59.999Z`);
    const minDeparture = startOfDay > now ? startOfDay : now;
    where.departureAt = { [Op.between]: [minDeparture, endOfDay] };
  }

  if (filters.maxPrice !== undefined) {
    where[Op.or] = [
      { contributionDh: null },
      { contributionDh: { [Op.lte]: filters.maxPrice } },
    ];
  }

  const trips = await Trip.findAll({
    where,
    include: [
      {
        model: User,
        as: 'driver',
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
      {
        model: Vehicle,
        as: 'vehicle',
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'],
      },
    ],
    order: [['departureAt', 'ASC']],
  });

  const filteredTrips = trips.filter((trip) => {
    if (!filters.timeFrom && !filters.timeTo) return true;
    const d = trip.departureAt instanceof Date ? trip.departureAt : new Date(trip.departureAt);
    const hhmm = d.toISOString().slice(11, 16);
    if (filters.timeFrom && hhmm < filters.timeFrom) return false;
    if (filters.timeTo && hhmm > filters.timeTo) return false;
    return true;
  });

  const driverIds = [...new Set(filteredTrips.map((t) => t.driverId).filter(Boolean))];
  const ratingMap = await getDriverRatingMap(driverIds);

  return filteredTrips.map((trip) => serializeSearchTrip(trip, currentUserId, ratingMap.get(trip.driverId)));
}

async function getPassengerTripDetails(firebaseUid, tripId) {
  const currentUserId = await findOwnerId(firebaseUid);
  const trip = await Trip.findByPk(tripId, {
    include: [
      {
        model: User,
        as: 'driver',
        attributes: ['id', 'fullName', 'university', 'universityVerified'],
      },
      {
        model: Vehicle,
        as: 'vehicle',
        attributes: ['id', 'make', 'model', 'color', 'year', 'passengerCapacity'],
      },
    ],
  });

  if (!trip) return null;

  const ratingMap = await getDriverRatingMap([trip.driverId]);
  const ratingStats = ratingMap.get(trip.driverId) || { averageRating: null, reviewCount: 0 };

  const recentReviews = await Review.findAll({
    where: { driverId: trip.driverId },
    include: [
      {
        model: User,
        as: 'reviewer',
        attributes: ['id', 'fullName'],
      },
    ],
    order: [['createdAt', 'DESC']],
    limit: 5,
  });

  let myBooking = null;
  if (currentUserId) {
    const booking = await Booking.findOne({
      where: {
        tripId: trip.id,
        passengerId: currentUserId,
        status: { [Op.in]: ['PENDING', 'CONFIRMED', 'COMPLETED'] },
      },
      order: [['createdAt', 'DESC']],
    });
    if (booking) {
      myBooking = {
        id: booking.id,
        status: booking.status,
        seatsBooked: Number(booking.seatsBooked),
        createdAt: booking.createdAt instanceof Date ? booking.createdAt.toISOString() : booking.createdAt,
      };
    }
  }

  return {
    ...serializeSearchTrip(trip, currentUserId, ratingStats),
    paymentInfo: {
      method: 'CASH',
      timing: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
      note: 'Payment is made directly to the driver in cash. SmartCar does not process this payment.',
    },
    recentReviews: recentReviews.map((r) => ({
      id: r.id,
      rating: Number(r.rating),
      comment: r.comment,
      reviewerName: r.reviewer?.fullName || 'Student',
      createdAt: r.createdAt instanceof Date ? r.createdAt.toISOString() : r.createdAt,
    })),
    myBooking,
  };
}

module.exports = {
  searchPublishedTrips,
  getPassengerTripDetails,
};
