import Foundation
import Observation

struct RecentVideo: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var date: Date

    var link: YouTubeLink { YouTubeLink(id: id) }
}

/// 最近見た動画の履歴（UserDefaults に保存）
@Observable
final class RecentStore {
    private(set) var items: [RecentVideo] = []
    @ObservationIgnored private let key = "recentVideos.v1"
    @ObservationIgnored private let limit = 30

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([RecentVideo].self, from: data) {
            items = decoded
        }
    }

    func title(for id: String) -> String? {
        items.first(where: { $0.id == id })?.title
    }

    func upsert(id: String, title: String) {
        var item = items.first(where: { $0.id == id }) ?? RecentVideo(id: id, title: title, date: .now)
        if !title.isEmpty { item.title = title }
        item.date = .now
        items.removeAll { $0.id == id }
        items.insert(item, at: 0)
        if items.count > limit { items = Array(items.prefix(limit)) }
        save()
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
