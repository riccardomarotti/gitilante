// Byte-safe parsing of Git conflict markers.
//
// The parser recognizes the marker structure and never the meaning of the
// label text after a marker. All content bytes are preserved verbatim:
// parsing works on newline-inclusive lines, so LF/CRLF terminators, trailing
// whitespace and a missing newline at EOF survive untouched.
//
// Only the standard seven-character markers produced by Git are supported.
//
// Malformed structures (unterminated blocks, markers in impossible states)
// fail the parse instead of producing a partial reconstruction.

///| Marker introducing the first alternative.
let marker_a_bytes : Bytes = b"<<<<<<<"

///| Marker introducing the common base (diff3/zdiff3).
let marker_base_bytes : Bytes = b"|||||||"

///| Marker separating the two alternatives.
let marker_split_bytes : Bytes = b"======="

///| Marker closing the conflict block.
let marker_b_bytes : Bytes = b">>>>>>>"

///| Why a file could not be parsed as a conflicted file.
#derive(Eq, @debug.Debug)
pub(all) enum MarkerParseError {
  /// The marker structure is incomplete or inconsistent: 1-based line
  /// number where the problem was detected and a human-readable detail.
  Malformed(Int, String)
}

///| Human-readable message of a parse error.
pub fn MarkerParseError::message(self : MarkerParseError) -> String {
  match self {
    Malformed(line, detail) =>
      "malformed conflict markers at line \{line}: \{detail}"
  }
}

///| A conflict block whose closing marker has not been seen yet.
priv struct OpenBlock {
  id : Int
  source_a : @buffer.Buffer
  mut base : @buffer.Buffer?
  source_b : @buffer.Buffer
  marker_a : String?
  mut marker_base : String?
}

fn OpenBlock::new(id : Int, marker_a : String?) -> OpenBlock {
  {
    id,
    source_a: @buffer.Buffer(),
    base: None,
    source_b: @buffer.Buffer(),
    marker_a,
    marker_base: None,
  }
}

///| Which marker a line is.
priv enum Marker {
  A
  Base
  Split
  B
}

///| Which section of an open conflict block is being accumulated.
priv enum Side {
  InA
  InBase
  InB
}

///| Returns the marker kind a line opens and its opaque label, if any.
///
/// A marker line is the seven-character run at the start of the line followed
/// by nothing or by a space and the label text.
fn marker_of(line : BytesView) -> (Marker, String?)? {
  let runs = [
    (A, marker_a_bytes),
    (Base, marker_base_bytes),
    (Split, marker_split_bytes),
    (B, marker_b_bytes),
  ]
  for (kind, run) in runs {
    match line.strip_prefix(run.exact_view()) {
      Some(rest) => {
        if rest.is_empty() {
          return Some((kind, None))
        }
        if rest.has_prefix(b" ") {
          let label = @utf8.decode_lossy(rest.unsafe_view(start=1, end=rest.length()))
          return Some((kind, Some(label)))
        }
      }
      None => ()
    }
  }
  None
}

///| Line without its end-of-line bytes, used for marker identification only.
fn content_of(raw_line : BytesView) -> BytesView {
  let without_lf = match raw_line.strip_suffix(b"\n") {
    Some(stripped) => stripped
    None => raw_line
  }
  match without_lf.strip_suffix(b"\r") {
    Some(stripped) => stripped
    None => without_lf
  }
}

///| Splits input into newline-inclusive lines (the last line may lack one).
fn inclusive_lines(input : Bytes) -> Array[BytesView] {
  let lines = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input[index] == b'\n' {
      lines.push(input.exact_view(start=start, end=index + 1))
      start = index + 1
    }
    index += 1
  }
  if start < input.length() {
    lines.push(input.exact_view(start=start, end=input.length()))
  }
  lines
}

///| Parses a conflicted working tree file into plain segments and blocks.
///
/// Files without markers parse to a single `Plain` part.
pub fn parse(input : Bytes) -> Result[@model.ConflictFile, MarkerParseError] {
  let parts : Array[@model.ConflictFilePart] = []
  let plain = @buffer.Buffer()
  let mut next_id = 1
  // Parser state: outside a block, or inside one on a given side.
  let mut open : OpenBlock? = None
  let mut side = InA
  for index, raw_line in inclusive_lines(input) {
    let line_number = index + 1
    let marker = marker_of(content_of(raw_line))
    match open {
      None =>
        match marker {
          Some((A, label)) => {
            // Opens a conflict block.
            if !plain.is_empty() {
              parts.push(@model.Plain(plain.to_bytes()))
              plain.reset()
            }
            open = Some(OpenBlock::new(next_id, label))
            next_id += 1
            side = InA
          }
          _ =>
            // Marker-looking lines outside a conflict are ordinary content
            // (e.g. `=======` underlines or deep `>>>>>>>` quotes).
            plain.write_bytesview(raw_line)
        }
      Some(block) =>
        match marker {
          None =>
            // Content lines go to the side currently being accumulated.
            match side {
              InA => block.source_a.write_bytesview(raw_line)
              InBase => {
                if block.base is None {
                  block.base = Some(@buffer.Buffer())
                }
                block.base.unwrap().write_bytesview(raw_line)
              }
              InB => block.source_b.write_bytesview(raw_line)
            }
          Some((Base, label)) =>
            // Diff3 base marker starts the base section.
            match side {
              InA => {
                block.base = Some(@buffer.Buffer())
                block.marker_base = label
                side = InBase
              }
              _ => return Err(Malformed(line_number, "unexpected conflict marker"))
            }
          Some((Split, _)) =>
            // Split marker ends the first alternative (and the base, if any).
            match side {
              InA | InBase => side = InB
              InB => return Err(Malformed(line_number, "unexpected conflict marker"))
            }
          Some((B, label)) =>
            // Closing marker ends the block.
            match side {
              InB => {
                parts.push(
                  @model.Conflict(
                    {
                      id: block.id,
                      source_a: block.source_a.to_bytes(),
                      base: match block.base {
                        Some(base) => Some(base.to_bytes())
                        None => None
                      },
                      source_b: block.source_b.to_bytes(),
                      marker_a: block.marker_a,
                      marker_base: block.marker_base,
                      marker_b: label,
                    },
                  ),
                )
                open = None
                side = InA
              }
              _ => return Err(Malformed(line_number, "unexpected conflict marker"))
            }
          Some(_) => return Err(Malformed(line_number, "unexpected conflict marker"))
        }
    }
  }
  if open is Some(_) {
    let count = inclusive_lines(input).length()
    return Err(Malformed(count, "unterminated conflict block"))
  }
  if !plain.is_empty() {
    parts.push(@model.Plain(plain.to_bytes()))
  }
  Ok(@model.ConflictFile::from_parts(parts))
}
