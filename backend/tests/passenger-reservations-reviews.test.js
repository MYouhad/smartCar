const { createPassengerMemoryStore } = require('./support/memory-passenger');

const mockStore = createPassengerMemoryStore({
  users: [
    {
      id: 'user-driver-1',
      firebaseUid: 'driver-1',
      fullName: 'Youssef Amrani',
      university: 'Université Ibn Zohr',
      universityVerified: true,
    },
    {
      id: 'user-passenger-1',
      firebaseUid: 'passenger-1',
      fullName: 'Salma Bennani',
      university: 'Université Ibn Zohr',
      universityVerified: true,
    },
    {
      id: 'user-passenger-2',
      firebaseUid: 'passenger-2',
      fullName: 'Karim Tazi',
      university: 'Université Ibn Zohr',
      universityVerified: true,
    },
  ],
  vehicles: [
    {
      id: 'veh-1',
      ownerId: 'user-driver-1',
      make: 'Dacia',
      model: 'Sandero',
      color: 'White',
      year: 2022,
      passengerCapacity: 4,
    },
  ],
  trips: [
    {
      id: 'trip-open-1',
      driverId: 'user-driver-1',
      vehicleId: 'veh-1',
      origin: 'Agadir Centre',
      destination: 'Campus Ibn Zohr',
      departureAt: '2027-06-15T08:30:00.000Z',
      seats: 2,
      contributionDh: 15,
      status: 'published',
    },
    {
      id: 'trip-open-2',
      driverId: 'user-driver-1',
      vehicleId: 'veh-1',
      origin: 'Inezgane',
      destination: 'ENSA Agadir',
      departureAt: '2027-06-16T14:00:00.000Z',
      seats: 3,
      contributionDh: 25,
      status: 'published',
    },
    {
      id: 'trip-full',
      driverId: 'user-driver-1',
      vehicleId: 'veh-1',
      origin: 'Agadir Centre',
      destination: 'Campus Ibn Zohr',
      departureAt: '2027-06-15T09:00:00.000Z',
      seats: 0,
      contributionDh: 10,
      status: 'published',
    },
    {
      id: 'trip-in-progress',
      driverId: 'user-driver-1',
      vehicleId: 'veh-1',
      origin: 'Talborjt',
      destination: 'Campus Ibn Zohr',
      departureAt: '2027-06-15T07:00:00.000Z',
      seats: 2,
      contributionDh: 10,
      status: 'in_progress',
    },
    {
      id: 'trip-completed-1',
      driverId: 'user-driver-1',
      vehicleId: 'veh-1',
      origin: 'Hay Salam',
      destination: 'Campus Ibn Zohr',
      departureAt: '2025-05-01T08:00:00.000Z',
      seats: 1,
      contributionDh: 12,
      status: 'completed',
    },
  ],
  bookings: [
    {
      id: 'booking-completed-p1',
      tripId: 'trip-completed-1',
      passengerId: 'user-passenger-1',
      seatsBooked: 1,
      status: 'CONFIRMED',
      createdAt: new Date('2025-04-30T10:00:00.000Z'),
      updatedAt: new Date('2025-04-30T10:00:00.000Z'),
    },
  ],
});

jest.mock('../src/config/firebase', () => ({
  auth: () => ({
    async verifyIdToken(token) {
      if (!['driver-1', 'passenger-1', 'passenger-2'].includes(token)) {
        throw new Error('Invalid token');
      }
      return { uid: token };
    },
  }),
}));

jest.mock('../src/repositories/trips/trip_search.repository', () => mockStore.tripSearchRepository);
jest.mock('../src/repositories/reservations/reservations.repository', () => mockStore.reservationsRepository);
jest.mock('../src/repositories/reviews/reviews.repository', () => mockStore.reviewsRepository);

const app = require('../src/app');

let server;
let baseUrl;

beforeAll((done) => {
  server = app.listen(0, '127.0.0.1', () => {
    const { port } = server.address();
    baseUrl = `http://127.0.0.1:${port}/api/v1`;
    done();
  });
});

