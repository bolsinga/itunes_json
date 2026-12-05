//
//  TrackMusicTests.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/4/26.
//

import Foundation
import Testing

@testable import iTunesArchive

struct TrackMusicTests {
  /// Every kind that the checks name, in other cases, with near misses and odd strings.
  private static let kinds: [String?] = [
    nil, "", " ", "MPEG audio file", "AAC audio file", "Purchased AAC audio file",
    "Apple Lossless audio file", "Matched AAC audio file", "Apple Music AAC audio file",
    "iOS Application", "iPhone app", " app", "app", "Mac App", "Audiobook", "ebook", "Book",
    "bookmark", "book\u{0301}", "MPEG-4 video file", "Video", "PDF document", "pdf", "iTunes LP",
    "iTunes Extras", "Internet audio stream", "internet Audio Stream", "QuickTime movie file",
    "quicktime movie file", "QuickTime movie files", "İ", "ǅ app",
  ]

  @Test func theBulkFilterIsTheFilterOfIsMusic() {
    var tracks = [Track]()
    var id: UInt = 0
    for kind in Self.kinds {
      for podcast in [nil, false, true] as [Bool?] {
        for tVShow in [nil, false, true] as [Bool?] {
          for album in [nil, "Voice Memos", "Album"] as [String?] {
            for trackCount in [nil, 5] as [Int?] {
              for artist in [nil, "Artist"] as [String?] {
                for totalTime in [nil, 0, 1] as [Int?] {
                  for trackType in [nil, "Remote", "File"] as [String?] {
                    id += 1
                    tracks.append(
                      Track(
                        album: album, artist: artist, kind: kind, name: "Song \(id)",
                        persistentID: id, podcast: podcast, totalTime: totalTime,
                        trackCount: trackCount, trackType: trackType, tVShow: tVShow))
                  }
                }
              }
            }
          }
        }
      }
    }
    #expect(tracks.count > 20_000)

    let expected = tracks.filter(\.isMusic)
    // So that they are not the same for having everything or nothing in them.
    #expect(expected.count > 0 && expected.count < tracks.count)
    #expect(tracks.music.map(\.persistentID) == expected.map(\.persistentID))
  }

  private func track(
    kind: String? = "MPEG audio file", artist: String? = "Artist", albumArtist: String? = nil,
    podcast: Bool? = nil, tVShow: Bool? = nil, album: String? = "Album", trackCount: Int? = 5,
    totalTime: Int? = 1000, trackType: String? = nil
  ) -> Track {
    Track(
      album: album, albumArtist: albumArtist, artist: artist, kind: kind, name: "Song",
      persistentID: 1, podcast: podcast, totalTime: totalTime, trackCount: trackCount,
      trackType: trackType, tVShow: tVShow)
  }

  @Test func musicIsATrackThatIsNotOneOfTheOtherThings() {
    #expect(track().isMusic)
    #expect(track(kind: "AAC audio file").isMusic)
    #expect(track(kind: "Purchased AAC audio file").isMusic)
    // The artist can be the album artist.
    #expect(track(artist: nil, albumArtist: "Band").isMusic)
    #expect(track(kind: nil, totalTime: 1000, trackType: "Remote").isMusic)

    #expect(!track(podcast: true).isMusic)
    #expect(track(podcast: false).isMusic)
    #expect(!track(tVShow: true).isMusic)
    #expect(!track(artist: nil, albumArtist: nil).isMusic)
    #expect(!track(kind: "AAC audio file", album: "Voice Memos", trackCount: nil).isMusic)
    #expect(track(kind: "AAC audio file", album: "Voice Memos", trackCount: 3).isMusic)
    // A track of Music that is not there: no kind, no time, and a remote one.
    #expect(!track(kind: nil, totalTime: 0, trackType: "Remote").isMusic)
  }

  @Test func theKindsThatAreNotMusicAreNotMusic() {
    for kind in [
      "iOS Application", "iPhone app", "Audiobook", "Book", "MPEG-4 video file", "Video",
      "PDF document", "iTunes LP", "iTunes Extras", "Internet audio stream",
      "QuickTime movie file", "quicktime movie file",
    ] {
      #expect(!track(kind: kind).isMusic, "\(kind)")
    }
  }

  @Test func theKindOfAMissingKindAndAnEmptyOneIsTheSame() {
    #expect(Track.isMusicKind(nil) == Track.isMusicKind(""))
    #expect(Track.isMusicKind("MPEG audio file"))
    #expect(!Track.isMusicKind("MPEG-4 video file"))
    #expect(!Track.isMusicKind("QuickTime movie file"))
  }

  @Test func theBulkFilterKeepsTheOrderAndTheDuplicates() {
    func track(_ id: UInt, kind: String?) -> Track {
      Track(artist: "A", kind: kind, name: "Song", persistentID: id)
    }
    let tracks = [
      track(3, kind: "MPEG audio file"), track(1, kind: "Video"), track(3, kind: "MPEG audio file"),
      track(2, kind: nil), track(9, kind: "AAC audio file"),
    ]
    #expect(tracks.music.map(\.persistentID) == [3, 3, 2, 9])
    #expect([Track]().music.isEmpty)
  }
}
