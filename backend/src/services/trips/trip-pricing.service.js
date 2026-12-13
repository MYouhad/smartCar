const { randomUUID } = require('node:crypto');
const { fuelPriceDhPerLiter, consumptionLitersPer100Km } = require('../../config/trip-pricing');
const routing = require('../routing/routing.service');
const TripPricingAdjustment = require('../../models/trip-pricing-adjustment');
const { findConfirmedBookings } = require('../../repositories/trips/trip-capacity');

const PHOTON_URL = process.env.SMARTCAR_PHOTON_URL || 'https://photon.komoot.io/api/';
const CACHE_MS = 30 * 60 * 1000;
const geocodeCache = new Map();
const roundMoney = (value) => Math.round((value + Number.EPSILON) * 100) / 100;

function pricingError(statusCode, message) {
  return Object.assign(new Error(message), { statusCode, publicMessage: message });
}

function coordinate(value, min, max) {
  if (value == null || value === '') return null;
  const number = Number(value);
  return Number.isFinite(number) && number >= min && number <= max ? number : NaN;
}

function parseCoordinateLabel(label) {
  const match = String(label || '').trim().match(/^(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)$/);
  if (!match) return null;
  const latitude = coordinate(match[1], -90, 90);
  const longitude = coordinate(match[2], -180, 180);
  return Number.isFinite(latitude) && Number.isFinite(longitude)
    ? { latitude, longitude }
    : null;
}

async function geocode(label) {
  const normalized = String(label || '').trim();
  if (!normalized) throw pricingError(400, 'Trip origin and destination are required');
  const coordinateLabel = parseCoordinateLabel(normalized);
  if (coordinateLabel) return coordinateLabel;
  const key = normalized.toLowerCase();
  const cached = geocodeCache.get(key);
  if (cached && cached.expiresAt > Date.now()) return cached.location;

  const url = new URL(PHOTON_URL);
  url.search = new URLSearchParams({
    q: normalized,
    limit: '1',
    lang: 'fr',
    bbox: '-13.2,27.6,-0.9,35.95',
  }).toString();
  let response;
  try {
    response = await fetch(url, { signal: AbortSignal.timeout(8000), redirect: 'error' });
    if (!response.ok) throw new Error('Geocoding request failed');
    const body = await response.json();
    const coordinates = body?.features?.[0]?.geometry?.coordinates;
    if (!Array.isArray(coordinates) || coordinates.length < 2) {
      throw pricingError(422, `Could not find a real location for "${normalized}"`);
    }
    const longitude = coordinate(coordinates[0], -180, 180);
    const latitude = coordinate(coordinates[1], -90, 90);
    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
      throw new Error('Geocoder returned invalid coordinates');
    }
    const location = { latitude, longitude };
    geocodeCache.set(key, { location, expiresAt: Date.now() + CACHE_MS });
    while (geocodeCache.size > 500) geocodeCache.delete(geocodeCache.keys().next().value);
    return location;
  } catch (error) {
    if (error.statusCode) throw error;
    throw pricingError(503, 'Trip locations could not be resolved. Please try again.');
  }
}

async function resolveTripRoute(details) {
  const originLat = coordinate(details.originLatitude, -90, 90);
  const originLng = coordinate(details.originLongitude, -180, 180);
  const destinationLat = coordinate(details.destinationLatitude, -90, 90);
  const destinationLng = coordinate(details.destinationLongitude, -180, 180);
  const provided = [originLat, originLng, destinationLat, destinationLng];
  if (provided.some(Number.isNaN)) throw pricingError(400, 'Trip coordinates are invalid');

  let origin;
  let destination;
  if (provided.every((value) => value != null)) {
    origin = { latitude: originLat, longitude: originLng };
    destination = { latitude: destinationLat, longitude: destinationLng };
  } else {
    [origin, destination] = await Promise.all([geocode(details.origin), geocode(details.destination)]);
  }
  if (origin.latitude === destination.latitude && origin.longitude === destination.longitude) {
    throw pricingError(400, 'Trip origin and destination must be different');
  }
  const route = await routing.directions({
    startLat: origin.latitude,
    startLng: origin.longitude,
    endLat: destination.latitude,
    endLng: destination.longitude,
  });
  return { origin, destination, route };
}

function calculate({
  distanceMeters,
  vehicleType,
  fuelType,
  confirmedPassengerSeats = 0,
  confirmedPassengerCount = confirmedPassengerSeats,
}) {
  const fuelPrice = fuelPriceDhPerLiter[fuelType];
  const consumption = consumptionLitersPer100Km[`${vehicleType}:${fuelType}`];
  if (!fuelPrice || !consumption) {
    throw pricingError(409, 'The selected vehicle has no approved fuel pricing profile');
  }
  const distanceKm = distanceMeters / 1000;
  const totalCost = roundMoney((distanceKm * consumption * fuelPrice) / 100);
  const occupants = Math.max(1, Number(confirmedPassengerSeats) + 1);
  return {
    routeDistanceKm: roundMoney(distanceKm),
    vehicleCategory: vehicleType,
    fuelType,
    fuelPriceDh: fuelPrice,
    fuelConsumptionLPer100Km: consumption,
    estimatedTotalCostDh: totalCost,
    confirmedPassengerCount: Number(confirmedPassengerCount),
    totalOccupants: occupants,
    contributionDh: roundMoney(totalCost / occupants),
  };
}

