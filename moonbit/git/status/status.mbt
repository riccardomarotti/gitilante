// `git status` execution and parsing of its machine-readable output.
//
// The parser consumes `--porcelain=v2 -z` output: NUL-delimited records with
// unescaped pathnames, so paths containing spaces, tabs, newlines or Unicode
// survive untouched.
//
// Internal parsing helpers raise `@error.ParseFailure`; the public `parse`
// converts that into `Result[_, String]`.

///| Reads the repository status with `git status --porcelain=v2 -z --branch`.
pub async fn status(root : String) -> @m.Status raise {
  let args = [
    "status",
    "--porcelain=v2",
    "-z",
    "--branch",
    // Explicit, stable behaviour regardless of user configuration.
    "--untracked-files=normal",
  ]
  let output = @command.run(root, args)
  match parse(output.stdout) {
    Ok(status) => status
    Err(detail) => raise @error.malformed_output("status", detail)
  }
}

///| Parses NUL-delimited `git status --porcelain=v2` output.
pub fn parse(input : Bytes) -> Result[@m.Status, String] {
  try {
    Ok(parse_inner(input))
  } catch {
    @error.ParseFailure(detail) => Err(detail)
  }
}

fn parse_inner(input : Bytes) -> @m.Status raise @error.ParseFailure {
  // Renamed/copied records carry the original pathname as an extra NUL
  // terminated field, so an empty-filtered token list is walked with an index.
  let records : Array[Bytes] = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input[index] == 0 {
      let piece = input.exact_view(start=start, end=index)
      if !piece.is_empty() {
        records.push(piece.to_owned())
      }
      start = index + 1
    }
    index += 1
  }
  if start < input.length() {
    records.push(input.exact_view(start=start, end=input.length()).to_owned())
  }
  let status = @m.Status::Status()
  let mut index = 0
  while index < records.length() {
    let record = records[index]
    index += 1
    if record.length() == 0 {
      parse_fail("empty status record")
    }
    match record[0] {
      b'#' => parse_header(status.branch, record)
      b'1' => status.entries.push(parse_ordinary(record))
      b'2' => {
        if index >= records.length() {
          parse_fail("renamed entry without original pathname")
        }
        let orig_path = records[index]
        index += 1
        status.entries.push(parse_renamed(record, orig_path))
      }
      b'u' => status.entries.push(parse_unmerged(record))
      b'?' => status.entries.push(parse_flagged(record, @m.Untracked))
      b'!' => status.entries.push(parse_flagged(record, @m.Ignored))
      other => parse_fail("unknown status record type: \{other.to_string()}")
    }
  }
  status
}

///| Parses a `# <key> <value>` header record. Unknown keys are ignored for
///| forward compatibility.
fn parse_header(branch : @m.BranchInfo, record : Bytes) -> Unit raise @error.ParseFailure {
  let body = match record.exact_view().strip_prefix(b"# ") {
    Some(body) => body
    None => parse_fail("malformed header record")
  }
  let (key, value) = split_first_space(body)
  match @utf8.decode_lossy(key) {
    "branch.oid" =>
      branch.oid = if value.equal_to_bytes(b"(initial)") {
        None
      } else {
        Some(utf8(value))
      }
    "branch.head" =>
      branch.head = if value.equal_to_bytes(b"(detached)") {
        @m.Detached
      } else if value.equal_to_bytes(b"(unknown)") {
        @m.Unknown
      } else {
        @m.Branch(utf8(value))
      }
    "branch.upstream" => branch.upstream = Some(utf8(value))
    "branch.ab" => {
      let (ahead, behind) = parse_ahead_behind(value)
      branch.ahead = Some(ahead)
      branch.behind = Some(behind)
    }
    _ => ()
  }
}

