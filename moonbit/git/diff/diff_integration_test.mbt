// Integration tests: diff model and patch reconstruction against real Git
// repositories. Port of tests/diff.rs (SPEC.md section 33): patch
// reconstruction is verified the strictest way available — feeding the
// rebuilt patch to `git apply` and comparing it byte for byte with the
// original Git output.

async test "empty_diff_for_a_clean_worktree" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"content\n")
  repo.commit_all("initial")
  assert_true(repo.working_tree_diff().is_empty())
  assert_true(repo.staged_diff().is_empty())
}

async test "single_hunk_file" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"a\nB\nc\n")
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "f.txt")
  assert_eq(changed.status, @m.Modified)
  assert_eq(changed.old_path, Some("f.txt"))
  assert_eq(changed.new_path, Some("f.txt"))
  assert_false(changed.binary)
  assert_eq(changed.hunks.length(), 1)
  let hunk = changed.hunks[0]
  assert_eq((hunk.old_start, hunk.old_count), (1, 3))
  assert_eq((hunk.new_start, hunk.new_count), (1, 3))
  let kinds = hunk.lines.map(line => line.kind)
  assert_eq(kinds, [@m.Context, @m.Deletion, @m.Addition, @m.Context])
  assert_eq(hunk.lines[1].content, b"b")
  assert_eq(hunk.lines[2].content, b"B")
}

async test "multiple_hunks_in_one_file" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(20))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(20, [("line8\n", "CHANGED8\n"), ("line17\n", "CHANGED17\n")]))
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  assert_eq(changed.hunks.length(), 2)
  assert_eq(changed.hunks[0].old_start, 5)
  assert_eq(changed.hunks[1].old_start, 14)
}

async test "added_file_has_no_old_path" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"base\n")
  repo.commit_all("initial")
  repo.write("new.txt", b"x\ny\n")
  ignore(repo.git(["add", "new.txt"]))
  let diff = repo.staged_diff()
  let added = @support.file_of(diff, "new.txt")
  assert_eq(added.status, @m.Added)
  assert_eq(added.old_path, None)
  assert_eq(added.new_path, Some("new.txt"))
  assert_eq(added.hunks.length(), 1)
  assert_eq((added.hunks[0].old_start, added.hunks[0].old_count), (0, 0))
}

async test "deleted_file_has_no_new_path" {
  let repo = @support.TestRepo::new()
  repo.write("gone.txt", b"bye\n")
  repo.commit_all("initial")
  ignore(repo.git(["rm", "-q", "gone.txt"]))
  let diff = repo.staged_diff()
  let deleted = @support.file_of(diff, "gone.txt")
  assert_eq(deleted.status, @m.Deleted)
  assert_eq(deleted.new_path, None)
  assert_eq(deleted.hunks.length(), 1)
}

async test "pure_rename_keeps_both_paths" {
  let repo = @support.TestRepo::new()
  repo.write("old name.txt", b"content long enough to be detected as a rename\nsecond\n")
  repo.commit_all("initial")
  ignore(repo.git(["mv", "old name.txt", "new name.txt"]))
  let diff = repo.staged_diff()
  assert_eq(diff.files.length(), 1)
  let renamed = @support.file_of(diff, "new name.txt")
  assert_eq(renamed.status, @m.Renamed)
  assert_eq(renamed.old_path, Some("old name.txt"))
  assert_eq(renamed.new_path, Some("new name.txt"))
  assert_true(renamed.hunks.is_empty())
}

async test "rename_with_changes_keeps_hunks" {
  let repo = @support.TestRepo::new()
  repo.write("old.txt", @support.numbered_lines(20))
  repo.commit_all("initial")
  ignore(repo.git(["mv", "old.txt", "new.txt"]))
  repo.write("new.txt", @support.changed_lines(20, [("line1\n", "CHANGED\n")]))
  ignore(repo.git(["add", "-A"]))
  let diff = repo.staged_diff()
  let renamed = @support.file_of(diff, "new.txt")
  assert_eq(renamed.status, @m.Renamed)
  assert_eq(renamed.old_path, Some("old.txt"))
  assert_eq(renamed.hunks.length(), 1)
}

