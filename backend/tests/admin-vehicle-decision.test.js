const sequelize = require('../src/config/database');
const { Op } = require('sequelize');
const { User } = require('../src/services/authentication/authentication.service');
const Vehicle = require('../src/models/vehicle');
const Trip = require('../src/models/trip');
const Booking = require('../src/models/booking');
const locationCleanup = require('../src/modules/live-trip-location/live-trip-location.cleanup');
const { VerificationAudit } = require('../src/modules/university-verification/verification.service');
const {
  decideVehicle,
  listUsers,
  listVehicles,
  listTrips,
} = require('../src/modules/admin/admin.service');

afterEach(() => {
  jest.useRealTimers();
  jest.restoreAllMocks();
  locationCleanup.setLiveTripLocationSocketServer(undefined);
});

// This uses mocked Sequelize models/transactions; database commit behavior is
// covered only by the unavailable external MySQL integration prerequisite.
test.each(['APPROVED', 'REJECTED'])(
  'unit orchestration locks the vehicle and only cancels its published trips on %s',
  async (decision) => {
    const transaction = { LOCK: { UPDATE: 'UPDATE' } };
    let transactionCompleted = false;
    const vehicle = {
      id: 'vehicle-id',
      owner: { firebaseUid: 'owner-id' },
      update: jest.fn(async (changes) => Object.assign(vehicle, changes)),
    };
    jest.spyOn(sequelize, 'transaction').mockImplementation(async (operation) => {
      const result = await operation(transaction);
      transactionCompleted = true;
      return result;
    });
    jest.spyOn(User, 'findOne').mockResolvedValue({ id: 'admin-id' });
    const find = jest.spyOn(Vehicle, 'findByPk').mockResolvedValue(vehicle);
    const cancel = jest.spyOn(Trip, 'update').mockResolvedValue([2]);
    const affected = jest.spyOn(Trip, 'findAll').mockResolvedValue([{ id: 'trip-1' }, { id: 'trip-2' }]);
    const clear = jest.spyOn(require('../src/repositories/live-trip-location.repository'), 'terminate')
      .mockImplementation(async () => {
        expect(transactionCompleted).toBe(true);
        return 0;
      });
    const cleanupLog = jest.spyOn(console, 'error').mockImplementation(() => {});
    const audit = jest.spyOn(VerificationAudit, 'create').mockResolvedValue({});
    const emitted = [];
    locationCleanup.setLiveTripLocationSocketServer({
      to: (room) => ({ emit: (event, payload) => {
        expect(transactionCompleted).toBe(true);
        emitted.push({ room, event, payload });
      } }),
      in: () => ({ socketsLeave: jest.fn().mockResolvedValue(undefined) }),
    });

    await expect(decideVehicle(vehicle.id, 'admin-uid', decision, 'Photo illisible'))
      .resolves.toMatchObject({ id: vehicle.id, verificationStatus: decision });
    expect(find).toHaveBeenCalledWith(vehicle.id, expect.objectContaining({
      transaction, lock: transaction.LOCK.UPDATE,
    }));
    expect(vehicle.update).toHaveBeenCalledWith(expect.objectContaining({
      verificationStatus: decision, reviewedBy: 'admin-id',
    }), { transaction });
    expect(audit).toHaveBeenCalledWith(expect.objectContaining({ action: decision }), { transaction });
    if (decision === 'REJECTED') {
      expect(affected).toHaveBeenCalledWith(expect.objectContaining({
        attributes: ['id'], where: { vehicleId: vehicle.id, status: 'published' }, transaction,
      }));
      expect(cancel).toHaveBeenCalledWith({ status: 'cancelled' }, {
        where: { vehicleId: vehicle.id, status: 'published' }, transaction,
      });
      expect(find.mock.invocationCallOrder[0]).toBeLessThan(cancel.mock.invocationCallOrder[0]);
      expect(clear).toHaveBeenCalledTimes(2);
      expect(clear).toHaveBeenNthCalledWith(1, 'trip-1');
      expect(clear).toHaveBeenNthCalledWith(2, 'trip-2');
      expect(emitted).toEqual([
        { room: 'trip:live:trip-1', event: 'trip:location:ended', payload: { tripId: 'trip-1' } },
        { room: 'trip:live:trip-2', event: 'trip:location:ended', payload: { tripId: 'trip-2' } },
      ]);
      expect(cleanupLog).not.toHaveBeenCalled();
    } else {
      expect(cancel).not.toHaveBeenCalled();
      expect(clear).not.toHaveBeenCalled();
      expect(emitted).toEqual([]);
    }
  },
);

