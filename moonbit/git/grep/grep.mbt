// `git grep` for the Contents search scope
// (GITILANTE_SEARCH_SPEC.md sections 18-19).
//
// Machine-readable output: `-z` NUL-terminates the filename and the two
// numeric fields, so colons in paths and text never confuse the parser. A
// match line is `path\0line\0column\0text\n`: the following record's path
// trails the newline, and stays verbatim even when it contains newlines.

///| One matching line of a tracked file.
#derive(@debug.Debug)
pub struct GrepMatch {
  /// Path relative to the repository root.
  path : String
  /// 1-based line number.
  line_number : Int
  /// 1-based column of the first match, when known.
  column : Int
  /// The full text of the matched line.
  text : String
}

///| Searches the tracked files of the working tree with `git grep`.
///
/// Fixed-string matching by default, extended regular expressions when asked
/// (GITILANTE_SEARCH_SPEC.md sections 18 and 49). Exit code 1 means "no
/// matches": a result, not an error.
pub async fn grep(
  root : String,
  query : String,
  case_sensitive : Bool,
  regex : Bool,
) -> Array[GrepMatch] raise {
  let args = [
    "grep",
    "-z",
    "-n",
    "--column",
    "-I",
    if regex { "-E" } else { "-F" },
    ..(if !case_sensitive { ["-i"] } else { [] }),
    "-e",
    query,
  ]
  let output = try {
    @command.run(root, args)
  } catch {
    @error.Git(error) if error.exit_code == Some(1) => return []
    err => raise err
  }
  match parse(output.stdout) {
    Ok(matches) => matches
    Err(detail) => raise @error.malformed_output("grep", detail)
  }
}

///| Parses `git grep -z -n --column` output.
pub fn parse(input : Bytes) -> Result[Array[GrepMatch], String] {
  let matches = []
  // Split into NUL-delimited pieces, remembering whether the input ends with
  // a NUL (a trailing empty piece is not a record).
  let pieces : Array[Bytes] = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input[index] == 0 {
      pieces.push(input.exact_view(start=start, end=index).to_owned())
      start = index + 1
    }
    index += 1
  }
  if start < input.length() {
    pieces.push(input.exact_view(start=start, end=input.length()).to_owned())
  }
  // Walk the pieces: path, line, column, `text\n<next path>`.
  let mut position = 0
  while position < pieces.length() {
    let path = pieces[position]
    position += 1
    if path.length() == 0 {
      continue
    }
    if position + 2 >= pieces.length() {
      return Err("missing fields after \{@utf8.decode_lossy(path)}")
    }
    let line = pieces[position]
    let column = pieces[position + 1]
    let tail = pieces[position + 2]
    position += 3
    // `tail` is `text\n<next path>`: the text is one line, everything
    // after the first newline is the next record's path, verbatim.
    let (text, next_path) = match tail.exact_view().find(b"\n") {
      Some(pos) => (
        tail.exact_view(end=pos),
        Some(tail.exact_view(start=pos + 1).to_owned()),
      )
      None => (tail.exact_view(), None)
    }
    match next_path {
      Some(next) if next.length() > 0 => {
        // Splice the pending path in front of the remaining pieces: the
        // parser consumes it as the next record's path.
        pieces.insert(position, next)
      }
      _ => ()
    }
    let line_number = match number(line) {
      Ok(value) => value
      Err(detail) => return Err(detail)
    }
    let column_number = match number(column) {
      Ok(value) => value
      Err(detail) => return Err(detail)
    }
    matches.push(
      {
        path: @utf8.decode_lossy(path),
        line_number,
        column: column_number,
        text: @utf8.decode_lossy(text),
      },
    )
  }
  Ok(matches)
}

///| Decodes a decimal field of a grep record.
fn number(bytes : Bytes) -> Result[Int, String] {
  if bytes.length() == 0 {
    return Err("malformed number: \{@utf8.decode_lossy(bytes)}")
  }
  let mut value = 0
  for index in 0..<bytes.length() {
    let byte = bytes[index]
    if byte < b'0' || byte > b'9' {
      return Err("malformed number: \{@utf8.decode_lossy(bytes)}")
    }
    value = value * 10 + (byte - b'0').to_int()
  }
  Ok(value)
}