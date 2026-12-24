// Conflict file model: plain segments, conflict blocks and presentations.

///| One parsed chunk of a working tree file containing conflict markers.
#derive(Eq, @debug.Debug)
pub(all) enum ConflictFilePart {
  /// Bytes outside any conflict block, preserved verbatim.
  Plain(Bytes)
  /// A single conflict region between `<<<<<<<` and `>>>>>>>` markers.
  Conflict(ConflictBlock)
}

///| A single conflict region with its two (or three) alternatives.
///
/// Contents are raw bytes including their line terminators, exactly as found
/// in the working tree between the markers.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictBlock {
  /// 1-based position of this block inside the file.
  id : Int
  /// Content under the `<<<<<<<` marker (stage 2 side).
  source_a : Bytes
  /// Content under the `|||||||` marker (diff3/zdiff3 only).
  base : Bytes?
  /// Content above the `>>>>>>>` marker (stage 3 side).
  source_b : Bytes
  /// Label text found after `<<<<<<<`, when present.
  marker_a : String?
  /// Label text found after `|||||||`, when present.
  marker_base : String?
  /// Label text found after `>>>>>>>`, when present.
  marker_b : String?
}

///| A parsed file: alternating plain segments and conflict blocks.
#derive(Eq, @debug.Debug)
pub(all) struct ConflictFile {
  /// Parsed parts, in file order.
  parts : Array[ConflictFilePart]
}

///| Wraps a parsed part list.
pub fn ConflictFile::from_parts(parts : Array[ConflictFilePart]) -> ConflictFile {
  { parts }
}

///| All conflict blocks in file order.
pub fn ConflictFile::conflicts(
  self : ConflictFile,
) -> Array[ConflictBlock] {
  let blocks = []
  for part in self.parts {
    match part {
      Conflict(block) => blocks.push(block)
      Plain(_) => ()
    }
  }
  blocks
}

///| Number of conflict blocks in the file.
pub fn ConflictFile::conflict_count(self : ConflictFile) -> Int {
  self.conflicts().length()
}

///| True when the file contains no conflict markers at all.
pub fn ConflictFile::has_no_markers(self : ConflictFile) -> Bool {
  self.conflict_count() == 0
}

///| Builds the resolved file bytes from one resolution per conflict block.
///
/// Plain segments are copied byte-for-byte; resolved blocks contribute their
/// chosen content with no added separators or newlines. Fails when any block
/// is still unresolved.
pub fn ConflictFile::build_resolved(
  self : ConflictFile,
  resolutions : Array[@resolution.ConflictResolution],
) -> Result[Bytes, @resolution.BuildError] {
  let expected = self.conflict_count()
  if resolutions.length() != expected {
    return Err(
      @resolution.BuildError::ResolutionCountMismatch(expected, resolutions.length()),
    )
  }
  let output = @buffer.Buffer()
  let mut next_resolution = 0
  for part in self.parts {
    match part {
      Plain(bytes) => output.write_bytesview(bytes.exact_view())
      Conflict(block) => {
        let r = resolutions[next_resolution]
        next_resolution += 1
        match resolved_bytes(block, r) {
          Some(bytes) => output.write_bytesview(bytes.exact_view())
          None => return Err(@resolution.BuildError::Unresolved(block.id))
        }
      }
    }
  }
  Ok(output.to_bytes())
}

///| Bytes this block contributes to the file for the given resolution, or
///| `None` while the block is still unresolved.
pub fn resolved_bytes(
  self : ConflictBlock,
  resolution : @resolution.ConflictResolution,
) -> Bytes? {
  match resolution {
    Unresolved => None
    SourceA => Some(self.source_a)
    SourceB => Some(self.source_b)
    SourceAThenB => Some(self.source_a + self.source_b)
    SourceBThenA => Some(self.source_b + self.source_a)
    Custom(bytes) => Some(bytes)
  }
}