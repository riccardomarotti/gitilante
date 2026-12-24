// `git diff` execution and internal unified diff parsing.
//
// Every invocation pins the output format (`--no-color`, `--no-ext-diff`,
// `--no-textconv`, explicit path prefixes, forced path quoting) so that user
// configuration cannot change the shape of the data being parsed.

// Flags that pin the diff output format, shared by `git diff` and `git show`:
///| neutralize colors, external diff drivers and textconv, pin the `a/`-`b/`
///| path prefixes and force C-style path quoting so pathnames stay parseable
///| line by line.
let the_stable_diff_flags : Array[String] = [
  "--no-color",
  "--no-ext-diff",
  "--no-textconv",
  "--src-prefix=a/",
  "--dst-prefix=b/",
  "--submodule=short",
]

///| The pinned diff format flags, for callers building their own
///| `git diff` / `git show` command lines.
pub fn stable_diff_flags() -> Array[String] {
  the_stable_diff_flags.copy()
}

///| Arguments of `git diff` with the pinned output format.
fn diff_args() -> Array[String] {
  ["-c", "core.quotePath=true", "diff", ..the_stable_diff_flags.copy()]
}

///| @model.Diff of the working tree against the index (unstaged changes).
pub async fn working_tree_diff(root : String) -> @model.Diff raise {
  let output = @command.run(root, diff_args())
  parse_or_error(output.stdout)
}

///| @model.Diff of the index against HEAD (staged changes).
pub async fn staged_diff(root : String) -> @model.Diff raise {
  let args = [..diff_args(), "--cached"]
  let output = @command.run(root, args)
  parse_or_error(output.stdout)
}

fn parse_or_error(stdout : Bytes) -> @model.Diff raise {
  match parse(stdout) {
    Ok(diff) => diff
    Err(detail) => raise @error.malformed_output("diff", detail)
  }
}

///| Parses unified diff output as produced by `git diff` / `git show`.
pub fn parse(input : Bytes) -> Result[@model.Diff, String] {
  let lines = split_lines(input)
  let diff : @model.Diff = @model.Diff::Diff()
  let mut file : @model.FileDiff? = None
  let flags = FileFlags::new()
  let mut in_hunk = false
  let mut in_binary_patch = false
  for line in lines {
    // `git diff --cached` reports unmerged paths with a star record instead
    // of a diff; unmerged state is already visible in the status.
    if line.has_prefix(b"* Unmerged path ") {
      continue
    }
    if line.has_prefix(b"diff --git ") || line.has_prefix(b"diff --cc ") {
      match file {
        Some(previous) => diff.files.push(finish(previous, flags))
        None => ()
      }
      flags.reset()
      in_hunk = false
      in_binary_patch = false
      file = Some(
        {
          header: line.to_owned(),
          metadata: [],
          old_path: None,
          new_path: None,
          status: @model.Modified,
          binary: false,
          hunks: [],
        },
      )
    } else if in_binary_patch {
      // A `GIT binary patch` block (only produced with --binary) is kept
      // verbatim so the file diff stays faithful to the Git output.
      match file {
        None => return Err("binary patch outside of any file")
        Some(current) => current.metadata.push(line.to_owned())
      }
    } else if line.has_prefix(b"@@ ") || line.has_prefix(b"@@@ ") {
      match file {
        None => return Err("hunk header outside of any file")
        Some(current) => {
          // `@@@` headers belong to combined diffs of conflicted files.
          let ranges = if line.has_prefix(b"@@@ ") {
            parse_combined_hunk_header(line)
          } else {
            match parse_hunk_header(line) {
              Ok(ranges) => ranges
              Err(detail) => return Err(detail)
            }
          }
          current.hunks.push(
            {
              old_start: ranges.0,
              old_count: ranges.1,
              new_start: ranges.2,
              new_count: ranges.3,
              header: line.to_owned(),
              lines: [],
            },
          )
          in_hunk = true
        }
      }
    } else if in_hunk {
      match file {
        None => return Err("hunk outside of any file")
        Some(current) => {
          let combined = current.hunks.length() > 0 && current.hunks[current.hunks.length() - 1].header.has_prefix(b"@@@")
          match parse_hunk_line(line, combined) {
            Ok(diff_line) => current.hunks[current.hunks.length() - 1].lines.push(diff_line)
            Err(detail) => return Err(detail)
          }
        }
      }
    } else if file is Some(_) {
      match file {
        None => ()
        Some(current) =>
          match parse_metadata(current, flags, line) {
            Ok(_) => in_binary_patch = flags.binary_patch
            Err(detail) => return Err(detail)
          }
      }
    } else if !line.is_empty() {
      return Err("line outside of any file diff: \{lossy(line)}")
    }
  }
  match file {
    Some(previous) => diff.files.push(finish(previous, flags))
    None => ()
  }
  Ok(diff)
}

