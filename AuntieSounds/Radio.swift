// SPDX-License-Identifier: GPL-3.0-or-later
// BBC radio stations, their live streams and what is on air.
import Foundation

enum RadioError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

struct RadioStation: Identifiable, Hashable {
    enum Group: String, CaseIterable { case national = "National", nations = "Nations", local = "Local" }
    let id: String        // BBC service id, used for the stream and schedule
    let network: String   // BBC network id, used for the logo
    let name: String
    let group: Group
    /// Only published as the international stream (World Service); every other station uses the UK one.
    var worldwide = false
    var logo: URL? { URL(string: "https://sounds.files.bbci.co.uk/3.11.0/networks/\(network)/blocks-colour_600x600.png") }

    private init(_ id: String, _ name: String, _ group: Group, network: String? = nil, worldwide: Bool = false) {
        self.id = id; self.name = name; self.group = group; self.network = network ?? id; self.worldwide = worldwide
    }
    static let all: [RadioStation] = [
        .init("bbc_radio_one", "Radio 1", .national), .init("bbc_radio_one_dance", "Radio 1 Dance", .national),
        .init("bbc_radio_one_anthems", "Radio 1 Anthems", .national), .init("bbc_1xtra", "1Xtra", .national),
        .init("bbc_radio_two", "Radio 2", .national), .init("bbc_radio_three", "Radio 3", .national),
        .init("bbc_radio_three_unwind", "Radio 3 Unwind", .national),
        .init("bbc_radio_fourfm", "Radio 4", .national, network: "bbc_radio_four"),
        .init("bbc_radio_four_extra", "Radio 4 Extra", .national), .init("bbc_radio_five_live", "5 Live", .national),
        .init("bbc_radio_five_live_sports_extra", "5 Sports Extra", .national), .init("bbc_6music", "6 Music", .national),
        .init("bbc_asian_network", "Asian Network", .national), .init("bbc_world_service", "World Service", .national, worldwide: true),

        .init("bbc_radio_scotland_fm", "Radio Scotland", .nations, network: "bbc_radio_scotland"),
        .init("bbc_radio_nan_gaidheal", "Radio nan Gàidheal", .nations),
        .init("bbc_radio_wales_fm", "Radio Wales", .nations, network: "bbc_radio_wales"),
        .init("bbc_radio_cymru", "Radio Cymru", .nations), .init("bbc_radio_cymru_2", "Radio Cymru 2", .nations),
        .init("bbc_radio_ulster", "Radio Ulster", .nations), .init("bbc_radio_foyle", "Radio Foyle", .nations),

        .init("bbc_radio_berkshire", "Berkshire", .local), .init("bbc_radio_bristol", "Bristol", .local),
        .init("bbc_radio_cambridge", "Cambridgeshire", .local), .init("bbc_radio_cornwall", "Cornwall", .local),
        .init("bbc_radio_coventry_warwickshire", "Coventry & Warwickshire", .local),
        .init("bbc_radio_cumbria", "Cumbria", .local), .init("bbc_radio_derby", "Derby", .local),
        .init("bbc_radio_devon", "Devon", .local), .init("bbc_radio_essex", "Essex", .local),
        .init("bbc_radio_gloucestershire", "Gloucestershire", .local), .init("bbc_radio_guernsey", "Guernsey", .local),
        .init("bbc_radio_hereford_worcester", "Hereford & Worcester", .local),
        .init("bbc_radio_humberside", "Humberside", .local), .init("bbc_radio_jersey", "Jersey", .local),
        .init("bbc_radio_kent", "Kent", .local), .init("bbc_radio_lancashire", "Lancashire", .local),
        .init("bbc_radio_leeds", "Leeds", .local), .init("bbc_radio_leicester", "Leicester", .local),
        .init("bbc_radio_lincolnshire", "Lincolnshire", .local), .init("bbc_london", "London", .local),
        .init("bbc_radio_manchester", "Manchester", .local), .init("bbc_radio_merseyside", "Merseyside", .local),
        .init("bbc_radio_newcastle", "Newcastle", .local), .init("bbc_radio_norfolk", "Norfolk", .local),
        .init("bbc_radio_northampton", "Northampton", .local), .init("bbc_radio_nottingham", "Nottingham", .local),
        .init("bbc_radio_oxford", "Oxford", .local), .init("bbc_radio_sheffield", "Sheffield", .local),
        .init("bbc_radio_shropshire", "Shropshire", .local), .init("bbc_radio_solent", "Solent", .local),
        .init("bbc_radio_somerset_sound", "Somerset", .local), .init("bbc_radio_stoke", "Stoke", .local),
        .init("bbc_radio_suffolk", "Suffolk", .local), .init("bbc_radio_surrey", "Surrey", .local),
        .init("bbc_radio_sussex", "Sussex", .local), .init("bbc_tees", "Tees", .local),
        .init("bbc_three_counties_radio", "Three Counties", .local), .init("bbc_wm", "WM", .local),
        .init("bbc_radio_wiltshire", "Wiltshire", .local), .init("bbc_radio_york", "York", .local),
    ]
}

