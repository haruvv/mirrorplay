import SwiftUI

/// URL 入力欄。正しい URL になると「開く」ボタンがポンッと出てくる。
struct URLInputField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var prominent = false
    let onOpen: (YouTubeLink) -> Void

    private var parsed: YouTubeLink? { YouTubeURLParser.parse(text) }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .foregroundStyle(.secondary)
                .font(prominent ? .title3 : .body)

            TextField("YouTube のURLを貼り付け", text: $text)
                .textFieldStyle(.plain)
                .focused(focus)
                .autocorrectionDisabled()
                .onSubmit(submit)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .submitLabel(.go)
                #endif

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
            }

            if parsed != nil {
                Button(action: submit) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: prominent ? 18 : 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: prominent ? 40 : 30, height: prominent ? 40 : 30)
                        .background(Circle().fill(Theme.accent.gradient))
                }
                .buttonStyle(BouncyButtonStyle())
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            } else {
                PasteButton(payloadType: String.self) { strings in
                    guard let s = strings.first else { return }
                    Task { @MainActor in
                        if let link = YouTubeURLParser.parse(s) {
                            text = ""
                            onOpen(link)
                        } else {
                            text = s
                        }
                    }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
                .tint(Theme.accent)
                .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .font(prominent ? .system(.title3, design: .rounded) : .system(.body, design: .rounded))
        .padding(.leading, prominent ? 20 : 14)
        .padding(.trailing, prominent ? 10 : 8)
        .padding(.vertical, prominent ? 10 : 6)
        .frame(minHeight: prominent ? 60 : 44)
        .glassCard(cornerRadius: prominent ? 30 : 22)
        .overlay {
            RoundedRectangle(cornerRadius: prominent ? 30 : 22, style: .continuous)
                .strokeBorder(Theme.accent.opacity(focus.wrappedValue ? 0.7 : 0), lineWidth: 1.5)
        }
        .animation(Theme.snappy, value: parsed != nil)
        .animation(Theme.snappy, value: text.isEmpty)
        .animation(.easeOut(duration: 0.2), value: focus.wrappedValue)
    }

    private func submit() {
        guard let link = parsed else { return }
        text = ""
        onOpen(link)
    }
}