async test "no_newline_at_end_of_file" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\ntwo")
  repo.commit_all("initial")
  repo.write("f.txt", b"one\nTWO")
  let diff = repo.working_tree_diff()
  let hunk = @support.file_of(diff, "f.txt").hunks[0]
  let kinds = hunk.lines.map(line => line.kind)
  assert_eq(
    kinds,
    [@m.Context, @m.Deletion, @m.NoNewlineMarker, @m.Addition, @m.NoNewlineMarker],
  )
}

async test "mode_change_only_has_no_hunks" {
  let repo = @support.TestRepo::new()
  repo.write("script.sh", b"#!/bin/sh\n")
  repo.commit_all("initial")
  repo.chmod("script.sh", 0o755)
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "script.sh")
  assert_eq(changed.status, @m.ModeChanged)
  assert_true(changed.hunks.is_empty())
  assert_eq(changed.old_path, Some("script.sh"))
}

async test "binary_diffs_have_no_hunks" {
  let repo = @support.TestRepo::new()
  repo.write("blob.bin", b"\x00\x01\x02\x03")
  repo.commit_all("initial")
  // Worktree change: binary, no hunks.
  repo.write("blob.bin", b"\x00\x01\x02\x03\xff")
  let worktree = repo.working_tree_diff()
  let changed = @support.file_of(worktree, "blob.bin")
  assert_true(changed.binary)
  assert_true(changed.hunks.is_empty())
  // Staged addition: binary, paths still resolved.
  repo.write("binary file with spaces.bin", b"\x00\x01")
  ignore(repo.git(["add", "-A"]))
  let staged = repo.staged_diff()
  let added = @support.file_of(staged, "binary file with spaces.bin")
  assert_true(added.binary)
  assert_eq(added.status, @m.Added)
  assert_true(added.hunks.is_empty())
}

async test "weird_pathnames_are_parsed_untouched" {
  let repo = @support.TestRepo::new()
  repo.write("my file with spaces.txt", b"a\n")
  repo.write("weird\nname.txt", b"b\n")
  repo.write("caf\u{e9} \u{2603}.txt", b"c\n")
  repo.commit_all("initial")
  repo.write("my file with spaces.txt", b"a\nchanged\n")
  repo.write("weird\nname.txt", b"b\nchanged\n")
  repo.write("caf\u{e9} \u{2603}.txt", b"c\nchanged\n")
  let diff = repo.working_tree_diff()
  assert_eq(diff.files.length(), 3)
  assert_eq(@support.file_of(diff, "my file with spaces.txt").hunks.length(), 1)
  assert_eq(@support.file_of(diff, "caf\u{e9} \u{2603}.txt").hunks.length(), 1)
  let weird = "weird\nname.txt"
  let found = diff.files.any(file => file.new_path == Some(weird))
  assert_true(found)
}

async test "staged_and_unstaged_diffs_stay_separate" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"one\ntwo\n")
  ignore(repo.git(["add", "f.txt"]))
  repo.write("f.txt", b"one\ntwo\nthree\n")
  let staged = repo.staged_diff()
  let staged_hunk = @support.file_of(staged, "f.txt").hunks[0]
  let mut staged_addition = None
  for line in staged_hunk.lines {
    if line.kind == @m.Addition {
      staged_addition = Some(line.content)
    }
  }
  assert_eq(staged_addition, Some(b"two"))
  let worktree = repo.working_tree_diff()
  let worktree_hunk = @support.file_of(worktree, "f.txt").hunks[0]
  let mut worktree_addition = None
  for line in worktree_hunk.lines {
    if line.kind == @m.Addition {
      worktree_addition = Some(line.content)
    }
  }
  assert_eq(worktree_addition, Some(b"three"))
}

async test "single_hunk_patch_matches_the_original_git_output" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"a\nb\nc\n")
  repo.commit_all("initial")
  repo.write("f.txt", b"a\nB\nc\n")
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "f.txt")
  let patch = @patch.single_hunk_patch(changed, changed.hunks[0])
  let original = repo.git_bytes(["diff", "--no-color"])
  assert_eq(patch, original)
}

