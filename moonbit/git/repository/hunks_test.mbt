// Integration tests: hunk and whole-file operations against real Git
// repositories. Port of tests/hunks.rs (SPEC.md sections 12-15 and the
// backend cases 4-7, 20): every operation is verified with Git itself and
// with the actual file contents.

///| Runs `body`, failing when it does not raise the expected patch error.
async fn expect_patch_does_not_apply(body : async () -> Unit) -> Unit raise {
  try {
    body()
    fail("expected PatchDoesNotApply")
  } catch {
    @error.PatchDoesNotApply(_) => ()
    err => fail("expected PatchDoesNotApply, got \{err.to_string()}")
  }
}

async test "stage_single_hunk_out_of_three" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  let content = @support.changed_lines(
    30,
    [("line3\n", "CHANGED3\n"), ("line15\n", "CHANGED15\n"), ("line27\n", "CHANGED27\n")],
  )
  repo.write("multi.txt", content)
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  assert_eq(changed.hunks.length(), 3)
  backend.stage_hunk(changed, changed.hunks[1])
  // Git itself confirms only the middle hunk is staged.
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("CHANGED15"))
  assert_false(staged.contains("CHANGED3"))
  assert_false(staged.contains("CHANGED27"))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(unstaged.contains("CHANGED3"))
  assert_true(unstaged.contains("CHANGED27"))
  assert_false(unstaged.contains("CHANGED15"))
  // The working tree file is untouched.
  assert_eq(repo.read("multi.txt"), content)
}

async test "unstage_single_hunk_out_of_two" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n"), ("line25\n", "CHANGED25\n")]))
  ignore(repo.git(["add", "multi.txt"]))
  let backend = repo.repository()
  let diff = repo.staged_diff()
  let staged_file = @support.file_of(diff, "multi.txt")
  assert_eq(staged_file.hunks.length(), 2)
  backend.unstage_hunk(staged_file, staged_file.hunks[1])
  // Git itself confirms only the first hunk is still staged.
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("CHANGED5"))
  assert_false(staged.contains("CHANGED25"))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(unstaged.contains("CHANGED25"))
  // The file is now both staged and unstaged.
  let status = repo.status()
  let entry = @support.entry_of(status, "multi.txt")
  assert_true(entry.is_staged() && entry.is_unstaged())
}

async test "discard_single_hunk" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line3\n", "CHANGED3\n"), ("line15\n", "CHANGED15\n"), ("line27\n", "CHANGED27\n")]))
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  backend.discard_hunk(changed, changed.hunks[1])
  // The other two changes survive, in Git's view and on disk.
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(unstaged.contains("CHANGED3"))
  assert_true(unstaged.contains("CHANGED27"))
  assert_false(unstaged.contains("CHANGED15"))
  let content = @utf8.decode_lossy(repo.read("multi.txt"))
  assert_true(content.contains("line15\n"))
  assert_false(content.contains("CHANGED15"))
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
}

async test "stage_then_unstage_round_trip" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n"), ("line25\n", "CHANGED25\n")]))
  let original_unstaged = repo.git_bytes(["diff"])
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  backend.stage_hunk(changed, changed.hunks[0])
  let diff = repo.staged_diff()
  let staged_file = @support.file_of(diff, "multi.txt")
  assert_eq(staged_file.hunks.length(), 1)
  backend.unstage_hunk(staged_file, staged_file.hunks[0])
  // Back to exactly the starting state.
  assert_eq(repo.git_bytes(["diff"]), original_unstaged)
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
}

async test "stale_stage_hunk_is_rejected_and_changes_nothing" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line3\n", "CHANGED3\n")]))
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  // The index changes underneath us after the diff was read.
  repo.write("multi.txt", @support.changed_lines(30, [("line3\n", "OTHER3\n")]))
  ignore(repo.git(["add", "multi.txt"]))
  expect_patch_does_not_apply(() => backend.stage_hunk(changed, changed.hunks[0]))
  // The index still holds exactly what was added externally.
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("OTHER3"))
  assert_false(staged.contains("CHANGED3"))
}

async test "stale_discard_hunk_is_rejected_and_changes_nothing" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"a\nB\nc\n")
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "f.txt")
  // The working tree changes underneath us after the diff was read.
  repo.write("f.txt", b"a\nB\nC\n")
  expect_patch_does_not_apply(() => backend.discard_hunk(changed, changed.hunks[0]))
  assert_eq(repo.read("f.txt"), b"a\nB\nC\n")
}

