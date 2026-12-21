//
//  ListeningHistory+Fading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

/// How fast an album fades after it is added (RFC 0008, Step 5).
public struct AlbumFade: Sendable, Hashable, Identifiable {
  /// The index of the album in the albums of the history.
  public var id: Int
  public var title: String
  /// For an album that is not a compilation.
  public var artist: String?
  /// When its first song was added.
  public var added: Date
  /// The months it is followed, from the month it was added.
  public var months: Int
  /// Its plays in them, dated and estimated.
  public var plays: Double
  /// The months for its share of the plays to fall halfway to its floor: the middle of its range.
  public var halfLife: Double
  /// The range of the half-life, which holds it with the probability of `AlbumFading.level`.
  public var range: ClosedRange<Double>
  /// Where it settles, as a share of where it started: the floor over the floor and the part that
  /// fades, at the middle half-life.
  public var settles: Double
  /// Its share of the plays of each month that it is followed, or nil for a month with no plays
  /// in the library.
  public var shares: [Double?]
  /// The share of the curve for the same months.
  public var fitted: [Double?]

  public init(
    id: Int, title: String, artist: String? = nil, added: Date, months: Int, plays: Double,
    halfLife: Double, range: ClosedRange<Double>, settles: Double, shares: [Double?] = [],
    fitted: [Double?] = []
  ) {
    self.id = id
    self.title = title
    self.artist = artist
    self.added = added
    self.months = months
    self.plays = plays
    self.halfLife = halfLife
    self.range = range
    self.settles = settles
    self.shares = shares
    self.fitted = fitted
  }

  /// Whether the half-life is known: its range ends before the months the album is followed, since
  /// a half-life longer than that cannot be told from one that is longer still, and is within
  /// `ListeningHistory.fadeKnownSpread` times from end to end.
  public var isKnown: Bool {
    range.upperBound <= Double(months)
      && range.upperBound <= ListeningHistory.fadeKnownSpread * range.lowerBound
  }
}

/// How fast the albums added during the history fade.
public struct AlbumFading: Sendable, Hashable {
  /// The months that are counted, or nil when there are none.
  public var window: DateInterval?
  /// The probability that a range holds its half-life.
  public var level: Double
  /// The middle half-life of the prior that the albums are fitted with, a typical album's.
  public var typicalHalfLife: Double?
  /// The share, 0 to 1, of the plays of the albums that are estimated.
  public var estimatedShare: Double
  /// The albums that are fitted, the most played first.
  public var albums: [AlbumFade]
  /// The albums with plays that were added before the months, so their start is not seen.
  public var addedBefore: Int
  /// The albums added during the months with too few months or plays to fit.
  public var tooFew: Int

  public init(
    window: DateInterval?, level: Double, typicalHalfLife: Double? = nil,
    estimatedShare: Double = 0, albums: [AlbumFade] = [], addedBefore: Int = 0, tooFew: Int = 0
  ) {
    self.window = window
    self.level = level
    self.typicalHalfLife = typicalHalfLife
    self.estimatedShare = estimatedShare
    self.albums = albums
    self.addedBefore = addedBefore
    self.tooFew = tooFew
  }
}

extension ListeningHistory {
  /// The probability that the range of a half-life holds it.
  public static let fadeLevel = 0.95
  /// The fewest months that an album is followed for it to be fitted.
  public static let fadeMinimumMonths = 6
  /// The fewest plays that an album has in its months for it to be fitted.
  public static let fadeMinimumPlays = 5.0
  /// The most times longer the end of the range of a known half-life is than its start: three
  /// doublings.
  public static let fadeKnownSpread = 8.0
  /// The days of a month, on average.
  static let daysPerMonth = 365.2425 / 12

