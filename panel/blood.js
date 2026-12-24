"use strict";

const WIDTH = 58, HEIGHT = 115, COLUMNS = 40;
const still = matchMedia("(prefers-reduced-motion: reduce)");
const pools = new Map();
const streams = new Map();
let clock = 0;
let flowing = false;

// Small loads stay visible because the pace follows the square root.
function pace(cpu) {
  return Math.sqrt(Math.min(100, cpu) / 100);
}

function approach(value, target, rate, dt) {
  return target + (value - target) * Math.exp(-rate * dt);
}

const clots = ["#240008", "#fa2341"].map(color => {
  const image = Object.assign(document.createElement("canvas"), {width: 64, height: 64});
  const ctx = image.getContext("2d");
  const glow = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
  glow.addColorStop(0, color + "8c");
  glow.addColorStop(1, color + "00");
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, 64, 64);
  return image;
});

// Blood runs down the glass in a few uneven fingers.
function fingers(random) {
  const knots = Array.from({length: 10}, () => random() ** 2);
  return Array.from({length: COLUMNS + 1}, (_, i) => {
    const at = i / COLUMNS * 8;
    const blend = .5 - .5 * Math.cos(Math.PI * (at % 1));
    return knots[at | 0] * (1 - blend) + knots[(at | 0) + 1] * blend;
  });
}

function pool(name) {
  if (!pools.has(name)) {
    const random = seed(name.split("").reduce((n, c) => n * 31 + c.charCodeAt(0) | 0, 7));
    pools.set(name, {
      level: 0, power: 0, phase: random() * 9, target: 0, load: 0,
      stain: new Float32Array(COLUMNS + 1).fill(HEIGHT),
      cling: fingers(random),
      clots: Array.from({length: 5}, () => ({x: random(), y: random(), turn: random() * 6, size: .5 + random()})),
      cells: Array.from({length: 14}, () => ({x: random() * 2 - 1, y: random(), size: .5 + random() * 1.1}))
    });
  }
  return pools.get(name);
}

function pour(rows) {
  const names = rows.map(p => p.name);
  for (const name of pools.keys()) if (!names.includes(name)) pools.delete(name);
  for (const p of rows) {
    const vial = pool(p.name);
    const running = p.sampled && p.state === "Running";
    vial.target = running ? .04 + .9 * Math.min(1, p.used / Math.max(1, p.memory)) : 0;
    vial.load = running ? pace(p.cpu) : 0;
    if (still.matches) Object.assign(vial, {level: vial.target, power: 0});
  }
  paint();
  if (!flowing && !still.matches) {
    flowing = true;
    requestAnimationFrame(tick);
  }
}

function wave(vial, u, depth) {
  const reach = Math.min(1, vial.level * 4) * (.7 + 6.5 * vial.power);
  const t = vial.phase;
  return reach * (u * Math.sin(t) + .4 * Math.sin(2.4 * u - 1.7 * t + depth)
    + .22 * vial.power * Math.sin(6 * u + 2.9 * t + 2 * depth));
}

function surface(vial, column, depth) {
  const u = 2 * column / COLUMNS - 1;
  const rim = 4.2 * depth * Math.sqrt(1 - u * u);
  return Math.max(2, HEIGHT * (1 - vial.level) + rim + wave(vial, u, depth));
}

function step(vial, dt) {
  vial.level = approach(vial.level, vial.target, 1.3, dt);
  if (!vial.target && vial.level < .004) vial.level = 0;
  vial.power = approach(vial.power, vial.load, .9, dt);
  vial.phase += dt * (1.1 + 5.5 * vial.power);
  for (let i = 0; i <= COLUMNS; i++) {
    const drain = 2 + 14 * (1 - vial.cling[i]) ** 2;
    vial.stain[i] = Math.min(vial.stain[i] + drain * dt, surface(vial, i, -1));
  }
  for (const clot of vial.clots) clot.turn += dt * (.25 + 2.6 * vial.power) / clot.size;
  for (const cell of vial.cells) {
    cell.y -= dt * (.03 + .5 * vial.power) * cell.size;
    if (cell.y < 0) cell.y = 1;
  }
}

