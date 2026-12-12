import SwiftUI

/// 動画本体のカード。上にジェスチャー層を重ねる：
/// - タップ：再生/一時停止
/// - ダブルタップ（左右）：10秒戻る/進む
/// - 横ドラッグ：シーク
struct VideoCard: View {
    let model: PlayerModel
    var cornerRadius: CGFloat = 22

    var body: some View {
        ZStack {
            Color.black
            YouTubePlayerView(model: model)
                .opacity(model.status == .ready ? 1 : 0.001)

            if model.status == .loading {
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
                    .transition(.opacity)
            }

            if case .error(let message) = model.status {
                ErrorOverlay(message: message, link: model.link)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            if model.status == .ready {
                VideoGestureLayer(model: model)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
        .animation(.easeInOut(duration: 0.35), value: model.status)
    }
}

private struct ErrorOverlay: View {
    let message: String
    let link: YouTubeLink?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 34))
                .foregroundStyle(.yellow)
            Text(message)
                .multilineTextAlignment(.center)
                .font(.system(.body, design: .rounded))
            if let link {
                Link(destination: link.watchURL) {
                    Label("YouTubeで開く", systemImage: "arrow.up.right.square")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(BouncyButtonStyle())
            }
        }
        .padding(24)
        .foregroundStyle(.white)
    }
}

private struct SeekFlash: Equatable {
    var forward: Bool
    var seconds: Int
    var id = UUID()
}

private struct VideoGestureLayer: View {
    let model: PlayerModel

    @State private var flash: SeekFlash?
    @State private var centerIcon: String?
    @State private var centerIconID = UUID()
    @State private var dragStart: Double?
    @State private var dragTarget: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2, coordinateSpace: .local) { location in
                        let forward = location.x > geo.size.width / 2
                        doubleTapSeek(forward: forward)
                    }
                    .onTapGesture {
                        model.togglePlay()
                        showCenterIcon(model.isPlaying ? "play.fill" : "pause.fill")
                    }
                    .gesture(
                        DragGesture(minimumDistance: 14)
                            .onChanged { value in
                                if dragStart == nil { dragStart = model.currentTime }
                                // 横幅いっぱいのドラッグ = 最大3分ぶん
                                let span = min(max(model.duration, 30), 180)
                                let target = (dragStart ?? 0) + value.translation.width / max(geo.size.width, 1) * span
                                let clamped = min(max(target, 0), model.duration)
                                dragTarget = clamped
                                model.scrub(to: clamped)
                            }
                            .onEnded { _ in
                                if let t = dragTarget { model.seek(to: t) }
                                dragStart = nil
                                dragTarget = nil
                            }
                    )

                // ダブルタップの「±10秒」表示
                if let flash {
                    HStack {
                        if flash.forward { Spacer() }
                        VStack(spacing: 4) {
                            Image(systemName: flash.forward ? "forward.fill" : "backward.fill")
                                .font(.title2)
                            Text("\(flash.seconds)秒")
                                .font(.system(.footnote, design: .rounded).weight(.bold))
                                .contentTransition(.numericText())
                        }
                        .foregroundStyle(.white)
                        .frame(width: geo.size.width * 0.32, height: geo.size.height)
                        .background {
                            Ellipse()
                                .fill(Color.white.opacity(0.14))
                                .frame(width: geo.size.width * 0.5, height: geo.size.height * 1.4)
                                .offset(x: flash.forward ? geo.size.width * 0.12 : -geo.size.width * 0.12)
                        }
                        .clipped()
                        if !flash.forward { Spacer() }
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }

                // タップ時の中央アイコン
                if let centerIcon {
                    Image(systemName: centerIcon)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 76, height: 76)
                        .background(.black.opacity(0.35), in: Circle())
                        .id(centerIconID)
                        .transition(.asymmetric(insertion: .scale(scale: 0.6).combined(with: .opacity),
                                                removal: .scale(scale: 1.4).combined(with: .opacity)))
                        .allowsHitTesting(false)
                }

                // ドラッグ中のシーク先表示
                if let dragTarget, let dragStart {
                    let delta = dragTarget - dragStart
                    VStack(spacing: 2) {
                        Text(TimeFormat.string(dragTarget))
                            .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit())
                        Text((delta >= 0 ? "+" : "-") + TimeFormat.string(abs(delta)))
                            .font(.system(.caption, design: .rounded).weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .environment(\.colorScheme, .dark)
                    .allowsHitTesting(false)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .animation(Theme.snappy, value: flash)
            .animation(Theme.snappy, value: centerIconID)
            .animation(Theme.snappy, value: dragTarget == nil)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: flash?.id)
    }

    private func doubleTapSeek(forward: Bool) {
        // ダブルタップ（1回目の単タップで再生/停止が切り替わらないよう、count:2 が優先される）
        model.skip(by: forward ? 10 : -10)
        var next = SeekFlash(forward: forward, seconds: 10)
        if let current = flash, current.forward == forward {
            next.seconds = current.seconds + 10
        }
        flash = next
        let id = next.id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if flash?.id == id { flash = nil }
        }
    }

    private func showCenterIcon(_ name: String) {
        let id = UUID()
        centerIcon = name
        centerIconID = id
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if centerIconID == id { centerIcon = nil }
        }
    }
}