test('lists only recognized document categories, including legacy registration', async () => {
  jest.spyOn(Vehicle, 'findAndCountAll').mockResolvedValue({
    count: 2,
    rows: [
      { id: 'new', documentKeys: '{"licenseFront":"private","unknown":"hidden"}', registrationPhotoKey: 'legacy' },
      { id: 'empty' },
    ],
  });

  const { items, pagination } = await listVehicles();
  expect(items.map(({ documentKinds }) => documentKinds))
    .toEqual([['registrationFront', 'licenseFront'], []]);
  expect(pagination).toEqual({ page: 1, pageSize: 25, total: 2, totalPages: 1 });
  for (const vehicle of items) {
    expect(vehicle).not.toHaveProperty('documentKeys');
    expect(vehicle).not.toHaveProperty('registrationPhotoKey');
  }
});

test('paginates user search results on the database query', async () => {
  const find = jest.spyOn(User, 'findAndCountAll').mockResolvedValue({
    count: 31,
    rows: [{
      id: 'user-id',
      firebaseUid: 'firebase-uid',
      fullName: 'Sam Driver',
      email: 'sam@example.com',
    }],
  });

  const result = await listUsers({ search: 'sam', page: '2', pageSize: '10' });

  expect(find).toHaveBeenCalledWith(expect.objectContaining({
    limit: 10,
    offset: 10,
    where: expect.objectContaining({
      [Op.or]: expect.arrayContaining([
        { fullName: { [Op.like]: '%sam%' } },
      ]),
    }),
  }));
  expect(result.items).toHaveLength(1);
  expect(result.pagination).toEqual({ page: 2, pageSize: 10, total: 31, totalPages: 4 });
});

test('applies trip status and association search before pagination', async () => {
  const find = jest.spyOn(Trip, 'findAndCountAll').mockResolvedValue({
    count: 0,
    rows: [],
  });

  await expect(listTrips({
    status: 'published',
    search: 'Central',
    page: '3',
    pageSize: '20',
  })).resolves.toMatchObject({
    items: [],
    pagination: { page: 3, pageSize: 20, total: 0, totalPages: 0 },
  });
  expect(find).toHaveBeenCalledWith(expect.objectContaining({
    limit: 20,
    offset: 40,
    subQuery: false,
    where: expect.objectContaining({
      status: 'published',
      [Op.or]: expect.arrayContaining([
        { origin: { [Op.like]: '%Central%' } },
        { '$driver.fullName$': { [Op.like]: '%Central%' } },
      ]),
    }),
  }));
});

test.each([
  [{ page: '0' }, 'Page must be a positive integer.'],
  [{ pageSize: '101' }, 'Page size must be an integer between 1 and 100.'],
])('rejects invalid pagination input %j', async (query, message) => {
  await expect(listUsers(query)).rejects.toMatchObject({ statusCode: 400, message });
});

test('returns a complete daily activity series from users, trips, and bookings', async () => {
  jest.useFakeTimers().setSystemTime(new Date('2026-12-09T15:30:00.000Z'));
  jest.spyOn(User, 'findAll').mockResolvedValue([
    { date: '2026-12-03', count: '2' },
    { date: '2026-12-09', count: '1' },
  ]);
  jest.spyOn(Trip, 'findAll').mockResolvedValue([
    { date: '2026-12-05', count: '1' },
  ]);
  jest.spyOn(Booking, 'findAll').mockResolvedValue([
    { date: '2026-12-05', count: '3' },
  ]);

  const { getActivityAnalytics } = require('../src/modules/admin/admin.service');
  const result = await getActivityAnalytics({ period: '7d' });

  expect(result.period).toBe('7d');
  expect(result.points).toHaveLength(7);
  expect(result.points[0]).toEqual({
    date: '2026-12-03', users: 2, trips: 0, bookings: 0,
  });
  expect(result.points[2]).toEqual({
    date: '2026-12-05', users: 0, trips: 1, bookings: 3,
  });
  expect(result.points[6]).toEqual({
    date: '2026-12-09', users: 1, trips: 0, bookings: 0,
  });

  for (const model of [User, Trip, Booking]) {
    const query = model.findAll.mock.calls[0][0];
    expect(query.where.createdAt[Op.gte]).toEqual(new Date('2026-12-03T00:00:00.000Z'));
    expect(query.where.createdAt[Op.lt]).toEqual(new Date('2026-12-10T00:00:00.000Z'));
    expect(query.group).toHaveLength(1);
    expect(query.raw).toBe(true);
  }
});

test('rejects unsupported activity analytics periods', async () => {
  const { getActivityAnalytics } = require('../src/modules/admin/admin.service');
  await expect(getActivityAnalytics({ period: '__proto__' }))
    .rejects.toMatchObject({
      statusCode: 400,
      message: 'Period must be 7d, 30d, or 90d.',
    });
});
