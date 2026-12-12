import "./style.css";
import { loadYouTubeAPI, parseYouTube, PlayerState, thumbUrl, type YTPlayer } from "./youtube";

// ===== 要素 =====
const $ = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T;
const app = $("app");
const form = $<HTMLFormElement>("search");
const urlInput = $<HTMLInputElement>("url");
const shell = $("shell");
const hud = $("hud");
const toastEl = $("toast");
const playBtn = $("play");
const mirrorBtn = $("mirror");
const loopBtn = $("loop");
const loopLabel = $("loopLabel");
const speedGroup = $("speedGroup");
const speedPill = $("speedPill");
const rateInput = $<HTMLInputElement>("rate");
const rateOut = $("rateOut");
const seek = $("seek");
const seekFill = $("seekFill");
const seekThumb = $("seekThumb");
const seekBuffer = $("seekBuffer");
const seekLoop = $("seekLoop");
const seekTip = $("seekTip");
const markA = $("markA");
const markB = $("markB");
const curEl = $("cur");
const durEl = $("dur");
const helpDlg = $<HTMLDialogElement>("help");

// ===== 状態 =====
const PRESETS = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2];
const MIN_RATE = 0.25;
const MAX_RATE = 2;

let player: (YTPlayer & { getVideoLoadedFraction?: () => number }) | null = null;
let playerReady: Promise<void> | null = null;
let videoId: string | null = null;
let mirrored = false;
let rate = 1;
let loopA: number | null = null;
let loopB: number | null = null;
let playing = false;
let started = false;
let duration = 0;

// 再生位置はAPIの値（更新がまばら）を補間して、毎フレームなめらかに描く
let baseT = 0;
let baseAt = 0;
let dragging = false;
let dragT = 0;

