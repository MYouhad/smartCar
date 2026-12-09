const { Server } = require('socket.io');
const firebase = require('../../config/firebase');
const messagingRepository = require('../../repositories/messaging/messaging.repository');

const TYPING_TIMEOUT_MS = 3000;
const presenceByIo = new WeakMap();

function conversationRoom(conversationId) {
  return `messaging:conversation:${conversationId}`;
}

function createTypingPresence(io) {
  // conversationId -> firebaseUid -> socketId -> active session
  const active = new Map();

  function usersFor(conversationId, create = false) {
    let users = active.get(conversationId);
    if (!users && create) {
      users = new Map();
      active.set(conversationId, users);
    }
    return users;
  }

  function stop(socket, conversationId) {
    const users = usersFor(conversationId);
    const userSockets = users?.get(socket.data.firebaseUid);
    const session = userSockets?.get(socket.id);
    if (!session) return false;

    clearTimeout(session.timer);
    userSockets.delete(socket.id);
    if (userSockets.size > 0) return false;

    users.delete(socket.data.firebaseUid);
    if (users.size === 0) active.delete(conversationId);
    io.to(conversationRoom(conversationId)).emit('typing:stop', {
      conversationId,
      senderId: socket.data.firebaseUid,
    });
    return true;
  }

  function start(socket, conversationId) {
    const users = usersFor(conversationId, true);
    let userSockets = users.get(socket.data.firebaseUid);
    if (!userSockets) {
      userSockets = new Map();
      users.set(socket.data.firebaseUid, userSockets);
    }

    const wasInactive = userSockets.size === 0;
    const prior = userSockets.get(socket.id);
    if (prior) clearTimeout(prior.timer);
    const session = {};
    session.timer = setTimeout(() => {
      if (userSockets.get(socket.id) === session) stop(socket, conversationId);
    }, TYPING_TIMEOUT_MS);
    userSockets.set(socket.id, session);

    if (wasInactive) {
      io.to(conversationRoom(conversationId)).emit('typing:start', {
        conversationId,
        senderId: socket.data.firebaseUid,
      });
    }
  }

  function stopSocket(socket, conversationId) {
    return stop(socket, conversationId);
  }

  function stopUser(conversationId, firebaseUid) {
    const userSockets = usersFor(conversationId)?.get(firebaseUid);
    if (!userSockets) return false;
    // Snapshot because stop removes the final user entry from the parent maps.
    for (const socketId of [...userSockets.keys()]) {
      const sessionSocket = { id: socketId, data: { firebaseUid } };
      stop(sessionSocket, conversationId);
    }
    return true;
  }

  function activeUsers(conversationId) {
    return [...(usersFor(conversationId)?.keys() ?? [])];
  }

  return { activeUsers, start, stop: stopSocket, stopUser };
}

function getTypingPresence(io) {
  if (!io) return null;
  let presence = presenceByIo.get(io);
  if (!presence) {
    presence = createTypingPresence(io);
    presenceByIo.set(io, presence);
  }
  return presence;
}

function clearTypingForUser(io, conversationId, firebaseUid) {
  getTypingPresence(io)?.stopUser(conversationId, firebaseUid);
}

function attachMessagingSocket(httpServer) {
  const io = new Server(httpServer, { cors: { origin: true, credentials: true } });
  const presence = getTypingPresence(io);

  io.use(async (socket, next) => {
    const token = socket.handshake.auth?.token;
    if (typeof token !== 'string' || !token) {
      return next(new Error('Authentication token required'));
    }
    try {
      const decoded = await firebase.auth().verifyIdToken(token);
      socket.data.firebaseUid = decoded.uid;
      return next();
    } catch (_) {
      return next(new Error('Invalid authentication token'));
    }
  });

  io.on('connection', (socket) => {
    const joinedConversations = new Set();

    socket.on('conversation:join', async (payload, acknowledge) => {
      const reply = typeof acknowledge === 'function' ? acknowledge : () => {};
      const conversationId = payload?.conversationId;
      if (typeof conversationId !== 'string' || !conversationId) {
        return reply({ ok: false, error: 'conversationId is required' });
      }
      try {
        const allowed = await messagingRepository.canAccessConversation(
          socket.data.firebaseUid,
          conversationId,
        );
        if (!allowed) return reply({ ok: false, error: 'Conversation not found' });
        await socket.join(conversationRoom(conversationId));
        joinedConversations.add(conversationId);
        for (const senderId of presence.activeUsers(conversationId)) {
          socket.emit('typing:start', { conversationId, senderId });
        }
        return reply({ ok: true });
      } catch (_) {
        return reply({ ok: false, error: 'Could not join conversation' });
      }
    });

    socket.on('conversation:leave', (payload) => {
      const conversationId = payload?.conversationId;
      if (typeof conversationId !== 'string' || !conversationId) return;
      presence.stop(socket, conversationId);
      joinedConversations.delete(conversationId);
      socket.leave(conversationRoom(conversationId));
    });

    for (const event of ['typing:start', 'typing:stop']) {
      socket.on(event, async (payload, acknowledge) => {
        const reply = typeof acknowledge === 'function' ? acknowledge : () => {};
        const conversationId = payload?.conversationId;
        try {
          if (typeof conversationId !== 'string' || !conversationId ||
              !joinedConversations.has(conversationId) ||
              !await messagingRepository.canAccessConversation(
                socket.data.firebaseUid,
                conversationId,
              )) {
            return reply({ ok: false, error: 'Conversation not found' });
          }
          if (event === 'typing:start') presence.start(socket, conversationId);
          else presence.stop(socket, conversationId);
          return reply({ ok: true });
        } catch (_) {
          return reply({ ok: false, error: 'Could not update typing state' });
        }
      });
    }

    socket.on('message:send', (payload) => {
      const conversationId = payload?.conversationId;
      if (typeof conversationId === 'string') presence.stop(socket, conversationId);
      else for (const joinedId of joinedConversations) presence.stop(socket, joinedId);
    });

    socket.on('disconnect', () => {
      for (const conversationId of joinedConversations) {
        presence.stop(socket, conversationId);
      }
      joinedConversations.clear();
    });
  });

  return io;
}

function emitNewMessage(io, message) {
  io?.to(conversationRoom(message.conversationId)).emit('message:new', message);
}

function emitReadReceipt(io, receipt) {
  io?.to(conversationRoom(receipt.conversationId)).emit('message:read', receipt);
}

module.exports = {
  attachMessagingSocket,
  clearTypingForUser,
  conversationRoom,
  emitNewMessage,
  emitReadReceipt,
};
