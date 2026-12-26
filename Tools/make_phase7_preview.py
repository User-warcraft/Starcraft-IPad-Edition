# -*- coding: utf-8 -*-
"""Generate PHASE7_VISUAL_PREVIEW.html from real SharedCore frame snapshots."""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, 'Documentation', 'BuildReports', 'phase7_frames.json')
OUT = os.path.join(ROOT, 'Documentation', 'PHASE7_VISUAL_PREVIEW.html')

with open(DATA, 'r', encoding='utf-8') as f:
    bundle = json.load(f)

payload = json.dumps(bundle, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')

HTML = r'''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>StarCraft: iPad Edition — Phase 7 真实核心画面预览</title>
<style>
:root { --bg:#0b0f16; --panel:#121a24; --panel2:#182330; --line:#25384b; --cyan:#4fd1e8; --amber:#f0b45b; --text:#e6eef7; --muted:#8ca2b8; }
* { box-sizing:border-box; }
body { margin:0; background:var(--bg); color:var(--text); font-family:"Segoe UI","Microsoft YaHei",sans-serif; }
header { display:flex; align-items:center; gap:14px; padding:10px 18px; background:linear-gradient(90deg,#0f1b28,#101721); border-bottom:1px solid var(--line); }
header h1 { font-size:16px; margin:0; letter-spacing:1px; color:var(--cyan); }
header .tag { font-size:11px; padding:3px 8px; border:1px solid var(--line); border-radius:4px; color:var(--muted); }
header .spacer { flex:1; }
main { display:grid; grid-template-columns:1fr 286px; gap:12px; padding:12px; height:calc(100vh - 128px); }
.stage { position:relative; background:#06090d; border:1px solid var(--line); border-radius:8px; overflow:hidden; display:flex; align-items:center; justify-content:center; }
canvas#map { display:block; image-rendering:pixelated; max-width:100%; max-height:100%; cursor:crosshair; }
.stage-title { position:absolute; left:12px; top:10px; background:rgba(5,9,14,.78); border:1px solid var(--line); padding:5px 10px; border-radius:5px; font-size:12px; color:var(--cyan); }
.side { display:flex; flex-direction:column; gap:10px; overflow:auto; }
.card { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:10px; }
.card h3 { margin:0 0 8px; font-size:12px; color:var(--cyan); letter-spacing:.6px; text-transform:uppercase; }
.res { display:flex; justify-content:space-between; font-size:13px; padding:3px 0; border-bottom:1px dashed var(--line); }
.res span:first-child { color:var(--muted); }
.res b { color:var(--amber); }
.minimap-wrap { display:flex; justify-content:center; }
canvas#minimap { border:1px solid var(--line); background:#000; cursor:pointer; }
.row { font-size:11px; padding:3px 0; color:var(--text); }
.row small { color:var(--muted); }
.bar { height:5px; background:#0a0f16; border-radius:3px; overflow:hidden; margin:3px 0 6px; }
.bar > i { display:block; height:100%; background:#4ad07b; }
.cmd { display:inline-block; font-size:10px; margin:2px; padding:4px 7px; border:1px solid var(--line); border-radius:4px; background:var(--panel2); color:var(--text); }
.cmd.off { opacity:.38; }
.cmd b { color:var(--cyan); }
footer { display:flex; align-items:center; gap:10px; padding:10px 14px; background:var(--panel); border-top:1px solid var(--line); flex-wrap:wrap; }
button { background:var(--panel2); color:var(--text); border:1px solid var(--line); border-radius:5px; padding:6px 12px; font-size:12px; cursor:pointer; }
button:hover { border-color:var(--cyan); }
button.active { background:rgba(79,209,232,.18); border-color:var(--cyan); color:var(--cyan); }
.frame-btn { display:flex; flex-direction:column; align-items:flex-start; }
.frame-btn small { color:var(--muted); font-size:10px; }
label { font-size:12px; color:var(--muted); display:flex; align-items:center; gap:4px; }
input[type=range] { width:100px; }
.note { font-size:11px; color:var(--muted); }
</style>
</head>
<body>
<header>
  <h1>STARCRAFT: iPad EDITION</h1>
  <span class="tag">Phase 7 · 真实 SharedCore 帧快照回放</span>
  <span class="tag" id="source-tag"></span>
  <span class="spacer"></span>
  <span class="note" id="frame-label"></span>
</header>
<main>
  <div class="stage">
    <canvas id="map" width="960" height="720"></canvas>
    <div class="stage-title" id="stage-title"></div>
  </div>
  <div class="side">
    <div class="card">
      <h3>资源 / 状态</h3>
      <div id="resources"></div>
    </div>
    <div class="card">
      <h3>小地图</h3>
      <div class="minimap-wrap"><canvas id="minimap" width="190" height="152"></canvas></div>
    </div>
    <div class="card">
      <h3>选中单位</h3>
      <div id="selection"></div>
    </div>
    <div class="card">
      <h3>命令面板</h3>
      <div id="commands"></div>
    </div>
    <div class="card">
      <h3>任务目标 / 队列</h3>
      <div id="objectives"></div>
      <div id="queue"></div>
    </div>
  </div>
</main>
<footer>
  <button id="play">▶ 播放</button>
  <div id="frames"></div>
  <span class="spacer"></span>
  <label><input type="checkbox" id="toggle-fog" checked> 迷雾</label>
  <label><input type="checkbox" id="toggle-grid"> 网格</label>
  <label>缩放 <input type="range" id="zoom" min="70" max="180" value="100"></label>
  <span class="note" id="debug"></span>
</footer>
<script id="frames-data" type="application/json">__PAYLOAD__</script>
<script>
const BUNDLE = JSON.parse(document.getElementById('frames-data').textContent);
const FRAMES = BUNDLE.frames;
let idx = 0, playing = false, timer = null, zoom = 1.0, panX = 0, panY = 0, dragging = false, lastPt = null;
const mapCanvas = document.getElementById('map');
const ctx = mapCanvas.getContext('2d');
const mini = document.getElementById('minimap');
const mctx = mini.getContext('2d');
document.getElementById('source-tag').textContent = BUNDLE.source;

const TERRAIN = {
  plain: '#3d5638', lowGround: '#334a31', highGround: '#5c5f49',
  water: '#1a3d69', wall: '#48433f'
};
const OWNER = ['#4b93f2', '#e85d50', '#5bcf72', '#e0b84c'];

function terrainColor(t, creep) {
  let base = TERRAIN[t.terrain] || TERRAIN.plain;
  if (creep) base = '#4a2146';
  if (t.isRamp) base = '#746d52';
  return base;
}

function draw() {
  const f = FRAMES[idx], s = f.snapshot, hud = f.hud, cam = s.camera;
  document.getElementById('frame-label').textContent = f.label;
  document.getElementById('stage-title').textContent =
    'Tick ' + f.tick + ' · (' + s.mapWidth + '×' + s.mapHeight + ') · ' + f.label;
  const W = mapCanvas.width, H = mapCanvas.height;
  ctx.fillStyle = '#06090d'; ctx.fillRect(0, 0, W, H);

  const tile = cam.tileScreenSize * zoom;
  const ox = W / 2 - cam.centerX * tile + panX;
  const oy = H / 2 - cam.centerY * tile + panY;
  const sx = x => ox + x * tile, sy = y => oy + y * tile;
  const showFog = document.getElementById('toggle-fog').checked;
  const showGrid = document.getElementById('toggle-grid').checked;

  // 地形 + 迷雾
  for (const t of s.tiles) {
    const x = sx(t.x), y = sy(t.y);
    ctx.fillStyle = terrainColor(t, t.isCreep);
    ctx.fillRect(x, y, tile + 0.6, tile + 0.6);
    if (t.elevation > 0) {
      ctx.fillStyle = 'rgba(255,240,180,.09)';
      ctx.fillRect(x, y, tile, Math.max(2, tile * .12));
    }
    if (showGrid) {
      ctx.strokeStyle = 'rgba(255,255,255,.06)'; ctx.lineWidth = 1;
      ctx.strokeRect(x, y, tile, tile);
    }
    if (showFog && t.fog !== 'visible') {
      ctx.fillStyle = t.fog === 'hidden' ? 'rgba(0,0,0,.88)' : 'rgba(4,8,14,.48)';
      ctx.fillRect(x, y, tile + 0.6, tile + 0.6);
    }
  }

  // 资源节点
  for (const n of s.nodes) {
    const cx = sx(n.x + .5), cy = sy(n.y + .5), r = tile * .32;
    ctx.save();
    ctx.globalAlpha = showFog && n.fog !== 'visible' ? .45 : 1;
    ctx.beginPath();
    ctx.moveTo(cx, cy - r); ctx.lineTo(cx + r, cy);
    ctx.lineTo(cx, cy + r); ctx.lineTo(cx - r, cy); ctx.closePath();
    ctx.fillStyle = n.kind === 'mineral' ? '#45c5eb' : '#4cd45e';
    ctx.fill(); ctx.strokeStyle = '#d9f6ff'; ctx.lineWidth = 1; ctx.stroke();
    ctx.restore();
  }

  // 单位与建筑
  for (const u of s.entities) {
    const bw = u.isBuilding ? u.footprintWidth * tile - 3 : tile * .72;
    const bh = u.isBuilding ? u.footprintHeight * tile - 3 : tile * .72;
    const x = sx(u.x) + (u.isBuilding ? 1.5 : (tile - bw) / 2);
    const y = sy(u.y) + (u.isBuilding ? 1.5 : (tile - bh) / 2);
    ctx.save();
    ctx.globalAlpha = showFog && u.fog !== 'visible' ? .48 : 1;
    ctx.fillStyle = OWNER[u.ownerID % OWNER.length];
    ctx.globalAlpha *= u.isBuilding ? .82 : 1;
    ctx.fillRect(x, y, bw, bh);
    ctx.globalAlpha = showFog && u.fog !== 'visible' ? .48 : 1;
    ctx.strokeStyle = 'rgba(10,14,20,.85)'; ctx.lineWidth = 1.2;
    ctx.strokeRect(x, y, bw, bh);
    if (u.isFlying) { ctx.strokeStyle = '#dff'; ctx.setLineDash([3, 2]); ctx.strokeRect(x-2, y-2, bw+4, bh+4); ctx.setLineDash([]); }
    if (u.cloaked || u.burrowed) { ctx.strokeStyle = '#c58cff'; ctx.setLineDash([4,3]); ctx.strokeRect(x-3, y-3, bw+6, bh+6); ctx.setLineDash([]); }
    if (u.selected) { ctx.strokeStyle = '#6bf3ff'; ctx.lineWidth = 2; ctx.strokeRect(x-3, y-3, bw+6, bh+6); }
    // HP 条
    const hpR = u.maxHp > 0 ? Math.max(0, Math.min(1, u.hp / u.maxHp)) : 0;
    ctx.fillStyle = 'rgba(0,0,0,.75)'; ctx.fillRect(x, y + bh + 2, Math.max(18, bw), 3);
    ctx.fillStyle = hpR > .5 ? '#4ad07b' : hpR > .25 ? '#f0b45b' : '#e85d50';
    ctx.fillRect(x, y + bh + 2, Math.max(18, bw) * hpR, 3);
    if (u.buildProgress !== null && u.buildProgress !== undefined) {
      ctx.fillStyle = '#f0b45b'; ctx.fillRect(x, y + bh + 6, Math.max(18, bw) * u.buildProgress, 2);
    }
    ctx.restore();
  }

  // 动画
  for (const a of s.animations) {
    const p = a.progress || 0, cx = sx(a.position.x + .5), cy = sy(a.position.y + .5);
    ctx.beginPath(); ctx.arc(cx, cy, tile * (.35 + .8 * p), 0, Math.PI * 2);
    ctx.strokeStyle = a.kind === 'explosion' ? '#ff9c47' : a.kind === 'spawn' ? '#5bcf72' : '#6bf3ff';
    ctx.globalAlpha = Math.max(0, 1 - p); ctx.lineWidth = 2; ctx.stroke(); ctx.globalAlpha = 1;
  }
  // 覆盖层
  for (const o of s.overlays) {
    if (o.position) {
      ctx.beginPath(); ctx.arc(sx(o.position.x + .5), sy(o.position.y + .5), tile * .35, 0, Math.PI * 2);
      ctx.strokeStyle = o.valid ? '#6bf3ff' : '#ff5b5b'; ctx.lineWidth = 2; ctx.stroke();
    }
  }

  // 侧栏
  document.getElementById('resources').innerHTML = [
    ['矿物', hud.minerals], ['瓦斯', hud.gas],
    ['人口', hud.supplyUsed + ' / ' + hud.supplyCap],
    ['时间', hud.timeString], ['实体数', hud.debug.entityCount]
  ].map(([k, v]) => '<div class="res"><span>' + k + '</span><b>' + v + '</b></div>').join('');

  document.getElementById('selection').innerHTML = hud.selection.length
    ? hud.selection.slice(0, 4).map(c =>
        '<div class="row"><b>' + esc(c.name) + '</b> <small>HP ' + Math.round(c.hp) + '/' + Math.round(c.maxHp) +
        (c.maxShields > 0 ? ' · 盾 ' + Math.round(c.shields) : '') +
        (c.energyMax > 0 ? ' · 能量 ' + Math.round(c.energy) : '') + '</small>' +
        (c.progress !== null ? '<div class="bar"><i style="width:' + Math.round(c.progress * 100) + '%"></i></div>' : '') +
        (c.statusFlags.length ? '<small style="color:#f0b45b">' + esc(c.statusFlags.join(' · ')) + '</small>' : '') +
        '</div>').join('')
    : '<div class="row"><small>点击或框选己方单位</small></div>';

  document.getElementById('commands').innerHTML = hud.commands.slice(0, 16).map(c =>
    '<span class="cmd ' + (c.enabled ? '' : 'off') + '">' + esc(c.label) +
    (c.minerals ? ' <b>' + c.minerals + 'M</b>' : '') + '</span>').join('');

  document.getElementById('objectives').innerHTML = hud.objectives.map(o =>
    '<div class="row">' + (o.status === 'completed' ? '✓ ' : '• ') + esc(o.title || o.id) +
    ' <small>(' + esc(o.status) + ' · ' + o.progress + ')</small></div>').join('') +
    hud.alerts.map(a => '<div class="row" style="color:#e85d50">⚠ ' + esc(a) + '</div>').join('') +
    hud.messages.slice(-2).map(m => '<div class="row" style="color:#f0b45b">' + esc(m) + '</div>').join('');

  document.getElementById('queue').innerHTML = hud.queue.length
    ? '<div class="row" style="margin-top:6px"><small>生产队列：</small>' +
      hud.queue.map(q => esc(q.label) + ' ' + Math.round(q.progress * 100) + '%').join(' · ') + '</div>'
    : '';

  document.getElementById('debug').textContent =
    'FPS(模拟) 30Hz · 可见格 ' + hud.debug.visibleEntityCount + ' · 迷雾 ' + (hud.debug.fogEnabled ? '开' : '关');
  drawMinimap(f);
}

function drawMinimap(f) {
  const m = f.snapshot.minimap, w = mini.width, h = mini.height;
  const cw = w / Math.max(1, m.width), ch = h / Math.max(1, m.height);
  mctx.fillStyle = '#000'; mctx.fillRect(0, 0, w, h);
  for (let y = 0; y < m.height; y++) for (let x = 0; x < m.width; x++) {
    const i = y * m.width + x;
    const fog = m.fog[i];
    if (showFogGlobal() && fog === 'hidden') continue;
    mctx.fillStyle = showFogGlobal() && fog === 'explored' ? '#1c2430' : (TERRAIN[m.terrain[i]] || '#3d5638');
    mctx.fillRect(x * cw, y * ch, cw + .5, ch + .5);
  }
  for (const b of m.blips) {
    mctx.fillStyle = b.kind === 'mineral' ? '#45c5eb' : b.kind === 'gas' ? '#4cd45e'
      : (b.ownerID === f.snapshot.viewerPlayerID ? '#4b93f2' : '#e85d50');
    mctx.fillRect(b.x * cw, b.y * ch, Math.max(2, cw), Math.max(2, ch));
  }
  const vp = m.viewport;
  mctx.strokeStyle = '#fff'; mctx.lineWidth = 1;
  mctx.strokeRect(vp.minX * cw, vp.minY * ch, vp.width * cw, vp.height * ch);
}
function showFogGlobal() { return document.getElementById('toggle-fog').checked; }
function esc(s) { return String(s).replace(/[&<>]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;'}[c])); }

function select(i) {
  idx = (i + FRAMES.length) % FRAMES.length;
  panX = 0; panY = 0;
  document.querySelectorAll('.frame-btn').forEach((b, j) => b.classList.toggle('active', j === idx));
  draw();
}
const bar = document.getElementById('frames');
FRAMES.forEach((f, i) => {
  const b = document.createElement('button');
  b.className = 'frame-btn';
  b.innerHTML = '#' + (i + 1) + '<small>' + esc(f.label.slice(0, 12)) + '</small>';
  b.onclick = () => { stop(); select(i); };
  bar.appendChild(b);
});
function stop() { playing = false; clearInterval(timer); timer = null; document.getElementById('play').textContent = '▶ 播放'; }
document.getElementById('play').onclick = () => {
  if (playing) { stop(); return; }
  playing = true; document.getElementById('play').textContent = '❚❚ 暂停';
  timer = setInterval(() => select(idx + 1), 1600);
};
document.getElementById('toggle-fog').onchange = draw;
document.getElementById('toggle-grid').onchange = draw;
document.getElementById('zoom').oninput = e => { zoom = Number(e.target.value) / 100; draw(); };
mapCanvas.addEventListener('mousedown', e => { dragging = true; lastPt = {x:e.clientX, y:e.clientY}; });
window.addEventListener('mouseup', () => { dragging = false; });
window.addEventListener('mousemove', e => {
  if (!dragging || !lastPt) return;
  panX += e.clientX - lastPt.x; panY += e.clientY - lastPt.y;
  lastPt = {x:e.clientX, y:e.clientY}; draw();
});
mini.addEventListener('click', e => {
  const r = mini.getBoundingClientRect(), m = FRAMES[idx].snapshot.minimap;
  const gx = (e.clientX - r.left) / r.width * m.width;
  const gy = (e.clientY - r.top) / r.height * m.height;
  panX = (FRAMES[idx].snapshot.camera.centerX - gx) * FRAMES[idx].snapshot.camera.tileScreenSize * zoom;
  panY = (FRAMES[idx].snapshot.camera.centerY - gy) * FRAMES[idx].snapshot.camera.tileScreenSize * zoom;
  draw();
});
select(0);
</script>
</body>
</html>
'''

HTML = HTML.replace('__PAYLOAD__', payload)
with open(OUT, 'w', encoding='utf-8') as f:
    f.write(HTML)
print('Wrote', OUT, len(HTML), 'bytes,', len(bundle['frames']), 'frames')
