import SwiftUI

/// 動画の下に出るコントロール一式
struct ControlPanel: View {
    let model: PlayerModel

    var body: some View {
        VStack(spacing: 16) {
            if !model.title.isEmpty {
                Text(model.title)
                    .font(.system(.headline, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .id(model.title)
            }

            Scrubber(model: model)

            if model.loopA != nil {
                RepeatStatus(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
            }

            HStack(spacing: 12) {
                LoopButton(model: model)
                Spacer(minLength: 0)
                IconButton(systemName: "gobackward.5", label: "5秒戻る") { model.skip(by: -5) }
                PlayPauseButton(model: model, size: 64)
                IconButton(systemName: "goforward.5", label: "5秒進む") { model.skip(by: 5) }
                Spacer(minLength: 0)
                MirrorButton(model: model)
            }

            SpeedSelector(model: model)
        }
        .padding(20)
        .glassCard(cornerRadius: 28)
        .disabled(model.status != .ready)
        .opacity(model.status == .ready ? 1 : 0.55)
        .animation(Theme.spring, value: model.title)
        .animation(Theme.spring, value: model.loopA != nil)
    }
}

struct PlayPauseButton: View {
    let model: PlayerModel
    var size: CGFloat = 64

    var body: some View {
        Button {
            model.togglePlay()
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.accentGradient)
                    .shadow(color: Theme.accent.opacity(0.55), radius: model.isPlaying ? 16 : 8, y: 4)
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace.downUp))
                    .offset(x: model.isPlaying ? 0 : size * 0.03)
            }
            .frame(width: size, height: size)
            .overlay {
                if model.isBuffering {
                    Circle()
                        .trim(from: 0, to: 0.3)
                        .stroke(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(-5)
                        .modifier(Spin())
                        .transition(.opacity)
                }
            }
        }
        .buttonStyle(BouncyButtonStyle(scale: 0.88))
        .animation(Theme.snappy, value: model.isPlaying)
        .animation(.easeInOut(duration: 0.2), value: model.isBuffering)
        .sensoryFeedback(.impact(weight: .light), trigger: model.isPlaying)
        .accessibilityLabel(model.isPlaying ? "一時停止" : "再生")
        .help(model.isPlaying ? "一時停止 (Space)" : "再生 (Space)")
    }
}

/// 反転ボタン。押すとアイコン自体もくるっと裏返る。
struct MirrorButton: View {
    let model: PlayerModel
    var size: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        IconButton(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                   label: model.isMirrored ? "反転なしにする (M)" : "左右反転する (M)",
                   size: size,
                   isActive: model.isMirrored) {
            model.toggleMirror()
        }
        .rotation3DEffect(.degrees(model.isMirrored && !reduceMotion ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .animation(.spring(response: 0.5, dampingFraction: 0.65), value: model.isMirrored)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.isMirrored)
    }
}

/// リピート（区間ループ）ボタン：押すたびに 開始位置 → 終了位置 → 解除。
/// ボタンは丸アイコンだけにして、状態は RepeatStatus で文字表示する。
struct LoopButton: View {
    let model: PlayerModel
    var size: CGFloat = 44

    private var stateKey: Int {
        model.isLoopEnabled ? 2 : (model.loopA != nil ? 1 : 0)
    }

    private var helpText: String {
        switch stateKey {
        case 0: return "リピートの開始位置を設定 (A)"
        case 1: return "リピートの終了位置を設定 (B)"
        default: return "リピートを解除 (X)"
        }
    }

    var body: some View {
        Button {
            model.cycleLoop()
        } label: {
            Image(systemName: "repeat")
                .font(.system(size: size * 0.38, weight: .semibold))
                .symbolEffect(.pulse, isActive: stateKey == 1)
                .frame(width: size, height: size)
                .foregroundStyle(stateKey == 2 ? Color.white : Color.primary)
                .background {
                    Circle().fill(stateKey == 2
                                  ? AnyShapeStyle(Theme.accentGradient)
                                  : AnyShapeStyle(Color.white.opacity(stateKey == 1 ? 0.18 : 0.08)))
                }
                .contentShape(Circle())
        }
        .buttonStyle(BouncyButtonStyle())
        .animation(Theme.snappy, value: stateKey)
        .sensoryFeedback(.selection, trigger: stateKey)
        .accessibilityLabel("リピート")
        .accessibilityValue(model.isLoopEnabled ? "オン" : "オフ")
        .help(helpText)
    }
}

/// リピートの状態表示（開始 0:12 ／ 終了 0:20 ／ リピートを解除）
struct RepeatStatus: View {
    let model: PlayerModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "repeat")
                .foregroundStyle(Theme.accentSoft)
            if let a = model.loopA {
                Text("開始 \(TimeFormat.string(a))")
            }
            if let b = model.loopB {
                Text("終了 \(TimeFormat.string(b))")
            } else {
                Text("終了位置を設定してください")
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 4)
            Button("リピートを解除") {
                model.clearLoop()
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.accent)
        }
        .font(.system(.footnote, design: .rounded).weight(.medium).monospacedDigit())
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.accentSoft.opacity(0.12)))
    }
}

private struct Spin: ViewModifier {
    @State private var on = false
    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(on ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { on = true }
            }
    }
}
