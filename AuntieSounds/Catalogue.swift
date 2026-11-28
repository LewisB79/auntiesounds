// SPDX-License-Identifier: GPL-3.0-or-later
// On-demand BBC radio: shows and podcasts, their episodes, categories and search.
import Foundation

struct Show: Identifiable, Hashable {
    let id: String
    let urn: String
    let title: String
    let synopsis: String
    let image: URL?
    let networkID: String?
    let networkName: String?
}

struct Episode: Identifiable, Hashable {
    let id: String           // playable version id, used for the stream
    let title: String        // the show's name
    let subtitle: String     // the episode's own title
    let synopsis: String
    let image: URL?
    let duration: TimeInterval
    let durationLabel: String
    let releaseLabel: String
    let show: Show?
    var displayTitle: String { subtitle.isEmpty ? title : subtitle }
}

struct Category: Identifiable, Hashable {
    let id: String
    let title: String
}

/// A category tile on the Browse tab.
struct BrowseCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let image: URL?
}

enum Catalogue {
    // MARK: Parsing
    static func network(_ item: [String: Any]) -> (id: String?, name: String?) {
        let network = item["network"] as? [String: Any]
        return (network?["id"] as? String, network?["short_title"] as? String)
    }
    static func show(container item: [String: Any]) -> Show? {
        guard let id = item["id"] as? String else { return nil }
        let titles = item["titles"] as? [String: Any]
        let synopses = item["synopses"] as? [String: Any]
        let network = network(item)
        return Show(id: id, urn: item["urn"] as? String ?? "urn:bbc:radio:brand:\(id)",
                    title: titles?["primary"] as? String ?? item["title"] as? String ?? "",
                    synopsis: synopses?["medium"] as? String ?? synopses?["short"] as? String ?? "",
                    image: RMS.image(item["image_url"], size: "400x400"), networkID: network.id, networkName: network.name)
    }
    static func episode(playable item: [String: Any]) -> Episode? {
        guard let id = item["id"] as? String, let titles = item["titles"] as? [String: Any] else { return nil }
        let synopses = item["synopses"] as? [String: Any]
        let duration = item["duration"] as? [String: Any]
        let network = network(item)
        var show: Show?
        if let container = item["container"] as? [String: Any], let showID = container["id"] as? String {
            let containerSynopses = container["synopses"] as? [String: Any]
            show = Show(id: showID, urn: container["urn"] as? String ?? "urn:bbc:radio:brand:\(showID)",
                        title: container["title"] as? String ?? titles["primary"] as? String ?? "",
                        synopsis: containerSynopses?["short"] as? String ?? "",
                        image: RMS.image(item["image_url"], size: "400x400"), networkID: network.id, networkName: network.name)
        }
        return Episode(id: id, title: titles["primary"] as? String ?? "", subtitle: titles["secondary"] as? String ?? "",
                       synopsis: synopses?["medium"] as? String ?? synopses?["short"] as? String ?? "",
                       image: RMS.image(item["image_url"]), duration: duration?["value"] as? TimeInterval ?? 0,
                       durationLabel: duration?["label"] as? String ?? "",
                       releaseLabel: (item["release"] as? [String: Any])?["label"] as? String ?? "", show: show)
    }

    // MARK: Requests
    static func categories() async -> [Category] {
        var result: [Category] = []
        for kind in ["speech", "music"] {
            guard let root = await RMS.json("v2/categories?kind=\(kind)"), let items = root["data"] as? [[String: Any]] else { continue }
            result += items.compactMap { item in
                guard let id = item["id"] as? String, let title = item["title"] as? String else { return nil }
                return Category(id: id, title: title)
            }
        }
        return result
    }
    /// Networks that are radio stations, as opposed to podcast-only brands (BBC Sounds podcasts, BBC News…).
    static let radioNetworks = Set(RadioStation.all.map(\.network))

