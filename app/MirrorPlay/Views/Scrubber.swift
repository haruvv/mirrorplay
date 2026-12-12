import SwiftUI

/// シークバー。触れると太くなり、再生中は 60fps で補間してなめらかに進む。
struct Scrubber: View {
    let model: PlayerModel

    @State private var dragProgress: Double?
    @State private var hovering = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !model.isPlaying || dragProgress != nil)) { context in
            let duration = max(model.duration, 0.001)
            let current = dragProgress.map { $0 * model.duration } ?? model.time(at: context.date)
            let progress = min(max(current / duration, 0), 1)
            let active = dragProgress != nil || hovering

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let width = geo.size.width
                    let barHeight: CGFloat = active ? 12 : 6

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))

                        if let a = model.loopA, model.duration > 0 {
                            let b = model.loopB ?? a
                            Rectangle()
                                .fill(Theme.accentSoft.opacity(model.isLoopEnabled ? 0.55 : 0.9))
                                .frame(width: max(3, (b - a) / duration * width))
                                .offset(x: a / duration * width)
                        }

                        Capsule()
                            .fill(Theme.accentGradient)
                            .frame(width: max(barHeight, progress * width))
                    }
                    .frame(height: barHeight)
                    .clipShape(Capsule())
                    .overlay(alignment: .leading) {
                        Circle()
                            .fill(.white)
                            .frame(width: active ? 20 : 0, height: active ? 20 : 0)
                            .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                            .offset(x: progress * width - (active ? 10 : 0))
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let p = min(max(value.location.x / max(width, 1), 0), 1)
                                dragProgress = p
                                model.scrub(to: p * model.duration)
                            }
                            .onEnded { value in
                                let p = min(max(value.location.x / max(width, 1), 0), 1)
                                model.seek(to: p * model.duration)
                                dragProgress = nil
                            }
                    )
                }
                .frame(height: 26)

                HStack {
                    Text(TimeFormat.string(current))
                    Spacer()
                    Text("-" + TimeFormat.string(max(model.duration - current, 0)))
                }
                .font(.system(.caption, design: .rounded).weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: active)
        }
        .onHover { hovering = $0 }
        .sensoryFeedback(.selection, trigger: dragProgress == nil)
        .accessibilityElement()
        .accessibilityLabel("再生位置")
        .accessibilityValue(TimeFormat.string(model.currentTime))
        .accessibilityAdjustableAction { direction in
            model.skip(by: direction == .increment ? 5 : -5)
        }
    }
}
