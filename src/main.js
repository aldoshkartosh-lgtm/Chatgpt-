import * as THREE from 'three';
import { io } from 'socket.io-client';
import './style.css';

const DEFAULT_SERVER_URL = 'https://chatgpt-survival-aldoshkartosh.onrender.com';
const savedServer = localStorage.getItem('cs-server-url');
const serverUrl = new URLSearchParams(location.search).get('server') || savedServer || DEFAULT_SERVER_URL;
const socket = io(serverUrl, {
  autoConnect: true,
  reconnection: true,
  reconnectionAttempts: 8,
  reconnectionDelay: 1200,
  timeout: 9000,
  transports: ['websocket', 'polling']
});

const $ = (id) => document.getElementById(id);
const state = {
  name: 'Выживший',
  mode: 'menu',
  roomCode: '',
  connected: false,
  paused: false,
  health: 100,
  hunger: 100,
  thirst: 100,
  wood: 0,
  stone: 0,
  berries: 0,
  moveX: 0,
  moveZ: 0,
  cameraYaw: 0,
  cameraPitch: 0.24,
  lastMoveSent: 0,
  lastSurvivalTick: 0,
  lastFrame: 0,
  nearby: null,
  remotePlayers: new Map(),
  resources: [],
  campfires: [],
  inventorySave: 0
};

const quality = (() => {
  const ua = navigator.userAgent.toLowerCase();
  const premiumPhone = /vivo|v2348|poco|xiaomi|redmi/.test(ua);
  return {
    pixelRatio: Math.min(window.devicePixelRatio || 1, premiumPhone ? 1.8 : 1.5),
    shadows: premiumPhone || !/android/.test(ua),
    treeCount: premiumPhone ? 95 : 64,
    rockCount: premiumPhone ? 42 : 28
  };
})();

const renderer = new THREE.WebGLRenderer({
  canvas: $('world'),
  antialias: quality.pixelRatio > 1.2,
  powerPreference: 'high-performance',
  alpha: false
});
renderer.setPixelRatio(quality.pixelRatio);
renderer.setSize(window.innerWidth, window.innerHeight);
renderer.shadowMap.enabled = quality.shadows;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.12;

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x9db9b0);
scene.fog = new THREE.FogExp2(0x9db9b0, 0.0085);

const camera = new THREE.PerspectiveCamera(58, window.innerWidth / window.innerHeight, 0.1, 240);
camera.position.set(0, 5.5, 9);

const hemi = new THREE.HemisphereLight(0xd9f1e7, 0x3c4b32, 2.05);
scene.add(hemi);
const sun = new THREE.DirectionalLight(0xffe3b5, 3.0);
sun.position.set(-35, 55, 28);
sun.castShadow = quality.shadows;
sun.shadow.mapSize.set(1024, 1024);
sun.shadow.camera.left = -45;
sun.shadow.camera.right = 45;
sun.shadow.camera.top = 45;
sun.shadow.camera.bottom = -45;
sun.shadow.bias = -0.00025;
scene.add(sun);
scene.add(sun.target);

const mat = (color, roughness = 0.9, metalness = 0) =>
  new THREE.MeshStandardMaterial({ color, roughness, metalness });

const groundMaterial = mat(0x536e48);
const trunkMaterial = mat(0x604530);
const leafMaterials = [mat(0x315d45), mat(0x3c704e), mat(0x487d54)];
const rockMaterial = mat(0x737e7b, 0.96);
const berryMaterial = mat(0xb14f68, 0.55);
const playerMaterial = mat(0x8dbea0, 0.78);
const remoteMaterial = mat(0x78b8ff, 0.72);
const fireLightMaterial = new THREE.MeshBasicMaterial({ color: 0xffa345 });

function terrainHeight(x, z) {
  return Math.sin(x * 0.08) * 0.32 + Math.cos(z * 0.07) * 0.27 +
    Math.sin((x + z) * 0.045) * 0.46 + Math.cos((x - z) * 0.09) * 0.12;
}

