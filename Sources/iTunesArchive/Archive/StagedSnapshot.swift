//
//  StagedSnapshot.swift
//  itunes_json
//
//  Created by Greg Bolsinga on 12/5/26.
//

import Foundation

/// What of a snapshot is worked out from the snapshot alone: the reduction of its music for the
/// catalog and its album findings. None of it reads the state, so it is worked out while the
/// snapshots before it are applied. `ArchiveState.prepare` takes it from there.
struct StagedSnapshot: Sendable {
  let tag: String
  let reduction: CatalogReduction
  let albumFindings: [AlbumFinding]
  /// What the reduction sets in the catalog.
  let catalog: CatalogRows
  /// The music of the snapshot that lacks a required number. The state fills in a number that
  /// was valid in an earlier snapshot, and only for these.
  let incomplete: [Track]
  /// The snapshot, which `prepare` needs only if the state does fill in a number. It is kept only
  /// if there are tracks that lack one.
  let snapshot: Tag<[Track]>?

  /// The findings are worked out one after the other.
  init(_ snapshot: Tag<[Track]>) {
    let (reduction, incomplete) = Self.reduce(snapshot)
    self.init(
      snapshot, reduction: reduction, incomplete: incomplete,
      albumFindings: reduction.tracks.albumFindings,
      catalog: CatalogRows(tracks: reduction.tracks))
  }

  /// The findings are worked out at the same time as one another.
  static func stage(_ snapshot: Tag<[Track]>, names: AlbumNameCache = AlbumNameCache())
    async -> StagedSnapshot
  {
    let (reduction, incomplete) = reduce(snapshot)
    // The album findings are worked out while the rows of the catalog are.
    let tracks = reduction.tracks
    async let albumFindings = AlbumIndex.albumFindings(of: tracks, names: names)
    let catalog = CatalogRows(tracks: tracks)
    return StagedSnapshot(
      snapshot, reduction: reduction, incomplete: incomplete, albumFindings: await albumFindings,
      catalog: catalog)
  }

  private init(
    _ snapshot: Tag<[Track]>, reduction: CatalogReduction, incomplete: [Track],
    albumFindings: [AlbumFinding], catalog: CatalogRows
  ) {
    self.tag = snapshot.tag
    self.reduction = reduction
    self.albumFindings = albumFindings
    self.catalog = catalog
    self.incomplete = incomplete
    self.snapshot = incomplete.isEmpty ? nil : snapshot
  }

  /// Only music is archived, as for the flat databases: podcasts, voice memos, videos, books and
  /// the like are left out without a finding.
  private static func reduce(_ snapshot: Tag<[Track]>) -> (CatalogReduction, [Track]) {
    let music = snapshot.item.music
    return (
      CatalogReduction(Tag(tag: snapshot.tag, item: music)),
      music.filter { !$0.missingRequiredFields.isEmpty }
    )
  }
}
