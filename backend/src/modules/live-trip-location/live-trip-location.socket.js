const repository = require('../../repositories/live-trip-location.repository');

const MIN_UPDATE_INTERVAL_MS = 1000;
const roomFor = (tripId) => `trip:live:${tripId}`;

function attachLiveTripLocationSockets(io) {
  io.on('connection', (socket) => {
    const lastPublishedAt = new Map();

    socket.on('trip:location:join', async (payload, acknowledge) => {
      const ack = typeof acknowledge === 'function' ? acknowledge : () => {};
      const tripId = payload?.tripId;
      if (typeof tripId !== 'string' || !tripId) return ack({ ok: false, error: 'tripId is required' });
      try {
        if (!await repository.canView(socket.data.firebaseUid, tripId)) {
          return ack({ ok: false, error: 'Active trip access denied' });
        }
        await socket.join(roomFor(tripId));
        return ack({ ok: true, location: await repository.latest(tripId) });
      } catch (_) {
        return ack({ ok: false, error: 'Could not join live trip' });
      }
    });

    socket.on('trip:location:leave', (payload) => {
      if (typeof payload?.tripId === 'string') socket.leave(roomFor(payload.tripId));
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
        if (!await repository.canPublish(socket.data.firebaseUid, tripId)) {
          return ack({ ok: false, error: 'Only the active trip driver can publish location' });
        }
        const location = await repository.save(tripId, latitude, longitude);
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
