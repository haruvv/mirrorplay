import SwiftUI

/// 再生速度のセレクター。タップでもなぞってもOK。選択中のピルがスルッと移動する。
struct SpeedSelector: View {
    let model: PlayerModel
    var compact = false

    @Namespace private var ns
    private let presets = PlayerModel.speedPresets

    var body: some View {
        GeometryReader { geo in
            let segment = geo.size.width / CGFloat(presets.count)
            HStack(spacing: 0) {
                ForEach(presets, id: \.self) { r in
                    let selected = abs(model.rate - r) < 0.001
                    Text(label(r))
                        .font(.system(compact ? .footnote : .subheadline, design: .rounded).weight(.semibold).monospacedDigit())
                        .foregroundStyle(selected ? Color.white : Color.primary.opacity(r == 1 ? 0.9 : 0.7))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(Theme.accent.gradient)
                                    .shadow(color: Theme.accent.opacity(0.5), radius: 8, y: 2)
                                    .matchedGeometryEffect(id: "selected", in: ns)
                            }
                        }
                }
            }
            .padding(4)
            .background(Capsule().fill(Color.white.opacity(0.07)))
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let idx = Int((value.location.x - 4) / max(segment, 1))
                        let clamped = min(max(idx, 0), presets.count - 1)
                        model.setRate(presets[clamped])
                    }
            )
        }
        .frame(height: compact ? 36 : 44)
        .animation(.spring(response: 0.34, dampingFraction: 0.74), value: model.rate)
        .sensoryFeedback(.selection, trigger: model.rate)
        .accessibilityElement()
        .accessibilityLabel("再生速度")
        .accessibilityValue(TimeFormat.rate(model.rate))
        .accessibilityAdjustableAction { direction in
            model.stepRate(direction == .increment ? 1 : -1)
        }
    }

    private func label(_ r: Double) -> String {
        switch r {
        case 0.25: return ".25"
        case 0.5: return ".5"
        case 0.75: return ".75"
        case 1: return "1×"
        case 1.25: return "1.25"
        case 1.5: return "1.5"
        case 2: return "2"
        default: return TimeFormat.rate(r)
        }
    }
}
