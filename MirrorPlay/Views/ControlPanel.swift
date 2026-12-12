import SwiftUI

/// 動画の下に出るコントロール一式
struct ControlPanel: View {
    let model: PlayerModel

    var body: some View {
        VStack(spacing: 14) {
            if !model.title.isEmpty {
                Text(model.title)
                    .font(.system(.headline, design: .rounded))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .id(model.title)
            }

            Scrubber(model: model)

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
        .padding(18)
        .glassCard(cornerRadius: 28)
        .animation(Theme.spring, value: model.title)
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
                    .fill(Theme.accent.gradient)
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

    var body: some View {
        IconButton(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                   label: model.isMirrored ? "反転を解除 (M)" : "左右反転 (M)",
                   size: size,
                   isActive: model.isMirrored) {
            model.toggleMirror()
        }
        .rotation3DEffect(.degrees(model.isMirrored ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .animation(.spring(response: 0.5, dampingFraction: 0.65), value: model.isMirrored)
        .sensoryFeedback(.impact(weight: .medium), trigger: model.isMirrored)
    }
}

/// A-B ループ：押すたびに A → B → 解除
struct LoopButton: View {
    let model: PlayerModel

    private var label: String {
        if model.isLoopEnabled { return "A-B" }
        if model.loopA != nil { return "B?" }
        return "A"
    }

    var body: some View {
        Button {
            model.cycleLoop()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "repeat")
                    .symbolEffect(.pulse, isActive: model.loopA != nil && !model.isLoopEnabled)
                Text(label)
                    .contentTransition(.numericText())
            }
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundStyle(model.isLoopEnabled ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background {
                Capsule().fill(model.isLoopEnabled
                               ? AnyShapeStyle(Color.orange.gradient)
                               : AnyShapeStyle(Color.white.opacity(model.loopA != nil ? 0.16 : 0.08)))
            }
            .contentShape(Capsule())
        }
        .buttonStyle(BouncyButtonStyle())
        .animation(Theme.snappy, value: label)
        .sensoryFeedback(.selection, trigger: label)
        .accessibilityLabel("A-Bループ")
        .accessibilityValue(model.isLoopEnabled ? "オン" : "オフ")
        .help("A-Bループ（押すたびに A地点 → B地点 → 解除）")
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