  /// How fast each album added during the history fades: its share of the plays of each month
  /// from the month it was added, fitted to a floor and a part that halves every half-life, with
  /// all of the albums fitted together. The months are the calendar months in the time zone of the
  /// policy, from the first that starts on or after the start of the history to the last that has
  /// ended by `now` and by the end of the day of the last snapshot. The undated plays are spread
  /// in, as the long run does.
  public func albumFading(now: Date = .now) -> AlbumFading {
    let calendar = calendar
    let level = Self.fadeLevel
    let end = min(calendar.startOfDay(for: now), endOfLastSnapshot(in: calendar) ?? .distantFuture)
    guard let historyStart = policy.since == .distantPast ? dates.first : policy.since,
      historyStart < end
    else { return AlbumFading(window: nil, level: level) }
    var months = [Date]()
    var month = calendar.dateInterval(of: .month, for: historyStart)?.start ?? historyStart
    if month < historyStart, let next = calendar.date(byAdding: .month, value: 1, to: month) {
      month = next
    }
    while let next = calendar.date(byAdding: .month, value: 1, to: month), next <= end {
      months.append(month)
      month = next
    }
    guard let first = months.first, months.count >= Self.fadeMinimumMonths else {
      return AlbumFading(window: nil, level: level)
    }
    let last = month
    let window = DateInterval(start: first, end: last)

    let albumCount = itemCount(of: .album)
    let buckets = EstimateBuckets(starts: months + [last])
    var plays = Array(repeating: [Double](repeating: 0, count: months.count), count: albumCount)
    var estimated = Array(repeating: 0.0, count: albumCount)
    var library = [Double](repeating: 0, count: months.count)
    let spans = spans(in: calendar)
    for row in firstRow(notBefore: first)..<count {
      let album = key(of: songIndices[row], by: .album)
      let inside = dates[row] < last
      if inside {
        let bucket = buckets.index(of: dates[row])
        plays[album][bucket] += 1
        library[bucket] += 1
      }
      let others = Double(self.plays[row] - 1)
      guard others > 0 else { continue }
      if let span = spans[row] {
        buckets.spread(others, over: span) { bucket, share in
          plays[album][bucket] += share
          library[bucket] += share
          estimated[album] += share
        }
      } else if inside {
        let bucket = buckets.index(of: dates[row])
        plays[album][bucket] += others
        library[bucket] += others
        estimated[album] += others
      }
    }

    // When each album's first song was added.
    var added = [Date?](repeating: nil, count: albumCount)
    for song in songs.indices {
      guard let date = songs[song].added else { continue }
      let album = key(of: song, by: .album)
      if added[album].map({ date < $0 }) ?? true { added[album] = date }
    }

    let monthLength = Self.daysPerMonth * 86_400
    var followed = [(album: Int, from: Int, months: FadeFit.Months, plays: Double)]()
    var addedBefore = 0
    var tooFew = 0
    for album in 0..<albumCount {
      let total = plays[album].reduce(0, +)
      guard total > 0, let date = added[album], date < last else { continue }
      guard date >= first else {
        addedBefore += 1
        continue
      }
      let from = buckets.index(of: date)
      var fit = FadeFit.Months(plays: [], exposure: [], ages: [])
      var albumPlays = 0.0
      for bucket in from..<months.count {
        let start = max(buckets.starts[bucket], date)
        let stop = buckets.starts[bucket + 1]
        let length = stop.timeIntervalSince(buckets.starts[bucket])
        let part = stop.timeIntervalSince(start) / length
        let middle = start.addingTimeInterval(stop.timeIntervalSince(start) / 2)
        fit.plays.append(plays[album][bucket])
        fit.exposure.append(library[bucket] * part)
        fit.ages.append(middle.timeIntervalSince(date) / monthLength)
        albumPlays += plays[album][bucket]
      }
      guard fit.plays.count >= Self.fadeMinimumMonths, albumPlays >= Self.fadeMinimumPlays else {
        tooFew += 1
        continue
      }
      followed.append((album, from, fit, albumPlays))
    }
    guard !followed.isEmpty else {
      return AlbumFading(window: window, level: level, addedBefore: addedBefore, tooFew: tooFew)
    }

    let fits = FadeFit.fitTogether(followed.map(\.months), level: level)
    var albums = [AlbumFade]()
    for (entry, result) in zip(followed, fits.results) {
      let curve = result.curve
      let start = curve.start + curve.floor
      var shares = [Double?]()
      var fitted = [Double?]()
      for month in entry.months.plays.indices {
        let exposure = entry.months.exposure[month]
        guard exposure > 0 else {
          shares.append(nil)
          fitted.append(nil)
          continue
        }
        shares.append(entry.months.plays[month] / exposure)
        let decay = exp(-M_LN2 * entry.months.ages[month] / result.curveHalfLife)
        fitted.append(curve.start * decay + curve.floor)
      }
      let shown = item(at: entry.album, plays: 0, by: .album)
      albums.append(
        AlbumFade(
          id: entry.album, title: shown.title, artist: shown.artist,
          added: added[entry.album] ?? first, months: entry.months.plays.count,
          plays: entry.plays, halfLife: result.halfLife, range: result.range,
          settles: start > 0 ? curve.floor / start : 0, shares: shares, fitted: fitted))
    }
    albums.sort {
      if $0.plays != $1.plays { return $0.plays > $1.plays }
      if $0.title != $1.title { return $0.title < $1.title }
      return $0.id < $1.id
    }
    let fittedPlays = followed.reduce(0) { $0 + $1.plays }
    let fittedEstimated = followed.reduce(0) { $0 + estimated[$1.album] }
    return AlbumFading(
      window: window, level: level, typicalHalfLife: fits.typical,
      estimatedShare: fittedPlays > 0 ? fittedEstimated / fittedPlays : 0, albums: albums,
      addedBefore: addedBefore, tooFew: tooFew)
  }
}