// ===== ユーティリティ =====
const clamp = (v: number, lo: number, hi: number) => Math.min(hi, Math.max(lo, v));
const fmt = (s: number) => {
  s = Math.max(0, Math.floor(s));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, "0");
  return h ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`;
};
const fmtRate = (r: number) => (Number.isInteger(r) ? `${r}×` : `${+r.toFixed(2)}×`);

let hudTimer = 0;
function showHud(html: string) {
  hud.innerHTML = html;
  hud.classList.remove("on");
  void hud.offsetWidth; // 連打でももう一度ポップさせる
  hud.classList.add("on");
  clearTimeout(hudTimer);
  hudTimer = window.setTimeout(() => hud.classList.remove("on"), 700);
}

let toastTimer = 0;
function toast(msg: string) {
  toastEl.textContent = msg;
  toastEl.classList.add("on");
  clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => toastEl.classList.remove("on"), 1800);
}

function transition(fn: () => void) {
  const d = document as Document & { startViewTransition?: (cb: () => void) => unknown };
  if (d.startViewTransition && !matchMedia("(prefers-reduced-motion: reduce)").matches) d.startViewTransition(fn);
  else fn();
}

// ===== 最近見た動画 =====
function timeAgo(at: number): string {
  const s = (Date.now() - at) / 1000;
  if (s < 60) return "たった今";
  if (s < 3600) return `${Math.floor(s / 60)}分前`;
  if (s < 86400) return `${Math.floor(s / 3600)}時間前`;
  if (s < 86400 * 30) return `${Math.floor(s / 86400)}日前`;
  return new Date(at).toLocaleDateString("ja-JP");
}
interface Recent { id: string; title: string; at: number }
const RECENT_KEY = "mirror.recent.v1";
const loadRecent = (): Recent[] => {
  try { return JSON.parse(localStorage.getItem(RECENT_KEY) || "[]"); } catch { return []; }
};
function saveRecent(id: string, title?: string) {
  const list = loadRecent();
  const prev = list.find((r) => r.id === id);
  const next = [{ id, title: title || prev?.title || "", at: Date.now() }, ...list.filter((r) => r.id !== id)].slice(0, 12);
  localStorage.setItem(RECENT_KEY, JSON.stringify(next));
}
function renderRecent() {
  const list = loadRecent();
  const wrap = $("recentWrap");
  const ul = $("recent");
  wrap.hidden = list.length === 0;
  ul.innerHTML = "";
  list.forEach((r, i) => {
    const li = document.createElement("li");
    li.style.setProperty("--i", String(i));
    const b = document.createElement("button");
    b.className = "card";
    b.classList.add("spot");
    const thumb = document.createElement("div");
    thumb.className = "card-thumb";
    const img = document.createElement("img");
    img.src = thumbUrl(r.id);
    img.alt = "";
    img.loading = "lazy";
    img.onerror = () => img.classList.add("broken");
    const play = document.createElement("span");
    play.className = "card-play";
    play.innerHTML = `<svg viewBox="0 0 24 24"><path d="M8 5.5v13l10.5-6.5L8 5.5Z"/></svg>`;
    thumb.append(img, play);
    const t = document.createElement("div");
    t.className = "card-title";
    t.textContent = r.title || "読み込み中…";
    const when = document.createElement("span");
    when.className = "card-time";
    when.textContent = timeAgo(r.at);
    t.append(when);
    b.append(thumb, t);
    b.addEventListener("click", () => openVideo(r.id));
    li.append(b);
    ul.append(li);
  });
}
$("clearRecent").addEventListener("click", () => {
  localStorage.removeItem(RECENT_KEY);
  renderRecent();
});

// ===== 動画情報・アンビエント・状態チップ =====
const ambient = $("ambient");
const ambientImg = $<HTMLImageElement>("ambientImg");
function setAmbient(id: string) {
  ambientImg.classList.remove("on");
  const tryLoad = (q: string, next?: string) => {
    ambientImg.onload = () => {
      // maxres が無い動画は 120px のダミー画像が返るので次の画質へ
      if (ambientImg.naturalWidth < 200 && next) return tryLoad(next);
      ambientImg.classList.add("on");
    };
    ambientImg.onerror = () => next && tryLoad(next);
    ambientImg.src = `https://i.ytimg.com/vi/${id}/${q}.jpg`;
  };
  tryLoad("maxresdefault", "hqdefault");
  ($("ytLink") as HTMLAnchorElement).href = `https://www.youtube.com/watch?v=${id}`;
  $("vTitle").textContent = loadRecent().find((r) => r.id === id)?.title || "読み込み中…";
  $("vAuthor").textContent = "";
}
function setMeta(title?: string, author?: string) {
  if (title) $("vTitle").textContent = title;
  if (author != null) $("vAuthor").textContent = author;
}
let chipsKey = "";
function renderChips() {
  const items: string[] = [];
  if (mirrored) items.push("左右反転");
  if (rate !== 1) items.push(`${fmtRate(rate)} 再生`);
  if (loopA != null && loopB != null) items.push(`リピート ${fmt(loopA)}–${fmt(loopB)}`);
  const key = items.join("|");
  if (key === chipsKey) return;
  const prev = new Set(chipsKey.split("|"));
  chipsKey = key;
  const box = $("chips");
  box.innerHTML = "";
  for (const t of items) {
    const el = document.createElement("span");
    el.className = "chip";
    if (prev.has(t)) el.style.animation = "none";
    el.textContent = t;
    box.append(el);
  }
}

// カーソル追従の光
document.addEventListener("pointermove", (e) => {
  const el = (e.target as HTMLElement).closest?.(".spot") as HTMLElement | null;
  if (!el) return;
  const r = el.getBoundingClientRect();
  el.style.setProperty("--mx", `${e.clientX - r.left}px`);
  el.style.setProperty("--my", `${e.clientY - r.top}px`);
});

// ===== URL（共有用の状態） =====
function stateToQuery(): string {
  if (!videoId) return location.pathname;
  const q = new URLSearchParams({ v: videoId });
  if (mirrored) q.set("m", "1");
  if (rate !== 1) q.set("r", String(rate));
  if (loopA != null) q.set("a", loopA.toFixed(1));
  if (loopB != null) q.set("b", loopB.toFixed(1));
  return `${location.pathname}?${q}`;
}
let urlTimer = 0;
function syncUrl() {
  renderChips();
  ambient.classList.toggle("flip", mirrored);
  clearTimeout(urlTimer);
  urlTimer = window.setTimeout(() => history.replaceState({ v: videoId }, "", stateToQuery()), 300);
}

