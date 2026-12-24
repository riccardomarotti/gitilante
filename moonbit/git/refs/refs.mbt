// `git for-each-ref` and HEAD resolution for the History graph
// (BRANCH.md sections 9-12).
//
// Refs are read with a machine-readable format: human-oriented decoration
// text (`HEAD -> main, origin/main`) is never parsed. Symbolic remote HEADs
// such as `origin/HEAD` carry no information and are skipped.

///| Machine readable ref record: object name and full refname, NUL separated.
const REF_FORMAT : String = "%(objectname)%00%(refname)"

///| Maps the commit of every local and remote branch to its refs.
///
/// Refs are sorted (local branches first) so the badge order is deterministic.
/// A repository without refs yields an empty map (BRANCH.md section 7).
pub async fn commit_refs(root : String) -> @hashmap.HashMap[String, Array[@m.CommitRef]] raise {
  let format_arg = "--format=\{REF_FORMAT}"
  let args = ["for-each-ref", format_arg, "refs/heads/", "refs/remotes/"]
  let output = @command.run(root, args)
  let entries = match parse(output.stdout) {
    Ok(entries) => entries
    Err(detail) => raise @error.malformed_output("for-each-ref", detail)
  }
  let refs : @hashmap.HashMap[String, Array[@m.CommitRef]] = @hashmap.HashMap([])
  for (oid, commit_ref) in entries {
    match refs.get(oid) {
      Some(list) => list.push(commit_ref)
      None => refs.set(oid, [commit_ref])
    }
  }
  for oid in refs.keys() {
    refs.get(oid).unwrap().sort_by(compare_commit_refs)
  }
  refs
}

///| Orders refs: local branches before remote ones, then by name.
fn compare_commit_refs(a : @m.CommitRef, b : @m.CommitRef) -> Int {
  let by_kind = a.kind.rank() - b.kind.rank()
  if by_kind != 0 {
    return by_kind
  }
  if a.name < b.name {
    -1
  } else if a.name > b.name {
    1
  } else {
    0
  }
}

///| Resolves HEAD (BRANCH.md section 11).
///
/// Returns `None` on an unborn branch (a repository without commits). A
/// detached HEAD reports `branch: None`.
pub async fn head(root : String) -> @m.HeadRef? raise {
  let oid = try {
    let output = @command.run(root, ["rev-parse", "--verify", "--quiet", "HEAD"])
    @utf8.decode_lossy(output.stdout).trim(char_set=" \n\r\t").to_string()
  } catch {
    @error.Git(_) => return None
    err => raise err
  }
  let branch = try {
    let output = @command.run(root, ["symbolic-ref", "--quiet", "--short", "HEAD"])
    Some(@utf8.decode_lossy(output.stdout).trim(char_set=" \n\r\t").to_string())
  } catch {
    @error.Git(_) => None
    err => raise err
  }
  Some({ oid, branch })
}

///| Parses `git for-each-ref` output produced with `REF_FORMAT`.
///
/// Symbolic remote HEADs are skipped (BRANCH.md section 12).
pub fn parse(input : Bytes) -> Result[Array[(String, @m.CommitRef)], String] {
  let entries = []
  let lines = split_lines(input)
  for line in lines {
    if line.is_empty() {
      continue
    }
    let fields = split_view(line, 0)
    if fields.length() != 2 {
      return Err("malformed ref record with \{fields.length()} fields: \{@utf8.decode_lossy(line)}")
    }
    let oid = @utf8.decode_lossy(fields[0])
    let refname = @utf8.decode_lossy(fields[1])
    match classify(refname) {
      Some(commit_ref) => entries.push((oid, commit_ref))
      None => ()
    }
  }
  Ok(entries)
}

///| Classifies a full refname; `None` for refs that are not displayed.
fn classify(refname : String) -> @m.CommitRef? {
  if refname.has_prefix("refs/heads/") {
    return Some(
      { name: refname.substring(start=11, end=refname.length()), kind: @m.LocalBranch },
    )
  }
  if refname.has_prefix("refs/remotes/") {
    let name = refname.substring(start=13, end=refname.length())
    // Symbolic remote HEADs like origin/HEAD add no information.
    if name == "HEAD" || name.has_suffix("/HEAD") {
      return None
    }
    return Some({ name, kind: @m.RemoteBranch })
  }
  None
}

// --- Byte helpers shared by the git parsers ---

///| Splits `input` at every occurrence of `sep` (0 = NUL), keeping empty
///| interior pieces and dropping one trailing empty piece.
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

///| Splits bytes at every newline, keeping interior empty lines and dropping
///| the trailing empty piece after a final newline.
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