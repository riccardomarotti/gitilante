// Conflict-solver Git operations: operation detection and stage access.
//
// The operation is detected from Git pseudo-refs and plumbing only; it is
// never deduced from conflict marker text (spec §4).


///| Everything the conflict solver needs for one conflicted path (§58).
pub(all) struct ConflictLoad {
  /// Operation context with the resolved labels.
  context : @context.ConflictContext
  /// Unmerged stage metadata from the status record.
  unmerged : @mstatus.UnmergedInfo
  /// Working tree snapshot taken while opening the solver (§16, §39).
  working_tree : Bytes?
  /// Stage 2 blob content, when the stage exists.
  stage_a : Bytes?
  /// Stage 3 blob content, when the stage exists.
  stage_b : Bytes?
  /// How the conflict must be presented (§55).
  presentation : @presentation.ConflictPresentation
}

///| Detects the operation in progress and builds the conflict context.
pub async fn conflict_context(root : String) -> @context.ConflictContext raise {
  let current_branch = current_branch(root)
  let current : @context.CommitIdentity = {
    oid: verify_oid(root, "HEAD"),
    subject: None,
    refs: [],
  }
  let (operation, incoming_oid) = detect_operation(root)
  let incoming = match incoming_oid {
    Some(oid) => identity_for(root, oid)
    None => @context.CommitIdentity::CommitIdentity()
  }
  @context.ConflictContext::new(operation, current_branch, current, incoming)
}

///| Maps the first pseudo-ref found to its operation.
///
/// Most specific first: `REBASE_HEAD` and friends are single-operation
/// markers, while a merge can linger in the background of other states.
async fn detect_operation(
  root : String,
) -> (@context.ConflictOperation, String?) raise {
  let candidates = [
    ("REBASE_HEAD", @context.Rebase),
    ("CHERRY_PICK_HEAD", @context.CherryPick),
    ("REVERT_HEAD", @context.Revert),
    ("MERGE_HEAD", @context.Merge),
  ]
  for (revision, operation) in candidates {
    match verify_oid(root, revision) {
      Some(oid) => return (operation, Some(oid))
      None => ()
    }
  }
  (@context.Unknown, None)
}

///| OID of a revision, or `None` when it does not exist.
async fn verify_oid(root : String, revision : String) -> String? raise {
  try {
    let output = @command.run(root, ["rev-parse", "-q", "--verify", revision])
    Some(@utf8.decode_lossy(output.stdout).trim(char_set=" \n\r\t").to_string())
  } catch {
    @error.Git(error) if error.exit_code == Some(1) => None
    err => raise err
  }
}

///| Branch HEAD points at, or `None` when HEAD is detached or unborn.
async fn current_branch(root : String) -> String? raise {
  try {
    let output = @command.run(root, ["symbolic-ref", "--quiet", "--short", "HEAD"])
    Some(@utf8.decode_lossy(output.stdout).trim(char_set=" \n\r\t").to_string())
  } catch {
    @error.Git(error) if error.exit_code == Some(1) => None
    err => raise err
  }
}

///| Collects OID, subject and branch names pointing at a commit.
async fn identity_for(root : String, oid : String) -> @context.CommitIdentity raise {
  let subject_output = @command.run(root, ["log", "-1", "--format=%s", oid])
  let refs_output = @command.run(
    root,
    ["for-each-ref", "--points-at", oid, "--format=%(refname:short)", "refs/heads"],
  )
  let refs = @utf8
    .decode_lossy(refs_output.stdout)
    .split("\n")
    .filter(line => line != "")
    .map(line => line.to_string())
    .to_array()
  {
    oid: Some(oid),
    subject: Some(
      @utf8.decode_lossy(subject_output.stdout).trim(char_set=" \n\r\t").to_string(),
    ),
    refs,
  }
}

///| Loads the conflict state of one path, or `None` when it is not unmerged.
///
/// The working tree file is the primary source of the in-progress result:
/// manual edits made outside Gitilante are preserved exactly (§16).
pub async fn load(
  root : String,
  path : String,
) -> ConflictLoad? raise {
  let repository_status = @status.status(root)
  let mut found : @mstatus.UnmergedInfo? = None
  for entry in repository_status.entries {
    if entry.path == path {
      found = entry.unmerged()
    }
  }
  let unmerged = found
  let unmerged = match unmerged {
    Some(info) => info
    None => return None
  }
  let working_tree = read_working_tree(root, path)
  let stage_a = read_stage(root, unmerged.stage2)
  let stage_b = read_stage(root, unmerged.stage3)
  let presentation = @presentation.classify(
    unmerged,
    working_tree,
    stage_a,
    stage_b,
  )
  Some(
    {
      context: conflict_context(root),
      unmerged,
      working_tree,
      stage_a,
      stage_b,
      presentation,
    },
  )
}

