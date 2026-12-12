# MirrorPlay

YouTube の動画を **ダウンロードせずに** 左右反転・スロー再生できるアプリ（Mac / iPhone / iPad、SwiftUI 1本のコード）。
ダンスや楽器の練習向け。

## できること

- URL を貼るだけで再生（`youtu.be` / `watch?v=` / `shorts` / `t=1m30s` などに対応、ドラッグ＆ドロップもOK）
- **左右反転**（ぐにゅっと裏返るアニメーション）
- **再生速度** 0.25〜2倍（タップでもなぞってもOK）
- **A-B ループ**（押すたびに A → B → 解除）
- 動画の上：タップで再生/停止、左右ダブルタップで ±10秒、横ドラッグでシーク
- 最近見た動画の履歴、サムネイルをぼかした背景
- Mac / iPad キーボードショートカット（`?` で一覧）

| キー | 動作 |
|---|---|
| Space / K | 再生・一時停止 |
| ← / → | 5秒戻る / 進む |
| J / L | 10秒戻る / 進む |
| M | 左右反転 |
| [ ] / ↓ ↑ | 遅く / 速く |
| 0 | 等速 |
| A / B / X | ループ開始点 / 終了点 / 解除 |

## 動かし方

1. Xcode 16 以降で `MirrorPlay.xcodeproj` を開く
2. 上部の実行先で **My Mac** か iPhone / iPad シミュレータを選んで ▶︎
3. 実機に入れるときは Signing & Capabilities で自分の Team を選ぶ

動作環境：macOS 14 / iOS 17 / iPadOS 17 以降

## Web版（`web/`）

アプリと同じ機能（反転・速度・A-Bループ・ジェスチャー・履歴・ショートカット）をブラウザで使える版。ビルド不要の HTML/CSS/JS だけ。

```sh
cd web
python3 -m http.server 8765
# → http://localhost:8765 を開く
```

- `file://` で直接開くと YouTube の埋め込みが動かないので、必ず http(s) で配信する
- `?v=動画ID&t=秒` 付きの URL で開くとその動画から始まる（共有用）
- 静的ファイルなので GitHub Pages や Cloudflare Pages にそのまま置ける

## しくみ

- 公式 **YouTube IFrame Player API** を `WKWebView` で埋め込んでいるだけ（動画ファイルは保存しない）
- 反転は埋め込みプレイヤーに CSS の `scaleX(-1)` をかけている
- 速度は IFrame API の `setPlaybackRate`
- 埋め込みの際は YouTube の求める Referer として `https://com.haruvv.mirrorplay` をオリジンに使用
- 投稿者が埋め込みを禁止している動画は再生できない（その場合は「YouTubeで開く」を表示）

## ファイル構成

```
MirrorPlay/
  MirrorPlayApp.swift        アプリ入口
  Model/
    PlayerModel.swift        再生状態・操作（反転/速度/ループ/シーク）
    YouTubeLink.swift        URL 解析
    RecentStore.swift        履歴
  Player/
    PlayerHTML.swift         IFrame Player の HTML/JS
    YouTubePlayerView.swift  WKWebView ラッパー（Mac/iOS 共通）
  Views/                     画面とコンポーネント
```