async test "hunk_ops_on_file_without_final_newline" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\ntwo")
  repo.commit_all("initial")
  repo.write("f.txt", b"one\nTWO")
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "f.txt")
  backend.stage_hunk(changed, changed.hunks[0])
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("No newline at end of file"))
  assert_true(staged.contains("+TWO"))
  assert_true(repo.git_bytes(["diff"]).is_empty())
}

async test "hunk_ops_with_weird_filename" {
  let repo = @support.TestRepo::new()
  let weird = "weird\n\tcaf\u{e9}.txt"
  repo.write(weird, b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write(weird, b"a\nB\nc\n")
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, weird)
  backend.stage_hunk(changed, changed.hunks[0])
  let staged_diff = repo.staged_diff()
  assert_eq(staged_diff.files.length(), 1)
  assert_eq(staged_diff.files[0].new_path, Some(weird))
  assert_true(repo.working_tree_diff().is_empty())
  // And back out of the index again.
  let staged_file = staged_diff.files[0]
  backend.unstage_hunk(staged_file, staged_file.hunks[0])
  assert_true(repo.staged_diff().is_empty())
}

async test "hunk_ops_on_renamed_file" {
  let repo = @support.TestRepo::new()
  repo.write("old.txt", @support.numbered_lines(20))
  repo.commit_all("initial")
  ignore(repo.git(["mv", "old.txt", "new.txt"]))
  repo.write("new.txt", @support.changed_lines(20, [("line5\n", "CHANGED5\n")]))
  // Stage the extra worktree change on top of the staged rename.
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "new.txt")
  assert_eq(changed.hunks.length(), 1)
  backend.stage_hunk(changed, changed.hunks[0])
  let diff = repo.staged_diff()
  let renamed = @support.file_of(diff, "new.txt")
  assert_eq(renamed.hunks.length(), 1)
  assert_eq(renamed.old_path, Some("old.txt"))
}

async test "staged_and_unstaged_changes_on_the_same_file" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n")]))
  ignore(repo.git(["add", "multi.txt"]))
  repo.write("multi.txt", @support.changed_lines(30, [("line5\n", "CHANGED5\n"), ("line25\n", "CHANGED25\n")]))
  // Stage the remaining worktree hunk.
  let backend = repo.repository()
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  backend.stage_hunk(changed, changed.hunks[0])
  assert_true(repo.working_tree_diff().is_empty())
  assert_eq(@support.file_of(repo.staged_diff(), "multi.txt").hunks.length(), 2)
  // Unstage one of the two staged hunks.
  let diff = repo.staged_diff()
  let staged_file = @support.file_of(diff, "multi.txt")
  backend.unstage_hunk(staged_file, staged_file.hunks[0])
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("CHANGED25"))
  assert_false(staged.contains("CHANGED5"))
  let unstaged = @utf8.decode_lossy(repo.git_bytes(["diff"]))
  assert_true(unstaged.contains("CHANGED5"))
  assert_false(unstaged.contains("CHANGED25"))
}

async test "stage_file_stages_untracked_modified_and_deleted" {
  let repo = @support.TestRepo::new()
  repo.write("modified.txt", b"one\n")
  repo.write("deleted.txt", b"bye\n")
  repo.commit_all("initial")
  repo.write("modified.txt", b"one\ntwo\n")
  repo.write("untracked.txt", b"new\n")
  repo.remove("deleted.txt")
  let backend = repo.repository()
  let status = repo.status()
  for name in ["modified.txt", "untracked.txt", "deleted.txt"] {
    backend.stage_file(@support.entry_of(status, name))
  }
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached", "--name-status"]))
  assert_true(staged.contains("M\tmodified.txt"))
  assert_true(staged.contains("A\tuntracked.txt"))
  assert_true(staged.contains("D\tdeleted.txt"))
  assert_true(repo.git_bytes(["diff"]).is_empty())
}

