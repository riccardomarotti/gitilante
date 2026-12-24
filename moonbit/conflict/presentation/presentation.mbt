// Conflict classification for the visual solver (§46-55).
//
// This module is Git-free: it decides how a conflict must be presented from
// the parsed status metadata plus the raw contents already loaded. When the
// kind of conflict is not supported, the presentation declares it instead of
// guessing.

///| Which source a piece of content comes from (stage 2 = A, stage 3 = B).
#derive(Eq, @debug.Debug)
pub(all) enum ConflictSide {
  /// Stage 2 side (under the `<<<<<<<` marker).
  SourceA
  /// Stage 3 side (above the `>>>>>>>` marker).
  SourceB
}

///| A complete file version for whole-file choices (§51-52).
#derive(Eq, @debug.Debug)
pub(all) struct FileVersion {
  /// Full file bytes of this version.
  bytes : Bytes
  /// File mode in octal notation, when known.
  mode : Int?
  /// True when the bytes are not safe to edit as text.
  binary : Bool
}

///| How a conflicted path must be presented by the solver.
#derive(Eq, @debug.Debug)
pub(all) enum ConflictPresentation {
  /// Textual conflict with per-block resolution (§46).
  TextBlocks(@model.ConflictFile)
  /// One side deleted the file: keep it or delete it (§48-49).
  KeepOrDelete(Bytes, ConflictSide)
  /// Both sides deleted the file (§50).
  ResolveAsDeleted
  /// Whole-file choice: binary or non-mergeable content (§47, §51).
  WholeFileChoice(FileVersion, FileVersion)
  /// Markers already removed by hand; only staging is needed (§41).
  AlreadyManuallyResolved
  /// Not supported by the visual solver (§53-54); resolve externally.
  Unsupported(String)
}

///| True when the bytes look binary (a NUL in the first 8000 bytes, like Git).
pub fn is_binary(bytes : Bytes) -> Bool {
  let limit = if bytes.length() < 8000 { bytes.length() } else { 8000 }
  for index in 0..<limit {
    if bytes[index] == 0 {
      return true
    }
  }
  false
}

///| True when the mode is not a regular file (symlink, gitlink, ...).
fn is_special_mode(mode : Int?) -> Bool {
  match mode {
    Some(mode) => mode != 0o100644 && mode != 0o100755
    None => false
  }
}

///| Classifies a conflicted path from its metadata and contents.
///
/// `stage_a`/`stage_b` are the raw stage 2/3 blobs, present only when the
/// stage exists and has been loaded.
pub fn classify(
  unmerged : @mstatus.UnmergedInfo,
  working_tree : Bytes?,
  stage_a : Bytes?,
  stage_b : Bytes?,
) -> ConflictPresentation {
  if !(unmerged.submodule is @mstatus.NotSubmodule) {
    return Unsupported(
      "submodule conflicts are not supported by the visual solver; resolve them externally and refresh.",
    )
  }
  if is_special_mode(unmerged.base.mode) ||
    is_special_mode(unmerged.stage2.mode) ||
    is_special_mode(unmerged.stage3.mode) ||
    is_special_mode(unmerged.worktree_mode) {
    return Unsupported(
      "symlink or special file mode conflicts are not supported by the visual solver; resolve them externally and refresh.",
    )
  }
  let has_a = unmerged.stage2.oid is Some(_)
  let has_b = unmerged.stage3.oid is Some(_)
  match (has_a, has_b) {
    // Both sides contribute content: text blocks or whole-file choice.
    (true, true) => {
      let (bytes_a, bytes_b) = match (stage_a, stage_b) {
        (Some(bytes_a), Some(bytes_b)) => (bytes_a, bytes_b)
        _ =>
          return Unsupported("the conflict stage contents could not be read.")
      }
      let working_tree = match working_tree {
        Some(bytes) => bytes
        None =>
          return Unsupported(
            "the working tree file is missing; resolve the conflict externally and refresh.",
          )
      }
      if is_binary(bytes_a) || is_binary(bytes_b) || is_binary(working_tree) {
        return WholeFileChoice(
          { bytes: bytes_a, mode: unmerged.stage2.mode, binary: true },
          { bytes: bytes_b, mode: unmerged.stage3.mode, binary: true },
        )
      }
      if !is_valid_utf8(working_tree) {
        // §21: no visual editing that could corrupt the encoding.
        return WholeFileChoice(
          { bytes: bytes_a, mode: unmerged.stage2.mode, binary: true },
          { bytes: bytes_b, mode: unmerged.stage3.mode, binary: true },
        )
      }
      match @markers.parse(working_tree) {
        Ok(file) =>
          if file.conflict_count() > 0 {
            TextBlocks(file)
          } else {
            AlreadyManuallyResolved
          }
        Err(error) =>
          Unsupported(
            "the file contains malformed conflict markers and cannot be solved visually: \{error.message()}",
          )
      }
    }
    // One side deleted the file (§48-49).
    (true, false) | (false, true) => {
      let content_side = if has_a { SourceA } else { SourceB }
      let surviving = if has_a { stage_a } else { stage_b }
      let content = match working_tree {
        Some(bytes) => bytes
        None =>
          match surviving {
            Some(bytes) => bytes
            None => b""
          }
      }
      KeepOrDelete(content, content_side)
    }
    // Both sides deleted the file (§50).
    (false, false) => ResolveAsDeleted
  }
}

///| Per-line changed ranges for the intraline comparison of two alternatives.
///| Per-line changed ranges for the intraline comparison of two alternatives.
pub(all) struct LineMarks {
  marks : Array[Array[(Int, Int)]]
}

///| Compares the two alternatives line by line for §31.
///
/// Reuses the pairing rules of the diff intraline engine: lines without a
/// convincing counterpart get no marks at all, so plain syntax-highlighted
/// text is preferred over a wrong pairing.
pub fn intraline_marks(
  source_a : Bytes,
  source_b : Bytes,
) -> (LineMarks, LineMarks) {
  let lines_a = split_lines(@utf8.decode_lossy(source_a))
  let lines_b = split_lines(@utf8.decode_lossy(source_b))
  let marks_a : Array[Array[(Int, Int)]] = []
  let marks_b : Array[Array[(Int, Int)]] = []
  for _ in lines_a {
    marks_a.push([])
  }
  for _ in lines_b {
    marks_b.push([])
  }
  for pair in @intraline.pair_lines(lines_a, lines_b) {
    let spans = @intraline.string_intraline(lines_a[pair.removed], lines_b[pair.added])
    for span in spans.old {
      marks_a[pair.removed].push((span.start, span.end))
    }
    for span in spans.new {
      marks_b[pair.added].push((span.start, span.end))
    }
  }
  ({ marks: marks_a }, { marks: marks_b })
}

///| True when the bytes are valid UTF-8.
fn is_valid_utf8(bytes : Bytes) -> Bool {
  try {
    ignore(@utf8.decode(bytes.exact_view()))
    true
  } catch {
    _ => false
  }
}

///| Splits text into lines (without terminators), dropping a trailing empty
///| piece, like Rust's `str::lines`.
fn split_lines(text : String) -> Array[String] {
  let lines = []
  let mut start = 0
  let mut index = 0
  while index < text.length() {
    if text[index] == '\n' {
      let mut end = index
      if end > start && text[end - 1] == '\r' {
        end -= 1
      }
      lines.push(text.substring(start=start, end=end))
      start = index + 1
    }
    index += 1
  }
  if start < text.length() {
    let mut end = text.length()
    if end > start && text[end - 1] == '\r' {
      end -= 1
    }
    lines.push(text.substring(start=start, end=end))
  }
  lines
}