/// The station's current BBC stream. lsn.lv (radiofeeds.co.uk) tracks which Akamai pool each station is in;
/// only BBC Akamai streams are accepted, and the last good address is kept in case lsn.lv is unreachable.
enum RadioStreams {
    private static func cacheKey(_ station: RadioStation) -> String { "radioStream-" + station.id }
    static func url(for station: RadioStation) async throws -> URL {
        var lookup = URLComponents(string: "https://lsn.lv/bbcradio.m3u8")!
        lookup.queryItems = [.init(name: "station", value: station.id), .init(name: "bitrate", value: "320000")]
        if !station.worldwide { lookup.queryItems?.append(.init(name: "uk", value: "1")) }
        do {
            var request = URLRequest(url: lookup.url!); request.timeoutInterval = 10
            let (data, _) = try await URLSession.shared.data(for: request)
            if let url = streamURL(in: String(decoding: data, as: UTF8.self)) {
                UserDefaults.standard.set(url.absoluteString, forKey: cacheKey(station))
                return url
            }
        } catch { if Task.isCancelled { throw CancellationError() } }
        if let cached = UserDefaults.standard.string(forKey: cacheKey(station)).flatMap(URL.init(string:)) { return cached }
        throw RadioError.message("\(station.name) isn't available right now.")
    }
    /// The first stream in an HLS master playlist, upgraded to HTTPS, if it is a BBC Akamai stream.
    static func streamURL(in playlist: String) -> URL? {
        guard playlist.hasPrefix("#EXTM3U") else { return nil }
        for line in playlist.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            guard var parts = URLComponents(string: line.trimmingCharacters(in: .whitespaces)),
                  let host = parts.host, host.hasPrefix("as-hls-"), host.hasSuffix(".akamaized.net") else { continue }
            parts.scheme = "https"
            return parts.url
        }
        return nil
    }
}

struct RadioNowPlaying: Equatable {
    var programme: String
    var subtitle: String
    var image: URL?
    var track: String?
}

enum RadioSchedule {
    private static func json(_ address: String) async -> [String: Any]? {
        guard let url = URL(string: address), let reply = try? await URLSession.shared.data(from: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any]
    }
    static func nowPlaying(_ station: RadioStation) async -> RadioNowPlaying? {
        guard let root = await json("https://rms.api.bbc.co.uk/v2/broadcasts/latest?service=\(station.id)&on_air=now"),
              let broadcast = (root["data"] as? [[String: Any]])?.first,
              let programme = broadcast["programme"] as? [String: Any],
              let titles = programme["titles"] as? [String: Any], let primary = titles["primary"] as? String else { return nil }
        let image = ((programme["images"] as? [[String: Any]])?.first?["url"] as? String)
            .flatMap { URL(string: $0.replacingOccurrences(of: "{recipe}", with: "640x640")) }
        var result = RadioNowPlaying(programme: primary, subtitle: titles["secondary"] as? String ?? "", image: image)
        result.track = await track(station)
        return result
    }
    /// The music track on air now ("Artist – Title"), when the station publishes one.
    static func track(_ station: RadioStation) async -> String? {
        guard let root = await json("https://rms.api.bbc.co.uk/v2/services/\(station.id)/segments/latest?limit=1"),
              let segment = (root["data"] as? [[String: Any]])?.first,
              (segment["offset"] as? [String: Any])?["now_playing"] as? Bool == true,
              let titles = segment["titles"] as? [String: Any], let artist = titles["primary"] as? String else { return nil }
        guard let title = titles["secondary"] as? String, !title.isEmpty else { return artist }
        return "\(artist) – \(title)"
    }
}

