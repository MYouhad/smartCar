const assert = require('node:assert/strict');
const { once } = require('node:events');
const { randomUUID } = require('node:crypto');

assert.ok(process.env.DRIVER_TEST_MYSQL_URL, 'Set DRIVER_TEST_MYSQL_URL');
const url = new URL(process.env.DRIVER_TEST_MYSQL_URL);
assert.equal(url.hostname, '127.0.0.1');
assert.ok(url.port && url.port !== '3306', 'Use a dedicated MariaDB test instance');
url.pathname = '/ride_requests_' + randomUUID().replaceAll('-', '');
process.env.MYSQL_URL = url.toString();
process.env.NODE_ENV = 'test';

const firebase = require.resolve('../../src/config/firebase');
require.cache[firebase] = { exports: {
  auth: () => ({ verifyIdToken: async (uid) => ({ uid }) }),
} };

const sequelize = require('../../src/config/database');
const { User } = require('../../src/services/authentication/authentication.service');
const Vehicle = require('../../src/models/vehicle');
const Trip = require('../../src/models/trip');
const Booking = require('../../src/models/booking');
const routing = require('../../src/services/routing/routing.service');
const realDirections = routing.directions;

async function run() {
  await require('../../src/config/init-database')();
  // Reproduce an older deployed database whose recorded journey migration
  // omitted these columns, then exercise the repair before real API requests.
  const schema = sequelize.getQueryInterface();
  await schema.removeColumn('ride_requests', 'origin_address');
  await schema.removeColumn('ride_requests', 'destination_address');
  const repair = require('../../migrations/20261213000004-repair-ride-request-addresses');
  await repair.up(schema, require('sequelize'));
  await repair.up(schema, require('sequelize'));
  // Reproduce the legacy FK that rejects direct passenger-request IDs.
  await schema.addConstraint('trips', { fields: ['passenger_request_id'], type: 'foreign key', name: 'legacy_match_request_fk', references: { table: 'ride_matches', field: 'id' } });
  const repairReference = require('../../migrations/20261213000005-repair-passenger-trip-reference');
  await repairReference.up(schema);
  await repairReference.up(schema);
  const repairedColumns = await schema.describeTable('ride_requests');
  assert(repairedColumns.origin_address && repairedColumns.destination_address);
  const [passenger, alice, bob] = await Promise.all(['passenger', 'alice', 'bob'].map((uid) =>
    User.create({ firebaseUid: uid, fullName: uid, email: uid + '@example.test',
      university: 'UIZ', accountType: 'STUDENT', universityVerified: true,
      status: 'ACTIVE', role: uid === 'passenger' ? 'PASSENGER' : 'DRIVER' })));
  const [aliceVehicle, bobVehicle] = await Promise.all([alice, bob].map((driver) =>
    Vehicle.create({ ownerId: driver.id, make: 'Dacia', model: 'Logan', color: 'Blue',
      registrationNumber: '12345 | A | 1', passengerCapacity: 3,
      verificationStatus: driver.id === alice.id ? 'PENDING' : 'APPROVED' })));
  const server = require('../../src/app').listen(0, '127.0.0.1');
  await once(server, 'listening');
  const base = 'http://127.0.0.1:' + server.address().port + '/api/v1';
  async function request(path, uid, body, method) {
    const response = await fetch(base + path, {
      method: method || (body ? 'POST' : 'GET'),
      headers: { Authorization: 'Bearer ' + uid, 'Content-Type': 'application/json' },
      body: JSON.stringify(body), signal: AbortSignal.timeout(10000),
    });
    return { status: response.status, data: await response.json() };
  }
  const path = '/ride-requests';
  const input = { origin: 'Campus', destination: 'Station',
    originLatitude: 30.4, originLongitude: -9.6, destinationLatitude: 30.45, destinationLongitude: -9.65,
    departureAt: new Date(Date.now() + 3600000).toISOString(), seats: 2, contributionDh: 15 };

  // Replace only the external route provider; all entities and API calls are real.
  require('../../src/services/routing/routing.service').directions = async () => ({
    distanceMeters: 12000, distanceKm: 12, durationMinutes: 20, durationSeconds: 1200,
    geometry: { type: 'LineString', coordinates: [[-9.6, 30.4], [-9.65, 30.45]] },
  });
  input.notes = 'Meet at the campus gate';
  input.originAddress = 'Main campus gate, Agadir';
  input.destinationAddress = 'Station forecourt, Agadir';
  try {
    assert.equal((await request(path, 'passenger')).status, 403);
    assert.equal((await request(path, 'passenger', { ...input, contributionDh: 41 })).status, 400);
    await passenger.update({ universityVerified: false });
    assert.equal((await request(path, 'passenger', input)).status, 403);
    await passenger.update({ universityVerified: true });
    const created = await request(path, 'passenger', input);
    assert.equal(created.status, 201);
    assert.equal(created.data.creatorId, passenger.id);
    assert.equal(created.data.creatorRole, 'PASSENGER');
    assert.equal(created.data.status, 'PENDING');
    assert.equal(created.data.notes, input.notes);
    assert.equal(created.data.originAddress, input.originAddress);
    assert.equal((await request(path, 'passenger', { ...input, seats: 5 })).status, 400);
    assert.equal((await request(path, 'passenger', { ...input, routeDistanceKm: 1 })).status, 400);
    assert.equal(created.data.routeDistanceKm, 12);
    assert.equal(created.data.routeDurationMinutes, 20);
    assert.ok(created.data.createdAt);
    assert.equal((await request(path + '/' + created.data.id, 'alice')).data.notes, input.notes);
    const other = await User.create({ firebaseUid: 'other', fullName: 'Other', email: 'other@example.test', university: 'UIZ', accountType: 'STUDENT', universityVerified: true, status: 'ACTIVE', role: 'PASSENGER' });
    assert.equal((await request(path + '/' + created.data.id, 'other')).status, 403);
    assert.deepEqual((await request(path + '/me', 'other')).data, []);
    assert.equal((await request(path, 'passenger', { ...input, originLatitude: null })).status, 400);
    assert.equal((await request(path, 'passenger', { ...input, departureAt: new Date(0).toISOString() })).status, 400);
    assert.equal((await request(path, 'passenger', { ...input, destinationLatitude: input.originLatitude, destinationLongitude: input.originLongitude })).status, 400);
    assert.equal((await request(path, 'passenger', { ...input, creatorRole: 'DRIVER' })).status, 400);
    assert.equal((await request(path, 'passenger', { ...input, passengerId: alice.id })).status, 400);
    assert.equal((await request(path, 'alice', input)).status, 403);
    assert.equal((await request(path + '/me', 'passenger')).data[0].id, created.data.id);
    assert.deepEqual((await request(path + '/me', 'alice')).data, []);
    const duplicate = await request(path, 'passenger', input);
    assert.equal(duplicate.status, 200);
    assert.equal(duplicate.data.duplicate, true);
    assert.equal(duplicate.data.request.id, created.data.id);
    const cancelled = await request(path, 'passenger', {
      ...input, departureAt: new Date(Date.parse(input.departureAt) + 2 * 3600000).toISOString(),
    });
    assert.equal((await request(path + '/' + cancelled.data.id + '/cancel', 'alice', {})).status, 404);
    assert.equal((await request(path + '/' + cancelled.data.id + '/cancel', 'passenger', {})).data.status, 'CANCELLED');
    assert.equal((await request(path + '/' + cancelled.data.id + '/accept', 'bob', { vehicleId: bobVehicle.id })).status, 409);
    const accept = path + '/' + created.data.id + '/accept';
    assert.equal((await request(path, 'alice')).data[0].passengerName, 'passenger');
    assert.equal((await request(accept, 'alice', { vehicleId: bobVehicle.id })).status, 404);
    assert.equal((await request(accept, 'alice', { vehicleId: aliceVehicle.id })).status, 409);
    await aliceVehicle.update({ verificationStatus: 'APPROVED', passengerCapacity: 1 });
    assert.equal((await request(accept, 'alice', { vehicleId: aliceVehicle.id })).status, 400);
    assert.equal(await Trip.count(), 0);
    assert.equal(await Booking.count(), 0);
    await aliceVehicle.update({ passengerCapacity: 3 });

    const results = await Promise.all([
      request(accept, 'alice', { vehicleId: aliceVehicle.id }),
      request(accept, 'bob', { vehicleId: bobVehicle.id }),
    ]);
    assert.deepEqual(results.map((result) => result.status).sort(), [201, 409]);
    const accepted = results.find((result) => result.status === 201);
    const trip = await Trip.findByPk(accepted.data.tripId);
    const booking = await Booking.findByPk(accepted.data.reservationId);
    assert.equal(trip.status, 'published');
    assert.equal(trip.passengerRequestId, created.data.id);
    assert.equal(trip.originLatitude, input.originLatitude);
    assert.equal(trip.destinationLongitude, input.destinationLongitude);
    const own = (await request(path + '/me', 'passenger')).data.find(r => r.id === created.data.id);
    assert.equal(own.status, 'ACCEPTED');
    assert.equal(own.reservationId, booking.id);
    assert.equal(own.trip.driver.id, trip.driverId);
    assert.equal(own.trip.vehicle.model, 'Logan');
    assert.equal(own.trip.response.requestId, created.data.id);
    assert.ok(own.acceptedAt);
    assert.equal((await request(path + '/' + created.data.id + '/cancel', 'passenger', {})).status, 409);
    const Notification = require('../../src/models/notification');
    for (let attempt = 0; attempt < 50 && !await Notification.count({ where: { userId: passenger.id } }); attempt++) {
      await new Promise(resolve => setTimeout(resolve, 20));
    }
    assert.equal(await Notification.count({ where: { userId: passenger.id } }), 1);
    assert.equal(Number(trip.contributionDh) * booking.seatsBooked, 30);
    assert.equal(trip.seats, 2);
    assert.equal(booking.status, 'CONFIRMED');
    assert.equal(Number(booking.acceptedPrice), 15);
    assert.equal(booking.passengerId, passenger.id);
    assert.equal(booking.pickupLatitude, input.originLatitude);
    assert.equal(booking.pickupAddress, input.originAddress);
    assert.equal(await Trip.count(), 1);
    assert.equal(await Booking.count(), 1);
    const driverUid = trip.driverId === alice.id ? 'alice' : 'bob';
    const tripDetail = await request('/trips/' + trip.id, driverUid);
    assert.equal(tripDetail.status, 200);
    assert.equal(tripDetail.data.details.availableSeats, 0);
    const edited = await request('/trips/' + trip.id, driverUid,
      { destination: 'Station centrale' }, 'PATCH');
    assert.equal(edited.status, 409);
    assert.equal(Number((await booking.reload()).acceptedPrice), 15);
    assert.deepEqual((await request(path, 'alice')).data, []);
    const history = await request('/reservations/me', 'passenger');
    assert.equal(history.status, 200);
    assert(history.data.some((item) => item.id === booking.id));
    const RideRequest = require('../../src/models/ride-request');
    const expired = await request(path, 'passenger', input);
    await RideRequest.update({ departureAt: new Date(0) }, { where: { id: expired.data.id } });
    assert.equal((await request(path + '/' + expired.data.id + '/accept', 'alice', { vehicleId: aliceVehicle.id })).status, 409);
    assert.equal((await request(path + '/me', 'passenger')).data.find(r => r.id === expired.data.id).status, 'EXPIRED');
    const { contributionDh: proposedPrice, ...noPrice } = input;
    const estimated = await request(path, 'passenger', noPrice);
    assert.equal(estimated.status, 201);
    assert.equal(estimated.data.contributionDh, 13.16);
    const winnerVehicle = trip.driverId === alice.id ? aliceVehicle : bobVehicle;
    assert.equal((await request(path + '/' + estimated.data.id + '/accept', driverUid, { vehicleId: winnerVehicle.id })).status, 409);
    await request(path + '/' + estimated.data.id + '/cancel', 'passenger', {});
    const racing = await request(path, 'passenger', { ...input, departureAt: new Date(Date.now() + 4 * 3600000).toISOString() });
    const raced = await Promise.all([
      request(path + '/' + racing.data.id + '/cancel', 'passenger', {}),
      request(path + '/' + racing.data.id + '/accept', driverUid, { vehicleId: winnerVehicle.id }),
    ]);
    assert.equal(raced.filter(r => r.status === 409).length, 1);
    assert.equal(raced.filter(r => [200, 201].includes(r.status)).length, 1);
    const finalRequest = await RideRequest.findByPk(racing.data.id);
    assert(['CANCELLED', 'ACCEPTED'].includes(finalRequest.status));
    const Match = require('../../src/models/ride-match');
    const matchId = randomUUID();
    await Match.create({ id: matchId, passengerId: passenger.id, status: 'pending', itinerary: {
      origin: { name: input.origin, latitude: input.originLatitude, longitude: input.originLongitude },
      destination: { name: input.destination, latitude: input.destinationLatitude, longitude: input.destinationLongitude },
      departure: new Date(Date.now() + 6 * 3600000).toISOString(), seats: 1, price: 15, distanceKm: 12, durationMinutes: 20,
    } });
    assert((await request(path, 'alice')).data.some(r => r.id === matchId && r.source === 'matching'));
    const legacyAccepted = await request(path + '/matching/' + matchId + '/accept', driverUid, { vehicleId: winnerVehicle.id });
    assert.equal(legacyAccepted.status, 201, JSON.stringify(legacyAccepted.data));
    assert.equal((await Match.findByPk(matchId)).status, 'accepted');
    const legacyTrip = await Trip.findByPk(legacyAccepted.data.tripId);
    assert.equal(legacyTrip.passengerRequestId, matchId);
    await Booking.update({ status: 'CANCELLED' }, { where: { id: legacyAccepted.data.reservationId } });
    const publicTrips = await request('/trips/search', 'passenger');
    assert.equal(publicTrips.status, 200);
    assert(!publicTrips.data.items.some(item => item.id === legacyTrip.id));
    assert.equal((await request('/trips/search/' + legacyTrip.id, 'passenger')).status, 404);

    // Only the external road-distance provider is stubbed; HTTP, pricing,
    // publication, search, and booking all use the real backend and database.
    // Exercise the real routing service, recovering from a provider timeout.
    routing.clearCache();
    let routeAttempts = 0;
    const routeResponse = () => ({ ok: true, json: async () => ({ code: 'Ok', routes: [{
      distance: 12000, duration: 1200,
      geometry: { type: 'LineString', coordinates: [[-9.6, 30.4], [-9.65, 30.45]] },
    }] }) });
    routing.directions = query => realDirections(query, { baseUrl: 'https://routing.test', fetch: async () => {
      routeAttempts++;
      if (routeAttempts === 1) throw new DOMException('Timed out', 'TimeoutError');
      return routeResponse();
    } });
    await bobVehicle.update({ vehicleType: 'CAR', fuelType: 'DIESEL' });
    const { contributionDh, notes, originAddress, destinationAddress, ...regularInput } = input;
    const published = await request('/trips', 'bob', { ...regularInput, vehicleId: bobVehicle.id });
    assert.equal(published.status, 201, JSON.stringify(published.data));
    assert.equal(routeAttempts, 2);
    assert.equal((await Trip.findByPk(published.data.id)).passengerRequestId, null);
    assert.equal(await require('../../src/models/trip-pricing-adjustment').count({ where: { tripId: published.data.id, reason: 'PUBLISHED' } }), 1);
    const available = await request('/trips/search', 'passenger');
    assert.equal(available.status, 200);
    assert(available.data.items.some(item => item.id === published.data.id));
    const filters = new URLSearchParams({ origin: input.origin, destination: input.destination, minSeats: '2' });
    const filtered = await request('/trips/search?' + filters, 'passenger');
    assert.equal(filtered.status, 200);
    assert(filtered.data.items.some(item => item.id === published.data.id));
    assert.equal((await request('/trips/search/' + published.data.id, 'passenger')).status, 200);

    // A continuing outage returns a clear 503 and creates no partial trip.
    routing.clearCache();
    const beforeOutage = await Trip.count();
    let outageAttempts = 0;
    routing.directions = query => realDirections(query, { baseUrl: 'https://routing.test', fetch: async () => {
      outageAttempts++;
      throw new Error('network unavailable');
    } });
    const unavailable = await request('/trips', 'bob', { ...regularInput, vehicleId: bobVehicle.id });
    assert.equal(unavailable.status, 503);
    assert.equal(unavailable.data.error, 'Route calculation is temporarily unavailable. Please try again.');
    assert.equal(outageAttempts, 2);
    assert.equal(await Trip.count(), beforeOutage);
    routing.directions = query => realDirections(query, { baseUrl: 'https://routing.test', fetch: async () => routeResponse() });
    assert(!available.data.items.some(item => item.id === trip.id));
    const selected = await request('/reservations', 'passenger', { tripId: published.data.id, seatsBooked: 1 });
    assert.equal(selected.status, 201, JSON.stringify(selected.data));
    assert.equal((await Booking.findByPk(selected.data.id)).tripId, published.data.id);
    assert.equal((await request('/reservations', 'other', { tripId: published.data.id, seatsBooked: 4 })).status, 409);
    console.log('Forward workflow: driver publication, passenger discovery and booking passed.');
    console.log('Ride requests: access, validation, vehicle rules, concurrent acceptance and existing reservation API passed.');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

run().catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(() => sequelize.close());
