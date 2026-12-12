// いろいろな形の YouTube URL から動画 ID と開始位置を取り出す（アプリ版 YouTubeLink.swift と同じ規則）

const ID_RE = /^[A-Za-z0-9_-]{11}$/;

export function isVideoID(s) {
  return ID_RE.test(s);
}

export function thumbnailURL(id) {
  return `https://i.ytimg.com/vi/${id}/hqdefault.jpg`;
}

export function watchURL(id) {
  return `https://www.youtube.com/watch?v=${id}`;
}

/** 文章の中に URL が混ざっていても拾う。見つからなければ null */
export function parseYouTube(raw) {
  const trimmed = (raw || "").trim();
  const whole = parseSingle(trimmed);
  if (whole) return whole;
  for (const token of trimmed.split(/\s+/)) {
    const link = parseSingle(token);
    if (link) return link;
  }
  return null;
}

function parseSingle(s) {
  if (!s) return null;
  if (isVideoID(s)) return { id: s, start: 0 };

  let url;
  try {
    url = new URL(s.includes("://") ? s : "https://" + s);
  } catch {
    return null;
  }
  const host = url.hostname.toLowerCase();
  const path = url.pathname.split("/").filter(Boolean);
  let id = null;

  if (host === "youtu.be" || host.endsWith(".youtu.be")) {
    id = path[0] || null;
  } else if (host.endsWith("youtube.com") || host.endsWith("youtube-nocookie.com")) {
    id = url.searchParams.get("v");
    if (!id && path.length >= 2 && ["shorts", "embed", "live", "v", "e"].includes(path[0])) {
      id = path[1];
    }
  }

  if (!id || !isVideoID(id)) return null;
  const t = url.searchParams.get("t") ?? url.searchParams.get("start");
  return { id, start: parseTime(t) };
}

/** "90" / "90s" / "1m30s" / "1h2m3s" に対応 */
export function parseTime(value) {
  if (!value) return 0;
  const n = Number(value);
  if (Number.isFinite(n)) return Math.max(0, n);
  let total = 0;
  let num = "";
  for (const c of value.toLowerCase()) {
    if (c >= "0" && c <= "9") {
      num += c;
    } else {
      const v = Number(num) || 0;
      num = "";
      if (c === "h") total += v * 3600;
      else if (c === "m") total += v * 60;
      else if (c === "s") total += v;
    }
  }
  if (num) total += Number(num);
  return total;
}

export function formatTime(seconds) {
  if (!Number.isFinite(seconds)) return "0:00";
  const s = Math.floor(Math.max(0, seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = String(s % 60).padStart(2, "0");
  return h > 0 ? `${h}:${String(m).padStart(2, "0")}:${sec}` : `${m}:${sec}`;
}

export function formatRate(r) {
  if (Math.abs(r - Math.round(r)) < 0.001) return `${r.toFixed(0)}×`;
  if (Math.abs(r * 10 - Math.round(r * 10)) < 0.001) return `${r.toFixed(1)}×`;
  return `${r.toFixed(2)}×`;
}
