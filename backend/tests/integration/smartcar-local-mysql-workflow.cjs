// Run only against the verified, empty local SmartCar development database:
// SMARTCAR_LOCAL_DB_TEST=1 node tests/integration/smartcar-local-mysql-workflow.cjs
'use strict';

const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { EventEmitter } = require('node:events');
const http = require('node:http');
const WebSocket = require('ws');

function connectSocket(baseUrl, uid) {
  return new Promise((resolve, reject) => {
    const address = baseUrl.replace(/^http/, 'ws') + '/socket.io/?EIO=4&transport=websocket';
    const ws = new WebSocket(address);
    const events = new EventEmitter();
    const client = {
      ws,
      received: [],
      pendingAcks: new Map(),
      nextAckId: 0,
      waitFor(eventName, predicate = () => true, timeoutMs = 5000) {
        const existing = this.received.find((event) => event.name === eventName && predicate(event.payload));
        if (existing) return Promise.resolve(existing.payload);
        return new Promise((resolveEvent, rejectEvent) => {
          const timer = setTimeout(() => {
            events.off(eventName, onEvent);
            rejectEvent(new Error(`Timed out waiting for Socket.IO event ${eventName}`));
          }, timeoutMs);
          const onEvent = (payload) => {
            if (!predicate(payload)) return;
            clearTimeout(timer);
            events.off(eventName, onEvent);
            resolveEvent(payload);
          };
          events.on(eventName, onEvent);
        });
      },
      emitAck(eventName, payload, timeoutMs = 5000) {
        const id = ++this.nextAckId;
        return new Promise((resolveAck, rejectAck) => {
          const timer = setTimeout(() => {
            this.pendingAcks.delete(id);
            rejectAck(new Error(`Timed out waiting for Socket.IO acknowledgement ${eventName}`));
          }, timeoutMs);
          this.pendingAcks.set(id, { resolve: resolveAck, reject: rejectAck, timer });
          ws.send(`42${id}${JSON.stringify([eventName, payload])}`);
        });
      },
      eventCount(eventName) {
        return this.received.filter((event) => event.name === eventName).length;
      },
      async close() {
        if (ws.readyState === WebSocket.CLOSED) return;
        await new Promise((resolveClose) => {
          ws.once('close', resolveClose);
          ws.close();
          setTimeout(resolveClose, 1000).unref?.();
        });
      },
    };

    const timer = setTimeout(() => reject(new Error('Socket.IO connection timed out.')), 5000);
    ws.on('error', (error) => {
      clearTimeout(timer);
      reject(error);
    });
    ws.on('message', (data) => {
      const packet = data.toString();
      if (packet.startsWith('0')) {
        ws.send(`40${JSON.stringify({ token: uid })}`);
        return;
      }
      if (packet === '2') {
        ws.send('3');
        return;
      }
      if (packet.startsWith('44')) {
        clearTimeout(timer);
        reject(new Error('Socket.IO authentication was rejected.'));
        return;
      }
      if (packet.startsWith('40')) {
        clearTimeout(timer);
        resolve(client);
        return;
      }
      if (packet.startsWith('43')) {
        const match = packet.slice(2).match(/^(\d+)(.*)$/s);
        const ack = match && client.pendingAcks.get(Number(match[1]));
        if (!ack) return;
        clearTimeout(ack.timer);
        client.pendingAcks.delete(Number(match[1]));
        ack.resolve(JSON.parse(match[2])[0]);
        return;
      }
      if (packet.startsWith('42')) {
        const match = packet.slice(2).match(/^(?:\d+)?(\[.*)$/s);
        if (!match) return;
        const [name, payload] = JSON.parse(match[1]);
        client.received.push({ name, payload });
        events.emit(name, payload);
      }
    });
  });
}

async function main() {
  assert.equal(process.env.SMARTCAR_LOCAL_DB_TEST, '1', 'Explicit local database test opt-in is required.');
  const databaseUrl = process.env.MYSQL_URL || process.env.DATABASE_URL;
  assert.ok(databaseUrl, 'MYSQL_URL or DATABASE_URL must be configured outside the repository.');
  const parsedUrl = new URL(databaseUrl);
  assert.ok(['127.0.0.1', 'localhost', '::1'].includes(parsedUrl.hostname), 'Only a local MySQL host is allowed.');
  assert.equal(decodeURIComponent(parsedUrl.pathname.replace(/^\//, '')), 'smartcar', 'Only the smartcar development database is allowed.');

  const firebasePath = require.resolve('../../src/config/firebase');
  require.cache[firebasePath] = {
    id: firebasePath,
    filename: firebasePath,
    loaded: true,
    exports: { auth: () => ({ verifyIdToken: async (uid) => ({ uid }) }) },
  };

  const sequelize = require('../../src/config/database');
  sequelize.options.logging = false;
  const { User } = require('../../src/services/authentication/authentication.service');
  const Vehicle = require('../../src/models/vehicle');
  const Trip = require('../../src/models/trip');
  const Booking = require('../../src/models/booking');
  const Conversation = require('../../src/models/conversation');
  const Message = require('../../src/models/message');
  const Notification = require('../../src/models/notification');
  const DeviceToken = require('../../src/models/device-token');
  const LiveTripLocation = require('../../src/models/live-trip-location');
  const { VerificationAudit } = require('../../src/modules/university-verification/verification.service');
  const liveLocations = require('../../src/repositories/live-trip-location.repository');
  const { tripsRepository } = require('../../src/repositories/trips/trips.repository');
  const cleanup = require('../../src/modules/live-trip-location/live-trip-location.cleanup');
  const adminService = require('../../src/modules/admin/admin.service');
  const app = require('../../src/app');
  const { attachMessagingSocket } = require('../../src/modules/messaging/messaging.socket');
  const messagingController = require('../../src/modules/messaging/messaging.controller');
  const { installDev4Integrations } = require('../../src/modules/dev4-integrations');

  const tokenPrefix = `dev4-e2e-${randomUUID()}`;
  const uids = ['driver', 'passenger-one', 'passenger-two', 'outsider']
    .map((suffix) => `${tokenPrefix}-${suffix}`);
  const createdUsers = [];
  const tripIds = [];
  const bookingIds = [];
  const conversationIds = [];
  const testToken = `dev4-e2e-token-${randomUUID()}`;
  const server = http.createServer(app);
  const io = attachMessagingSocket(server);
  messagingController.setMessagingSocket(io);
  installDev4Integrations(io);
  const socketClients = [];
  let vehicle;
  let listenerStarted = false;
  let assertions = 0;

  async function request(path, { uid, method = 'GET', body, expectedStatus = 200 } = {}) {
    const headers = {};
    if (uid) headers.Authorization = `Bearer ${uid}`;
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    const response = await fetch(`http://127.0.0.1:${server.address().port}/api/v1${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(12_000),
    });
    const data = await response.json();
    assert.equal(response.status, expectedStatus, `${method} ${path} returned ${response.status}: ${JSON.stringify(data)}`);
    assertions += 1;
    return data;
  }

  async function makeTrip(status = 'published') {
    const trip = await Trip.create({
      driverId: createdUsers[0].id,
      vehicleId: vehicle.id,
      origin: 'Dev4 Smoke Origin',
      destination: 'Dev4 Smoke Destination',
      departureAt: new Date(Date.now() + 60 * 60_000),
      seats: 3,
      contributionDh: 15,
      status,
    });
    tripIds.push(trip.id);
    return trip;
  }

  async function cleanupOwnedRows() {
    if (!createdUsers.length) return;
    const userIds = createdUsers.map((user) => user.id);
    const transaction = await sequelize.transaction();
    try {
      await LiveTripLocation.destroy({ where: { tripId: tripIds }, transaction });
      await Message.destroy({ where: { conversationId: conversationIds }, transaction });
      await Notification.destroy({ where: { userId: userIds }, transaction });
      await DeviceToken.destroy({ where: { userId: userIds }, transaction });
      await Conversation.destroy({ where: { bookingId: bookingIds }, transaction });
      await Booking.destroy({ where: { id: bookingIds }, transaction });
      await Trip.destroy({ where: { id: tripIds }, transaction });
      await VerificationAudit.destroy({ where: { firebaseUid: uids }, transaction });
      if (vehicle) await Vehicle.destroy({ where: { id: vehicle.id }, transaction });
      await User.destroy({ where: { id: userIds }, transaction });
      await transaction.commit();
    } catch (error) {
      await transaction.rollback();
      throw error;
    }
  }

  try {
    await sequelize.authenticate();
    const initialUsers = await User.count();
    assert.equal(initialUsers, 0, 'Refusing to run destructive test cleanup against a database containing users.');

    for (const firebaseUid of uids) {
      createdUsers.push(await User.create({
        firebaseUid,
        fullName: firebaseUid,
        email: `${firebaseUid}@example.test`,
        accountType: 'STUDENT',
        university: 'Dev4 Integration Test',
        universityVerified: true,
      }));
    }
    vehicle = await Vehicle.create({
      ownerId: createdUsers[0].id,
      make: 'Test',
      model: 'Car',
      color: 'Gray',
      registrationNumber: `${String(Math.floor(Math.random() * 90_000) + 10_000)} | T | 1`,
      passengerCapacity: 4,
      verificationStatus: 'APPROVED',
    });

    await new Promise((resolve, reject) => {
      server.once('error', reject);
      server.listen(0, '127.0.0.1', resolve);
    });
    listenerStarted = true;

    const trip = await makeTrip();
    const search = await request(`/trips/search?origin=Dev4%20Smoke%20Origin&destination=Dev4%20Smoke%20Destination&date=${trip.departureAt.toISOString().slice(0, 10)}`, {
      uid: uids[1],
    });
    assert.ok(JSON.stringify(search).includes(trip.id), 'Trip search must return the persisted trip.');
    assertions += 1;
    assert.equal(Number((await Trip.findByPk(trip.id)).contributionDh), 15);
    assertions += 1;

    for (const uid of [uids[1], uids[2]]) {
      const reservation = await request('/reservations', {
        uid,
        method: 'POST',
        body: { tripId: trip.id, seatsBooked: 1 },
        expectedStatus: 201,
      });
      bookingIds.push(reservation.id);
      await request(`/reservations/${reservation.id}/accept`, { uid: uids[0], method: 'PATCH' });
      assert.equal((await Booking.findByPk(reservation.id)).status, 'CONFIRMED');
      assertions += 1;
    }

    const driverConversations = (await request('/messaging/conversations', { uid: uids[0] })).conversations;
    const conversation = driverConversations.find((item) => bookingIds.includes(item.bookingId));
    assert.ok(conversation, 'Confirmed booking must expose its persisted conversation.');
    conversationIds.push(...driverConversations.filter((item) => bookingIds.includes(item.bookingId)).map((item) => item.id));
    assertions += 1;
    const passengerConversation = (await request('/messaging/conversations', { uid: uids[2] })).conversations
      .find((item) => item.bookingId === bookingIds[1]);
    assert.ok(passengerConversation, 'Passenger must see the same confirmed-booking conversation.');
    assert.equal(passengerConversation.id, driverConversations.find((item) => item.bookingId === bookingIds[1]).id);
    assertions += 1;

    // Use independent authenticated Socket.IO WebSocket sessions against this
    // real server: two devices for the driver, the passenger, and an outsider.
    const socketBaseUrl = `http://127.0.0.1:${server.address().port}`;
    const driverSocket = await connectSocket(socketBaseUrl, uids[0]);
    const secondDriverSocket = await connectSocket(socketBaseUrl, uids[0]);
    const passengerSocket = await connectSocket(socketBaseUrl, uids[2]);
    const outsiderSocket = await connectSocket(socketBaseUrl, uids[3]);
    socketClients.push(driverSocket, secondDriverSocket, passengerSocket, outsiderSocket);
    for (const client of [driverSocket, secondDriverSocket, passengerSocket]) {
      assert.deepEqual(await client.emitAck('conversation:join', { conversationId: passengerConversation.id }), { ok: true });
    }
    assert.equal((await outsiderSocket.emitAck('conversation:join', { conversationId: passengerConversation.id })).ok, false);
    assertions += 4;
    await new Promise((resolve) => setTimeout(resolve, 100));
    const typingStart = passengerSocket.emitAck('typing:start', { conversationId: passengerConversation.id });
    assert.deepEqual(await typingStart, { ok: true });
    const typingSeen = await driverSocket.waitFor('typing:start', (event) => event.senderId === uids[2]);
    assert.equal(typingSeen.conversationId, passengerConversation.id);
    assert.equal(secondDriverSocket.eventCount('typing:start'), 1);
    assert.equal(outsiderSocket.eventCount('typing:start'), 0);
    assertions += 4;

    const sent = await request(`/messaging/conversations/${passengerConversation.id}/messages`, {
      uid: uids[2], method: 'POST', body: { text: 'real MariaDB workflow message' }, expectedStatus: 201,
    });
    const deliveredToDriver = await driverSocket.waitFor('message:new', (event) => event.id === sent.id);
    const deliveredToSecondDriver = await secondDriverSocket.waitFor('message:new', (event) => event.id === sent.id);
    await passengerSocket.waitFor('message:new', (event) => event.id === sent.id);
    assert.equal(deliveredToDriver.conversationId, passengerConversation.id);
    assert.equal(deliveredToSecondDriver.id, sent.id);
    assert.equal(outsiderSocket.eventCount('message:new'), 0);
    await driverSocket.waitFor('notification:new', (event) => event.data?.messageId === sent.id);
    await secondDriverSocket.waitFor('notification:new', (event) => event.data?.messageId === sent.id);
    assert.equal(outsiderSocket.eventCount('notification:new'), 0);
    assert.ok(await Message.findByPk(sent.id), 'Message must be persisted.');
    assertions += 8;
    const inbox = await request('/notifications', { uid: uids[0] });
    const notification = inbox.notifications.find((item) => item.data?.messageId === sent.id);
    assert.ok(notification, 'Persisted message must create its recipient notification.');
    assert.equal(inbox.unreadCount, 1);
    assertions += 2;
    const driverRead = await request(`/messaging/conversations/${passengerConversation.id}/read`, {
      uid: uids[0], method: 'POST',
    });
    assert.ok(driverRead.messageIds.includes(sent.id), 'Read receipt must include the persisted message ID.');
    assertions += 1;

    const token = `${testToken}-android`;
    await request('/notifications/device-tokens', {
      uid: uids[0], method: 'POST', body: { token, platform: 'android' },
    });
    assert.equal(await DeviceToken.count({ where: { token } }), 1);
    assertions += 1;
    await request('/notifications/device-tokens', {
      uid: uids[0], method: 'DELETE', body: { token },
    });
    assert.equal(await DeviceToken.count({ where: { token } }), 0);
    assertions += 1;

    await LiveTripLocation.create({ tripId: trip.id, latitude: 34.0209, longitude: -6.8416 });
    const canceled = await request(`/reservations/${bookingIds[0]}/cancel`, { uid: uids[1], method: 'PATCH' });
    assert.equal(canceled.status, 'CANCELLED');
    assert.equal((await Trip.findByPk(trip.id)).status, 'published');
    assert.ok(await LiveTripLocation.findByPk(trip.id), 'One passenger cancellation must not clear trip location.');
    assertions += 3;

    await Trip.update({ departureAt: new Date(Date.now() - 1000) }, { where: { id: trip.id } });
    await request(`/trips/${trip.id}/start`, { uid: uids[0], method: 'PATCH' });
    assert.equal(await liveLocations.canView(uids[2], trip.id), true);
    assert.equal(await liveLocations.canView(uids[3], trip.id), false);
    assert.equal(await liveLocations.publish(uids[3], trip.id, 34.02, -6.84), null);
    assert.deepEqual(await passengerSocket.emitAck('trip:location:join', { tripId: trip.id }).then((reply) => ({ ok: reply.ok })), { ok: true });
    assert.deepEqual(await driverSocket.emitAck('trip:location:join', { tripId: trip.id }).then((reply) => ({ ok: reply.ok })), { ok: true });
    assert.deepEqual(await secondDriverSocket.emitAck('trip:location:join', { tripId: trip.id }).then((reply) => ({ ok: reply.ok })), { ok: true });
    assert.equal((await outsiderSocket.emitAck('trip:location:join', { tripId: trip.id })).ok, false);
    const publishReply = await driverSocket.emitAck('trip:location:update', {
      tripId: trip.id, latitude: 34.021, longitude: -6.842,
    });
    assert.equal(publishReply.ok, true);
    await passengerSocket.waitFor('driver:location', (location) => location.tripId === trip.id && location.latitude === 34.021);
    await secondDriverSocket.waitFor('driver:location', (location) => location.tripId === trip.id && location.latitude === 34.021);
    assert.equal(outsiderSocket.eventCount('driver:location'), 0);
    assertions += 8;

    const rollbackTrip = await makeTrip('in_progress');
    await LiveTripLocation.create({ tripId: rollbackTrip.id, latitude: 34.01, longitude: -6.83 });
    const originalSetStatus = tripsRepository.setStatus;
    const rollbackLogs = [];
    const originalConsoleError = console.error;
    await passengerSocket.emitAck('trip:location:join', { tripId: rollbackTrip.id });
    const endedBeforeRollback = passengerSocket.eventCount('trip:location:ended');
    tripsRepository.setStatus = async (...args) => {
      const result = await originalSetStatus(...args);
      if (args[1] === rollbackTrip.id && args[2] === 'completed') throw new Error('integration rollback sentinel');
      return result;
    };
    console.error = (...args) => rollbackLogs.push(args);
    try {
      await request(`/trips/${rollbackTrip.id}/complete`, { uid: uids[0], method: 'PATCH', expectedStatus: 500 });
    } finally {
      tripsRepository.setStatus = originalSetStatus;
      console.error = originalConsoleError;
    }
    assert.equal((await Trip.findByPk(rollbackTrip.id)).status, 'in_progress');
    assert.ok(await LiveTripLocation.findByPk(rollbackTrip.id), 'Rollback must restore the prior live location.');
    assert.equal(passengerSocket.eventCount('trip:location:ended'), endedBeforeRollback);
    assert.ok(rollbackLogs.some((args) => String(args[0]).includes('integration rollback sentinel')));
    assertions += 4;

    // Completion uses the live Socket.IO server: both driver sessions and the
    // authorized passenger receive termination and leave the room.
    const tripRoom = `trip:live:${trip.id}`;
    const endedCounts = [driverSocket, secondDriverSocket, passengerSocket]
      .map((client) => client.eventCount('trip:location:ended'));
    const completed = await request(`/trips/${trip.id}/complete`, { uid: uids[0], method: 'PATCH' });
    assert.equal(completed.status, 'completed');
    for (const [index, client] of [driverSocket, secondDriverSocket, passengerSocket].entries()) {
      await client.waitFor('trip:location:ended', (event) => event.tripId === trip.id);
      assert.equal(client.eventCount('trip:location:ended'), endedCounts[index] + 1);
    }
    assert.equal((await io.in(tripRoom).fetchSockets()).length, 0);
    assert.equal((await passengerSocket.emitAck('trip:location:join', { tripId: trip.id })).ok, false);
    assert.equal((await driverSocket.emitAck('trip:location:update', {
      tripId: trip.id, latitude: 34.02, longitude: -6.84,
    })).ok, false);
    assert.equal(await liveLocations.publish(uids[0], trip.id, 34.02, -6.84), null);
    assert.equal(await liveLocations.canView(uids[2], trip.id), false);
    assertions += 10;

    // A separate post-commit failure verifies the request still reflects the
    // committed status and location deletion while logging delivery failure.
    const notificationFailureTrip = await makeTrip('in_progress');
    await LiveTripLocation.create({ tripId: notificationFailureTrip.id, latitude: 34.02, longitude: -6.84 });
    const logged = [];
    console.error = (...args) => logged.push(args);
    cleanup.setLiveTripLocationSocketServer({
      to: () => ({ emit: () => { throw new Error('integration socket failure'); } }),
      in: () => ({ socketsLeave: async () => {} }),
    });
    try {
      const failureResult = await request(`/trips/${notificationFailureTrip.id}/complete`, { uid: uids[0], method: 'PATCH' });
      assert.equal(failureResult.status, 'completed');
      assert.equal((await Trip.findByPk(notificationFailureTrip.id)).status, 'completed');
      assert.equal(await LiveTripLocation.findByPk(notificationFailureTrip.id), null);
      assert.ok(logged.some((args) => String(args[0]).includes('Post-commit live-location notification failed')));
      assertions += 4;
    } finally {
      console.error = originalConsoleError;
      cleanup.setLiveTripLocationSocketServer(io);
    }
    assert.equal(await liveLocations.publish(uids[0], trip.id, 34.02, -6.84), null);
    assertions += 1;

    const bulkTrips = [await makeTrip(), await makeTrip()];
    for (const item of bulkTrips) {
      await LiveTripLocation.create({ tripId: item.id, latitude: 34.02, longitude: -6.84 });
    }
    await adminService.decideVehicle(vehicle.id, `${tokenPrefix}-admin`, 'REJECTED', 'integration rejection');
    for (const item of bulkTrips) {
      assert.equal((await Trip.findByPk(item.id)).status, 'cancelled');
      assert.equal(await LiveTripLocation.findByPk(item.id), null);
    }
    assertions += 4;

    const driverCancelledTrip = await makeTrip();
    await LiveTripLocation.create({ tripId: driverCancelledTrip.id, latitude: 34.02, longitude: -6.84 });
    const driverCancellation = await request(`/trips/${driverCancelledTrip.id}/cancel`, {
      uid: uids[0], method: 'PATCH',
    });
    assert.equal(driverCancellation.status, 'cancelled');
    assert.equal(await LiveTripLocation.findByPk(driverCancelledTrip.id), null);
    assertions += 2;

    const staleTrips = [await makeTrip(), await makeTrip()];
    for (const item of staleTrips) {
      await LiveTripLocation.create({ tripId: item.id, latitude: 34.02, longitude: -6.84 });
      await sequelize.query('UPDATE live_trip_locations SET updated_at = DATE_SUB(NOW(3), INTERVAL 10 MINUTE) WHERE trip_id = ?', {
        replacements: [item.id],
      });
    }
    const staleBeforeCleanup = await LiveTripLocation.findByPk(staleTrips[0].id);
    assert.ok(Date.now() - new Date(staleBeforeCleanup.updatedAt).getTime() > 60_000);
    assert.equal(await liveLocations.deleteExpired(new Date(), 1), 1);
    assert.equal(await LiveTripLocation.count({ where: { tripId: staleTrips.map((item) => item.id) } }), 1);
    assert.equal(await liveLocations.deleteExpired(new Date(), 1), 1);
    assert.equal(await LiveTripLocation.count({ where: { tripId: staleTrips.map((item) => item.id) } }), 0);
    assertions += 5;

    console.log(JSON.stringify({ result: 'passed', assertions, database: 'local smartcar', createdTestRecordsCleanedInFinally: true }));
  } finally {
    cleanup.setLiveTripLocationSocketServer(io);
    await Promise.all(socketClients.map((client) => client.close()));
    if (listenerStarted) await new Promise((resolve) => io.close(resolve));
    await cleanupOwnedRows();
    await sequelize.close();
  }
}

main().catch((error) => {
  console.error('LOCAL_MYSQL_WORKFLOW_FAILED', error.name, error.message);
  process.exitCode = 1;
});
