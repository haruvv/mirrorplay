import { parseYouTube, thumbnailURL, watchURL, formatTime, formatRate } from "./youtube-link.js";
import { PlayerModel, SPEED_PRESETS } from "./player.js";

const $ = (id) => document.getElementById(id);

// ---- 履歴（localStorage） ----
const RECENT_KEY = "mirrorplay.recentVideos.v1";
const RECENT_LIMIT = 30;

const recents = {
  items: (() => {
    try { return JSON.parse(localStorage.getItem(RECENT_KEY)) || []; } catch { return []; }
  })(),
  title(id) { return this.items.find((x) => x.id === id)?.title; },
  upsert(id, title) {
    const old = this.items.find((x) => x.id === id);
    const item = { id, title: title || old?.title || "", date: Date.now() };
    this.items = [item, ...this.items.filter((x) => x.id !== id)].slice(0, RECENT_LIMIT);
    this.save();
  },
  remove(id) {
    this.items = this.items.filter((x) => x.id !== id);
    this.save();
  },
  save() {
    try { localStorage.setItem(RECENT_KEY, JSON.stringify(this.items)); } catch {}
  },
};

// ---- 状態 ----
const stage = $("stage");
const model = new PlayerModel(stage);

function open(link) {
  document.activeElement?.blur?.();
  recents.upsert(link.id, recents.title(link.id));
  const url = new URL(location.href);
  url.searchParams.set("v", link.id);
  if (link.start) url.searchParams.set("t", String(Math.floor(link.start)));
  else url.searchParams.delete("t");
  history.replaceState(null, "", url);
  showScreen("player");
  model.load(link);
}

function close() {
  model.unload();
  const url = new URL(location.href);
  url.searchParams.delete("v");
  url.searchParams.delete("t");
  history.replaceState(null, "", url);
  showScreen("home");
}

function showScreen(name) {
  $("home").hidden = name !== "home";
  $("player-screen").hidden = name !== "player";
  if (name === "home") renderRecents();
  window.scrollTo(0, 0);
}

// ---- URL 入力欄（ホームと再生画面の2つ） ----
for (const form of document.querySelectorAll("[data-url-form]")) {
  const input = form.querySelector("input");
  const go = form.querySelector(".url-go");
  const clear = form.querySelector(".url-clear");
  const paste = form.querySelector(".url-paste");
  const refresh = () => {
    const ok = !!parseYouTube(input.value);
    go.hidden = !ok;
    paste.hidden = ok || !navigator.clipboard?.readText;
    clear.hidden = input.value === "";
  };
  input.addEventListener("input", refresh);
  clear.addEventListener("click", () => { input.value = ""; refresh(); input.focus(); });
  paste.addEventListener("click", async () => {
    try {
      const s = await navigator.clipboard.readText();
      const link = parseYouTube(s);
      if (link) { input.value = ""; refresh(); open(link); }
      else { input.value = s; refresh(); }
    } catch {
      input.focus();
    }
  });
  form.addEventListener("submit", (e) => {
    e.preventDefault();
    const link = parseYouTube(input.value);
    if (!link) return;
    input.value = "";
    refresh();
    open(link);
  });
  refresh();
}

// ---- 最近の動画 ----
function renderRecents() {
  const grid = $("recent-grid");
  grid.replaceChildren();
  $("recent").hidden = recents.items.length === 0;
  for (const item of recents.items) {
    const card = document.createElement("div");
    card.className = "recent-card";
    const btn = document.createElement("button");
    btn.className = "card-btn";
    btn.setAttribute("aria-label", item.title || item.id);
    const img = document.createElement("img");
    img.src = thumbnailURL(item.id);
    img.alt = "";
    img.loading = "lazy";
    const t = document.createElement("div");
    t.className = "t";
    t.textContent = item.title || item.id;
    btn.append(img, t);
    btn.addEventListener("click", () => open({ id: item.id, start: 0 }));
    const del = document.createElement("button");
    del.className = "del";
    del.textContent = "✕";
    del.title = "履歴から削除";
    del.setAttribute("aria-label", "履歴から削除");
    del.addEventListener("click", () => { recents.remove(item.id); renderRecents(); });
    card.append(btn, del);
    grid.append(card);
  }
}