function buildTerrain() {
  const geometry = new THREE.PlaneGeometry(220, 220, 64, 64);
  const pos = geometry.attributes.position;
  for (let i = 0; i < pos.count; i += 1) {
    const x = pos.getX(i);
    const z = -pos.getY(i);
    pos.setZ(i, terrainHeight(x, z));
  }
  geometry.rotateX(-Math.PI / 2);
  geometry.computeVertexNormals();
  const ground = new THREE.Mesh(geometry, groundMaterial);
  ground.receiveShadow = true;
  scene.add(ground);

  const floor = new THREE.Mesh(
    new THREE.CircleGeometry(110, 64),
    new THREE.MeshBasicMaterial({ color: 0x536e48, transparent: true, opacity: 0.01 })
  );
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = -0.08;
  scene.add(floor);
}

const random = (() => {
  let seed = 48271;
  return () => {
    seed = (seed * 16807) % 2147483647;
    return (seed - 1) / 2147483646;
  };
})();

function addTree(x, z, scale = 1) {
  const group = new THREE.Group();
  const y = terrainHeight(x, z);
  const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.18, 0.28, 2.2, 7), trunkMaterial);
  trunk.position.y = 1.08;
  trunk.castShadow = quality.shadows;
  group.add(trunk);

  for (let i = 0; i < 3; i += 1) {
    const crown = new THREE.Mesh(
      new THREE.ConeGeometry((1.2 - i * 0.18), 2.25, 7),
      leafMaterials[(Math.floor(random() * leafMaterials.length))]
    );
    crown.position.y = 2.15 + i * 0.78;
    crown.castShadow = quality.shadows;
    crown.receiveShadow = true;
    group.add(crown);
  }
  group.position.set(x, y, z);
  group.scale.setScalar(scale);
  group.rotation.y = random() * Math.PI * 2;
  scene.add(group);
  state.resources.push({ type: 'wood', mesh: group, x, z, active: true });
}

function addRock(x, z, scale = 1) {
  const group = new THREE.Group();
  const rock = new THREE.Mesh(new THREE.DodecahedronGeometry(0.8, 1), rockMaterial);
  rock.scale.set(1.15, 0.72, 0.9);
  rock.position.y = 0.48;
  rock.rotation.set(random(), random() * 2, random());
  rock.castShadow = quality.shadows;
  rock.receiveShadow = true;
  group.add(rock);
  group.position.set(x, terrainHeight(x, z), z);
  group.scale.setScalar(scale);
  scene.add(group);
  state.resources.push({ type: 'stone', mesh: group, x, z, active: true });
}

function addBush(x, z) {
  const group = new THREE.Group();
  const bushMat = mat(0x4b7548, 0.95);
  const bush = new THREE.Mesh(new THREE.IcosahedronGeometry(0.64, 1), bushMat);
  bush.position.y = 0.48;
  bush.scale.set(1.1, 0.82, 0.9);
  bush.castShadow = quality.shadows;
  group.add(bush);
  for (let i = 0; i < 5; i += 1) {
    const berry = new THREE.Mesh(new THREE.SphereGeometry(0.095, 8, 7), berryMaterial);
    berry.position.set((random() - 0.5) * 0.8, 0.55 + random() * 0.48, (random() - 0.5) * 0.8);
    group.add(berry);
  }
  group.position.set(x, terrainHeight(x, z), z);
  scene.add(group);
  state.resources.push({ type: 'berry', mesh: group, x, z, active: true });
}

function buildForest() {
  buildTerrain();
  for (let i = 0; i < quality.treeCount; i += 1) {
    const angle = random() * Math.PI * 2;
    const radius = 7 + random() * 88;
    const x = Math.cos(angle) * radius;
    const z = Math.sin(angle) * radius;
    if (Math.hypot(x, z) < 8) continue;
    addTree(x, z, 0.75 + random() * 0.6);
  }
  for (let i = 0; i < quality.rockCount; i += 1) {
    const x = (random() - 0.5) * 150;
    const z = (random() - 0.5) * 150;
    if (Math.hypot(x, z) > 6) addRock(x, z, 0.65 + random() * 0.7);
  }
  for (let i = 0; i < 20; i += 1) {
    const x = (random() - 0.5) * 110;
    const z = (random() - 0.5) * 110;
    if (Math.hypot(x, z) > 5) addBush(x, z);
  }
}