async function buildPublishedPricing(details, vehicle, confirmedPassengerSeats = 0, confirmedPassengerCount = confirmedPassengerSeats) {
  if (!vehicle.vehicleType || !vehicle.fuelType) {
    throw pricingError(409, 'Update this vehicle with its category and fuel type before publishing');
  }
  const { origin, destination, route } = await resolveTripRoute(details);
  return {
    originLatitude: origin.latitude,
    originLongitude: origin.longitude,
    destinationLatitude: destination.latitude,
    destinationLongitude: destination.longitude,
    ...calculate({
      distanceMeters: route.distanceMeters,
      vehicleType: vehicle.vehicleType,
      fuelType: vehicle.fuelType,
      confirmedPassengerSeats,
      confirmedPassengerCount,
    }),
  };
}

async function adjustForConfirmedBookings(trip, transaction, reason) {
  if (trip.status !== 'published' || trip.pricingFinalizedAt || trip.estimatedTotalCostDh == null) return null;
  const bookings = await findConfirmedBookings([trip.id], transaction);
  const passengerSeats = bookings.reduce((sum, booking) => sum + Number(booking.seatsBooked), 0);
  const next = calculate({
    distanceMeters: Number(trip.routeDistanceKm) * 1000,
    vehicleType: trip.vehicleCategory,
    fuelType: trip.fuelType,
    confirmedPassengerSeats: passengerSeats,
    // A booking can reserve more than one seat. Count people, not booking rows.
    confirmedPassengerCount: passengerSeats,
  });
  const previousContribution = Number(trip.contributionDh);
  const previousCount = Number(trip.confirmedPassengerCount || 0);
  const changed = previousContribution !== next.contributionDh || previousCount !== passengerSeats;
  await trip.update(next, { transaction });
  if (!changed) return null;
  const adjustment = await TripPricingAdjustment.create({
    id: randomUUID(),
    tripId: trip.id,
    reason,
    previousContributionDh: previousContribution,
    contributionDh: next.contributionDh,
    confirmedPassengerCount: passengerSeats,
    totalOccupants: passengerSeats + 1,
    estimatedTotalCostDh: next.estimatedTotalCostDh,
    createdAt: new Date(),
  }, { transaction });
  if (changed) {
    const recipients = new Set([trip.driverId, ...bookings.map((booking) => booking.passengerId)]);
    transaction.afterCommit?.(() => {
      const direction = next.contributionDh < previousContribution
        ? 'decreased' : next.contributionDh > previousContribution ? 'increased' : 'remained unchanged';
      const differenceDh = roundMoney(Math.abs(next.contributionDh - previousContribution));
      const adjustmentText = differenceDh === 0
        ? `remained at ${next.contributionDh.toFixed(2)} DH`
        : `${direction} by ${differenceDh.toFixed(2)} DH, from ${previousContribution.toFixed(2)} DH to ${next.contributionDh.toFixed(2)} DH`;
      for (const userId of recipients) {
        Promise.resolve().then(() => require('../notifications/push-notification.service').createForUser(userId, {
          title: 'Trip contribution updated',
          body: `Your estimated contribution ${adjustmentText} (${reason === 'PASSENGER_JOINED' ? 'a passenger joined' : 'a passenger cancelled'}).`,
          data: {
            event: 'pricing_adjusted', tripId: trip.id, adjustmentId: adjustment.id,
            reason, previousContributionDh: previousContribution,
            contributionDh: next.contributionDh, differenceDh,
          },
          dedupeKey: `trip-pricing:${adjustment.id}:${userId}`,
        })).catch((error) => console.warn('Trip pricing notification failed', error.name));
      }
    });
  }
  return adjustment;
}

async function recordInitialPricing(trip, transaction) {
  return TripPricingAdjustment.create({
    tripId: trip.id,
    reason: 'PUBLISHED',
    previousContributionDh: null,
    contributionDh: trip.details.contributionDh,
    confirmedPassengerCount: 0,
    totalOccupants: 1,
    estimatedTotalCostDh: trip.details.estimatedTotalCostDh,
    createdAt: new Date(),
  }, { transaction });
}

async function finalize(trip, transaction) {
  if (!trip.pricingFinalizedAt && trip.estimatedTotalCostDh != null) {
    await trip.update({ pricingFinalizedAt: new Date() }, { transaction });
  }
}

module.exports = { buildPublishedPricing, adjustForConfirmedBookings, recordInitialPricing, finalize, calculate };