///| Parses `+<ahead> -<behind>`.
fn parse_ahead_behind(value : BytesView) -> (Int, Int) raise @error.ParseFailure {
  let fields = split_spaces(value)
  if fields.length() != 2 {
    parse_fail("malformed branch.ab header")
  }
  let ahead_digits = match fields[0].strip_prefix(b"+") {
    Some(digits) => digits
    None => parse_fail("malformed branch.ab header")
  }
  let behind_digits = match fields[1].strip_prefix(b"-") {
    Some(digits) => digits
    None => parse_fail("malformed branch.ab header")
  }
  (parse_uint(ahead_digits), parse_uint(behind_digits))
}

///| Parses an ordinary entry: `1 XY sub mH mI mW hH hI <path>`.
fn parse_ordinary(record : Bytes) -> @m.StatusEntry raise @error.ParseFailure {
  let fields = split_fields(record, 9)
  {
    path: path(fields[8]),
    orig_path: None,
    kind: @m.Tracked(index=change_kind(fields[1], 0), worktree=change_kind(fields[1], 1)),
  }
}

///| Parses a renamed/copied entry: `2 XY sub mH mI mW hH hI Xscore <path>`,
///| where the record is followed by a separate field holding the original path.
fn parse_renamed(record : Bytes, orig_path : Bytes) -> @m.StatusEntry raise @error.ParseFailure {
  let fields = split_fields(record, 10)
  {
    path: path(fields[9]),
    orig_path: Some(path(orig_path)),
    kind: @m.Tracked(index=change_kind(fields[1], 0), worktree=change_kind(fields[1], 1)),
  }
}

///| Parses an unmerged entry: `u XY sub m1 m2 m3 mW h1 h2 h3 <path>`.
///
/// Every stage field is preserved: the conflict solver reads the stage blobs
/// through these OIDs and needs the modes to detect special file conflicts.
fn parse_unmerged(record : Bytes) -> @m.StatusEntry raise @error.ParseFailure {
  let fields = split_fields(record, 11)
  {
    path: path(fields[10]),
    orig_path: None,
    kind: @m.Unmerged(
      @m.UnmergedInfo::UnmergedInfo(
        @m.UnmergedCode::from_xy(@utf8.decode_lossy(fields[1].exact_view())) |> or_parse_fail,
        parse_submodule_state(fields[2]),
        parse_stage(fields[3], fields[7]),
        parse_stage(fields[4], fields[8]),
        parse_stage(fields[5], fields[9]),
        parse_mode(fields[6]),
      ),
    ),
  }
}

///| Parses the four-character submodule state field (`N...` or `S<c><m><u>`).
fn parse_submodule_state(raw : Bytes) -> @m.SubmoduleState raise @error.ParseFailure {
  if raw.length() >= 1 && raw[0] == b'N' {
    return @m.NotSubmodule
  }
  if raw.length() == 4 && raw[0] == b'S' {
    return @m.Submodule(commit=raw[1], tracked=raw[2], untracked=raw[3])
  }
  parse_fail("malformed submodule state: \{@utf8.decode_lossy(raw)}")
}

///| Parses one `<mode> <oid>` stage pair; an all-zero mode or OID means the
///| stage does not exist and is represented as `None`.
fn parse_stage(mode : Bytes, oid : Bytes) -> @m.ConflictStage raise @error.ParseFailure {
  { mode: parse_mode(mode), oid: parse_oid(oid) }
}

///| Parses an octal file mode; `000000` (no file at this stage) maps to `None`.
fn parse_mode(raw : Bytes) -> Int? raise @error.ParseFailure {
  let mode = parse_octal(@utf8.decode_lossy(raw))
  if mode == Some(0) {
    None
  } else {
    mode
  }
}

///| Parses a hex OID; an all-zero OID (missing stage) maps to `None`.
fn parse_oid(raw : Bytes) -> String? raise @error.ParseFailure {
  let mut all_zero = raw.length() > 0
  for index in 0..<raw.length() {
    if raw[index] != b'0' {
      all_zero = false
      break
    }
  }
  if all_zero {
    None
  } else {
    Some(utf8(raw.exact_view()))
  }
}