// ===== プレイヤー =====
function ensurePlayer(id: string, start?: number): Promise<void> {
  if (playerReady) return playerReady;
  playerReady = loadYouTubeAPI().then(
    (YT) =>
      new Promise<void>((resolve) => {
        player = new YT.Player("player", {
          videoId: id,
          width: "100%",
          height: "100%",
          playerVars: {
            controls: 0, // 反転時に文字が逆さにならないよう、操作は自前のUIで
            playsinline: 1,
            rel: 0,
            modestbranding: 1,
            iv_load_policy: 3,
            disablekb: 1,
            fs: 0,
            start: start ? Math.floor(start) : undefined,
            origin: location.origin,
          },
          events: {
            onReady: () => {
              shell.classList.remove("loading");
              applyRate(rate, false);
              resolve();
            },
            onStateChange: (e: { data: number }) => onState(e.data),
            onPlaybackRateChange: (e: { data: number }) => {
              rate = e.data;
              renderRate();
              resync();
            },
            onError: () => toast("この動画は外部サイトでの再生が許可されていません"),
          },
        }) as YTPlayer;
      }),
  );
  return playerReady;
}

function onState(s: number) {
  playing = s === PlayerState.PLAYING;
  shell.classList.toggle("playing", playing || s === PlayerState.BUFFERING);
  if (playing && !started) {
    started = true;
    shell.classList.remove("awaiting", "show-hint");
  }
  if (s === PlayerState.ENDED && loopA != null && loopB != null) {
    player?.seekTo(loopA, true);
    player?.playVideo();
  }
  duration = player?.getDuration() || duration;
  durEl.textContent = fmt(duration);
  const data = player?.getVideoData?.();
  const title = data?.title;
  if (title) setMeta(title, data?.author);
  if (title && videoId) {
    saveRecent(videoId, title);
    document.title = `${title}｜MirrorPlay`;
  }
  resync();
  bumpIdle();
}

function resync() {
  if (!player) return;
  baseT = player.getCurrentTime() || 0;
  baseAt = performance.now();
}

function currentTime(): number {
  if (dragging) return dragT;
  if (!playing) return baseT;
  return baseT + ((performance.now() - baseAt) / 1000) * rate;
}

async function openVideo(id: string, opts: { start?: number; push?: boolean } = {}) {
  const changed = id !== videoId;
  videoId = id;
  if (changed) {
    started = false;
    duration = 0;
    baseT = opts.start ?? 0;
    clearLoop(false);
    setAmbient(id);
    shell.classList.add("awaiting");
    shell.classList.remove("show-hint");
  }
  saveRecent(id);
  if (app.dataset.mode !== "player") {
    transition(() => {
      app.dataset.mode = "player";
    });
  }
  if (opts.push !== false) history.pushState({ v: id }, "", stateToQuery());
  urlInput.value = "";
  urlInput.blur();

  const fresh = !playerReady;
  await ensurePlayer(id, opts.start);
  if (!fresh && changed) player!.loadVideoById({ videoId: id, startSeconds: opts.start });
  else if (fresh) tryPlay();
  requestAnimationFrame(layoutPill);
}

/** 自動再生がブロックされた（主にiPhone）ときは、動画を直接タップしてもらう */
function tryPlay() {
  player?.playVideo();
  setTimeout(() => {
    if (!started) shell.classList.add("show-hint");
  }, 1200);
}

function goHome(push = true) {
  player?.pauseVideo();
  if (push) history.pushState({}, "", location.pathname);
  document.title = "MirrorPlay｜YouTubeを反転・スロー再生";
  renderRecent();
  transition(() => {
    app.dataset.mode = "home";
  });
}

// ===== 操作 =====
function togglePlay() {
  if (!player) return;
  if (!started) return tryPlay();
  if (playing) {
    player.pauseVideo();
    showHud(`<svg viewBox="0 0 24 24"><path d="M8 5v14M16 5v14" stroke-width="3"/></svg>`);
  } else {
    player.playVideo();
    showHud(`<svg viewBox="0 0 24 24"><path d="M8 5.5v13l10.5-6.5L8 5.5Z" fill="currentColor" stroke="none"/></svg>`);
  }
}

