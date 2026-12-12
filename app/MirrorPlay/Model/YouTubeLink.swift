import Foundation

/// 再生対象の YouTube 動画（ID と開始位置）
struct YouTubeLink: Equatable, Hashable {
    let id: String
    var start: Double = 0

    var watchURL: URL {
        URL(string: "https://www.youtube.com/watch?v=\(id)")!
    }

    var thumbnailURL: URL {
        URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")!
    }
}

/// いろいろな形の YouTube URL から動画 ID を取り出す
enum YouTubeURLParser {
    /// 文章の中に URL が混ざっていても拾えるようにする（共有シートのテキストなど）
    static func parse(_ raw: String) -> YouTubeLink? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let link = parseSingle(trimmed) { return link }
        for token in trimmed.split(whereSeparator: { $0.isWhitespace }) {
            if let link = parseSingle(String(token)) { return link }
        }
        return nil
    }

    private static func parseSingle(_ s: String) -> YouTubeLink? {
        guard !s.isEmpty else { return nil }
        if isVideoID(s) { return YouTubeLink(id: s) }

        var str = s
        if !str.contains("://") { str = "https://" + str }
        guard let comps = URLComponents(string: str),
              let host = comps.host?.lowercased() else { return nil }

        let items = comps.queryItems ?? []
        let path = comps.path.split(separator: "/").map(String.init)
        var id: String?

        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            id = path.first
        } else if host.hasSuffix("youtube.com") || host.hasSuffix("youtube-nocookie.com") {
            if let v = items.first(where: { $0.name == "v" })?.value {
                id = v
            } else if path.count >= 2, ["shorts", "embed", "live", "v", "e"].contains(path[0]) {
                id = path[1]
            }
        }

        guard let id, isVideoID(id) else { return nil }
        let t = items.first(where: { $0.name == "t" || $0.name == "start" })?.value
        return YouTubeLink(id: id, start: parseTime(t))
    }

    static func isVideoID(_ s: String) -> Bool {
        s.count == 11 && s.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "_"
        }
    }

    /// "90" / "90s" / "1m30s" / "1h2m3s" に対応
    static func parseTime(_ value: String?) -> Double {
        guard let value, !value.isEmpty else { return 0 }
        if let d = Double(value) { return max(0, d) }
        var total = 0.0
        var num = ""
        for c in value.lowercased() {
            if c.isNumber {
                num.append(c)
            } else {
                let n = Double(num) ?? 0
                num = ""
                switch c {
                case "h": total += n * 3600
                case "m": total += n * 60
                case "s": total += n
                default: break
                }
            }
        }
        if let n = Double(num) { total += n }
        return total
    }
}
