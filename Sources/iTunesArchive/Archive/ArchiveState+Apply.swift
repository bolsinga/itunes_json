//
//  ArchiveState+Apply.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 11/27/26.
//

import Foundation

extension ArchiveState {
  /// Applies one snapshot. A rebuild applies every snapshot oldest first, and an update applies
  /// the newest one to the state the earlier ones left, so both give the same changes.
  ///
  /// The caller gives the snapshots in tag order and does not give one twice.
  ///
  /// This is `prepare`, `fold` and `finish` one after the other. A caller that can do more than
  /// one thing at once stages the snapshots ahead (`StagedSnapshot`), which is all of `prepare`
  /// that does not read the state.
  package mutating func apply(_ snapshot: Tag<[Track]>) -> SnapshotChanges {
    let prepared = prepare(snapshot)
    let folded = fold(prepared)
    return finish(prepared, folded, albumFindings: prepared.albumFindings)
  }

  /// What `prepare` leaves for `fold` and `finish`.
  package struct PreparedSnapshot: Sendable {
    fileprivate let tag: String
    package let reduction: CatalogReduction
    /// Of the tracks of `reduction`.
    package let albumFindings: [AlbumFinding]
    /// Of the tracks of `reduction`.
    package let catalog: CatalogRows
  }

  /// What `fold` leaves for `finish`.
  package struct FoldedSnapshot {
    fileprivate var folded: Folded
    fileprivate var dateAddedFindings: [(Finding, String)]
    fileprivate var newAdded: [DateRow]
    fileprivate var newReleased: [DateRow]
    fileprivate var dateAddedChanges: [DateAddedChangeRow]
    fileprivate var linked: [SuccessorRow]
  }

  /// The first step of `apply`: the music of the snapshot, reduced to valid tracks, which the
  /// state has to say. The album findings are of the tracks it leaves.
  package mutating func prepare(_ snapshot: Tag<[Track]>) -> PreparedSnapshot {
    prepare(StagedSnapshot(snapshot))
  }

  /// The first step of `apply` for a snapshot that is staged.
  package mutating func prepare(_ staged: StagedSnapshot) -> PreparedSnapshot {
    var reduction = staged.reduction
    var albumFindings = staged.albumFindings
    var catalog = staged.catalog

    // A number that is invalid here but was valid before keeps its newest valid value. Most
    // snapshots have nothing to fill in, and then the reduction is the one that was staged.
    if let snapshot = staged.snapshot,
      staged.incomplete.contains(where: { $0.filledFromValid(attributes[$0.persistentID]) != $0 })
    {
      let patched = snapshot.item.music.map { $0.filledFromValid(attributes[$0.persistentID]) }
      reduction = CatalogReduction(Tag(tag: staged.tag, item: patched))
      albumFindings = reduction.tracks.albumFindings
      catalog = CatalogRows(tracks: reduction.tracks)
    }
    for track in reduction.entries {
      attributes[track.persistentID] = CatalogAttributes.newestValid(
        oldestFirst: [
          attributes[track.persistentID] ?? CatalogAttributes(), CatalogAttributes(track),
        ]
      )
    }
    return PreparedSnapshot(
      tag: staged.tag, reduction: reduction, albumFindings: albumFindings, catalog: catalog)
  }

