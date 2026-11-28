// SPDX-License-Identifier: GPL-3.0-or-later
// Live station grid.
import SwiftUI

struct RadioView: View {
    @State private var playing: RadioStation?
    private let perRow = 5
    /// A group's stations; local radio sorted by name.
    private func stations(_ group: RadioStation.Group) -> [RadioStation] {
        let list = RadioStation.all.filter { $0.group == group }
        return group == .local ? list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } : list
    }
    /// Each group's heading, then its stations in rows; every row has its own id across all groups.
    private var rows: [(id: String, heading: String?, stations: [RadioStation])] {
        RadioStation.Group.allCases.flatMap { group -> [(id: String, heading: String?, stations: [RadioStation])] in
            let list = stations(group)
            let stationRows = stride(from: 0, to: list.count, by: perRow).map { start in
                (id: "\(group.rawValue)-\(start)", heading: String?.none, stations: Array(list[start..<min(start + perRow, list.count)]))
            }
            return [(id: group.rawValue, heading: group.rawValue, stations: [])] + stationRows
        }
    }
    var body: some View {
        ScrollView {
            // Rows in a lazy stack rather than lazy grids: tvOS can always find the row below to move to, so focus
            // carries on down from National to Nations and Local.
            LazyVStack(alignment: .leading, spacing: 40) {
                ForEach(rows, id: \.id) { row in
                    if let heading = row.heading {
                        Text(heading).font(.title2).bold().padding(.top, row.id == "National" ? 0 : 24)
                    } else {
                        HStack(alignment: .top, spacing: 48) {
                            ForEach(row.stations) { station in
                                RadioStationTile(station: station) { playing = station }
                            }
                        }.focusSection()
                    }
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
        VStack(alignment: .leading, spacing: 34) {   // room for the logo to lift when selected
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