    /// The most popular shows, from the most played episodes: in a category, on a network, or overall.
    /// `podcasts` keeps to what BBC tags as podcasts (including radio shows also released as podcasts);
    /// `radioOnly` drops podcast-only brands.
    static func popularShows(category: String? = nil, network: String? = nil, podcasts: Bool = false,
                             radioOnly: Bool = false, limit: Int = 15) async -> [Show] {
        var path = "v2/programmes/playable?sort=popular&limit=100"
        if podcasts { path += "&category=podcasts" } else if let category { path += "&category=\(category)" }
        if let network { path += "&network=\(network)" }
        guard let root = await RMS.json(path), let items = root["data"] as? [[String: Any]] else { return [] }
        var seen = Set<String>(), shows: [Show] = []
        for show in items.compactMap({ episode(playable: $0)?.show }) where !seen.contains(show.id) {
            seen.insert(show.id)
            if radioOnly, let network = show.networkID, !radioNetworks.contains(network) { continue }
            shows.append(show)
            if shows.count == limit { break }
        }
        return shows
    }
    /// Popular podcasts in a category. BBC's filters can't combine "podcasts" with another category, so this
    /// keeps the category's popular shows that are among the most popular podcasts.
    static func popularPodcasts(category: String) async -> [Show] {
        let podcasts = await PodcastIndex.shared.ids()
        let shows = await popularShows(category: category, limit: 60).filter { podcasts.contains($0.id) }
        return shows.count >= 3 ? Array(shows.prefix(15)) : []   // no sparse rows
    }
    /// The show's details (with its own artwork and synopsis) and its first page of episodes, newest first.
    static func show(_ show: Show) async -> (show: Show, episodes: [Episode], total: Int) {
        guard let root = await RMS.json("v2/experience/inline/container/\(show.urn)"),
              let modules = root["data"] as? [[String: Any]] else { return (show, [], 0) }
        var detail = show, episodes: [Episode] = [], total = 0
        for module in modules {
            if let header = module["data"] as? [String: Any], let parsed = Self.show(container: header) { detail = parsed }
            if let items = module["data"] as? [[String: Any]], module["id"] as? String == "container_list" {
                episodes = items.compactMap(episode(playable:))
                total = ((module["uris"] as? [String: Any])?["pagination"] as? [String: Any])?["total"] as? Int ?? episodes.count
            }
        }
        return (detail, episodes, total)
    }
    /// BBC Sounds' "Browse all Music" and "Browse all Speech" categories, with their photos.
    static func browseCategories() async -> [(title: String, categories: [BrowseCategory])] {
        guard let root = await RMS.json("v2/experience/inline/categories"), let modules = root["data"] as? [[String: Any]] else { return [] }
        return modules.compactMap { module in
            guard let title = module["title"] as? String, let items = module["data"] as? [[String: Any]] else { return nil }
            let categories = items.compactMap { item -> BrowseCategory? in
                guard let id = item["id"] as? String, let name = (item["titles"] as? [String: Any])?["primary"] as? String else { return nil }
                return BrowseCategory(id: id, title: name, image: RMS.image(item["image_url"], size: "640x360"))
            }
            return categories.isEmpty ? nil : (title, categories)
        }
    }
    /// The newest episodes in a category.
    static func latestEpisodes(category: String, limit: Int = 20) async -> [Episode] {
        guard let root = await RMS.json("v2/programmes/playable?category=\(category)&sort=-release_date&limit=\(limit)"),
              let items = root["data"] as? [[String: Any]] else { return [] }
        return items.compactMap(episode(playable:))
    }
    static func episodes(of show: Show, offset: Int, limit: Int = 30) async -> [Episode] {
        guard let root = await RMS.json("v2/programmes/playable?container=\(show.id)&sort=sequential&type=episode&offset=\(offset)&limit=\(limit)"),
              let items = root["data"] as? [[String: Any]] else { return [] }
        return items.compactMap(episode(playable:))
    }
    static func search(_ query: String) async -> [Show] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let root = await RMS.json("v2/programmes/search/container?q=\(encoded)"),
              let items = root["data"] as? [[String: Any]] else { return [] }
        return items.compactMap(show(container:))
    }
    /// The episode that a live broadcast belongs to, for listening again from the start.
    static func episode(id: String) async -> Episode? {
        guard id.range(of: "^[a-z0-9]+$", options: .regularExpression) != nil,
              let item = await RMS.json("v2/programmes/\(id)/playable") else { return nil }
        return episode(playable: item)
    }
}

/// The ids of the most popular podcasts (several hundred episodes' worth), fetched once per launch.
actor PodcastIndex {
    static let shared = PodcastIndex()
    private var loading: Task<Set<String>, Never>?
    func ids() async -> Set<String> {
        if let loading { return await loading.value }
        let task = Task { () -> Set<String> in
            var ids = Set<String>()
            for offset in stride(from: 0, to: 900, by: 300) {
                guard let root = await RMS.json("v2/programmes/playable?category=podcasts&sort=popular&limit=300&offset=\(offset)"),
                      let items = root["data"] as? [[String: Any]] else { break }
                ids.formUnion(items.compactMap { ($0["container"] as? [String: Any])?["id"] as? String })
            }
            return ids
        }
        loading = task
        return await task.value
    }
}

/// An episode's HLS stream from BBC Media Selector.
enum EpisodeStreams {
    static func url(for episode: Episode) async throws -> URL {
        guard episode.id.range(of: "^[a-z0-9]+$", options: .regularExpression) != nil else { throw RadioError.message("Invalid episode.") }
        for set in ["pc", "audio-syndication"] {
            let url = URL(string: "https://open.live.bbc.co.uk/mediaselector/6/select/version/2.0/mediaset/\(set)/vpid/\(episode.id)/format/json")!
            guard let reply = try? await URLSession.shared.data(from: url),
                  let root = try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any] else { continue }
            let connections = (root["media"] as? [[String: Any]] ?? []).flatMap { $0["connection"] as? [[String: Any]] ?? [] }
            if let href = connections.first(where: { $0["transferFormat"] as? String == "hls" && $0["protocol"] as? String == "https" })?["href"] as? String,
               let stream = URL(string: href) { return stream }
        }
        throw RadioError.message("This episode isn't available to play right now.")
    }
}
