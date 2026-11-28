// SPDX-License-Identifier: GPL-3.0-or-later
// Shows and podcasts tabs, a show's episodes and related shows, and search.
import SwiftUI

/// Radio shows: popular, by station and by category. Podcast-only brands are on the Podcasts tab.
struct ShowsView: View {
    @Binding var path: NavigationPath
    @State private var categories: [Category] = []
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 48) {
                    ShowRow(title: "Popular") { await Catalogue.popularShows(radioOnly: true) }
                    SectionHeading("By station")
                    ForEach(RadioStation.all.filter { $0.group != .local }) { station in
                        ShowRow(title: station.name, hidesWhenEmpty: true) { await Catalogue.popularShows(network: station.network) }
                    }
                    SectionHeading("By category")
                    ForEach(categories) { category in
                        ShowRow(title: category.title, hidesWhenEmpty: true) { await Catalogue.popularShows(category: category.id, radioOnly: true) }
                    }
                }.padding(.vertical, 32)
            }
            .navigationDestination(for: Show.self) { ShowView(show: $0) }
        }
        .task { if categories.isEmpty { categories = await Catalogue.categories() } }
    }
}

/// Podcasts: what BBC tags as a podcast, including radio shows that are also released as podcasts.
struct PodcastsView: View {
    @Binding var path: NavigationPath
    @State private var categories: [Category] = []
    /// Podcast-only BBC brands, which aren't radio stations.
    private let brands = [("bbc_sounds_podcasts", "BBC Sounds originals"), ("bbc_news", "BBC News"), ("bbc_world_service", "World Service")]
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 48) {
                    ShowRow(title: "Popular podcasts") { await Catalogue.popularShows(podcasts: true) }
                    ForEach(brands, id: \.0) { brand in
                        ShowRow(title: brand.1, hidesWhenEmpty: true) { await Catalogue.popularShows(network: brand.0, podcasts: true) }
                    }
                    SectionHeading("By station")
                    ForEach(RadioStation.all.filter { $0.group != .local && $0.network != "bbc_world_service" }) { station in
                        ShowRow(title: station.name, hidesWhenEmpty: true) { await Catalogue.popularShows(network: station.network, podcasts: true) }
                    }
                    SectionHeading("By category")
                    ForEach(categories) { category in
                        ShowRow(title: category.title, hidesWhenEmpty: true) { await Catalogue.popularPodcasts(category: category.id) }
                    }
                }.padding(.vertical, 32)
            }
            .navigationDestination(for: Show.self) { ShowView(show: $0) }
        }
        .task { if categories.isEmpty { categories = await Catalogue.categories() } }
    }
}

private struct SectionHeading: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(.title2).bold().padding(.horizontal, 64).padding(.top, 16) }
}

/// A titled, horizontally scrolling row of shows, loaded when it first appears.
struct ShowRow: View {
    let title: String
    var tileSize: CGFloat = 300
    /// Leave no gap for a row with nothing in it (some stations have no shows of their own).
    var hidesWhenEmpty = false
    /// Tighter spacing, for the row under the live player.
    var compact = false
    /// Lets the page put focus back on a tile (after coming back from the show it opened).
    var focus: FocusState<String?>.Binding? = nil
    let load: () async -> [Show]
    @State private var shows: [Show]?
    var body: some View {
        if hidesWhenEmpty, shows?.isEmpty == true { Color.clear.frame(height: 0) } else { row }
    }
    private var row: some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 20) {
            Text(title).font(compact ? .headline : .title3).bold().padding(.horizontal, 64)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 40) {
                    if let shows {
                        ForEach(shows) { show in
                            if let focus { ShowTile(show: show, size: tileSize).focused(focus, equals: show.id) }
                            else { ShowTile(show: show, size: tileSize) }
                        }
                        if shows.isEmpty { Text("Nothing to show right now.").foregroundStyle(.secondary).frame(height: tileSize) }
                    } else {
                        ForEach(0..<6, id: \.self) { _ in RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.06)).frame(width: tileSize, height: tileSize) }
                    }
                }.padding(.horizontal, 64).padding(.vertical, compact ? 16 : 24)
            }.scrollClipDisabled().fixedSize(horizontal: false, vertical: true)   // its own height, not all the space offered
        }
        .focusSection()
        .task { if shows == nil { shows = await load() } }
    }
}

struct ShowTile: View {
    let show: Show
    var size: CGFloat = 300
    var body: some View {
        NavigationLink(value: show) {
            AsyncImage(url: show.image) { $0.resizable().scaledToFill() } placeholder: {
                ZStack { Color.white.opacity(0.08); Text(show.title).font(.headline).multilineTextAlignment(.center).padding() }
            }.frame(width: size, height: size).clipped()
        }.buttonStyle(.card).accessibilityLabel(show.title)
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text(show.title).font(.system(size: 22, weight: .semibold)).lineLimit(1)
                if let network = show.networkName { Text(network).font(.system(size: 18)).foregroundStyle(.secondary) }
            }.frame(width: size, alignment: .leading).offset(y: 64)
        }
        .padding(.bottom, 64)
    }
}