function outline(ctx, top, bottom) {
  ctx.beginPath();
  for (let i = 0; i <= COLUMNS; i++) ctx.lineTo(i * WIDTH / COLUMNS, top(i));
  for (let i = COLUMNS; i >= 0; i--) ctx.lineTo(i * WIDTH / COLUMNS, bottom(i));
  ctx.closePath();
}

function shade(ctx, x, y, colors) {
  const fill = ctx.createLinearGradient(0, x ? 0 : y, x, x ? 0 : HEIGHT);
  colors.forEach((color, i) => fill.addColorStop(i / (colors.length - 1), color));
  return fill;
}

function draw(canvas, vial) {
  if (!vial.level && !canvas.wet) return;
  canvas.wet = vial.level > 0;
  const ctx = canvas.getContext("2d");
  const detail = canvas.width / WIDTH;
  ctx.setTransform(detail, 0, 0, detail, 0, 0);
  ctx.clearRect(0, 0, WIDTH, HEIGHT);
  if (!vial.level) return;
  const top = HEIGHT * (1 - vial.level);
  const front = i => surface(vial, i, 1);
  const back = i => surface(vial, i, -1);

  outline(ctx, i => vial.stain[i], back);
  ctx.fillStyle = shade(ctx, WIDTH, 0, ["#6e0518d9", "#960c22a6", "#960c228c", "#5c0413d9"]);
  ctx.fill();

  outline(ctx, front, () => HEIGHT);
  ctx.save();
  ctx.clip();
  ctx.fillStyle = shade(ctx, WIDTH, 0, ["#40040f", "#9c0a20", "#c81230", "#8c081c", "#30020b"]);
  ctx.fillRect(0, 0, WIDTH, HEIGHT);
  vial.clots.forEach((clot, i) => {
    const x = WIDTH * (.5 + .42 * Math.sin(clot.turn + clot.x * 6));
    const y = top + (HEIGHT - top) * (.5 + .5 * Math.cos(clot.turn * .7 + clot.y * 6));
    const size = 15 + 13 * clot.size;
    ctx.drawImage(clots[i % 2], x - size, y - size, 2 * size, 2 * size);
  });
  ctx.fillStyle = shade(ctx, 0, top, ["#ff3a5540", "#00000000", "#1a000699"]);
  ctx.fillRect(0, 0, WIDTH, HEIGHT);
  ctx.fillStyle = "#ff706e4d";
  for (const cell of vial.cells) {
    ctx.beginPath();
    ctx.arc(WIDTH * (.5 + .44 * cell.x), top + (HEIGHT - top) * cell.y, cell.size, 0, 7);
    ctx.fill();
  }
  ctx.restore();

  outline(ctx, back, front);
  ctx.fillStyle = shade(ctx, WIDTH, 0, ["#680618", "#bd142e", "#e3263f", "#8a0a1f"]);
  ctx.fill();
  ctx.beginPath();
  for (let i = 4; i < COLUMNS * .7; i++) ctx.lineTo(i * WIDTH / COLUMNS, back(i) + 1.1);
  ctx.strokeStyle = "#ffc9c2b0";
  ctx.lineWidth = 1;
  ctx.stroke();
}

function paint() {
  for (const canvas of document.querySelectorAll("canvas[data-blood]")) {
    draw(canvas, pool(canvas.dataset.blood));
  }
  for (const stream of document.querySelectorAll("[data-stream]")) {
    stream.style.transform = `translateX(${(streams.get(stream.dataset.stream) || 0) - 96}px)`;
  }
}

function tick(now) {
  const idle = [...pools.values()].every(vial => !vial.target && !vial.level);
  if (!visible || still.matches || idle) {
    flowing = false;
    paint();
    return;
  }
  const dt = Math.min(.2, (now - clock) / 1000);
  clock = now;
  for (const vial of pools.values()) step(vial, dt);
  for (const {dataset} of document.querySelectorAll("[data-stream]")) {
    const move = dt * (5 + 90 * pace(dataset.cpu));
    streams.set(dataset.stream, ((streams.get(dataset.stream) || 0) + move) % 96);
  }
  paint();
  // Calm blood looks the same at a third of the frames and costs far less.
  const power = Math.max(...[...pools.values()].map(vial => vial.power));
  setTimeout(requestAnimationFrame, 1000 / (8 + 18 * power), tick);
}