function makeNameSprite(name, color) {
  const canvas = document.createElement('canvas');
  canvas.width = 256;
  canvas.height = 72;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = 'rgba(12,24,20,.72)';
  ctx.beginPath();
  ctx.roundRect(8, 8, 240, 56, 20);
  ctx.fill();
  ctx.font = 'bold 28px system-ui, sans-serif';
  ctx.textAlign = 'center';
  ctx.fillStyle = color || '#e8fff1';
  ctx.fillText(String(name).slice(0, 16), 128, 45);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: texture, transparent: true, depthWrite: false }));
  sprite.scale.set(2.05, 0.58, 1);
  sprite.position.y = 2.75;
  return sprite;
}

function makeAvatar(name, color, local = false) {
  const group = new THREE.Group();
  const bodyMat = local ? playerMaterial : new THREE.MeshStandardMaterial({ color: color || 0x78b8ff, roughness: 0.8 });
  const body = new THREE.Mesh(new THREE.CapsuleGeometry(0.38, 0.82, 4, 8), bodyMat);
  body.position.y = 1.15;
  body.castShadow = true;
  group.add(body);

  const head = new THREE.Mesh(new THREE.SphereGeometry(0.29, 16, 12), mat(0xd2a17d, 0.83));
  head.position.y = 1.96;
  head.castShadow = true;
  group.add(head);

  const pack = new THREE.Mesh(new THREE.BoxGeometry(0.48, 0.56, 0.26), mat(0x8a6844));
  pack.position.set(0, 1.23, 0.34);
  group.add(pack);

  const leftArm = new THREE.Mesh(new THREE.CapsuleGeometry(0.105, 0.43, 3, 6), bodyMat);
  leftArm.position.set(-0.47, 1.2, 0);
  leftArm.rotation.z = -0.15;
  group.add(leftArm);
  const rightArm = leftArm.clone();
  rightArm.position.x = 0.47;
  rightArm.rotation.z = 0.15;
  group.add(rightArm);

  const legs = new THREE.Mesh(new THREE.BoxGeometry(0.44, 0.48, 0.25), mat(0x343e3b));
  legs.position.y = 0.3;
  group.add(legs);
  group.add(makeNameSprite(name, local ? '#c9f6d9' : '#d6ebff'));
  return group;
}

buildForest();
const player = makeAvatar('Выживший', '#7ed6a4', true);
scene.add(player);
player.position.set(0, terrainHeight(0, 0), 0);

function addRemotePlayer(data) {
  if (!data || !data.id || state.remotePlayers.has(data.id)) return;
  const avatar = makeAvatar(data.name || 'Игрок', data.color || '#78b8ff', false);
  avatar.position.set(Number(data.x) || 0, terrainHeight(Number(data.x) || 0, Number(data.z) || 0), Number(data.z) || 0);
  scene.add(avatar);
  state.remotePlayers.set(data.id, {
    group: avatar,
    target: new THREE.Vector3(avatar.position.x, avatar.position.y, avatar.position.z),
    rotation: Number(data.rotation) || 0
  });
  updatePlayerCount();
}

function removeRemotePlayer(id) {
  const remote = state.remotePlayers.get(id);
  if (!remote) return;
  scene.remove(remote.group);
  remote.group.traverse((obj) => {
    if (obj.geometry) obj.geometry.dispose();
    if (obj.material) {
      const materials = Array.isArray(obj.material) ? obj.material : [obj.material];
      materials.forEach((m) => m.dispose());
    }
  });
  state.remotePlayers.delete(id);
  updatePlayerCount();
}

function updatePlayerCount() {
  $('playerCount').textContent = (state.remotePlayers.size + 1) + '/4';
}

function setConnection(connected, message) {
  state.connected = connected;
  $('connectionDot').classList.toggle('online', connected);
  $('connectionText').textContent = message;
}

