import SwiftUI
import UIKit

/// Applis de musique qu'on peut lancer depuis Loop.
enum MusicApp: String, Codable, CaseIterable, Identifiable {
    case spotify, deezer, appleMusic, youtubeMusic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .spotify: "Spotify"
        case .deezer: "Deezer"
        case .appleMusic: "Apple Music"
        case .youtubeMusic: "YouTube Music"
        }
    }

    /// Adresse qui ouvre l'app si elle est installée.
    var appURL: URL {
        switch self {
        case .spotify: URL(string: "spotify://")!
        case .deezer: URL(string: "deezer://")!
        case .appleMusic: URL(string: "music://")!
        case .youtubeMusic: URL(string: "youtubemusic://")!
        }
    }

    /// Repli : le site, ou la fiche App Store de l'app.
    var webURL: URL {
        switch self {
        case .spotify: URL(string: "https://open.spotify.com")!
        case .deezer: URL(string: "https://www.deezer.com")!
        case .appleMusic: URL(string: "https://music.apple.com")!
        case .youtubeMusic: URL(string: "https://music.youtube.com")!
        }
    }

    var tint: Color {
        switch self {
        case .spotify: Color(red: 0.11, green: 0.73, blue: 0.33)
        case .deezer: Color(red: 0.64, green: 0.22, blue: 1)
        case .appleMusic: Color(red: 0.98, green: 0.18, blue: 0.28)
        case .youtubeMusic: Color(red: 0.93, green: 0.1, blue: 0.1)
        }
    }

    /// Devine l'app à partir d'un lien de partage.
    static func detect(_ link: String) -> MusicApp? {
        let l = link.lowercased()
        if l.contains("spotify") { return .spotify }
        if l.contains("deezer") || l.contains("dzr.page.link") { return .deezer }
        if l.contains("music.apple") { return .appleMusic }
        if l.contains("music.youtube") || l.contains("youtu") { return .youtubeMusic }
        return nil
    }
}

enum MusicLauncher {
    /// Ouvre la playlist si un lien est enregistré, sinon l'app choisie.
    @MainActor
    static func launch(app: MusicApp?, playlist: String) {
        let link = playlist.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: link), let scheme = url.scheme, scheme.hasPrefix("http") || scheme.hasSuffix("spotify") {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return
        }
        guard let app else { return }
        UIApplication.shared.open(app.appURL, options: [:]) { opened in
            if !opened { UIApplication.shared.open(app.webURL, options: [:], completionHandler: nil) }
        }
    }
}
