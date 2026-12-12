// 公式 YouTube IFrame Player API を包んだ再生モデル（アプリ版 PlayerModel.swift に相当）
// 反転は埋め込みを入れた要素に CSS の scaleX(-1) をかけるだけ。

export const SPEED_PRESETS = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2];

let apiPromise = null;

/** IFrame API を一度だけ読み込む */
function loadAPI() {
  if (apiPromise) return apiPromise;
  apiPromise = new Promise((resolve) => {
    if (window.YT && window.YT.Player) return resolve(window.YT);
    const prev = window.onYouTubeIframeAPIReady;
    window.onYouTubeIframeAPIReady = () => {
      prev?.();
      resolve(window.YT);
    };
    const tag = document.createElement("script");
    tag.src = "https://www.youtube.com/iframe_api";
    document.head.appendChild(tag);
  });
  return apiPromise;
}

export function errorMessage(code) {
  switch (code) {
    case 2: return "動画IDが正しくないみたい。";
    case 5: return "この動画はこのプレイヤーで再生できません。";
    case 100: return "動画が見つかりません（削除済み・非公開かも）。";
    case 101:
    case 150: return "投稿者がこの動画の埋め込み再生を許可していません。";
    case 152:
    case 153: return "プレイヤーの読み込みに失敗しました。もう一度試してください。";
    default: return `再生できませんでした（エラー ${code}）。`;
  }
}

export class PlayerModel extends EventTarget {
  constructor(stageEl) {
    super();
    this.stage = stageEl;
    this.player = null;
    this.ready = false;
    this.link = null;
    this.title = "";
    this.status = "idle"; // idle | loading | ready | error
    this.errorText = "";
    this.isPlaying = false;
    this.isBuffering = false;
    this.isMirrored = false;
    this.rate = 1;
    this.duration = 0;
    this.loopA = null;
    this.loopB = null;
    this._timer = null;
  }

  get isLoopEnabled() {
    return this.loopA !== null && this.loopB !== null;
  }

  get currentTime() {
    try {
      return this.player && this.ready ? this.player.getCurrentTime() || 0 : this.link?.start || 0;
    } catch {
      return 0;
    }
  }

  _emit() {
    this.dispatchEvent(new Event("change"));
  }

  async load(link) {
    this.link = link;
    this.title = "";
    this.status = "loading";
    this.errorText = "";
    this.isPlaying = false;
    this.isBuffering = false;
    this.duration = 0;
    this.loopA = this.loopB = null;
    this._emit();

    const YT = await loadAPI();
    if (this.link !== link) return; // 読み込み中に別の動画が開かれた

    if (this.player && this.ready) {
      this.player.loadVideoById({ videoId: link.id, startSeconds: link.start || 0 });
      return;
    }
    this._destroyPlayer();
    const holder = document.createElement("div");
    this.stage.replaceChildren(holder);
    this.player = new YT.Player(holder, {
      width: "100%",
      height: "100%",
      videoId: link.id,
      playerVars: {
        playsinline: 1, controls: 0, rel: 0, iv_load_policy: 3, fs: 0,
        disablekb: 1, enablejsapi: 1, start: Math.floor(link.start || 0),
        origin: location.origin,
      },
      events: {
        onReady: () => {
          this.ready = true;
          this.status = "ready";
          this._readInfo();
          this.player.setPlaybackRate(this.rate);
          this.player.playVideo();
          this.isPlaying = true;
          this._emit();
        },
        onStateChange: (e) => this._onState(e.data),
        onPlaybackRateChange: (e) => { this.rate = e.data; this._emit(); },
        onError: (e) => {
          this.status = "error";
          this.errorText = errorMessage(e.data);
          this.isPlaying = false;
          this._emit();
        },
      },
    });
    this._startTimer();
  }

  unload() {
    this._destroyPlayer();
    this.link = null;
    this.status = "idle";
    this.title = "";
    this.isPlaying = false;
    this.duration = 0;
    this.loopA = this.loopB = null;
    this._emit();
  }