// ---- 速度セレクター ----
const speedEl = $("speed");
const speedPill = $("speed-pill");
const speedLabel = { 0.25: ".25", 0.5: ".5", 0.75: ".75", 1: "1×", 1.25: "1.25", 1.5: "1.5", 2: "2" };
const speedButtons = SPEED_PRESETS.map((r) => {
  const b = document.createElement("button");
  b.textContent = speedLabel[r];
  b.setAttribute("role", "radio");
  b.setAttribute("aria-label", formatRate(r));
  if (r === 1) b.classList.add("one");
  b.tabIndex = -1;
  speedEl.append(b);
  return b;
});
function rateFromX(clientX) {
  const rect = speedEl.getBoundingClientRect();
  const seg = (rect.width - 8) / SPEED_PRESETS.length;
  const idx = Math.floor((clientX - rect.left - 4) / Math.max(seg, 1));
  return SPEED_PRESETS[Math.min(Math.max(idx, 0), SPEED_PRESETS.length - 1)];
}
// タップでもなぞってもOK
speedEl.addEventListener("pointerdown", (e) => {
  speedEl.setPointerCapture(e.pointerId);
  model.setRate(rateFromX(e.clientX));
});
speedEl.addEventListener("pointermove", (e) => {
  if (speedEl.hasPointerCapture(e.pointerId)) model.setRate(rateFromX(e.clientX));
});

// ---- シークバー ----
const scrubber = $("scrubber");
let dragProgress = null;
let lastScrub = 0;
function progressFromX(clientX) {
  const rect = scrubber.getBoundingClientRect();
  return Math.min(Math.max((clientX - rect.left) / Math.max(rect.width, 1), 0), 1);
}
scrubber.addEventListener("pointerdown", (e) => {
  if (!model.duration) return;
  scrubber.setPointerCapture(e.pointerId);
  scrubber.classList.add("active");
  dragProgress = progressFromX(e.clientX);
  model.seek(dragProgress * model.duration, false);
});
scrubber.addEventListener("pointermove", (e) => {
  if (!scrubber.hasPointerCapture(e.pointerId)) return;
  dragProgress = progressFromX(e.clientX);
  const now = performance.now();
  if (now - lastScrub > 80) { lastScrub = now; model.seek(dragProgress * model.duration, false); }
});
const endScrub = (e) => {
  if (dragProgress === null) return;
  model.seek(progressFromX(e.clientX) * model.duration, true);
  dragProgress = null;
  scrubber.classList.remove("active");
};
scrubber.addEventListener("pointerup", endScrub);
scrubber.addEventListener("pointercancel", endScrub);
scrubber.addEventListener("keydown", (e) => {
  if (e.key === "ArrowLeft" || e.key === "ArrowRight") e.stopPropagation(); // 全体ショートカットと同じ動作なので二重にしない
});

// ---- 動画の上のジェスチャー ----
// タップ：再生/停止、左右ダブルタップ：±10秒、横ドラッグ：シーク
const layer = $("gesture-layer");
let tapTimer = null;
let lastTap = 0;
let flash = null; // { forward, seconds, timer }
let drag = null;  // { x0, t0, target, active }

layer.addEventListener("pointerdown", (e) => {
  drag = { x0: e.clientX, y0: e.clientY, t0: model.currentTime, target: null, active: false, id: e.pointerId };
});
layer.addEventListener("pointermove", (e) => {
  if (!drag || drag.id !== e.pointerId) return;
  const dx = e.clientX - drag.x0;
  if (!drag.active && Math.abs(dx) > 14 && Math.abs(dx) > Math.abs(e.clientY - drag.y0)) {
    drag.active = true;
    layer.setPointerCapture(e.pointerId);
  }
  if (!drag.active) return;
  // 横幅いっぱいのドラッグ = 最大3分ぶん
  const span = Math.min(Math.max(model.duration, 30), 180);
  const target = Math.min(Math.max(drag.t0 + (dx / Math.max(layer.clientWidth, 1)) * span, 0), model.duration);
  drag.target = target;
  const delta = target - drag.t0;
  const label = $("drag-label");
  label.hidden = false;
  label.innerHTML = `<b>${formatTime(target)}</b><small>${delta >= 0 ? "+" : "-"}${formatTime(Math.abs(delta))}</small>`;
  const now = performance.now();
  if (now - lastScrub > 80) { lastScrub = now; model.seek(target, false); }
});
layer.addEventListener("pointerup", (e) => {
  if (!drag) return;
  const d = drag;
  drag = null;
  $("drag-label").hidden = true;
  if (d.active) {
    if (d.target !== null) model.seek(d.target, true);
    return;
  }
  const now = performance.now();
  const forward = e.offsetX > layer.clientWidth / 2;
  if (now - lastTap < 300) {
    // ダブルタップ：単タップの再生/停止は取り消す
    clearTimeout(tapTimer);
    tapTimer = null;
    lastTap = now; // 3連打以上で +10 を重ねる
    doubleTapSeek(forward);
    return;
  }
  lastTap = now;
  if (flash) { doubleTapSeek(forward); return; } // 連打中はそのまま重ねる
  tapTimer = setTimeout(() => {
    tapTimer = null;
    model.togglePlay();
    showCenterIcon(model.isPlaying ? "▶" : "❚❚");
  }, 260);
});
layer.addEventListener("pointercancel", () => { drag = null; $("drag-label").hidden = true; });

