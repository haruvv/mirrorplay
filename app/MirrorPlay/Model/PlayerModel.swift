import Foundation
import Observation

/// プレイヤーの状態と操作をまとめたモデル。
/// WebView（YouTube IFrame Player）とは JavaScript 文字列でやりとりする。
@Observable
final class PlayerModel {
    enum Status: Equatable {
        case idle
        case loading
        case ready
        case error(String)
    }

    static let speedPresets: [Double] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]

    // MARK: 公開状態
    private(set) var link: YouTubeLink?
    var videoID: String? { link?.id }
    private(set) var title: String = ""
    private(set) var status: Status = .idle
    private(set) var isPlaying = false
    private(set) var isBuffering = false
    private(set) var isMirrored = false
    private(set) var rate: Double = 1
    private(set) var duration: Double = 0
    private(set) var loopA: Double?
    private(set) var loopB: Double?

    var isLoopEnabled: Bool { loopA != nil && loopB != nil }

    // MARK: 再生位置（WebView からは 0.1 秒ごとに届くので、その間をなめらかに補間する）
    private var reportedTime: Double = 0
    private var reportedAt: Date = .now
    @ObservationIgnored private var ignoreTimeUntil: Date = .distantPast
    @ObservationIgnored private var lastScrubSeek: Date = .distantPast

    // MARK: WebView ブリッジ
    @ObservationIgnored var evaluate: ((String) -> Void)?
    @ObservationIgnored private var apiReady = false
    @ObservationIgnored private var pendingLoad: YouTubeLink?

    /// 指定時刻での推定再生位置（秒）
    func time(at date: Date) -> Double {
        guard isPlaying else { return reportedTime }
        let t = reportedTime + date.timeIntervalSince(reportedAt) * rate
        return duration > 0 ? min(max(t, 0), duration) : max(t, 0)
    }

    var currentTime: Double { time(at: .now) }

    // MARK: - 操作

    func load(_ link: YouTubeLink) {
        self.link = link
        title = ""
        status = .loading
        isPlaying = false
        isBuffering = false
        duration = 0
        loopA = nil
        loopB = nil
        reportedTime = link.start
        reportedAt = .now
        if apiReady {
            run("mp.load('\(link.id)', \(js(link.start)))")
        } else {
            pendingLoad = link
        }
    }

    func unload() {
        link = nil
        status = .idle
        isPlaying = false
        title = ""
        duration = 0
        loopA = nil
        loopB = nil
        apiReady = false
        pendingLoad = nil
        evaluate = nil
    }

    func togglePlay() {
        isPlaying ? pause() : play()
    }

    func play() {
        // 終端にいたら頭から
        if duration > 0, currentTime >= duration - 0.3 { seek(to: loopA ?? 0) }
        reportedTime = currentTime
        reportedAt = .now
        isPlaying = true
        run("mp.play()")
    }

    func pause() {
        reportedTime = currentTime
        reportedAt = .now
        isPlaying = false
        run("mp.pause()")
    }

    func skip(by seconds: Double) {
        seek(to: currentTime + seconds)
    }

    /// 確定シーク
    func seek(to seconds: Double) {
        let t = clampTime(seconds)
        reportedTime = t
        reportedAt = .now
        ignoreTimeUntil = .now.addingTimeInterval(0.6)
        run("mp.seek(\(js(t)), true)")
    }

    /// ドラッグ中のシーク（間引いて送る）
    func scrub(to seconds: Double) {
        let t = clampTime(seconds)
        reportedTime = t
        reportedAt = .now
        ignoreTimeUntil = .now.addingTimeInterval(0.6)
        guard Date.now.timeIntervalSince(lastScrubSeek) > 0.08 else { return }
        lastScrubSeek = .now
        run("mp.seek(\(js(t)), false)")
    }

    func setRate(_ newRate: Double) {
        let r = min(max(newRate, 0.25), 2)
        guard abs(r - rate) > 0.001 else { return }
        reportedTime = currentTime
        reportedAt = .now
        rate = r
        run("mp.setRate(\(js(r)))")
    }

    func stepRate(_ direction: Int) {
        let presets = Self.speedPresets
        let idx = presets.firstIndex(where: { $0 >= rate - 0.001 }) ?? presets.count - 1
        let exact = abs(presets[idx] - rate) < 0.001
        let next: Int
        if direction > 0 {
            next = exact ? idx + 1 : idx
        } else {
            next = idx - 1
        }
        guard presets.indices.contains(next) else { return }
        setRate(presets[next])
    }

    func toggleMirror() {
        setMirrored(!isMirrored)
    }

    func setMirrored(_ on: Bool) {
        isMirrored = on
        run("mp.mirror(\(on))")
    }

    /// ループボタン：A をセット → B をセット（ループ開始）→ 解除
    func cycleLoop() {
        if loopA == nil {
            setLoopA()
        } else if loopB == nil {
            setLoopB()
        } else {
            clearLoop()
        }
    }

    func setLoopA() {
        let t = currentTime
        loopA = t
        if let b = loopB, b <= t + 0.2 { loopB = nil }
        syncLoop()
    }

    func setLoopB() {
        let t = currentTime
        if let a = loopA, t <= a + 0.2 {
            // B が A より前なら入れ替える
            loopB = a
            loopA = t
        } else {
            if loopA == nil { loopA = 0 }
            loopB = t
        }
        syncLoop()
        if let a = loopA { seek(to: a) }
    }

    func clearLoop() {
        loopA = nil
        loopB = nil
        syncLoop()
    }

    // MARK: - WebView からのメッセージ

    func handle(message body: Any) {
        guard let dict = body as? [String: Any], let type = dict["type"] as? String else { return }
        switch type {
        case "apiReady":
            apiReady = true
            if let pending = pendingLoad ?? link {
                pendingLoad = nil
                run("mp.load('\(pending.id)', \(js(pending.start)))")
                run("mp.mirror(\(isMirrored))")
            }

        case "ready":
            status = .ready
            if let d = dict["duration"] as? Double, d > 0 { duration = d }
            if let t = dict["title"] as? String, !t.isEmpty { title = t }
            run("mp.setRate(\(js(rate)))")
            run("mp.play()")
            isPlaying = true

        case "state":
            let state = (dict["state"] as? Int) ?? -1
            // -1 未開始 / 0 終了 / 1 再生中 / 2 一時停止 / 3 バッファ中 / 5 頭出し
            switch state {
            case 1:
                isPlaying = true
                isBuffering = false
                if status != .ready { status = .ready }
            case 2, 0, 5:
                isPlaying = false
                isBuffering = false
            case 3:
                isBuffering = true
            default:
                break
            }
            if let d = dict["duration"] as? Double, d > 0 { duration = d }
            if let t = dict["title"] as? String, !t.isEmpty, t != title { title = t }

        case "time":
            if let d = dict["d"] as? Double, d > 0, abs(d - duration) > 0.5 { duration = d }
            guard Date.now >= ignoreTimeUntil, let t = dict["t"] as? Double else { return }
            // 補間値との差が小さければ更新しない（再描画を減らしてカクつきを防ぐ）
            if !isPlaying || abs(time(at: .now) - t) > 0.15 {
                reportedTime = t
                reportedAt = .now
            }

        case "rate":
            if let r = dict["rate"] as? Double { rate = r }

        case "error":
            let code = (dict["code"] as? Int) ?? 0
            status = .error(Self.errorMessage(code))
            isPlaying = false

        default:
            break
        }
    }

    static func errorMessage(_ code: Int) -> String {
        switch code {
        case 2: return "動画IDが正しくありません。"
        case 5: return "この動画はこのアプリでは再生できません。"
        case 100: return "動画が見つかりません。削除されたか、非公開になっている可能性があります。"
        case 101, 150: return "この動画は外部サイトでの再生が許可されていません。"
        case 152, 153: return "プレイヤーを読み込めませんでした。もう一度お試しください。"
        default: return "再生できませんでした（エラー \(code)）。"
        }
    }

    // MARK: - 内部

    private func syncLoop() {
        let a = loopA.map(js) ?? "null"
        let b = loopB.map(js) ?? "null"
        run("mp.setLoop(\(a), \(b))")
    }

    private func clampTime(_ t: Double) -> Double {
        duration > 0 ? min(max(t, 0), max(duration - 0.05, 0)) : max(t, 0)
    }

    private func run(_ script: String) {
        evaluate?(script)
    }

    private func js(_ value: Double) -> String {
        String(format: "%.3f", value)
    }
}
