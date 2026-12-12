import SwiftUI

/// 動画再生画面。縦長・横長・iPhone 横向きでレイアウトを切り替える。
struct PlayerScreen: View {
    let model: PlayerModel
    @Binding var urlText: String
    var urlFocused: FocusState<Bool>.Binding
    @Binding var showShortcuts: Bool
    let open: (YouTubeLink) -> Void
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            let isShort = geo.size.height < 520 && geo.size.width > geo.size.height
            Group {
                if isShort {
                    landscapeCompact(geo)
                } else {
                    regular(geo)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: 通常（Mac / iPad / iPhone 縦）

    private func regular(_ geo: GeometryProxy) -> some View {
        let reserved: CGFloat = 360
        let maxVideoWidth = max(260, (geo.size.height - reserved) * 16 / 9)
        let videoWidth = min(geo.size.width - 32, maxVideoWidth, 1400)

        return VStack(spacing: 16) {
            topBar
                .frame(maxWidth: max(videoWidth, 520))

            VideoCard(model: model)
                .frame(width: videoWidth)

            ControlPanel(model: model)
                .frame(maxWidth: min(max(videoWidth, 360), 760))
        }
        .padding(.horizontal, 16)
        .padding(.top, Platform.topInset)
    }

    // MARK: iPhone 横向き：動画を最大化して右にコンパクトな操作列

    private func landscapeCompact(_ geo: GeometryProxy) -> some View {
        HStack(spacing: 16) {
            VStack(spacing: 8) {
                VideoCard(model: model, cornerRadius: 16)
                Scrubber(model: model)
            }

            VStack(spacing: 12) {
                IconButton(systemName: "chevron.down", label: "閉じる", size: 44, action: close)
                Spacer(minLength: 0)
                PlayPauseButton(model: model, size: 54)
                MirrorButton(model: model, size: 44)
                Menu {
                    ForEach(PlayerModel.speedPresets.reversed(), id: \.self) { r in
                        Button {
                            model.setRate(r)
                        } label: {
                            if abs(model.rate - r) < 0.001 {
                                Label(TimeFormat.rate(r), systemImage: "checkmark")
                            } else {
                                Text(TimeFormat.rate(r))
                            }
                        }
                    }
                } label: {
                    Text(TimeFormat.rate(model.rate))
                        .accessibilityLabel("速度 \(TimeFormat.rate(model.rate))")
                        .font(.system(.footnote, design: .rounded).weight(.bold).monospacedDigit())
                        .contentTransition(.numericText())
                        .frame(width: 56, height: 44)
                        .background(Capsule().fill(Color.white.opacity(0.1)))
                }
                LoopButton(model: model, size: 44)
                Spacer(minLength: 0)
            }
            .frame(width: 64)
            .accessibilityElement(children: .contain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            IconButton(systemName: "chevron.left", label: "ホームに戻る", size: 44, action: close)
            URLInputField(text: $urlText, focus: urlFocused, onOpen: open)
            #if os(macOS)
            IconButton(systemName: "keyboard", label: "ショートカット (?)", size: 44) { showShortcuts = true }
            #else
            if UIDevice.current.userInterfaceIdiom == .pad {
                IconButton(systemName: "keyboard", label: "ショートカット (?)", size: 44) { showShortcuts = true }
            }
            #endif
        }
    }
}

/// 背景：今の動画のサムネイルをぼかして敷く「アンビエント」効果
struct AmbientBackground: View {
    let videoID: String?

    var body: some View {
        Color.black
            .overlay {
                if let videoID {
                    AsyncImage(url: YouTubeLink(id: videoID).thumbnailURL) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                                .blur(radius: 90)
                                .saturation(1.5)
                                .opacity(0.55)
                                .transition(.opacity)
                        }
                    }
                    .id(videoID)
                    .transition(.opacity)
                } else {
                    RadialGradient(colors: [Theme.accent.opacity(0.28), .clear],
                                   center: .top, startRadius: 10, endRadius: 600)
                        .transition(.opacity)
                }
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            }
            .clipped()
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.9), value: videoID)
    }
}