///| Extended header state accumulated while parsing a file diff.
struct FileFlags {
  mut added : Bool
  mut deleted : Bool
  mut mode_changed : Bool
  mut rename_from : String?
  mut rename_to : String?
  mut copied : Bool
  mut binary : Bool
  mut binary_patch : Bool
}

fn FileFlags::new() -> FileFlags {
  {
    added: false,
    deleted: false,
    mode_changed: false,
    rename_from: None,
    rename_to: None,
    copied: false,
    binary: false,
    binary_patch: false,
  }
}

fn FileFlags::reset(self : FileFlags) -> Unit {
  self.added = false
  self.deleted = false
  self.mode_changed = false
  self.rename_from = None
  self.rename_to = None
  self.copied = false
  self.binary = false
  self.binary_patch = false
}

///| Completes the file diff, deriving paths and status from the extended
///| headers collected so far.
fn finish(file : @model.FileDiff, flags : FileFlags) -> @model.FileDiff {
  let was_renamed = flags.rename_from is Some(_) || flags.rename_to is Some(_)
  let was_copied = flags.copied
  // Rename headers are authoritative; fall back to `---`/`+++`, then to
  // the `diff --git` line (binary and mode-only diffs have no `---`/`+++`).
  if file.old_path is None || file.new_path is None {
    let (git_old, git_new) = parse_diff_git_header(file.header)
    if file.old_path is None {
      file.old_path = match flags.rename_from {
        Some(path) => Some(path)
        None => git_old
      }
    }
    if file.new_path is None {
      file.new_path = match flags.rename_to {
        Some(path) => Some(path)
        None => git_new
      }
    }
  }
  if flags.added {
    file.old_path = None
  }
  if flags.deleted {
    file.new_path = None
  }
  file.binary = flags.binary || flags.binary_patch
  file.status = if was_renamed {
    @model.Renamed
  } else if was_copied {
    @model.Copied
  } else if flags.added {
    @model.Added
  } else if flags.deleted {
    @model.Deleted
  } else if flags.mode_changed && file.hunks.is_empty() {
    @model.ModeChanged
  } else {
    @model.Modified
  }
  file
}

///| Classifies one extended header line and records what it implies.
fn parse_metadata(
  file : @model.FileDiff,
  flags : FileFlags,
  line : BytesView,
) -> Result[Unit, String] {
  file.metadata.push(line.to_owned())
  if field(line, b"rename from ") is Some(value) {
    flags.rename_from = Some(path_from_bytes(match parse_path_value(value) {
      Ok(raw) => raw
      Err(detail) => return Err(detail)
    }))
  } else if field(line, b"rename to ") is Some(value) {
    flags.rename_to = Some(path_from_bytes(match parse_path_value(value) {
      Ok(raw) => raw
      Err(detail) => return Err(detail)
    }))
  } else if field(line, b"copy from ") is Some(_) || field(line, b"copy to ") is Some(_) {
    flags.copied = true
  } else if field(line, b"new file mode ") is Some(_) {
    flags.added = true
  } else if field(line, b"deleted file mode ") is Some(_) {
    flags.deleted = true
  } else if field(line, b"old mode ") is Some(_) || field(line, b"new mode ") is Some(_) {
    flags.mode_changed = true
  } else if field(line, b"--- ") is Some(value) {
    file.old_path = match parse_path_field(value) {
      Ok(path) => path
      Err(detail) => return Err(detail)
    }
  } else if field(line, b"+++ ") is Some(value) {
    file.new_path = match parse_path_field(value) {
      Ok(path) => path
      Err(detail) => return Err(detail)
    }
  } else if line.has_prefix(b"Binary files ") && line.has_suffix(b" differ") {
    flags.binary = true
  } else if line.equal_to_bytes(b"GIT binary patch") {
    flags.binary_patch = true
  }
  // Unrecognized lines stay in `metadata` untouched (forward compatibility).
  Ok(())
}