function seekTo(t: number, hudText?: string) {
  if (!player) return;
  t = clamp(t, 0, duration || player.getDuration() || 0);
  player.seekTo(t, true);
  baseT = t;
  baseAt = performance.now();
  if (hudText) showHud(hudText);
}
const seekBy = (d: number) => seekTo(currentTime() + d, `${Math.abs(d)}秒${d > 0 ? "進む" : "戻る"}`);

function setMirror(on: boolean) {
  mirrored = on;
  shell.classList.toggle("mirrored", on);
  mirrorBtn.setAttribute("aria-pressed", String(on));
  showHud(on ? "左右反転" : "反転なし");
  syncUrl();
}

function applyRate(r: number, hud = true) {
  r = clamp(Math.round(r * 100) / 100, MIN_RATE, MAX_RATE);
  resync();
  rate = r;
  player?.setPlaybackRate(r);
  renderRate();
  if (hud) showHud(fmtRate(r));
  syncUrl();
}

function renderRate() {
  speedGroup.querySelectorAll<HTMLButtonElement>("button").forEach((b) => {
    b.setAttribute("aria-checked", String(Number(b.dataset.rate) === rate));
  });
  layoutPill();
  rateInput.value = String(rate);
  rateInput.style.setProperty("--p", `${((rate - MIN_RATE) / (MAX_RATE - MIN_RATE)) * 100}%`);
  rateOut.textContent = `${rate.toFixed(2)}×`;
}

function layoutPill() {
  const active = speedGroup.querySelector<HTMLButtonElement>('button[aria-checked="true"]');
  speedGroup.classList.toggle("custom", !active);
  if (!active) return;
  speedPill.style.width = `${active.offsetWidth}px`;
  speedPill.style.transform = `translateX(${active.offsetLeft}px)`;
}

function stepRate(dir: 1 | -1) {
  // プリセットの間を行き来。プリセット外にいるときは近い方へ
  const next = dir > 0 ? PRESETS.find((p) => p > rate + 1e-6) : [...PRESETS].reverse().find((p) => p < rate - 1e-6);
  if (next != null) applyRate(next);
}

// ----- A-B リピート -----
function setA() {
  loopA = currentTime();
  if (loopB != null && loopB <= loopA) loopB = null;
  renderLoop();
  showHud(`開始 ${fmt(loopA)}`);
}
function setB() {
  const t = currentTime();
  if (loopA == null || t <= loopA) {
    loopA = loopA == null ? 0 : loopA;
    if (t <= loopA) return toast("終了位置は開始位置より後にしてください");
  }
  loopB = t;
  renderLoop();
  showHud(`終了 ${fmt(loopB)}`);
  seekTo(loopA!);
}
function clearLoop(hud = true) {
  const had = loopA != null || loopB != null;
  loopA = loopB = null;
  renderLoop();
  if (hud && had) showHud("リピートを解除");
}
function renderLoop() {
  const d = duration || 1;
  const on = loopA != null && loopB != null;
  markA.classList.toggle("on", loopA != null);
  markB.classList.toggle("on", loopB != null);
  if (loopA != null) markA.style.left = `${(loopA / d) * 100}%`;
  if (loopB != null) markB.style.left = `${(loopB / d) * 100}%`;
  seek.classList.toggle("has-loop", on);
  if (on) {
    seekLoop.style.transform = `translateX(${(loopA! / d) * 100}%) scaleX(${(loopB! - loopA!) / d})`;
  }
  loopBtn.setAttribute("aria-pressed", String(on));
  loopBtn.classList.toggle("armed", loopA != null && loopB == null);
  loopLabel.textContent = on ? `${fmt(loopA!)}–${fmt(loopB!)}` : loopA != null ? "終了を設定" : "リピート";
  syncUrl();
}
loopBtn.addEventListener("click", () => {
  if (loopA == null) setA();
  else if (loopB == null) setB();
  else clearLoop();
});

