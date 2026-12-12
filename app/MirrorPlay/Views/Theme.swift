import SwiftUI

enum Theme {
    static let accent = Color(red: 1.0, green: 0.30, blue: 0.42)

    /// 画面遷移など大きめの動き
    static let spring = Animation.spring(response: 0.48, dampingFraction: 0.82)
    /// ボタンなど小さく速い動き
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.72)
}

/// 押すとプニッと縮むボタン
struct BouncyButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.86

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// 丸いアイコンボタン（ホバーでふわっと明るくなる）
struct IconButton: View {
    let systemName: String
    let label: String
    var size: CGFloat = 44
    var isActive = false
    let action: () -> Void

    @State private var hovering = false
    @State private var tapCount = 0

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .symbolEffect(.bounce, value: tapCount)
                .frame(width: size, height: size)
                .foregroundStyle(isActive ? Color.white : Color.primary)
                .background {
                    Circle().fill(isActive
                                  ? AnyShapeStyle(Theme.accent.gradient)
                                  : AnyShapeStyle(Color.white.opacity(hovering ? 0.16 : 0.08)))
                }
                .contentShape(Circle())
        }
        .buttonStyle(BouncyButtonStyle())
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .animation(Theme.snappy, value: isActive)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .help(label)
    }
}

extension View {
    /// すりガラスのカード
    func glassCard(cornerRadius: CGFloat = 24) -> some View {
        background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            }
    }
}

enum TimeFormat {
    static func string(_ seconds: Double) -> String {
        guard seconds.isFinite else { return "0:00" }
        let s = Int(max(0, seconds).rounded(.down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func rate(_ r: Double) -> String {
        if abs(r - r.rounded()) < 0.001 { return String(format: "%.0f×", r) }
        if abs(r * 10 - (r * 10).rounded()) < 0.001 { return String(format: "%.1f×", r) }
        return String(format: "%.2f×", r)
    }
}

enum Platform {
    /// Mac はタイトルバーを隠しているので信号機ボタンのぶん下げる
    #if os(macOS)
    static let topInset: CGFloat = 34
    #else
    static let topInset: CGFloat = 12
    #endif
}

extension Animation {
    /// 「視差効果を減らす」がオンのときは動きを短いフェードに置き換える
    static func motion(_ animation: Animation, reduce: Bool) -> Animation {
        reduce ? .easeInOut(duration: 0.15) : animation
    }
}
