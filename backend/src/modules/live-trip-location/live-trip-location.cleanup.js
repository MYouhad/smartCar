const repository = require('../../repositories/live-trip-location.repository');

let io;
function setLiveTripLocationSocketServer(server) { io = server; }

async function notifyTripEnded(tripId) {
  const room = `trip:live:${tripId}`;
  if (!io) return;
  const failures = [];
  try {
    io.to(room).emit('trip:location:ended', { tripId });
  } catch (error) {
    failures.push(error);
  }
  try {
    if (typeof io.in(room).socketsLeave === 'function') await io.in(room).socketsLeave(room);
  } catch (error) {
    failures.push(error);
  }
  if (failures.length === 1) throw failures[0];
  if (failures.length > 1) throw new AggregateError(failures, 'Trip termination delivery and room eviction failed.');
}

async function clearTripLocation(tripId, transaction) {
  if (!tripId) return 0;
  return repository.terminate(tripId, transaction);
}

async function notifyTripEndedSafely(tripId) {
  try { await notifyTripEnded(tripId); }
  catch (error) { console.error(`Post-commit live-location notification failed for trip ${tripId}:`, error); }
}

async function terminateTripLocation(tripId) {
  if (!tripId) return 0;
  const deleted = await repository.terminate(tripId);
  await notifyTripEndedSafely(tripId);
  return deleted;
}

module.exports = { setLiveTripLocationSocketServer, clearTripLocation, notifyTripEnded, notifyTripEndedSafely, terminateTripLocation };