socket.on('connect', () => setConnection(true, 'Сервер онлайн · можно играть вместе'));
socket.on('disconnect', () => setConnection(false, 'Нет связи с сервером'));
socket.on('connect_error', () => setConnection(false, 'Сервер не отвечает · доступна одиночная игра'));
socket.on('player:joined', addRemotePlayer);
socket.on('player:left', (data) => removeRemotePlayer(data.id));
socket.on('player:moved', (data) => {
  const remote = state.remotePlayers.get(data.id);
  if (!remote) return;
  remote.target.set(data.x, terrainHeight(data.x, data.z), data.z);
  remote.rotation = data.rotation || 0;
});
socket.on('room:count', (data) => {
  $('playerCount').textContent = data.count + '/' + data.maxPlayers;
});
socket.on('world:action', (action) => {
  if (action.type === 'campfire') addCampfire(action.x, action.z, false);
  if (action.type === 'gather') {
    const target = state.resources.find((item) => item.active && Math.hypot(item.x - action.x, item.z - action.z) < 4.8);
    if (target) { target.active = false; scene.remove(target.mesh); }
    showToast(action.playerName + ' собирает ресурсы');
  }
});

function setRoomUI(code, count) {
  state.roomCode = code || '';
  $('roomStatus').textContent = code ? 'ONLINE' : 'SOLO';
  $('roomCodeLabel').textContent = code || '—';
  $('playerCount').textContent = (count || 1) + '/4';
}

function startGame(mode, roomCode = '') {
  state.mode = mode;
  state.paused = false;
  state.name = $('playerName').value.trim().slice(0, 16) || 'Выживший';
  $('lobby').classList.add('hidden');
  $('hud').classList.remove('hidden');
  $('playerLabel').textContent = state.name.toUpperCase();
  setRoomUI(roomCode, state.remotePlayers.size + 1);
  $('pausePanel').classList.add('hidden');
  showToast(mode === 'solo' ? 'Ты один в дикой чаще. Найди ресурсы.' : 'Комната ' + roomCode + ' создана!');
}

$('createRoom').addEventListener('click', () => {
  if (!socket.connected) {
    showToast('Игровой сервер пока недоступен. Сначала опубликуй его на Render.');
    return;
  }
  socket.emit('room:create', { name: $('playerName').value }, (result) => {
    if (!result?.ok) return showToast(result?.error || 'Не удалось создать комнату');
    state.remotePlayers.forEach((remote, id) => removeRemotePlayer(id));
    startGame('online', result.code);
  });
});

$('joinRoom').addEventListener('click', () => {
  const code = $('roomCode').value.trim().toUpperCase();
  if (code.length !== 6) return showToast('Введи код из 6 символов');
  if (!socket.connected) return showToast('Нет связи с игровым сервером');
  socket.emit('room:join', { code, name: $('playerName').value }, (result) => {
    if (!result?.ok) return showToast(result?.error || 'Не удалось войти');
    state.remotePlayers.forEach((remote, id) => removeRemotePlayer(id));
    (result.players || []).forEach(addRemotePlayer);
    startGame('online', result.code);
  });
});

$('soloPlay').addEventListener('click', () => {
  state.remotePlayers.forEach((remote, id) => removeRemotePlayer(id));
  if (socket.connected && state.roomCode) socket.disconnect();
  startGame('solo');
});

$('menuButton').addEventListener('click', () => {
  state.paused = true;
  $('pauseRoomText').textContent = state.roomCode ? 'Код комнаты: ' + state.roomCode : 'Одиночное выживание';
  $('pausePanel').classList.remove('hidden');
});
$('resumeButton').addEventListener('click', () => {
  state.paused = false;
  $('pausePanel').classList.add('hidden');
});
$('leaveButton').addEventListener('click', () => {
  socket.disconnect();
  state.roomCode = '';
  setRoomUI('', 1);
  state.mode = 'menu';
  state.paused = false;
  $('pausePanel').classList.add('hidden');
  $('hud').classList.add('hidden');
  $('lobby').classList.remove('hidden');
  socket.connect();
});

