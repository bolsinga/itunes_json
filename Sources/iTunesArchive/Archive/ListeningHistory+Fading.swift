//
//  ListeningHistory+Fading.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/21/26.
//

import Foundation

extension ListeningHistory {
  /// The probability that the range of a half-life holds it.
  static let fadeLevel = 0.95
  /// The fewest months that an album is followed for it to be fitted.
  package static let fadeMinimumMonths = 6
  /// The fewest plays that an album has in its months for it to be fitted.
  static let fadeMinimumPlays = 5.0
  /// The most times longer the end of the range of a known half-life is than its start: three
  /// doublings.
  static let fadeKnownSpread = 8.0
  /// The days of a month, on average.
  static let daysPerMonth = 365.2425 / 12

  /// How fast each album added during the history fades: its share of the plays of each month
  /// from the month it was added, fitted to a floor and a part that halves every half-life, with
  /// all of the albums fitted together. The months are the calendar months in the time zone of the
  /// policy, from the first that starts on or after the start of the history to the last that has
  /// ended by `now` and by the end of the day of the last snapshot. The undated plays are spread
  /// in, as the long run does.
  package func albumFading(now: Date = .now) -> AlbumFading {
    let level = Self.fadeLevel
    guard let counted = albumMonths(now: now, minimum: Self.fadeMinimumMonths) else {
      return AlbumFading(window: nil, level: level)
    }
    let buckets = counted.buckets
    let plays = counted.plays
    let estimated = counted.estimated
    let library = counted.library
    let added = counted.added
    let window = counted.window
    let first = window.start
    let last = window.end
    let albumCount = plays.count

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
      for bucket in from..<counted.count {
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