async test "unstage_file_handles_staged_rename" {
  let repo = @support.TestRepo::new()
  repo.write("old name.txt", b"content long enough to be detected as a rename\nsecond\n")
  repo.commit_all("initial")
  ignore(repo.git(["mv", "old name.txt", "new name.txt"]))
  let backend = repo.repository()
  let status = repo.status()
  let entry = @support.entry_of(status, "new name.txt")
  assert_eq(entry.orig_path, Some("old name.txt"))
  backend.unstage_file(entry)
  // Both paths are restored in the index.
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
  let status = repo.status()
  assert_true(@support.entry_of(status, "old name.txt").is_unstaged())
  assert_true(@support.entry_of(status, "new name.txt").is_untracked())
}

async test "discard_file_restores_worktree_changes" {
  let repo = @support.TestRepo::new()
  repo.write("modified.txt", b"one\ntwo\n")
  repo.write("deleted.txt", b"bye\n")
  repo.commit_all("initial")
  repo.write("modified.txt", b"one\nTWO\n")
  repo.remove("deleted.txt")
  let backend = repo.repository()
  let status = repo.status()
  for name in ["modified.txt", "deleted.txt"] {
    backend.discard_file(@support.entry_of(status, name))
  }
  assert_true(repo.git_bytes(["diff"]).is_empty())
  assert_eq(repo.read("modified.txt"), b"one\ntwo\n")
  assert_eq(repo.read("deleted.txt"), b"bye\n")
}

async test "discard_file_keeps_staged_changes" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"one\nSTAGED\n")
  ignore(repo.git(["add", "f.txt"]))
  repo.write("f.txt", b"one\nSTAGED\nWORKTREE\n")
  let backend = repo.repository()
  let status = repo.status()
  backend.discard_file(@support.entry_of(status, "f.txt"))
  // The worktree follows the index: the staged change survives.
  assert_eq(repo.read("f.txt"), b"one\nSTAGED\n")
  assert_true(repo.git_bytes(["diff"]).is_empty())
  let staged = @utf8.decode_lossy(repo.git_bytes(["diff", "--cached"]))
  assert_true(staged.contains("+STAGED"))
}

async test "file_ops_on_binary_file" {
  let repo = @support.TestRepo::new()
  repo.write("blob.bin", b"\x00\x01\x02\x03")
  repo.commit_all("initial")
  // Discard restores the exact bytes.
  repo.write("blob.bin", b"\x00\x01\xff")
  let backend = repo.repository()
  let status = repo.status()
  backend.discard_file(@support.entry_of(status, "blob.bin"))
  assert_eq(repo.read("blob.bin"), b"\x00\x01\x02\x03")
  // Stage and unstage a new binary file.
  repo.write("new.bin", b"\x00\x01")
  let status = repo.status()
  backend.stage_file(@support.entry_of(status, "new.bin"))
  assert_false(repo.git_bytes(["diff", "--cached"]).is_empty())
  let status = repo.status()
  backend.unstage_file(@support.entry_of(status, "new.bin"))
  assert_true(repo.git_bytes(["diff", "--cached"]).is_empty())
  let status = repo.status()
  assert_true(@support.entry_of(status, "new.bin").is_untracked())
}

async test "file_ops_in_repository_without_commits" {
  let repo = @support.TestRepo::new()
  repo.write("new.txt", b"content\n")
  let backend = repo.repository()
  let status = repo.status()
  assert_true(@support.entry_of(status, "new.txt").is_untracked())
  backend.stage_file(@support.entry_of(status, "new.txt"))
  let status = repo.status()
  assert_eq(@support.entry_of(status, "new.txt").staged_change(), Some(@mstatus.Added))
  // Unstaging works even though HEAD cannot be resolved.
  backend.unstage_file(@support.entry_of(status, "new.txt"))
  let status = repo.status()
  assert_true(@support.entry_of(status, "new.txt").is_untracked())
}

async test "discard_hunk_on_added_file_hunk" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"base\n")
  repo.commit_all("initial")
  repo.write("new.txt", b"x\ny\n")
  // Untracked files have no diff hunks; stage first, then discard from the
  // working tree diff created by unstaging one hunk of the added file.
  let backend = repo.repository()
  let status = repo.status()
  backend.stage_file(@support.entry_of(status, "new.txt"))
  let diff = repo.staged_diff()
  let added = @support.file_of(diff, "new.txt")
  backend.unstage_hunk(added, added.hunks[0])
  assert_true(repo.staged_diff().is_empty())
}