// ===== 毎フレーム描画 =====
function frame() {
  if (player && app.dataset.mode === "player") {
    // APIの値と補間値がずれたら寄せる（大きくずれたら即スナップ）
    if (playing && !dragging) {
      const actual = player.getCurrentTime();
      const predicted = currentTime();
      const diff = actual - predicted;
      if (Math.abs(diff) > 0.4) resync();
      else {
        baseT += diff * 0.08;
      }
      if (loopA != null && loopB != null && actual >= loopB) seekTo(loopA);
    }
    if (!duration) {
      duration = player.getDuration?.() || 0;
      if (duration) {
        durEl.textContent = fmt(duration);
        renderLoop();
      }
    }
    const t = currentTime();
    const p = duration ? clamp(t / duration, 0, 1) : 0;
    seekFill.style.transform = `scaleX(${p})`;
    seekThumb.style.left = `${p * 100}%`;
    seekBuffer.style.transform = `scaleX(${player.getVideoLoadedFraction?.() ?? 0})`;
    const s = fmt(t);
    if (curEl.textContent !== s) {
      curEl.textContent = s;
      seek.setAttribute("aria-valuenow", String(Math.floor(t)));
      seek.setAttribute("aria-valuemax", String(Math.floor(duration)));
      seek.setAttribute("aria-valuetext", `${s} / ${fmt(duration)}`);
    }
  }
  requestAnimationFrame(frame);
}
requestAnimationFrame(frame);

// ===== シークバー（ドラッグ） =====
function ratioAt(e: PointerEvent) {
  const r = seek.getBoundingClientRect();
  return clamp((e.clientX - r.left) / r.width, 0, 1);
}
function moveTip(e: PointerEvent) {
  const r = seek.getBoundingClientRect();
  const x = clamp(e.clientX - r.left, 24, r.width - 24);
  seekTip.style.left = `${x}px`;
  seekTip.textContent = fmt(ratioAt(e) * duration);
}
let lastDragSeek = 0;
seek.addEventListener("pointerdown", (e) => {
  if (!duration) return;
  seek.setPointerCapture(e.pointerId);
  dragging = true;
  seek.classList.add("dragging");
  dragT = ratioAt(e) * duration;
  moveTip(e);
});
seek.addEventListener("pointermove", (e) => {
  moveTip(e);
  if (!dragging) return;
  dragT = ratioAt(e) * duration;
  const now = performance.now();
  if (now - lastDragSeek > 120) {
    lastDragSeek = now;
    player?.seekTo(dragT, false);
  }
});
const endDrag = () => {
  if (!dragging) return;
  dragging = false;
  seek.classList.remove("dragging");
  seekTo(dragT);
};
seek.addEventListener("pointerup", endDrag);
seek.addEventListener("keydown", (e) => {
  const step = e.shiftKey ? 10 : 5;
  const map: Record<string, number> = { ArrowLeft: -step, ArrowDown: -step, ArrowRight: step, ArrowUp: step };
  if (e.key in map) {
    e.preventDefault();
    e.stopPropagation();
    seekBy(map[e.key]);
  } else if (e.key === "Home") {
    e.preventDefault();
    seekTo(0);
  } else if (e.key === "End") {
    e.preventDefault();
    seekTo(duration - 1);
  }
});
seek.addEventListener("pointercancel", endDrag);

// ===== 映像のタップ =====
// 1回タップ：再生/停止、ダブルタップ：左右で ±5秒
let tapTimer = 0;
let lastTap = 0;
$("tapLayer").addEventListener("pointerup", (e) => {
  const now = performance.now();
  const r = shell.getBoundingClientRect();
  const side = e.clientX - r.left < r.width / 2 ? -1 : 1;
  if (now - lastTap < 280) {
    clearTimeout(tapTimer);
    lastTap = 0;
    seekBy(side * 5);
    return;
  }
  lastTap = now;
  const coarse = e.pointerType !== "mouse";
  tapTimer = window.setTimeout(() => {
    // 全画面のタッチ操作では、まずコントロールを出す
    if (coarse && (shell.classList.contains("fs") || landscapeMQ.matches) && shell.classList.contains("idle")) bumpIdle();
    else togglePlay();
  }, 280);
});

