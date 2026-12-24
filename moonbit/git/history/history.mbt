// `git log` and `git show` for the History view (SPEC sections 16 and 17).
//
// History is loaded incrementally with `--skip`/`--max-count`, one NUL
// separated record per commit. Commit diffs go through the same unified diff
// parser and renderer used for the working tree and the index.

///| Machine readable commit record: object name, parents, author name,
///| author email, author time and subject, separated by NUL (one record per
///| line).
const LOG_FORMAT : String = "%H%x00%P%x00%an%x00%ae%x00%at%x00%s"

///| A commit touching a file, with the raw paths reported by `--name-status`.
pub struct FileHistoryEntry {
  commit : @mcommit.Commit
  paths : Array[String]
}

///| Loads up to `max_count` commits starting at `skip`, in topological order.
///
/// The history covers HEAD and every local and remote branch (BRANCH.md
/// sections 4-6): unmerged branches appear in the commit graph too and every
/// commit is listed before its parents. A repository without commits or refs
/// has no history and yields an empty list (BRANCH.md section 7).
pub async fn history(root : String, skip : Int, max_count : Int) -> Array[@mcommit.Commit] raise {
  let include_head = head_exists(root)
  if !include_head && @refs.commit_refs(root).size() == 0 {
    return []
  }
  let args = [
    "-c",
    "core.quotePath=true",
    "log",
    // Topological order: every commit before its parents (BRANCH.md section 6).
    "--topo-order",
    // Machine readable output must not depend on user configuration.
    "--no-decorate",
    "--no-show-signature",
    "--format=\{LOG_FORMAT}",
    "--skip=\{skip}",
    "--max-count=\{max_count}",
    ..(if include_head {
      // A detached HEAD commit must be listed even when unreferenced
      // (BRANCH.md section 8).
      ["HEAD"]
    } else {
      []
    }),
    // Branch tips not reachable from HEAD must appear too (BRANCH.md section 4).
    "--branches",
    "--remotes",
  ]
  let output = @command.run(root, args)
  match parse(output.stdout) {
    Ok(commits) => commits
    Err(detail) => raise @error.malformed_output("log", detail)
  }
}

///| Follows one file back from HEAD, retaining rename paths for diff filtering.
pub async fn file_history(
  root : String,
  path : String,
  skip : Int,
  max_count : Int,
) -> Array[FileHistoryEntry] raise {
  if !head_exists(root) {
    return []
  }
  let args = [
    "log",
    "--follow",
    "-M",
    "--no-decorate",
    "--no-show-signature",
    "--name-status",
    "-z",
    "--no-ext-diff",
    "--format=\{LOG_FORMAT}",
    // `--skip` skips rename detection too: after a rename it loses the old
    // path. Walk from HEAD on every page and slice the parsed lineage instead.
    "--max-count=\{skip + max_count}",
    "HEAD",
    "--",
    path,
  ]
  let output = @command.run(root, args)
  let entries = match parse_file_history(output.stdout) {
    Ok(entries) => entries
    Err(detail) => raise @error.malformed_output("log --follow", detail)
  }
    let result = []
  for index in skip..<entries.length() {
    result.push(entries[index])
  }
  result
}

