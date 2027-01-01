//
//  Playlist.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

// understudy:spy
/// Where playlists are kept.
public protocol PlaylistStore: Sendable {
    /// The songs of the playlist `name`.
    func songs(in name: String) async throws -> [String]
}

// understudy:spy
/// The player's screen.
@MainActor
public protocol PlayerScreen {
    /// The song shown.
    var title: String { get set }

    /// Shows `song` as playing.
    func show(_ song: String)
}
