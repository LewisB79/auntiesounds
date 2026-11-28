// SPDX-License-Identifier: GPL-3.0-or-later
// One player for live radio (with its six-hour rewind window) and on-demand episodes.
import AVFoundation
import MediaPlayer

enum AudioSource: Equatable {
    case live(RadioStation)
    case episode(Episode)
}

@MainActor final class AudioPlayer: ObservableObject {
    @Published private(set) var source: AudioSource
    // What is being heard.
    @Published private(set) var title = ""
    @Published private(set) var subtitle = ""
    @Published private(set) var image: URL?
    @Published private(set) var track: String?
    /// Live only: when the programme being heard began, and its episode for listening again.
    @Published private(set) var programmeStart: Date?
    @Published private(set) var programmeEpisodeID: String?
    // Playback state.
    @Published private(set) var loading = true
    @Published private(set) var error: String?
    @Published private(set) var paused = false
    /// AVPlayer's own state ("playing", "buffering", "paused"), for VoiceOver and tests.
    @Published private(set) var status = "starting"
    /// Position within the seekable range: the live window, or the episode.
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var length: Double = 0
    @Published private(set) var behindLive: Double = 0

    var isLive: Bool { if case .live = source { return true }; return false }
    var station: RadioStation? { if case .live(let station) = source { return station }; return nil }
    var atLiveEdge: Bool { isLive && behindLive < 8 }

    private let player = AVPlayer()
    private var broadcasts: [RadioBroadcast] = []
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var startTask: Task<Void, Never>?
    private var metadataTask: Task<Void, Never>?
    private var lastResumeSave = Date.distantPast
    /// Live: how far behind the newest audio AVPlayer sits when playing "live", measured on starting and after
    /// returning to live, so that "behind live" counts only the listener's own rewinding.
    private var liveBaseline: Double?
    private var measureBaseline = true

    init(source: AudioSource) { self.source = source }
    /// Only one player sounds at a time: starting an episode from a live station's shows pauses the live stream.
    private static weak var active: AudioPlayer?

