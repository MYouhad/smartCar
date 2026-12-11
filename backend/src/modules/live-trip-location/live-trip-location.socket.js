const repository = require('../../repositories/live-trip-location.repository');
const { setLiveTripLocationSocketServer } = require('./live-trip-location.cleanup');

const MIN_UPDATE_INTERVAL_MS = 1000;
const roomFor = (tripId) => `trip:live:${tripId}`;

function attachLiveTripLocationSockets(io) {
  setLiveTripLocationSocketServer(io);
  io.on('connection', (socket) => {
    const lastPublishedAt = new Map();
    socket.data.liveTripLocationRooms = new Set();
    socket.data.liveTripLocationPublishingTrips = new Set();

    socket.on('trip:location:join', async (payload, acknowledge) => {
      const ack = typeof acknowledge === 'function' ? acknowledge : () => {};
      const tripId = payload?.tripId;
      if (typeof tripId !== 'string' || !tripId) return ack({ ok: false, error: 'tripId is required' });
      try {
        if (!await repository.canView(socket.data.firebaseUid, tripId)) {
          return ack({ ok: false, error: 'Active trip access denied' });
        }
        await socket.join(roomFor(tripId));
        // The trip can terminate between the first authorization check and
        // the asynchronous room join. Recheck after joining to close that gap.
        if (!await repository.canView(socket.data.firebaseUid, tripId)) {
          await socket.leave(roomFor(tripId));
          return ack({ ok: false, error: 'Active trip access denied' });
        }
        socket.data.liveTripLocationRooms.add(tripId);
        return ack({ ok: true, location: await repository.latest(tripId) });
      } catch (_) {
        return ack({ ok: false, error: 'Could not join live trip' });
      }
    });

    socket.on('trip:location:leave', (payload) => {
      if (typeof payload?.tripId === 'string') {
        socket.leave(roomFor(payload.tripId));
        socket.data.liveTripLocationRooms.delete(payload.tripId);
      }
    });

    socket.on('trip:location:update', async (payload, acknowledge) => {
      const ack = typeof acknowledge === 'function' ? acknowledge : () => {};
      const { tripId, latitude, longitude } = payload || {};
      if (typeof tripId !== 'string' || !Number.isFinite(latitude) || !Number.isFinite(longitude)) {
        return ack({ ok: false, error: 'Valid tripId and coordinates are required' });
      }
      if (!repository.validCoordinates(latitude, longitude)) {
        return ack({ ok: false, error: 'Coordinates out of range' });
      }
      const now = Date.now();
      const previous = lastPublishedAt.get(tripId) || 0;
      if (now - previous < MIN_UPDATE_INTERVAL_MS) {
        return ack({ ok: false, error: 'Location update rate exceeded' });
      }
      try {
        const wasPublishing = socket.data.liveTripLocationPublishingTrips.has(tripId);
        if (!await repository.canPublish(socket.data.firebaseUid, tripId)) {
          if (wasPublishing) {
            socket.emit('trip:location:ended', { tripId });
            socket.leave(roomFor(tripId));
            socket.data.liveTripLocationRooms.delete(tripId);
            socket.data.liveTripLocationPublishingTrips.delete(tripId);
          }
          return ack({ ok: false, error: 'Only the active trip driver can publish location' });
        }
        // Join before the transactionally locked write so a concurrent
        // completion either reaches this socket or is detected by publish().
        socket.data.liveTripLocationPublishingTrips.add(tripId);
        await socket.join(roomFor(tripId));
        socket.data.liveTripLocationRooms.add(tripId);
        const location = await repository.publish(socket.data.firebaseUid, tripId, latitude, longitude);
        if (!location) {
          socket.emit('trip:location:ended', { tripId });
          socket.leave(roomFor(tripId));
          socket.data.liveTripLocationRooms.delete(tripId);
          socket.data.liveTripLocationPublishingTrips.delete(tripId);
          return ack({ ok: false, error: 'Only the active trip driver can publish location' });
        }
        lastPublishedAt.set(tripId, now);
        io.to(roomFor(tripId)).emit('driver:location', location);
        return ack({ ok: true, updatedAt: location.updatedAt });
      } catch (_) {
        return ack({ ok: false, error: 'Could not publish location' });
      }
    });

    socket.on('disconnect', () => lastPublishedAt.clear());
  });
}

module.exports = { attachLiveTripLocationSockets, roomFor, MIN_UPDATE_INTERVAL_MS };
