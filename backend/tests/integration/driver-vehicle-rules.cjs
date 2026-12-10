// Run from backend with DRIVER_TEST_MYSQL_URL pointing at a test server.
const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { readFile } = require('node:fs/promises');
const { resolve } = require('node:path');
const { setTimeout: delay } = require('node:timers/promises');
const mysql = require('mysql2/promise');

async function run() {
  assert.ok(process.env.DRIVER_TEST_MYSQL_URL, 'Set DRIVER_TEST_MYSQL_URL');
  const url = new URL(process.env.DRIVER_TEST_MYSQL_URL);
  const database = 'driver_rules_' + randomBytes(8).toString('hex');
  url.pathname = '/';
  const server = await mysql.createConnection(url.toString());
  let sequelize;
  let created = false;
  try {
    await server.query('CREATE DATABASE ?? CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci', [database]);
    created = true;
    await server.query('USE ??', [database]);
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
    const { User } = require('../../src/services/authentication/authentication.service');
    const Vehicle = require('../../src/models/vehicle');
    const Trip = require('../../src/models/trip');
    const Booking = require('../../src/models/booking');
    const { tripsRepository } = require('../../src/repositories/trips/trips.repository');
    const { VerificationAudit } = require('../../src/modules/university-verification/verification.service');
    const trips = require('../../src/services/trips/trips.service');
    const { decideVehicle } = require('../../src/modules/admin/admin.service');
    const schema = await readFile(resolve(__dirname, '../../migrations/001_initial_schema.sql'), 'utf8');
    for (const statement of schema.split(';').filter((part) => part.trim())) {
      await server.query(statement);
    }
    const [[version]] = await server.query('SELECT VERSION() AS version');
    console.log('MariaDB/MySQL ' + version.version);

    const owner = await User.create({
      firebaseUid: 'driver-rules-owner', fullName: 'Driver intégration',
      email: 'driver@example.test', accountType: 'STUDENT', university: 'Test',
    });
    const admin = await User.create({
      firebaseUid: 'driver-rules-admin', fullName: 'Admin intégration',
      email: 'admin@example.test', accountType: 'STAFF', university: 'Test', systemRole: 'ADMIN',
    });
    const makeVehicle = (verificationStatus = 'APPROVED') => Vehicle.create({
      ownerId: owner.id, make: 'Dacia', model: 'Logan', color: 'Gris',
      registrationNumber: '12345 | A | 1', passengerCapacity: 4, verificationStatus,
    });
    const details = (vehicle, due = false) => ({
      vehicleId: vehicle.id, origin: 'Gare', destination: 'Campus', seats: 2,
      departureAt: new Date(Date.now() + (due ? -60_000 : 3_600_000)).toISOString(),
    });
    const publish = (vehicle) => trips.publish(owner.firebaseUid, details(vehicle));
    const seed = (vehicle, status = 'published') => Trip.create({
      ...details(vehicle, true), driverId: owner.id, status,
    });
    const reject = (vehicle) => decideVehicle(vehicle.id, admin.firebaseUid, 'REJECTED', 'Photo illisible');
    const start = (trip) => trips.start(owner.firebaseUid, trip.id);
    const readStatus = async (trip) => (await Trip.findByPk(trip.id)).status;
    const approvalConflict = { statusCode: 409, message: 'Vehicle must be approved' };

    const passenger = await User.create({
      firebaseUid: 'driver-rules-passenger', fullName: 'Passenger test',
      email: 'passenger@example.test', accountType: 'STUDENT', university: 'Test',
    });
    const reservedTrip = await publish(await makeVehicle());
    const booking = await Booking.create({
      tripId: reservedTrip.id, passengerId: passenger.id,
      seatsBooked: 2, status: 'CONFIRMED',
    });
    const listed = await tripsRepository.find(owner.firebaseUid, reservedTrip.id);
    assert.deepEqual(listed.confirmedPassengerNames, ['Passenger test']);
    assert.equal(listed.details.availableSeats, 0);
    assert.equal(await tripsRepository.find(passenger.firebaseUid, reservedTrip.id), undefined);
    await assert.rejects(trips.update(owner.firebaseUid, reservedTrip.id, { seats: 1 }), {
      statusCode: 409, message: 'Seats cannot be lower than the confirmed reservations',
    });
    const resized = await trips.update(owner.firebaseUid, reservedTrip.id, { seats: 3 });
    assert.equal(resized.details.availableSeats, 1);
    await trips.cancel(owner.firebaseUid, reservedTrip.id);
    assert.equal((await booking.reload()).status, 'CANCELLED');

    const migration = require('../../migrations/20261201000001-add-vehicle-document-keys');
    const queryInterface = sequelize.getQueryInterface();
    const vehicleWithoutDocuments = await makeVehicle();
    await migration.down(queryInterface);
    await migration.up(queryInterface);
    assert.equal((await Vehicle.findByPk(vehicleWithoutDocuments.id)).documentKeys, null);

    const vehicles = require('../../src/repositories/vehicles/vehicles.repository');
    const bytes = Buffer.from('vehicle document integration');
    const saved = await vehicles.create(owner.firebaseUid, {
      make: 'Dacia', model: 'Logan', color: 'Gris', year: 2020,
      registrationNumber: '12345 | A | 1', passengerCapacity: 4,
    }, { registrationFront: bytes });
    try {
      const vehicle = await Vehicle.findByPk(saved.id);
      const keys = typeof vehicle.documentKeys === 'string'
        ? JSON.parse(vehicle.documentKeys) : vehicle.documentKeys;
      assert.match(keys.registrationFront, /^[a-f0-9-]{36}$/);
      assert.deepEqual(saved.documentKinds, ['registrationFront']);
      assert.deepEqual(await vehicles.readDocument(saved.id, 'registrationFront', owner.firebaseUid), bytes);
      assert.deepEqual(await vehicles.readDocument(saved.id, 'registrationFront', admin.firebaseUid), null);
      assert.deepEqual(await vehicles.readDocument(saved.id, 'registrationFront'), bytes);
    } finally {
      await vehicles.remove(owner.firebaseUid, saved.id);
    }
    console.log('OK document migration and private access controls');
    const approved = await makeVehicle();
    const published = await publish(approved);
    assert.equal(published.status, 'published');
    for (const status of ['PENDING', 'REJECTED']) {
      const vehicle = await makeVehicle(status);
      await assert.rejects(publish(vehicle), approvalConflict);
      await assert.rejects(trips.update(owner.firebaseUid, published.id, { vehicleId: vehicle.id }), approvalConflict);
      assert.equal(await Trip.count({ where: { vehicleId: vehicle.id } }), 0);
    }
    assert.equal((await Trip.findByPk(published.id)).vehicleId, approved.id);
    console.log('OK trip publishing and replacement follow vehicle status');

    const target = await makeVehicle();
    const affected = [await publish(target), await seed(target)];
    const protectedTrips = await Promise.all(
      ['in_progress', 'completed', 'cancelled'].map((status) => seed(target, status)),
    );
    const unrelated = await publish(approved);
    await reject(target);
    assert.deepEqual(await Promise.all(affected.map(readStatus)), ['cancelled', 'cancelled']);
    assert.deepEqual(await Promise.all(protectedTrips.map(readStatus)), ['in_progress', 'completed', 'cancelled']);
    assert.equal(await readStatus(unrelated), 'published');
    console.log('OK cancellation is limited to published trips for rejected vehicles');

    // Hold the first operation after its SELECT FOR UPDATE. Observe the second
    // locking statement on MariaDB before releasing the first.
    async function race(first, second) {
      let notifyLocked;
      let release;
      const locked = new Promise((resolve) => { notifyLocked = resolve; });
      const gate = new Promise((resolve) => { release = resolve; });
      let held = false;
      const hook = 'driver-rules-hold-vehicle';
      Vehicle.addHook('afterFind', hook, async (_row, options) => {
        if (held || !options.lock) return;
        held = true;
        notifyLocked();
        await gate;
      });
      const firstResult = Promise.allSettled([first()]);
      let secondResult;
      try {
        const acquired = await Promise.race([locked.then(() => true), firstResult.then(() => false)]);
        assert.ok(acquired, 'First transaction never acquired the vehicle lock');
        secondResult = Promise.allSettled([second()]);
        let waiting = false;
        for (let attempt = 0; attempt < 100 && !waiting; attempt++) {
          const [processes] = await server.query('SHOW FULL PROCESSLIST');
          waiting = processes.some(({ db, Info }) =>
            db === database && Info?.includes('FROM `vehicles`') && Info.endsWith('FOR UPDATE'));
          if (!waiting) await delay(20);
        }
        assert.ok(waiting, 'Expected the second vehicle locking query');
        const pending = Symbol('pending');
        assert.equal(await Promise.race([secondResult, delay(100, pending)]), pending,
          'The competing statement completed while the vehicle lock was held');
      } finally {
        release();
        Vehicle.removeHook('afterFind', hook);
        await Promise.all([firstResult, secondResult]);
      }
      return [...await firstResult, ...await secondResult];
    }

    for (const rejectionFirst of [false, true]) {
      const vehicle = await makeVehicle();
      const operations = [() => publish(vehicle), () => reject(vehicle)];
      if (rejectionFirst) operations.reverse();
      const [first, second] = await race(...operations);
      assert.equal(first.status, 'fulfilled', first.reason?.stack);
      if (rejectionFirst) {
        assert.equal(second.status, 'rejected');
        assert.equal(second.reason.message, approvalConflict.message);
        assert.equal(await Trip.count({ where: { vehicleId: vehicle.id } }), 0);
      } else {
        assert.equal(second.status, 'fulfilled', second.reason?.stack);
        assert.equal(await readStatus(first.value), 'cancelled');
      }
      console.log('OK publish / reject, first operation ' + (rejectionFirst ? 'reject' : 'publish'));
    }

    for (const rejectionFirst of [false, true]) {
      const vehicle = await makeVehicle();
      const trip = await seed(vehicle);
      const operations = [() => start(trip), () => reject(vehicle)];
      if (rejectionFirst) operations.reverse();
      const [first, second] = await race(...operations);
      assert.equal(first.status, 'fulfilled', first.reason?.stack);
      if (rejectionFirst) {
        assert.equal(second.status, 'rejected');
        assert.equal(second.reason.statusCode, 409);
      } else {
        assert.equal(second.status, 'fulfilled', second.reason?.stack);
      }
      assert.equal(await readStatus(trip), rejectionFirst ? 'cancelled' : 'in_progress');
      console.log('OK start / reject, first operation ' + (rejectionFirst ? 'reject' : 'start'));
    }

    const rollbackVehicle = await makeVehicle();
    const rollbackTrip = await publish(rollbackVehicle);
    const before = (await Vehicle.findByPk(rollbackVehicle.id)).get({ plain: true });
    const auditsBefore = await VerificationAudit.count();
    await server.query("CREATE TRIGGER reject_test_audit BEFORE INSERT ON verification_audits " +
      "FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Injected audit failure'");
    await assert.rejects(reject(rollbackVehicle), /Injected audit failure/);
    assert.deepEqual((await Vehicle.findByPk(rollbackVehicle.id)).get({ plain: true }), before);
    assert.equal(await readStatus(rollbackTrip), 'published');
    assert.equal(await VerificationAudit.count(), auditsBefore);
    console.log('OK rollback of vehicle, trip, and audit');
  } finally {
    try {
      if (sequelize) await sequelize.close();
    } finally {
      try {
        if (created) await server.query('DROP DATABASE ??', [database]);
      } finally {
        await server.end();
      }
    }
  }
}

run().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
