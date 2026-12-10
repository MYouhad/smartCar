const repository = require('../../repositories/reservations/reservations.repository');

function reservationError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

async function create(firebaseUid, body) {
  return repository.create(firebaseUid, body);
}

async function listMine(firebaseUid) {
  return repository.listMine(firebaseUid);
}

async function listIncoming(firebaseUid) {
  return repository.listIncoming(firebaseUid);
}

async function get(firebaseUid, id) {
  return repository.get(firebaseUid, id);
}

async function cancel(firebaseUid, id) {
  return repository.cancel(firebaseUid, id);
}

async function accept(firebaseUid, id) {
  return repository.accept(firebaseUid, id);
}

async function reject(firebaseUid, id, reason) {
  if (typeof reason !== 'string') throw reservationError(400, 'Reason must be a string');
  return repository.reject(firebaseUid, id, reason.trim());
}

module.exports = { create, listMine, listIncoming, get, cancel, accept, reject };
