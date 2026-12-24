// Pure presentation-time splitting of ordinary Git hunks.
//
// Synthetic hunks retain the original raw diff lines and can be passed
// directly to the existing patch backend. The original `FileDiff` is never
// modified (GITILANTE_SPLIT_HUNK_SPEC.md sections 1, 9-15, 25).

///| Number of unchanged lines retained around each synthetic hunk.
pub let split_context : Int = 3

///| One synthetic child hunk and its relation to the raw Git hunk.
pub(all) struct SplitPart {
  /// Hunk accepted by the existing patch backend.
  hunk : @mdiff.Hunk
  /// Half-open range in the original hunk represented by this child.
  source_start : Int
  /// End of that range.
  source_end : Int
  /// One-based position, suitable for the `split N/M` label.
  index : Int
  /// Total number of children.
  total : Int
}

///| Whether this ordinary modified-file hunk can be safely split.
pub fn can_split(file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Bool {
  split_ranges(file, hunk) is Some(_)
}

///| Splits the hunk into one synthetic hunk per maximal contiguous change block.
pub fn split(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Array[SplitPart]? {
  let segments = match split_ranges(file, hunk) {
    Some(segments) => segments
    None => return None
  }
  let total = segments.length()
  let suffix = match header_suffix(hunk.header) {
    Some(suffix) => suffix
    None => return None
  }
  let parts : Array[SplitPart] = []
  for offset, (source_start, source_end) in segments {
    let mut old_start = hunk.old_start
    let mut new_start = hunk.new_start
    for index in 0..<source_start {
      let advanced = advance(hunk.lines[index].kind, old_start, new_start)
      old_start = advanced.0
      new_start = advanced.1
    }
    let mut old_count = 0
    let mut new_count = 0
    for index in source_start..<source_end {
      match hunk.lines[index].kind {
        Context => {
          old_count += 1
          new_count += 1
        }
        Deletion => old_count += 1
        Addition => new_count += 1
        NoNewlineMarker => return None
      }
    }
    if old_count == 0 && new_count == 0 {
      return None
    }
    let mut has_context = false
    for index in source_start..<source_end {
      if hunk.lines[index].kind == Context {
        has_context = true
        break
      }
    }
    if !has_context {
      return None
    }
    let header_text = "@@ -\{old_start},\{old_count} +\{new_start},\{new_count} @@"
    let header = @utf8.encode(header_text) + suffix
    let child : @mdiff.Hunk = {
      old_start,
      old_count,
      new_start,
      new_count,
      header,
      lines: hunk.lines[source_start:source_end].to_array(),
    }
    parts.push(
      {
        hunk: child,
        source_start,
        source_end,
        index: offset + 1,
        total,
      },
    )
  }
  Some(parts)
}

///| The maximal contiguous change blocks, expanded with up to split_context
///| context lines on each side, or None when the hunk cannot be split.
fn split_ranges(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Array[(Int, Int)]? {
  let unsupported = file.status != @mdiff.Modified ||
    file.binary ||
    file.metadata.any(line => line.has_prefix(b"old mode ") ||
      line.has_prefix(b"new mode ") ||
      line.has_prefix(b"new file mode ") ||
      line.has_prefix(b"deleted file mode ")) ||
    !hunk.header.has_prefix(b"@@ ") ||
    hunk.lines.any(line => line.kind == NoNewlineMarker)
  if unsupported {
    return None
  }
  if header_suffix(hunk.header) is None {
    return None
  }
  let blocks : Array[(Int, Int)] = []
  let mut index = 0
  while index < hunk.lines.length() {
    if !is_change(hunk.lines[index].kind) {
      index += 1
      continue
    }
    let start = index
    while index < hunk.lines.length() && is_change(hunk.lines[index].kind) {
      index += 1
    }
    blocks.push((start, index))
  }
  if blocks.length() < 2 {
    return None
  }
  let segments : Array[(Int, Int)] = []
  for part_index, (block_start, block_end) in blocks {
    let lower_bound = if part_index == 0 {
      0
    } else {
      blocks[part_index - 1].1
    }
    let upper_bound = if part_index + 1 < blocks.length() {
      blocks[part_index + 1].0
    } else {
      hunk.lines.length()
    }
    let mut source_start = block_start
    let mut preceding = 0
    while source_start > lower_bound &&
      preceding < split_context &&
      hunk.lines[source_start - 1].kind == Context {
      source_start -= 1
      preceding += 1
    }
    let mut source_end = block_end
    let mut following = 0
    while source_end < upper_bound &&
      following < split_context &&
      hunk.lines[source_end].kind == Context {
      source_end += 1
      following += 1
    }
    let mut has_context = false
    for index in source_start..<source_end {
      if hunk.lines[index].kind == Context {
        has_context = true
        break
      }
    }
    if !has_context {
      return None
    }
    segments.push((source_start, source_end))
  }
  Some(segments)
}

fn is_change(kind : @mdiff.DiffLineKind) -> Bool {
  kind == Addition || kind == Deletion
}

///| Advances the old- and new-side line numbers past one hunk line.
fn advance(
  kind : @mdiff.DiffLineKind,
  old : Int,
  new : Int,
) -> (Int, Int) {
  match kind {
    Context => (old + 1, new + 1)
    Deletion => (old + 1, new)
    Addition => (old, new + 1)
    NoNewlineMarker => (old, new)
  }
}

///| Returns the raw suffix after the second `@@` in a standard hunk header.
fn header_suffix(header : Bytes) -> Bytes? {
  let rest = match header.exact_view().strip_prefix(b"@@") {
    Some(rest) => rest
    None => return None
  }
  let mut index = 0
  let mut found : Int? = None
  while index + 1 < rest.length() && found is None {
    if rest.at(index) == b'@' && rest.at(index + 1) == b'@' {
      found = Some(index)
    }
    index += 1
  }
  match found {
    Some(position) => Some(rest.unsafe_view(start=position + 2, end=rest.length()).to_owned())
    None => None
  }
}