function doubleTapSeek(forward) {
  model.skip(forward ? 10 : -10);
  const seconds = flash && flash.forward === forward ? flash.seconds + 10 : 10;
  clearTimeout(flash?.timer);
  const el = $("flash");
  el.className = "flash " + (forward ? "right" : "left");
  el.innerHTML = `<span class="ic">${forward ? "»" : "«"}</span><span>${seconds}秒</span>`;
  el.hidden = false;
  flash = { forward, seconds, timer: setTimeout(() => { flash = null; el.hidden = true; }, 700) };
}

function showCenterIcon(text) {
  const el = $("center-icon");
  el.hidden = true;
  void el.offsetWidth; // アニメーションを最初から
  el.textContent = text;
  el.hidden = false;
  clearTimeout(showCenterIcon.t);
  showCenterIcon.t = setTimeout(() => { el.hidden = true; }, 450);
}

// ---- ボタン ----
$("btn-back").addEventListener("click", close);
$("btn-play").addEventListener("click", () => model.togglePlay());
$("btn-back5").addEventListener("click", () => model.skip(-5));
$("btn-fwd5").addEventListener("click", () => model.skip(5));
$("btn-mirror").addEventListener("click", () => model.toggleMirror());
$("btn-loop").addEventListener("click", () => model.cycleLoop());
$("btn-help").addEventListener("click", () => $("help").showModal());

// ---- キーボードショートカット ----
const KEYS = [
  ["Space / K", "再生 / 一時停止"],
  ["←", "5秒戻る"], ["→", "5秒進む"],
  ["J", "10秒戻る"], ["L", "10秒進む"],
  ["M", "左右反転"],
  ["[ / ↓", "遅くする"], ["] / ↑", "速くする"], ["0", "等速に戻す"],
  ["A", "ループ開始点 (A)"], ["B", "ループ終了点 (B)"], ["X", "ループ解除"],
  ["?", "ショートカット一覧"],
];
$("help-table").innerHTML = KEYS.map(([k, t]) =>
  `<tr><td>${t}</td><td>${k.split(" / ").map((x) => `<kbd>${x}</kbd>`).join(" ")}</td></tr>`).join("");

document.addEventListener("keydown", (e) => {
  if ($("player-screen").hidden || $("help").open) return;
  if (e.target.closest?.("input, textarea")) return;
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  const actions = {
    " ": () => model.togglePlay(), k: () => model.togglePlay(),
    ArrowLeft: () => model.skip(-5), ArrowRight: () => model.skip(5),
    j: () => model.skip(-10), l: () => model.skip(10),
    m: () => model.toggleMirror(),
    "[": () => model.stepRate(-1), ",": () => model.stepRate(-1), ArrowDown: () => model.stepRate(-1),
    "]": () => model.stepRate(1), ".": () => model.stepRate(1), ArrowUp: () => model.stepRate(1),
    0: () => model.setRate(1),
    a: () => model.setLoopA(), b: () => model.setLoopB(), x: () => model.clearLoop(),
    "?": () => $("help").showModal(), "/": () => $("help").showModal(),
  };
  const key = e.key.length === 1 ? e.key.toLowerCase() : e.key;
  const fn = actions[key];
  if (!fn) return;
  e.preventDefault();
  fn();
});

