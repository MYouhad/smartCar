const { randomUUID } = require('node:crypto');
const { once } = require('node:events');

// Only external services are replaced. All Express routes, SQL and pricing run normally.
jest.mock('../src/config/firebase', () => ({
  auth: () => ({ verifyIdToken: async uid => ({ uid }) }),
}));
jest.mock('../src/services/routing/routing.service', () => ({
  directions: async () => ({ distanceMeters: 12000 }),
}));

const run = process.env.SMARTCAR_MYSQL_TEST === '1' ? test : test.skip;
run('publish, discover by proximity, view, request and fill a ride in MySQL', async () => {
  const db = require('../src/config/database');
  const app = require('../src/app');
  const { User } = require('../src/services/authentication/authentication.service');
  const Vehicle = require('../src/models/vehicle');
  const Trip = require('../src/models/trip');
  const Review = require('../src/models/review');
  const tx = await db.transaction();
  const query = db.query.bind(db);
  // All work, including reads from HTTP handlers, shares this rollback-only connection.
  jest.spyOn(db, 'query').mockImplementation((sql, options) => query(sql, { ...options, transaction: tx }));
  jest.spyOn(db, 'transaction').mockImplementation((opts, fn) => (fn || opts)(tx));
  const server = app.listen(0, '127.0.0.1');
  try {
    await once(server, 'listening');
    async function request(uid, path, body, status = body ? 201 : 200, method = body ? 'POST' : 'GET') {
      const res = await fetch('http://127.0.0.1:' + server.address().port + '/api/v1' + path, {
        method, headers: { Authorization: 'Bearer ' + uid, 'Content-Type': 'application/json' },
        body: JSON.stringify(body),
      });
      const data = await res.json();
      expect(res.status).toBe(status);
      if (status >= 400) expect(data.error).toBeDefined();
      return data;
    }
    async function account(role) {
      const firebaseUid = randomUUID();
      return User.create({ firebaseUid, email: firebaseUid + '@example.invalid', fullName: role,
        role, activeMode: role, university: 'Test', accountType: 'STUDENT', universityVerified: true, status: 'ACTIVE' });
    }
    const driver = await account('DRIVER');
    const passenger = await account('PASSENGER');
    const vehicle = await Vehicle.create({ ownerId: driver.id, make: 'Test', model: 'Test', color: 'Blue',
      passengerCapacity: 3, registrationNumber: randomUUID().slice(0, 12),
      verificationStatus: 'APPROVED', vehicleType: 'CAR', fuelType: 'ESSENCE' });
    const departureAt = new Date(Date.now() + 86400000).toISOString();
    const details = { vehicleId: vehicle.id, origin: 'Station', destination: 'North Gate',
      originLatitude: 30, originLongitude: -9, destinationLatitude: 30.1, destinationLongitude: -9,
      seats: 2, departureAt };
    const ride = await request(driver.firebaseUid, '/trips', details);
    expect(ride.details.contributionDh).toBe(13.16);
    const past = await Trip.create({ ...details, status: 'completed', driverId: driver.id });
    await Review.create({ tripId: past.id, reviewerId: passenger.id, revieweeId: driver.id, rating: 5 });
    const params = { originLatitude: 30.01, originLongitude: -9.01,
      destinationLatitude: 30.101, destinationLongitude: -9.001, destination: 'Campus',
      minSeats: 2, maxPrice: 13.16, date: departureAt.slice(0, 10), time: departureAt.slice(11, 16) };
    const search = (changes = {}, uid = passenger.firebaseUid) =>
      request(uid, '/trips/search?' + new URLSearchParams({ ...params, ...changes }));
    await request(passenger.firebaseUid, '/trips/search?originLatitude=30', undefined, 400);
    await request(passenger.firebaseUid, '/trips/search?destinationLatitude=95&destinationLongitude=10', undefined, 400);
    const cancelled = await Trip.create({ ...details, status: 'cancelled', driverId: driver.id, contributionDh: 10 });
    const far = await Trip.create({ ...details, driverId: driver.id, contributionDh: 1,
      destination: 'Campus', destinationLatitude: 30.2 });
    const found = await search();
    expect(found.items.find(t => t.id === ride.id)).toMatchObject({
      driver: { id: driver.id, fullName: 'DRIVER', rating: 5 },
      details: { seats: 2, contributionDh: 13.16 },
    });
    expect(found.items.some(t => t.id === past.id)).toBe(false);
    expect(found.items.some(t => [cancelled.id, far.id].includes(t.id))).toBe(false);
    expect((await search({ limit: 1, sort: 'price' })).items[0].id).toBe(ride.id);
    await request(passenger.firebaseUid, '/trips/search/' + ride.id + '/photo');
    for (const filters of [{ minSeats: 3 }, { maxPrice: 13.15 }, { originLatitude: 31 },
      { destinationLatitude: 30.15 }, { time: params.time === '00:00' ? '12:00' : '00:00' }]) {
      expect((await search(filters)).items.some(t => t.id === ride.id)).toBe(false);
    }
    expect((await search({}, driver.firebaseUid)).items.some(t => t.id === ride.id)).toBe(false);
    const detail = await request(passenger.firebaseUid, '/trips/search/' + ride.id);
    expect(detail.id).toBe(ride.id);
    const booking = await request(passenger.firebaseUid, '/reservations', { tripId: ride.id, seatsBooked: 2 });
    expect(booking.status).toBe('PENDING');
    const incoming = await request(driver.firebaseUid, '/reservations/driver/requests?status=PENDING');
    expect(incoming.some(b => b.id === booking.id)).toBe(true);
    await request(driver.firebaseUid, '/reservations/' + booking.id + '/accept', {}, 200, 'PATCH');
    expect((await search({ minSeats: 1 })).items.some(t => t.id === ride.id)).toBe(false);
  } finally {
    server.close();
    jest.restoreAllMocks();
    await tx.rollback();
    await db.close();
  }
}, 30000);
