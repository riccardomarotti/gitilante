// Integration tests: edge cases against real Git repositories.
// Port of tests/edge.rs (SPEC.md sections 8, 24 and 25): conflicted (unmerged)
// files must be represented correctly and their combined diffs must not
// break the parser, and submodules must not crash the backend.

///| Builds a repository left in an unresolved merge conflict on `f.txt`.
async fn conflicted_repo() -> @support.TestRepo raise {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("base")
  ignore(repo.git(["checkout", "-q", "-b", "side"]))
  repo.write("f.txt", b"a\nSIDE\nc\n")
  repo.commit_all("side change")
  ignore(repo.git(["checkout", "-q", "main"]))
  repo.write("f.txt", b"a\nMAIN\nc\n")
  repo.commit_all("main change")
  let (ok, _, _) = repo.try_git(["merge", "--no-ff", "-m", "merge side", "side"])
  assert_false(ok) // the merge must conflict
  repo
}

async test "conflicted_files_are_listed_as_unmerged" {
  let repo = conflicted_repo()
  let status = repo.status()
  assert_eq(status.entries.length(), 1)
  let entry = status.entries[0]
  assert_true(entry.is_unmerged())
  assert_eq(entry.path, "f.txt")
  assert_eq(status.unmerged_entries().length(), 1)
  assert_true(status.staged_entries().is_empty())
  assert_true(status.unstaged_entries().is_empty())
}

async test "combined_diffs_of_conflicted_files_parse" {
  let repo = conflicted_repo()
  // The whole working tree diff must survive the combined format (SPEC §8).
  let worktree = repo.working_tree_diff()
  assert_eq(worktree.files.length(), 1)
  let file = worktree.files[0]
  assert_eq(file.path(), Some("f.txt"))
  assert_eq(file.status, @mdiff.Modified)
  assert_eq(file.hunks.length(), 1)
  let hunk = file.hunks[0]
  assert_eq(hunk.lines.length(), 7)
  assert_true(hunk.lines.any(line => line.content == b"<<<<<<< HEAD"))
  assert_true(hunk.lines.any(line => line.content == b">>>>>>> side"))
  // The staged diff only reports the unmerged path (a star record).
  assert_true(repo.staged_diff().is_empty())
}

async test "submodule_changes_do_not_break_status_or_diffs" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"base\n")
  repo.commit_all("base")
  // A nested repository added as a submodule (file protocol is local-only).
  let nested = @support.TestRepo::new()
  nested.write("inner.txt", b"one\n")
  nested.commit_all("inner one")
  nested.write("inner.txt", b"one\ntwo\n")
  nested.commit_all("inner two")
  ignore(
    repo.git([
      "-c",
      "protocol.file.allow=always",
      "submodule",
      "add",
      "-q",
      nested.root,
      "sub",
    ]),
  )
  ignore(
    repo.git(["-c", "protocol.file.allow=always", "submodule", "update", "-q", "--init"]),
  )
  repo.commit_all("add submodule")
  // Move the submodule to another commit: a submodule-only change.
  ignore(repo.git(["-C", "sub", "checkout", "-q", "HEAD~1"]))
  // Minimal representation (SPEC section 25): no crash, entry visible.
  let status = repo.status()
  assert_true(status.entries.any(entry => entry.path == "sub"))
  let worktree = repo.working_tree_diff()
  let file = worktree.files[0]
  assert_eq(file.path(), Some("sub"))
  assert_true(file.hunks.length() <= 1)
}

async test "symlink_changes_do_not_break_diffs" {
  let repo = @support.TestRepo::new()
  repo.write("target.txt", b"one\n")
  repo.commit_all("base")
  // Replacing a file with a symlink is a type change (SPEC sections 24-25).
  repo.remove("target.txt")
  repo.symlink("somewhere else", "target.txt")
  let worktree = repo.working_tree_diff()
  assert_false(worktree.files.is_empty())
  for file in worktree.files {
    assert_eq(file.path(), Some("target.txt"))
  }
}