let toastTimer = null;
function showToast(message) {
  const toast = $('toast');
  toast.textContent = message;
  toast.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => toast.classList.remove('show'), 2600);
}

function closestResource(maxDistance = 4.2) {
  let closest = null;
  let best = maxDistance;
  for (const item of state.resources) {
    if (!item.active) continue;
    const distance = Math.hypot(item.x - player.position.x, item.z - player.position.z);
    if (distance < best) {
      best = distance;
      closest = item;
    }
  }
  return closest;
}

function gather() {
  const item = closestResource();
  if (!item) return showToast('Рядом нет ресурсов. Подойди ближе к дереву, камню или кусту.');
  item.active = false;
  scene.remove(item.mesh);
  if (item.type === 'wood') {
    state.wood += 3;
    showToast('+3 дерева');
  } else if (item.type === 'stone') {
    state.stone += 2;
    showToast('+2 камня');
  } else {
    state.berries += 2;
    showToast('+2 ягоды');
  }
  updateInventory();
  $('nearbyText').textContent = 'Ресурс собран';
  if (state.mode === 'online' && socket.connected) {
    socket.emit('world:action', {
      type: 'gather',
      x: player.position.x,
      z: player.position.z,
      playerName: state.name
    });
  }
  updateObjective();
}

function addCampfire(x, z, local = true) {
  const group = new THREE.Group();
  const base = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.62, 0.16, 8), mat(0x51483d));
  base.position.y = 0.12;
  group.add(base);
  for (let i = 0; i < 4; i += 1) {
    const log = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.09, 1.05, 6), trunkMaterial);
    log.rotation.z = Math.PI / 2;
    log.rotation.y = i * Math.PI / 2;
    log.position.y = 0.22 + i * 0.012;
    group.add(log);
  }
  const flame = new THREE.Mesh(new THREE.ConeGeometry(0.27, 0.85, 7), new THREE.MeshBasicMaterial({
    color: 0xff9a3b, transparent: true, opacity: 0.85
  }));
  flame.position.y = 0.72;
  group.add(flame);
  const glow = new THREE.PointLight(0xff9a46, 2.4, 9);
  glow.position.y = 1.15;
  group.add(glow);
  group.position.set(x, terrainHeight(x, z), z);
  scene.add(group);
  state.campfires.push({ group, flame, glow });
  if (local) {
    socket.emit('world:action', { type: 'campfire', x, z, playerName: state.name });
    showToast('Костёр готов. Здесь можно пережить ночь.');
  }
}

function craftFire() {
  if (state.wood < 5 || state.stone < 2) {
    return showToast('Нужно 5 дерева и 2 камня для костра');
  }
  state.wood -= 5;
  state.stone -= 2;
  updateInventory();
  addCampfire(player.position.x + Math.sin(state.cameraYaw) * 2.2, player.position.z - Math.cos(state.cameraYaw) * 2.2, true);
  updateObjective();
}

function eatBerry() {
  if (state.berries < 1) return showToast('Сначала собери ягоды в кустах');
  state.berries -= 1;
  state.hunger = Math.min(100, state.hunger + 24);
  state.thirst = Math.min(100, state.thirst + 6);
  updateInventory();
  updateVitals();
  showToast('Ты съел ягоды. Силы возвращаются.');
}

function updateInventory() {
  $('woodCount').textContent = state.wood;
  $('stoneCount').textContent = state.stone;
  $('berryCount').textContent = state.berries;
}

function updateObjective() {
  if (state.wood >= 5 && state.stone >= 2) $('objectiveText').textContent = 'Построй костёр — нажми ♨';
  else $('objectiveText').textContent = 'Собери 5 дерева и 2 камня';
}

function updateVitals() {
  for (const key of ['health', 'hunger', 'thirst']) {
    const value = Math.max(0, Math.round(state[key]));
    $(key + 'Bar').style.width = value + '%';
    $(key + 'Value').textContent = value;
  }
  if (state.health <= 0) {
    state.health = 35;
    state.hunger = Math.max(25, state.hunger);
    state.thirst = Math.max(25, state.thirst);
    player.position.set(0, terrainHeight(0, 0), 0);
    showToast('Ты потерял сознание и очнулся у начала леса.');
  }
}

