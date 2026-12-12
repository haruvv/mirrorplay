import SwiftUI
#if os(macOS)
import AppKit
#endif

/// キーボードショートカット（Mac / iPad のハードウェアキーボード）
enum PlayerKey: CaseIterable {
    case togglePlay, back5, forward5, back10, forward10, mirror, slower, faster, resetSpeed, loopA, loopB, clearLoop, help

    var keysLabel: String {
        switch self {
        case .togglePlay: return "Space / K"
        case .back5: return "←"
        case .forward5: return "→"
        case .back10: return "J"
        case .forward10: return "L"
        case .mirror: return "M"
        case .slower: return "[  /  ↓"
        case .faster: return "]  /  ↑"
        case .resetSpeed: return "0"
        case .loopA: return "A"
        case .loopB: return "B"
        case .clearLoop: return "X"
        case .help: return "?"
        }
    }

    var title: String {
        switch self {
        case .togglePlay: return "再生 / 一時停止"
        case .back5: return "5秒戻る"
        case .forward5: return "5秒進む"
        case .back10: return "10秒戻る"
        case .forward10: return "10秒進む"
        case .mirror: return "左右反転"
        case .slower: return "遅くする"
        case .faster: return "速くする"
        case .resetSpeed: return "通常の速度に戻す"
        case .loopA: return "リピートの開始位置"
        case .loopB: return "リピートの終了位置"
        case .clearLoop: return "リピートを解除"
        case .help: return "ショートカット一覧"
        }
    }

    static func from(character c: String) -> PlayerKey? {
        switch c.lowercased() {
        case " ", "k": return .togglePlay
        case "j": return .back10
        case "l": return .forward10
        case "m": return .mirror
        case "[", ",": return .slower
        case "]", ".": return .faster
        case "0": return .resetSpeed
        case "a": return .loopA
        case "b": return .loopB
        case "x": return .clearLoop
        case "?", "/": return .help
        default: return nil
        }
    }
}

extension PlayerModel {
    func perform(_ key: PlayerKey) {
        switch key {
        case .togglePlay: togglePlay()
        case .back5: skip(by: -5)
        case .forward5: skip(by: 5)
        case .back10: skip(by: -10)
        case .forward10: skip(by: 10)
        case .mirror: toggleMirror()
        case .slower: stepRate(-1)
        case .faster: stepRate(1)
        case .resetSpeed: setRate(1)
        case .loopA: setLoopA()
        case .loopB: setLoopB()
        case .clearLoop: clearLoop()
        case .help: break
        }
    }
}

struct PlayerKeyHandler: ViewModifier {
    let isEnabled: Bool
    let handle: (PlayerKey) -> Void

    #if os(macOS)
    func body(content: Content) -> some View {
        content.background(MacKeyMonitor(isEnabled: isEnabled, handle: handle))
    }
    #else
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable(isEnabled)
            .focusEffectDisabled()
            .focused($focused)
            .onAppear { focused = isEnabled }
            .onChange(of: isEnabled) { _, on in focused = on }
            .onKeyPress(phases: [.down, .repeat]) { press in
                let key: PlayerKey?
                switch press.key {
                case .leftArrow: key = .back5
                case .rightArrow: key = .forward5
                case .upArrow: key = .faster
                case .downArrow: key = .slower
                case .space: key = .togglePlay
                default: key = PlayerKey.from(character: press.characters)
                }
                guard let key, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
                handle(key)
                return .handled
            }
    }
    #endif
}

extension View {
    func playerKeys(enabled: Bool = true, _ handle: @escaping (PlayerKey) -> Void) -> some View {
        modifier(PlayerKeyHandler(isEnabled: enabled, handle: handle))
    }
}

#if os(macOS)
/// WKWebView にフォーカスがあってもショートカットが効くよう、ウィンドウ単位でキーを拾う。
/// テキスト入力中は横取りしない。
private struct MacKeyMonitor: NSViewRepresentable {
    let isEnabled: Bool
    let handle: (PlayerKey) -> Void

    func makeNSView(context: Context) -> KeyMonitorView {
        let view = KeyMonitorView()
        view.isEnabled = isEnabled
        view.handle = handle
        return view
    }

    func updateNSView(_ nsView: KeyMonitorView, context: Context) {
        nsView.isEnabled = isEnabled
        nsView.handle = handle
    }
}

final class KeyMonitorView: NSView {
    var isEnabled = true
    var handle: ((PlayerKey) -> Void)?
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isEnabled, let window = self.window, event.window === window else { return event }
            if window.firstResponder is NSTextView { return event }
            if !event.modifierFlags.intersection([.command, .control, .option]).isEmpty { return event }
            guard let key = Self.key(for: event) else { return event }
            self.handle?(key)
            return nil
        }
    }

    private static func key(for event: NSEvent) -> PlayerKey? {
        switch event.keyCode {
        case 123: return .back5
        case 124: return .forward5
        case 125: return .slower
        case 126: return .faster
        case 49: return .togglePlay
        default: return PlayerKey.from(character: event.charactersIgnoringModifiers ?? "")
        }
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
#endif

/// ショートカット一覧シート
struct ShortcutsHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("キーボードショートカット")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(BouncyButtonStyle())
                .keyboardShortcut(.cancelAction)
            }

            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 10) {
                ForEach(PlayerKey.allCases, id: \.self) { key in
                    GridRow {
                        Text(key.keysLabel)
                            .font(.system(.callout, design: .monospaced).weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.1)))
                        Text(key.title)
                            .font(.system(.callout, design: .rounded))
                    }
                }
            }

            Text("動画をタップすると再生／一時停止、左右をダブルタップすると10秒移動、横にドラッグすると再生位置を変えられます。")
                .font(.system(.footnote, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(28)
        .frame(minWidth: 380)
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }
}
