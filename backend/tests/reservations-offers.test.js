jest.mock('../src/repositories/reservations/reservations.repository', () => ({
  transaction: fn => fn({}),
  resolveUserId: id => id,
  findTripAndBookingForUpdate: jest.fn(),
  pendingGroup: jest.fn(),
  closeAlternatives: jest.fn(),
  updateBookingStatus: jest.fn(async (booking, status, transaction, patch) =>
    Object.assign(booking, patch, { status })),
}));
jest.mock('../src/repositories/trips/trip-capacity', () => ({
  remainingSeats: n => n, confirmedSeatCount: () => 0, findConfirmedBookings: async () => [],
}));
const repo = require('../src/repositories/reservations/reservations.repository');
const service = require('../src/services/reservations/reservations.service');
const schema = require('../src/validators/reservations/reservations.validator');
let booking;
let trip;
beforeEach(() => {
  jest.clearAllMocks();
  booking = { status: 'PENDING', passengerId: 'p', seatsBooked: 2, offeredPrice: 25 };
  trip = { id: 't', status: 'published', departureAt: new Date(Date.now() + 60000), driverId: 'd', seats: 2 };
  repo.findTripAndBookingForUpdate.mockResolvedValue({ booking, trip });
});
test('quotes remain pending until passenger confirms exactly once', async () => {
  await service.respond('d','b',30);
  expect(booking).toMatchObject({ status:'PENDING', driverPrice:30, offeredPrice:25 });
  await expect(service.respond('d','b',30,true)).rejects.toMatchObject({statusCode:404});
  await expect(service.respond('p','b',25,true)).rejects.toMatchObject({statusCode:409});
  await service.respond('p','b',30,true);
  expect(booking).toMatchObject({status:'CONFIRMED', offeredPrice:25, acceptedPrice:30});
  await expect(service.respond('p','b',30,true)).rejects.toMatchObject({statusCode:409});
  expect(repo.closeAlternatives).toHaveBeenCalledTimes(1);
});
test('legacy driver accept only quotes a negotiated booking',async()=>{
  await service.accept('d','b');
  expect(booking).toMatchObject({status:'PENDING',driverPrice:25});
  trip.seats=1;
  await expect(service.respond('p','b',25,true)).rejects.toMatchObject({statusCode:409});
  trip.seats=2;
  trip.departureAt=new Date(0);
  await expect(service.respond('p','b',25,true)).rejects.toMatchObject({statusCode:409});
});
test.each([0,-1,1.255,null,undefined])('invalid fare %s is rejected',price=>{
  expect(schema.price.validate({price}).error).toBeDefined();
});

test('only the passenger can revise all pending prices before a quote', async () => {
  booking.update = jest.fn();
  const other = { offeredPrice: 25, update: jest.fn() };
  repo.pendingGroup.mockResolvedValue([booking, other]);
  await expect(service.reviseFare('d', 'b', 30, 25)).rejects.toMatchObject({statusCode:404});
  await expect(service.reviseFare('p', 'b', 30, 20)).rejects.toMatchObject({statusCode:409});
  other.driverPrice = 27;
  await expect(service.reviseFare('p', 'b', 30, 25)).rejects.toMatchObject({statusCode:409});
  expect(booking.update).not.toHaveBeenCalled();
  other.driverPrice = null;
  await service.reviseFare('p', 'b', 30, 25);
  for (const row of [booking,other]) {
    expect(row.update).toHaveBeenCalledWith({offeredPrice:30},expect.any(Object));
  }
});