// ===== 全画面 =====
// スマホ横向きでは自動で映像を画面いっぱいにする（CSS側で切替）
const landscapeMQ = matchMedia("(max-height: 500px) and (orientation: landscape)");
landscapeMQ.addEventListener("change", () => {
  bumpIdle();
  setTimeout(layoutPill, 60);
});
function toggleFullscreen() {
  const el = shell as HTMLElement & { webkitRequestFullscreen?: () => void };
  const d = document as Document & { webkitFullscreenElement?: Element; webkitExitFullscreen?: () => void };
  const fsEl = document.fullscreenElement || d.webkitFullscreenElement;
  if (fsEl) {
    (document.exitFullscreen?.bind(document) || d.webkitExitFullscreen?.bind(d))?.();
  } else if (shell.classList.contains("fs")) {
    shell.classList.remove("fs", "pseudo");
    document.body.style.overflow = "";
  } else if (el.requestFullscreen || el.webkitRequestFullscreen) {
    (el.requestFullscreen?.bind(el) || el.webkitRequestFullscreen?.bind(el))?.();
  } else {
    // iPhone Safari は要素の全画面に非対応なので画面いっぱいに広げる
    shell.classList.add("fs", "pseudo");
    document.body.style.overflow = "hidden";
  }
  setTimeout(layoutPill, 50);
}
const onFsChange = () => {
  const d = document as Document & { webkitFullscreenElement?: Element };
  shell.classList.toggle("fs", !!(document.fullscreenElement || d.webkitFullscreenElement));
  bumpIdle();
  setTimeout(layoutPill, 50);
};
document.addEventListener("fullscreenchange", onFsChange);
document.addEventListener("webkitfullscreenchange", onFsChange);

let idleTimer = 0;
function bumpIdle() {
  shell.classList.remove("idle");
  clearTimeout(idleTimer);
  idleTimer = window.setTimeout(() => {
    if (playing && !dragging) shell.classList.add("idle");
  }, 2600);
}
shell.addEventListener("pointermove", bumpIdle);

// ===== ボタン =====
playBtn.addEventListener("click", togglePlay);
$("back").addEventListener("click", () => seekBy(-5));
$("fwd").addEventListener("click", () => seekBy(5));
mirrorBtn.addEventListener("click", () => setMirror(!mirrored));
$("fs").addEventListener("click", toggleFullscreen);
$("mute").addEventListener("click", toggleMute);
$("brand").addEventListener("click", () => goHome());
$("helpBtn").addEventListener("click", () => helpDlg.showModal());
helpDlg.addEventListener("click", (e) => {
  if (e.target === helpDlg) helpDlg.close();
});
$("share").addEventListener("click", async () => {
  const url = location.origin + stateToQuery();
  try {
    if (navigator.share && matchMedia("(hover: none)").matches) await navigator.share({ url, title: "MirrorPlay" });
    else {
      await navigator.clipboard.writeText(url);
      toast("今の設定でリンクをコピーしました");
    }
  } catch {
    /* キャンセル */
  }
});

function toggleMute() {
  if (!player) return;
  if (player.isMuted()) player.unMute();
  else player.mute();
  // isMuted の反映は少し遅れるので、表示は先に切り替える
  const muted = !shell.classList.contains("muted");
  shell.classList.toggle("muted", muted);
  showHud(muted ? "ミュート" : "ミュート解除");
}

PRESETS.forEach((r) => {
  const b = document.createElement("button");
  b.type = "button";
  b.dataset.rate = String(r);
  b.setAttribute("role", "radio");
  b.textContent = r === 1 ? "1×" : String(r);
  b.addEventListener("click", () => applyRate(r));
  speedGroup.append(b);
});
rateInput.addEventListener("input", () => applyRate(Number(rateInput.value), false));
addEventListener("resize", () => requestAnimationFrame(layoutPill));

