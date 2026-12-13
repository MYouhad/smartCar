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

async function run() {
  await require('../../src/config/init-database')();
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
    departureAt: new Date(Date.now() + 3600000).toISOString(), seats: 2, contributionDh: 15 };

  try {
    assert.equal((await request(path, 'passenger')).status, 403);
    assert.equal((await request(path, 'passenger', { ...input, contributionDh: 41 })).status, 400);
    await passenger.update({ universityVerified: false });
    assert.equal((await request(path, 'passenger', input)).status, 403);
    await passenger.update({ universityVerified: true });
    const created = await request(path, 'passenger', input);
    assert.equal(created.status, 201);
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
    assert.equal(Number(trip.contributionDh) * booking.seatsBooked, 30);
    assert.equal(trip.seats, 2);
    assert.equal(booking.status, 'CONFIRMED');
    assert.equal(Number(booking.acceptedPrice), 15);
    assert.equal(booking.passengerId, passenger.id);
    assert.equal(await Trip.count(), 1);
    assert.equal(await Booking.count(), 1);
    const driverUid = trip.driverId === alice.id ? 'alice' : 'bob';
    const tripDetail = await request('/trips/' + trip.id, driverUid);
    assert.equal(tripDetail.status, 200);
    assert.equal(tripDetail.data.details.availableSeats, 0);
    const edited = await request('/trips/' + trip.id, driverUid,
      { destination: 'Station centrale' }, 'PATCH');
    assert.equal(edited.status, 200);
    assert.equal(Number(edited.data.details.contributionDh), 15);
    assert.equal(Number((await booking.reload()).acceptedPrice), 15);
    assert.deepEqual((await request(path, 'alice')).data, []);
    const history = await request('/reservations/me', 'passenger');
    assert.equal(history.status, 200);
    assert(history.data.some((item) => item.id === booking.id));
    console.log('Ride requests: access, validation, vehicle rules, concurrent acceptance and existing reservation API passed.');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
}

run().catch((error) => { console.error(error); process.exitCode = 1; })
  .finally(() => sequelize.close());