  /// The second step of `apply`: each valid track, in order, which is the work that changes the
  /// state. It does not read the album findings.
  package mutating func fold(_ prepared: PreparedSnapshot) -> FoldedSnapshot {
    let tag = prepared.tag
    let reduction = prepared.reduction

    // A track that is not valid yet is kept, until it is.
    let invalidIDs = Set(reduction.invalid.map(\.persistentID))
    for track in reduction.entries where invalidIDs.contains(track.persistentID) {
      keepPending(track, tag: tag)
    }

    var folded = Folded()
    var dateAddedFindings = [(Finding, String)]()
    var newAdded = [DateRow]()
    var newReleased = [DateRow]()
    var dateAddedChanges = [DateAddedChangeRow]()

    for track in reduction.tracks {
      let id = track.persistentID
      lastSeen[id] = tag
      setKey(
        SongKey(
          artist: track.artistName?.name ?? "", album: track.album ?? "", name: track.songName.name,
          discNumber: track.albumDiscNumber, trackNumber: track.trackNumber ?? 0), of: id)

      // What the track showed while it was not valid happened first.
      let waiting = pending.removeValue(forKey: id)
      if let waiting {
        if added[id] == nil, let date = waiting.added {
          added[id] = date
          newAdded.append(DateRow(persistentID: id, date: date))
        }
        if released[id] == nil, let date = waiting.released {
          released[id] = date
          newReleased.append(DateRow(persistentID: id, date: date))
        }
      }

      if let date = track.dateAdded, !date.isEmpty {
        if let first = added[id] {
          if first.differsBeyondQuirk(from: date), isNewDateAddedChange(date, of: id) {
            let adopt = track.isPurchased && !hasPlay(of: id, before: date)
            dateAddedChanges.append(
              DateAddedChangeRow(
                persistentID: id, tag: tag, kept: first,
                previous: lastDateAddedChange(of: id) ?? first,
                now: date, dateModified: track.dateModified ?? "", kind: track.kind ?? "",
                trackType: track.trackType ?? "", adopted: adopt))
            dateAddedFindings.append(
              (
                .timeline(
                  TimelineFinding(
                    persistentID: id, code: .dateAddedChanged,
                    detail: "kept \(first), now \(date)")), tag
              ))
            // Music fixes the date added of what it sold, so the latest one is the one to keep,
            // unless the song was played before it, which is a reset and not a fix.
            if adopt {
              added[id] = date
              newAdded.append(DateRow(persistentID: id, date: date))
            }
          }
        } else {
          added[id] = date
          newAdded.append(DateRow(persistentID: id, date: date))
        }
      }
      if let date = track.releaseDate, !date.isEmpty, released[id] == nil {
        released[id] = date
        newReleased.append(DateRow(persistentID: id, date: date))
      }

      for observation in waiting?.observations ?? [] {
        fold(
          PlayObservation(count: observation.count, date: observation.date), of: id,
          tag: observation.tag, into: &folded)
      }
      fold(
        PlayObservation(count: track.playCount ?? 0, date: track.playDateUTC), of: id, tag: tag,
        into: &folded)

      // Music's own count, which the derived total can be higher than.
      let count = track.playCount ?? 0
      if musicCounts[id, default: 0] != count {
        musicCounts[id] = count == 0 ? nil : count
        folded.musicCounts[id] = count
      }
    }

    let linked = linkSuccessors(tag: tag, into: &folded)
    return FoldedSnapshot(
      folded: folded, dateAddedFindings: dateAddedFindings, newAdded: newAdded,
      newReleased: newReleased, dateAddedChanges: dateAddedChanges, linked: linked)
  }

  /// The last step of `apply`: the findings, in the order they are written to the archive (the
  /// catalog's, the album's, the date added's, and then the plays'), and the changes.
  package mutating func finish(
    _ prepared: PreparedSnapshot, _ folded: FoldedSnapshot, albumFindings: [AlbumFinding]
  ) -> SnapshotChanges {
    let tag = prepared.tag
    let reduction = prepared.reduction
    var findings = reduction.findings.map { (Finding.catalog($0), tag) }
    findings += albumFindings.map { (.album($0), tag) }
    findings += folded.dateAddedFindings

    let records = record(findings + folded.folded.findings, tag: tag)
    return SnapshotChanges(
      tag: tag, catalog: prepared.catalog, plays: folded.folded.plays, successors: folded.linked,
      dateAddedChanges: folded.dateAddedChanges,
      playStates: folded.folded.states,
      musicCounts: folded.folded.musicCounts,
      added: folded.newAdded, released: folded.newReleased, findings: records,
      activeOtherFindings: activeOtherFindings.sorted {
        ($0.code, $0.detail) < ($1.code, $1.detail)
      },
      partialAttributes: attributes.filter { lastSeen[$0.key] == nil }, pending: pending)
  }

  /// The rows and findings that folding observations gives.
  fileprivate struct Folded {
    var plays = [PlayRow]()
    var states = [UInt: PlayState]()
    var musicCounts = [UInt: Int]()
    var findings = [(Finding, String)]()
  }

  /// Folds one observation of a song that was made at `tag`.
  private mutating func fold(
    _ observation: PlayObservation, of id: UInt, tag: String, into folded: inout Folded
  ) {
    let before = playStates[id]
    let step = foldPlayObservation(before, observation)
    if step.state != before {
      playStates[id] = step.state
      if let state = step.state { folded.states[id] = state }
    }
    if let play = step.play {
      let total = playTotals[id, default: 0] + play.delta
      playTotals[id] = total
      lastPlayDates[id] = play.date
      noteFirstPlay(at: play.date, of: id)
      folded.plays.append(
        PlayRow(persistentID: id, date: play.date, delta: play.delta, count: total, tag: tag))
      if let owner = playDateOwners[play.date], owner != id {
        sharedPlayDates[play.date, default: []].formUnion([owner, id])
        folded.findings.append(
          (
            .timeline(
              TimelineFinding(
                persistentID: id, code: .sharedPlayDate,
                detail: "\(play.date) is also a play date of \(owner)")), tag
          ))
      } else {
        playDateOwners[play.date] = id
      }
      notePlayBeforeAdded(of: id, at: play.date, tag: tag, into: &folded)
    }
    if let finding = step.finding {
      folded.findings.append((.play(persistentID: id, finding), tag))
    }
  }

