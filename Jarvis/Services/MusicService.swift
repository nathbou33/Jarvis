import Foundation
import MediaPlayer
import Observation
import UIKit

/// Music apps Titan can open. Apple Music can also be controlled from inside the app.
enum MusicApp: String, CaseIterable, Identifiable {
    case appleMusic, spotify, deezer, youtubeMusic, soundcloud
    var id: String { rawValue }

    var name: String {
        switch self {
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        case .deezer: "Deezer"
        case .youtubeMusic: "YouTube Music"
        case .soundcloud: "SoundCloud"
        }
    }

    var url: URL? {
        switch self {
        case .appleMusic: URL(string: "music://")
        case .spotify: URL(string: "spotify://")
        case .deezer: URL(string: "deezer://")
        case .youtubeMusic: URL(string: "youtubemusic://")
        case .soundcloud: URL(string: "soundcloud://")
        }
    }

    /// App Store page when the app is not installed.
    var storeURL: URL? {
        switch self {
        case .appleMusic: URL(string: "https://apps.apple.com/app/id1108187390")
        case .spotify: URL(string: "https://apps.apple.com/app/id324684580")
        case .deezer: URL(string: "https://apps.apple.com/app/id292738169")
        case .youtubeMusic: URL(string: "https://apps.apple.com/app/id1017492454")
        case .soundcloud: URL(string: "https://apps.apple.com/app/id336353151")
        }
    }

    var symbol: String { self == .appleMusic ? "music.note" : "headphones" }
}

/// Music during the workout: opens the user's app and, with Apple Music, plays the workout playlist and controls it.
@Observable
final class MusicService {
    static let shared = MusicService()
    static let appKey = "jarvis.musicApp"
    static let playlistKey = "jarvis.musicPlaylist"
    static let autoKey = "jarvis.musicAuto"

    private(set) var title = ""
    private(set) var artist = ""
    private(set) var isPlaying = false
    private(set) var authorized = MPMediaLibrary.authorizationStatus() == .authorized

    /// Stored (not read from UserDefaults each time) so the views follow a change.
    var app: MusicApp = MusicApp(rawValue: UserDefaults.standard.string(forKey: MusicService.appKey) ?? "") ?? .spotify {
        didSet { UserDefaults.standard.set(app.rawValue, forKey: Self.appKey) }
    }

    private var player: MPMusicPlayerController { .systemMusicPlayer }

    // MARK: Opening apps

    func open(_ app: MusicApp? = nil, completion: ((Bool) -> Void)? = nil) {
        let a = app ?? self.app
        guard let url = a.url else { return }
        UIApplication.shared.open(url) { ok in
            if !ok, let store = a.storeURL { UIApplication.shared.open(store) }
            completion?(ok)
        }
    }

    // MARK: Apple Music

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        MPMediaLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                self.authorized = status == .authorized
                done(self.authorized)
            }
        }
    }

    /// Playlists of the Music app library.
    func playlists() -> [(id: UInt64, name: String, count: Int)] {
        guard authorized else { return [] }
        let lists = (MPMediaQuery.playlists().collections ?? []).compactMap { $0 as? MPMediaPlaylist }
        return lists.map { (id: $0.persistentID, name: $0.name ?? "Playlist", count: $0.count) }
    }

    var playlistID: UInt64? {
        get { (UserDefaults.standard.object(forKey: Self.playlistKey) as? NSNumber)?.uint64Value }
        set { UserDefaults.standard.set(newValue.map { NSNumber(value: $0) }, forKey: Self.playlistKey) }
    }

    /// Plays the workout playlist (Apple Music) or opens the chosen app.
    func startWorkoutMusic() {
        guard UserDefaults.standard.bool(forKey: Self.autoKey) else { return }
        if app == .appleMusic, authorized, let id = playlistID { playPlaylist(id) } else { open() }
    }

    func playPlaylist(_ id: UInt64) {
        let query = MPMediaQuery.playlists()
        query.addFilterPredicate(MPMediaPropertyPredicate(value: NSNumber(value: id), forProperty: MPMediaPlaylistPropertyPersistentID))
        guard let list = query.collections?.first, !list.items.isEmpty else { return }
        player.setQueue(with: list)
        player.shuffleMode = .songs
        player.play()
        refresh()
    }

    func togglePlay() {
        if player.playbackState == .playing { player.pause() } else { player.play() }
        refresh()
    }

    func next() { player.skipToNextItem(); refresh() }
    func previous() { player.skipToPreviousItem(); refresh() }

    /// Reads what the Music app is playing.
    func refresh() {
        guard authorized else { return }
        let item = player.nowPlayingItem
        title = item?.title ?? ""
        artist = item?.artist ?? ""
        isPlaying = player.playbackState == .playing
    }
}