/// A show's details, its episodes (newest first, 30 at a time) and more shows from the same station.
struct ShowView: View {
    let show: Show
    @State private var detail: Show?
    @State private var episodes: [Episode] = []
    @State private var total = 0
    @State private var loaded = false
    @State private var loadingMore = false
    @State private var playing: Episode?
    @State private var playedFromRow: String?
    @FocusState private var focusedEpisode: String?
    @FocusState private var focusedRelated: String?
    @State private var openedRelated: String?
    private var current: Show { detail ?? show }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                HStack(alignment: .top, spacing: 48) {
                    AsyncImage(url: current.image) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                        .frame(width: 360, height: 360).clipShape(RoundedRectangle(cornerRadius: 20))
                    VStack(alignment: .leading, spacing: 16) {
                        if let network = current.networkName { Text(network.uppercased()).font(.system(size: 22, weight: .bold)).foregroundStyle(Color.auntie) }
                        Text(current.title).font(.system(size: 52, weight: .bold)).lineLimit(2)
                        Text(current.synopsis).font(.system(size: 26)).foregroundStyle(.secondary).lineLimit(5)
                        if let first = episodes.first {
                            Button { playedFromRow = nil; playing = first } label: { Label("Play latest", systemImage: "play.fill") }.padding(.top, 12)
                        }
                    }
                }.focusSection()

                Text(total > 0 ? "Episodes (\(total))" : "Episodes").font(.title3).bold()
                if !loaded { ProgressView() }
                else if episodes.isEmpty { Text("No episodes are available right now.").foregroundStyle(.secondary) }
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(episodes) { episode in
                        EpisodeRow(episode: episode) { playedFromRow = episode.id; playing = episode }
                            .focused($focusedEpisode, equals: episode.id)
                    }
                    if episodes.count < total {
                        Button(loadingMore ? "Loading…" : "More episodes") { Task { await loadMore() } }.disabled(loadingMore)
                    }
                }.focusSection()

                if let network = current.networkID {
                    ShowRow(title: "More from \(current.networkName ?? "this station")", focus: $focusedRelated) {
                        await Catalogue.popularShows(network: network).filter { $0.id != show.id }
                    }.padding(.horizontal, -64)
                }
            }.padding(.horizontal, 64).padding(.vertical, 40)
        }
        // Back from a show opened in "More from" lands on its tile again.
        .onChange(of: focusedRelated) { _, id in if let id { openedRelated = id } }
        .onAppear {
            guard loaded, let id = openedRelated else { return }
            Task { try? await Task.sleep(nanoseconds: 300_000_000); focusedRelated = id }
        }
        .task {
            guard !loaded else { return }
            let result = await Catalogue.show(show)
            detail = result.show; episodes = result.episodes; total = result.total; loaded = true
        }
        .fullScreenCover(item: $playing) { PlayerView(source: .episode($0)) }
        .onChange(of: playing) { _, now in
            // Back from an episode lands on the row it was played from.
            if now == nil, let row = playedFromRow { Task { try? await Task.sleep(nanoseconds: 300_000_000); focusedEpisode = row } }
        }
    }
    private func loadMore() async {
        loadingMore = true; defer { loadingMore = false }
        let more = await Catalogue.episodes(of: current, offset: episodes.count)
        let known = Set(episodes.map(\.id))
        episodes += more.filter { !known.contains($0.id) }
        if more.isEmpty { total = episodes.count }
    }
}

struct EpisodeRow: View {
    let episode: Episode
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 28) {
                AsyncImage(url: episode.image) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                    .frame(width: 160, height: 160).clipShape(RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 8) {
                    Text(episode.displayTitle).font(.system(size: 28, weight: .semibold)).lineLimit(1)
                    Text([episode.releaseLabel, episode.durationLabel, resumeLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.system(size: 20)).opacity(0.75)
                    Text(episode.synopsis).font(.system(size: 22)).lineLimit(2).opacity(0.8)
                }
                Spacer(minLength: 0)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.buttonStyle(EpisodeRowStyle())
    }
    private var resumeLabel: String {
        guard let position = AudioPlayer.resumePosition(episode) else { return "" }
        return "Resume from \(PlayerView.duration(position))"
    }
}

/// White when focused, like Beeb's rows. Uses the focus environment so the row can also be focused from outside
/// (to return to the episode just played).
private struct EpisodeRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { EpisodeRowSurface(content: configuration.label) }
}
private struct EpisodeRowSurface<Content: View>: View {
    let content: Content
    @Environment(\.isFocused) private var focused
    var body: some View {
        content.foregroundStyle(focused ? .black : .white)
            .background(focused ? Color.white : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18))
            .scaleEffect(focused ? 1.01 : 1).animation(.easeOut(duration: 0.15), value: focused)
    }
}

struct SearchView: View {
    @Binding var path: NavigationPath
    @State private var query = ""
    @State private var results: [Show] = []
    @State private var searched = false
    private let columns = [GridItem(.adaptive(minimum: 300, maximum: 320), spacing: 40)]
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if searched && results.isEmpty { Text("No shows found.").foregroundStyle(.secondary).padding(64) }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 40) {
                    ForEach(results) { ShowTile(show: $0) }
                }.padding(.horizontal, 64).padding(.vertical, 32)
            }
            .searchable(text: $query, prompt: "Shows and podcasts")
            .task(id: query) {
                let text = query.trimmingCharacters(in: .whitespaces)
                guard text.count >= 2 else { results = []; searched = false; return }
                try? await Task.sleep(nanoseconds: 400_000_000)   // wait for typing to pause
                guard !Task.isCancelled else { return }
                let found = await Catalogue.search(text)
                guard !Task.isCancelled else { return }
                results = found; searched = true
            }
            .navigationDestination(for: Show.self) { ShowView(show: $0) }
        }
    }
}
