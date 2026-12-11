const mockUserFindOne = jest.fn();
const mockTripFindAll = jest.fn();

jest.mock('../src/config/database', () => ({
  transaction: jest.fn(),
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

jest.mock('../src/models/trip', () => ({
  findAll: mockTripFindAll,
  belongsTo: jest.fn(),
  hasMany: jest.fn(),
}));

jest.mock('../src/models/vehicle', () => ({}));
jest.mock('../src/models/booking', () => ({}));

const { tripsRepository } = require('../src/repositories/trips/trips.repository');

beforeEach(() => {
  jest.clearAllMocks();
});

test('tripsRepository.search ranks trips by Smart Matching score (university, route, price, timing)', async () => {
  mockUserFindOne.mockResolvedValue({ id: 'pas-1', university: 'UIZ' });
  const soon = new Date(Date.now() + 2 * 60 * 60 * 1000);
  const later = new Date(Date.now() + 5 * 24 * 60 * 60 * 1000);

  mockTripFindAll.mockResolvedValue([
    {
      id: 'trip-partial',
      status: 'published',
      origin: 'Agadir North',
      destination: 'Campus Annex',
      departureAt: later,
      seats: 2,
      contributionDh: 35,
      driver: { id: 'd2', fullName: 'Other', university: 'OtherUni', universityVerified: false },
      vehicle: { id: 'v2', make: 'Renault', model: 'Clio', color: 'Gray', year: 2020, passengerCapacity: 4, verificationStatus: 'APPROVED' },
      bookings: [],
    },
    {
      id: 'trip-smart-best',
      status: 'published',
      origin: 'Agadir',
      destination: 'Campus',
      departureAt: soon,
      seats: 4,
      contributionDh: 10,
      driver: { id: 'd1', fullName: 'Youssef', university: 'UIZ', universityVerified: true },
      vehicle: { id: 'v1', make: 'Dacia', model: 'Sandero', color: 'White', year: 2022, passengerCapacity: 4, verificationStatus: 'APPROVED' },
      bookings: [],
    },
  ]);

  const result = await tripsRepository.search(
    { departure: 'Agadir', destination: 'Campus', smartMatch: true, sort: 'smart' },
    { firebaseUid: 'pas-uid' },
  );

  expect(result.items.map((item) => item.id)).toEqual(['trip-smart-best', 'trip-partial']);
  expect(result.items[0].matchScore).toBeGreaterThan(result.items[1].matchScore);
  expect(result.items[0].matchReasons).toEqual(
    expect.arrayContaining(['Exact route match', 'Same university', 'Departing soon', 'Low contribution']),
  );
});