// ---- 描画 ----
function render() {
  const s = model.status;
  stage.classList.toggle("mirrored", model.isMirrored);
  stage.classList.toggle("hidden", s !== "ready");
  $("spinner").hidden = s !== "loading";
  $("error").hidden = s !== "error";
  $("gesture-layer").hidden = s !== "ready";
  if (s === "error") {
    $("error-text").textContent = model.errorText;
    $("error-link").href = model.link ? watchURL(model.link.id) : "#";
  }

  $("title").textContent = model.title;
  document.title = model.title ? `${model.title} – MirrorPlay` : "MirrorPlay";
  if (model.link && model.title) recents.upsert(model.link.id, model.title);

  const play = $("btn-play");
  play.classList.toggle("playing", model.isPlaying);
  play.classList.toggle("buffering", model.isBuffering);
  $("play-icon").textContent = model.isPlaying ? "❚❚" : "▶";
  play.setAttribute("aria-label", model.isPlaying ? "一時停止" : "再生");

  const mirror = $("btn-mirror");
  mirror.classList.toggle("on", model.isMirrored);
  mirror.setAttribute("aria-pressed", String(model.isMirrored));
  mirror.title = model.isMirrored ? "反転を解除 (M)" : "左右反転 (M)";

  const loop = $("btn-loop");
  loop.classList.toggle("on", model.isLoopEnabled);
  loop.classList.toggle("armed", model.loopA !== null && !model.isLoopEnabled);
  $("loop-label").textContent = model.isLoopEnabled ? "A-B" : model.loopA !== null ? "B?" : "A";

  const idx = SPEED_PRESETS.findIndex((r) => Math.abs(r - model.rate) < 0.001);
  speedButtons.forEach((b, i) => {
    b.classList.toggle("sel", i === idx);
    b.setAttribute("aria-checked", String(i === idx));
  });
  speedPill.hidden = idx < 0;
  speedPill.style.transform = `translateX(${Math.max(idx, 0) * 100}%)`;

  // 背景
  const amb = $("ambient-img");
  const id = model.link?.id;
  if (id) {
    const src = thumbnailURL(id);
    if (amb.dataset.id !== id) {
      amb.classList.remove("on");
      amb.dataset.id = id;
      amb.onload = () => amb.classList.add("on");
      amb.src = src;
    }
  } else {
    amb.classList.remove("on");
    delete amb.dataset.id;
  }
  renderTime();
}

/** シークバーは毎フレーム更新 */
function renderTime() {
  const d = model.duration;
  const cur = dragProgress !== null ? dragProgress * d : model.currentTime;
  const p = d > 0 ? Math.min(Math.max(cur / d, 0), 1) : 0;
  $("progress").style.width = `${p * 100}%`;
  $("knob").style.left = `${p * 100}%`;
  $("time-cur").textContent = formatTime(cur);
  $("time-left").textContent = "-" + formatTime(Math.max(d - cur, 0));
  scrubber.setAttribute("aria-valuetext", formatTime(cur));

  const range = $("loop-range");
  if (model.loopA !== null && d > 0) {
    const b = model.loopB ?? model.loopA;
    range.hidden = false;
    range.classList.toggle("on", model.isLoopEnabled);
    range.style.left = `${(model.loopA / d) * 100}%`;
    range.style.width = `${((b - model.loopA) / d) * 100}%`;
  } else {
    range.hidden = true;
  }
}

function frame() {
  if (!$("player-screen").hidden) renderTime();
  requestAnimationFrame(frame);
}

model.addEventListener("change", render);
window.addEventListener("resize", render);

// ドラッグ＆ドロップで URL を開く
document.addEventListener("dragover", (e) => e.preventDefault());
document.addEventListener("drop", (e) => {
  e.preventDefault();
  const text = e.dataTransfer.getData("text/uri-list") || e.dataTransfer.getData("text/plain");
  const link = parseYouTube(text);
  if (link) open(link);
});

// ?v=... 付きで開かれたらそのまま再生（共有リンク用）
const initial = new URLSearchParams(location.search);
const initialLink = initial.get("v") && parseYouTube(`https://www.youtube.com/watch?${initial.toString()}`);
if (initialLink) open(initialLink);
else showScreen("home");

render();
requestAnimationFrame(frame);