$('gatherButton').addEventListener('click', gather);
$('fireButton').addEventListener('click', craftFire);
$('eatButton').addEventListener('click', eatBerry);

const keys = new Set();
window.addEventListener('keydown', (event) => {
  if (['KeyW', 'KeyA', 'KeyS', 'KeyD', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Space'].includes(event.code)) event.preventDefault();
  keys.add(event.code);
  if (event.code === 'KeyE') gather();
  if (event.code === 'KeyF') craftFire();
  if (event.code === 'KeyQ') eatBerry();
  if (event.code === 'Escape') $('menuButton').click();
});
window.addEventListener('keyup', (event) => keys.delete(event.code));

const joystick = $('joystick');
const stick = $('stick');
let joystickPointer = null;
joystick.addEventListener('pointerdown', (event) => {
  joystickPointer = event.pointerId;
  joystick.setPointerCapture(event.pointerId);
  updateJoystick(event);
});
joystick.addEventListener('pointermove', (event) => {
  if (event.pointerId === joystickPointer) updateJoystick(event);
});
function updateJoystick(event) {
  const rect = joystick.getBoundingClientRect();
  const centerX = rect.left + rect.width / 2;
  const centerY = rect.top + rect.height / 2;
  let dx = event.clientX - centerX;
  let dy = event.clientY - centerY;
  const max = rect.width * 0.31;
  const length = Math.hypot(dx, dy);
  if (length > max) {
    dx = dx / length * max;
    dy = dy / length * max;
  }
  state.moveX = dx / max;
  state.moveZ = dy / max;
  stick.style.transform = 'translate(' + dx + 'px,' + dy + 'px)';
}
function stopJoystick(event) {
  if (event.pointerId !== joystickPointer) return;
  joystickPointer = null;
  state.moveX = 0;
  state.moveZ = 0;
  stick.style.transform = 'translate(0,0)';
}
joystick.addEventListener('pointerup', stopJoystick);
joystick.addEventListener('pointercancel', stopJoystick);
joystick.addEventListener('lostpointercapture', stopJoystick);

let lookPointer = null;
let lastLookX = 0;
let lastLookY = 0;
renderer.domElement.addEventListener('pointerdown', (event) => {
  if (event.pointerType === 'mouse' && event.button !== 0) return;
  if (event.clientX < window.innerWidth * 0.38) return;
  lookPointer = event.pointerId;
  lastLookX = event.clientX;
  lastLookY = event.clientY;
  renderer.domElement.setPointerCapture(event.pointerId);
});
renderer.domElement.addEventListener('pointermove', (event) => {
  if (event.pointerId !== lookPointer || state.mode === 'menu') return;
  const dx = event.clientX - lastLookX;
  const dy = event.clientY - lastLookY;
  lastLookX = event.clientX;
  lastLookY = event.clientY;
  state.cameraYaw -= dx * 0.006;
  state.cameraPitch = THREE.MathUtils.clamp(state.cameraPitch + dy * 0.003, -0.05, 0.72);
});
renderer.domElement.addEventListener('pointerup', (event) => { if (event.pointerId === lookPointer) lookPointer = null; });
renderer.domElement.addEventListener('pointercancel', () => { lookPointer = null; });

function getMoveInput() {
  let x = state.moveX;
  let z = state.moveZ;
  if (keys.has('KeyA') || keys.has('ArrowLeft')) x -= 1;
  if (keys.has('KeyD') || keys.has('ArrowRight')) x += 1;
  if (keys.has('KeyW') || keys.has('ArrowUp')) z -= 1;
  if (keys.has('KeyS') || keys.has('ArrowDown')) z += 1;
  const length = Math.hypot(x, z);
  if (length > 1) { x /= length; z /= length; }
  return { x, z };
}

function updateGame(delta, elapsed) {
  if (!state.paused && state.mode !== 'menu') {
    const input = getMoveInput();
    const forwardX = Math.sin(state.cameraYaw);
    const forwardZ = -Math.cos(state.cameraYaw);
    const rightX = Math.cos(state.cameraYaw);
    const rightZ = Math.sin(state.cameraYaw);
    const worldX = rightX * input.x + forwardX * -input.z;
    const worldZ = rightZ * input.x + forwardZ * -input.z;
    const speed = 5.2;
    player.position.x = THREE.MathUtils.clamp(player.position.x + worldX * speed * delta, -102, 102);
    player.position.z = THREE.MathUtils.clamp(player.position.z + worldZ * speed * delta, -102, 102);
    player.position.y = terrainHeight(player.position.x, player.position.z);
    if (Math.hypot(input.x, input.z) > 0.08) {
      player.rotation.y = Math.atan2(worldX, worldZ);
    }

    const cameraDistance = 8.7;
    const horizontal = Math.cos(state.cameraPitch) * cameraDistance;
    const desiredCamera = new THREE.Vector3(
      player.position.x + Math.sin(state.cameraYaw) * horizontal,
      player.position.y + 4.3 + Math.sin(state.cameraPitch) * cameraDistance,
      player.position.z + Math.cos(state.cameraYaw) * horizontal
    );
    camera.position.lerp(desiredCamera, 1 - Math.pow(0.0008, delta));
    camera.lookAt(player.position.x, player.position.y + 1.25, player.position.z);

    for (const remote of state.remotePlayers.values()) {
      remote.group.position.lerp(remote.target, 1 - Math.pow(0.002, delta));
      remote.group.rotation.y = remote.rotation;
    }

    const nearby = closestResource(5);
    $('nearbyText').textContent = nearby ? ({
      wood: 'Рядом дерево · можно собрать',
      stone: 'Рядом камень · можно собрать',
      berry: 'Рядом ягоды · можно собрать'
    })[nearby.type] : 'Ищи ресурсы поблизости';

    if (state.mode === 'online' && socket.connected && elapsed - state.lastMoveSent > 65) {
      socket.volatile.emit('player:move', {
        x: player.position.x,
        z: player.position.z,
        rotation: player.rotation.y
      });
      state.lastMoveSent = elapsed;
    }
  }

  if (elapsed - state.lastSurvivalTick > 1800 && state.mode !== 'menu' && !state.paused) {
    state.hunger = Math.max(0, state.hunger - 0.45);
    state.thirst = Math.max(0, state.thirst - 0.7);
    if (state.hunger < 15 || state.thirst < 15) state.health = Math.max(0, state.health - 1.2);
    updateVitals();
    state.lastSurvivalTick = elapsed;
  }

  const daylight = 0.72 + Math.sin(elapsed * 0.000025) * 0.22;
  sun.intensity = 2.25 * daylight;
  hemi.intensity = 1.65 * daylight;
  for (const fire of state.campfires) {
    fire.flame.scale.y = 0.85 + Math.sin(elapsed * 0.009) * 0.16;
    fire.glow.intensity = 2.0 + Math.sin(elapsed * 0.013) * 0.4;
  }
}

function animate(elapsed) {
  requestAnimationFrame(animate);
  const delta = Math.min((elapsed - (state.lastFrame || elapsed)) / 1000, 0.05);
  state.lastFrame = elapsed;
  updateGame(delta, elapsed);
  renderer.render(scene, camera);
}
requestAnimationFrame(animate);

window.addEventListener('resize', () => {
  camera.aspect = window.innerWidth / window.innerHeight;
  camera.updateProjectionMatrix();
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, quality.pixelRatio));
  renderer.setSize(window.innerWidth, window.innerHeight);
  $('rotateHint').classList.toggle('hidden', window.innerWidth > window.innerHeight);
});
$('rotateHint').classList.toggle('hidden', window.innerWidth > window.innerHeight);

updateInventory();
updateVitals();
setConnection(false, 'Подключаемся к игровому серверу...');
if (savedServer) {
  const connectionLabel = $('connectionText');
  connectionLabel.title = 'Адрес сервера: ' + serverUrl;
}

document.addEventListener('visibilitychange', () => {
  if (document.hidden) {
    state.moveX = 0;
    state.moveZ = 0;
  }
});