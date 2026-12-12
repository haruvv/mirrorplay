import SwiftUI

struct ContentView: View {
    @State private var model = PlayerModel()
    @State private var recents = RecentStore()
    @State private var urlText = ""
    @State private var showShortcuts = false
    @FocusState private var urlFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if model.videoID == nil {
                HomeView(urlText: $urlText, urlFocused: $urlFocused, recents: recents, open: open)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.97)),
                        removal: .opacity.combined(with: .scale(scale: 1.03))
                    ))
            } else {
                PlayerScreen(model: model,
                             urlText: $urlText,
                             urlFocused: $urlFocused,
                             showShortcuts: $showShortcuts,
                             open: open,
                             close: close)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: 40)).combined(with: .scale(scale: 0.96)),
                        removal: .opacity.combined(with: .offset(y: 30))
                    ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AmbientBackground(videoID: model.videoID) }
        .playerKeys(enabled: model.videoID != nil && !urlFocused && !showShortcuts) { key in
            if key == .help {
                showShortcuts = true
            } else {
                model.perform(key)
            }
        }
        .dropDestination(for: String.self) { items, _ in
            guard let link = items.lazy.compactMap(YouTubeURLParser.parse).first else { return false }
            open(link)
            return true
        }
        .onChange(of: model.title) { _, title in
            if let id = model.videoID, !title.isEmpty {
                recents.upsert(id: id, title: title)
            }
        }
        .onOpenURL { url in
            if let link = YouTubeURLParser.parse(url.absoluteString) { open(link) }
        }
        .sheet(isPresented: $showShortcuts) {
            ShortcutsHelpView()
        }
    }

    private func open(_ link: YouTubeLink) {
        urlFocused = false
        withAnimation(.motion(Theme.spring, reduce: reduceMotion)) {
            model.load(link)
        }
        recents.upsert(id: link.id, title: recents.title(for: link.id) ?? "")
    }

    private func close() {
        urlFocused = false
        withAnimation(.motion(Theme.spring, reduce: reduceMotion)) {
            model.unload()
        }
    }
}

#Preview {
    ContentView()
        .preferredColorScheme(.dark)
}
