//
//  Track.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 7/24/20.
//

import Foundation

package struct Track: Codable, Hashable, Sendable {
  package var album: String? = nil  // "Album"
  package var albumArtist: String? = nil  // "Album Artist"
  package var albumRating: Int? = nil  // "Album Rating"
  package var albumRatingComputed: Bool? = nil  // "Album Rating Computed"
  package var artist: String? = nil  // "Artist"
  //    var artworkCount : UInt? = nil // "Artwork Count"
  package var bitRate: Int? = nil  // "Bit Rate"
  package var bPM: Int? = nil  // "BPM"
  package var comments: String? = nil  // "Comments"
  package var compilation: Bool? = nil  // "Compilation"
  package var composer: String? = nil  // "Composer"
  package var contentRating: String? = nil  // "Content Rating"
  package var dateAdded: String? = nil  // "Date Added"
  package var dateModified: String? = nil  // "Date Modified"
  package var disabled: Bool? = nil  // "Disabled"
  package var discCount: Int? = nil  // "Disc Count"
  package var discNumber: Int? = nil  // "Disc Number"
  package var episode: String? = nil  // "Episode"
  package var episodeOrder: Int? = nil  // "Episode Order"
  package var explicit: Bool? = nil  // "Explicit"
  package var genre: String? = nil  // "Genre"
  package var grouping: String? = nil  // "Grouping"
  package var hasVideo: Bool? = nil  // "Has Video"
  package var hD: Bool? = nil  // "HD"
  package var kind: String? = nil  // "Kind"
  package var location: String? = nil  // "Location"
  package var movie: Bool? = nil  // "Movie"
  package var musicVideo: Bool? = nil  // "Music Video"
  package var name: String  // "Name"
  package var partOfGaplessAlbum: Bool? = nil  // "Part Of Gapless Album"
  package var persistentID: UInt  // "Persistent ID"
  package var playCount: Int? = nil  // "Play Count"
  package var playDateUTC: String? = nil  // "Play Date UTC"
  package var podcast: Bool? = nil  // "Podcast"
  package var protected: Bool? = nil  // "Protected"
  package var purchased: Bool? = nil  // "Purchased"
  package var rating: Int? = nil  // "Rating"
  package var ratingComputed: Bool? = nil  // "Rating Computed"
  package var releaseDate: String? = nil  // "Release Date"
  package var sampleRate: Int? = nil  // "Sample Rate"
  package var season: Int? = nil  // "Season"
  package var series: String? = nil  // "Series"
  package var size: UInt64? = nil  // "Size"
  package var skipCount: Int? = nil  // "Skip Count"
  package var skipDate: String? = nil  // "Skip Date"
  package var sortAlbum: String? = nil  // "Sort Album"
  package var sortAlbumArtist: String? = nil  // "Sort Album Artist"
  package var sortArtist: String? = nil  // "Sort Artist"
  package var sortComposer: String? = nil  // "Sort Composer"
  package var sortName: String? = nil  // "Sort Name"
  package var sortSeries: String? = nil  // "Sort Series"
  package var totalTime: Int? = nil  // "Total Time"
  package var trackCount: Int? = nil  // "Track Count"
  package var trackNumber: Int? = nil  // "Track Number"
  package var trackType: String? = nil  // "Track Type"
  package var tVShow: Bool? = nil  // "TV Show"
  package var unplayed: Bool? = nil  // "Unplayed"
  package var videoHeight: Int? = nil  // "Video Height"
  package var videoWidth: Int? = nil  // "Video Width"
  package var year: Int? = nil  // "Year"
  package var isrc: String?  // https://en.wikipedia.org/wiki/International_Standard_Recording_Code

  /// Spelled out, because the memberwise initializer is `internal`, and `iTunes` builds `Track`s too.
  package init(
    album: String? = nil,
    albumArtist: String? = nil,
    albumRating: Int? = nil,
    albumRatingComputed: Bool? = nil,
    artist: String? = nil,
    bitRate: Int? = nil,
    bPM: Int? = nil,
    comments: String? = nil,
    compilation: Bool? = nil,
    composer: String? = nil,
    contentRating: String? = nil,
    dateAdded: String? = nil,
    dateModified: String? = nil,
    disabled: Bool? = nil,
    discCount: Int? = nil,
    discNumber: Int? = nil,
    episode: String? = nil,
    episodeOrder: Int? = nil,
    explicit: Bool? = nil,
    genre: String? = nil,
    grouping: String? = nil,
    hasVideo: Bool? = nil,
    hD: Bool? = nil,
    kind: String? = nil,
    location: String? = nil,
    movie: Bool? = nil,
    musicVideo: Bool? = nil,
    name: String,
    partOfGaplessAlbum: Bool? = nil,
    persistentID: UInt,
    playCount: Int? = nil,
    playDateUTC: String? = nil,
    podcast: Bool? = nil,
    protected: Bool? = nil,
    purchased: Bool? = nil,
    rating: Int? = nil,
    ratingComputed: Bool? = nil,
    releaseDate: String? = nil,
    sampleRate: Int? = nil,
    season: Int? = nil,
    series: String? = nil,
    size: UInt64? = nil,
    skipCount: Int? = nil,
    skipDate: String? = nil,
    sortAlbum: String? = nil,
    sortAlbumArtist: String? = nil,
    sortArtist: String? = nil,
    sortComposer: String? = nil,
    sortName: String? = nil,
    sortSeries: String? = nil,
    totalTime: Int? = nil,
    trackCount: Int? = nil,
    trackNumber: Int? = nil,
    trackType: String? = nil,
    tVShow: Bool? = nil,
    unplayed: Bool? = nil,
    videoHeight: Int? = nil,
    videoWidth: Int? = nil,
    year: Int? = nil,
    isrc: String? = nil
  ) {
    self.album = album
    self.albumArtist = albumArtist
    self.albumRating = albumRating
    self.albumRatingComputed = albumRatingComputed
    self.artist = artist
    self.bitRate = bitRate
    self.bPM = bPM
    self.comments = comments
    self.compilation = compilation
    self.composer = composer
    self.contentRating = contentRating
    self.dateAdded = dateAdded
    self.dateModified = dateModified
    self.disabled = disabled
    self.discCount = discCount
    self.discNumber = discNumber
    self.episode = episode
    self.episodeOrder = episodeOrder
    self.explicit = explicit
    self.genre = genre
    self.grouping = grouping
    self.hasVideo = hasVideo
    self.hD = hD
    self.kind = kind
    self.location = location
    self.movie = movie
    self.musicVideo = musicVideo
    self.name = name
    self.partOfGaplessAlbum = partOfGaplessAlbum
    self.persistentID = persistentID
    self.playCount = playCount
    self.playDateUTC = playDateUTC
    self.podcast = podcast
    self.protected = protected
    self.purchased = purchased
    self.rating = rating
    self.ratingComputed = ratingComputed
    self.releaseDate = releaseDate
    self.sampleRate = sampleRate
    self.season = season
    self.series = series
    self.size = size
    self.skipCount = skipCount
    self.skipDate = skipDate
    self.sortAlbum = sortAlbum
    self.sortAlbumArtist = sortAlbumArtist
    self.sortArtist = sortArtist
    self.sortComposer = sortComposer
    self.sortName = sortName
    self.sortSeries = sortSeries
    self.totalTime = totalTime
    self.trackCount = trackCount
    self.trackNumber = trackNumber
    self.trackType = trackType
    self.tVShow = tVShow
    self.unplayed = unplayed
    self.videoHeight = videoHeight
    self.videoWidth = videoWidth
    self.year = year
    self.isrc = isrc
  }
}
