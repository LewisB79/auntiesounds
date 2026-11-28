// SPDX-License-Identifier: GPL-3.0-or-later
// Live station grid.
import SwiftUI

struct RadioView: View {
    @State private var playing: RadioStation?
    private let columns = [GridItem(.adaptive(minimum: 250, maximum: 300), spacing: 48)]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                ForEach(RadioStation.Group.allCases, id: \.self) { group in
                    Text(group.rawValue).font(.title2).bold()
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 56) {
                        ForEach(RadioStation.all.filter { $0.group == group }) { station in
                            RadioStationTile(station: station) { playing = station }
                        }
                    }.focusSection()
                }
            }.padding(.horizontal, 64).padding(.vertical, 32)
        }
        .fullScreenCover(item: $playing) { PlayerView(source: .live($0)) }
    }
}

private struct RadioStationTile: View {
    let station: RadioStation
    let action: () -> Void
    @State private var now: RadioNowPlaying?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: action) {
                RadioLogo(station: station).frame(width: 250, height: 250)
            }.buttonStyle(.card).accessibilityLabel(station.name)
            VStack(alignment: .leading, spacing: 4) {
                Text(station.name).font(.system(size: 24, weight: .semibold)).lineLimit(1)
                Text(now?.programme ?? " ").font(.system(size: 20)).foregroundStyle(.secondary).lineLimit(1)
            }.frame(width: 250, alignment: .leading)
        }
        .task { now = await RadioSchedule.nowPlaying(station) }
    }
}

struct RadioLogo: View {
    let station: RadioStation
    var body: some View {
        AsyncImage(url: station.logo) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            ZStack { Color.white.opacity(0.08); Text(station.name).font(.headline).multilineTextAlignment(.center).padding() }
        }
    }
}
