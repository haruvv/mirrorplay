import SwiftUI

/// URL 入力欄。正しい URL になると「開く」ボタンがポンッと出てくる。
struct URLInputField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var prominent = false
    let onOpen: (YouTubeLink) -> Void

    @State private var showError = false

    private var parsed: YouTubeLink? { YouTubeURLParser.parse(text) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            field
            if showError {
                Label("YouTubeのURLではないようです", systemImage: "exclamationmark.circle.fill")
                    .font(.system(.footnote, design: .rounded).weight(.medium))
                    .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.66))
                    .padding(.leading, prominent ? 20 : 14)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Theme.snappy, value: showError)
        .onChange(of: text) { _, _ in
            if showError { showError = false }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "link")
                .foregroundStyle(Theme.textSecondary)
                .font(prominent ? .title3 : .body)
                .accessibilityHidden(true)

            TextField("YouTubeのURLを入力", text: $text)
                .textFieldStyle(.plain)
                .focused(focus)
                .autocorrectionDisabled()
                .onSubmit(submit)
                .accessibilityLabel("YouTubeのURL")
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
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("入力を消す")
                .transition(.scale.combined(with: .opacity))
            }

            if parsed != nil {
                Button(action: submit) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: prominent ? 18 : 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: prominent ? 40 : 32, height: prominent ? 40 : 32)
                        .background(Circle().fill(Theme.accentGradient))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(BouncyButtonStyle())
                .accessibilityLabel("開く")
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
        .padding(.vertical, prominent ? 8 : 0)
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
        guard let link = parsed else {
            showError = !text.trimmingCharacters(in: .whitespaces).isEmpty
            return
        }
        text = ""
        onOpen(link)
    }
}