///| Parses one hunk line: marker byte plus raw content.
///
/// Combined diffs of conflicted files prefix every line with one marker per
/// parent (typically two); their content starts after all of them.
fn parse_hunk_line(line : BytesView, combined : Bool) -> Result[@model.DiffLine, String] {
  if line.length() == 0 {
    // Tolerate empty context lines without their marker (some tools emit
    // them); Git itself always writes the leading space.
    return Ok({ kind: @model.Context, content: b"", intraline: [] })
  }
  let first = line.at(0)
  if first == b'\\' {
    return Ok(
      {
        kind: @model.NoNewlineMarker,
        content: line.unsafe_view(start=1, end=line.length()).to_owned(),
        intraline: [],
      },
    )
  }
  if first == b' ' || first == b'+' || first == b'-' {
    let start = if combined && line.length() > 1 {
      let second = line.at(1)
      if second == b' ' || second == b'+' || second == b'-' {
        2
      } else {
        1
      }
    } else {
      1
    }
    let kind = if first == b'+' || (combined && start == 2 && line.at(1) == b'+') {
      @model.Addition
    } else if first == b'-' || (combined && start == 2 && line.at(1) == b'-') {
      @model.Deletion
    } else {
      @model.Context
    }
    return Ok(
      {
        kind,
        content: line.unsafe_view(start=start, end=line.length()).to_owned(),
        intraline: [],
      },
    )
  }
  Err("unexpected line in hunk: \{first.to_string()}")
}

///| Parses the ranges of a combined hunk header (`@@@ -a,b -c,d +e,f @@@`):
///| the first range is the old side, the last one the new side.
///
/// The header is kept verbatim and parsing is lenient: conflicted files are
/// shown read-only, so approximate numbers are fine as long as nothing breaks.
fn parse_combined_hunk_header(line : BytesView) -> (Int, Int, Int, Int) {
  match line.strip_prefix(b"@@@ ") {
    None => (0, 0, 0, 0)
    Some(spec) => {
      let mut old : (Int, Int)? = None
      let mut new : (Int, Int)? = None
      for token in split_view(spec, b' ') {
        if token.has_prefix(b"-") {
          match parse_range(token, b'-') {
            Ok((start, count, _)) =>
              if old is None {
                old = Some((start, count))
              }
            Err(_) => ()
          }
        } else if token.has_prefix(b"+") {
          match parse_range(token, b'+') {
            Ok((start, count, _)) =>
              if new is None {
                new = Some((start, count))
              }
            Err(_) => ()
          }
        }
      }
      match (old, new) {
        (Some(old), Some(new)) => (old.0, old.1, new.0, new.1)
        _ => (0, 0, 0, 0)
      }
    }
  }
}

///| Parses `@@ -old[,count] +new[,count] @@ ...`; omitted counts mean 1.
fn parse_hunk_header(line : BytesView) -> Result[(Int, Int, Int, Int), String] {
  let detail = "malformed hunk header: \{lossy(line)}"
  let spec = match line.strip_prefix(b"@@ ") {
    Some(spec) => spec
    None => return Err(detail)
  }
  match parse_range(spec, b'-') {
    Err(_) => Err(detail)
    Ok((old_start, old_count, spec)) => {
      let spec = match spec.strip_prefix(b" ") {
        Some(spec) => spec
        None => return Err(detail)
      }
      match parse_range(spec, b'+') {
        Err(_) => Err(detail)
        Ok((new_start, new_count, _)) => Ok((old_start, old_count, new_start, new_count))
      }
    }
  }
}

///| Parses `[-|+]start[,count]`, returning the range and the remaining input.
fn parse_range(spec : BytesView, sign : Byte) -> Result[(Int, Int, BytesView), String] {
  let detail = "malformed hunk range: \{lossy(spec)}"
  let spec = match spec.strip_prefix(unsafe_byte(sign)) {
    Some(spec) => spec
    None => return Err(detail)
  }
  match parse_number(spec) {
    None => Err(detail)
    Some((start, rest)) =>
      match rest.strip_prefix(b",") {
        Some(rest) =>
          match parse_number(rest) {
            None => Err(detail)
            Some((count, rest)) => Ok((start, count, rest))
          }
        None => Ok((start, 1, rest))
      }
  }
}

///| Parses the leading decimal number of `spec`.
fn parse_number(spec : BytesView) -> (Int, BytesView)? {
  let mut value = 0
  let mut digits = 0
  while digits < spec.length() && is_ascii_digit(spec.at(digits)) {
    value = value * 10 + (spec.at(digits) - b'0').to_int()
    digits += 1
  }
  if digits == 0 {
    return None
  }
  Some((value, spec.unsafe_view(start=digits, end=spec.length())))
}

