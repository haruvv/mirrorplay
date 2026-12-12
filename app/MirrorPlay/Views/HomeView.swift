import SwiftUI

/// 動画を開く前のホーム画面
struct HomeView: View {
    @Binding var urlText: String
    var urlFocused: FocusState<Bool>.Binding
    let recents: RecentStore
    let open: (YouTubeLink) -> Void

    @State private var appeared = false

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                hero
                    .padding(.top, 70)

                URLInputField(text: $urlText, focus: urlFocused, prominent: true, onOpen: open)
                    .frame(maxWidth: 640)
                    .offset(y: appeared ? 0 : 20)
                    .opacity(appeared ? 1 : 0)

                if !recents.items.isEmpty {
                    recentSection
                        .offset(y: appeared ? 0 : 40)
                        .opacity(appeared ? 1 : 0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            withAnimation(Theme.spring.delay(0.05)) { appeared = true }
        }
    }

    private var hero: some View {
        VStack(spacing: 16) {
            FlippingLogo()
                .frame(width: 84, height: 84)
                .scaleEffect(appeared ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)

            Text("MirrorPlay")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("YouTubeの動画を左右反転・スロー再生できます。\nダンスや楽器の練習に。")
                .font(.system(.body, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("履歴")
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 260), spacing: 16)], spacing: 24) {
                ForEach(recents.items) { item in
                    RecentCard(item: item) { open(item.link) }
                        .contextMenu {
                            Button(role: .destructive) {
                                withAnimation(Theme.spring) { recents.remove(item.id) }
                            } label: {
                                Label("削除", systemImage: "trash")
                            }
                        }
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
        .frame(maxWidth: 1100)
    }
}

private struct RecentCard: View {
    let item: RecentVideo
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                AsyncImage(url: item.link.thumbnailURL, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill().transition(.opacity)
                    default:
                        Rectangle().fill(Color.white.opacity(0.06))
                    }
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(hovering ? 0.5 : 0.25), radius: hovering ? 16 : 8, y: hovering ? 10 : 4)

                Text(item.title.isEmpty ? item.id : item.title)
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scaleEffect(hovering ? 1.03 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(BouncyButtonStyle(scale: 0.95))
        .onHover { h in withAnimation(Theme.snappy) { hovering = h } }
    }
}

/// アプリのロゴ（Web版の icon.svg と同じ形）。ときどきクルッと反転する。
struct FlippingLogo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let k = geo.size.width / 512
            ZStack {
                RoundedRectangle(cornerRadius: 116 * k, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.accent, Color(red: 1.0, green: 0.541, blue: 0.361)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Theme.accent.opacity(0.45), radius: 20, y: 8)
                ZStack {
                    LogoTriangle(pointsRight: true)
                        .fill(.white)
                        .frame(width: 154 * k, height: 264 * k)
                        .offset(x: (359 - 256) * k)
                    LogoTriangle(pointsRight: false)
                        .stroke(.white, style: StrokeStyle(lineWidth: 34 * k, lineJoin: .round))
                        .opacity(0.7)
                        .frame(width: 154 * k, height: 264 * k)
                        .offset(x: (153 - 256) * k)
                }
                .phaseAnimator(reduceMotion ? [false] : [false, true]) { content, flipped in
                    content.rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                } animation: { _ in
                    .spring(response: 0.7, dampingFraction: 0.6).delay(2.2)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct LogoTriangle: Shape {
    var pointsRight: Bool

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if pointsRight {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        }
        p.closeSubpath()
        return p
    }
}