///| Reads the working tree file; a missing file is `None` (§48-50).
async fn read_working_tree(root : String, path : String) -> Bytes? raise {
  let full_path = "\{root}/\{path}"
  if !@fs.exists(full_path) {
    return None
  }
  Some(@fs.read_binary(full_path))
}

///| Reads one stage blob through its OID (§15).
async fn read_stage(
  root : String,
  stage : @mstatus.ConflictStage,
) -> Bytes? raise {
  match stage.oid {
    Some(oid) => Some(@command.run(root, ["cat-file", "blob", oid]).stdout)
    None => None
  }
}

///| Verifies the working tree file still matches the solver's snapshot (§39).
///
/// The caller must refuse to apply a resolution when this returns `false`:
/// external edits are never overwritten silently (§40).
pub async fn unchanged_since(
  root : String,
  path : String,
  snapshot : Bytes?,
) -> Bool raise {
  match (read_working_tree(root, path), snapshot) {
    (Some(current), Some(snapshot)) => current == snapshot
    (None, None) => true
    _ => false
  }
}

///| Writes the resolution to the working tree and stages it (§43).
///
/// Writing and staging are not atomic: when staging fails the file keeps the
/// resolution on disk and the error is surfaced unchanged (§44).
pub async fn apply_resolution(
  root : String,
  path : String,
  content : Bytes,
) -> Unit raise {
  let full_path = "\{root}/\{path}"
  @fs.write_binary(full_path, content)
  mark_resolved(root, path)
}

///| Stages the current working tree content as the resolution (§41).
///
/// The file content is not modified.
pub async fn mark_resolved(root : String, path : String) -> Unit raise {
  ignore(@command.run(root, ["add", "--", path]))
}

///| Resolves a file-level conflict by deleting the file (§45).
pub async fn mark_deleted(root : String, path : String) -> Unit raise {
  ignore(@command.run(root, ["rm", "-f", "-q", "--", path]))
}

///| Action that finalizes a conflict resolution (§43-45).
#derive(Eq, @debug.Debug)
pub(all) enum ApplyAction {
  /// Write these bytes to the working tree and stage the path (§43).
  Write(Bytes)
  /// Stage the current working tree content without editing it (§41).
  Stage
  /// Resolve the conflict by deleting the file (§45).
  Delete
}

///| Result of a guarded apply (§39-40).
#derive(Eq, @debug.Debug)
pub(all) enum ApplyOutcome {
  /// The resolution was applied and the path staged.
  Applied
  /// The file or its conflict stages changed since the solver opened them:
  /// nothing was modified.
  Stale
}

///| Applies a resolution after re-verifying the conflict is still the one the
///| solver opened (§39-40).
///
/// The working tree content and the index stages are checked immediately
/// before touching anything: when either changed, nothing is written or
/// staged and the outcome reports the conflict as stale.
pub async fn apply_resolution_checked(
  root : String,
  path : String,
  expected : @mstatus.UnmergedInfo,
  snapshot : Bytes?,
  action : ApplyAction,
) -> ApplyOutcome raise {
  let file_unchanged = unchanged_since(root, path, snapshot)
  let stages_same = same_conflict_stages(root, path, expected)
  if !file_unchanged || !stages_same {
    return Stale
  }
  match action {
    Write(bytes) => apply_resolution(root, path, bytes)
    Stage => mark_resolved(root, path)
    Delete => mark_deleted(root, path)
  }
  Applied
}

///| True when the path is still unmerged with the same codes, modes and OIDs.
async fn same_conflict_stages(
  root : String,
  path : String,
  expected : @mstatus.UnmergedInfo,
) -> Bool raise {
  let repository_status = @status.status(root)
  let mut current : @mstatus.UnmergedInfo? = None
  for entry in repository_status.entries {
    if entry.path == path {
      current = entry.unmerged()
    }
  }
  same_unmerged(current, expected)
}

///| Structural equality of unmerged info (the model has no derive).
fn same_unmerged(
  a : @mstatus.UnmergedInfo?,
  b : @mstatus.UnmergedInfo,
) -> Bool {
  match a {
    None => false
    Some(a) =>
      a.code == b.code &&
      a.submodule == b.submodule &&
      same_stage(a.base, b.base) &&
      same_stage(a.stage2, b.stage2) &&
      same_stage(a.stage3, b.stage3) &&
      a.worktree_mode == b.worktree_mode
  }
}

fn same_stage(a : @mstatus.ConflictStage, b : @mstatus.ConflictStage) -> Bool {
  a.mode == b.mode && a.oid == b.oid
}