import express from 'express';
import http from 'node:http';
import { Server } from 'socket.io';
import { randomInt } from 'node:crypto';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const app = express();
const httpServer = http.createServer(app);
const io = new Server(httpServer, {
  cors: { origin: process.env.CLIENT_ORIGIN || true, methods: ['GET', 'POST'] },
  pingInterval: 25000,
  pingTimeout: 20000,
  maxHttpBufferSize: 1e5
});

const PORT = Number(process.env.PORT || 3000);
const MAX_PLAYERS = 4;
const rooms = new Map();
const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

function makeCode() {
  let code = '';
  for (let i = 0; i < 6; i += 1) code += alphabet[randomInt(alphabet.length)];
  return code;
}

function cleanName(value) {
  return String(value || 'Выживший').replace(/[<>\\u0000-\\u001f]/g, '').trim().slice(0, 16) || 'Выживший';
}

function publicPlayers(room, exceptId = null) {
  return [...room.players.values()]
    .filter((p) => p.id !== exceptId)
    .map(({ id, name, x, z, rotation, color }) => ({ id, name, x, z, rotation, color }));
}

io.on('connection', (socket) => {
  socket.on('room:create', (payload = {}, reply = () => {}) => {
    let code = makeCode();
    while (rooms.has(code)) code = makeCode();
    const player = {
      id: socket.id,
      name: cleanName(payload.name),
      x: 0,
      z: 0,
      rotation: 0,
      color: '#7ed6a4'
    };
    const room = { code, players: new Map([[socket.id, player]]), createdAt: Date.now() };
    rooms.set(code, room);
    socket.join(code);
    socket.data.roomCode = code;
    reply({ ok: true, code, self: player, players: [], maxPlayers: MAX_PLAYERS });
    socket.emit('room:state', { code, players: [], maxPlayers: MAX_PLAYERS });
  });

  socket.on('room:join', (payload = {}, reply = () => {}) => {
    const code = String(payload.code || '').toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 6);
    const room = rooms.get(code);
    if (!room) return reply({ ok: false, error: 'Комната не найдена. Проверь код.' });
    if (room.players.size >= MAX_PLAYERS) return reply({ ok: false, error: 'Комната уже заполнена.' });
    if (socket.data.roomCode) leaveRoom(socket);
    const player = {
      id: socket.id,
      name: cleanName(payload.name),
      x: 2 + Math.random() * 2,
      z: 2 + Math.random() * 2,
      rotation: 0,
      color: '#78b8ff'
    };
    const existing = publicPlayers(room);
    room.players.set(socket.id, player);
    socket.join(code);
    socket.data.roomCode = code;
    reply({ ok: true, code, self: player, players: existing, maxPlayers: MAX_PLAYERS });
    socket.to(code).emit('player:joined', player);
    io.to(code).emit('room:count', { count: room.players.size, maxPlayers: MAX_PLAYERS });
  });

  socket.on('player:move', (state = {}) => {
    const code = socket.data.roomCode;
    const room = rooms.get(code);
    const player = room?.players.get(socket.id);
    if (!player) return;
    player.x = clampNumber(state.x, -90, 90, player.x);
    player.z = clampNumber(state.z, -90, 90, player.z);
    player.rotation = clampNumber(state.rotation, -Math.PI * 4, Math.PI * 4, player.rotation);
    socket.to(code).volatile.emit('player:moved', {
      id: player.id, x: player.x, z: player.z, rotation: player.rotation
    });
  });

  socket.on('world:action', (action = {}) => {
    const code = socket.data.roomCode;
    if (!rooms.has(code)) return;
    const safeAction = {
      type: String(action.type || '').slice(0, 20),
      x: clampNumber(action.x, -90, 90, 0),
      z: clampNumber(action.z, -90, 90, 0),
      playerName: cleanName(action.playerName)
    };
    socket.to(code).emit('world:action', safeAction);
  });

  socket.on('disconnect', () => leaveRoom(socket));
});

function clampNumber(value, min, max, fallback) {
  const number = Number(value);
  return Number.isFinite(number) ? Math.max(min, Math.min(max, number)) : fallback;
}

function leaveRoom(socket) {
  const code = socket.data.roomCode;
  if (!code) return;
  const room = rooms.get(code);
  socket.data.roomCode = null;
  socket.leave(code);
  if (!room) return;
  room.players.delete(socket.id);
  socket.to(code).emit('player:left', { id: socket.id });
  if (room.players.size === 0) rooms.delete(code);
  else io.to(code).emit('room:count', { count: room.players.size, maxPlayers: MAX_PLAYERS });
}

app.get('/health', (_req, res) => res.json({ ok: true, service: 'chatgpt-survival', rooms: rooms.size }));
app.use(express.static(path.join(__dirname, 'dist'), { maxAge: '1h', index: false }));
app.get('*', (req, res, next) => {
  if (req.path.startsWith('/socket.io/')) return next();
  res.sendFile(path.join(__dirname, 'dist', 'index.html'), (error) => {
    if (error) res.status(404).send('Game build not found. Run npm run build.');
  });
});

httpServer.listen(PORT, '0.0.0.0', () => {
  console.log('ChatGPT Survival server listening on ' + PORT);
});