///| Parses NUL-separated commit fields and name-status entries. Only the
///| separator between the commit metadata and its status records uses newlines;
///| paths themselves are always read as complete NUL-terminated byte strings.
pub fn parse_file_history(input : Bytes) -> Result[Array[FileHistoryEntry], String] {
  let entries = []
  let mut cursor = 0
  while cursor < input.length() {
    while cursor < input.length() && (input[cursor] == b'\n' || input[cursor] == 0) {
      cursor += 1
    }
    if cursor == input.length() {
      break
    }
    let fields : Array[Bytes] = []
    for _ in 0..<6 {
      match next_nul(input, cursor) {
        Ok((value, next)) => {
          fields.push(value)
          cursor = next
        }
        Err(detail) => return Err(detail)
      }
    }
    let author_time = match number(fields[4]) {
      Ok(value) => value
      Err(detail) => return Err(detail)
    }
    let commit : @mcommit.Commit = {
      oid: @utf8.decode_lossy(fields[0]),
      parents: split_nonempty(@utf8.decode_lossy(fields[1]), " "),
      author_name: @utf8.decode_lossy(fields[2]),
      author_email: @utf8.decode_lossy(fields[3]),
      author_time,
      subject: @utf8.decode_lossy(fields[5]),
    }
    let paths : Array[String] = []
    let mut broke = false
    while !broke {
      // `-z` emits an empty token plus a newline before name-status.
      while cursor < input.length() && (input[cursor] == b'\n' || input[cursor] == 0) {
        cursor += 1
      }
      if cursor == input.length() {
        broke = true
        break
      }
      let (token, next) = match next_nul(input, cursor) {
        Ok(parsed) => parsed
        Err(detail) => return Err(detail)
      }
      cursor = next
      let status = if token.length() > 0 && token[0] == b'\n' {
        token.exact_view(start=1)
      } else {
        token.exact_view()
      }
      if (status.length() == 40 || status.length() == 64) && all_hex_digits(status) {
        // Next commit: rewind to the beginning of its object name.
        cursor -= token.length() + 1
        broke = true
        break
      }
      if status.length() == 0 {
        return Err("unexpected file status: \"\"")
      }
      match status[0] {
        b'R' | b'C' => {
          match next_nul(input, cursor) {
            Ok((path, next)) => {
              paths.push(@utf8.decode_lossy(path))
              cursor = next
            }
            Err(detail) => return Err(detail)
          }
          match next_nul(input, cursor) {
            Ok((path, next)) => {
              paths.push(@utf8.decode_lossy(path))
              cursor = next
            }
            Err(detail) => return Err(detail)
          }
        }
        b'A' | b'M' | b'D' | b'T' | b'U' => {
          match next_nul(input, cursor) {
            Ok((path, next)) => {
              paths.push(@utf8.decode_lossy(path))
              cursor = next
            }
            Err(detail) => return Err(detail)
          }
        }
        _ =>
          return Err("unexpected file status: \{@utf8.decode_lossy(status)}")
      }
    }
    entries.push({ commit, paths })
  }
  Ok(entries)
}

///| Reads the next NUL-terminated piece starting at `cursor`, returning it and
///| the cursor just past its NUL.
fn next_nul(input : Bytes, cursor : Int) -> Result[(Bytes, Int), String] {
  let mut index = cursor
  while index < input.length() && input[index] != 0 {
    index += 1
  }
  if index >= input.length() {
    return Err("missing NUL delimiter")
  }
  Ok((input.exact_view(start=cursor, end=index).to_owned(), index + 1))
}

///| True when every byte is an ASCII hex digit.
fn all_hex_digits(view : BytesView) -> Bool {
  for index in 0..<view.length() {
    let byte = view.at(index)
    let digit = (byte >= b'0' && byte <= b'9') || (byte >= b'a' && byte <= b'f') || (byte >= b'A' && byte <= b'F')
    if !digit {
      return false
    }
  }
  true
}

///| Diff of a single commit (`git show --format= --patch`).
///
/// A merge commit is reviewed as the changes it brings into its first parent,
/// the way most Git GUIs do: the combined diff of a clean merge is empty.
pub async fn commit_diff(root : String, oid : String) -> @mdiff.Diff raise {
  let args = if parent_count(root, oid) > 1 {
    [
      "-c",
      "core.quotePath=true",
      "diff",
      "-M",
      ..@diff.stable_diff_flags(),
      "\{oid}^1",
      oid,
    ]
  } else {
    [
      "-c",
      "core.quotePath=true",
      "show",
      "--format=",
      "--patch",
      "-M",
      ..@diff.stable_diff_flags(),
      oid,
    ]
  }
  let output = @command.run(root, args)
  match @diff.parse(output.stdout) {
    Ok(diff) => diff
    Err(detail) => raise @error.malformed_output("show", detail)
  }
}

///| Number of parents of a commit (zero for a root commit).
async fn parent_count(root : String, oid : String) -> Int raise {
  let output = @command.run(root, ["rev-list", "--parents", "-n", "1", oid])
  split_nonempty(@utf8.decode_lossy(output.stdout), " ").length() - 1
}

///| Runs `git log` with `filters` over the same revisions as `history`
/// (GITILANTE_SEARCH_SPEC.md sections 23-24).
pub async fn log_filtered(
  root : String,
  filters : Array[String],
  max_count : Int,
) -> Array[@mcommit.Commit] raise {
  let include_head = head_exists(root)
  let args = [
    "-c",
    "core.quotePath=true",
    "log",
    "--topo-order",
    "--no-decorate",
    "--no-show-signature",
    "--format=\{LOG_FORMAT}",
    "--max-count=\{max_count}",
    ..filters,
    ..(if include_head { ["HEAD"] } else { [] }),
    "--branches",
    "--remotes",
  ]
  let output = @command.run(root, args)
  match parse(output.stdout) {
    Ok(commits) => commits
    Err(detail) => raise @error.malformed_output("log", detail)
  }
}

