// Run on an isolated checkout with the DEV 3 routes and the capacity patch applied.
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { readFile } = require('node:fs/promises');
const { resolve } = require('node:path');
const { once } = require('node:events');
const mysql = require('mysql2/promise');

async function run() {
  assert.ok(process.env.DRIVER_TEST_MYSQL_URL, 'Set DRIVER_TEST_MYSQL_URL');
  const url = new URL(process.env.DRIVER_TEST_MYSQL_URL);
  const database = 'driver_reservations_' + randomBytes(8).toString('hex');
  url.pathname = '/';
  const server = await mysql.createConnection(url.toString());
  let sequelize;
  let listener;
  let created = false;
  try {
    await server.query('CREATE DATABASE ?? CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci', [database]);
    created = true;
    await server.query('USE ??', [database]);
    const schema = await readFile(resolve(__dirname, '../../migrations/001_initial_schema.sql'), 'utf8');
    for (const statement of schema.split(';').filter((part) => part.trim())) {
      await server.query(statement);
    }
    url.pathname = '/' + database;
    process.env.MYSQL_URL = url.toString();
    process.env.NODE_ENV = 'test';
    sequelize = require('../../src/config/database');
    sequelize.addHook('afterConnect', (connection) => new Promise((resolve, reject) => {
      connection.query('SET SESSION innodb_lock_wait_timeout = 5', (error) => {
        if (error) reject(error);
        else resolve();
      });
    }));
    const firebase = require.resolve('../../src/config/firebase');
    require.cache[firebase] = { exports: { auth: () => ({
      verifyIdToken: async (uid) => ({ uid }),
    }) } };
    const { User } = require('../../src/services/authentication/authentication.service');
    const Vehicle = require('../../src/models/vehicle');
    const Trip = require('../../src/models/trip');
    const Booking = require('../../src/models/booking');
    listener = require('../../src/app').listen(0, '127.0.0.1');
    await once(listener, 'listening');

    const names = ['driver', 'passenger-one', 'passenger-two', 'outsider'];
    const [driver, firstPassenger, secondPassenger] = await Promise.all(names.map((uid) => User.create({
      firebaseUid: uid, fullName: uid, email: uid + '@example.test', accountType: 'STUDENT', university: 'Test',
    })));
    const vehicle = await Vehicle.create({
      ownerId: driver.id, make: 'Dacia', model: 'Logan', color: 'Gris',
      registrationNumber: '12345 | A | 1', passengerCapacity: 4, verificationStatus: 'APPROVED',
    });
    const makeTrip = (seats) => Trip.create({
      driverId: driver.id, vehicleId: vehicle.id, origin: 'Gare', destination: 'Campus',
      departureAt: new Date(Date.now() + 3_600_000), seats, contributionDh: 15, status: 'published',
    });
    async function request(urlPath, { uid = 'driver', method = 'GET', data, status } = {}) {
      const headers = {};
      if (uid) headers.Authorization = 'Bearer ' + uid;
      if (data !== undefined) headers['Content-Type'] = 'application/json';
      const response = await fetch('http://127.0.0.1:' + listener.address().port + '/api/v1' + urlPath, {
        method, headers, body: JSON.stringify(data), signal: AbortSignal.timeout(12000),
      });
      const body = await response.json();
      if (status !== undefined) assert.equal(response.status, status, JSON.stringify(body));
      return { status: response.status, body };
    }
    const book = (trip, passenger, seatsBooked) => request('/reservations', {
      method: 'POST', uid: passenger.firebaseUid, data: { tripId: trip.id, seatsBooked },
    });
    const decide = (id, action, opts) => request('/reservations/' + id + '/' + action, {
      method: 'PATCH', data: {}, ...opts,
    });
    const tripPath = (trip) => '/trips/' + trip.id;
    async function verifySeats(trip, capacity, remaining) {
      assert.equal(Number((await trip.reload()).seats), capacity);
      const detail = await request(tripPath(trip), { status: 200 });
      assert.equal(detail.body.details.seats, capacity);
      assert.equal(detail.body.details.availableSeats, remaining);
      if (trip.status === 'published') {
        const publicDetail = await request('/trips/search/' + trip.id, {
          status: 200, uid: firstPassenger.firebaseUid,
        });
        assert.equal(publicDetail.body.details.capacity, capacity);
        assert.equal(publicDetail.body.details.seats, remaining);
      }
    }

    const trip = await makeTrip(3);
    const listPath = '/reservations/driver/requests?status=PENDING';
    await request(listPath, { uid: null, status: 401 });
    assert.deepEqual((await request(listPath, { uid: 'outsider', status: 200 })).body, []);
    const first = await book(trip, firstPassenger, 2);
    const second = await book(trip, secondPassenger, 1);
    assert.equal(first.status, 201);
    assert.equal(second.status, 201);
    assert.equal((await request(listPath, { status: 200 })).body.length, 2);
    await decide(first.body.id, 'accept', { uid: 'outsider', status: 404 });
    const accepted = await decide(first.body.id, 'accept', { status: 200 });
    assert.equal(accepted.body.status, 'CONFIRMED');
    assert.equal(accepted.body.trip.availableSeats, 1);
    assert.equal(accepted.body.paymentInfo.method, 'CASH');
    assert.equal(accepted.body.trip.contributionDh, 15);
    assert.equal(accepted.body.seatsBooked, 2);
    const pendingAfterDecision = (await request(listPath, { status: 200 })).body;
    assert.equal(pendingAfterDecision.length, 1);
    assert.equal(pendingAfterDecision[0].trip.availableSeats, 1);
    await decide(first.body.id, 'accept', { status: 409 });
    assert.equal((await decide(second.body.id, 'reject', { status: 200 })).body.status, 'REJECTED');
    assert.deepEqual((await request(listPath, { status: 200 })).body, []);
    await verifySeats(trip, 3, 1);
    await decide(first.body.id, 'cancel', { uid: firstPassenger.firebaseUid, status: 200 });
    await verifySeats(trip, 3, 3);

    const lastSeats = await makeTrip(3);
    const pending = await Promise.all([book(lastSeats, firstPassenger, 2), book(lastSeats, secondPassenger, 2)]);
    assert.ok(pending.every((entry) => entry.status === 201));
    const decisions = await Promise.all(pending.map((entry) => decide(entry.body.id, 'accept')));
    assert.deepEqual(decisions.map((entry) => entry.status).sort(), [200, 409]);
    await verifySeats(lastSeats, 3, 1);

    const resizeTrip = await makeTrip(2);
    const resizeBooking = await book(resizeTrip, firstPassenger, 2);
    assert.equal(resizeBooking.status, 201);
    const [confirmation, resize] = await Promise.all([
      decide(resizeBooking.body.id, 'accept'),
      request(tripPath(resizeTrip), { method: 'PATCH', data: { seats: 1 } }),
    ]);
    assert.deepEqual([confirmation.status, resize.status].sort(), [200, 409]);
    if (confirmation.status === 200) await verifySeats(resizeTrip, 2, 0);
    else await verifySeats(resizeTrip, 1, 1);

    const cancelTrip = await makeTrip(2);
    const cancelBooking = await book(cancelTrip, firstPassenger, 2);
    assert.equal(cancelBooking.status, 201);
    const [acceptDuringCancel, cancellation] = await Promise.all([
      decide(cancelBooking.body.id, 'accept'),
      request(tripPath(cancelTrip) + '/cancel', { method: 'PATCH', data: {} }),
    ]);
    assert.ok([200, 409].includes(acceptDuringCancel.status));
    assert.equal(cancellation.status, 200);
    assert.equal((await Booking.findByPk(cancelBooking.body.id)).status, 'CANCELLED');
    assert.equal((await cancelTrip.reload()).status, 'cancelled');
    await verifySeats(cancelTrip, 2, 2);
    console.log('Contrat DEV 3 validé : capacité fixe, accès, décisions et opérations concurrentes.');
  } finally {
    if (listener) await new Promise((resolve) => listener.close(resolve));
    if (sequelize) await sequelize.close();
    if (created) await server.query('DROP DATABASE ??', [database]);
    await server.end();
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
