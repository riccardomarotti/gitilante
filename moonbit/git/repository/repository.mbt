// Repository discovery and high-level operations.

///| A Git repository, rooted at its working tree root.
///
/// All operations run `git -C <root>`; the process working directory is never
/// changed.
pub(all) struct Repository {
  root : String
}

///| Opens the repository containing `path`.
///
/// `path` may be the repository root or any subdirectory of it; the
/// repository root is resolved with `git rev-parse --show-toplevel`.
pub async fn discover(path : String) -> Repository raise {
  let output = try {
    @command.run(path, ["rev-parse", "--show-toplevel"])
  } catch {
    // Any `rev-parse` failure here means the path is not inside a work tree.
    @error.Git(_) => raise @error.not_a_repository(path)
    err => raise err
  }
  // `--show-toplevel` prints the root followed by a newline (or NUL with -z);
  // strip trailing separators to get the exact pathname.
  let stdout = output.stdout
  let mut end = 0
  while end < stdout.length() && stdout[end] != 0 && stdout[end] != b'\n' {
    end += 1
  }
  if end == 0 {
    raise @error.not_a_repository(path)
  }
  { root: @utf8.decode_lossy(stdout.exact_view(end=end)) }
}

///| Adds the purely derived visual metadata (intraline spans) to a freshly
///| loaded diff (DIFF.md sections 30 and 32).
async fn enrich(diff : @mdiff.Diff) -> @mdiff.Diff raise {
  @intraline.analyze_diff(diff)
}

///| Reads the current status of the working tree and index.
pub async fn Repository::status(self : Repository) -> @mstatus.Status raise {
  @status.status(self.root)
}

///| Diff of the working tree against the index (unstaged changes).
pub async fn Repository::working_tree_diff(self : Repository) -> @mdiff.Diff raise {
  enrich(@diff.working_tree_diff(self.root))
}

///| Diff of the index against HEAD (staged changes).
pub async fn Repository::staged_diff(self : Repository) -> @mdiff.Diff raise {
  enrich(@diff.staged_diff(self.root))
}

///| Loads up to `max_count` commits starting at `skip`, in topological
///| order, covering HEAD and every local and remote branch
///| (BRANCH.md sections 4-6).
pub async fn Repository::history(
  self : Repository,
  skip : Int,
  max_count : Int,
) -> Array[@mcommit.Commit] raise {
  @history.history(self.root, skip, max_count)
}

///| Maps the commit of every local and remote branch to its refs
///| (BRANCH.md sections 9-12).
pub async fn Repository::commit_refs(
  self : Repository,
) -> @hashmap.HashMap[String, Array[@mrefs.CommitRef]] raise {
  @refs.commit_refs(self.root)
}

///| The checked out HEAD, or `None` on an unborn branch
///| (BRANCH.md section 11).
pub async fn Repository::head(self : Repository) -> @mrefs.HeadRef? raise {
  @refs.head(self.root)
}

///| The working tree files: tracked plus untracked and not ignored
///| (GITILANTE_SEARCH_SPEC.md section 13).
pub async fn Repository::files(self : Repository) -> Array[String] raise {
  @files.working_tree_files(self.root)
}

///| Only the untracked, non-ignored files (GITILANTE_SEARCH_SPEC.md §19).
pub async fn Repository::untracked_files(self : Repository) -> Array[String] raise {
  @files.untracked_files(self.root)
}

///| File lineage from HEAD, including historical rename paths.
pub async fn Repository::file_history(
  self : Repository,
  path : String,
  skip : Int,
  max_count : Int,
) -> Array[@history.FileHistoryEntry] raise {
  @history.file_history(self.root, path, skip, max_count)
}

///| Diff of a single commit (SPEC §17).
pub async fn Repository::commit_diff(self : Repository, oid : String) -> @mdiff.Diff raise {
  enrich(@history.commit_diff(self.root, oid))
}