afterAll((done) => {
  server.close(done);
});

async function api(path, { method = 'GET', token, body } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetch(`${baseUrl}${path}`, {
    method,
    headers,
    body: body !== undefined ? JSON.stringify(body) : undefined,
  });
  const data = await res.json();
  return { status: res.status, data };
}

describe('Developer 3 — Trip Search, Reservations & Reviews', () => {
  test('requires authentication on search, reservations, and reviews', async () => {
    expect((await api('/trips/search')).status).toBe(401);
    expect((await api('/reservations/me')).status).toBe(401);
    expect((await api('/reviews/me')).status).toBe(401);
  });

  test('searches published trips with multi-criteria filters and excludes full/non-published trips', async () => {
    const all = await api('/trips/search', { token: 'passenger-1' });
    expect(all.status).toBe(200);
    expect(all.data.map((t) => t.id)).toEqual(['trip-open-1', 'trip-open-2']);
    expect(all.data[0].paymentMethod).toBe('CASH');
    expect(all.data[0].driver.fullName).toBe('Youssef Amrani');
    expect(all.data[0].vehicle.make).toBe('Dacia');

    const byOrigin = await api('/trips/search?origin=agadir&maxPrice=20&date=2027-06-15&timeFrom=08:00&timeTo=09:00', {
      token: 'passenger-1',
    });
    expect(byOrigin.status).toBe(200);
    expect(byOrigin.data).toHaveLength(1);
    expect(byOrigin.data[0].id).toBe('trip-open-1');

    const bySeats = await api('/trips/search?minSeats=3', { token: 'passenger-1' });
    expect(bySeats.status).toBe(200);
    expect(bySeats.data.map((t) => t.id)).toEqual(['trip-open-2']);

    const excludeMine = await api('/trips/search?excludeMine=true', { token: 'driver-1' });
    expect(excludeMine.status).toBe(200);
    expect(excludeMine.data).toEqual([]);
  });

  test('returns passenger trip details including driver, vehicle, and cash payment info', async () => {
    const res = await api('/trips/trip-open-1/details', { token: 'passenger-1' });
    expect(res.status).toBe(200);
    expect(res.data.id).toBe('trip-open-1');
    expect(res.data.paymentInfo.method).toBe('CASH');
    expect(res.data.driver.fullName).toBe('Youssef Amrani');
    expect(res.data.vehicle.model).toBe('Sandero');

    const notFound = await api('/trips/unknown-trip/details', { token: 'passenger-1' });
    expect(notFound.status).toBe(404);
  });

  test('prevents driver from booking own trip, prevents overbooking, and prevents duplicate reservations', async () => {
    const own = await api('/reservations', {
      method: 'POST',
      token: 'driver-1',
      body: { tripId: 'trip-open-1', seatsBooked: 1 },
    });
    expect(own.status).toBe(403);

    const overbook = await api('/reservations', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-open-1', seatsBooked: 5 },
    });
    expect(overbook.status).toBe(409);

    const closed = await api('/reservations', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-in-progress', seatsBooked: 1 },
    });
    expect(closed.status).toBe(409);

    const created = await api('/reservations', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-open-1', seatsBooked: 2 },
    });
    expect(created.status).toBe(201);
    expect(created.data.status).toBe('PENDING');
    expect(mockStore._trips.get('trip-open-1').seats).toBe(2);

    const duplicate = await api('/reservations', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-open-1', seatsBooked: 1 },
    });
    expect(duplicate.status).toBe(409);
  });

  test('accepting a reservation decrements seats in transaction and cancelling restores them', async () => {
    // passenger-2 also requests 1 seat on trip-open-1 while 2 seats are still available
    const p2Req = await api('/reservations', {
      method: 'POST',
      token: 'passenger-2',
      body: { tripId: 'trip-open-1', seatsBooked: 1 },
    });
    expect(p2Req.status).toBe(201);

    // Driver lists pending requests
    const requests = await api('/reservations/driver/requests?status=PENDING', { token: 'driver-1' });
    expect(requests.status).toBe(200);
    expect(requests.data.length).toBeGreaterThanOrEqual(2);

    const p1Booking = requests.data.find((r) => r.passenger.fullName === 'Salma Bennani' && r.tripId === 'trip-open-1');
    expect(p1Booking).toBeDefined();

    // Accept passenger-1 (2 seats) -> trip-open-1 seats goes 2 -> 0
    const accepted = await api(`/reservations/${p1Booking.id}/accept`, {
      method: 'PATCH',
      token: 'driver-1',
      body: {},
    });
    expect(accepted.status).toBe(200);
    expect(accepted.data.status).toBe('CONFIRMED');
    expect(mockStore._trips.get('trip-open-1').seats).toBe(0);

    // Now accepting passenger-2 (1 seat) fails with 409 because 0 seats remain
    const acceptP2 = await api(`/reservations/${p2Req.data.id}/accept`, {
      method: 'PATCH',
      token: 'driver-1',
      body: {},
    });
    expect(acceptP2.status).toBe(409);

    // Driver rejects passenger-2 -> REJECTED, seats remain 0
    const rejectP2 = await api(`/reservations/${p2Req.data.id}/reject`, {
      method: 'PATCH',
      token: 'driver-1',
      body: {},
    });
    expect(rejectP2.status).toBe(200);
    expect(rejectP2.data.status).toBe('REJECTED');
    expect(mockStore._trips.get('trip-open-1').seats).toBe(0);

    // Passenger-1 cancels confirmed reservation -> CANCELLED and seats restored 0 -> 2
    const cancelled = await api(`/reservations/${p1Booking.id}/cancel`, {
      method: 'PATCH',
      token: 'passenger-1',
      body: {},
    });
    expect(cancelled.status).toBe(200);
    expect(cancelled.data.status).toBe('CANCELLED');
    expect(mockStore._trips.get('trip-open-1').seats).toBe(2);
  });

  test('reviews: enforces completed trip & eligible passenger, prevents duplicates, computes driver average', async () => {
    // Cannot review an uncompleted trip
    const uncompleted = await api('/reviews', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-open-1', rating: 5, comment: 'Great!' },
    });
    expect(uncompleted.status).toBe(409);

    // Driver cannot review own trip
    const ownReview = await api('/reviews', {
      method: 'POST',
      token: 'driver-1',
      body: { tripId: 'trip-completed-1', rating: 5, comment: 'Self' },
    });
    expect(ownReview.status).toBe(403);

    // Passenger-2 was not on trip-completed-1
    const nonMember = await api('/reviews', {
      method: 'POST',
      token: 'passenger-2',
      body: { tripId: 'trip-completed-1', rating: 4 },
    });
    expect(nonMember.status).toBe(409);

    // Passenger-1 submits valid review for trip-completed-1
    const created = await api('/reviews', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-completed-1', rating: 5, comment: 'Ponctuel et agréable' },
    });
    expect(created.status).toBe(201);
    expect(created.data.rating).toBe(5);

    // Duplicate review rejected
    const duplicate = await api('/reviews', {
      method: 'POST',
      token: 'passenger-1',
      body: { tripId: 'trip-completed-1', rating: 4 },
    });
    expect(duplicate.status).toBe(409);

    // Driver summary
    const driverReviews = await api('/reviews/driver/user-driver-1', { token: 'passenger-2' });
    expect(driverReviews.status).toBe(200);
    expect(driverReviews.data.averageRating).toBe(5);
    expect(driverReviews.data.reviewCount).toBe(1);
    expect(driverReviews.data.reviews).toHaveLength(1);

    // My reservations history reflects hasReviewed = true
    const history = await api('/reservations/me?scope=history', { token: 'passenger-1' });
    expect(history.status).toBe(200);
    const completedItem = history.data.find((r) => r.tripId === 'trip-completed-1');
    expect(completedItem).toBeDefined();
    expect(completedItem.status).toBe('COMPLETED');
    expect(completedItem.hasReviewed).toBe(true);
    expect(completedItem.canReview).toBe(false);
  });
});