///| Parses the pathname of a `--- `/`+++ ` field, stripping its `a/`/`b/` side
///| prefix; `/dev/null` becomes `None`.
fn parse_path_field(field : BytesView) -> Result[String?, String] {
  // Git appends a disambiguation tab when the name contains spaces.
  let field = match field.strip_suffix(b"\t") {
    Some(stripped) => stripped
    None => field
  }
  if field.equal_to_bytes(b"/dev/null") {
    return Ok(None)
  }
  match parse_path_value(field) {
    Err(detail) => Err(detail)
    Ok(value) => Ok(Some(path_from_bytes(strip_side_prefix(value))))
  }
}

///| Parses a quoted or plain pathname value from an extended header into its
///| raw bytes; `rename from/to` values have no side prefix to strip.
fn parse_path_value(value : BytesView) -> Result[Bytes, String] {
  if value.has_prefix(b"\"") {
    match unquote_c_style(value) {
      Ok((bytes, _)) => Ok(bytes)
      Err(detail) => Err(detail)
    }
  } else {
    Ok(value.to_owned())
  }
}

///| Extracts the old and new paths from a `diff --git a/... b/...` line.
///
/// Only needed as a fallback (binary and mode-only diffs have no `---`/`+++`);
/// unquoted names containing spaces make the line ambiguous, so a symmetric
/// split (both sides equal) is preferred, then the first ` b/` split.
fn parse_diff_git_header(line : Bytes) -> (String?, String?) {
  // Combined diffs of conflicted files carry a single path.
  match line.exact_view().strip_prefix(b"diff --cc ") {
    Some(spec) =>
      match parse_path_field(spec) {
        Ok(Some(path)) => return (Some(path), Some(path))
        _ => return (None, None)
      }
    None => ()
  }
  let spec = match line.exact_view().strip_prefix(b"diff --git ") {
    Some(spec) => spec
    None => return (None, None)
  }
  if spec.has_prefix(b"\"") {
    let (old, rest) = match unquote_c_style(spec) {
      Ok(parsed) => parsed
      Err(_) => return (None, None)
    }
    let rest = match rest.strip_prefix(b" ") {
      Some(rest) => rest
      None => return (None, None)
    }
    let (new, tail) = match unquote_c_style(rest) {
      Ok(parsed) => parsed
      Err(_) => return (None, None)
    }
    if !tail.is_empty() {
      return (None, None)
    }
    return (
      Some(path_from_bytes_view(strip_side_prefix_view(old.exact_view()))),
      Some(path_from_bytes_view(strip_side_prefix_view(new.exact_view()))),
    )
  }
  let mut fallback : (String, String)? = None
  for separator in find_all(spec, b" b/") {
    let left = spec.unsafe_view(start=0, end=separator)
    let right = spec.unsafe_view(start=separator + 1, end=spec.length())
    let old = match left.strip_prefix(b"a/") {
      Some(old) => old
      None => continue
    }
    let new = match right.strip_prefix(b"b/") {
      Some(new) => new
      None => continue
    }
    if old.equal(new) {
      return (
        Some(path_from_bytes_view(old)),
        Some(path_from_bytes_view(new)),
      )
    }
    if fallback is None {
      fallback = Some((path_from_bytes_view(old), path_from_bytes_view(new)))
    }
  }
  match fallback {
    Some((old, new)) => (Some(old), Some(new))
    None => (None, None)
  }
}

///| Finds every occurrence of `needle` in `haystack`.
fn find_all(haystack : BytesView, needle : BytesView) -> Array[Int] {
  let positions = []
  let mut offset = 0
  while offset <= haystack.length() - needle.length() {
    match haystack.unsafe_view(start=offset, end=haystack.length()).find(needle) {
      Some(index) => {
        positions.push(offset + index)
        offset += index + 1
      }
      None => break
    }
  }
  positions
}

///| Strips the `a/` or `b/` side prefix from pathname bytes.
fn strip_side_prefix(bytes : Bytes) -> Bytes {
  match bytes.exact_view().strip_prefix(b"a/") {
    Some(stripped) => stripped.to_owned()
    None =>
      match bytes.exact_view().strip_prefix(b"b/") {
        Some(stripped) => stripped.to_owned()
        None => bytes
      }
  }
}

