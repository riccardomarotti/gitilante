// Unified diff model.
//
// The model keeps the raw Git output for every structural part (file header,
// extended headers, hunk header, hunk lines) so that a patch containing a
// single hunk can be rebuilt byte for byte and fed back to `git apply`. This
// is why contents are raw bytes instead of `String`: diffs can legitimately
// contain non-UTF-8 text, and a lossy conversion would corrupt any rebuilt
// patch. Display helpers decode lossily, where that is fine.

///| A complete diff, as produced by `git diff` or `git show`.
pub(all) struct Diff {
  /// One entry per changed file, in Git output order.
  files : Array[FileDiff]
}

///| A diff with no files.
pub fn Diff::Diff() -> Diff {
  { files: [] }
}

///| True when nothing changed.
pub fn Diff::is_empty(self : Diff) -> Bool {
  self.files.is_empty()
}

///| Diff of a single file.
pub(all) struct FileDiff {
  /// Raw `diff --git a/... b/...` line.
  header : Bytes
  /// Raw extended header lines between `diff --git` and the first hunk, in
  /// order and verbatim (`index`, `old mode`, `---`, `+++`, rename headers,
  /// binary markers, ...).
  metadata : Array[Bytes]
  /// Path before the change; `None` for added files.
  mut old_path : String?
  /// Path after the change; `None` for deleted files.
  mut new_path : String?
  /// Kind of change.
  mut status : FileStatus
  /// True for binary files, which have no textual hunks.
  mut binary : Bool
  /// Hunks of the file, in Git output order.
  hunks : Array[Hunk]
}

///| Path to display for this file: the new one, falling back to the old one.
pub fn FileDiff::path(self : FileDiff) -> String? {
  match self.new_path {
    Some(path) => Some(path)
    None => self.old_path
  }
}

///| Display form of the `diff --git` line.
pub fn FileDiff::header_text(self : FileDiff) -> String {
  @utf8.decode_lossy(self.header)
}

///| Added/removed line counts (GITILANTE_DIFF_FOLDING_SPEC.md section 10).
pub fn FileDiff::stats(self : FileDiff) -> DiffStats {
  let stats = { additions: 0, deletions: 0 }
  for hunk in self.hunks {
    let hunk_stats = hunk.stats()
    stats.additions += hunk_stats.additions
    stats.deletions += hunk_stats.deletions
  }
  stats
}

///| Kind of change of a file.
#derive(Eq, @debug.Debug)
pub(all) enum FileStatus {
  /// Content changed.
  Modified
  /// Whole file added.
  Added
  /// Whole file deleted.
  Deleted
  /// File renamed (possibly with content changes).
  Renamed
  /// File copied (possibly with content changes).
  Copied
  /// Only the mode changed, with no content hunks.
  ModeChanged
}

///| A single hunk of a file diff.
pub(all) struct Hunk {
  /// First line of the old side.
  old_start : Int
  /// Number of lines of the old side.
  old_count : Int
  /// First line of the new side.
  new_start : Int
  /// Number of lines of the new side.
  new_count : Int
  /// Raw `@@ ... @@ ...` header line.
  header : Bytes
  /// Hunk lines, including `No newline` markers.
  lines : Array[DiffLine]
}

///| Display form of the hunk header.
pub fn Hunk::header_text(self : Hunk) -> String {
  @utf8.decode_lossy(self.header)
}

///| Added/removed line counts (GITILANTE_DIFF_FOLDING_SPEC.md section 10).
pub fn Hunk::stats(self : Hunk) -> DiffStats {
  let stats = { additions: 0, deletions: 0 }
  for line in self.lines {
    match line.kind {
      Addition => stats.additions += 1
      Deletion => stats.deletions += 1
      _ => ()
    }
  }
  stats
}

///| Added/removed line counts, computed from the parsed diff only
///| (GITILANTE_DIFF_FOLDING_SPEC.md section 10).
pub(all) struct DiffStats {
  mut additions : Int
  mut deletions : Int
}

pub fn DiffStats::DiffStats() -> DiffStats {
  { additions: 0, deletions: 0 }
}

///| A changed part of a line.
///
/// Offsets are character offsets (Unicode scalar values) into the line's
/// display text and always fall on character boundaries, never inside a
/// grapheme cluster (DIFF.md sections 13 and 14).
#derive(Eq, @debug.Debug)
pub(all) struct IntralineSpan {
  /// First changed character, included.
  start : Int
  /// Character after the last changed one.
  mut end : Int
}

pub fn IntralineSpan::IntralineSpan(start : Int, end : Int) -> IntralineSpan {
  { start, end }
}

///| Kind of line inside a hunk.
#derive(Eq, @debug.Debug)
pub(all) enum DiffLineKind {
  /// Unchanged line (` `).
  Context
  /// Added line (`+`).
  Addition
  /// Removed line (`-`).
  Deletion
  /// `\ No newline at end of file` marker, which follows a line that has no
  /// trailing newline.
  NoNewlineMarker
}

///| A single line inside a hunk.
pub(all) struct DiffLine {
  /// Kind of line.
  kind : DiffLineKind
  /// Raw line content without its leading marker byte (`+`, `-`, ` ` or `\`).
  content : Bytes
  /// Changed parts of this line, for the renderer (DIFF.md sections 13
  /// and 32): purely derived visual metadata, computed once when the diff
  /// is loaded and never used to rebuild patches.
  mut intraline : Array[IntralineSpan]
}

///| Display form of the line content.
pub fn DiffLine::text(self : DiffLine) -> String {
  @utf8.decode_lossy(self.content)
}
///| Side of the repository a diff was taken from.
///
/// Defined in the diff model (not the UI) so the search providers can carry
/// it without depending on the UI package.
#derive(Eq, @debug.Debug)
pub(all) enum DiffSide {
  /// The index (`git diff --cached`).
  Staged
  /// The working tree (`git diff`).
  Unstaged
  /// A historical commit (`git show`); hunks get their actions in Fase 6.
  History
  /// A conflicted file (combined diff), read-only.
  Conflicted
}
