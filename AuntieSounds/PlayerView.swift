// SPDX-License-Identifier: GPL-3.0-or-later
// Full-screen player for live radio and episodes.
import SwiftUI

struct PlayerView: View {
    @StateObject private var audio: AudioPlayer
    @Environment(\.dismiss) private var dismiss
    @FocusState private var playFocused: Bool
    /// The timeline: whether it has focus, and the point being previewed before jumping there.
    @State private var timelineFocused = false
    @State private var scrubTarget: Double?
    @State private var started = false
    init(source: AudioSource) { _audio = StateObject(wrappedValue: AudioPlayer(source: source)) }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.auntieBackground.ignoresSafeArea()
                if let image = audio.image {
                    // Overlaid on a clear colour so the square artwork fills the screen without making the layout taller.
                    Color.clear.overlay {
                        AsyncImage(url: image) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    }.clipped().blur(radius: 60).opacity(0.35).ignoresSafeArea()
                }
                // A fixed layout (not a scroll view), so the controls never start scrolled out of sight.
                VStack(alignment: .leading, spacing: 24) {
                    nowPlaying
                    Spacer(minLength: 0)
                    if let station = audio.station {
                        // Shows from this station, to go from live to on demand.
                        ShowRow(title: "Shows from \(station.name)", tileSize: 180, hidesWhenEmpty: true, compact: true) {
                            await Catalogue.popularShows(network: station.network)
                        }.id(station.id).padding(.horizontal, -64)
                    }
                }.padding(.horizontal, 64).padding(.top, 50).padding(.bottom, 10)
            }
            // Its own background: without one the show page is see-through over whatever is behind the player.
            .navigationDestination(for: Show.self) { ShowView(show: $0).background(AppBackground()) }
            .onExitCommand { audio.stop(); dismiss() }
        }
        .onPlayPauseCommand { audio.togglePause() }
        // Start once. Coming back from an episode opened from this station's shows must not restart the stream or
        // pull focus back to the station; the live stream just stays paused where it was.
        .onAppear {
            guard !started else { return }
            started = true; audio.start(); playFocused = true
        }
        .defaultFocus($playFocused, true)
        .onDisappear { if !audio.isLive { audio.stop() } }   // live stops on Menu (above), not when covered
    }

    private var nowPlaying: some View {
        HStack(alignment: .top, spacing: 64) {
            artwork.frame(width: 320, height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
            VStack(alignment: .leading, spacing: 16) {
                Text(kicker).font(.system(size: 24, weight: .bold)).foregroundStyle(Color.auntie)
                Text(audio.title).font(.system(size: 44, weight: .bold)).lineLimit(2)
                if !audio.subtitle.isEmpty {
                    Text(audio.subtitle).font(.system(size: 26)).foregroundStyle(.secondary).lineLimit(1)
                }
                if let track = audio.track, audio.atLiveEdge {
                    Label(track, systemImage: "music.note").font(.system(size: 26, weight: .semibold)).lineLimit(1)
                }
                if let error = audio.error { Text(error).foregroundStyle(.orange).font(.system(size: 26)) }
                timeline.padding(.top, 12)
                controls
                if audio.isLive { stationSwitcher }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.focusSection()
    }

    @ViewBuilder private var artwork: some View {
        if let station = audio.station { RadioLogo(station: station) }
        else {
            AsyncImage(url: audio.image) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
        }
    }
    private var kicker: String {
        if let station = audio.station {
            return audio.atLiveEdge ? "LIVE · \(station.name.uppercased())" : "\(station.name.uppercased()) · \(Self.clock(Date().addingTimeInterval(-audio.behindLive)))"
        }
        if case .episode(let episode) = audio.source { return [episode.show?.networkName, episode.releaseLabel].compactMap { $0 }.joined(separator: " · ").uppercased() }
        return ""
    }

    // MARK: Timeline
    private var shownElapsed: Double { scrubTarget ?? audio.elapsed }
    private var timeline: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                let fraction = audio.length > 0 ? min(1, max(0, shownElapsed / audio.length)) : 0
                let height: CGFloat = timelineFocused ? 14 : 8
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(timelineFocused ? 0.3 : 0.18)).frame(height: height)
                    Capsule().fill(Color.auntie).frame(width: geometry.size.width * fraction, height: height)
                    if timelineFocused {
                        Circle().fill(.white).frame(width: 30, height: 30).shadow(color: Color.auntie.opacity(0.8), radius: 12)
                            .offset(x: geometry.size.width * fraction - 15)
                    }
                    ScrubBar(onFocusChange: { focused in
                        timelineFocused = focused
                        if !focused { scrubTarget = nil }
                    }, onDrag: { delta in
                        scrub(by: Double(delta) * audio.length * (audio.isLive ? 0.35 : 1))
                    }, onStep: { step in
                        scrub(by: Double(step) * (audio.isLive ? 60 : 10))
                    }, onSelect: {
                        if let target = scrubTarget { audio.seek(toElapsed: target); scrubTarget = nil } else { audio.togglePause() }
                    }, onMenu: {
                        guard scrubTarget != nil else { return false }
                        scrubTarget = nil; return true
                    }).frame(height: 44)
                }.frame(maxHeight: .infinity)
            }.frame(height: 44).animation(.easeOut(duration: 0.15), value: timelineFocused)
            HStack {
                Text(leftLabel); Spacer()
                Text(rightLabel).foregroundStyle(scrubTarget == nil && audio.atLiveEdge ? Color.auntie : (scrubTarget != nil ? .white : .secondary))
            }.font(.system(size: 22, weight: .medium).monospacedDigit()).foregroundStyle(.secondary)
        }
    }
    private func scrub(by seconds: Double) {
        guard audio.length > 0 else { return }
        scrubTarget = min(audio.length, max(0, shownElapsed + seconds))
    }
    private var leftLabel: String {
        if scrubTarget != nil { return "Press to jump · Menu to cancel" }
        if timelineFocused { return "Swipe or click ◀ ▶ to move" }
        return audio.isLive ? "\(Self.clock(Date().addingTimeInterval(-audio.length))) (6 hours ago)" : Self.duration(audio.elapsed)
    }
    private var rightLabel: String {
        if audio.isLive {
            let behind = max(0, audio.behindLive + (audio.elapsed - shownElapsed))
            if behind < 8 { return "● LIVE" }
            let time = Self.clock(Date().addingTimeInterval(-behind))
            return scrubTarget != nil ? "\(time) · −\(Self.duration(behind))" : "−\(Self.duration(behind)) behind live"
        }
        if scrubTarget != nil { return "\(Self.duration(shownElapsed)) of \(Self.duration(audio.length))" }
        return "−" + Self.duration(max(0, audio.length - audio.elapsed))
    }

    // MARK: Buttons
    private var controls: some View {
        HStack(spacing: 20) {
            if audio.isLive {
                Button { audio.playFromProgrammeStart() } label: { Label("Start of programme", systemImage: "backward.end.fill") }
                    .labelStyle(.iconOnly).disabled(audio.programmeStart == nil)
            }
            Button { audio.skip(-15) } label: { Label("Back 15 seconds", systemImage: "gobackward.15") }.labelStyle(.iconOnly)
            Button { if audio.error != nil { audio.start() } else { audio.togglePause() } } label: {
                Label(audio.error != nil ? "Retry" : audio.paused ? "Play" : "Pause",
                      systemImage: audio.error != nil ? "arrow.clockwise" : audio.paused ? "play.fill" : "pause.fill")
                    .frame(minWidth: 180)
            }.accessibilityValue(audio.status).focused($playFocused)
            Button { audio.skip(30) } label: { Label("Forward 30 seconds", systemImage: "goforward.30") }
                .labelStyle(.iconOnly).disabled(audio.atLiveEdge)
            if audio.isLive {
                Button { audio.goLive() } label: { Label("Live", systemImage: "dot.radiowaves.left.and.right").fixedSize() }
                    .disabled(audio.atLiveEdge)
            }
            if audio.loading { ProgressView() }
        }
    }
    private var stationSwitcher: some View {
        HStack(spacing: 20) {
            if let previous = audio.neighbour(-1) {
                Button { audio.switchStation(by: -1) } label: { Label(previous.name, systemImage: "chevron.left").fixedSize() }
                    .accessibilityLabel("Previous station, \(previous.name)")
            }
            if let next = audio.neighbour(1) {
                Button { audio.switchStation(by: 1) } label: {
                    HStack(spacing: 10) { Text(next.name); Image(systemName: "chevron.right") }.fixedSize()
                }.accessibilityLabel("Next station, \(next.name)")
            }
        }.font(.system(size: 22, weight: .medium)).buttonStyle(.borderless)
    }

    static func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
    static func duration(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let h = total / 3600, m = total / 60 % 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