    // MARK: Control
    func start() {
        if let other = Self.active, other !== self, !other.paused { other.togglePause() }
        Self.active = self
        startTask?.cancel(); metadataTask?.cancel()
        loading = true; error = nil; paused = false; status = "starting"; track = nil
        elapsed = 0; length = 0; behindLive = 0; programmeStart = nil; programmeEpisodeID = nil; broadcasts = []
        liveBaseline = nil; measureBaseline = true
        showDefaultTitles()
        observeTime()
        let source = source
        startTask = Task {
            do {
                try? AVAudioSession.sharedInstance().setCategory(.playback)
                try? AVAudioSession.sharedInstance().setActive(true)
                let url: URL
                switch source {
                case .live(let station): url = try await RadioStreams.url(for: station)
                case .episode(let episode): url = try await EpisodeStreams.url(for: episode)
                }
                guard !Task.isCancelled else { return }
                let item = AVPlayerItem(url: url)
                player.replaceCurrentItem(with: item)
                if case .episode(let episode) = source, let resume = Self.resumePosition(episode) {
                    await item.seek(to: CMTime(seconds: resume, preferredTimescale: 600))
                }
                player.play()
                observeEnd(of: item)
                setUpRemoteCommands()
                startMetadata()
                // Surface a stream that never starts instead of sitting silently.
                for _ in 0..<40 where item.status == .unknown { try await Task.sleep(nanoseconds: 250_000_000) }
                loading = false
                if item.status == .failed { throw item.error ?? RadioError.message("This couldn't be played.") }
            } catch {
                guard !Task.isCancelled else { return }
                loading = false; self.error = error.localizedDescription
            }
        }
    }
    func togglePause() {
        paused.toggle()
        if !paused {
            if let other = Self.active, other !== self, !other.paused { other.togglePause() }
            Self.active = self
        }
        if paused { player.pause() } else { player.play() }   // live resumes where it was paused (time-shifted)
        publishNowPlaying()
    }
    func skip(_ seconds: Double) {
        guard let item = player.currentItem else { return }
        let now = player.currentTime().seconds
        if isLive, let range = item.seekableTimeRanges.last?.timeRangeValue {
            let target = now + seconds
            if target >= range.end.seconds - 5 { goLive(); return }
            seek(to: max(range.start.seconds + 1, target))
        } else {
            let duration = item.duration.seconds.isFinite ? item.duration.seconds : .greatestFiniteMagnitude
            seek(to: min(max(0, now + seconds), duration - 1))
        }
    }
    func goLive() {
        guard isLive else { return }
        player.currentItem?.seek(to: .positiveInfinity) { [weak self] _ in
            Task { @MainActor in self?.measureBaseline = true }
        }
        if paused { togglePause() }
    }
    /// Live: back to the start of the programme being heard, or of the one before when already at its start
    /// (within the six-hour window).
    func playFromProgrammeStart() {
        guard var start = programmeStart, let item = player.currentItem else { return }
        if let heard = item.currentDate(), heard.timeIntervalSince(start) < 10,
           let previous = broadcasts.last(where: { $0.end <= start }) { start = previous.start }
        item.seek(to: start.addingTimeInterval(1)) { [weak self] done in
            guard !done, let self else { return }
            // Older than the window: go as far back as it allows.
            Task { @MainActor in
                if let range = self.player.currentItem?.seekableTimeRanges.last?.timeRangeValue { self.seek(to: range.start.seconds + 1) }
            }
        }
        if paused { togglePause() }
    }
    /// Jump to a point in the seekable range (seconds from its start), as chosen on the timeline.
    func seek(toElapsed target: Double) {
        guard let item = player.currentItem else { return }
        if isLive, let range = item.seekableTimeRanges.last?.timeRangeValue {
            if target >= range.duration.seconds - (liveBaseline ?? 18) - 3 { goLive(); return }
            seek(to: range.start.seconds + max(1, target))
        } else {
            seek(to: max(0, min(target, length - 1)))
        }
    }
    /// The station before or after this one in its group (National, Nations or Local), wrapping round.
    func neighbour(_ offset: Int) -> RadioStation? {
        guard let station else { return nil }
        let stations = RadioStation.all.filter { $0.group == station.group }
        guard let index = stations.firstIndex(of: station) else { return nil }
        return stations[(index + offset + stations.count) % stations.count]
    }
    func switchStation(by offset: Int) {
        guard let next = neighbour(offset) else { return }
        source = .live(next)
        start()
    }
    func stop() {
        saveResume(force: true)
        startTask?.cancel(); metadataTask?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }; timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }; endObserver = nil
        player.pause(); player.replaceCurrentItem(with: nil)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
    private func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        if paused { togglePause() }
    }

    // MARK: Position and metadata
    private func observeTime() {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }
    private func tick() {
        guard let item = player.currentItem else { return }
        let now = player.currentTime().seconds
        guard now.isFinite else { return }
        if isLive, let range = item.seekableTimeRanges.last?.timeRangeValue {
            elapsed = now - range.start.seconds; length = range.duration.seconds
            let distance = range.end.seconds - now
            if measureBaseline, player.timeControlStatus == .playing { liveBaseline = distance; measureBaseline = false }
            behindLive = max(0, distance - (liveBaseline ?? distance))
            if let heard = item.currentDate() { showProgramme(at: heard) }
        } else if !isLive {
            elapsed = now; length = item.duration.seconds.isFinite ? item.duration.seconds : 0
            saveResume()
        }
        let state = paused ? "paused" : player.timeControlStatus == .playing ? "playing" : "buffering"
        if state != status { status = state; publishNowPlaying() }
        if !isLive || Int(now) % 5 == 0 { publishNowPlaying() }
    }
    private func showDefaultTitles() {
        switch source {
        case .live(let station): title = station.name; subtitle = ""; image = nil
        case .episode(let episode): title = episode.displayTitle; subtitle = episode.title; image = episode.image
        }
    }
    /// Live: the programme on air at the moment being heard, which differs from "now" after rewinding.
    private func showProgramme(at date: Date) {
        guard let broadcast = broadcasts.last(where: { $0.start <= date && date < $0.end }) else { return }
        if broadcast.title != title { title = broadcast.title }
        if broadcast.subtitle != subtitle { subtitle = broadcast.subtitle }
        if broadcast.image != image { image = broadcast.image }
        if broadcast.start != programmeStart { programmeStart = broadcast.start }
        if broadcast.episodeID != programmeEpisodeID { programmeEpisodeID = broadcast.episodeID }
    }
    private func startMetadata() {
        guard let station else { return }
        metadataTask = Task {
            var round = 0
            while !Task.isCancelled {
                if round % 20 == 0 { broadcasts = await RadioSchedule.broadcasts(station) }   // every 10 minutes
                let latest = atLiveEdge ? await RadioSchedule.track(station) : nil
                guard !Task.isCancelled else { return }
                if latest != track { track = latest; publishNowPlaying() }
                round += 1
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }
    private func observeEnd(of item: AVPlayerItem) {
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, case .episode(let episode) = self.source else { return }
                Self.clearResume(episode); self.paused = true; self.publishNowPlaying()
            }
        }
    }

    // MARK: Resume (episodes)
    private static func resumeKey(_ episode: Episode) -> String { "resume-" + episode.id }
    static func resumePosition(_ episode: Episode) -> Double? {
        let value = UserDefaults.standard.double(forKey: resumeKey(episode))
        return value > 30 ? value : nil
    }
    private static func clearResume(_ episode: Episode) { UserDefaults.standard.removeObject(forKey: resumeKey(episode)) }
    private func saveResume(force: Bool = false) {
        guard case .episode(let episode) = source, force || Date().timeIntervalSince(lastResumeSave) > 5 else { return }
        lastResumeSave = Date()
        if length > 0, elapsed > 30, elapsed < length - 60 { UserDefaults.standard.set(elapsed, forKey: Self.resumeKey(episode)) }
        else if length > 0, elapsed >= length - 60 { Self.clearResume(episode) }
    }

    // MARK: System Now Playing and remote commands
    private func publishNowPlaying() {
        var info: [String: Any] = [MPMediaItemPropertyTitle: track ?? title,
                                   MPMediaItemPropertyArtist: station?.name ?? subtitle,
                                   MPNowPlayingInfoPropertyIsLiveStream: isLive,
                                   MPNowPlayingInfoPropertyPlaybackRate: paused ? 0.0 : 1.0]
        if track != nil { info[MPMediaItemPropertyAlbumTitle] = title }
        if !isLive, length > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = length
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.skipBackwardCommand.preferredIntervals = [15]; center.skipForwardCommand.preferredIntervals = [30]
        center.togglePlayPauseCommand.removeTarget(nil); center.skipBackwardCommand.removeTarget(nil); center.skipForwardCommand.removeTarget(nil)
        center.togglePlayPauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.togglePause() }; return .success }
        center.skipBackwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(-15) }; return .success }
        center.skipForwardCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.skip(30) }; return .success }
    }
}