///| Stages a single hunk of a working tree diff into the index (SPEC §12).
///
/// The hunk is rebuilt into a minimal patch and applied with
/// `git apply --cached` after a dry run, so a stale hunk changes nothing.
pub async fn Repository::stage_hunk(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Unit raise {
  @patch.apply(
    self.root,
    @patch.single_hunk_patch(file, hunk),
    Index,
    false,
  )
}

///| Removes a single hunk of a staged diff from the index (SPEC §13).
///
/// The hunk is rebuilt into a minimal patch and reverse-applied to the
/// index with `git apply --cached --reverse` after a dry run.
pub async fn Repository::unstage_hunk(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Unit raise {
  @patch.apply(
    self.root,
    @patch.single_hunk_patch(file, hunk),
    Index,
    true,
  )
}

///| Discards a single hunk of a working tree diff (SPEC §14).
///
/// This destroys uncommitted local changes: the UI must ask for an explicit
/// confirmation before calling it.
pub async fn Repository::discard_hunk(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Unit raise {
  @patch.apply(
    self.root,
    @patch.single_hunk_patch(file, hunk),
    WorkTree,
    true,
  )
}

///| Stages only the selected changed lines of a modified file.
pub async fn Repository::stage_lines(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit raise {
  let patch = @patch.selected_lines_patch(file, hunk, selected)
  @patch.apply(self.root, patch, Index, false)
}

///| Removes only the selected changed lines from the index.
pub async fn Repository::unstage_lines(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit raise {
  let patch = @patch.selected_lines_patch_for_direction(file, hunk, selected, true)
  @patch.apply(self.root, patch, Index, true)
}

///| Discards only the selected changed lines from the working tree.
pub async fn Repository::discard_lines(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Unit raise {
  let patch = @patch.selected_lines_patch_for_direction(file, hunk, selected, true)
  @patch.apply(self.root, patch, WorkTree, true)
}

///| Reverts a single hunk of a commit diff into the working tree (SPEC §18).
///
/// The inverse of the change introduced by the commit is applied to the
/// working tree with `git apply --reverse` after a dry run. No commit is
/// created: the result shows up as a normal local modification. If the file
/// changed since the commit, nothing is modified and
/// `@error.GitBackendError::HunkCannotBeReverted` is raised.
pub async fn Repository::revert_commit_hunk(
  self : Repository,
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
) -> Unit raise {
  try {
    @patch.apply(
      self.root,
      @patch.single_hunk_patch(file, hunk),
      WorkTree,
      true,
    )
  } catch {
    @error.PatchDoesNotApply(stderr) => raise @error.hunk_cannot_be_reverted(stderr)
    err => raise err
  }
}

///| Stages every change of the entry's path (SPEC §15).
///
/// Works for modified files, whole deletions and untracked files.
pub async fn Repository::stage_file(
  self : Repository,
  entry : @mstatus.StatusEntry,
) -> Unit raise {
  self.run_on_paths(["add"], entry, false)
}

///| Removes every staged change of the entry's path from the index (SPEC §15).
///
/// Uses `git reset` so it also works in repositories without commits.
pub async fn Repository::unstage_file(
  self : Repository,
  entry : @mstatus.StatusEntry,
) -> Unit raise {
  self.run_on_paths(["reset", "-q", "HEAD"], entry, true)
}

///| Discards the working tree changes of the entry's path (SPEC §15).
///
/// Staged changes are preserved. This destroys uncommitted local changes:
/// the UI must ask for an explicit confirmation before calling it.
pub async fn Repository::discard_file(
  self : Repository,
  entry : @mstatus.StatusEntry,
) -> Unit raise {
  self.run_on_paths(["restore", "--worktree"], entry, false)
}

///| Runs a command on the entry's path, adding the original path of a
///| renamed entry when requested (unstaging a rename must restore both).
async fn Repository::run_on_paths(
  self : Repository,
  args : Array[String],
  entry : @mstatus.StatusEntry,
  with_orig_path : Bool,
) -> Unit raise {
  let paths = ["--", entry.path, ..(match entry.orig_path {
    Some(orig) if with_orig_path => [orig]
    _ => []
  })]
  ignore(@command.run(self.root, [..args, ..paths]))
}
// --- Conflict solver operations (§38-§58) ---

///| Loads the conflict state of one path for the conflict solver (§58).
///
/// Returns `None` when the path is not unmerged right now.
pub async fn Repository::conflict(
  self : Repository,
  path : String,
) -> @gconflict.ConflictLoad? raise {
  @gconflict.load(self.root, path)
}

///| Verifies the file still matches the solver's snapshot (§39).
pub async fn Repository::conflict_file_unchanged(
  self : Repository,
  path : String,
  snapshot : Bytes?,
) -> Bool raise {
  @gconflict.unchanged_since(self.root, path, snapshot)
}

///| Writes a conflict resolution and stages it (§43).
pub async fn Repository::apply_conflict_resolution(
  self : Repository,
  path : String,
  content : Bytes,
) -> Unit raise {
  @gconflict.apply_resolution(self.root, path, content)
}

///| Stages the current content as the resolution without editing it (§41).
pub async fn Repository::mark_resolved(
  self : Repository,
  path : String,
) -> Unit raise {
  @gconflict.mark_resolved(self.root, path)
}

///| Resolves a file-level conflict by deleting the file (§45).
pub async fn Repository::mark_deleted(
  self : Repository,
  path : String,
) -> Unit raise {
  @gconflict.mark_deleted(self.root, path)
}

///| Applies a conflict action after re-verifying the file and the conflict
///| stages are still the ones the solver opened (§39-40).
pub async fn Repository::resolve_conflict(
  self : Repository,
  path : String,
  expected : @mstatus.UnmergedInfo,
  snapshot : Bytes?,
  action : @gconflict.ApplyAction,
) -> @gconflict.ApplyOutcome raise {
  @gconflict.apply_resolution_checked(self.root, path, expected, snapshot, action)
}