  _destroyPlayer() {
    clearInterval(this._timer);
    this._timer = null;
    if (this.player) {
      try { this.player.destroy(); } catch {}
    }
    this.player = null;
    this.ready = false;
    this.stage.replaceChildren();
  }

  _readInfo() {
    try {
      const d = this.player.getDuration();
      if (d > 0) this.duration = d;
      const t = this.player.getVideoData()?.title;
      if (t) this.title = t;
    } catch {}
  }

  _onState(state) {
    // -1 未開始 / 0 終了 / 1 再生中 / 2 一時停止 / 3 バッファ中 / 5 頭出し
    if (state === 1) {
      this.isPlaying = true;
      this.isBuffering = false;
      if (this.status !== "ready") this.status = "ready";
    } else if (state === 0 || state === 2 || state === 5) {
      this.isPlaying = false;
      this.isBuffering = false;
    } else if (state === 3) {
      this.isBuffering = true;
    }
    this._readInfo();
    this._emit();
  }

  /** A-B ループの監視（0.1秒ごと） */
  _startTimer() {
    clearInterval(this._timer);
    this._timer = setInterval(() => {
      if (!this.player || !this.ready || !this.isLoopEnabled) return;
      if (this.loopB > this.loopA && this.currentTime >= this.loopB) {
        this.player.seekTo(this.loopA, true);
      }
    }, 100);
  }

  // ---- 操作 ----

  togglePlay() {
    this.isPlaying ? this.pause() : this.play();
  }

  play() {
    if (!this.ready) return;
    if (this.duration > 0 && this.currentTime >= this.duration - 0.3) this.seek(this.loopA ?? 0);
    this.player.playVideo();
    this.isPlaying = true;
    this._emit();
  }

  pause() {
    if (!this.ready) return;
    this.player.pauseVideo();
    this.isPlaying = false;
    this._emit();
  }

  skip(by) {
    this.seek(this.currentTime + by);
  }

  _clamp(t) {
    return this.duration > 0 ? Math.min(Math.max(t, 0), Math.max(this.duration - 0.05, 0)) : Math.max(t, 0);
  }

  seek(t, allowSeekAhead = true) {
    if (!this.ready) return;
    this.player.seekTo(this._clamp(t), allowSeekAhead);
    this._emit();
  }

  setRate(r) {
    const rate = Math.min(Math.max(r, 0.25), 2);
    if (Math.abs(rate - this.rate) < 0.001) return;
    this.rate = rate;
    if (this.ready) this.player.setPlaybackRate(rate);
    this._emit();
  }

  stepRate(direction) {
    const p = SPEED_PRESETS;
    let idx = p.findIndex((x) => x >= this.rate - 0.001);
    if (idx < 0) idx = p.length - 1;
    const exact = Math.abs(p[idx] - this.rate) < 0.001;
    const next = direction > 0 ? (exact ? idx + 1 : idx) : idx - 1;
    if (next >= 0 && next < p.length) this.setRate(p[next]);
  }

  toggleMirror() {
    this.isMirrored = !this.isMirrored;
    this._emit();
  }

  /** ループボタン：A をセット → B をセット（ループ開始）→ 解除 */
  cycleLoop() {
    if (this.loopA === null) this.setLoopA();
    else if (this.loopB === null) this.setLoopB();
    else this.clearLoop();
  }

  setLoopA() {
    const t = this.currentTime;
    this.loopA = t;
    if (this.loopB !== null && this.loopB <= t + 0.2) this.loopB = null;
    this._emit();
  }

  setLoopB() {
    const t = this.currentTime;
    if (this.loopA !== null && t <= this.loopA + 0.2) {
      // B が A より前なら入れ替える
      this.loopB = this.loopA;
      this.loopA = t;
    } else {
      if (this.loopA === null) this.loopA = 0;
      this.loopB = t;
    }
    this.seek(this.loopA);
    this._emit();
  }

  clearLoop() {
    this.loopA = this.loopB = null;
    this._emit();
  }
}
