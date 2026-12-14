jest.mock('../src/models/trip-pricing-adjustment', () => ({ findAll: async () => [] }));
const mockFindDriverId = jest.fn();
const mockUserFindOne = jest.fn();
const mockBookingFindAll = jest.fn();
const mockTransaction = jest.fn(async (optsOrOp, maybeOp) => {
  const op = typeof optsOrOp === 'function' ? optsOrOp : maybeOp;
  return op({ LOCK: { UPDATE: 'UPDATE' } });
});

jest.mock('../src/config/database', () => ({
  transaction: mockTransaction,
  models: {},
  define: jest.fn(() => ({
    belongsTo: jest.fn(),
    hasMany: jest.fn(),
  })),
}));

jest.mock('../src/services/authentication/authentication.service', () => ({
  User: {
    findOne: mockUserFindOne,
  },
}));

jest.mock('../src/repositories/driver-owner', () => ({
  findOwnerId: mockFindDriverId,
  requireOwnerId: jest.fn(),
}));

jest.mock('../src/models/booking', () => ({
  findAll: mockBookingFindAll,
  belongsTo: jest.fn(),
}));

jest.mock('../src/models/trip', () => ({
  hasMany: jest.fn(),
}));

jest.mock('../src/models/vehicle', () => ({}));
jest.mock('../src/models/review', () => ({}));

const repository = require('../src/repositories/reservations/reservations.repository');
const service = require('../src/services/reservations/reservations.service');

beforeEach(() => {
  jest.clearAllMocks();
});

test('listForDriver returns CONFIRMED bookings on completed trips when status=COMPLETED', async () => {
  mockFindDriverId.mockResolvedValue('driver-uuid');
  mockBookingFindAll
    .mockResolvedValueOnce([
      {
        id: 'booking-1',
        tripId: 'trip-completed',
        passengerId: 'passenger-uuid',
        seatsBooked: 1,
        status: 'CONFIRMED',
        createdAt: new Date('2026-12-01T10:00:00Z'),
        updatedAt: new Date('2026-12-01T10:00:00Z'),
        trip: {
          id: 'trip-completed',
          driverId: 'driver-uuid',
          origin: 'Campus',
          destination: 'Centre',
          originLatitude: 30.42,
          originLongitude: -9.59,
          destinationLatitude: 31.63,
          destinationLongitude: -8.01,
          departureAt: new Date('2026-12-01T12:00:00Z'),
          seats: 3,
          contributionDh: 10,
          status: 'completed',
        },
        passenger: {
          id: 'passenger-uuid',
          fullName: 'Salma',
          university: 'UIZ',
          universityVerified: true,
        },
      },
      {
        id: 'booking-2',
        tripId: 'trip-active',
        passengerId: 'passenger-uuid',
        seatsBooked: 1,
        status: 'CONFIRMED',
        createdAt: new Date('2026-12-02T10:00:00Z'),
        updatedAt: new Date('2026-12-02T10:00:00Z'),
        trip: {
          id: 'trip-active',
          driverId: 'driver-uuid',
          origin: 'Campus',
          destination: 'Gare',
          departureAt: new Date('2026-12-12T12:00:00Z'),
          seats: 3,
          contributionDh: 15,
          status: 'published',
        },
        passenger: {
          id: 'passenger-uuid',
          fullName: 'Salma',
          university: 'UIZ',
          universityVerified: true,
        },
      },
    ])
    .mockResolvedValueOnce([
      { tripId: 'trip-completed', passengerId: 'passenger-uuid', status: 'CONFIRMED', seatsBooked: 1 },
      { tripId: 'trip-active', passengerId: 'passenger-uuid', status: 'CONFIRMED', seatsBooked: 1 },
    ]);

  const completed = await repository.listForDriver('driver-uid', { status: 'COMPLETED' });
  expect(completed.map((item) => item.id)).toEqual(['booking-1']);
  expect(completed[0].status).toBe('COMPLETED');
  expect(completed[0].trip).toMatchObject({
    originLatitude: 30.42,
    originLongitude: -9.59,
    destinationLatitude: 31.63,
    destinationLongitude: -8.01,
  });
});

test('reservations service rejects creation when user is not university-verified', async () => {
  mockUserFindOne.mockResolvedValue({
    id: 'user-1',
    firebaseUid: 'unverified-uid',
    universityVerified: false,
  });

  await expect(
    service.create('unverified-uid', {
      tripId: '11111111-1111-4111-8111-111111111111',
      seatsBooked: 1,
    }),
  ).rejects.toMatchObject({
    statusCode: 403,
    publicMessage: 'Verified university membership required',
  });
});

test('reservations service rejects creation when user account is SUSPENDED', async () => {
  mockUserFindOne.mockResolvedValue({
    id: 'user-2',
    firebaseUid: 'suspended-uid',
    universityVerified: true,
    status: 'SUSPENDED',
  });

  await expect(
    service.create('suspended-uid', {
      tripId: '11111111-1111-4111-8111-111111111111',
      seatsBooked: 1,
    }),
  ).rejects.toMatchObject({
    statusCode: 403,
    publicMessage: 'Suspended accounts cannot create reservations',
  });
});