  /// Keeps the track a song is, and which songs are the same track.
  private mutating func setKey(_ key: SongKey, of id: UInt) {
    let old = songKeys[id]
    guard old != key else { return }
    if let old {
      keyMembers[old]?.remove(id)
      if keyMembers[old]?.isEmpty == true { keyMembers[old] = nil }
    }
    songKeys[id] = key
    keyMembers[key, default: []].insert(id)
  }

  /// Links each song that is gone to the song that replaced it, when the track has one song in the
  /// library and others that are not. The replacement continues the plays of the song, unless they
  /// are a copy: the date of the song's last play is a play date of the replacement too. A track that has
  /// more than one song in the library is left alone, because there is no newest one.
  ///
  /// The plays are added to `plays` as a row of the replacement, dated as the song's last play.
  private mutating func linkSuccessors(tag: String, into folded: inout Folded) -> [SuccessorRow] {
    var linked = [SuccessorRow]()
    let groups = keyMembers.values.filter { $0.count > 1 }.sorted { $0.min() ?? 0 < $1.min() ?? 0 }
    for members in groups {
      let current = members.filter { lastSeen[$0] == tag }
      guard current.count == 1, let successor = current.first else { continue }
      for id in members.sorted() where lastSeen[id] != tag && successors[id] == nil {
        successors[id] = successor
        var carried = 0
        let total = playTotals[id, default: 0]
        if total > 0, let date = lastPlayDates[id],
          playDateOwners[date] != successor, sharedPlayDates[date]?.contains(successor) != true
        {
          carried = total
          let count = playTotals[successor, default: 0] + carried
          playTotals[successor] = count
          lastPlayDates[successor] = date
          noteFirstPlay(at: date, of: successor)
          // The successor has a play at the date now, as the song has.
          sharedPlayDates[date, default: []].formUnion([playDateOwners[date] ?? id, successor])
          folded.plays.append(
            PlayRow(persistentID: successor, date: date, delta: carried, count: count, tag: tag))
          notePlayBeforeAdded(of: successor, at: date, tag: tag, into: &folded)
        }
        linked.append(
          SuccessorRow(persistentID: id, successor: successor, tag: tag, carried: carried))
      }
    }
    return linked
  }

  /// Writes a `playBeforeAdded` finding, once for a song, for a play that is dated more than a day
  /// before the date added. It is a sign that the date added was reset, or that the plays came from
  /// another ID of the same track. The date added stays as it is.
  private mutating func notePlayBeforeAdded(
    of id: UInt, at date: String, tag: String, into folded: inout Folded
  ) {
    let key = SongFindingKey(
      persistentID: id, code: TimelineFindingCode.playBeforeAdded.rawValue)
    guard lastDetails[key] == nil,
      !folded.findings.contains(where: { $0.0.persistentID == id && $0.0.code == key.code }),
      let added = added[id], let addedDate = added.iso8601Date, let playDate = date.iso8601Date,
      addedDate.timeIntervalSince(playDate) > 24 * 60 * 60
    else { return }
    folded.findings.append(
      (
        .timeline(
          TimelineFinding(
            persistentID: id, code: .playBeforeAdded,
            detail: "play at \(date), added \(added)")), tag
      ))
  }

  private mutating func noteFirstPlay(at date: String, of id: UInt) {
    if let first = firstPlayDates[id], first <= date { return }
    firstPlayDates[id] = date
  }

  /// Whether the song has a play row dated before a date added.
  private func hasPlay(of id: UInt, before added: String) -> Bool {
    guard let first = firstPlayDates[id], let firstDate = first.iso8601Date,
      let addedDate = added.iso8601Date
    else { return false }
    return firstDate < addedDate
  }

  /// The date added of the last `dateAddedChanged` finding of the song, if it has one.
  private func lastDateAddedChange(of id: UInt) -> String? {
    let key = SongFindingKey(
      persistentID: id, code: TimelineFindingCode.dateAddedChanged.rawValue)
    guard let last = lastDetails[key], let range = last.range(of: ", now ") else { return nil }
    return String(last[range.upperBound...])
  }

