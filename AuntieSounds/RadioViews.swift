// SPDX-License-Identifier: GPL-3.0-or-later
// Station grid and the full-screen player.
import AVFoundation
import MediaPlayer
import SwiftUI

struct RadioView: View {
    @State private var playing: RadioStation?
    private let columns = [GridItem(.adaptive(minimum: 250, maximum: 300), spacing: 48)]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                HStack(spacing: 16) {
                    Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.pink)
                    Text("Auntie Sounds")
                }.font(.system(size: 40, weight: .bold)).accessibilityElement(children: .combine)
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
        .fullScreenCover(item: $playing) { RadioPlayerView(station: $0) }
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

private struct RadioLogo: View {
    let station: RadioStation
    var body: some View {
        AsyncImage(url: station.logo) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            ZStack { Color.white.opacity(0.08); Text(station.name).font(.headline).multilineTextAlignment(.center).padding() }
        }
    }
}

@MainActor private final class RadioPlayer: ObservableObject {
    @Published var station: RadioStation
    @Published var now: RadioNowPlaying?
    @Published var paused = false
    @Published var error: String?
    @Published var loading = true
    /// AVPlayer's own state ("playing", "buffering", "paused"), for VoiceOver and tests.
    @Published var status = "starting"
    private let player = AVPlayer()
    private var startTask: Task<Void, Never>?
    init(station: RadioStation) { self.station = station }

    func start() {
        startTask?.cancel()
        loading = true; error = nil; now = nil; paused = false; status = "starting"
        let station = station
        startTask = Task {
            do {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                try? AVAudioSession.sharedInstance().setActive(true)
                let url = try await RadioStreams.url(for: station)
                guard !Task.isCancelled else { return }
                let item = AVPlayerItem(url: url)
                player.replaceCurrentItem(with: item)
                player.play()
                publishNowPlaying()
                // Surface a stream that never starts instead of sitting silently.
                for _ in 0..<40 where item.status == .unknown {
                    try await Task.sleep(nanoseconds: 250_000_000)
                }
                loading = false
                if item.status == .failed { throw item.error ?? RadioError.message("\(station.name) couldn't be played.") }
                while !Task.isCancelled {
                    status = paused ? "paused" : player.timeControlStatus == .playing ? "playing" : "buffering"
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                }
            } catch {
                guard !Task.isCancelled else { return }
                loading = false; self.error = error.localizedDescription
            }
        }
    }
    func refresh() async {
        let value = await RadioSchedule.nowPlaying(station)
        guard !Task.isCancelled else { return }
        now = value; publishNowPlaying()
    }
    func togglePause() {
        paused.toggle()
        if paused { player.pause() } else {
            // Rejoin the live edge rather than resuming from where it was paused.
            player.seek(to: .positiveInfinity); player.play()
        }
        publishNowPlaying()
    }
    func switchStation(by offset: Int) {
        let stations = RadioStation.all.filter { $0.group == station.group }
        guard let index = stations.firstIndex(of: station) else { return }
        station = stations[(index + offset + stations.count) % stations.count]
        start()
    }
    func stop() {
        startTask?.cancel(); player.pause(); player.replaceCurrentItem(with: nil)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
    private func publishNowPlaying() {
        var info: [String: Any] = [MPMediaItemPropertyTitle: now?.track ?? now?.programme ?? station.name,
                                   MPMediaItemPropertyArtist: station.name,
                                   MPNowPlayingInfoPropertyIsLiveStream: true,
                                   MPNowPlayingInfoPropertyPlaybackRate: paused ? 0.0 : 1.0]
        if now?.track != nil, let programme = now?.programme { info[MPMediaItemPropertyAlbumTitle] = programme }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

struct RadioPlayerView: View {
    @StateObject private var radio: RadioPlayer
    @Environment(\.dismiss) private var dismiss
    init(station: RadioStation) { _radio = StateObject(wrappedValue: RadioPlayer(station: station)) }
    var body: some View {
        ZStack {
            Color(red: 0.035, green: 0.015, blue: 0.055).ignoresSafeArea()
            if let image = radio.now?.image {
                AsyncImage(url: image) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .blur(radius: 60).opacity(0.35).ignoresSafeArea()
            }
            HStack(spacing: 80) {
                RadioLogo(station: radio.station).frame(width: 440, height: 440)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
                VStack(alignment: .leading, spacing: 18) {
                    Text("LIVE · \(radio.station.name.uppercased())").font(.system(size: 24, weight: .bold)).foregroundStyle(.pink)
                    Text(radio.now?.programme ?? radio.station.name).font(.system(size: 56, weight: .bold)).lineLimit(2)
                    if let subtitle = radio.now?.subtitle, !subtitle.isEmpty {
                        Text(subtitle).font(.system(size: 30)).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let track = radio.now?.track {
                        Label(track, systemImage: "music.note").font(.system(size: 30, weight: .semibold)).lineLimit(2).padding(.top, 12)
                    }
                    if let error = radio.error { Text(error).foregroundStyle(.orange).font(.system(size: 26)) }
                    HStack(spacing: 24) {
                        Button { if radio.error != nil { radio.start() } else { radio.togglePause() } } label: {
                            Label(radio.error != nil ? "Retry" : radio.paused ? "Play" : "Pause",
                                  systemImage: radio.error != nil ? "arrow.clockwise" : radio.paused ? "play.fill" : "pause.fill")
                                .frame(minWidth: 220)
                        }.accessibilityValue(radio.status)
                        .onMoveCommand { direction in
                            if direction == .left { radio.switchStation(by: -1) }
                            if direction == .right { radio.switchStation(by: 1) }
                        }
                        if radio.loading { ProgressView() }
                    }.padding(.top, 24)
                    Text("◀ ▶ change station").font(.system(size: 20)).foregroundStyle(.tertiary)
                }.frame(maxWidth: 900, alignment: .leading)
            }.padding(80)
        }
        .onPlayPauseCommand { radio.togglePause() }
        .onExitCommand { radio.stop(); dismiss() }
        .onAppear { radio.start() }
        .onDisappear { radio.stop() }
        .task(id: radio.station.id) {
            // Programme and track details, refreshed while listening.
            while !Task.isCancelled {
                await radio.refresh()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }
}
