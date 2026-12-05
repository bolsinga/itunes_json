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
  /// What `isMusic` was before the part of the kind was moved out, to compare with.
  private func frozenIsMusic(_ track: Track) -> Bool {
    if let podcast = track.podcast, podcast { return false }
    if track.trackCount == nil && track.album != nil && track.kind != nil
      && track.album == "Voice Memos" && track.kind == "AAC audio file"
    {
      return false
    }
    if let tVShow = track.tVShow, tVShow { return false }

    let kind: String = track.kind?.lowercased() ?? ""
    guard !kind.contains(" app") else { return false }
    guard !kind.contains("book") else { return false }
    guard !kind.contains("video") else { return false }
    guard !kind.contains("pdf") else { return false }
    guard !kind.contains("itunes lp") else { return false }
    guard !kind.contains("itunes extras") else { return false }
    guard !kind.contains("internet audio stream") else { return false }
    guard kind != "quicktime movie file" else { return false }
    guard track.artistName != nil else { return false }
    if track.kind == nil, let totalTime = track.totalTime, totalTime == 0,
      let trackType = track.trackType, trackType == "Remote"
    {
      return false
    }
    return true
  }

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

    let oracle = tracks.filter { frozenIsMusic($0) }
    #expect(oracle.count > 0 && oracle.count < tracks.count)
    #expect(tracks.music.map(\.persistentID) == oracle.map(\.persistentID))
    #expect(tracks.filter(\.isMusic).map(\.persistentID) == oracle.map(\.persistentID))
    // One by one, so a difference names the track.
    let different = tracks.filter { $0.isMusic != frozenIsMusic($0) }.prefix(3).map {
      "\($0.kind ?? "nil") \($0.persistentID)"
    }
    #expect(different.isEmpty, "\(different)")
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
