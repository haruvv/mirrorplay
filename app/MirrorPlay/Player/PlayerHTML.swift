import Foundation

enum PlayerHTML {
    /// YouTube はアプリ内 WebView からの埋め込みに Referer を求めるので、
    /// バンドルIDベースの https オリジンを baseURL / origin として使う。
    static let origin = "https://com.haruvv.mirrorplay"
    static var baseURL: URL { URL(string: origin)! }

    static let page = """
    <!DOCTYPE html>
    <html>
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
    <meta name="referrer" content="strict-origin-when-cross-origin">
    <style>
      html, body { margin: 0; height: 100%; background: #000; overflow: hidden; -webkit-user-select: none; }
      #stage {
        position: absolute; inset: 0;
        transform: scaleX(1);
        transition: transform 0.62s cubic-bezier(0.34, 1.45, 0.5, 1);
        will-change: transform;
      }
      #stage.mirrored { transform: scaleX(-1); }
      @media (prefers-reduced-motion: reduce) {
        #stage { transition: transform 0.15s ease-in-out; }
      }
      #stage iframe { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; }
    </style>
    </head>
    <body>
    <div id="stage"><div id="player"></div></div>
    <script>
      const ORIGIN = '\(origin)';
      let player = null, ready = false, loopA = null, loopB = null;

      function post(m) {
        try { window.webkit.messageHandlers.mp.postMessage(m); } catch (e) {}
      }
      function info() {
        let title = '';
        try { title = (player.getVideoData() || {}).title || ''; } catch (e) {}
        let duration = 0;
        try { duration = player.getDuration() || 0; } catch (e) {}
        return { title, duration };
      }

      window.onYouTubeIframeAPIReady = function () { post({ type: 'apiReady' }); };

      window.mp = {
        load(id, start) {
          loopA = loopB = null;
          if (player && ready) {
            player.loadVideoById({ videoId: id, startSeconds: start || 0 });
            return;
          }
          if (player) { try { player.destroy(); } catch (e) {} player = null; }
          document.getElementById('stage').innerHTML = '<div id="player"></div>';
          ready = false;
          player = new YT.Player('player', {
            width: '100%', height: '100%', videoId: id,
            playerVars: {
              playsinline: 1, controls: 0, rel: 0, iv_load_policy: 3, fs: 0,
              disablekb: 1, enablejsapi: 1, start: Math.floor(start || 0),
              origin: ORIGIN, widget_referrer: ORIGIN
            },
            events: {
              onReady: () => { ready = true; post(Object.assign({ type: 'ready' }, info())); },
              onStateChange: (e) => { post(Object.assign({ type: 'state', state: e.data }, info())); tick(); },
              onPlaybackRateChange: (e) => post({ type: 'rate', rate: e.data }),
              onError: (e) => post({ type: 'error', code: e.data })
            }
          });
        },
        play()  { if (player && ready) player.playVideo(); },
        pause() { if (player && ready) player.pauseVideo(); },
        seek(t, ahead) { if (player && ready) { player.seekTo(t, ahead); } },
        setRate(r) { if (player && ready) player.setPlaybackRate(r); },
        mirror(on) { document.getElementById('stage').classList.toggle('mirrored', !!on); },
        setLoop(a, b) { loopA = a; loopB = b; }
      };

      function tick() {
        if (!player || !ready || !player.getCurrentTime) return;
        const t = player.getCurrentTime();
        if (loopA !== null && loopB !== null && loopB > loopA && t >= loopB) {
          player.seekTo(loopA, true);
          post({ type: 'time', t: loopA, d: player.getDuration() });
          return;
        }
        post({ type: 'time', t: t, d: player.getDuration() });
      }
      setInterval(tick, 100);

      const tag = document.createElement('script');
      tag.src = 'https://www.youtube.com/iframe_api';
      document.head.appendChild(tag);
    </script>
    </body>
    </html>
    """
}
