// SPDX-License-Identifier: GPL-3.0-or-later
// Browse: BBC Sounds' music and speech categories as photo tiles, and a page for each category.
import SwiftUI

struct BrowseView: View {
    @Binding var path: NavigationPath
    @State private var sections: [(title: String, categories: [BrowseCategory])] = []
    @State private var loaded = false
    private let columns = Array(repeating: GridItem(.fixed(320), spacing: 32), count: 5)
    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 32) {
                    if !loaded { ProgressView().padding(64) }
                    else if sections.isEmpty { Text("Categories aren't available right now.").foregroundStyle(.secondary).padding(64) }
                    ForEach(sections, id: \.title) { section in
                        Text(section.title).font(.title2).bold().padding(.top, 16)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 32) {
                            ForEach(section.categories) { CategoryTile(category: $0) }
                        }.focusSection()
                    }
                }.padding(.horizontal, 64).padding(.vertical, 32)
            }
            .navigationDestination(for: BrowseCategory.self) { CategoryView(category: $0) }
            .navigationDestination(for: Show.self) { ShowView(show: $0) }
        }
        .task {
            guard !loaded else { return }
            sections = await Catalogue.browseCategories(); loaded = true
        }
    }
}

/// A 16:9 black-and-white photo with the category's name, as on BBC Sounds.
private struct CategoryTile: View {
    let category: BrowseCategory
    var body: some View {
        NavigationLink(value: category) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: category.image) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                    .grayscale(1).frame(width: 320, height: 180).clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                Text(category.title).font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                    .lineLimit(2).multilineTextAlignment(.leading).padding(16)
            }.frame(width: 320, height: 180)
        }.buttonStyle(.card).accessibilityLabel(category.title)
    }
}

/// A category's popular shows and its newest episodes.
struct CategoryView: View {
    let category: BrowseCategory
    @State private var shows: [Show]?
    @State private var latest: [Episode] = []
    @State private var playing: Episode?
    @FocusState private var focusedEpisode: String?
    private let columns = Array(repeating: GridItem(.fixed(300), spacing: 40), count: 5)
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                HStack(spacing: 32) {
                    AsyncImage(url: category.image) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                        .grayscale(1).frame(width: 320, height: 180).clipShape(RoundedRectangle(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CATEGORY").font(.system(size: 22, weight: .bold)).foregroundStyle(Color.auntie)
                        Text(category.title).font(.system(size: 52, weight: .bold))
                    }
                }
                Text("Popular shows").font(.title3).bold()
                if let shows {
                    if shows.isEmpty { Text("No shows right now.").foregroundStyle(.secondary) }
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 40) {
                        ForEach(shows) { ShowTile(show: $0) }
                    }.focusSection()
                } else { ProgressView() }
                if !latest.isEmpty {
                    Text("Latest episodes").font(.title3).bold()
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(latest) { episode in
                            EpisodeRow(episode: episode) { playing = episode }.focused($focusedEpisode, equals: episode.id)
                        }
                    }.focusSection()
                }
            }.padding(.horizontal, 64).padding(.vertical, 32)
        }
        .task {
            guard shows == nil else { return }
            async let popular = Catalogue.popularShows(category: category.id, limit: 20)
            async let newest = Catalogue.latestEpisodes(category: category.id)
            shows = await popular; latest = await newest
        }
        .fullScreenCover(item: $playing) { PlayerView(source: .episode($0)) }
        .onChange(of: playing) { old, now in
            if now == nil, let old { Task { try? await Task.sleep(nanoseconds: 300_000_000); focusedEpisode = old.id } }
        }
    }
}