async test "single_hunk_patch_round_trips_a_no_newline_file" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"one\ntwo")
  repo.commit_all("initial")
  repo.write("f.txt", b"one\nTWO")
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "f.txt")
  let patch = @patch.single_hunk_patch(changed, changed.hunks[0])
  assert_eq(patch, repo.git_bytes(["diff", "--no-color"]))
}

async test "single_hunk_patch_applies_with_git_apply" {
  let repo = @support.TestRepo::new()
  repo.write("multi.txt", @support.numbered_lines(30))
  repo.commit_all("initial")
  repo.write("multi.txt", @support.changed_lines(30, [("line3\n", "CHANGED3\n"), ("line15\n", "CHANGED15\n"), ("line27\n", "CHANGED27\n")]))
  let diff = repo.working_tree_diff()
  let changed = @support.file_of(diff, "multi.txt")
  assert_eq(changed.hunks.length(), 3)
  // Stage only the middle hunk.
  let patch = @patch.single_hunk_patch(changed, changed.hunks[1])
  let (checked, _, stderr) = repo.git_with_stdin(["apply", "--cached", "--check", "-"], patch)
  assert_true(checked) // git apply --cached --check failed: \{stderr}
  let (applied, _, stderr) = repo.git_with_stdin(["apply", "--cached", "-"], patch)
  assert_true(applied) // git apply --cached failed: \{stderr}
  // Git itself confirms exactly that hunk is staged.
  let staged = repo.staged_diff()
  let staged_file = @support.file_of(staged, "multi.txt")
  assert_eq(staged_file.hunks.length(), 1)
  assert_eq(staged_file.hunks[0].old_start, 12)
  // The other two hunks are still unstaged in the working tree.
  let worktree = repo.working_tree_diff()
  let worktree_file = @support.file_of(worktree, "multi.txt")
  assert_eq(worktree_file.hunks.length(), 2)
  assert_eq(worktree_file.hunks[0].old_start, 1)
  assert_eq(worktree_file.hunks[1].old_start, 24)
}

async test "single_hunk_patches_of_multiple_files_apply_independently" {
  let repo = @support.TestRepo::new()
  repo.write("a.txt", b"one\ntwo\nthree\n")
  repo.write("b.txt", b"one\ntwo\nthree\n")
  repo.commit_all("initial")
  repo.write("a.txt", b"one\nTWO\nthree\n")
  repo.write("b.txt", b"one\nTWO\nthree\n")
  let diff = repo.working_tree_diff()
  assert_eq(diff.files.length(), 2)
  for changed in diff.files {
    let patch = @patch.single_hunk_patch(changed, changed.hunks[0])
    let (checked, _, stderr) = repo.git_with_stdin(["apply", "--cached", "--check", "-"], patch)
    assert_true(checked) // git apply --cached --check failed: \{stderr}
  }
  let b = @support.file_of(diff, "b.txt")
  let (applied, _, stderr) = repo.git_with_stdin(["apply", "--cached", "-"], @patch.single_hunk_patch(b, b.hunks[0]))
  assert_true(applied) // git apply --cached failed: \{stderr}
  let staged = repo.staged_diff()
  assert_eq(staged.files.length(), 1)
  assert_eq(staged.files[0].path(), Some("b.txt"))
}

async test "single_hunk_patch_of_an_added_file_applies" {
  let repo = @support.TestRepo::new()
  repo.write("f.txt", b"base\n")
  repo.commit_all("initial")
  repo.write("new.txt", b"x\ny\n")
  ignore(repo.git(["add", "new.txt"]))
  let staged = repo.staged_diff()
  let added = @support.file_of(staged, "new.txt")
  // Unstage the added file by reverse-applying its only hunk to the index.
  let patch = @patch.single_hunk_patch(added, added.hunks[0])
  let (checked, _, stderr) = repo.git_with_stdin(["apply", "--cached", "--check", "--reverse", "-"], patch)
  assert_true(checked) // git apply --cached --reverse --check failed: \{stderr}
  let (applied, _, stderr) = repo.git_with_stdin(["apply", "--cached", "--reverse", "-"], patch)
  assert_true(applied) // git apply --cached --reverse failed: \{stderr}
  assert_true(repo.staged_diff().is_empty())
}