///| Parses a flagged entry: `? <path>` (untracked) or `! <path>` (ignored).
fn parse_flagged(record : Bytes, kind : @m.StatusEntryKind) -> @m.StatusEntry {
  let raw_path = match record.exact_view().strip_prefix(b"? ") {
    Some(path) => path
    None =>
      match record.exact_view().strip_prefix(b"! ") {
        Some(path) => path
        None => record.exact_view()
      }
  }
  { path: path(raw_path.to_owned()), orig_path: None, kind }
}

///| Splits a record into exactly `count` space-separated fields; the last field
///| is the pathname and may itself contain spaces.
fn split_fields(record : Bytes, count : Int) -> Array[Bytes] raise @error.ParseFailure {
  let fields : Array[Bytes] = []
  let mut start = 0
  let mut index = 0
  while index < record.length() && fields.length() < count - 1 {
    if record[index] == b' ' {
      fields.push(record.exact_view(start=start, end=index).to_owned())
      start = index + 1
    }
    index += 1
  }
  fields.push(record.exact_view(start=start, end=record.length()).to_owned())
  if fields.length() != count {
    parse_fail("malformed record with \{fields.length()} fields")
  }
  fields
}

///| Returns the `X` (index 0) or `Y` (worktree 1) byte of a two-character XY field.
fn change_kind(xy : Bytes, position : Int) -> @m.ChangeKind raise @error.ParseFailure {
  if position >= xy.length() {
    parse_fail("malformed XY field: \{@utf8.decode_lossy(xy)}")
  }
  match @m.ChangeKind::from_byte(xy[position]) {
    Ok(kind) => kind
    Err(detail) => parse_fail(detail)
  }
}

///| Splits `body` at the first space into a header key and value.
fn split_first_space(body : BytesView) -> (BytesView, BytesView) raise @error.ParseFailure {
  match body.find(b" ") {
    Some(index) =>
      (body.unsafe_view(start=0, end=index), body.unsafe_view(start=index + 1, end=body.length()))
    None => parse_fail("malformed header record")
  }
}

///| Splits a view at every space, keeping empty pieces.
fn split_spaces(input : BytesView) -> Array[BytesView] {
  let pieces = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input.at(index) == b' ' {
      pieces.push(input.unsafe_view(start=start, end=index))
      start = index + 1
    }
    index += 1
  }
  pieces.push(input.unsafe_view(start=start, end=input.length()))
  pieces
}

///| Converts a pathname field to a path string.
fn path(raw : Bytes) -> String {
  @utf8.decode_lossy(raw)
}

///| Converts bytes to text, failing when they are not valid UTF-8.
fn utf8(bytes : BytesView) -> String raise @error.ParseFailure {
  try {
    @utf8.decode(bytes).to_string()
  } catch {
    _ => parse_fail("expected UTF-8 text: \{@utf8.decode_lossy(bytes)}")
  }
}

///| Parses an unsigned decimal number.
fn parse_uint(digits : BytesView) -> Int raise @error.ParseFailure {
  if digits.length() == 0 {
    parse_fail("malformed number: \{@utf8.decode_lossy(digits)}")
  }
  let mut value = 0
  for index in 0..<digits.length() {
    let byte = digits.at(index)
    if byte < b'0' || byte > b'9' {
      parse_fail("malformed number: \{@utf8.decode_lossy(digits)}")
    }
    value = value * 10 + (byte - b'0').to_int()
  }
  value
}

///| Parses an octal number.
fn parse_octal(digits : String) -> Int? {
  if digits.length() == 0 {
    return None
  }
  let mut value = 0
  for char in digits.iter() {
    if char < '0' || char > '7' {
      return None
    }
    value = value * 8 + (char.to_int() - '0'.to_int())
  }
  Some(value)
}

///| Raises a parse failure.
fn[T] parse_fail(detail : String) -> T raise @error.ParseFailure {
  raise @error.parse_failure(detail)
}

///| Converts a `Result` into a raised parse failure.
fn[T] or_parse_fail(result : Result[T, String]) -> T raise @error.ParseFailure {
  match result {
    Ok(value) => value
    Err(detail) => parse_fail(detail)
  }
}