  /// Whether a date added that differs from the first one is not the change that was last
  /// written for the song. Music moves every date by an hour at a daylight saving change, so the
  /// same change is seen again with a date that is the last one up to the quirk, and is not new.
  private func isNewDateAddedChange(_ date: String, of id: UInt) -> Bool {
    let key = SongFindingKey(
      persistentID: id, code: TimelineFindingCode.dateAddedChanged.rawValue)
    guard let last = lastDetails[key], let range = last.range(of: ", now ") else { return true }
    return String(last[range.upperBound...]).differsBeyondQuirk(from: date)
  }

  /// Keeps what an invalid track shows, when it is different from the last time.
  private mutating func keepPending(_ track: Track, tag: String) {
    var entry = pending[track.persistentID] ?? PendingTrack()
    if entry.added == nil, let date = track.dateAdded, !date.isEmpty { entry.added = date }
    if entry.released == nil, let date = track.releaseDate, !date.isEmpty {
      entry.released = date
    }
    let observation = PendingTrack.Observation(
      tag: tag, count: track.playCount ?? 0, date: track.playDateUTC)
    if let last = entry.observations.last {
      if (last.count, last.date) != (observation.count, observation.date) {
        entry.observations.append(observation)
      }
    } else if observation.count != 0 || !(observation.date ?? "").isEmpty {
      entry.observations.append(observation)
    }
    pending[track.persistentID] = entry
  }

  /// Leaves out a finding that repeats the last one. A finding about a song repeats when the
  /// song's last finding with the same code has the same detail. The dates in the detail of a play
  /// finding are the same up to the quirk, because Music moves a date by an hour at a daylight
  /// saving change and the same state is then seen again. A finding that is not about a song
  /// repeats when the previous snapshot had it.
  private mutating func record(_ findings: [(Finding, String)], tag: String)
    -> [FindingRecord]
  {
    var records = [FindingRecord]()
    var other = Set<OtherFindingKey>()
    for (finding, tag) in findings {
      if let id = finding.persistentID {
        let key = SongFindingKey(persistentID: id, code: finding.code)
        var isPlay = false
        if case .play = finding { isPlay = true }
        if let last = lastDetails[key],
          last == finding.detail || (isPlay && last.matchesBeyondQuirk(finding.detail))
        {
          continue
        }
        lastDetails[key] = finding.detail
      } else {
        let key = OtherFindingKey(code: finding.code, detail: finding.detail)
        other.insert(key)
        guard !activeOtherFindings.contains(key) else { continue }
      }
      records.append(
        FindingRecord(
          tag: tag, persistentID: finding.persistentID, code: finding.code, detail: finding.detail))
    }
    activeOtherFindings = other
    return records
  }
}

extension Track {
  /// Fills each required number that is not valid from the newest valid one, if there is one.
  fileprivate func filledFromValid(_ valid: CatalogAttributes?) -> Track {
    guard let valid, !missingRequiredFields.isEmpty else { return self }
    var track = self
    if trackNumber.positive == nil { track.trackNumber = valid.trackNumber ?? trackNumber }
    if trackCount.positive == nil { track.trackCount = valid.trackCount ?? trackCount }
    if year.positive == nil { track.year = valid.year ?? year }
    if totalTime.positive == nil { track.totalTime = valid.duration ?? totalTime }
    return track
  }
}

extension String {
  /// Whether two finding details are the same text, except for dates that are the same up to the
  /// DST quirk.
  fileprivate func matchesBeyondQuirk(_ other: String) -> Bool {
    let separators: Set<Character> = [" ", ",", "(", ")", "="]
    let lhs = split(whereSeparator: separators.contains)
    let rhs = other.split(whereSeparator: separators.contains)
    return lhs.count == rhs.count
      && zip(lhs, rhs).allSatisfy { !String($0).differsBeyondQuirk(from: String($1)) }
  }

  /// Two dates differ when they are not the same instant up to the DST quirk. A date that cannot be
  /// read differs if the text differs.
  fileprivate func differsBeyondQuirk(from other: String) -> Bool {
    if self == other { return false }
    guard let lhs = iso8601Date, let rhs = other.iso8601Date else {
      return true
    }
    switch lhs.compareQuirk(rhs) {
    case .orderedSame, .orderedSameQuirk: return false
    case .orderedAscending, .orderedDescending: return true
    }
  }
}

extension Track {
  /// A track bought from the store, which Music keeps up to date. The older ones are protected.
  fileprivate var isPurchased: Bool {
    guard let kind else { return false }
    return kind.hasPrefix("Purchased") || kind.hasPrefix("Protected")
  }
}