// ===== 入力 =====
function submitInput(text: string): boolean {
  const v = parseYouTube(text);
  if (!v) {
    form.classList.remove("shake");
    void form.offsetWidth;
    form.classList.add("shake");
    toast("YouTubeのURLではないようです");
    return false;
  }
  openVideo(v.id, { start: v.start });
  return true;
}
form.addEventListener("submit", (e) => {
  e.preventDefault();
  submitInput(urlInput.value);
});
$("paste").addEventListener("click", async () => {
  try {
    const text = await navigator.clipboard.readText();
    urlInput.value = text;
    submitInput(text);
  } catch {
    urlInput.focus();
    toast("⌘V または Ctrl+V で貼り付けてください");
  }
});
// 入力欄に貼り付けた瞬間に開く
urlInput.addEventListener("paste", (e) => {
  const text = e.clipboardData?.getData("text") ?? "";
  if (parseYouTube(text)) {
    e.preventDefault();
    urlInput.value = text;
    submitInput(text);
  }
});
// どこに貼っても、どこにドロップしても開く
document.addEventListener("paste", (e) => {
  if (e.target === urlInput) return;
  const text = e.clipboardData?.getData("text") ?? "";
  if (parseYouTube(text)) submitInput(text);
});
document.addEventListener("dragover", (e) => e.preventDefault());
document.addEventListener("drop", (e) => {
  e.preventDefault();
  const text = e.dataTransfer?.getData("text/uri-list") || e.dataTransfer?.getData("text") || "";
  if (text) submitInput(text);
});

// ===== キーボード =====
document.addEventListener("keydown", (e) => {
  if (e.metaKey || e.ctrlKey || e.altKey) return;
  const inInput = e.target instanceof HTMLInputElement && e.target.type !== "range";
  if (inInput) {
    if (e.key === "Escape") urlInput.blur();
    return;
  }
  if (helpDlg.open) return;
  if (e.key === "?") {
    e.preventDefault();
    helpDlg.showModal();
    return;
  }
  if (e.key === "/") {
    e.preventDefault();
    urlInput.focus();
    urlInput.select();
    return;
  }
  if (app.dataset.mode !== "player") return;

  const k = e.key.toLowerCase();
  const map: Record<string, () => void> = {
    " ": togglePlay,
    k: togglePlay,
    m: () => setMirror(!mirrored),
    arrowleft: () => seekBy(-5),
    arrowright: () => seekBy(5),
    j: () => seekBy(-10),
    l: () => seekBy(10),
    ",": () => seekBy(-1),
    ".": () => seekBy(1),
    arrowdown: () => stepRate(-1),
    arrowup: () => stepRate(1),
    "[": () => applyRate(rate - 0.05),
    "]": () => applyRate(rate + 0.05),
    "0": () => applyRate(1),
    a: setA,
    b: setB,
    escape: () => clearLoop(),
    u: toggleMute,
    f: toggleFullscreen,
  };
  if (/^[1-7]$/.test(k)) {
    e.preventDefault();
    applyRate(PRESETS[Number(k) - 1]);
    return;
  }
  const fn = map[k];
  if (fn) {
    e.preventDefault();
    fn();
    bumpIdle();
  }
});

// ===== 起動・履歴 =====
function fromLocation(push: boolean) {
  const q = new URLSearchParams(location.search);
  const v = q.get("v");
  const parsed = v ? parseYouTube(v) : null;
  if (!parsed) {
    if (app.dataset.mode === "player") goHome(false);
    return;
  }
  if (q.get("m") === "1") {
    mirrored = true;
    shell.classList.add("mirrored");
    mirrorBtn.setAttribute("aria-pressed", "true");
  }
  const r = Number(q.get("r"));
  if (r) {
    rate = clamp(r, MIN_RATE, MAX_RATE);
    renderRate();
  }
  const a = q.get("a");
  const b = q.get("b");
  openVideo(parsed.id, { push, start: a ? Number(a) : undefined }).then(() => {
    if (a) loopA = Number(a);
    if (b) loopB = Number(b);
    renderLoop();
  });
}
addEventListener("popstate", () => fromLocation(false));

renderRate();
renderRecent();
document.querySelectorAll(".feature").forEach((f) => f.classList.add("spot"));
fromLocation(false);