fn strip_side_prefix_view(bytes : BytesView) -> BytesView {
  match bytes.strip_prefix(b"a/") {
    Some(stripped) => stripped
    None =>
      match bytes.strip_prefix(b"b/") {
        Some(stripped) => stripped
        None => bytes
      }
  }
}

///| Unquotes a C-style quoted pathname (`"a/caf\303\251\n.txt"`).
fn unquote_c_style(value : BytesView) -> Result[(Bytes, BytesView), String] {
  let bytes : Array[Byte] = []
  let rest = match value.strip_prefix(b"\"") {
    Some(rest) => rest
    None => return Err("quoted pathname without opening quote")
  }
  let mut rest = rest
  while true {
    if rest.is_empty() {
      return Err("unterminated quoted pathname")
    }
    let byte = rest.at(0)
    let tail = rest.unsafe_view(start=1, end=rest.length())
    if byte == b'"' {
      return Ok((Bytes::from_array(bytes), tail))
    }
    if byte == b'\\' {
      if tail.is_empty() {
        return Err("trailing backslash in quoted pathname")
      }
      let escape = tail.at(0)
      let after = tail.unsafe_view(start=1, end=tail.length())
      match escape {
        b'a' => { bytes.push(0x07); rest = after }
        b'b' => { bytes.push(0x08); rest = after }
        b'f' => { bytes.push(0x0c); rest = after }
        b'n' => { bytes.push(b'\n'); rest = after }
        b'r' => { bytes.push(0x0d); rest = after }
        b't' => { bytes.push(b'\t'); rest = after }
        b'v' => { bytes.push(0x0b); rest = after }
        b'\\' => { bytes.push(b'\\'); rest = after }
        b'"' => { bytes.push(b'"'); rest = after }
        digit if digit >= b'0' && digit <= b'7' => {
          let mut octal = (digit - b'0').to_int()
          let mut tail = after
          let mut used = 1
          let mut overflow = false
          while used < 3 && !overflow {
            if tail.is_empty() {
              overflow = true
              break
            }
            let next = tail.at(0)
            if next < b'0' || next > b'7' {
              break
            }
            octal = octal * 8 + (next - b'0').to_int()
            tail = tail.unsafe_view(start=1, end=tail.length())
            used += 1
          }
          if octal > 0xff {
            return Err("octal escape out of range in quoted pathname")
          }
          bytes.push(octal.to_byte())
          rest = tail
        }
        other => return Err("unknown escape in quoted pathname: \{other.to_string()}")
      }
    } else {
      bytes.push(byte)
      rest = tail
    }
  }
  Err("unterminated quoted pathname")
}

// --- Small byte helpers ---

///| Splits `input` at every newline; a single trailing newline produces no
///| extra empty line, but interior empty lines are kept (they are context
///| lines with empty content inside a hunk).
fn split_lines(input : Bytes) -> Array[BytesView] {
  let lines = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input[index] == b'\n' {
      lines.push(input.exact_view(start=start, end=index))
      start = index + 1
    }
    index += 1
  }
  if start < input.length() {
    lines.push(input.exact_view(start=start, end=input.length()))
  }
  // A trailing newline produces an empty final piece that is not a line.
  lines
}

///| Returns the value after `prefix` when `line` starts with it.
fn field(line : BytesView, prefix : Bytes) -> BytesView? {
  line.strip_prefix(prefix.exact_view())
}

///| Converts pathname bytes into a path `String` (paths cross the process
///| boundary as UTF-8 in practice; lossy decoding never affects patches,
///| which keep the raw headers verbatim).
fn path_from_bytes(bytes : Bytes) -> String {
  @utf8.decode_lossy(bytes)
}

fn path_from_bytes_view(bytes : BytesView) -> String {
  @utf8.decode_lossy(bytes)
}

fn lossy(bytes : BytesView) -> String {
  @utf8.decode_lossy(bytes)
}

fn is_ascii_digit(byte : Byte) -> Bool {
  byte >= b'0' && byte <= b'9'
}
///| A one-byte view of a single byte value.
fn unsafe_byte(byte : Byte) -> BytesView {
  let bytes : Bytes = Bytes::make(1, byte)
  bytes.exact_view()
}

///| Splits a view at every occurrence of `sep`.
fn split_view(input : BytesView, sep : Byte) -> Array[BytesView] {
  let pieces = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input.at(index) == sep {
      pieces.push(input.unsafe_view(start=start, end=index))
      start = index + 1
    }
    index += 1
  }
  pieces.push(input.unsafe_view(start=start, end=input.length()))
  pieces
}