///| Loads the commits with the given object names, in date order
/// (GITILANTE_SEARCH_SPEC.md section 26).
pub async fn commits_by_oid(
  root : String,
  oids : Array[String],
) -> Array[@mcommit.Commit] raise {
  if oids.is_empty() {
    return []
  }
  let args = [
    "-c",
    "core.quotePath=true",
    "log",
    "--no-decorate",
    "--no-show-signature",
    "--format=\{LOG_FORMAT}",
    "--max-count=\{oids.length()}",
    "--no-walk=sorted",
    // `--` introduces pathspecs, not revisions: use the option delimiter.
    "--end-of-options",
    ..oids,
  ]
  let output = @command.run(root, args)
  match parse(output.stdout) {
    Ok(commits) => commits
    Err(detail) => raise @error.malformed_output("log", detail)
  }
}

///| Resolves a revision (an object name prefix or a ref name) to a commit.
pub async fn resolve_commit(root : String, revision : String) -> String? raise {
  let revision = "\{revision}^{commit}"
  try {
    let output = @command.run(root, ["rev-parse", "--verify", "--quiet", revision])
    Some(@utf8.decode_lossy(output.stdout).trim(char_set=" \n\r\t").to_string())
  } catch {
    @error.Git(_) => None
    err => raise err
  }
}

///| Parses `git log` output produced with `LOG_FORMAT`.
pub fn parse(input : Bytes) -> Result[Array[@mcommit.Commit], String] {
  let commits = []
  let lines = split_lines(input)
  for line in lines {
    if line.is_empty() {
      continue
    }
    let fields = split_view(line, 0)
    if fields.length() != 6 {
      return Err("malformed commit record with \{fields.length()} fields: \{@utf8.decode_lossy(line)}")
    }
    let author_time = match number(fields[4]) {
      Ok(value) => value
      Err(detail) => return Err(detail)
    }
    let commit : @mcommit.Commit = {
      oid: @utf8.decode_lossy(fields[0]),
        parents: split_nonempty(@utf8.decode_lossy(fields[1]), " "),
        author_name: @utf8.decode_lossy(fields[2]),
        author_email: @utf8.decode_lossy(fields[3]),
        author_time,
      subject: @utf8.decode_lossy(fields[5]),
    }
    commits.push(commit)
  }
  Ok(commits)
}

///| True when HEAD resolves to a commit (false on an unborn branch).
async fn head_exists(root : String) -> Bool raise {
  try {
    ignore(@command.run(root, ["rev-parse", "--verify", "--quiet", "HEAD"]))
    true
  } catch {
    @error.Git(_) => false
    err => raise err
  }
}

///| Parses an ASCII number into an Int64 timestamp.
fn number(bytes : BytesView) -> Result[Int64, String] {
  if bytes.length() == 0 {
    return Err("malformed author time: \{@utf8.decode_lossy(bytes)}")
  }
  let mut value : Int64 = 0
  for index in 0..<bytes.length() {
    let byte = bytes.at(index)
    if byte < b'0' || byte > b'9' {
      return Err("malformed author time: \{@utf8.decode_lossy(bytes)}")
    }
    value = value * 10 + (byte - b'0').to_int64()
  }
  Ok(value)
}

///| Splits a view at every NUL.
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
  if start < input.length() {
    pieces.push(input.unsafe_view(start=start, end=input.length()))
  }
  pieces
}

///| Splits bytes at every newline.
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
  lines
}
///| Splits a string at every occurrence of `sep`, dropping empty pieces.
fn split_nonempty(text : String, sep : String) -> Array[String] {
  let pieces = []
  let mut start = 0
  let mut index = 0
  let sep_length = sep.length()
  while index <= text.length() - sep_length {
    if text.substring(start=index, end=index + sep_length) == sep {
      if index > start {
        pieces.push(text.substring(start=start, end=index))
      }
      start = index + sep_length
      index = start
    } else {
      index += 1
    }
  }
  if start < text.length() {
    pieces.push(text.substring(start=start, end=text.length()))
  }
  pieces
}
